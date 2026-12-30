#import "SovereignAfter.h"
#import "SovereignBreath.h"
#import "SovereignCore.h"
#import "SovereignGood.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"

static NSString *const kBreath = @"sov_calm_breath";
static NSString *const kLog = @"sov_calm_breathLog";       // @{@"left": when, @"opens": times today, @"asked": n, @"turned": n}
static const NSTimeInterval kIn = 4, kOutAgain = 4;
static const NSTimeInterval kStraight = 15 * 60;           // back within this is coming straight back
static const NSTimeInterval kGlance = 3;                   // a notification pulled down is not leaving
static const NSUInteger kThird = 3;

@implementation SovereignBreath {
    NSMutableDictionary *_log;
    NSUInteger _turn;
    BOOL _listened;                                       // it played on while TikTok was away
}

+ (instancetype)shared {
    static SovereignBreath *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _clock = ^{ return [NSDate date]; };
    _mayShow = ^BOOL {
        SovereignSession *s = [SovereignSession shared];
        UIViewController *feed = s.feedInFront;
        return feed && !s.cover && !feed.presentedViewController && !feed.viewIfLoaded.window.rootViewController.presentedViewController && ![SovereignListen on] && ![SovereignGood on];      // ten good ones and then it ends: that was decided
    };
    _playing = ^BOOL { return [[SovereignPlayer shared].player isPlaying]; };
    __weak SovereignBreath *me = self;
    _show = ^(NSString *why) { [me p_show:why]; };
    return self;
}
- (NSMutableDictionary *)log {
    if (!_log) _log = [[NSUserDefaults.standardUserDefaults dictionaryForKey:kLog] mutableCopy] ?: [NSMutableDictionary dictionary];
    return _log;
}
- (void)p_save { [NSUserDefaults.standardUserDefaults setObject:self.log forKey:kLog]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kBreath: @(SovBreathOff)}];
    SovereignBreath *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(left) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:me selector:@selector(left) name:UIApplicationWillTerminateNotification object:nil];
    [nc addObserver:me selector:@selector(coming) name:UIApplicationWillEnterForegroundNotification object:nil];
    [nc addObserver:me selector:@selector(opened) name:UIApplicationDidBecomeActiveNotification object:nil];
    [SovereignRegistry addSection:@"Take a breath" rows:@[
        @{@"key": kBreath, @"title": @"Take a breath", @"default": @(SovBreathOff), @"was": @"one sec reflex open habit pause doomscroll addiction mindful",
          @"detail": @"Before your feed opens, you take one slow breath. Then Sovereign asks if you still want to scroll.",
          @"choices": @[@[@"Never", @(SovBreathOff)], @[@"When I keep opening my feed", @(SovBreathReflex)], @[@"Every time I open my feed", @(SovBreathAlways)]]},
    ]];
}

- (NSInteger)today { return [self.log[@"opens"] count]; }

- (void)left {
    self.log[@"left"] = @(self.clock().timeIntervalSince1970);
    [self p_save];
    _turn++;
}
// Asked here and not a moment later: TikTok starts the video again as it comes to the front,
// and then everybody would seem to have been listening.
- (void)coming { _listened = self.playing(); }
- (void)forgive {
    self.log[@"left"] = nil;
    [self p_save];
    [NSUserDefaults.standardUserDefaults synchronize];
}

static NSString *sovNth(NSUInteger n) {
    NSArray *words = @[@"First", @"Second", @"Third", @"Fourth", @"Fifth", @"Sixth", @"Seventh", @"Eighth", @"Ninth", @"Tenth"];
    return n >= 1 && n <= words.count ? words[n - 1] : [NSString stringWithFormat:@"%luth", (unsigned long)n];
}

