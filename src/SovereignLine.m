#import "SovereignLine.h"

static UIFont *sovFont(CGFloat size, UIFontWeight weight, CGFloat most) {
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight] maximumPointSize:most];
}
UIVisualEffect *SovCardGlass(void) {
    // iOS 26 has the real thing. Not with less transparency: then the blur is the readable one.
    Class glass = NSClassFromString(@"UIGlassEffect");
    SEL make = NSSelectorFromString(@"effectWithStyle:");
    if (glass && [glass respondsToSelector:make] && !UIAccessibilityIsReduceTransparencyEnabled()) {
        UIVisualEffect *e = ((UIVisualEffect *(*)(id, SEL, NSInteger))[glass methodForSelector:make])(glass, make, 0);
        // A little night in it: white words have to stand on a white wall, too.
        @try { [e setValue:[UIColor colorWithWhite:0.05 alpha:0.55] forKey:@"tintColor"]; } @catch (NSException *x) {}
        return e;
    }
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
}

@implementation SovLineIcon { CAGradientLayer *_fill; UIImageView *_image; }
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _fill = [CAGradientLayer layer];
    _fill.startPoint = CGPointMake(0.2, 0); _fill.endPoint = CGPointMake(0.8, 1);
    [self.layer addSublayer:_fill];
    _image = [UIImageView new]; _image.contentMode = UIViewContentModeCenter; _image.tintColor = UIColor.whiteColor;
    [self addSubview:_image];
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(38, 38); }
- (void)layoutSubviews { [super layoutSubviews]; _fill.frame = self.bounds; _fill.cornerRadius = self.bounds.size.height / 2; _image.frame = self.bounds; }
- (void)symbol:(NSString *)name color:(UIColor *)color {
    CGFloat h, s, b, a;
    UIColor *deep = [color getHue:&h saturation:&s brightness:&b alpha:&a] ? [UIColor colorWithHue:fmod(h + 0.97, 1) saturation:MIN(s * 1.1, 1) brightness:b * 0.72 alpha:1] : color;
    _fill.colors = @[(id)color.CGColor, (id)deep.CGColor];
    _image.image = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]];
}
- (void)pop {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    _image.transform = CGAffineTransformMakeScale(0.4, 0.4);
    [UIView animateWithDuration:0.55 delay:0.12 usingSpringWithDamping:0.5 initialSpringVelocity:0 options:0 animations:^{ self->_image.transform = CGAffineTransformIdentity; } completion:nil];
}
@end

// A capsule that gives under the finger.
@interface SovLineButton : UIButton
@end
@implementation SovLineButton
- (void)setHighlighted:(BOOL)on {
    [super setHighlighted:on];
    [UIView animateWithDuration:on ? 0.12 : 0.35 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self.transform = on ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; } completion:nil];
}
@end
static SovLineButton *sovAnswer(NSString *title, BOOL first, void (^tapped)(void)) {
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.baseBackgroundColor = first ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.18];
    c.baseForegroundColor = first ? UIColor.blackColor : UIColor.whiteColor;
    c.contentInsets = NSDirectionalEdgeInsetsMake(8, 10, 8, 10);
    c.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: sovFont(15, UIFontWeightSemibold, 24)}];
    SovLineButton *b = [SovLineButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { tapped(); }]];
    b.titleLabel.adjustsFontSizeToFitWidth = YES; b.titleLabel.minimumScaleFactor = 0.8;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return b;
}

// Where TikTok's name and caption begin, from the top of `page`. A caption has one line or six, and the
// card has to stay off all of them. 0: not found, as on a LIVE.
static CGFloat sovCaption(UIView *page) {
    CGFloat high = page.bounds.size.height, best = 0;
    NSMutableArray<UIView *> *look = [NSMutableArray arrayWithObject:page];
    for (NSUInteger i = 0; i < look.count && i < 1500; i++) {
        UIView *v = look[i];
        if (v.hidden || v.alpha < 0.02) continue;
        if ([NSStringFromClass(v.class) isEqual:@"TTKFeedInteractionStackView"]) {
            CGRect r = [v convertRect:v.bounds toView:page];
            // Only of the video that is on screen: the ones above and below have theirs, too.
            if (r.origin.x < 60 && r.size.width > 150 && r.origin.y > high * 0.4 && r.origin.y < high * 0.95 && (!best || r.origin.y < best)) best = r.origin.y;
            continue;
        }
        [look addObjectsFromArray:v.subviews];
    }
    return best;
}

@implementation SovCalmLine {
    void (^_picked)(NSInteger);
    UIVisualEffectView *_glass;
    SovLineIcon *_icon;
    UILabel *_words;
    UIStackView *_top, *_answers, *_all;
    dispatch_block_t _tap;
    NSLayoutConstraint *_place;
    CGFloat _usual;
}

