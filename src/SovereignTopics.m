#import "SovereignTopics.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import <objc/runtime.h>
#import <os/lock.h>

#pragma mark - Names

NSString *sovTopicKey(NSString *name) {
    NSString *s = [name stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:nil];
    s = [s stringByReplacingOccurrencesOfString:@"&" withString:@" and "];
    NSMutableArray *words = [[s componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] mutableCopy];
    [words removeObject:@""];
    if (words.count) return [words componentsJoinedByString:@" "];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length ? s : nil;
}

NSArray<NSString *> *sovTopicKeys(id model) {
    static char kept;
    if (!model) return @[];
    NSArray *keys = objc_getAssociatedObject(model, &kept);
    if (keys) return keys;
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *name in [SovereignReceipts topicsForModel:model]) {
        NSString *key = sovTopicKey(name);
        if (key) [found addObject:key];
    }
    objc_setAssociatedObject(model, &kept, found, OBJC_ASSOCIATION_RETAIN);
    return found;
}

NSString *sovTopicLimit(SovRule *rule) {
    if (rule.every < 2) return nil;
    return rule.every == 2 ? @"Never two in a row" : [NSString stringWithFormat:@"At most 1 in %ld", (long)rule.every];
}

NSArray<NSNumber *> *sovTopicLimits(SovRule *rule) {
    NSMutableOrderedSet *n = [NSMutableOrderedSet orderedSetWithArray:@[@2, @5, @10, @20]];
    if (rule.every > 1) [n addObject:@(rule.every)];      // from a file
    return [n.array sortedArrayUsingSelector:@selector(compare:)];
}

#pragma mark - Less

@interface SovPassed : NSObject {
@public
    NSString *item;
    NSArray<NSString *> *topics;
    uint64_t under;    // the "less" rules it was let through under
    BOOL seen, spared;
}
@end
@implementation SovPassed
@end

@implementation SovSpacing {
    os_unfair_lock _lock;
    NSMutableArray<SovPassed *> *_feed;               // in the order of the feed, watched and still to come
    NSMutableOrderedSet<NSString *> *_skipped;        // skipped on screen by a rule here
    NSUInteger _run;                                  // how many of those in a row
}

- (instancetype)init {
    self = [super init];
    _lock = OS_UNFAIR_LOCK_INIT;
    _feed = [NSMutableArray array];
    _skipped = [NSMutableOrderedSet orderedSet];
    return self;
}

// The same for the same limits in any order, so editing some other rule changes nothing.
static uint64_t sovLimits(NSArray<SovRule *> *rules) {
    uint64_t sum = 0;
    for (SovRule *r in rules) sum += ((uint64_t)r.value.hash ^ (uint64_t)r.every * 0x9E3779B97F4A7C15ULL) * 1099511628211ULL + 1;
    return sum;
}

static SovPassed *sovPassed(id model, uint64_t under, BOOL (^spare)(id)) {
    if (!sovIsVideo(model)) return nil;
    SovPassed *p = [SovPassed new];
    p->item = sovString(model, @"itemID");
    p->topics = sovTopicKeys(model);
    p->under = under;
    p->spared = p->topics.count && spare && spare(model);
    return p;
}

// The first rule that already had its one among the videos just before this.
static SovRule *sovTooSoon(SovPassed *p, NSArray<SovPassed *> *before, BOOL seenOnly, NSArray<SovRule *> *rules) {
    if (!p->topics.count || p->spared) return nil;
    for (SovRule *r in rules) {
        if (![p->topics containsObject:r.value]) continue;
        NSInteger look = r.every - 1;
        for (NSUInteger i = before.count; i-- > 0 && look > 0;) {
            if (seenOnly && !before[i]->seen) continue;
            if ([before[i]->topics containsObject:r.value]) return r;
            look--;
        }
    }
    return nil;
}

