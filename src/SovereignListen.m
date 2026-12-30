#import "SovereignListen.h"
#import "SovereignAdvance.h"
#import "SovereignCalm.h"
#import "SovereignGood.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"
#import "SovereignVoice.h"
#import <objc/message.h>
#import <stdatomic.h>

// Why the screen has to stay on (48.3.0, read in the binary, not tried on a phone):
//   -[TTKAudioPanelService handleLoop] is where TikTok decides what follows when a video
//   ends in the background. It asks the page for its -playMode, and For You answers 2,
//   "once, then pause" (AWENewFeedTableViewController, unless picture in picture is on).
//   For You has a -selectNextItem, but only the player for collections calls one. It ends
//   in -scrollToNextBackgroundVideo, which moves the table without animation. iOS reports
//   no end for such a scroll, and that report (_onScrollDidEnd) is where TikTok makes the
//   next video the current one. So nothing here moves the feed while TikTok is not in front.

static NSString *const kListen = @"sov_player_listen";
static const double kTalking = 0.7;             // from here on it is mostly talking
static const NSUInteger kFewest = 2;            // videos a page keeps although they talk less
static const double kSome = 0.3;                // but this much at least
static const NSInteger kInARow = 8;             // skipped on screen before one may stay
static const NSTimeInterval kAway = 30 * 60;    // gone this long, and it was not meant to go on

static atomic_bool sovListening;

@interface SovereignAdvance (SovListen)
- (void)p_next:(UIViewController *)page;        // to the next video, unless something wants to stay
@end

@interface SovereignListen ()
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic, strong) SovListenPill *pill;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSDate *until, *left;     // left: when TikTok stopped being in front
@property (nonatomic, readwrite) BOOL ending;
@property (nonatomic) BOOL elsewhere;                   // the last video that came up was not in For You
@property (nonatomic) NSInteger misses;                 // videos in a row that are not mostly talking
@property (nonatomic, copy) NSString *lastShown;
@property (nonatomic) NSInteger waits;                  // looks since time was up, with nothing playing
@property (nonatomic) NSUInteger touched;               // touches when time was up
@end

@implementation SovereignListen

+ (instancetype)shared {
    static SovereignListen *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) _clock = ^{ return [NSDate date]; };
    return self;
}

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kListen: @YES}];
    SovereignListen *me = [self shared];
    // One of the two, never both.
    [SovereignHub addAction:@"Listen" symbol:@"waveform" order:45
                    visible:^BOOL { return [SovereignManager on:kListen] && ![SovereignListen on] && !me.ending; }
                    handler:^(id model, UIViewController *from) { [from presentViewController:[SovListenChoices sheet] animated:YES completion:nil]; }];
    [SovereignHub addAction:@"Turn off Listen" symbol:@"stop.circle" order:45 visible:^BOOL { return [SovereignListen on] || me.ending; }
                    handler:^(id model, UIViewController *from) { [me stop]; }];
    [SovereignRegistry addSection:@"Listen" rows:@[
        @{@"key": kListen, @"title": @"Listen", @"detail": @"In the Sovereign menu. Plays videos with a lot of talking, one after another."},
        [SovereignVoice row],
    ]];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:me selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(covered) name:SovSessionCoverNotification object:nil];
    [nc addObserver:me selector:@selector(willResign) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(didActivate) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:me selector:@selector(draw) name:SovVoiceChangedNotification object:nil];
}

// The switch is asked too, so that turning it off, or Sovereign as a whole, ends it.
+ (BOOL)on { return atomic_load(&sovListening) && [SovereignManager on:kListen]; }
+ (BOOL)playsOnce { return [self on] && ![self shared].elsewhere; }

#pragma mark - Which videos

