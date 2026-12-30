#import "SovereignNextPart.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPosts.h"

static NSString *const kOn = @"sov_parts";

@interface SovJournalKeeper (SovNextPart)
+ (void)openCreator:(SovJournalEntry *)entry from:(UIViewController *)from;
@end

#pragma mark - The search

@implementation SovPartSearch

+ (void)find:(NSInteger)wanted of:(id)model then:(void (^)(id, NSArray<SovPartMatch *> *, NSInteger, NSString *))done { [self find:wanted of:model while:nil then:done]; }

+ (void)find:(NSInteger)wanted of:(id)model while:(BOOL (^)(void))still then:(void (^)(id, NSArray<SovPartMatch *> *, NSInteger, NSString *))done {
    NSString *item = sovString(model, @"itemID"), *uid = sovString(sovValue(model, @"author"), @"userID");
    SovereignPosts *posts = SovereignPosts.shared;
    [SovereignPosts knows:uid asLongName:sovString(sovValue(model, @"author"), @"secUserID")];
    BOOL forward = wanted > [SovPart in:sovString(model, @"descriptionString")].number;
    double at = [sovValue(model, @"createTime") doubleValue];
    NSMutableArray *seen = [NSMutableArray array];
    __block NSString *trouble = nil;
    __block BOOL answered = NO;

    // Everything that has come in so far is compared, not only the last answer.
    BOOL (^settled)(NSArray *, NSString *) = ^BOOL(NSArray *list, NSString *problem) {
        if (still && !still()) return YES;              // you went on: ask for nothing more
        if (problem) trouble = problem; else answered = YES;
        for (id m in list) if ([seen indexOfObjectIdenticalTo:m] == NSNotFound) [seen addObject:m];
        SovPartMatch *best = [SovPartFinder find:wanted of:model in:seen].firstObject;
        if (!best.sure) return NO;
        done(best.model, @[], (NSInteger)seen.count, nil);
        return YES;
    };
    void (^last)(NSArray *, id, NSString *) = ^(NSArray *list, id next, NSString *problem) {
        if (settled(list, problem)) return;
        NSArray *maybe = [SovPartFinder find:wanted of:model in:seen];
        if (maybe.count > 5) maybe = [maybe subarrayWithRange:NSMakeRange(0, 5)];
        done(nil, maybe, (NSInteger)seen.count, answered ? nil : trouble);
    };
    dispatch_block_t around = ^{
        [posts around:item of:uid then:^(NSArray *list, id next, NSString *problem) {
            if (settled(list, problem)) return;
            if (forward) [posts of:uid after:at then:last];
            else [posts pageOf:uid before:@((long long)(at * 1000)) then:last];
        }];
    };

    // AWEAwemeModel.playListInfo is a TikTokPlayListInfoModel: playListId, index  @16@0:8.
    // (re/kvc.py looks at classes called AWE.. and TTK.. only, so the name is kept apart.)
    NSString *const number = @"playListId";
    id list = sovValue(model, @"playListInfo");
    NSString *playlist = sovString(list, number);
    if (!playlist) { around(); return; }
    [posts playlist:playlist of:uid from:sovInteger(list, @"index") - 3 then:^(NSArray *all, id next, NSString *problem) {
        if (settled(all, problem)) return;
        // Not numbered, but right behind this one in a list its maker put in order.
        NSUInteger here = [all indexOfObjectPassingTest:^BOOL(id m, NSUInteger i, BOOL *stop) { return [sovString(m, @"itemID") isEqual:item]; }];
        if (forward && here != NSNotFound && here + 1 < all.count && ![SovPart in:sovString(all[here + 1], @"descriptionString")]) {
            done(all[here + 1], @[], (NSInteger)all.count, nil);
            return;
        }
        around();
    }];
}
@end

#pragma mark - On the video

@interface SovereignNextPart ()
@property (nonatomic, weak) UIViewController *page;
@property (nonatomic, strong) id model;
@property (nonatomic, strong) SovPart *part;
@property (nonatomic, strong) SovPartPill *pill;
@property (nonatomic) NSUInteger turn;              // of the search that may still answer
@property (nonatomic) NSInteger missed;             // the number that was not found, 0 if none
@property (nonatomic) NSInteger looked;
@end