- (void)opened {
    double now = self.clock().timeIntervalSince1970;
    BOOL listened = _listened;
    _listened = NO;
    NSNumber *left = self.log[@"left"];
    self.log[@"left"] = nil;
    double away = left ? now - left.doubleValue : INFINITY;
    if (away >= 0 && away < kGlance) { [self p_save]; return; }
    if (!left && [self.log[@"opens"] count]) { [self p_save]; return; }          // forgiven, or it never said it was leaving
    NSDate *midnight = [NSCalendar.currentCalendar startOfDayForDate:self.clock()];
    NSMutableArray<NSNumber *> *opens = [NSMutableArray array];
    for (NSNumber *t in self.log[@"opens"]) if (t.doubleValue >= midnight.timeIntervalSince1970 && t.doubleValue <= now) [opens addObject:t];
    [opens addObject:@(now)];
    self.log[@"opens"] = opens;
    [self p_save];
    NSUInteger hour = 0;
    for (NSNumber *t in opens) hour += now - t.doubleValue < 3600;

    SovBreathWhen when = [SovereignManager on:kBreath] ? [NSUserDefaults.standardUserDefaults integerForKey:kBreath] : SovBreathOff;
    BOOL reflex = away >= 0 && away < kStraight && hour >= kThird;
    if (when == SovBreathOff || (when == SovBreathReflex && !reflex)) return;
    // It went on playing with the screen off. That is listening, not opening.
    if (listened) return;
    NSString *why = hour >= kThird ? [NSString stringWithFormat:@"This is the %@ time you\u2019ve opened your feed this hour", sovNth(hour).lowercaseString] : opens.count > 1 ? [NSString stringWithFormat:@"This is the %@ time you\u2019ve opened your feed today", sovNth(opens.count).lowercaseString] : @"This is the first time you\u2019ve opened your feed today";
    [self p_try:why left:60 turn:++_turn];
}
// The feed can take a moment to be there: six seconds and more when TikTok was not running.
- (void)p_try:(NSString *)why left:(NSInteger)left turn:(NSUInteger)turn {
    if (turn != _turn || left <= 0) return;
    if (self.mayShow()) { self.show(why); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self p_try:why left:left - 1 turn:turn]; });
}

- (void)p_show:(NSString *)why {
    NSInteger turned = [self.log[@"turned"] integerValue], asked = [self.log[@"asked"] integerValue];
    SovBreathCard *card = [[SovBreathCard alloc] initWithWhy:why turned:turned asked:asked];
    self.log[@"asked"] = @(asked + 1);
    [self p_save];
    __weak SovBreathCard *weak = card;
    __weak SovereignBreath *me = self;
    card.onOpen = ^{ [[SovereignSession shared] lift:weak]; };
    card.onTurn = ^{ me.log[@"turned"] = @([me.log[@"turned"] integerValue] + 1); [me p_save]; };
    [[SovereignSession shared] rest:card];
}
@end

#pragma mark - The card

@implementation SovBreathCard {
    CALayer *_rings;
    UILabel *_title, *_text;
    UIButton *_no, *_yes;
    NSString *_why, *_record;
    NSInteger _turned;
    UIImpactFeedbackGenerator *_soft;
    NSUInteger _step;
}

static UILabel *sovCentered(UIFontTextStyle style, BOOL bold, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    l.font = [UIFont fontWithDescriptor:bold ? [d fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] ?: d : d size:0];
    l.adjustsFontForContentSizeCategory = YES;
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 0;
    l.textColor = color;
    return l;
}

