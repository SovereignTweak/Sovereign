#import "SovereignPeople.h"
#import "SovereignJournal.h"
#import "SovereignManager.h"
#import "SovereignPosts.h"
#import "SovereignReel.h"

static NSString *const kOn = @"sov_people";
static const double kFirst = 7 * 86400;         // somebody new starts with their last week
const NSInteger SovPeopleMost = 20;

#pragma mark - One person

@implementation SovPerson
+ (instancetype)personFrom:(id)model {
    id author = sovValue(model, @"author");
    SovPerson *p = [self new];
    p.uid = sovString(author, @"userID");
    p.secUid = sovString(author, @"secUserID");
    p.handle = sovString(author, @"customID");
    p.name = sovString(author, @"nickname");
    return p.uid ? p : nil;
}
+ (instancetype)from:(id)saved {
    if (![saved isKindOfClass:[NSDictionary class]]) return nil;
    NSString *(^text)(NSString *) = ^NSString *(NSString *k) { return [saved[k] isKindOfClass:[NSString class]] && [saved[k] length] ? saved[k] : nil; };
    SovPerson *p = [self new];
    p.uid = text(@"uid"); p.secUid = text(@"sec"); p.handle = text(@"handle"); p.name = text(@"name");
    p.until = [saved[@"until"] isKindOfClass:[NSNumber class]] ? [saved[@"until"] doubleValue] : 0;
    return p.uid ? p : nil;
}
- (NSDictionary *)saved {
    NSMutableDictionary *d = [@{@"uid": self.uid, @"until": @(self.until)} mutableCopy];
    d[@"sec"] = self.secUid; d[@"handle"] = self.handle; d[@"name"] = self.name;
    return d;
}
- (NSString *)title { return self.name ?: self.handle ?: @"Somebody"; }
@end

#pragma mark - All of them

@implementation SovereignPeople {
    NSString *_path;
    NSMutableArray<SovPerson *> *_people;
    NSUInteger _turn;
}

+ (instancetype)shared {
    static SovereignPeople *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        s = [[self alloc] initWithFile:[docs stringByAppendingPathComponent:@"Sovereign/people.json"]];
    });
    return s;
}

- (instancetype)initWithFile:(NSString *)path {
    if ((self = [super init])) {
        _path = [path copy];
        _clock = ^{ return [NSDate date]; };
        _people = [NSMutableArray array];
        NSData *data = [NSData dataWithContentsOfFile:path];           // a few kilobytes, once
        id saved = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if ([saved isKindOfClass:[NSArray class]]) for (id one in saved) {
            SovPerson *p = [SovPerson from:one];
            if (p && ![self has:p.uid]) [_people addObject:p];
        }
        [self p_sort];
    }
    return self;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES}];
    // Not in the menu until somebody was chosen: most people never will.
    [SovereignHub addAction:@"My people" symbol:@"person.2" order:46 visible:^BOOL { return [SovereignManager on:kOn] && SovereignPeople.shared.people.count > 0; }
                    handler:^(id model, UIViewController *from) { [SovPeopleScreen presentFrom:from]; }];
}

+ (NSArray<NSDictionary *> *)rows {
    return @[@{@"key": kOn, @"title": @"Show My people in the Sovereign menu", @"detail": @"You\u2019ll see it there once you\u2019ve picked someone.", @"was": @"favorite creators new videos finite", @"keep": @YES},
             @{@"title": @"My people", @"detail": @"Pick your favorite creators and watch only what they\u2019ve posted since the last time you looked.",
               @"value": ^NSString * { NSUInteger n = SovereignPeople.shared.people.count; return n ? @(n).stringValue : nil; },
               @"action": ^(UIViewController *from) { [SovPeopleScreen presentFrom:from]; }}];
}

- (NSArray<SovPerson *> *)people { return [_people copy]; }
- (void)p_sort { [_people sortUsingComparator:^NSComparisonResult(SovPerson *a, SovPerson *b) { return [a.title localizedCaseInsensitiveCompare:b.title]; }]; }
- (SovPerson *)p_person:(NSString *)uid { for (SovPerson *p in _people) if ([p.uid isEqual:uid]) return p; return nil; }
- (BOOL)has:(NSString *)uid { return [self p_person:uid] != nil; }