@implementation SovereignNextPart

+ (instancetype)shared {
    static SovereignNextPart *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES}];
    [SovereignHub addAction:@"Next part" symbol:@"forward.end" order:12 visible:^BOOL {
        return [SovereignManager on:kOn] && [self partOf:[SovereignHub currentModel]].next > 0;
    } handler:^(id model, UIViewController *from) {
        SovereignNextPart *me = [self shared];
        SovPart *part = [self partOf:model];
        if (!part.next) return;
        if (me.model != model) { [me p_clear]; me.model = model; me.part = part; }
        [me look:part.next from:from];
    }];
}

+ (NSDictionary *)row {
    return @{@"key": kOn, @"title": @"Find the next part of a video", @"detail": @"Adds a small button to videos that say \u201Cpart 1\u201D, \u201C2 of 5\u201D or \u201Cday 3\u201D. Sovereign only looks for the next part when you tap the button.",
             @"was": @"part 2 series episode", @"keep": @YES};
}

+ (SovPart *)partOf:(id)model {
    if (!sovIsVideo(model) || sovIsLive(model) || sovBool(model, @"isAds")) return nil;
    return [SovPart in:sovString(model, @"descriptionString")];
}

#pragma mark Coming and going

- (void)shown:(UIViewController *)page {
    // TikTok says this again when you come back from another screen.
    if (self.pill.superview && page == self.page && sovValue(page, @"model") == self.model && [SovereignManager on:kOn]) return;
    [self p_clear];
    if (![SovereignManager on:kOn] || [SovereignListen on]) return;
    id model = sovValue(page, @"model");
    if (!sovIsVideo(model) || sovIsLive(model) || sovBool(model, @"isAds")) return;
    NSString *caption = sovString(model, @"descriptionString");
    if (!caption) return;
    self.page = page;
    self.model = model;
    __weak UIViewController *weakPage = page;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        SovPart *part = [SovPart in:caption];
        if (!part.next) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.model == model && self.page && self.page == weakPage) [self show:model part:part on:weakPage];
        });
    });
}

- (void)gone:(UIViewController *)page { if (page == self.page) [self p_clear]; }

- (void)p_clear {
    if (self.pill) {
        [self.pill removeFromSuperview];
        self.pill = nil;
    }
    if (self.turn && SovereignPosts.shared.busy) self.turn++;     // an answer for a video that is gone opens nothing
    self.page = nil;
    self.model = nil;
    self.part = nil;
    self.missed = 0;
}