- (instancetype)initWithWhy:(NSString *)why turned:(NSInteger)turned asked:(NSInteger)asked {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _why = why;
    _turned = turned;
    // A record that says you never turn back helps nobody.
    if (turned > 0) _record = [NSString stringWithFormat:@"You decided not to scroll %ld of the last %ld times.", (long)turned, (long)MAX(asked, turned)];
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    UIView *dark = [UIView new];
    dark.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    for (UIView *v in @[back, dark]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:self.topAnchor], [v.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [v.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [v.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]]];
    }
    _rings = [CALayer layer];
    for (int i = 0; i < 4; i++) {
        CAGradientLayer *g = [CAGradientLayer layer];
        g.type = kCAGradientLayerRadial;
        g.startPoint = CGPointMake(0.5, 0.5); g.endPoint = CGPointMake(1, 1);
        UIColor *c = [UIColor colorWithHue:0.56 - 0.03 * i saturation:0.45 brightness:0.95 alpha:1];
        g.colors = @[(id)[c colorWithAlphaComponent:0.34].CGColor, (id)[c colorWithAlphaComponent:0.10].CGColor, (id)[c colorWithAlphaComponent:0].CGColor];
        g.locations = @[@0, @0.62, @0.72];
        CGFloat r = 74 + 30 * i;
        g.bounds = CGRectMake(0, 0, 2 * r * 1.42, 2 * r * 1.42);
        [_rings addSublayer:g];
    }
    [self.layer addSublayer:_rings];
    _title = sovCentered(UIFontTextStyleTitle1, YES, [UIColor colorWithWhite:1 alpha:0.9]);
    _title.accessibilityTraits |= UIAccessibilityTraitHeader;
    _text = sovCentered(UIFontTextStyleBody, NO, UIColor.secondaryLabelColor);
    __weak SovBreathCard *me = self;
    UIButtonConfiguration *(^dress)(UIButtonConfiguration *, NSString *) = ^(UIButtonConfiguration *c, NSString *title) { c.title = title; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule; return c; };
    UIButtonConfiguration *white = dress([UIButtonConfiguration filledButtonConfiguration], @"Not now"), *quiet = dress([UIButtonConfiguration plainButtonConfiguration], @"Open my feed");
    white.baseBackgroundColor = UIColor.whiteColor; white.baseForegroundColor = UIColor.blackColor;
    quiet.baseForegroundColor = UIColor.secondaryLabelColor;
    _no = [UIButton buttonWithConfiguration:white primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_turn]; }]];
    _yes = [UIButton buttonWithConfiguration:quiet primaryAction:[UIAction actionWithHandler:^(UIAction *a) { if (me.onOpen) me.onOpen(); }]];
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _text]], *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_no, _yes]];
    for (UIStackView *s in @[words, buttons]) { s.axis = UILayoutConstraintAxisVertical; s.spacing = 8; s.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:s]; }
    buttons.alpha = 0;
    [NSLayoutConstraint activateConstraints:@[
        [words.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:92],
        [words.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [words.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-64],
        [buttons.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [buttons.widthAnchor constraintLessThanOrEqualToConstant:380],
        [buttons.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-56],
        [buttons.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-104],
        [_no.heightAnchor constraintGreaterThanOrEqualToConstant:52], [_yes.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    NSLayoutConstraint *wide = [buttons.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-56];
    wide.priority = UILayoutPriorityDefaultHigh; wide.active = YES;
    _soft = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
    _title.text = @"Breathe in";
    _text.text = why;
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _rings.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds) - 70);
    [CATransaction commit];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_step) [self p_breathe];
}

// In for four seconds, out for four. The hand feels it as well.
- (void)p_breathe {
    _step = 1;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    [_rings.sublayers enumerateObjectsUsingBlock:^(CALayer *g, NSUInteger i, BOOL *stop) {
        if (still) return;
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        a.values = @[@(0.42 - 0.04 * i), @1, @(0.42 - 0.04 * i)];
        a.keyTimes = @[@0, @(kIn / (kIn + kOutAgain)), @1];
        a.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
        a.duration = kIn + kOutAgain;
        a.beginTime = CACurrentMediaTime() + 0.05 * i;
        a.fillMode = kCAFillModeBoth;
        a.removedOnCompletion = NO;
        [g addAnimation:a forKey:@"breath"];
    }];
    __weak SovBreathCard *me = self;
    [_soft prepare];
    for (int i = 0; i < 9; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * kIn / 9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me p_feel:0.15 + 0.07 * i]; });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kIn * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me p_say:@"and out" text:nil]; });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((kIn + kOutAgain) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me finish]; });
}
- (void)p_feel:(CGFloat)strength { if (self.window && !_asking) [_soft impactOccurredWithIntensity:strength]; }
- (void)p_say:(NSString *)title text:(NSString *)text {
    if (_asking && text == nil) return;
    [UIView transitionWithView:_title duration:0.5 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ self->_title.text = title; } completion:nil];
    if (text) [UIView transitionWithView:_text duration:0.5 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ self->_text.text = text; } completion:nil];
}
- (void)finish {
    if (_asking) return;
    _asking = YES;
    [self p_say:@"Still want to scroll?" text:_record ? [NSString stringWithFormat:@"%@.\n%@", _why, _record] : [_why stringByAppendingString:@"."]];
    [UIView animateWithDuration:0.5 animations:^{ self->_no.superview.alpha = 1; } completion:^(BOOL done) { UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self->_title); }];
}
- (void)p_turn {
    _turned++;
    if (self.onTurn) self.onTurn();
    UIApplication.sharedApplication.idleTimerDisabled = NO;                 // TikTok keeps the screen on. The phone may go dark now
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self p_say:@"Good call" text:_turned == 1 ? @"You can put your phone down now." : [NSString stringWithFormat:@"You\u2019ve decided not to scroll %ld times now. You can put your phone down.", (long)_turned]];
    SovAfterLine *after = [SovAfterLine line];
    UIStackView *words = (UIStackView *)_text.superview;
    if (after) { after.alpha = 0; [words addArrangedSubview:after]; [words setCustomSpacing:26 afterView:_text]; }
    [UIView animateWithDuration:0.4 animations:^{ after.alpha = 1; self->_no.hidden = YES; self->_no.alpha = 0; self->_rings.opacity = 0.5; }];
}
@end
