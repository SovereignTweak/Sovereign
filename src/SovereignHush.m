#import "SovereignMoments.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignListen.h"
#import "SovereignLock.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>

// Where the sound is turned down (48.3.0, read in the binary):
//   Every video, sound and LIVE ends in a TTKMainOwnPlayer. -setVolume: keeps the number and
//   uses it when the video is prepared, so it holds from the first moment. TikTok calls it
//   once for each player it makes: once per video in the map of the phone.
//   Not used: AWEGlobalMuteManagerProtocol's volume reduction, made for calls inside TikTok.
//   While that is on, TikTok neither pauses for a phone call nor when you leave.

static NSString *const kHush = @"sov_player_hush";
static const double kQuiet = 0.15;                  // of the volume it would have: about a third as loud
static const NSTimeInterval kAway = 5 * 60;         // gone this long, coming back is opening it
static const NSTimeInterval kSameTap = 0.45;        // a double tap is two of these
static const NSTimeInterval kSignText = 5;

static _Atomic(double) sovScale = 1;
static char kTheirs;                                // on a player: the volume TikTok wanted

@protocol SovVolume <NSObject>
- (void)setVolume:(double)volume;                   // TTKMainOwnPlayer, v24@0:8d16
- (id)commonStorage;                                // +[AWEStorage commonStorage], @16@0:8
@end

@interface SovereignHush () <UIGestureRecognizerDelegate>
@property (nonatomic, readwrite) SovHush level;
@property (nonatomic, weak) UIViewController *page;
@property (nonatomic, strong) SovHushSign *sign;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, strong) NSTimer *rise;
@property (nonatomic) BOOL started, watchesKeys, kept;      // kept: the last tap was for the sound
@property (nonatomic) NSTimeInterval leftAt, tappedAt;
@end

@implementation SovereignHush

+ (instancetype)shared {
    static SovereignHush *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _tappedAt = -1;
    _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
    // Headphones, a car, AirPlay and Bluetooth speakers are all "not the phone's own speaker".
    _outLoud = ^BOOL {
        for (AVAudioSessionPortDescription *port in AVAudioSession.sharedInstance.currentRoute.outputs)
            if (![@[AVAudioSessionPortBuiltInSpeaker, AVAudioSessionPortBuiltInReceiver] containsObject:port.portType]) return NO;
        return YES;
    };
    return self;
}

+ (NSDictionary *)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kHush: @(SovHushOff)}];
    SovereignHush *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_launched) name:UIApplicationDidFinishLaunchingNotification object:nil];
    [nc addObserver:me selector:@selector(p_active) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_left) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:me selector:@selector(p_returns) name:UIApplicationWillEnterForegroundNotification object:nil];
    [nc addObserver:me selector:@selector(p_route) name:AVAudioSessionRouteChangeNotification object:nil];
    return @{@"key": kHush, @"title": @"Start TikTok quietly", @"default": @(SovHushOff), @"was": @"mute muted silent blast loud launch open speaker headphones",
             @"choices": @[@[@"Off", @(SovHushOff)], @[@"Quiet", @(SovHushQuiet)], @[@"Muted", @(SovHushMuted)]],
             @"detail": @"TikTok opens with the volume low on your phone\u2019s speaker until you tap the video. With headphones, nothing changes."};
}

#pragma mark - Volume

static NSHashTable *sovPlayers(void) {              // inside @synchronized (sovPlayers()) only
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

+ (double)volume:(double)volume for:(id)player {
    if (!player) return volume;
    double scale = atomic_load(&sovScale);
    // Whoever copies the volume of one player to the next copies ours. That is no wish.
    double before = [objc_getAssociatedObject(player, &kTheirs) ?: @1 doubleValue];
    if (scale < 1 && volume < before && fabs(volume - before * scale) < 1e-6) volume = before;
    objc_setAssociatedObject(player, &kTheirs, @(volume), OBJC_ASSOCIATION_RETAIN);
    @synchronized (sovPlayers()) { [sovPlayers() addObject:player]; }
    return volume * scale;
}

- (void)p_scale:(double)scale {
    atomic_store(&sovScale, scale);
    NSArray *players;
    @synchronized (sovPlayers()) { players = sovPlayers().allObjects; }
    for (id<SovVolume> p in players) {
        NSNumber *theirs = objc_getAssociatedObject(p, &kTheirs);
        if (theirs) [p setVolume:theirs.doubleValue];      // through the hook, which scales it
    }
}

#pragma mark - Opening

- (void)p_launched { [self openedFresh:YES]; }
- (void)p_active {
    // iOS can start TikTok long before you open it. The headphones of then do not count.
    if (!self.started) { self.started = YES; [self openedFresh:YES]; }
    if (!self.level) return;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) if ([scene isKindOfClass:[UIWindowScene class]])
        for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) [self p_feelTapsIn:w];
}
- (void)p_left { self.leftAt = self.clock(); }
// Not when it went on playing meanwhile, with the screen off: that you were hearing.
- (void)p_returns { if (![[SovereignPlayer shared].player isPlaying] && self.started && self.leftAt > 0 && self.clock() - self.leftAt > kAway) [self openedFresh:NO]; }