- (void)p_save {
    NSMutableArray *all = [NSMutableArray array];
    for (SovPerson *p in _people) [all addObject:p.saved];
    NSString *path = _path;
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("tweak.sovereign.people", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue, ^{
        [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSJSONSerialization dataWithJSONObject:all options:0 error:nil] writeToFile:path atomically:YES];
        [[NSURL fileURLWithPath:path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];   // "stays on this phone"
    });
}

- (BOOL)add:(SovPerson *)person {
    if (!person.uid || [self has:person.uid] || (NSInteger)_people.count >= SovPeopleMost) return NO;
    person.until = self.clock().timeIntervalSince1970 - kFirst;
    person.fresh = nil;
    [_people addObject:person];
    [self p_sort];
    [self p_save];
    return YES;
}
- (void)remove:(SovPerson *)person { [_people removeObject:person]; [self p_save]; }
- (void)watchedAll {
    for (SovPerson *p in _people) { p.until = self.clock().timeIntervalSince1970; p.fresh = p.fresh ? @[] : nil; p.more = NO; }
    [self p_save];
}

#pragma mark - Looking

- (void)stopLooking {
    if (!_looking) return;
    _looking = NO;
    _turn++;            // at most one question is out, and its answer is not wanted now. Others may be waiting for theirs
}

- (void)look:(void (^)(SovPerson *, NSInteger))step then:(void (^)(void))done {
    if (_looking) return;
    _looking = YES;
    for (SovPerson *p in _people) { p.fresh = nil; p.problem = nil; p.more = NO; }
    [self p_look:[_people copy] at:0 turn:++_turn step:step then:done];
}

- (void)p_look:(NSArray<SovPerson *> *)all at:(NSUInteger)i turn:(NSUInteger)turn step:(void (^)(SovPerson *, NSInteger))step then:(void (^)(void))done {
    if (i >= all.count) {
        [self p_dropSeen:^{
            if (turn != self->_turn) return;
            self->_looking = NO;
            if (done) done();
        }];
        return;
    }
    SovPerson *p = all[i];
    if (step) step(p, (NSInteger)i);
    [SovereignPosts knows:p.uid asLongName:p.secUid];
    [SovereignPosts.shared pageOf:p.uid before:nil then:^(NSArray *posts, id next, NSString *problem) {
        if (turn != self->_turn) return;
        p.problem = problem;
        NSMutableArray *fresh = [NSMutableArray array];
        double oldest = DBL_MAX;
        for (id m in posts) {
            double at = [sovValue(m, @"createTime") doubleValue];
            if (!sovBool(m, @"isPinnedByArtist")) oldest = MIN(oldest, at);      // pinned posts come first, however old
            if (at > p.until && !sovBool(m, @"isAds")) [fresh addObject:m];
        }
        p.fresh = problem ? nil : fresh;
        p.more = next && fresh.count && oldest > p.until && oldest < DBL_MAX;
        // No connection for one is no connection for all.
        if (problem) for (NSUInteger k = i + 1; k < all.count; k++) all[k].problem = problem;
        [self p_look:all at:problem ? all.count : i + 1 turn:turn step:step then:done];
    }];
}

// What you met in For You in the meantime is not new either.
- (void)p_dropSeen:(void (^)(void))done {
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    for (id m in self.videos) { NSString *i = sovString(m, @"itemID"); if (i) [items addObject:i]; }
    sovSeenAmong(items, ^(NSSet<NSString *> *seen) {
        if (seen.count) for (SovPerson *p in self->_people) {
            p.fresh = [p.fresh filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id m, id _) { return ![seen containsObject:sovString(m, @"itemID") ?: @""]; }]];
        }
        done();
    });
}

- (NSArray *)videos {
    NSMutableArray *all = [NSMutableArray array];
    for (SovPerson *p in _people) [all addObjectsFromArray:p.fresh ?: @[]];
    [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) { return [@([sovValue(a, @"createTime") doubleValue]) compare:@([sovValue(b, @"createTime") doubleValue])]; }];
    return all;
}

// AWEVideoModel.duration is in milliseconds. A photo post has none; count ten seconds.
- (double)seconds {
    double s = 0;
    for (id m in self.videos) { double ms = [sovValue(sovValue(m, @"video"), @"duration") doubleValue]; s += ms > 0 && !sovValue(m, @"photoAlbum") ? ms / 1000 : 10; }
    return s;
}

#pragma mark - Playing

