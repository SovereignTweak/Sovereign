#import "SovereignWelcome.h"
#import "SovereignCore.h"
#import "SovereignGray.h"
#import "SovereignGuard.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignSession.h"
#import "SovereignTide.h"

static NSString *const kSetup = @"sov_setup";        // which set of defaults this phone started with
static NSString *const kSeen = @"sov_welcomed";
static NSUserDefaults *ud(void) { return [NSUserDefaults standardUserDefaults]; }

@implementation SovereignWelcome

// On: what nearly everybody is annoyed by, and nobody misses. Off: what stops you, until you say
// so. "Block every card" is not in here, it would hide an Amber Alert as well.
+ (NSDictionary *)defaults {
    return @{@"sov_dedupe": @YES, @"sov_noLive": @YES, @"sov_noStrangerInjection": @YES, @"sov_noAccountPages": @YES, @"sov_killBubbles": @YES, @"sov_killGuides": @YES, @"sov_noWatermark": @YES,
             @"sov_calm_drain": @NO, @"sov_calm_breath": @0, @"sov_calm_dull": @NO, @"sov_calm_good": @NO, @"sov_hubGuess": @NO, @"sov_eyeButton": @NO};
}
+ (NSDictionary *)before {
    return @{@"sov_dedupe": @NO, @"sov_noLive": @NO, @"sov_noStrangerInjection": @NO, @"sov_noAccountPages": @NO, @"sov_killBubbles": @NO, @"sov_killGuides": @NO, @"sov_noWatermark": @NO,
             @"sov_calm_drain": @YES, @"sov_calm_breath": @1, @"sov_calm_dull": @YES, @"sov_calm_good": @YES, @"sov_hubGuess": @YES};
}

+ (void)launched {
    BOOL fresh = ![ud() boolForKey:@"sov_hadBefore"];
    if ([ud() integerForKey:kSetup] < 1) {
        // SovereignMove.m ran before this and has seen whether there was anything.
        // An update must not change a phone that is set up: what was on by itself is written down as chosen.
        if (!fresh) {
            NSDictionary *was = [self before], *offered = [ud() volatileDomainForName:NSRegistrationDomain];
            NSMutableDictionary *rest = [offered mutableCopy] ?: [NSMutableDictionary dictionary];
            [rest removeObjectsForKeys:was.allKeys];            // without what is only offered: what was really chosen
            [ud() removeVolatileDomainForName:NSRegistrationDomain];
            [ud() setVolatileDomain:rest forName:NSRegistrationDomain];
            for (NSString *k in was) if (![ud() objectForKey:k]) [ud() setObject:was[k] forKey:k];
            [ud() removeVolatileDomainForName:NSRegistrationDomain];
            [ud() setVolatileDomain:offered ?: @{} forName:NSRegistrationDomain];
            [ud() setBool:YES forKey:kSeen];
        }
        [ud() setInteger:1 forKey:kSetup];
    }
}

+ (void)choose:(SovWelcomeEnd)end {
    BOOL help = end != SovWelcomeNothing;
    [ud() setBool:help forKey:@"sov_calm_drain"];
    if (help) [ud() setInteger:end == SovWelcomeWater ? 1 : 0 forKey:@"sov_calm_drainHow"];
    [ud() setInteger:help ? 1 : 0 forKey:@"sov_calm_breath"];
    [ud() setBool:help forKey:@"sov_calm_good"];
    [ud() setBool:help forKey:@"sov_calm_dull"];
}

+ (void)install {
    [[NSNotificationCenter defaultCenter] addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (SovereignGuard.isOff || [ud() boolForKey:kSeen] || ![n.userInfo[@"forYou"] boolValue]) return;
        // Not on top of the first thing they see: a moment of TikTok, already without the ads.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *feed = [SovereignSession shared].feedInFront;
            if (!feed || [ud() boolForKey:kSeen] || [SovereignSession shared].cover) return;
            [self p_showOn:feed];
        });
    }];
}
+ (void)showFrom:(UIViewController *)from {
    UIViewController *top = from;
    while (top.presentingViewController) top = top.presentingViewController;
    [top dismissViewControllerAnimated:YES completion:^{
        UIViewController *feed = [SovereignSession shared].feedInFront;
        if (feed) [self p_showOn:feed]; else [ud() removeObjectForKey:kSeen];       // the next time For You is there
    }];
}

