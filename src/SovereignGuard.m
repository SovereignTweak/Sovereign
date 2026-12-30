#import "SovereignGuard.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignWellbeing.h"
#import "Settings/SovHomeCatalog.h"
#import "Settings/SovHomeScreen.h"
#import <objc/runtime.h>

NSNotificationName const SovGuardChangedNotification = @"SovGuardChanged";

static const NSTimeInterval kProven = 8;   // seconds on screen before a start counts as good
static const NSInteger kStrikes = 2;

static BOOL sovOff;                        // read by every hook, so nothing slower than a flag
static NSDictionary *sovState;
static NSDictionary *sovStart;             // a start ahead of time, not counted yet
static NSString *sovFolder;
static NSUInteger sovTurn;                 // cancels a pending "this start went well"

#pragma mark - Off

static BOOL (*origBoolForKey)(id, SEL, NSString *);

static BOOL sovBoolForKey(id self, SEL _cmd, NSString *key) {
    if (sovOff && [SovereignGuard coversKey:key]) return NO;
    return origBoolForKey(self, _cmd, key);
}

// Installed the first time it is needed: a normal start never pays for it.
static void sovSetOff(BOOL off) {
    static dispatch_once_t once;
    if (off) dispatch_once(&once, ^{
        Method m = class_getInstanceMethod([NSUserDefaults class], @selector(boolForKey:));
        origBoolForKey = (BOOL (*)(id, SEL, NSString *))method_getImplementation(m);
        method_setImplementation(m, (IMP)sovBoolForKey);
    });
    sovOff = off;
}

static UIWindow *sovWindow(void) {
    UIWindow *any = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) return w;
            any = any ?: w;
        }
    }
    return any;
}

@implementation SovereignGuard

+ (BOOL)coversKey:(NSString *)key {
    static NSSet *inherited;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inherited = [NSSet setWithArray:@[
            @"sov_ads", @"sov_saveButton", @"sov_saveToShare", @"sov_noWatermark", @"sov_eyeButton", @"sov_postedFlag",
            @"sov_nextByItself", @"sov_progressBar", @"sov_handles", @"sov_noPullRefresh",
            @"sov_showCovered", @"sov_noWarnings", @"sov_noLive", @"sov_noAccountPages", @"sov_askLike",
            @"sov_askCommentLike", @"sov_askCommentDislike", @"sov_askFollow", @"sov_savePictures", @"sov_copyBios",
            @"sov_howManyVideos", @"sov_thumbLikes", @"sov_thumbDates", @"sov_ownBrowser", @"sov_regionOn", @"sov_oneSpeed",
            @"sov_liveButton", @"sov_longBio", @"sov_longComments", @"sov_postHD", @"sov_lock",]];
    });
    return [key isKindOfClass:[NSString class]] && ([key hasPrefix:@"sov_"] || [inherited containsObject:key]);
}

#pragma mark - Bookkeeping

+ (NSDictionary *)stateAtLaunch:(NSDictionary *)last {
    NSMutableDictionary *s = [(last ?: @{}) mutableCopy];
    NSInteger failed = [s[@"open"] boolValue] ? [s[@"failed"] integerValue] + 1 : 0;
    s[@"failed"] = @(failed);
    s[@"open"] = @YES;
    if (failed >= kStrikes && !s[@"off"]) s[@"off"] = @"itself";
    return s;
}
+ (NSDictionary *)stateLeftEarly:(NSDictionary *)state {
    NSMutableDictionary *s = [state mutableCopy];
    s[@"open"] = @NO;
    s[@"failed"] = @0;
    return s;
}
+ (NSDictionary *)state:(NSDictionary *)state survivedWith:(NSDictionary *)settings {
    NSMutableDictionary *s = [[self stateLeftEarly:state] mutableCopy];
    // A good start with Sovereign off says nothing about the settings.
    if (!s[@"off"] && settings) s[@"good"] = settings;
    return s;
}