- (void)watched:(id)model {
    SovPerson *p = [self p_person:sovString(sovValue(model, @"author"), @"userID")];
    double at = [sovValue(model, @"createTime") doubleValue];
    NSString *item = sovString(model, @"itemID");
    if (!p || !item) return;
    // The oldest comes first, so everything before this one was offered too.
    if (at > p.until) { p.until = at; [self p_save]; }
    p.fresh = [p.fresh filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id m, id _) { return ![sovString(m, @"itemID") isEqual:item]; }]];
}

- (BOOL)play:(UIViewController *)from {
    NSArray *videos = self.videos;
    if (!videos.count) return NO;
    NSMutableSet *who = [NSMutableSet set];
    for (id m in videos) [who addObject:sovString(sovValue(m, @"author"), @"userID") ?: @""];
    double seconds = self.seconds;
    BOOL more = NO;
    for (SovPerson *p in _people) more |= p.more;
    SovereignReel *reel = [SovereignReel play:videos title:@"My people" enterFrom:@"others_homepage" from:from on:nil];
    if (!reel) return NO;
    __weak SovereignPeople *me = self;
    reel.onShown = ^(id model) { [me watched:model]; };
    reel.onEnd = ^SovReelEnd * {
        NSString *line = [NSString stringWithFormat:@"%ld %@ from %ld %@, %@.", (long)videos.count, videos.count == 1 ? @"video" : @"videos", (long)who.count, who.count == 1 ? @"person" : @"people", sovDuration(seconds)];
        // Only the newest of each are asked for.
        if (more) return [[SovReelEnd alloc] initWithTitle:@"That was their newest video" line:[line stringByAppendingString:@" Someone posted more than that. The rest is on their profile."]];
        return [[SovReelEnd alloc] initWithTitle:@"You\u2019re all caught up" line:line];
    };
    return YES;
}
@end

#pragma mark - My people

@implementation SovPeopleScreen {
    UIButton *_big;
    UILabel *_said;
    SovPerson *_now;                  // being asked about
    BOOL _looked;
}

+ (void)presentFrom:(UIViewController *)from {
    [from presentViewController:sovNav([[self alloc] initWithStyle:UITableViewStyleInsetGrouped]) animated:YES completion:nil];
}

- (SovereignPeople *)all { return SovereignPeople.shared; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"My people";
    __weak SovPeopleScreen *me = self;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me dismissViewControllerAnimated:YES completion:nil]; }]];
    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me add]; }]];
    add.accessibilityLabel = @"Add a creator";
    self.navigationItem.leftBarButtonItem = add;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.tableHeaderView = [self p_header];
    [self draw];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed) [self.all stopLooking];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *h = self.tableView.tableHeaderView;
    CGFloat width = self.tableView.bounds.size.width;
    CGSize fit = [h systemLayoutSizeFittingSize:CGSizeMake(width, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    if (fabs(h.frame.size.height - fit.height) < 0.5 && fabs(h.frame.size.width - width) < 0.5) return;
    h.frame = CGRectMake(0, 0, width, fit.height);
    self.tableView.tableHeaderView = h;
}

// The one thing this screen is for, and a line about it.
- (UIView *)p_header {
    __weak SovPeopleScreen *me = self;
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.buttonSize = UIButtonConfigurationSizeLarge;
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.imagePadding = 8;
    _big = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me tapped]; }]];
    [_big.heightAnchor constraintGreaterThanOrEqualToConstant:50].active = YES;
    _said = [UILabel new];
    _said.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _said.adjustsFontForContentSizeCategory = YES;
    _said.textColor = UIColor.secondaryLabelColor;
    _said.numberOfLines = 0;
    _said.textAlignment = NSTextAlignmentCenter;
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[_big, _said]];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 10;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *h = [UIView new];
    [h addSubview:s];
    NSLayoutConstraint *bottom = [s.bottomAnchor constraintEqualToAnchor:h.bottomAnchor constant:-4];
    bottom.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:h.topAnchor constant:16], bottom,
        [s.leadingAnchor constraintEqualToAnchor:h.leadingAnchor constant:20], [s.trailingAnchor constraintEqualToAnchor:h.trailingAnchor constant:-20],
    ]];
    return h;
}