- (instancetype)initWithText:(NSString *)text buttons:(NSArray<NSString *> *)titles picked:(void (^)(NSInteger))picked {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _text = [text copy]; _picked = [picked copy]; _low = titles.count > 0;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;      // the feed is always dark
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    self.layer.shadowOpacity = 0.3; self.layer.shadowRadius = 22; self.layer.shadowOffset = CGSizeMake(0, 8);
    _glass = [[UIVisualEffectView alloc] initWithEffect:SovCardGlass()];
    _glass.clipsToBounds = YES; _glass.layer.cornerCurve = kCACornerCurveContinuous;
    _glass.layer.borderWidth = 0.5; _glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
    _glass.translatesAutoresizingMaskIntoConstraints = NO;
    // The glass of iOS lets through what is behind it, letters as well. Two texts on top of each other cannot be read.
    _glass.contentView.backgroundColor = [UIColor colorWithWhite:0.07 alpha:NSClassFromString(@"UIGlassEffect") ? 0.66 : 0.12];
    [self addSubview:_glass];

    _icon = [SovLineIcon new]; _icon.hidden = YES;
    [_icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _words = [UILabel new];
    _words.numberOfLines = 0; _words.textColor = UIColor.whiteColor; _words.adjustsFontForContentSizeCategory = YES;
    _words.font = sovFont(_low ? 17 : 15, UIFontWeightSemibold, _low ? 28 : 24);
    _words.textAlignment = _low ? NSTextAlignmentNatural : NSTextAlignmentCenter;
    _words.text = text;
    _top = [[UIStackView alloc] initWithArrangedSubviews:@[_icon, _words]];
    _top.spacing = 12; _top.alignment = UIStackViewAlignmentCenter;
    __weak SovCalmLine *me = self;
    NSMutableArray *buttons = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *t, NSUInteger i, BOOL *stop) { [buttons addObject:sovAnswer(t, i == 0 && titles.count > 1, ^{ [me pick:i]; })]; }];
    BOOL big = UIContentSizeCategoryIsAccessibilityCategory(UIScreen.mainScreen.traitCollection.preferredContentSizeCategory);
    _answers = [[UIStackView alloc] initWithArrangedSubviews:buttons];
    _answers.axis = big ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal; _answers.spacing = 8; _answers.distribution = UIStackViewDistributionFillEqually;
    _answers.hidden = !buttons.count;
    _all = [[UIStackView alloc] initWithArrangedSubviews:@[_top, _answers]];
    _all.axis = UILayoutConstraintAxisVertical; _all.spacing = 14;
    _all.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_all];
    CGFloat side = _low ? 14 : 18, end = _low ? 14 : 11;
    [NSLayoutConstraint activateConstraints:@[
        [_glass.topAnchor constraintEqualToAnchor:self.topAnchor], [_glass.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_glass.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [_glass.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_all.topAnchor constraintEqualToAnchor:_glass.contentView.topAnchor constant:_low ? 15 : end], [_all.bottomAnchor constraintEqualToAnchor:_glass.contentView.bottomAnchor constant:-end],
        [_all.leadingAnchor constraintEqualToAnchor:_glass.contentView.leadingAnchor constant:side], [_all.trailingAnchor constraintEqualToAnchor:_glass.contentView.trailingAnchor constant:-side],
    ]];
    if (!_low) {
        UISwipeGestureRecognizer *away = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(accessibilityPerformEscape)];
        away.direction = UISwipeGestureRecognizerDirectionUp;
        [self addGestureRecognizer:away];
    }
    return self;
}
- (void)setSymbol:(NSString *)symbol { _symbol = [symbol copy]; [self p_icon]; }
- (void)setColor:(UIColor *)color { _color = color; [self p_icon]; }
- (void)p_icon { _icon.hidden = !_symbol; if (_symbol) [_icon symbol:_symbol color:_color ?: UIColor.systemGrayColor]; }
- (void)layoutSubviews {
    // Two answers that do not fit beside each other go below each other, on a small phone or with large text.
    if (_low && !_became && _answers.arrangedSubviews.count > 1) {
        CGFloat each = (self.bounds.size.width - 28 - _answers.spacing) / 2, most = 0;
        for (UIView *b in _answers.arrangedSubviews) most = MAX(most, [b systemLayoutSizeFittingSize:UILayoutFittingCompressedSize].width);
        UILayoutConstraintAxis axis = each > 0 && most > each + 1 ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        if (self.bounds.size.width > 0 && _answers.axis != axis) _answers.axis = axis;
    }
    [super layoutSubviews];
    // The buttons are capsules 14 points in, so the card goes around them in the same curve.
    CGFloat round = _low && !_became ? 34 : MIN(self.bounds.size.height / 2, 30);
    _glass.layer.cornerRadius = round;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:round].CGPath;
}

#pragma mark Coming and going

