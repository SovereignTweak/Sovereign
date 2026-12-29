#import "SovereignTide.h"
#import <CoreMotion/CoreMotion.h>

void sovFeelMotion(CMMotionManager *motion, CMAccelerometerHandler felt);       // SovereignFlip.m: also while TikTok may not

enum { kNodes = 44 };
static const double kStep = 1.0 / 120;

// The clock of the screen holds on to who it calls.
@interface SovTideClock : NSObject { @public __weak SovTideView *view; CFTimeInterval last; } @end
@interface SovTideView () - (void)p_frame:(CADisplayLink *)link; - (void)p_start:(double)level; @end
@implementation SovTideClock
- (void)tick:(CADisplayLink *)link { if (view) [view p_frame:link]; else [link invalidate]; }
@end

@implementation SovTideView {
    double _y[kNodes], _v[kNodes], _left, _age;
    CAGradientLayer *_body;
    CAShapeLayer *_shape, *_behind, *_crest, *_shine;
    CAEmitterLayer *_bubbles;
    CADisplayLink *_link;
    CFTimeInterval _last;
    CMMotionManager *_motion;
    double _gx, _gy;
    BOOL _calm;                                             // Reduce Motion: a flat surface
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.clipsToBounds = YES;
    _hurry = 1.5;
    _gy = -1;
    _calm = UIAccessibilityIsReduceMotionEnabled();
    _behind = [CAShapeLayer layer];
    _behind.fillColor = [UIColor colorWithRed:0.30 green:0.74 blue:0.86 alpha:0.30].CGColor;
    _body = [CAGradientLayer layer];
    _body.locations = @[@0, @0.18, @1];
    _shape = [CAShapeLayer layer];
    _body.mask = _shape;
    _shine = [CAShapeLayer layer];
    _shine.fillColor = nil; _shine.strokeColor = [UIColor colorWithRed:0.75 green:0.97 blue:1 alpha:0.16].CGColor; _shine.lineWidth = 9;
    _crest = [CAShapeLayer layer];
    _crest.fillColor = nil; _crest.strokeColor = [UIColor colorWithRed:0.86 green:0.99 blue:1 alpha:0.75].CGColor; _crest.lineWidth = 1.6;
    for (CALayer *l in @[_behind, _body, _shine, _crest]) [self.layer addSublayer:l];
    if (!_calm) {
        _bubbles = [CAEmitterLayer layer];
        _bubbles.emitterShape = kCAEmitterLayerLine;
        _bubbles.renderMode = kCAEmitterLayerAdditive;
        CAEmitterCell *b = [CAEmitterCell emitterCell];
        b.name = @"b";
        b.contents = (id)[self p_bubble].CGImage;
        b.velocity = 46; b.velocityRange = 22; b.emissionLongitude = -M_PI_2; b.emissionRange = 0.12;
        b.scale = 0.18; b.scaleRange = 0.14; b.scaleSpeed = 0.012;
        b.alphaRange = 0.25; b.color = [UIColor colorWithWhite:1 alpha:0.5].CGColor;
        b.yAcceleration = -6;
        _bubbles.emitterCells = @[b];
        [_body addSublayer:_bubbles];
    }
    return self;
}
- (UIImage *)p_bubble {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28, 28)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGRect r = CGRectMake(3, 3, 22, 22);
        [[UIColor colorWithWhite:1 alpha:0.14] setFill]; [[UIBezierPath bezierPathWithOvalInRect:r] fill];
        [[UIColor colorWithWhite:1 alpha:0.8] setStroke]; UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:r]; p.lineWidth = 2; [p stroke];
        [[UIColor colorWithWhite:1 alpha:0.9] setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8, 7, 5, 5)] fill];
    }];
}
- (void)dealloc { [_link invalidate]; [_motion stopAccelerometerUpdates]; [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate]; _link = nil;
    [_motion stopAccelerometerUpdates];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (!self.window) return;
    SovTideClock *clock = [SovTideClock new];
    clock->view = self;
    _link = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _last = 0;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(p_away) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(p_here) name:UIApplicationWillEnterForegroundNotification object:nil];
    [self p_here];
}
- (void)p_away { _link.paused = YES; [_motion stopAccelerometerUpdates]; }
- (void)p_here {
    _link.paused = NO; _last = 0;
    if (_calm) return;
    _motion = _motion ?: [NSClassFromString(@"CMMotionManager") new];
    if (!_motion.accelerometerAvailable) return;
    _motion.accelerometerUpdateInterval = 1.0 / 30;
    __weak SovTideView *me = self;
    sovFeelMotion(_motion, ^(CMAccelerometerData *d, NSError *e) { if (d) [me feltX:d.acceleration.x y:d.acceleration.y]; });
}
// Gravity is what stays, a push what goes.
- (void)feltX:(double)x y:(double)y {
    _gx += (x - _gx) * 0.12; _gy += (y - _gy) * 0.12;
    double flat = hypot(_gx, _gy);
    self.tilt = flat < 0.15 ? 0 : _gx / MAX(fabs(_gy), 0.45);
    [self push:x - _gx];
}