- (NSDictionary<NSNumber *, SovRule *> *)pick:(NSArray *)page fresh:(BOOL)fresh rules:(NSArray<SovRule *> *)rules spare:(BOOL (^)(id))spare {
    uint64_t under = sovLimits(rules);
    NSMutableDictionary<NSNumber *, SovRule *> *out = [NSMutableDictionary dictionary];
    // Everything asked of TikTok's objects is asked before the lock is taken.
    NSMutableArray *videos = [NSMutableArray array];
    for (id m in page) [videos addObject:sovPassed(m, under, spare) ?: (id)NSNull.null];

    os_unfair_lock_lock(&_lock);
    if (fresh) [_feed filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovPassed *p, id b) { return p->seen; }]];
    NSMutableSet *there = [NSMutableSet set];
    for (SovPassed *p in _feed) [there addObject:p->item];
    NSUInteger let = 0, lastOut = 0;
    for (NSUInteger i = 0; i < videos.count; i++) {
        if (videos[i] == NSNull.null) continue;
        // Sent again, perhaps the one that is playing: that has had its turn.
        if ([there containsObject:((SovPassed *)videos[i])->item]) { let++; continue; }
        SovRule *r = sovTooSoon(videos[i], _feed, NO, rules);
        if (r) { out[@(i)] = r; lastOut = i; continue; }
        [_feed addObject:videos[i]];
        let++;
    }
    if (out.count && !let) {
        [out removeObjectForKey:@(lastOut)];
        [_feed addObject:videos[lastOut]];
    }
    if (_feed.count > 300) [_feed removeObjectsInRange:NSMakeRange(0, _feed.count - 200)];
    os_unfair_lock_unlock(&_lock);
    return out;
}

- (SovRule *)shown:(id)model rules:(NSArray<SovRule *> *)rules spare:(BOOL (^)(id))spare {
    uint64_t under = sovLimits(rules);
    SovPassed *now = sovPassed(model, under, spare);
    if (!now) return nil;
    os_unfair_lock_lock(&_lock);
    SovRule *r = nil;
    NSUInteger at = _feed.count, after = 0;            // where it is, and the place behind the last one watched
    for (NSUInteger i = _feed.count; i-- > 0;) {
        if (at == _feed.count && [_feed[i]->item isEqualToString:now->item]) at = i;
        if (!after && _feed[i]->seen) after = i + 1;
    }
    SovPassed *known = at < _feed.count ? _feed[at] : nil;
    if (!known || !known->seen) {
        BOOL asked = known && known->under == under;
        if (!asked && _run < 3 && ![_skipped containsObject:now->item]) r = sovTooSoon(now, _feed, YES, rules);
        _run = r ? _run + 1 : 0;
        if (known) [_feed removeObjectAtIndex:at];
        if (r) {
            [_skipped addObject:now->item];
            if (_skipped.count > 100) [_skipped removeObjectAtIndex:0];
        } else {
            now->seen = YES;
            [_feed insertObject:now atIndex:known ? at : after];
        }
    }
    os_unfair_lock_unlock(&_lock);
    return r;
}

- (void)gone:(id)model {
    NSString *item = sovString(model, @"itemID");
    if (!item) return;
    os_unfair_lock_lock(&_lock);
    [_feed filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovPassed *p, id b) { return ![p->item isEqualToString:item]; }]];
    os_unfair_lock_unlock(&_lock);
}
@end

#pragma mark - What this phone has seen

@implementation SovTopicCount
@end

@implementation SovTopicsSeen { NSArray<NSArray *> *_sets; }   // @[keys, count] for each different set of topics