// "Open TikTok on mute" in TikTok's own settings. It counts for a fresh start only.
static BOOL sovTheirsIsOn(void) {
    Class storage = NSClassFromString(@"AWEStorage");
    id common = [storage respondsToSelector:@selector(commonStorage)] ? [(id<SovVolume>)storage commonStorage] : nil;
    return [common respondsToSelector:@selector(boolForKey:)] && ((BOOL (*)(id, SEL, id))objc_msgSend)(common, @selector(boolForKey:), @"AWEEnableMuteLaunch");
}

- (void)openedFresh:(BOOL)fresh {
    // The guard answers for on:, so ask that first.
    SovHush want = [SovereignManager on:kHush] ? [NSUserDefaults.standardUserDefaults integerForKey:kHush] : SovHushOff;
    BOOL ours = (want == SovHushQuiet || want == SovHushMuted) && ![SovereignManager on:@"sov_persistentMute"]
        && ![SovereignListen on] && self.outLoud() && !(fresh && sovTheirsIsOn());
    if (!ours) { if (self.level) [self p_end]; return; }
    if (self.level == want) return;
    [self.rise invalidate];
    self.level = want;
    [self p_scale:want == SovHushMuted ? 0 : kQuiet];
    [SovereignInspector log:want == SovHushMuted ? @"hush: opened muted" : @"hush: opened quiet"];
    // Turned up by hand is as good as a tap, if there was nothing to hear.
    if (want == SovHushMuted && !self.watchesKeys) {
        self.watchesKeys = YES;
        [AVAudioSession.sharedInstance addObserver:self forKeyPath:@"outputVolume" options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:&kTheirs];
    }
    if (self.page) [self pageAppeared:self.page];
}

- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    if (ctx != &kTheirs) return;
    BOOL up = [c[NSKeyValueChangeNewKey] doubleValue] > [c[NSKeyValueChangeOldKey] doubleValue];
    dispatch_async(dispatch_get_main_queue(), ^{ if (up && self.level == SovHushMuted) [self p_end]; });
}
- (void)p_route {
    dispatch_async(dispatch_get_main_queue(), ^{ if (self.level && !self.outLoud()) [self p_end]; });
}

#pragma mark - The first tap

- (BOOL)tapped {
    NSTimeInterval now = self.clock();
    if (!self.level) return self.kept && self.tappedAt >= 0 && now - self.tappedAt < kSameTap;
    self.tappedAt = now;
    // A video that stands still should start: that tap is TikTok's.
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    self.kept = !player || [player isPlaying];
    [self p_end];
    return self.kept;
}
- (void)p_tap { [self tapped]; }

- (void)p_feelTapsIn:(UIWindow *)window {
    if (!window || self.tap.view == window) return;
    [self.tap.view removeGestureRecognizer:self.tap];
    self.tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_tap)];
    self.tap.cancelsTouchesInView = NO;
    self.tap.delegate = self;
    [window addGestureRecognizer:self.tap];
}

// While you can see the sign, only its page counts: not a tab, not a pop-up. Where you cannot,
// in a chat with a voice message for one, nothing says why it is silent, so any tap will do.
// The passcode and the question how long you want to scroll are never about the sound.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIResponder *r = touch.view; r; r = r.nextResponder)
        if ([r isKindOfClass:[SovSessionCover class]] || [SovereignLock shared].isLocked) return NO;
    return [touch.view isDescendantOfView:self.page.viewIfLoaded] || ![self p_signIsSeen];
}
- (BOOL)p_signIsSeen {
    SovHushSign *sign = self.sign;
    UIView *top = [sign.window hitTest:[sign convertPoint:CGPointMake(CGRectGetMidX(sign.bounds), CGRectGetMidY(sign.bounds)) toView:nil] withEvent:nil];
    return sign && [top isDescendantOfView:sign];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }

