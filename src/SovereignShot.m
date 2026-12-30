#import "SovereignShot.h"
#import "SovereignLinks.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSave.h"

static NSString *const kShot = @"sov_player_shot";
static const double kStays = 8, kStaysAfter = 3, kStaysSpoken = 30;

#pragma mark - The card

@implementation SovShotCard {
    UIImage *_frame;
    NSString *_link;
    UILabel *_title, *_size;
    NSTimer *_timer;
}

static __weak SovShotCard *sovLast;

static UILabel *sovText(NSString *text, UIFontTextStyle style, UIColor *color) {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [UIFont preferredFontForTextStyle:style];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}
static void sovFace(UIButton *b, NSString *title, NSString *symbol) {
    UIButtonConfiguration *k = UIButtonConfiguration.grayButtonConfiguration;
    k.title = title;
    k.image = [UIImage systemImageNamed:symbol];
    k.imagePadding = 6;
    k.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    k.baseForegroundColor = UIColor.whiteColor;
    k.contentInsets = NSDirectionalEdgeInsetsMake(8, 12, 8, 12);
    k.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
    k.titleTextAttributesTransformer = ^(NSDictionary *a) {
        NSMutableDictionary *d = [a mutableCopy];
        d[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        return (NSDictionary *)d;
    };
    b.configuration = k;
}

+ (instancetype)cardWith:(UIImage *)frame link:(NSString *)link { return [[self alloc] initWithImage:frame link:link]; }

- (instancetype)initWithImage:(UIImage *)frame link:(NSString *)link {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _frame = frame;
    _link = [link copy];
    _left = UIAccessibilityIsVoiceOverRunning() ? kStaysSpoken : kStays;
    _inFront = ^{ return (BOOL)(UIApplication.sharedApplication.applicationState == UIApplicationStateActive); };
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;     // it lies on a video
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.layer.shadowOpacity = 0.35;
    self.layer.shadowRadius = 14;
    self.layer.shadowOffset = CGSizeMake(0, 4);

    CGSize pixels = CGSizeMake(round(frame.size.width * frame.scale), round(frame.size.height * frame.scale));
    UIImageView *picture = [[UIImageView alloc] initWithImage:frame];
    picture.contentMode = UIViewContentModeScaleAspectFill;
    picture.clipsToBounds = YES;
    picture.layer.cornerRadius = 8;
    picture.layer.cornerCurve = kCACornerCurveContinuous;
    BOOL tall = pixels.height >= pixels.width;
    CGFloat w = tall ? 52 : 92, h = MIN(92, w * pixels.height / MAX(1, pixels.width));
    [picture setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _title = sovText(@"Clean screenshot", UIFontTextStyleHeadline, UIColor.whiteColor);
    _size = sovText([NSString stringWithFormat:@"%.0f \u00D7 %.0f, without buttons", pixels.width, pixels.height], UIFontTextStyleFootnote, [UIColor colorWithWhite:1 alpha:0.65]);
    __weak SovShotCard *me = self;
    _saveButton = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me saveFrame]; }]];
    sovFace(_saveButton, @"Save", @"square.and.arrow.down");
    _linkButton = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me copyTheLink]; }]];
    sovFace(_linkButton, @"Copy link", @"link");
    _linkButton.hidden = !link.length;

    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_saveButton, _linkButton]];
    buttons.spacing = 8;
    buttons.distribution = UIStackViewDistributionFillProportionally;
    if (UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory ?: UIContentSizeCategoryLarge)) buttons.axis = UILayoutConstraintAxisVertical;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _size, buttons]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 1;
    [words setCustomSpacing:8 afterView:_size];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[picture, words]];
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentCenter;

    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    back.layer.cornerRadius = 20;
    back.layer.cornerCurve = kCACornerCurveContinuous;
    back.clipsToBounds = YES;
    for (UIView *v in @[back, row]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [v == back ? self : back.contentView addSubview:v];
    }
    UIView *in = back.contentView;
    [NSLayoutConstraint activateConstraints:@[
        [back.topAnchor constraintEqualToAnchor:self.topAnchor], [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [row.topAnchor constraintEqualToAnchor:in.topAnchor constant:12], [row.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-12],
        [row.leadingAnchor constraintEqualToAnchor:in.leadingAnchor constant:12], [row.trailingAnchor constraintEqualToAnchor:in.trailingAnchor constant:-12],
        [picture.widthAnchor constraintEqualToConstant:w], [picture.heightAnchor constraintEqualToConstant:h],
        [_saveButton.heightAnchor constraintGreaterThanOrEqualToConstant:44], [_linkButton.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    UISwipeGestureRecognizer *up = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(leave)];
    up.direction = UISwipeGestureRecognizerDirectionUp;
    [self addGestureRecognizer:up];
    return self;
}

- (void)showIn:(UIWindow *)window {
    [sovLast removeFromSuperview];
    sovLast = self;
    [window addSubview:self];
    NSLayoutConstraint *wide = [self.widthAnchor constraintEqualToConstant:400];
    wide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        wide, [self.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
        [self.topAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.topAnchor constant:6],
        [self.leadingAnchor constraintGreaterThanOrEqualToAnchor:window.safeAreaLayoutGuide.leadingAnchor constant:12],
    ]];
    [window layoutIfNeeded];
    self.alpha = 0;
    if (!UIAccessibilityIsReduceMotionEnabled()) self.transform = CGAffineTransformMakeTranslation(0, -24);
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
    __weak SovShotCard *me = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { if (me) [me tick]; else [t invalidate]; }];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _title);
}
- (void)willMoveToWindow:(UIWindow *)window {
    [super willMoveToWindow:window];
    if (!window) [_timer invalidate];
}