- (void)draw {
    SovereignPeople *all = self.all;
    NSInteger people = (NSInteger)all.people.count, videos = (NSInteger)all.videos.count;
    UIButtonConfiguration *c = _big.configuration;
    c.showsActivityIndicator = NO;
    c.image = nil;
    _big.enabled = YES;
    NSString *said = nil;
    if (!people) {
        c.title = @"Choose a creator";
        said = @"Pick the creators you\u2019d actually miss. You\u2019ll see their new videos, oldest first, and nothing else.";
    } else if (all.looking) {
        c.title = @"Stop";
        c.showsActivityIndicator = YES;
        said = _now ? [NSString stringWithFormat:@"Asking TikTok about %@, %ld of %ld", _now.title, (long)[all.people indexOfObject:_now] + 1, (long)people] : @"Asking TikTok";
    } else if (videos) {
        c.title = [NSString stringWithFormat:@"Play %ld new %@", (long)videos, videos == 1 ? @"video" : @"videos"];
        c.image = [UIImage systemImageNamed:@"play.fill"];
        said = [NSString stringWithFormat:@"%@, oldest first. Playing stops after the last video.", sovDuration(all.seconds)];
    } else {
        c.title = _looked ? @"Check again" : @"Look for new videos";
        NSString *problem = [[all.people valueForKeyPath:@"@distinctUnionOfObjects.problem"] firstObject];
        said = problem ?: (_looked ? @"Nothing new. You\u2019re all caught up." : @"Sovereign only checks with TikTok when you tap this.");
    }
    _big.configuration = c;
    _said.text = said;
    [self.tableView reloadData];
    [self.view setNeedsLayout];
}

- (void)tapped {
    SovereignPeople *all = self.all;
    if (!all.people.count) { [self add]; return; }
    if (all.looking) { [all stopLooking]; _now = nil; [self draw]; return; }
    if (all.videos.count) {
        if (![all play:self]) [self p_say:@"Couldn\u2019t open the list" detail:@"This version of TikTok shows videos differently."];
        return;
    }
    __weak SovPeopleScreen *me = self;
    [all look:^(SovPerson *next, NSInteger done) {
        SovPeopleScreen *s = me;
        if (!s) return;
        s->_now = next;
        [s draw];
    } then:^{
        SovPeopleScreen *s = me;
        if (!s) return;
        s->_now = nil;
        s->_looked = YES;
        [s draw];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [s->_big.configuration.title stringByAppendingFormat:@". %@", s->_said.text]);
    }];
}