- (void)p_end {
    if (!self.level) return;
    self.level = SovHushOff;
    if (self.watchesKeys) [AVAudioSession.sharedInstance removeObserver:self forKeyPath:@"outputVolume" context:&kTheirs];
    self.watchesKeys = NO;
    [self.tap.view removeGestureRecognizer:self.tap];
    self.tap = nil;
    SovHushSign *sign = self.sign;
    self.sign = nil;
    sign.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{ sign.alpha = 0; } completion:^(BOOL done) { [sign removeFromSuperview]; }];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Sound on");
    [SovereignInspector log:@"hush: over"];
    // Not from nothing to everything at once.
    __block double up = atomic_load(&sovScale);
    [self.rise invalidate];
    __weak SovereignHush *weak = self;
    self.rise = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
        up = MIN(1, up + 0.125);
        [weak p_scale:up];
        [SovereignPlayer keepMuted];                // a video that is still dark (SovereignCalm) stays silent
        if (up >= 1) [t invalidate];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.rise forMode:NSRunLoopCommonModes];
}

#pragma mark - The sign

- (void)playbackChanged {
    if (!self.level) return;                        // read off the main thread at worst one video late
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self playbackChanged]; }); return; }
    if ([SovereignListen on]) { [self p_end]; return; }     // it was asked to be heard
    if (self.sign.window) return;
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    if ([player respondsToSelector:@selector(container)]) [self pageAppeared:[player container].parentViewController];
}

- (void)pageAppeared:(UIViewController *)page {
    if (page) self.page = page;
    UIView *host = page.viewIfLoaded;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    UIWindow *window = host.window;
    if (!self.level || !window) return;
    [self p_feelTapsIn:window];
    if (self.sign.superview == host) return;
    [self.sign removeFromSuperview];
    SovHushSign *sign = self.sign = [[SovHushSign alloc] initWithLevel:self.level];
    [sign addTarget:self action:@selector(p_tap) forControlEvents:UIControlEventTouchUpInside];
    [host addSubview:sign];
    // Under TikTok's tabs, in the middle: where Listen has its pill, and never both.
    CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
    [NSLayoutConstraint activateConstraints:@[
        [sign.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [sign.topAnchor constraintEqualToAnchor:host.topAnchor constant:window.safeAreaInsets.top + 52 - (above > 0 && above < 150 ? above : 0)],
        [sign.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
    ]];
    [sign performSelector:@selector(shrink) withObject:nil afterDelay:kSignText];
}
@end

@implementation SovHushSign

- (instancetype)initWithLevel:(SovHush)level {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    BOOL muted = level == SovHushMuted;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;        // the feed is always dark
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage systemImageNamed:muted ? @"speaker.slash.fill" : @"speaker.wave.1.fill"];
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleSubheadline];
    c.imagePadding = 7;
    c.title = muted ? @"Sound off, tap to turn on" : @"Sound low, tap to turn up";
    c.titleLineBreakMode = NSLineBreakByTruncatingTail;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *old) {
        NSMutableDictionary *a = [old mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        return a;
    };
    c.baseForegroundColor = UIColor.whiteColor;
    c.contentInsets = NSDirectionalEdgeInsetsMake(12, 12, 12, 12);     // 44 to touch, and to look at 5 less on each side
    c.background.visualEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
    c.background.backgroundColor = UIColor.clearColor;
    c.background.backgroundInsets = NSDirectionalEdgeInsetsMake(5, 0, 5, 0);
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    self.configuration = c;
    [self.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [self.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    self.accessibilityLabel = muted ? @"The sound has been off since you opened TikTok" : @"The sound has been low since you opened TikTok";
    self.accessibilityHint = @"Turns the sound on";
    return self;
}

- (void)shrink {
    if (!self.configuration.title) return;
    // A fade, not a layout inside an animation: this sits in TikTok's own view.
    [UIView transitionWithView:self duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
        UIButtonConfiguration *c = self.configuration;
        c.title = nil;
        c.imagePadding = 0;
        self.configuration = c;
    } completion:nil];
}
@end