+ (instancetype)from:(NSArray<NSArray *> *)rows {
    SovTopicsSeen *seen = [self new];
    NSMutableArray *sets = [NSMutableArray array];
    NSMutableDictionary<NSString *, SovTopicCount *> *by = [NSMutableDictionary dictionary];
    for (NSArray *row in rows) {
        NSInteger n = [row[1] isKindOfClass:[NSNumber class]] ? [row[1] integerValue] : 0;
        seen.videos += n;
        if (![row[0] isKindOfClass:[NSString class]]) continue;
        NSMutableSet *keys = [NSMutableSet set];
        for (NSString *name in [row[0] componentsSeparatedByString:@"\n"]) {
            NSString *key = sovTopicKey(name);
            if (!key || [keys containsObject:key]) continue;
            [keys addObject:key];
            SovTopicCount *t = by[key] ?: (by[key] = [SovTopicCount new]);
            t.key = key;
            if (!t.name) t.name = name;                // rows come most seen first
            t.videos += n;
        }
        if (!keys.count) continue;
        seen.tagged += n;
        [sets addObject:@[keys, @(n)]];
    }
    seen->_sets = sets;
    seen.topics = [by.allValues sortedArrayUsingComparator:^NSComparisonResult(SovTopicCount *a, SovTopicCount *b) {
        return a.videos != b.videos ? (a.videos > b.videos ? NSOrderedAscending : NSOrderedDescending) : [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return seen;
}

- (double)share:(NSSet<NSString *> *)keys {
    NSInteger n = 0;
    for (NSArray *s in _sets) if ([keys intersectsSet:s[0]]) n += [s[1] integerValue];
    return self.videos ? (double)n / self.videos : 0;
}

+ (void)load:(void (^)(SovTopicsSeen *))done {
    // A guess came with every video since topics are remembered, so a row with neither is older.
    [[SovereignJournal shared] ask:@"SELECT topics, count(*) FROM video WHERE (topics IS NOT NULL OR guess IS NOT NULL) AND max(ifnull(seen,0), ifnull(blocked,0)) > ?"
                                    " GROUP BY topics ORDER BY 2 DESC"
                              with:@[@(NSDate.date.timeIntervalSince1970 - 30 * 86400)] then:^(NSArray *rows) { done([self from:rows]); }];
}
@end

#pragma mark - Choosing how much

UIMenu *sovTopicMenu(SovRule *topic, SovRuleSpan span, void (^then)(SovRule *)) {
    SovereignRules *R = SovereignRules.shared;
    SovRule *on = [R ruleLike:topic];
    if ([on endedAt:NSDate.date.timeIntervalSince1970]) on = nil;
    // Changes the rule that is there, or adds one. The count of a changed rule goes on.
    void (^set)(NSString *, void (^)(SovRule *)) = ^(NSString *said, void (^edit)(SovRule *)) {
        SovRule *next = on ? [on copy] : [SovRule kind:SovRuleTopic value:topic.value label:topic.label];
        if (!on) next.expires = sovRuleExpiry(span, next.created);
        edit(next);
        if (on) [R replace:on with:next]; else [R add:@[next] saying:said];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        NSString *much = sovTopicLimit(next);
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, much ? [NSString stringWithFormat:@"%@: %@", next.label, much] : [@"Muted " stringByAppendingString:next.label]);
        if (then) then(next);
    };
    UIAction *(^item)(NSString *, BOOL, void (^)(void)) = ^(NSString *title, BOOL ticked, void (^act)(void)) {
        UIAction *a = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *x) { act(); }];
        a.state = ticked ? UIMenuElementStateOn : UIMenuElementStateOff;
        return a;
    };
    UIMenu *(^group)(NSArray *) = ^(NSArray *items) { return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:items]; };

    UIAction *usual = item(@"The usual amount", !on, ^{
        if (!on) return;
        [R remove:@[on] saying:[topic.label stringByAppendingString:@" as usual"]];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [topic.label stringByAppendingString:@" as usual"]);
        if (then) then(nil);
    });
    NSMutableArray *less = [NSMutableArray array];
    for (NSNumber *n in sovTopicLimits(on)) {
        SovRule *like = [SovRule new];
        like.every = n.integerValue;
        [less addObject:item(sovTopicLimit(like), on.every == n.integerValue, ^{
            set([@"Less " stringByAppendingString:topic.label], ^(SovRule *r) {
                if (r.every < 2) r.timed = r.quietOnly = NO;       // those hours were for muting
                r.every = n.integerValue;
            });
        })];
    }
    SovRule *night = [SovRule new];
    night.timed = YES;
    night.starts = [NSUserDefaults.standardUserDefaults integerForKey:@"sov_rulesQuietStart"];
    night.ends = [NSUserDefaults.standardUserDefaults integerForKey:@"sov_rulesQuietEnd"];
    night.days = 127;
    NSString *muted = [@"Muted " stringByAppendingString:topic.label];
    SovRule *times = on.timed && on.every < 2 ? on : night;       // its own hours, once it has any
    return [UIMenu menuWithTitle:topic.label children:@[group(@[usual]), group(less), group(@[
        item(@"Mute", on && on.every < 2 && !on.timed && !on.quietOnly, ^{ set(muted, ^(SovRule *r) { r.every = 0; r.timed = r.quietOnly = NO; }); }),
        item([times.starts == times.ends ? @"Mute " : @"Mute from " stringByAppendingString:sovRuleHours(times)], times == on, ^{
            set(muted, ^(SovRule *r) { r.every = 0; r.quietOnly = NO; r.timed = YES; r.starts = times.starts; r.ends = times.ends; r.days = times.days; });
        }),
    ])]];
}