+ (NSString *)p_file {
    if (!sovFolder) {
        NSString *lib = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        sovFolder = [lib stringByAppendingPathComponent:@"Sovereign"];
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:sovFolder withIntermediateDirectories:YES attributes:nil error:nil];
    return [sovFolder stringByAppendingPathComponent:@"launch.plist"];
}
+ (void)useFolder:(NSString *)folder {
    sovFolder = [folder copy];
    sovState = nil;
    sovSetOff(self.p_state[@"off"] != nil);
}

// A file rather than NSUserDefaults, which hands writes to another process and
// may lose the last ones in a crash.
+ (NSDictionary *)p_state {
    if (!sovState) sovState = [NSDictionary dictionaryWithContentsOfFile:[self p_file]] ?: @{};
    return sovState;
}
+ (void)p_save:(NSDictionary *)state {
    if ([state isEqual:sovState]) return;
    sovState = [state copy];
    [[NSPropertyListSerialization dataWithPropertyList:state format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]
        writeToFile:[self p_file] atomically:YES];
}

#pragma mark - Following one start

+ (void)load {
    @autoreleasepool {
        // Only inside TikTok: the test host is stopped and started all day long.
        NSBundle *app = NSBundle.mainBundle;
        if (![app.bundlePath hasSuffix:@".app"] || [app.bundleIdentifier hasPrefix:@"tweak.sovereign"]) return;
        NSDictionary *now = [self stateAtLaunch:[self p_state]];
        sovSetOff(now[@"off"] != nil);
        // iOS also starts apps ahead of time and may end them before anyone opens
        // them. Such a start only counts once the app really begins.
        if (getenv("ActivePrewarm")) sovStart = now; else [self p_save:now];

        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        void (^leave)(NSNotification *) = ^(NSNotification *n) {
            sovTurn++;
            if ([sovState[@"open"] boolValue]) [self p_save:[self stateLeftEarly:sovState]];
        };
        for (NSNotificationName name in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification, UIApplicationWillTerminateNotification]) {
            [nc addObserverForName:name object:nil queue:nil usingBlock:leave];
        }
        [nc addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            // Woken up in the background and never shown: iOS may end it at any time.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
                    if (s.activationState == UISceneActivationStateForegroundActive || s.activationState == UISceneActivationStateForegroundInactive) return;
                }
                leave(nil);
            });
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            [self p_becameActive];
        }];
    }
}

+ (void)startBegan {
    if (sovStart) [self p_save:sovStart];
    sovStart = nil;
}

+ (void)p_becameActive {
    [self startBegan];
    static BOOL proven;
    if (!proven) {
        if (![sovState[@"open"] boolValue]) {
            NSMutableDictionary *s = [sovState mutableCopy];
            s[@"open"] = @YES;
            [self p_save:s];
        }
        NSUInteger turn = ++sovTurn;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kProven * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (turn != sovTurn) return;
            proven = YES;
            // TikTok keeps thousands of settings; reading them all can wait for a quiet thread.
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                NSDictionary *now = [SovHomeCatalog snapshot];
                dispatch_async(dispatch_get_main_queue(), ^{ [self p_save:[self state:sovState survivedWith:now]]; });
            });
        });
    }
    static BOOL told;
    if (sovOff && !told && self.turnedItselfOff) {
        told = YES;
        [SovereignInspector log:@"guard: two starts failed, Sovereign is off"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [SovGuardNotice showIn:sovWindow()];
        });
    }
}

#pragma mark - For the screens

+ (BOOL)isOff { return sovOff; }
+ (BOOL)turnedItselfOff { return [self.p_state[@"off"] isEqual:@"itself"]; }

+ (void)p_setOff:(NSString *)who {
    NSMutableDictionary *s = [self.p_state mutableCopy];
    s[@"off"] = who;
    if (!who) s[@"failed"] = @0;
    [self p_save:s];
    sovSetOff(who != nil);
    if (UIApplication.sharedApplication) [[SovereignWellbeing shared] refresh];   // the gray screen goes at once
    [NSNotificationCenter.defaultCenter postNotificationName:SovGuardChangedNotification object:nil];
}
+ (void)turnOff { [self p_setOff:@"you"]; }
+ (void)turnOn { [self p_setOff:nil]; }

