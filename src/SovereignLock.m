#import "SovereignLock.h"
#import "SovereignManager.h"
#import <LocalAuthentication/LocalAuthentication.h>

static NSString *const kLock = @"sov_lock";

@interface SovLockScreen : UIViewController @end

@implementation SovereignLock {
    UIWindow *_window;
    BOOL _asking, _wasAway;                  // away: TikTok really left the screen, not only for a banner
}

+ (instancetype)shared {
    static SovereignLock *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _wasAway = YES;                          // a new start counts
    _ask = ^(void (^answer)(BOOL)) {
        LAContext *c = [LAContext new];
        // A phone without a passcode has nothing to ask for, and must not lock its owner out.
        if (![c canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:nil]) { answer(YES); return; }
        [c evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:@"Open TikTok" reply:^(BOOL ok, NSError *e) { dispatch_async(dispatch_get_main_queue(), ^{ answer(ok); }); }];
    };
    return self;
}

+ (void)install {
    SovereignLock *me = [self shared];
    void (^on)(NSNotificationName, void (^)(void)) = ^(NSNotificationName name, void (^then)(void)) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) { if ([SovereignManager on:kLock] || me.isLocked) then(); }];
    };
    on(UISceneWillEnterForegroundNotification, ^{ if (me->_wasAway) [me cover]; });          // before the first picture
    on(UIApplicationWillResignActiveNotification, ^{ if (!me->_asking) [me cover]; });       // iOS takes the picture for the app switcher after this
    on(UIApplicationDidEnterBackgroundNotification, ^{ me->_wasAway = YES; });
    on(UIApplicationDidBecomeActiveNotification, ^{
        if (me->_asking) return;                                                             // back from Face ID itself
        if (me->_wasAway) { [me cover]; [me unlock]; } else [me p_open];
    });
}

- (void)cover {
    _isLocked = YES;
    if (_window) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)s; break; }
    if (!scene) return;
    _window = [[UIWindow alloc] initWithWindowScene:scene];
    _window.windowLevel = UIWindowLevelAlert + 10;
    _window.rootViewController = [SovLockScreen new];
    _window.hidden = NO;
}
- (void)p_open {
    _isLocked = NO;
    UIWindow *w = _window;
    _window = nil;
    [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; } completion:^(BOOL done) { w.hidden = YES; }];
}
- (void)unlock {
    if (_asking || !_isLocked) return;
    _asking = YES;
    self.ask(^(BOOL ok) {
        self->_asking = NO;
        if (!ok) return;                                                                     // the button asks again
        self->_wasAway = NO;
        [self p_open];
    });
}
@end

@implementation SovLockScreen
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = UIColor.blackColor;
    self.view.accessibilityViewIsModal = YES;
    UIImageView *lock = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightMedium]]];
    lock.tintColor = UIColor.tertiaryLabelColor;
    UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
    c.title = @"Unlock"; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule; c.baseForegroundColor = UIColor.whiteColor;
    c.contentInsets = NSDirectionalEdgeInsetsMake(13, 30, 13, 30);
    UIButton *open = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [[SovereignLock shared] unlock]; }]];
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[lock, open]];
    all.axis = UILayoutConstraintAxisVertical; all.alignment = UIStackViewAlignmentCenter; all.spacing = 28;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:all];
    [NSLayoutConstraint activateConstraints:@[[all.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [all.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]]];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end