+ (void)p_showOn:(UIViewController *)feed {
    UIViewController *top = feed.view.window.rootViewController;
    if (!top || top.presentedViewController) return;
    SovWelcomeScreen *s = [SovWelcomeScreen new];
    __weak UIViewController *weak = feed;
    UIView *(^page)(void) = ^UIView *{ UIView *v = weak.viewIfLoaded; return [v isKindOfClass:UIScrollView.class] ? v.superview : v; };
    double had = [SovereignTide amount];
    s.preview = ^(SovWelcomeEnd end) {
        [SovereignGray set:end == SovWelcomeColor ? 1 : 0 for:@"welcome" over:1.4];
        [SovereignTide set:end == SovWelcomeWater ? 0.62 : had on:page() over:end == SovWelcomeWater ? 3.5 : 1.5];
        if (end != SovWelcomeWater) return;
        for (int i = 1; i < 4; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [SovereignTide splash]; });
    };
    s.done = ^(SovWelcomeEnd end, BOOL skipped) {
        if (!skipped || ![ud() boolForKey:kSeen]) [self choose:end];
        [ud() setBool:YES forKey:kSeen];
        [SovereignInspector log:[NSString stringWithFormat:@"welcome: %ld%@", (long)end, skipped ? @", skipped" : @""]];
    };
    [top presentViewController:s animated:NO completion:nil];
}
@end

#pragma mark - The cards

static UILabel *sovLine(NSString *text, UIFontTextStyle style, UIFontWeight weight, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]];
    l.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:d.pointSize weight:weight] maximumPointSize:d.pointSize * 1.7];
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    l.textColor = color;
    l.text = text;
    return l;
}

@implementation SovWelcomeScreen {
    UIView *_card, *_body;
    UIStackView *_dots;
    UIButton *_go, *_skip;
    NSArray<UIButton *> *_choices;
    CAShapeLayer *_ring;
    UISelectionFeedbackGenerator *_tick;
    BOOL _over;
}

- (instancetype)init {
    if ((self = [super init])) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _tick = [UISelectionFeedbackGenerator new];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.view.accessibilityViewIsModal = YES;
    UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    card.layer.cornerRadius = 32; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
    card.contentView.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.45];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_card = card];

    UIImageView *crown = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"crown.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]]];
    crown.tintColor = [UIColor colorWithRed:1 green:0.80 blue:0.36 alpha:1];
    crown.contentMode = UIViewContentModeLeft;
    __weak SovWelcomeScreen *me = self;
    UIButtonConfiguration *q = [UIButtonConfiguration plainButtonConfiguration];
    q.title = @"Skip"; q.baseForegroundColor = UIColor.secondaryLabelColor; q.contentInsets = NSDirectionalEdgeInsetsMake(10, 12, 10, 0);
    _skip = [UIButton buttonWithConfiguration:q primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me skip]; }]];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[crown, [UIView new], _skip]];
    top.alignment = UIStackViewAlignmentCenter;

    _body = [UIView new];
    UIButtonConfiguration *b = [UIButtonConfiguration filledButtonConfiguration];
    b.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    b.baseBackgroundColor = UIColor.whiteColor; b.baseForegroundColor = UIColor.blackColor;
    _go = [UIButton buttonWithConfiguration:b primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me next]; }]];
    [_go.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    _dots = [UIStackView new];
    _dots.spacing = 6;
    for (int i = 0; i < 3; i++) {
        UIView *d = [UIView new];
        d.layer.cornerRadius = 3;
        [d.heightAnchor constraintEqualToConstant:6].active = YES;
        [d.widthAnchor constraintEqualToConstant:6].active = YES;
        [_dots addArrangedSubview:d];
    }
    UIStackView *mid = [[UIStackView alloc] initWithArrangedSubviews:@[_dots]];
    mid.axis = UILayoutConstraintAxisVertical; mid.alignment = UIStackViewAlignmentCenter;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[top, _body, _go, mid]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 18;
    [all setCustomSpacing:6 afterView:top];
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:all];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *wide = [card.widthAnchor constraintEqualToAnchor:self.view.widthAnchor constant:-20];
    wide.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        wide, [card.widthAnchor constraintLessThanOrEqualToConstant:460], [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-6], [card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:8],
        [all.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:14], [all.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-18],
        [all.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:24], [all.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-24],
    ]];
    [self p_fill];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_over) return;
    _over = YES;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    _card.alpha = still ? 0 : 1;
    _card.transform = still ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0, _card.bounds.size.height + 60);
    [UIView animateWithDuration:0.7 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_card.alpha = 1; self->_card.transform = CGAffineTransformIdentity;
    } completion:^(BOOL done) { UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self->_body); }];
}

#pragma mark What is on them

