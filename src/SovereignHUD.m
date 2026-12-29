#import "SovereignHUD.h"

@implementation SovHUD {
    UIView *_card;
    UILabel *_words, *_small;
    UIView *_dial;
    CAShapeLayer *_track, *_arc;
    NSUInteger _turn;
}

+ (instancetype)in:(UIView *)view text:(NSString *)text {
    if (!view) return nil;
    SovHUD *me = [[self alloc] initWithFrame:view.bounds];
    me.text = text;
    [view addSubview:me];
    me.alpha = 0;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    me->_card.transform = still ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ me.alpha = 1; me->_card.transform = CGAffineTransformIdentity; } completion:nil];
    return me;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.userInteractionEnabled = NO;
    self.layer.zPosition = 9500;                                 // over the color, the water and the room
    UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    card.layer.cornerRadius = 20; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
    _card = card;
    _dial = [UIView new];
    _track = [CAShapeLayer layer]; _arc = [CAShapeLayer layer];
    UIBezierPath *round = [UIBezierPath bezierPathWithArcCenter:CGPointMake(20, 20) radius:18 startAngle:-M_PI_2 endAngle:1.5 * M_PI clockwise:YES];
    for (CAShapeLayer *l in @[_track, _arc]) {
        l.path = round.CGPath; l.fillColor = nil; l.lineWidth = 3.5; l.lineCap = kCALineCapRound;
        [_dial.layer addSublayer:l];
    }
    _track.strokeColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
    _arc.strokeColor = UIColor.whiteColor.CGColor;
    _arc.strokeEnd = 0;
    UILabel *(^label)(UIFontTextStyle, UIColor *) = ^(UIFontTextStyle style, UIColor *color) {
        UILabel *l = [UILabel new];
        l.font = [UIFont preferredFontForTextStyle:style];
        l.adjustsFontForContentSizeCategory = YES;
        l.textColor = color; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 0;
        return l;
    };
    _words = label(UIFontTextStyleHeadline, UIColor.whiteColor);
    _small = label(UIFontTextStyleFootnote, UIColor.secondaryLabelColor);
    _small.font = [UIFont monospacedDigitSystemFontOfSize:_small.font.pointSize weight:UIFontWeightRegular];
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[_dial, _words, _small]];
    all.axis = UILayoutConstraintAxisVertical; all.alignment = UIStackViewAlignmentCenter; all.spacing = 10;
    for (UIView *v in @[card, all]) v.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:all];
    [self addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [_dial.widthAnchor constraintEqualToConstant:40], [_dial.heightAnchor constraintEqualToConstant:40],
        [card.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [card.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [card.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-96], [card.widthAnchor constraintGreaterThanOrEqualToConstant:132],
        [all.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:20], [all.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-20],
        [all.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:22], [all.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-22],
    ]];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_tapped)]];
    self.detail = nil;
    self.part = -1;
    return self;
}
- (void)p_tapped { if (_onTap) _onTap(); }
- (void)setOnTap:(dispatch_block_t)onTap { _onTap = [onTap copy]; self.userInteractionEnabled = onTap != nil; }

- (void)setText:(NSString *)text {
    if ([_text isEqual:text]) return;
    _text = [text copy];
    _words.text = text;
    _words.hidden = !text.length;
    if (text.length) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)setDetail:(NSString *)detail { _detail = [detail copy]; [self p_small]; }
- (void)setPart:(double)part {
    _part = isfinite(part) ? MIN(part, 1) : -1;
    _dial.hidden = _part < 0;
    _arc.strokeEnd = MAX(_part, 0);
    [self p_small];
}
- (void)p_small {
    _small.text = _detail ?: _part >= 0 ? [NSNumberFormatter localizedStringFromNumber:@(_part) numberStyle:NSNumberFormatterPercentStyle] : nil;
    _small.hidden = !_small.text.length;
}

- (void)goAfter:(NSTimeInterval)seconds {
    NSUInteger turn = ++_turn;                                   // the last word counts
    self.onTap = nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(seconds, 0) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (turn != self->_turn) return;
        [UIView animateWithDuration:0.2 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
    });
}
@end