- (void)showOn:(UIView *)page {
    self.translatesAutoresizingMaskIntoConstraints = NO;
    [page addSubview:self];
    CGFloat above = [page convertPoint:CGPointZero toView:nil].y;
    if (_low) {
        // Over the name and the caption, beside the buttons on the right.
        CGFloat end = CGRectGetMaxY([page convertRect:page.bounds toView:nil]), tabs = page.window.bounds.size.height - 49 - page.window.safeAreaInsets.bottom;
        NSLayoutConstraint *wide = [self.widthAnchor constraintEqualToAnchor:page.widthAnchor constant:-88];
        wide.priority = 999;
        _usual = page.bounds.size.height - 118 - MAX(end - tabs, 0);
        _place = [self.bottomAnchor constraintEqualToAnchor:page.topAnchor constant:[self p_above:page]];
        [self p_follow:page];
        [NSLayoutConstraint activateConstraints:@[_place, [self.leadingAnchor constraintEqualToAnchor:page.leadingAnchor constant:12], wide, [self.widthAnchor constraintLessThanOrEqualToConstant:380]]];
    } else {
        // Under TikTok's tabs, no wider than it has to be.
        _place = [self.topAnchor constraintEqualToAnchor:page.topAnchor constant:page.window.safeAreaInsets.top + 54 - (above > 0 && above < 150 ? above : 0)];
        [NSLayoutConstraint activateConstraints:@[_place, [self.centerXAnchor constraintEqualToAnchor:page.centerXAnchor], [self.widthAnchor constraintLessThanOrEqualToAnchor:page.widthAnchor constant:-116]]];
    }
    [page layoutIfNeeded];
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    self.alpha = 0;
    if (!still) self.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, _low ? 46 : -24), 0.9, 0.9);
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.alpha = 1; } completion:nil];
    [UIView animateWithDuration:0.6 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.2 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
    [_icon pop];
}
- (CGFloat)p_above:(UIView *)page {
    CGFloat caption = sovCaption(page);
    return caption ? MAX(caption - 10, page.bounds.size.height * 0.5) : _usual;
}
// A caption gets its lines after the video came up, and the result of an answer stays over the next one.
- (void)p_follow:(UIView *)page {
    __weak SovCalmLine *me = self;
    __weak UIView *on = page;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SovCalmLine *l = me;
        UIView *p = on;
        if (!l || !p || l.superview != p || !l.userInteractionEnabled) return;
        CGFloat at = [l p_above:p];
        if (fabs(at - l->_place.constant) > 3) {
            l->_place.constant = at;
            [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{ [p layoutIfNeeded]; } completion:nil];
        }
        [l p_follow:p];
    });
}
- (void)leave {
    self.userInteractionEnabled = NO;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.alpha = 0;
        if (!still) self.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, self->_low ? 26 : -18), 0.94, 0.94);
    } completion:^(BOOL done) { [self removeFromSuperview]; }];
}

// The same card, now with what came of it.
- (void)become:(NSString *)text good:(BOOL)good undo:(dispatch_block_t)undo {
    _became = YES; _text = [text copy]; _picked = nil;
    [_icon symbol:good ? @"checkmark" : @"arrow.uturn.backward" color:good ? [UIColor colorWithRed:0.20 green:0.78 blue:0.42 alpha:1] : UIColor.systemGrayColor];
    _icon.hidden = NO;
    void (^change)(void) = ^{
        self->_words.text = text;
        self->_words.font = sovFont(15, UIFontWeightSemibold, 24);
        self->_answers.hidden = YES; self->_answers.alpha = 0;
        if (undo && self->_top.arrangedSubviews.count < 3) {
            UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
            c.baseForegroundColor = UIColor.whiteColor; c.contentInsets = NSDirectionalEdgeInsetsMake(8, 12, 8, 12); c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            c.background.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
            c.attributedTitle = [[NSAttributedString alloc] initWithString:@"Undo" attributes:@{NSFontAttributeName: sovFont(15, UIFontWeightSemibold, 22)}];
            __weak SovCalmLine *me = self;
            UIButton *b = [SovLineButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { undo(); [me p_undone]; }]];
            [b setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; [b setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [b.heightAnchor constraintGreaterThanOrEqualToConstant:38].active = YES;
            [self->_top addArrangedSubview:b];
        }
        [self setNeedsLayout]; [self.superview layoutIfNeeded];
    };
    if (UIAccessibilityIsReduceMotionEnabled() || !self.window) change();
    else [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    [_icon pop];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)p_undone {
    [_top.arrangedSubviews.lastObject removeFromSuperview];
    [self become:@"OK, that\u2019s undone." good:NO undo:nil];
}

#pragma mark Fingers

- (void)lead:(UIView *)picture tap:(dispatch_block_t)tap {
    _words.textAlignment = NSTextAlignmentNatural;
    [_top insertArrangedSubview:picture atIndex:0];
    _tap = [tap copy];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_tapped)]];
}
- (void)p_tapped { dispatch_block_t tap = _tap; [self pick:-1]; if (tap) tap(); }
- (void)pick:(NSInteger)index {
    void (^picked)(NSInteger) = _picked;
    _picked = nil;                   // one answer
    if (picked && index >= 0) [[UIImpactFeedbackGenerator new] impactOccurred];
    if (picked) picked(index);
}
- (BOOL)accessibilityPerformEscape { [self pick:-1]; return YES; }
// Where the thumb swipes, only the buttons take a touch. A swipe that begins on the words is for the feed.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    if (!_low) return v;
    for (UIView *u = v; u && u != self; u = u.superview) if ([u isKindOfClass:UIControl.class]) return v;
    return nil;
}
@end