- (UIView *)p_point:(NSString *)symbol color:(UIColor *)color title:(NSString *)title text:(NSString *)text {
    UIImageView *i = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle3 scale:UIImageSymbolScaleMedium]]];
    i.tintColor = color;
    i.contentMode = UIViewContentModeCenter;
    [i.widthAnchor constraintEqualToConstant:32].active = YES;
    UIStackView *t = [[UIStackView alloc] initWithArrangedSubviews:@[sovLine(title, UIFontTextStyleBody, UIFontWeightSemibold, UIColor.labelColor)]];
    if (text) [t addArrangedSubview:sovLine(text, UIFontTextStyleSubheadline, UIFontWeightRegular, UIColor.secondaryLabelColor)];
    t.axis = UILayoutConstraintAxisVertical;
    t.spacing = 1;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[i, t]];
    row.spacing = 14;
    row.alignment = UIStackViewAlignmentCenter;
    row.isAccessibilityElement = YES;
    row.accessibilityLabel = text ? [NSString stringWithFormat:@"%@. %@", title, text] : title;
    return row;
}

- (UIButton *)p_choice:(SovWelcomeEnd)end symbol:(NSString *)symbol title:(NSString *)title text:(NSString *)text {
    __weak SovWelcomeScreen *me = self;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = end;
    b.layer.cornerRadius = 18; b.layer.cornerCurve = kCACornerCurveContinuous;
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { [me pick:end]; }] forControlEvents:UIControlEventTouchUpInside];
    UIView *in = [self p_point:symbol color:UIColor.whiteColor title:title text:text];
    in.isAccessibilityElement = NO;
    in.userInteractionEnabled = NO;
    in.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:in];
    [NSLayoutConstraint activateConstraints:@[[in.topAnchor constraintEqualToAnchor:b.topAnchor constant:12], [in.bottomAnchor constraintEqualToAnchor:b.bottomAnchor constant:-12],
        [in.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:12], [in.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-14]]];
    b.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", title, text];
    return b;
}

- (NSArray<UIView *> *)p_views {
    UIColor *green = [UIColor colorWithRed:0.42 green:0.86 blue:0.56 alpha:1], *gold = [UIColor colorWithRed:1 green:0.80 blue:0.36 alpha:1];
    switch (_page) {
        case 0: return @[
            sovLine(@"TikTok, without the junk", UIFontTextStyleTitle1, UIFontWeightBold, UIColor.labelColor),
            [self p_point:@"checkmark.circle.fill" color:green title:@"No ads" text:@"Including the ones disguised as normal videos."],
            [self p_point:@"checkmark.circle.fill" color:green title:@"No Shop and no LIVE in your feed" text:nil],
            [self p_point:@"checkmark.circle.fill" color:green title:@"No repeats" text:@"Videos you\u2019ve seen don\u2019t come back."],
            sovLine(@"It\u2019s all on already. Anything Sovereign remembers stays on your phone.", UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.secondaryLabelColor),
        ];
        case 1: {
            _choices = @[[self p_choice:SovWelcomeNothing symbol:@"play.fill" title:@"No, just TikTok" text:@"It never ends, like always."],
                         [self p_choice:SovWelcomeColor symbol:@"circle.lefthalf.filled" title:@"The color fades" text:@"The longer you scroll, the grayer it gets."],
                         [self p_choice:SovWelcomeWater symbol:@"water.waves" title:@"Water rises" text:@"A little with each video. Try tilting your phone."]];
            UIStackView *list = [[UIStackView alloc] initWithArrangedSubviews:_choices];
            list.axis = UILayoutConstraintAxisVertical;
            list.spacing = 8;
            return @[sovLine(@"Want help stopping?", UIFontTextStyleTitle1, UIFontWeightBold, UIColor.labelColor),
                     sovLine(@"Tap one to preview it behind this card.", UIFontTextStyleSubheadline, UIFontWeightRegular, UIColor.secondaryLabelColor), list,
                     sovLine(@"After 45 videos the feed stops. Take a break and it comes back.", UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.secondaryLabelColor)];
        }
        default: return @[
            sovLine(@"The rest is in the crown", UIFontTextStyleTitle1, UIFontWeightBold, UIColor.labelColor),
            [self p_point:@"text.bubble.fill" color:gold title:@"What people say" text:@"The comments in one sentence. Staged? AI? Wrong?"],
            [self p_point:@"scope" color:gold title:@"Get to the point" text:@"Skips to the part of a long video that matters."],
            [self p_point:@"sparkles" color:gold title:@"Just the good ones" text:@"Ten videos picked out of about a hundred. Then you\u2019re done."],
            sovLine(@"Tap it on any video. Settings are in there too.", UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.secondaryLabelColor),
        ];
    }
}