- (void)setTilt:(double)t { _tilt = isfinite(t) ? MIN(MAX(t, -0.6), 0.6) : 0; }
- (void)setLevel:(double)l { _level = isfinite(l) ? MIN(MAX(l, 0), 1) : 0; }
- (void)push:(double)g {
    if (fabs(g) < 0.03 || _calm) return;
    g = MIN(MAX(g, -1.2), 1.2);
    for (int i = 0; i < kNodes; i++) _v[i] += -g * 150 * ((double)i / (kNodes - 1) - 0.5);
}
- (void)splashAt:(double)x strength:(double)s {
    if (_calm) return;
    for (int i = 0; i < kNodes; i++) { double d = ((double)i / (kNodes - 1) - x) / 0.09; _v[i] += s * (exp(-d * d) - 0.16 * exp(-d * d / 9)); }
}

- (void)p_start:(double)level { _now = level; }

- (double)heightAt:(double)x {
    double at = MIN(MAX(x, 0), 1) * (kNodes - 1);
    int i = MIN((int)at, kNodes - 2);
    return _y[i] + (_y[i + 1] - _y[i]) * (at - i);
}

// Each piece of the surface hangs on its neighbours and is pulled to where flat water would be.
- (void)step:(double)seconds {
    seconds = MIN(MAX(seconds, 0), 0.1);
    _age += seconds;
    _now += (_level - _now) * (1 - exp(-seconds / MAX(_hurry / 3, 0.05)));
    if (fabs(_level - _now) < 0.0005) _now = _level;
    double w = MAX(self.bounds.size.width, 1);
    for (_left += seconds; _left >= kStep && !_calm; _left -= kStep) {
        double a[kNodes], mean = 0;
        for (int i = 0; i < kNodes; i++) {
            // Over what is level with the ground, not over what is level with the phone.
            #define OVER(n) (_y[n] + _tilt * w * ((double)(n) / (kNodes - 1) - 0.5))
            double me = OVER(i), l = i ? OVER(i - 1) : me, r = i < kNodes - 1 ? OVER(i + 1) : me;
            a[i] = -22 * me + 1100 * (l + r - 2 * me) - 1.5 * _v[i];
        }
        for (int i = 0; i < kNodes; i++) { _v[i] += a[i] * kStep; _y[i] += _v[i] * kStep; mean += _y[i] / kNodes; }
        for (int i = 0; i < kNodes; i++) _y[i] = MIN(MAX(_y[i] - mean, -220), 220);        // there is no more water than before
    }
    [self p_draw];
}

- (CGFloat)p_top { return self.bounds.size.height - _floor - _now * (self.bounds.size.height - _floor + 24); }