// TikTok measures the sound of a video and sends the result with it:
// AWEVideoMetaModel.volumeInfo, JSON as text, {"Metrics": {"AEDInfo": {"SpeechRatio": 0.82,
// "MusicRatio": 0.91, ..}}}. On 12 of the 13 videos of the first map. The ratios overlap:
// talking over music has both.
+ (double)speechIn:(id)model {
    NSData *d = [sovString(sovValue(sovValue(model, @"video"), @"meta"), @"volumeInfo") dataUsingEncoding:NSUTF8StringEncoding];
    id v = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    for (NSString *key in @[@"Metrics", @"AEDInfo", @"SpeechRatio"]) v = [v isKindOfClass:[NSDictionary class]] ? v[key] : nil;
    double x = [v isKindOfClass:[NSNumber class]] || ([v isKindOfClass:[NSString class]] && [v length]) ? [v doubleValue] : -1;
    return isfinite(x) && x >= 0 && x <= 1 ? x : -1;
}

// What it is worth to somebody who is not looking. Below zero: nothing at all. Photo
// posts and LIVEs have no end, and a card is not a video.
static double sovWorth(id model) {
    if (!sovIsVideo(model) || sovIsLive(model) || sovValue(model, @"photoAlbum")) return -1;
    double speech = [SovereignListen speechIn:model];
    return speech < 0 ? 0.5 : speech;           // not measured: could be either
}

static SovereignReason *sovWhy(void) { return [SovereignReason text:@"You\u2019re using Listen, and this video doesn\u2019t have much talking" source:@"feed.listen"]; }

// The videos that may stay although they are not mostly talking.
static NSMutableSet<NSString *> *sovAllowed(void) {
    static NSMutableSet *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NSMutableSet set]; });
    return s;
}
static BOOL sovIsAllowed(NSString *item) { @synchronized (sovAllowed()) { return item && [sovAllowed() containsObject:item]; } }

+ (void)chooseFrom:(NSMutableArray *)page dropped:(NSMutableArray *)dropped {
    if (![self on]) return;
    Class aweme = NSClassFromString(@"AWEAwemeModel");
    NSMutableArray<NSArray *> *rest = [NSMutableArray array];     // @[model, worth]
    NSUInteger talking = 0;
    for (id m in page) {
        if (![m isKindOfClass:aweme]) continue;
        double worth = sovWorth(m);
        if (worth >= kTalking) talking++; else [rest addObject:@[m, @(worth)]];
    }
    [rest sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    for (NSArray *r in rest) {
        // Something that plays before something that does not, and that only if there is nothing else.
        // Music alone stays only so that the page is not empty, and is skipped when it comes up:
        // on the phone whole pages had no talking in them, and three songs of each stayed.
        BOOL some = [r[1] doubleValue] >= kSome;
        BOOL stays = some ? talking < kFewest : talking == 0;
        if (stays) {
            talking++;
            NSString *item = some ? sovString(r[0], @"itemID") : nil;
            if (item) @synchronized (sovAllowed()) { [sovAllowed() addObject:item]; }
            continue;
        }
        [page removeObjectIdenticalTo:r[0]];
        [dropped addObject:@[r[0], sovWhy()]];
    }
}

+ (SovereignReason *)reasonToSkip:(id)model {
    if (![self on] || !model || sovIsAllowed(sovString(model, @"itemID"))) return nil;
    double worth = sovWorth(model);
    if (worth >= 0 && (worth >= kTalking || [self speechIn:model] < 0)) return nil;
    NSInteger misses = [self shared].misses;
    return misses && misses % (kInARow + 1) == 0 ? nil : sovWhy();   // enough of that: let one stay
}

- (void)shown:(NSNotification *)n {
    self.elsewhere = ![n.userInfo[@"forYou"] boolValue];
    NSString *item = sovString(n.userInfo[@"model"], @"itemID");
    if (self.elsewhere || ![SovereignListen on] || [item isEqualToString:self.lastShown]) return;   // the same one: back from another screen
    self.lastShown = item;
    self.misses = sovWorth(n.userInfo[@"model"]) >= kTalking ? 0 : self.misses + 1;
}

#pragma mark - Starting and stopping

- (void)startFor:(NSInteger)minutes {
    if ([SovereignGood on]) [[SovereignGood shared] stop];
    [self p_finish];
    @synchronized (sovAllowed()) { [sovAllowed() removeAllObjects]; }
    self.until = minutes > 0 ? [self.clock() dateByAddingTimeInterval:minutes * 60] : nil;
    self.misses = self.waits = 0;
    self.lastShown = nil;
    self.left = nil;
    self.elsewhere = NO;                        // the menu it starts from is only there on For You
    atomic_store(&sovListening, true);
    // The video on screen may be waiting for a tap, or started without sound.
    id player = [SovereignPlayer shared].player;
    if ([SovereignManager on:@"sov_persistentMute"] && [player respondsToSelector:@selector(setMuted:)]) ((void (*)(id, SEL, BOOL))objc_msgSend)(player, @selector(setMuted:), NO);
    if ([SovereignManager on:@"sov_autoplayOff"] && player && ![[SovereignPlayer shared].player isPlaying]) [[SovereignPlayer shared].player play];
    if (self.feed) [[SovereignAdvance shared] onPage:self.feed];     // it looks for LIVEs, which do not say they are there
    // Default run loop mode: it does not fire while a finger is scrolling.
    __weak SovereignListen *weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *t) { [weakSelf ticked]; }];
    self.timer.tolerance = 0.5;
    [self draw];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self performSelector:@selector(p_firstLook) withObject:nil afterDelay:0.6];
}