+ (NSDictionary *)lastGoodSettings { return self.p_state[@"good"]; }
@end

#pragma mark -

@implementation SovGuardNotice

+ (void)showIn:(UIWindow *)window {
    if (!window) return;
    SovGuardNotice *n = [self new];
    n.translatesAutoresizingMaskIntoConstraints = NO;
    [window addSubview:n];
    [NSLayoutConstraint activateConstraints:@[
        [n.topAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.topAnchor constant:8],
        [n.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
        [n.widthAnchor constraintLessThanOrEqualToConstant:480],
        [n.leadingAnchor constraintGreaterThanOrEqualToAnchor:window.leadingAnchor constant:12],
    ]];
    NSLayoutConstraint *wide = [n.widthAnchor constraintEqualToAnchor:window.widthAnchor constant:-24];
    wide.priority = UILayoutPriorityDefaultHigh;
    wide.active = YES;
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        n.transform = CGAffineTransformMakeTranslation(0, -40);
        n.alpha = 0;
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            n.transform = CGAffineTransformIdentity;
            n.alpha = 1;
        } completion:nil];
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, n);
}

- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.25;
    self.layer.shadowRadius = 16;
    self.layer.shadowOffset = CGSizeMake(0, 6);
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    back.layer.cornerRadius = 20;
    back.layer.cornerCurve = kCACornerCurveContinuous;
    back.clipsToBounds = YES;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"shield.slash.fill"]];
    icon.tintColor = UIColor.systemOrangeColor;
    icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle2];
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *(^label)(NSString *, UIFontTextStyle, UIColor *) = ^(NSString *text, UIFontTextStyle style, UIColor *color) {
        UILabel *l = [UILabel new];
        l.text = text; l.textColor = color; l.numberOfLines = 0;
        l.font = [UIFont preferredFontForTextStyle:style];
        l.adjustsFontForContentSizeCategory = YES;
        return l;
    };
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[
        label(@"Sovereign is off", UIFontTextStyleHeadline, UIColor.labelColor),
        label(@"TikTok crashed twice while it was opening, so Sovereign turned itself off. Your settings are still saved.", UIFontTextStyleSubheadline, UIColor.secondaryLabelColor)]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[icon, words]];
    top.spacing = 12;
    top.alignment = UIStackViewAlignmentTop;

    UIButton *(^press)(NSString *, UIColor *, UIColor *, SEL) = ^(NSString *title, UIColor *fill, UIColor *text, SEL sel) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:title forState:UIControlStateNormal];
        [b setTitleColor:text forState:UIControlStateNormal];
        b.titleLabel.font = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]];
        b.titleLabel.adjustsFontForContentSizeCategory = YES;
        b.backgroundColor = fill;
        b.layer.cornerRadius = 12;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        return b;
    };
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[
        press(@"Leave Sovereign off", UIColor.tertiarySystemFillColor, UIColor.labelColor, @selector(close)),
        press(@"See what I changed", UIColor.labelColor, UIColor.systemBackgroundColor, @selector(look))]];
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = 10;
    if (UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory)) buttons.axis = UILayoutConstraintAxisVertical;

    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[top, buttons]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 14;
    for (UIView *v in @[back, all]) v.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:back];
    [back.contentView addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [back.topAnchor constraintEqualToAnchor:self.topAnchor], [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [all.topAnchor constraintEqualToAnchor:back.topAnchor constant:16], [all.bottomAnchor constraintEqualToAnchor:back.bottomAnchor constant:-16],
        [all.leadingAnchor constraintEqualToAnchor:back.leadingAnchor constant:16], [all.trailingAnchor constraintEqualToAnchor:back.trailingAnchor constant:-16],
    ]];
    return self;
}

- (void)close {
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.2 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
}
- (void)look {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:sovNav([SovHomeScreen new]) animated:YES completion:nil];
    [self close];
}
@end