- (UIBezierPath *)p_line:(double)share lift:(double)lift phase:(double)phase {
    double w = self.bounds.size.width, top = [self p_top] - lift, small = _calm ? 0 : MIN(_now * 40, 1);
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGPoint before = CGPointZero;
    for (int i = 0; i < kNodes; i++) {
        double x = w * i / (kNodes - 1);
        double y = top - _y[i] * share - small * (2.2 * sin(x / 38 + _age * 1.7 + phase) + 1.4 * sin(x / 17 - _age * 2.6 + phase * 2));
        CGPoint at = CGPointMake(x, y);
        if (!i) [p moveToPoint:at];
        else [p addQuadCurveToPoint:CGPointMake((before.x + at.x) / 2, (before.y + at.y) / 2) controlPoint:before];
        before = at;
    }
    [p addLineToPoint:before];
    return p;
}
static UIBezierPath *sovFilled(UIBezierPath *line, CGSize size) {
    UIBezierPath *p = [line copy];
    [p addLineToPoint:CGPointMake(size.width, size.height)];
    [p addLineToPoint:CGPointMake(0, size.height)];
    [p closePath];
    return p;
}
- (void)p_draw {
    CGSize s = self.bounds.size;
    if (s.width < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    BOOL dry = _now <= 0.0005;
    for (CALayer *l in @[_behind, _body, _shine, _crest]) l.hidden = dry;
    if (!dry) {
        UIBezierPath *front = [self p_line:1 lift:0 phase:0], *back = [self p_line:0.7 lift:7 phase:2.1];
        _behind.path = sovFilled(back, s).CGPath;
        _shape.path = sovFilled(front, s).CGPath;
        _crest.path = _shine.path = front.CGPath;
        _shine.transform = CATransform3DMakeTranslation(0, 5, 0);
        CGFloat top = MAX([self p_top] - 120, 0);           // the gradient begins at the surface, however it moves
        _body.frame = CGRectMake(0, top, s.width, s.height - top);
        _shape.frame = CGRectMake(0, -top, s.width, s.height);
        double deep = _now;
        _body.colors = @[(id)[UIColor colorWithRed:0.16 green:0.62 blue:0.78 alpha:0.30 + 0.20 * deep].CGColor,
                         (id)[UIColor colorWithRed:0.06 green:0.44 blue:0.66 alpha:0.42 + 0.26 * deep].CGColor,
                         (id)[UIColor colorWithRed:0.01 green:0.14 blue:0.33 alpha:0.66 + 0.26 * deep].CGColor];
        double depth = s.height - [self p_top];
        _bubbles.frame = _body.bounds;
        _bubbles.emitterPosition = CGPointMake(s.width / 2, _body.bounds.size.height - _floor + 6);
        _bubbles.emitterSize = CGSizeMake(s.width * 0.9, 1);
        _bubbles.lifetime = 1;
        [_bubbles setValue:@(MIN(MAX(depth / 40, 1), 18)) forKeyPath:@"emitterCells.b.lifetime"];
        _bubbles.birthRate = depth > 90 ? 1 : 0;
        [_bubbles setValue:@(1.2 + 2.5 * deep) forKeyPath:@"emitterCells.b.birthRate"];
    }
    [CATransaction commit];
}
- (void)layoutSubviews { [super layoutSubviews]; [self p_draw]; }

- (void)p_frame:(CADisplayLink *)link {
    double dt = _last ? link.timestamp - _last : 1.0 / 60;
    _last = link.timestamp;
    [self step:dt];
    if (_level <= 0 && _now <= 0.0005) [self removeFromSuperview];
}
@end

@implementation SovereignTide
static SovTideView *_view;
static double _amount;
static NSUInteger _showing;

+ (SovTideView *)view { return _view; }
+ (double)amount { return _amount; }

+ (void)p_to:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds {
    if (amount > 0 && host && _view.superview != host) {
        double had = _view.superview ? _view.now : 0;
        [_view removeFromSuperview];
        SovTideView *v = _view = [[SovTideView alloc] initWithFrame:host.bounds];
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        v.layer.zPosition = 40;                             // over the video and its buttons, under the cards and our menu
        v.floor = host.window ? host.window.safeAreaInsets.bottom + 49 : 0;
        [host addSubview:v];
        if (had > 0) [v p_start:had];                        // the same water on a new page
    }
    _view.hurry = seconds;
    _view.level = amount;
}
+ (void)set:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds {
    _amount = isfinite(amount) ? MIN(MAX(amount, 0), 1) : 0;
    if (!_showing) [self p_to:_amount on:host over:seconds];
}
+ (void)splash {
    if (!_view.superview || _view.now <= 0) return;
    double x = 0.2 + 0.6 * arc4random_uniform(1000) / 1000.0;
    [_view splashAt:x strength:420];
    [_view splashAt:x > 0.5 ? x - 0.35 : x + 0.35 strength:-200];
}
+ (void)showOn:(UIView *)host {
    NSUInteger mine = ++_showing;
    [self p_to:0.62 on:host over:5];
    void (^later)(double, dispatch_block_t) = ^(double s, dispatch_block_t then) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (_showing == mine) then(); });
    };
    for (int i = 1; i < 5; i++) later(i * 1.6, ^{ [self splash]; });
    __weak UIView *weak = host;
    later(13, ^{ _showing = 0; [self p_to:_amount on:weak over:4]; });
}
@end