- (void)p_fill {
    for (UIView *v in _body.subviews) [v removeFromSuperview];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:[self p_views]];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 14;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [_body addSubview:s];
    [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:_body.topAnchor], [s.bottomAnchor constraintEqualToAnchor:_body.bottomAnchor],
        [s.leadingAnchor constraintEqualToAnchor:_body.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:_body.trailingAnchor]]];
    UIButtonConfiguration *b = _go.configuration;
    b.attributedTitle = [[NSAttributedString alloc] initWithString:_page == 2 ? @"Start watching" : @"Continue" attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]}];
    _go.configuration = b;
    _skip.hidden = _page == 2;
    [_dots.arrangedSubviews enumerateObjectsUsingBlock:^(UIView *d, NSUInteger i, BOOL *stop) { d.backgroundColor = [UIColor colorWithWhite:1 alpha:(NSInteger)i == self->_page ? 0.9 : 0.25]; }];
    [self p_mark];
}
- (void)p_mark {
    for (UIButton *b in _choices) {
        BOOL on = b.tag == _end;
        b.backgroundColor = [UIColor colorWithWhite:1 alpha:on ? 0.20 : 0.07];
        b.layer.borderWidth = on ? 1.5 : 0;
        b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.75].CGColor;
        b.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    }
}

- (void)pick:(SovWelcomeEnd)end {
    if (_page != 1) return;
    [_tick selectionChanged];
    _end = end;
    [UIView animateWithDuration:0.2 animations:^{ [self p_mark]; }];
    if (self.preview) self.preview(end);
}

- (void)next {
    if (_page == 2) { [self p_leave:NO]; return; }
    if (_page == 1 && self.preview) self.preview(SovWelcomeNothing);
    _page++;
    [_tick selectionChanged];
    UIView *old = [_body snapshotViewAfterScreenUpdates:NO];
    if (old && !UIAccessibilityIsReduceMotionEnabled()) {
        old.frame = [_card convertRect:_body.bounds fromView:_body];
        [((UIVisualEffectView *)_card).contentView addSubview:old];
        [self p_fill];
        _body.alpha = 0;
        _body.transform = CGAffineTransformMakeTranslation(40, 0);
        [UIView animateWithDuration:0.18 animations:^{ old.alpha = 0; old.transform = CGAffineTransformMakeTranslation(-40, 0); } completion:^(BOOL d) { [old removeFromSuperview]; }];
        [UIView animateWithDuration:0.5 delay:0.06 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_body.alpha = 1; self->_body.transform = CGAffineTransformIdentity; [self.view layoutIfNeeded]; } completion:nil];
    } else [self p_fill];
    if (_page == 2) [self p_showCrown];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _body);
}
- (void)skip { _end = SovWelcomeNothing; if (self.preview) self.preview(SovWelcomeNothing); [self p_leave:YES]; }

- (void)p_leave:(BOOL)skipped {
    if (self.done) self.done(_end, skipped);
    self.done = nil;
    self.view.userInteractionEnabled = NO;
    [_ring removeFromSuperlayer];
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        if (UIAccessibilityIsReduceMotionEnabled()) self->_card.alpha = 0; else self->_card.transform = CGAffineTransformMakeTranslation(0, self->_card.bounds.size.height + 60);
    } completion:^(BOOL d) { [self dismissViewControllerAnimated:NO completion:nil]; }];
}

// A ring around the real crown, wherever it was dragged to.
static UIView *sovFindHub(UIView *v) {
    if ([NSStringFromClass(v.class) isEqual:@"SovHubView"] && !v.hidden && v.alpha > 0.3) return v;
    for (UIView *s in v.subviews) { UIView *f = sovFindHub(s); if (f) return f; }
    return nil;
}
- (void)p_showCrown {
    UIView *hub = self.presentingViewController.view ? sovFindHub(self.presentingViewController.view) : nil;
    if (!hub) return;
    CGRect r = [hub convertRect:hub.bounds toView:self.view];
    CGFloat size = MIN(r.size.width, r.size.height) + 14;
    CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMinY(r) + MIN(r.size.width, r.size.height) / 2);
    _ring = [CAShapeLayer layer];
    _ring.frame = CGRectMake(c.x - size / 2, c.y - size / 2, size, size);
    _ring.path = [UIBezierPath bezierPathWithOvalInRect:_ring.bounds].CGPath;
    _ring.fillColor = nil;
    _ring.strokeColor = [UIColor colorWithRed:1 green:0.80 blue:0.36 alpha:1].CGColor;
    _ring.lineWidth = 3;
    [self.view.layer insertSublayer:_ring atIndex:0];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"], *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    grow.fromValue = @0.9; grow.toValue = @1.55; fade.fromValue = @1; fade.toValue = @0;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[grow, fade]; g.duration = 1.4; g.repeatCount = HUGE_VALF; g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_ring addAnimation:g forKey:@"pulse"];
}
@end