// The video you start on may be nothing to listen to.
- (void)p_firstLook {
    UIViewController *feed = self.feed;
    if (feed && [SovereignListen reasonToSkip:sovValue(feed, @"currentAweme")]) [[SovereignAdvance shared] p_next:feed];
}

- (void)stop {
    if (self.ending) [[SovereignPlayer shared] cancelSleep];
    [self p_finish];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Listen is off");
}

- (void)p_finish {
    atomic_store(&sovListening, false);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_firstLook) object:nil];
    self.ending = NO;
    self.until = nil;
    [self.timer invalidate];
    self.timer = nil;
    [self draw];
}

- (void)ticked {
    if (self.ending) {
        SovereignPlayer *player = [SovereignPlayer shared];
        if (player.sleep == SovSleepEndOfVideo) return;
        // Paused at the end, or you moved on to something else. If the feed moved by itself
        // the player forgot about it, and nobody is there to pause it.
        if (!self.elsewhere && [player.player isPlaying] && [SovereignAdvance shared].touches == self.touched) [player sleepAtEndOfVideo];
        else [self p_finish];
        return;
    }
    if (![SovereignListen on]) { [self p_finish]; return; }
    if (self.until && [self.until timeIntervalSinceDate:self.clock()] <= 0) [self p_timeUp];
    else [self draw];
}

// The video that is playing may end, then it is quiet. The player's own sleep timer does
// that part, and turns the sound down on the way.
- (void)p_timeUp {
    SovereignPlayer *player = [SovereignPlayer shared];
    if (self.elsewhere) { [self p_finish]; return; }
    if (![player.player isPlaying] && ++self.waits < 6) return;     // still loading, or between two videos: look again
    if (![player.player isPlaying]) { [self p_finish]; return; }
    self.touched = [SovereignAdvance shared].touches;
    atomic_store(&sovListening, false);
    self.ending = YES;
    [player sleepAtEndOfVideo];
    [self draw];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Time\u2019s up. TikTok pauses after this video");
}

- (void)willResign { self.left = self.clock(); }
- (void)didActivate {
    NSDate *left = self.left, *now = self.clock();
    self.left = nil;
    if (![SovereignListen on] || !left) return;
    // Somebody is looking at the phone now. Do not meet them with a pause.
    if ([now timeIntervalSinceDate:left] > kAway || (self.until && [self.until compare:now] != NSOrderedDescending)) [self p_finish];
}