- (void)tick {
    if (!self.inFront()) return;
    _left -= 0.5;
    if (_left <= 0) [self leave];
}
- (void)leave {
    [_timer invalidate];
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{
        self.alpha = 0;
        if (!UIAccessibilityIsReduceMotionEnabled()) self.transform = CGAffineTransformMakeTranslation(0, -24);
    } completion:^(BOOL done) { [self removeFromSuperview]; }];
}
- (BOOL)accessibilityPerformEscape { [self leave]; return YES; }

- (void)say:(NSString *)text {
    _title.text = text;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)saveFrame {
    _saveButton.enabled = NO;
    _left = kStaysSpoken;                                           // iOS may be asking for permission
    [SovereignPlayer saveImage:_frame then:^(BOOL saved, NSString *message) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:saved ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        [self say:message];
        if (saved) sovFace(self->_saveButton, @"Saved", @"checkmark");
        self->_saveButton.enabled = !saved;
        self->_left = saved ? kStaysAfter : kStays;
    }];
}
- (void)copyTheLink {
    UIPasteboard.generalPasteboard.string = _link;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    sovFace(_linkButton, @"Copied", @"checkmark");
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Link copied");
    _left = MAX(kStaysAfter, _saveButton.enabled ? _left : 0);
}
@end

#pragma mark - When

@implementation SovereignShot

+ (NSArray<NSDictionary *> *)settingsRows {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kShot: @YES}];
    return @[@{@"key": kShot, @"title": @"Clean screenshots", @"detail": @"After you take a screenshot of a video, Sovereign offers you a copy without the buttons, and the link."}];
}

+ (void)install {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationUserDidTakeScreenshotNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        SovShotCard *card = [self cardNow];
        UIViewController *page = [SovereignPlayer shared].player.container;
        if (card) [card showIn:page.view.window];
    }];
}

// One of Sovereign's own screens is over the video, so that is what the screenshot is of.
static BOOL sovOursOnTop(void) {
    UIViewController *top = [SovereignSave top];
    if ([top isKindOfClass:[UINavigationController class]]) top = ((UINavigationController *)top).topViewController;
    return [NSStringFromClass([top class]) hasPrefix:@"Sov"];
}

+ (SovShotCard *)cardNow {
    if (![SovereignManager on:kShot]) return nil;
    id<SovFeedPlayer> p = [SovereignPlayer shared].player;           // nil on a photo post, a LIVE and every other screen
    if (![p respondsToSelector:@selector(container)] || !p.container.viewIfLoaded.window || sovOursOnTop()) return nil;
    if ([p.container isKindOfClass:NSClassFromString(@"AWEIMChatRoomDMMediaDetailCellController")]) return nil;   // from a message: private
    // The notice comes just after the screenshot, so while a video plays this is a moment later.
    UIImage *frame = SovFrameOf(p);
    if (!frame) return nil;
    return [SovShotCard cardWith:frame link:SovVideoLink([p model])];
}
@end