- (void)p_say:(NSString *)title detail:(NSString *)detail {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:detail preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)add {
    if ((NSInteger)self.all.people.count >= SovPeopleMost) {
        [self p_say:[NSString stringWithFormat:@"You can add up to %ld people", (long)SovPeopleMost] detail:@"Sovereign has to check with TikTok for each person. To add someone else, swipe to remove a person first."];
        return;
    }
    SovPeoplePicker *picker = [[SovPeoplePicker alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak SovPeopleScreen *me = self;
    picker.picked = ^(SovPerson *p) {
        SovPeopleScreen *s = me;
        if (!s) return;
        [s.all add:p];
        s->_looked = NO;
        [s draw];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

#pragma mark Rows

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.all.people.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return self.all.people.count ? @"When you add someone, you\u2019ll see their videos from the last 7 days, except the ones you\u2019ve already seen. The list stays on your phone." : nil;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"person"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"person"];
    SovPerson *who = self.all.people[p.row];
    UIListContentConfiguration *k = UIListContentConfiguration.valueCellConfiguration;
    k.text = who.title;
    k.secondaryText = who == _now ? @"asking" : who.problem ? @"no answer" : !who.fresh ? nil : !who.fresh.count ? @"nothing new" : [NSString stringWithFormat:@"%ld%@ new", (long)who.fresh.count, who.more ? @"+" : @""];
    k.secondaryTextProperties.color = who.fresh.count ? UIColor.labelColor : UIColor.secondaryLabelColor;
    k.image = [UIImage systemImageNamed:@"person.crop.circle"];
    k.imageProperties.tintColor = UIColor.secondaryLabelColor;
    c.contentConfiguration = k;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.accessibilityLabel = [@[who.title, k.secondaryText ?: @""] componentsJoinedByString:@", "];
    return c;
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)p {
    __weak SovPeopleScreen *me = self;
    SovPerson *who = self.all.people[p.row];
    return [UISwipeActionsConfiguration configurationWithActions:@[[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Remove" handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [me.all stopLooking];
        [me.all remove:who];
        done(YES);
        [me draw];
    }]]];
}
@end

#pragma mark - Choosing

@interface SovPeoplePicker () <UISearchResultsUpdating>
@end

@implementation SovPeoplePicker {
    SovPerson *_here;                               // on screen right now
    NSArray<NSArray *> *_known;                     // @[SovPerson, seconds, videos], from the history
    BOOL _asked;
    UISearchController *_search;
    NSUInteger _turn;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Add a creator";
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    SovPerson *here = [SovPerson personFrom:[SovereignHub currentModel]];
    if (here && ![SovereignPeople.shared has:here.uid]) _here = here;
    if ([SovereignJournal isOn]) {
        _search = [[UISearchController alloc] initWithSearchResultsController:nil];
        _search.searchResultsUpdater = self;
        _search.obscuresBackgroundDuringPresentation = NO;
        _search.searchBar.placeholder = @"Name or @handle";
        self.navigationItem.searchController = _search;
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
        self.definesPresentationContext = YES;
    }
    [self find:@""];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)s { [self find:s.searchBar.text ?: @""]; }

- (void)find:(NSString *)text {
    if (![SovereignJournal isOn]) { _asked = YES; [self.tableView reloadData]; return; }
    NSUInteger turn = ++_turn;
    NSString *t = [[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] stringByReplacingOccurrencesOfString:@"@" withString:@""];
    __weak SovPeoplePicker *me = self;
    // The newest name and handle of each: people change them.
    [SovereignJournal.shared ask:@"SELECT uid, handle, name, sum(seconds), count(*), max(seen) FROM video WHERE uid IS NOT NULL AND seen IS NOT NULL"
                                  " AND (?='' OR instr(lower(ifnull(handle,'')), ?) OR instr(lower(ifnull(name,'')), ?)) GROUP BY uid ORDER BY 4 DESC LIMIT 80"
                            with:@[t, t.lowercaseString, t.lowercaseString] then:^(NSArray<NSArray *> *rows) {
        SovPeoplePicker *s = me;
        if (!s || turn != s->_turn) return;
        NSMutableArray *known = [NSMutableArray array];
        for (NSArray *r in rows) {
            NSString *(^cell)(NSUInteger) = ^NSString *(NSUInteger i) { return [r[i] isKindOfClass:[NSString class]] && [r[i] length] ? r[i] : nil; };
            SovPerson *p = [SovPerson new];
            p.uid = cell(0); p.handle = cell(1); p.name = cell(2);
            if (!p.uid || [SovereignPeople.shared has:p.uid] || (!t.length && [p.uid isEqual:s->_here.uid])) continue;
            [known addObject:@[p, r[3], r[4]]];
        }
        s->_known = known;
        s->_asked = YES;
        [s.tableView reloadData];
    }];
}

- (BOOL)p_showsHere { return _here && !_search.searchBar.text.length; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? self.p_showsHere : (NSInteger)_known.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return s == 0 ? (self.p_showsHere ? @"In the video you\u2019re watching" : nil) : _known.count ? @"Creators you watch the most" : nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0 || !_asked || _known.count) return nil;
    if (![SovereignJournal isOn]) return @"Turn on Remember videos to choose from everyone you\u2019ve watched.";
    return _search.searchBar.text.length ? @"There\u2019s nobody with that name in your watch history. Watch one of their videos in For You, then add them here." : @"There\u2019s nobody in your watch history yet.";
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"person"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"person"];
    NSArray *row = p.section ? _known[p.row] : nil;
    SovPerson *who = row ? row[0] : _here;
    UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration;
    k.text = who.title;
    NSString *handle = who.handle ? [@"@" stringByAppendingString:who.handle] : nil;
    long n = [row[2] longValue];
    NSString *watched = row ? [NSString stringWithFormat:@"%ld %@, %@", n, n == 1 ? @"video" : @"videos", sovDuration([row[1] doubleValue])] : nil;
    k.secondaryText = handle && watched ? [NSString stringWithFormat:@"%@, %@", handle, watched] : handle ?: watched;
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    c.contentConfiguration = k;
    UIImageView *plus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus.circle.fill"]];
    plus.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody scale:UIImageSymbolScaleLarge];
    [plus sizeToFit];
    c.accessoryView = plus;
    c.accessibilityTraits = UIAccessibilityTraitButton;
    c.accessibilityLabel = [@"Add " stringByAppendingString:who.title];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    SovPerson *who = p.section ? _known[p.row][0] : _here;
    if (self.picked) self.picked(who);
    [self.navigationController popViewControllerAnimated:YES];
}
@end