- (void)show:(id)model part:(SovPart *)part on:(UIViewController *)page {
    UIView *host = page.viewIfLoaded;
    if (!host.window) return;
    self.page = page;
    self.model = model;
    self.part = part;
    self.missed = 0;
    SovPartPill *pill = [SovPartPill buttonWithType:UIButtonTypeCustom];
    [pill addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    pill.menu = [self p_menu];                       // on a long press
    [self.pill removeFromSuperview];
    self.pill = pill;
    [host addSubview:pill];
    // Under TikTok's tabs, or the search field of a video opened from somewhere. The
    // Sovereign button keeps to the edges.
    CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
    [NSLayoutConstraint activateConstraints:@[
        [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [pill.topAnchor constraintEqualToAnchor:host.topAnchor constant:host.window.safeAreaInsets.top + 52 - (above > 0 && above < 150 ? above : 0)],
        [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
    ]];
    [self p_idle];
    pill.alpha = 0;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ pill.alpha = 1; } completion:nil];
}

- (NSString *)p_name:(NSInteger)number { return [self.part nameOf:number]; }
- (NSString *)p_small:(NSInteger)number { return [self p_name:number].lowercaseString; }
- (void)p_idle { [self.pill showText:[self p_name:self.part.next] spoken:[@"Find " stringByAppendingString:[self p_small:self.part.next]] busy:NO]; }

- (UIMenu *)p_menu {
    __weak SovereignNextPart *me = self;
    NSMutableArray *items = [NSMutableArray array];
    if (self.part.number > 1) {
        [items addObject:[UIAction actionWithTitle:[@"Start at " stringByAppendingString:[self p_small:1]] image:[UIImage systemImageNamed:@"backward.end"] identifier:nil
                                           handler:^(UIAction *a) { [me look:1 from:me.page]; }]];
    }
    [items addObject:[UIAction actionWithTitle:@"Open their profile" image:[UIImage systemImageNamed:@"person.crop.circle"] identifier:nil handler:^(UIAction *a) { [me p_profile]; }]];
    return [UIMenu menuWithTitle:@"" children:items];
}

#pragma mark Looking

- (void)tapped {
    if (SovereignPosts.shared.busy && self.turn && !self.missed) return;    // it is looking
    if (self.missed) [self p_sorry:nil from:self.page];
    else [self look:self.part.next from:self.page];
}

- (void)look:(NSInteger)wanted from:(UIViewController *)from {
    id model = self.model;
    if (!model || wanted < 1) return;
    self.missed = 0;
    NSUInteger turn = ++self.turn;
    NSString *busy = [@"Looking for " stringByAppendingString:[self p_small:wanted]];
    [self.pill showText:busy spoken:busy busy:YES];
    __weak UIViewController *weakFrom = from;
    [SovPartSearch find:wanted of:model while:^BOOL { return turn == self.turn; } then:^(id found, NSArray<SovPartMatch *> *maybe, NSInteger looked, NSString *problem) {
        if (turn != self.turn) return;
        self.looked = looked;
        UIViewController *from = weakFrom ?: self.page;
        [self p_idle];
        if (found) { [self p_open:found from:from]; return; }
        if (maybe.count) {
            UIViewController *sheet = [SovPartChoices sheetFor:[self p_small:wanted] of:model among:maybe picked:^(id picked) { [self p_open:picked from:from]; }];
            [[self p_top:from] presentViewController:sheet animated:YES completion:nil];
            return;
        }
        self.missed = wanted;
        NSString *none = [NSString stringWithFormat:@"No %@ found", [self p_small:wanted]];
        [self.pill showText:none spoken:none busy:NO];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, none);
        if (!self.pill || problem) [self p_sorry:problem from:from];
    }];
}