// A name with how often it came, what it is set to, and a menu wherever you touch it.
@interface SovTopicCell : UITableViewCell
@property (nonatomic, strong) UIButton *cover;
@property (nonatomic, strong) UILabel *value;
@end
@implementation SovTopicCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)name {
    self = [super initWithStyle:style reuseIdentifier:name];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.value = [UILabel new];
    self.value.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    self.value.adjustsFontForContentSizeCategory = YES;
    self.cover = [UIButton buttonWithType:UIButtonTypeCustom];
    self.cover.showsMenuAsPrimaryAction = YES;
    [self addSubview:self.cover];
    return self;
}
- (void)show:(NSString *)title detail:(NSString *)detail value:(NSString *)value menu:(UIMenu *)menu {
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    UIListContentConfiguration *k = [UIListContentConfiguration subtitleCellConfiguration];
    k.attributedText = sovWhole(title);
    k.secondaryText = large && value ? [NSString stringWithFormat:@"%@\n%@", value, detail] : detail;
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    k.textToSecondaryTextVerticalPadding = 2;
    self.contentConfiguration = k;
    UIImageView *arrows = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote]]];
    arrows.tintColor = UIColor.tertiaryLabelColor;
    self.value.text = large ? nil : value;
    self.value.textColor = UIColor.systemBlueColor;
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:self.value.text ? @[self.value, arrows] : @[arrows]];
    s.spacing = 6;
    s.alignment = UIStackViewAlignmentCenter;
    CGSize size = [s systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    s.frame = CGRectMake(0, 0, size.width, size.height);
    self.accessoryView = s;
    self.cover.menu = menu;
    self.cover.accessibilityLabel = title;
    self.cover.accessibilityValue = [NSString stringWithFormat:@"%@, %@", value ?: @"The usual amount", detail];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.cover.frame = self.bounds;
    [self bringSubviewToFront:self.cover];
}
@end

#pragma mark - The list

static NSString *sovNumber(NSInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static NSString *sovPercent(double share) { return share < 0.01 ? @"under 1%" : [NSString stringWithFormat:@"%.0f%%", share * 100]; }

@interface SovTopicsController () <UISearchResultsUpdating>
@end
@implementation SovTopicsController {
    SovTopicsSeen *_seen;
    NSArray<SovTopicCount *> *_rows;
    SovRule *_typed;       // what is in the search field, when no row has that name
    UISearchController *_search;
}

- (instancetype)initWithSeen:(SovTopicsSeen *)seen {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    _seen = seen;
    self.title = @"Topics";
    return self;
}
- (instancetype)init { return [self initWithSeen:nil]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:SovTopicCell.class forCellReuseIdentifier:@"topic"];
    self.tableView.estimatedRowHeight = 56;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"Search or type a topic";
    if (@available(iOS 16.0, *)) self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:SovRulesChangedNotification object:nil];
    [self refresh];
    if (_seen) return;
    __weak typeof(self) me = self;
    [SovTopicsSeen load:^(SovTopicsSeen *seen) { [me found:seen]; }];
}
- (void)found:(SovTopicsSeen *)seen { _seen = seen; [self refresh]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)s { [self refresh]; }

- (SovRule *)ruleFor:(SovRule *)topic {
    SovRule *r = [SovereignRules.shared ruleLike:topic];
    return r && ![r endedAt:NSDate.date.timeIntervalSince1970] ? r : nil;
}