// A session that ran out lays its card over the feed: that is the end of this as well.
- (void)covered {
    if (![SovereignListen on] && !self.ending) return;
    for (UIView *v in self.feed.viewIfLoaded.subviews) if ([v isKindOfClass:[SovSessionEndCard class]] || [v isKindOfClass:[SovCalmCard class]]) { [self p_finish]; return; }
}

#pragma mark - The pill

- (void)feedAppeared:(UIViewController *)feed {
    Class forYou = NSClassFromString(@"AWEHotListDataController");
    if (!forYou || ![sovValue(feed, @"dataController") isKindOfClass:forYou]) return;
    self.feed = feed;
    [self draw];
}

- (NSInteger)p_minutesLeft { return MAX(1, (NSInteger)ceil([self.until timeIntervalSinceDate:self.clock()] / 60)); }

- (void)draw {
    SovereignVoice *voice = [SovereignVoice shared];
    [voice listening:self.ending || [SovereignListen on] on:self.feed];
    UIView *host = self.feed.viewIfLoaded;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    SovListenPill *pill = self.pill;
    if (!host.window || !(self.ending || [SovereignListen on])) {
        if (!pill) return;
        self.pill = nil;
        pill.userInteractionEnabled = NO;
        [UIView animateWithDuration:0.25 animations:^{ pill.alpha = 0; } completion:^(BOOL done) { [pill removeFromSuperview]; }];
        return;
    }
    if (pill.superview != host) {
        [pill removeFromSuperview];
        self.pill = pill = [SovListenPill buttonWithType:UIButtonTypeCustom];
        [pill addTarget:self action:@selector(stop) forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:pill];
        // Under TikTok's tabs, in the middle: the Sovereign button keeps to the edges.
        CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
        [NSLayoutConstraint activateConstraints:@[
            [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:host.topAnchor constant:host.window.safeAreaInsets.top + 52 - (above > 0 && above < 150 ? above : 0)],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
        ]];
        pill.alpha = 0;
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ pill.alpha = 1; } completion:nil];
    }
    if (voice.note) {
        [pill showText:voice.note spoken:voice.note symbol:voice.open ? @"mic.fill" : @"mic.slash.fill"];
    } else if (self.ending) {
        [pill showText:@"Stopping after this video" spoken:@"TikTok pauses after this video" symbol:@"moon.zzz"];
    } else if (self.until) {
        long m = self.p_minutesLeft;
        [pill showText:[NSString stringWithFormat:@"Listening, %ld min", m] spoken:[NSString stringWithFormat:@"Listening, %ld %@ left", m, m == 1 ? @"minute" : @"minutes"] symbol:voice.open ? @"mic.fill" : @"waveform"];
    } else {
        [pill showText:@"Listening" spoken:@"Listening" symbol:voice.open ? @"mic.fill" : @"waveform"];
    }
}
@end