- (UIViewController *)p_top:(UIViewController *)from {
    UIViewController *top = from.viewIfLoaded.window.rootViewController ?: from;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

- (void)p_sorry:(NSString *)problem from:(UIViewController *)from {
    NSInteger wanted = self.missed ?: self.part.next;
    NSString *who = sovString(sovValue(self.model, @"author"), @"customID");
    NSString *told = problem ?: [NSString stringWithFormat:@"Sovereign checked %ld posts around this video. The next part might not be out yet, or the caption might not say which part it is.", (long)self.looked];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"No %@ found", [self p_small:wanted]] message:told preferredStyle:UIAlertControllerStyleAlert];
    __weak SovereignNextPart *me = self;
    [a addAction:[UIAlertAction actionWithTitle:who ? [@"Open @" stringByAppendingString:who] : @"Open their profile" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [me p_profile]; }]];
    if (problem) [a addAction:[UIAlertAction actionWithTitle:@"Check again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [me look:wanted from:from]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [[self p_top:from] presentViewController:a animated:YES completion:nil];
}

static SovJournalEntry *sovEntry(id model) {
    SovJournalEntry *e = [SovJournalEntry new];
    e.item = sovString(model, @"itemID");
    e.uid = sovString(sovValue(model, @"author"), @"userID");
    e.handle = sovString(sovValue(model, @"author"), @"customID");
    e.photo = sovValue(model, @"photoAlbum") != nil;
    return e;
}

// TikTok's own address for a video, the way a notice opens one.
- (void)p_open:(id)model from:(UIViewController *)from {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [SovJournalKeeper open:sovEntry(model) from:from];
}
- (void)p_profile {
    if (self.model) [SovJournalKeeper openCreator:sovEntry(self.model) from:self.page];
}
@end

#pragma mark - The pill

@implementation SovPartPill {
    UIView *_back;
    UILabel *_text;
    UIImageView *_mark;
    UIActivityIndicatorView *_wheel;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;          // a video page is always dark
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    back.clipsToBounds = YES;
    _back = back;
    _text = [UILabel new];
    _text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _text.adjustsFontForContentSizeCategory = YES;
    _text.textColor = UIColor.whiteColor;
    _text.adjustsFontSizeToFitWidth = YES;
    _text.minimumScaleFactor = 0.6;
    _mark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _mark.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote scale:UIImageSymbolScaleMedium];
    _mark.tintColor = UIColor.secondaryLabelColor;
    _wheel = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _wheel.color = UIColor.whiteColor;
    _wheel.transform = CGAffineTransformMakeScale(0.8, 0.8);
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_wheel, _text, _mark]];
    row.spacing = 6;
    row.alignment = UIStackViewAlignmentCenter;
    [_mark setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    for (UIView *v in @[back, row]) {
        v.userInteractionEnabled = NO;
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:v];
    }
    // 32 pt to look at, 44 to touch.
    [NSLayoutConstraint activateConstraints:@[
        [back.topAnchor constraintEqualToAnchor:self.topAnchor constant:6], [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [row.topAnchor constraintGreaterThanOrEqualToAnchor:back.topAnchor constant:4], [row.centerYAnchor constraintEqualToAnchor:back.centerYAnchor],
        [row.leadingAnchor constraintEqualToAnchor:back.leadingAnchor constant:14], [row.trailingAnchor constraintEqualToAnchor:back.trailingAnchor constant:-12],
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    self.isAccessibilityElement = YES;
    return self;
}
- (void)showText:(NSString *)text spoken:(NSString *)spoken busy:(BOOL)busy {
    self.accessibilityLabel = spoken;
    _text.text = text;
    _mark.hidden = busy;
    _wheel.hidden = !busy;
    if (busy) [_wheel startAnimating]; else [_wheel stopAnimating];
}
- (void)layoutSubviews { [super layoutSubviews]; _back.layer.cornerRadius = _back.bounds.size.height / 2; }
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; self.alpha = on ? 0.6 : 1; }
@end

#pragma mark - Which one?

@implementation SovPartChoices {
    NSString *_name;
    double _at;
    NSArray<SovPartMatch *> *_maybe;
    void (^_picked)(id);
}

+ (UIViewController *)sheetFor:(NSString *)name of:(id)model among:(NSArray<SovPartMatch *> *)maybe picked:(void (^)(id))picked {
    SovPartChoices *c = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped];
    c->_name = [name copy];
    c->_at = [sovValue(model, @"createTime") doubleValue];
    c->_maybe = [maybe copy];
    c->_picked = [picked copy];
    UINavigationController *nav = sovNav(c);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    sovHalfSheet(nav);
    return nav;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [NSString stringWithFormat:@"Which is %@?", _name];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

static NSString *sovGap(double seconds) {
    double days = fabs(seconds) / 86400;
    NSString *n = days < 1.0 / 24 ? [NSString stringWithFormat:@"%ld min", MAX(1L, lround(days * 1440))]
                : days < 1 ? [NSString stringWithFormat:@"%ld h", lround(days * 24)]
                : lround(days) == 1 ? @"1 day" : [NSString stringWithFormat:@"%ld days", lround(days)];
    return [NSString stringWithFormat:@"Posted %@ %@", n, seconds < 0 ? @"before this one" : @"after this one"];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)_maybe.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return @"Sovereign isn\u2019t sure about any of these. The best guess is at the top."; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"post"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"post"];
    id m = _maybe[p.row].model;
    UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration;
    k.text = sovString(m, @"descriptionString") ?: @"No caption";
    k.textProperties.numberOfLines = 3;
    k.secondaryText = sovGap([sovValue(m, @"createTime") doubleValue] - _at);
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    k.textToSecondaryTextVerticalPadding = 4;
    c.contentConfiguration = k;
    c.accessibilityTraits = UIAccessibilityTraitButton;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    id m = _maybe[p.row].model;
    void (^picked)(id) = _picked;
    [self dismissViewControllerAnimated:YES completion:^{ if (picked) picked(m); }];
}
@end