- (void)refresh {
    NSString *find = sovTopicKey(_search.searchBar.text);
    NSMutableArray<SovTopicCount *> *rows = [NSMutableArray array];
    NSMutableSet *there = [NSMutableSet setWithArray:[_seen.topics valueForKey:@"key"] ?: @[]];
    // One you typed that has not come by yet is on top, so it is not lost.
    for (SovRule *r in SovereignRules.shared.rules) {
        if (r.kind != SovRuleTopic || [there containsObject:r.value] || ![self ruleFor:r]) continue;
        SovTopicCount *t = [SovTopicCount new];
        t.name = r.label; t.key = r.value;
        [there addObject:r.value];
        if (_seen) [rows addObject:t];
    }
    [rows addObjectsFromArray:_seen.topics ?: @[]];
    if (find) [rows filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovTopicCount *t, id b) { return [t.key containsString:find]; }]];
    _rows = rows;
    _typed = find && ![there containsObject:find] ? [SovRule topic:_search.searchBar.text] : nil;
    [self.tableView reloadData];
}

- (BOOL)empty { return !_rows.count && !_typed; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _typed && _rows.count ? 2 : 1; }
- (BOOL)typedIn:(NSInteger)section { return _typed && section == (_rows.count ? 1 : 0); }   // below what matches
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return [self typedIn:s] ? 1 : self.empty ? _seen != nil : _rows.count;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return [self typedIn:s] ? nil : _rows.count ? @"In the last 30 days" : nil;
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if ([self typedIn:s]) return @"You haven\u2019t seen a video with that topic. Use the same name TikTok uses.";
    if (!_rows.count || !_seen.videos) return nil;
    NSMutableString *foot = [NSMutableString stringWithFormat:@"TikTok gave %@ of %@ videos a topic. These rules never block the other videos.", sovNumber(_seen.tagged), sovNumber(_seen.videos)];
    NSMutableSet *muted = [NSMutableSet set];
    for (SovRule *r in SovereignRules.shared.rules) if (r.kind == SovRuleTopic && r.every < 2 && !r.timed && !r.quietOnly && [self ruleFor:r]) [muted addObject:r.value];
    double share = [_seen share:muted];
    if (share >= 0.5) [foot appendFormat:@"\nMuted topics are on %@ of the videos you\u2019ve seen, so TikTok doesn\u2019t have much left to show you.", sovPercent(share)];
    return foot;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    if (self.empty) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UIListContentConfiguration *k = [UIListContentConfiguration subtitleCellConfiguration];
        k.text = @"No topics yet";
        k.secondaryText = [SovereignJournal isOn] ? @"Topics show up here as you watch. You can also type a topic above." : @"Remember videos is off, so Sovereign doesn\u2019t know your topics. You can still type a topic above.";
        k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
        c.contentConfiguration = k;
        return c;
    }
    SovTopicCell *c = [t dequeueReusableCellWithIdentifier:@"topic" forIndexPath:p];
    BOOL typed = [self typedIn:p.section];
    SovTopicCount *row = typed ? nil : _rows[p.row];
    SovRule *topic = typed ? _typed : [SovRule topic:row.name];
    NSString *often = typed ? @"Tap to choose how much you want to see" : !row.videos ? @"You haven\u2019t seen this topic yet"
        : [NSString stringWithFormat:@"%@%@", row.videos == 1 ? @"1 video" : [sovNumber(row.videos) stringByAppendingString:@" videos"],
           _seen.videos >= 20 ? [@", " stringByAppendingString:sovPercent((double)row.videos / _seen.videos)] : @""];
    SovRule *on = [self ruleFor:topic];
    NSString *value = !on ? nil : sovTopicLimit(on) ?: @"Muted";
    if (on && (on.timed || on.quietOnly)) often = [NSString stringWithFormat:@"%@\n%@", often, on.timed ? sovRuleHours(on) : @"Quiet hours only"];
    [c show:topic.label detail:often value:value menu:sovTopicMenu(topic, SovRuleForGood, nil)];
    return c;
}
@end