@implementation SovListenPill {
    UIView *_back;
    UIImageView *_symbol, *_cross;
    UILabel *_text;
}
- (void)setOpens:(BOOL)opens {
    _opens = opens;
    _cross.image = [UIImage systemImageNamed:opens ? @"chevron.right" : @"xmark.circle.fill"];
    _cross.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:opens ? UIFontTextStyleCaption1 : UIFontTextStyleSubheadline];
    self.accessibilityHint = opens ? @"Shows the words in this video" : @"Goes back to your normal feed";
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;     // the feed is always dark
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    UIVisualEffectView *back = _back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    back.clipsToBounds = YES;
    UIImageSymbolConfiguration *(^size)(UIFontTextStyle) = ^(UIFontTextStyle style) { return [UIImageSymbolConfiguration configurationWithTextStyle:style scale:UIImageSymbolScaleMedium]; };
    _symbol = [UIImageView new];
    _symbol.preferredSymbolConfiguration = size(UIFontTextStyleSubheadline);
    _symbol.tintColor = UIColor.whiteColor;
    _text = [UILabel new];
    _text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _text.adjustsFontForContentSizeCategory = YES;
    _text.textColor = UIColor.whiteColor;
    _text.adjustsFontSizeToFitWidth = YES;
    _text.minimumScaleFactor = 0.6;
    UIImageView *cross = _cross = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"xmark.circle.fill"]];
    cross.preferredSymbolConfiguration = size(UIFontTextStyleSubheadline);
    cross.tintColor = UIColor.secondaryLabelColor;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_symbol, _text, cross]];
    row.spacing = 7;
    row.alignment = UIStackViewAlignmentCenter;
    for (UIView *v in @[_symbol, cross]) [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    for (UIView *v in @[back, row]) {
        v.userInteractionEnabled = NO;
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:v];
    }
    // 34 pt to look at, 44 to touch.
    [NSLayoutConstraint activateConstraints:@[
        [back.topAnchor constraintEqualToAnchor:self.topAnchor constant:5], [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-5],
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [row.topAnchor constraintGreaterThanOrEqualToAnchor:back.topAnchor constant:5], [row.centerYAnchor constraintEqualToAnchor:back.centerYAnchor],
        [row.leadingAnchor constraintEqualToAnchor:back.leadingAnchor constant:12], [row.trailingAnchor constraintEqualToAnchor:back.trailingAnchor constant:-9],
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    self.isAccessibilityElement = YES;
    self.accessibilityHint = @"Goes back to your normal feed";
    return self;
}
- (void)showText:(NSString *)text spoken:(NSString *)spoken symbol:(NSString *)symbol {
    self.accessibilityLabel = spoken;
    _symbol.image = [UIImage systemImageNamed:symbol];
    if (![_text.text isEqual:text]) _text.text = text;
}
- (void)layoutSubviews { [super layoutSubviews]; _back.layer.cornerRadius = _back.bounds.size.height / 2; }
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; self.alpha = on ? 0.6 : 1; }
@end

#pragma mark - For how long

@implementation SovListenChoices

static NSArray<NSArray *> *sovTimes(void) { return @[@[@"Until I turn it off", @0], @[@"10 minutes", @10], @[@"30 minutes", @30], @[@"1 hour", @60]]; }

+ (UIViewController *)sheet {
    UINavigationController *nav = sovNav([[self alloc] initWithStyle:UITableViewStyleInsetGrouped]);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    sovHalfSheet(nav);
    return nav;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Listen";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s ? 1 : (NSInteger)sovTimes().count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return s ? nil : @"How long to listen"; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s) return [SovereignVoice shared].problem ?: @"You can say \u201Cnext\u201D, \u201Cback\u201D, \u201Cpause\u201D or \u201Cplay\u201D. Your mic is only on while you use Listen without headphones. Your phone understands the words by itself, and nothing gets sent.";
    return @"For You only plays videos with a lot of talking, and it plays each one once. Leave your screen on. If you turn it off, TikTok won\u2019t go to the next video.";
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *k = UIListContentConfiguration.cellConfiguration;
    if (p.section) {
        k.text = @"Voice commands";
        k.image = [UIImage systemImageNamed:@"mic"];
        c.contentConfiguration = k;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *s = [UISwitch new];
        s.on = [SovereignVoice on];
        s.accessibilityLabel = k.text;
        [s addTarget:self action:@selector(voiceSwitched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = s;
        return c;
    }
    k.text = sovTimes()[p.row][0];
    k.image = [UIImage systemImageNamed:p.row ? @"timer" : @"infinity"];
    c.contentConfiguration = k;
    c.accessibilityTraits = UIAccessibilityTraitButton;
    return c;
}
- (void)voiceSwitched:(UISwitch *)s {
    __weak SovListenChoices *weakSelf = self;
    [[SovereignVoice shared] turnOn:s.on then:^(NSString *problem) {
        [weakSelf.tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationAutomatic];
    }];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    if (p.section) return;
    NSInteger minutes = [sovTimes()[p.row][1] integerValue];
    [self dismissViewControllerAnimated:YES completion:^{ [[SovereignListen shared] startFor:minutes]; }];
}
@end
