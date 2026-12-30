#import <Network/Network.h>
#import "SovereignRoom.h"
#import "SovereignGlass.h"
#import <objc/message.h>

static const double kSmallest = 0.6;                        // of its size, at the end
static const double kAbove = 0.82;                          // so much of the space that is won goes over it: that is where the time is
static const CGFloat kTabs = 46;                            // "Following | For You", under the top of the screen
static const CGFloat kTimeSize = 96;                        // points; drawn once, and scaled

#pragma mark - What it is like outside

// Somewhere in that part of the world. Only for how long the days are.
static double sovLatitude(NSString *zone) {
    NSArray *places = @[@[@"Australia/", @-32], @[@"Pacific/Auckland", @-39], @[@"Pacific/Honolulu", @21], @[@"Pacific/", @-15],
        @[@"America/Argentina", @-34], @[@"America/Santiago", @-33], @[@"America/Sao_Paulo", @-23], @[@"America/Lima", @-12], @[@"America/Bogota", @5], @[@"America/Mexico", @19], @[@"America/Anchorage", @61],
        @[@"Africa/Johannesburg", @-26], @[@"Africa/Cairo", @30], @[@"Africa/", @5],
        @[@"Asia/Singapore", @1], @[@"Asia/Jakarta", @-6], @[@"Asia/Manila", @14], @[@"Asia/Bangkok", @14], @[@"Asia/Ho_Chi", @11], @[@"Asia/Kolkata", @21], @[@"Asia/Calcutta", @21], @[@"Asia/Dubai", @25],
        @[@"Asia/", @35], @[@"Europe/", @50]];
    for (NSArray *p in places) if ([zone hasPrefix:p[0]]) return [p[1] doubleValue];
    return 40;
}
double SovRoomSun(NSDate *when, NSTimeZone *zone, BOOL *rising) {
    double rad = M_PI / 180, lat = sovLatitude(zone.name) * rad;
    NSCalendar *c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    c.timeZone = zone;
    double day = [c ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitYear forDate:when];
    double standard = [zone secondsFromGMTForDate:when] - [zone daylightSavingTimeOffsetForDate:when];      // the sun knows no summer time
    double hour = fmod(fmod(when.timeIntervalSince1970 + standard, 86400) + 86400, 86400) / 3600;
    double tilt = -23.44 * cos(2 * M_PI * (day + 10) / 365.25) * rad;
    if (rising) *rising = hour < 12;
    return asin(sin(lat) * sin(tilt) + cos(lat) * cos(tilt) * cos(15 * (hour - 12) * rad)) / rad;
}
double SovRoomMoon(NSDate *when) {
    double days = (when.timeIntervalSince1970 - 947182440) / 86400, month = 29.530588853;       // the new moon of 6 January 2000
    return fmod(fmod(days, month) + month, month) / month;
}

static UIColor *sovHex(uint32_t c) { return [UIColor colorWithRed:(c >> 16 & 255) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1]; }
static UIColor *sovMix(UIColor *a, UIColor *b, double k) {
    CGFloat x[4], y[4];
    [a getRed:x green:x + 1 blue:x + 2 alpha:x + 3]; [b getRed:y green:y + 1 blue:y + 2 alpha:y + 3];
    return [UIColor colorWithRed:x[0] + (y[0] - x[0]) * k green:x[1] + (y[1] - x[1]) * k blue:x[2] + (y[2] - x[2]) * k alpha:x[3] + (y[3] - x[3]) * k];
}
// Four colors of the sky, one of the ground and one of the clouds, for some heights of the sun. The top
// is never lighter than white numbers can stand on.
typedef struct { double sun; uint32_t c[6]; } SovHour;
static const SovHour kEvening[] = {
    {-18, {0x070B1D, 0x0E1636, 0x18224C, 0x26315F, 0x04070F, 0x2B3560}}, {-10, {0x0F1840, 0x27295F, 0x4C3C78, 0x7F557F, 0x0C0E22, 0x4A3F72}},
    {-4, {0x1D2B63, 0x514784, 0xA7658C, 0xE99378, 0x1B1836, 0xC27A92}}, {0, {0x2C4685, 0x7A67A0, 0xDD8683, 0xFFB673, 0x2E2747, 0xF2A08C}},
    {7, {0x356CAE, 0x7D9FCB, 0xE2BE9F, 0xFFD795, 0x40504F, 0xFFE3C4}}, {22, {0x2F74C0, 0x5C9BD8, 0x9CC6EA, 0xD6E8F2, 0x44705F, 0xFFFFFF}}, {90, {0x2A6FBF, 0x5296DA, 0x93C3EC, 0xD3E8F5, 0x467A5E, 0xFFFFFF}}};
static const SovHour kMorning[] = {
    {-18, {0x070B1D, 0x0E1636, 0x18224C, 0x26315F, 0x04070F, 0x2B3560}}, {-10, {0x12204A, 0x2C3A70, 0x55588C, 0x8E7392, 0x0D1226, 0x4F5584}},
    {-4, {0x24407F, 0x5E6FA6, 0xA98DAF, 0xEFB0A0, 0x1F2340, 0xC79BB2}}, {0, {0x355C9F, 0x7E93C2, 0xDDADB4, 0xFFCF9F, 0x33385A, 0xF6BFB4}},
    {7, {0x3E77B8, 0x8AB0D8, 0xDCCBC6, 0xFFE2B4, 0x45605E, 0xFFF0E0}}, {22, {0x2F74C0, 0x5C9BD8, 0x9CC6EA, 0xD6E8F2, 0x44705F, 0xFFFFFF}}, {90, {0x2A6FBF, 0x5296DA, 0x93C3EC, 0xD3E8F5, 0x467A5E, 0xFFFFFF}}};
static NSArray<UIColor *> *sovColors(double sun, BOOL rising) {
    const SovHour *h = rising ? kMorning : kEvening;
    int n = sizeof kEvening / sizeof *kEvening, i = 0;
    sun = isfinite(sun) ? MIN(MAX(sun, h[0].sun), h[n - 1].sun) : 90;
    while (i < n - 2 && sun > h[i + 1].sun) i++;
    double k = (sun - h[i].sun) / (h[i + 1].sun - h[i].sun);
    NSMutableArray *out = [NSMutableArray array];
    for (int j = 0; j < 6; j++) [out addObject:sovMix(sovHex(h[i].c[j]), sovHex(h[i + 1].c[j]), k)];
    return out;
}
NSArray<UIColor *> *SovRoomSky(double sun, BOOL rising) { return [sovColors(sun, rising) subarrayWithRange:NSMakeRange(0, 4)]; }

#pragma mark - The picture of it

// The same stars every night.
static double sovChance(uint32_t *seed) { *seed = *seed * 1664525u + 1013904223u; return (*seed >> 8) / 16777216.0; }

static void sovGlow(CGContextRef c, CGPoint at, CGFloat wide, CGFloat high, UIColor *color, double strength) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    NSArray *stops = @[(id)[color colorWithAlphaComponent:strength].CGColor, (id)[color colorWithAlphaComponent:strength * 0.38].CGColor, (id)[color colorWithAlphaComponent:0].CGColor];
    CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)stops, (CGFloat[]){0, 0.42, 1});
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, at.x, at.y);
    CGContextScaleCTM(c, 1, high / wide);
    CGContextDrawRadialGradient(c, g, CGPointZero, 0, CGPointZero, wide, 0);
    CGContextRestoreGState(c);
    CGGradientRelease(g); CGColorSpaceRelease(rgb);
}

static UIImage *sovPicture(CGSize size, double sun, BOOL rising, double moon, double hour) {
    NSArray<UIColor *> *colors = sovColors(sun, rising);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 2; format.opaque = YES;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    double night = MIN(MAX((-sun - 5) / 9, 0), 1), day = MIN(MAX((sun + 2) / 10, 0), 1);
    CGFloat w = size.width, h = size.height, horizon = h * 0.86;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef c = context.CGContext;
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        NSMutableArray *sky = [NSMutableArray array];
        for (int i = 0; i < 4; i++) [sky addObject:(id)colors[i].CGColor];
        CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)sky, (CGFloat[]){0, 0.34, 0.68, 1});
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, horizon), kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g);

        // The sun goes from the left to the right in a day. The light around it is what one sees.
        CGPoint at = CGPointMake(w * MIN(MAX((hour - 5) / 14, 0.04), 0.96), horizon - (horizon * 0.95) * sin(MIN(MAX(sun, -6), 70) * M_PI / 180));
        UIColor *warm = sovMix(sovHex(rising ? 0xFFD9A8 : 0xFFB05E), sovHex(0xFFF6DC), day);
        if (sun > -9) {
            double near = 1 - MIN(fabs(sun) / 14, 1), up = MIN((sun + 9) / 9, 1);
            CGContextSetBlendMode(c, kCGBlendModeScreen);
            sovGlow(c, at, w * 0.95, h * 0.30, warm, up * (0.14 + 0.61 * near));
            // High up it would stand behind the time.
            double disc = MIN(MAX((sun + 2) / 3, 0), 1) * MIN(MAX((32 - sun) / 14, 0), 1);
            if (disc > 0) sovGlow(c, at, w * 0.26, w * 0.26, sovHex(0xFFFBEF), 0.75 * disc);
            CGContextSetBlendMode(c, kCGBlendModeNormal);
        }

        uint32_t seed = 41;
        for (int i = 0; i < 190; i++) {
            double x = sovChance(&seed) * w, y = pow(sovChance(&seed), 1.25) * horizon, big = sovChance(&seed), bright = sovChance(&seed), tint = sovChance(&seed);
            double r = big > 0.95 ? 1.15 : big > 0.7 ? 0.75 : 0.45, a = night * (0.22 + 0.68 * bright) * (1 - 0.75 * y / horizon);
            if (a < 0.02) continue;
            [[sovMix(sovHex(0xCFE0FF), sovHex(0xFFEFD6), tint) colorWithAlphaComponent:a] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - r, y - r, 2 * r, 2 * r)] fill];
            if (big > 0.95) sovGlow(c, CGPointMake(x, y), 7, 7, UIColor.whiteColor, a * 0.35);
        }

        // As full as the one outside. Under the tabs on the left, where the time does not reach.
        double lit = (1 - cos(2 * M_PI * moon)) / 2;
        if (night > 0 && lit > 0.03) {
            CGFloat r = 15;
            CGPoint m = CGPointMake(w * 0.075, h * 0.42);
            sovGlow(c, m, 74, 74, sovHex(0xBFD0FF), 0.30 * night * lit);
            UIBezierPath *p = [UIBezierPath bezierPath];
            BOOL waxing = moon < 0.5;
            [p addArcWithCenter:m radius:r startAngle:-M_PI_2 endAngle:M_PI_2 clockwise:waxing];
            for (int i = 0; i <= 40; i++) {                 // and back along the edge of the shadow
                double t = M_PI_2 - M_PI * i / 40;
                [p addLineToPoint:CGPointMake(m.x + (waxing ? 1 : -1) * r * cos(2 * M_PI * moon) * cos(t), m.y + r * sin(t))];
            }
            [p closePath];
            [[sovHex(0xF4F1E6) colorWithAlphaComponent:0.92 * night] setFill];
            [p fill];
        }

        double clouds = MAX(day * 0.5, (1 - MIN(fabs(sun) / 9, 1)) * 0.5);
        if (clouds > 0.02) {
            seed = 7;
            NSArray *banks = @[@[@0.90, @0.235, @0.30], @[@0.05, @0.335, @0.24], @[@0.97, @0.50, @0.20], @[@0.02, @0.64, @0.26], @[@0.95, @0.735, @0.22], @[@0.30, @0.12, @0.26]];
            for (NSArray *b in banks) for (int i = 0; i < 9; i++) {
                double x = ([b[0] doubleValue] + (sovChance(&seed) - 0.5) * [b[2] doubleValue] * 1.7) * w, y = ([b[1] doubleValue] + (sovChance(&seed) - 0.5) * 0.026) * h;
                double wide = w * [b[2] doubleValue] * (0.35 + 0.45 * sovChance(&seed));
                sovGlow(c, CGPointMake(x, y), wide, wide * (0.10 + 0.10 * sovChance(&seed)), colors[5], clouds * (0.35 + 0.3 * sovChance(&seed)));
            }
        }

        // Hills, the far ones in the air between.
        for (int i = 0; i < 3; i++) {
            UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectNull];
            double base = horizon + h * (0.004 + 0.042 * i), high = h * (0.024 - 0.003 * i);
            [p removeAllPoints];
            [p moveToPoint:CGPointMake(0, h)];
            for (int x = 0; x <= 60; x++) {
                double t = x / 60.0;
                [p addLineToPoint:CGPointMake(w * t, base - high * (sin(t * (4.1 + i) + 1.9 * i + 0.4) + 0.45 * sin(t * (9.3 - i) + 2.6 * i) + 0.10 * sin(t * 31 + i)))];
            }
            [p addLineToPoint:CGPointMake(w, h)];
            [p closePath];
            [sovMix(sovMix(colors[3], colors[2], 0.4), colors[4], 0.38 + 0.27 * i) setFill];
            [p fill];
        }

        // A little grain, or the night comes in steps.
        enum { kGrain = 96 };
        static uint8_t dots[kGrain * kGrain * 4];
        seed = 99;
        for (int i = 0; i < kGrain * kGrain; i++) { uint8_t v = sovChance(&seed) > 0.5 ? 6 : 0; dots[4 * i] = dots[4 * i + 1] = dots[4 * i + 2] = v; dots[4 * i + 3] = 6; }
        CGContextRef small = CGBitmapContextCreate(dots, kGrain, kGrain, 8, kGrain * 4, rgb, kCGImageAlphaPremultipliedLast);
        CGImageRef grain = CGBitmapContextCreateImage(small);
        CGContextDrawTiledImage(c, CGRectMake(0, 0, kGrain / 2, kGrain / 2), grain);
        CGImageRelease(grain); CGContextRelease(small); CGColorSpaceRelease(rgb);
    }];
}

#pragma mark - The room

// The clock of the screen holds on to who it calls.
@interface SovRoomClock : NSObject { @public __weak SovRoomView *view; } @end
@interface SovRoomView () <UIGestureRecognizerDelegate>
- (void)p_find:(UIView *)page;
- (void)p_frame:(CADisplayLink *)link;
- (void)p_start:(double)level;
- (void)p_wake;
@end
@implementation SovRoomClock
- (void)tick:(CADisplayLink *)link { if (view) [view p_frame:link]; else [link invalidate]; }
@end

@implementation SovRoomView {
    CALayer *_world, *_shadow, *_picture;
    CAShapeLayer *_hole, *_rim;
    NSMutableArray<CALayer *> *_twinkling;
    UILabel *_time, *_leave;
    CADisplayLink *_link;
    CFTimeInterval _last;
    NSTimer *_minute;
    double _sun, _moon;
    CGSize _painted;
    NSUInteger _painting;
    __weak UIView *_table;
    BOOL _calm;                                             // Reduce Motion: each step at once, and quiet stars
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _hurry = 1.5;
    _sun = NAN;
    _calm = UIAccessibilityIsReduceMotionEnabled();
    _world = [CALayer layer]; _picture = [CALayer layer]; _shadow = [CALayer layer];
    _hole = [CAShapeLayer layer]; _hole.fillRule = kCAFillRuleEvenOdd;
    _shadow.shadowColor = UIColor.blackColor.CGColor; _shadow.shadowOpacity = 0.42; _shadow.shadowRadius = 22; _shadow.shadowOffset = CGSizeMake(0, 12);
    [_world addSublayer:_picture]; [_world addSublayer:_shadow];
    _world.mask = _hole;
    [self.layer addSublayer:_world];
    _twinkling = [NSMutableArray array];
    uint32_t seed = 5;
    for (int i = 0; i < 16; i++) {
        CALayer *s = [CALayer layer];
        double r = 1 + 0.8 * sovChance(&seed);
        s.bounds = CGRectMake(0, 0, 2 * r, 2 * r); s.cornerRadius = r; s.backgroundColor = UIColor.whiteColor.CGColor;
        s.name = [NSString stringWithFormat:@"%f %f %f", sovChance(&seed), sovChance(&seed), sovChance(&seed)];
        [self.layer addSublayer:s];
        [_twinkling addObject:s];
    }
    _rim = [CAShapeLayer layer];
    _rim.fillColor = nil; _rim.strokeColor = [UIColor colorWithWhite:1 alpha:0.28].CGColor; _rim.lineWidth = 1;
    [self.layer addSublayer:_rim];

    _door = [UIControl new];
    _door.isAccessibilityElement = YES;
    _door.accessibilityTraits = UIAccessibilityTraitButton;
    _door.accessibilityLabel = @"Leave my feed";
    [_door addTarget:self action:@selector(p_leave) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_door];
    _time = [UILabel new];
    _time.font = [UIFont systemFontOfSize:kTimeSize weight:UIFontWeightThin];
    _leave = [UILabel new];
    _leave.text = @"Tap the sky to leave your feed";
    _leave.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _leave.adjustsFontForContentSizeCategory = YES;
    _leave.maximumContentSizeCategory = UIContentSizeCategoryExtraExtraLarge;
    for (UILabel *l in @[_time, _leave]) {
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = UIColor.whiteColor;
        l.layer.shadowColor = UIColor.blackColor.CGColor; l.layer.shadowOpacity = 0.22; l.layer.shadowRadius = 9; l.layer.shadowOffset = CGSizeZero;
        l.isAccessibilityElement = NO;
        [_door addSubview:l];
    }
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_leave)];
    tap.delegate = self;
    [self addGestureRecognizer:tap];
    // The list does not hear what begins here, and a thumb does not look where it begins.
    for (NSNumber *way in @[@(UISwipeGestureRecognizerDirectionUp), @(UISwipeGestureRecognizerDirectionDown)]) {
        UISwipeGestureRecognizer *s = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(p_swiped:)];
        s.direction = way.unsignedIntegerValue;
        [self addGestureRecognizer:s];
    }
    return self;
}
- (void)dealloc { [_link invalidate]; [_minute invalidate]; _videos.layer.sublayerTransform = CATransform3DIdentity; }

#pragma mark Being there

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate]; _link = nil;
    [_minute invalidate]; _minute = nil;
    if (!self.window) return;
    SovRoomClock *clock = [SovRoomClock new];
    clock->view = self;
    _link = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _last = 0;
    __weak SovRoomView *me = self;
    _minute = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [me look]; }];
    _minute.tolerance = 0.3;
    [NSRunLoop.mainRunLoop addTimer:_minute forMode:NSRunLoopCommonModes];
    [self look];
    [self p_twinkle];
}
- (void)willMoveToSuperview:(UIView *)page {
    [super willMoveToSuperview:page];
    if (!page) [self p_find:nil];
}

// The list of videos and the view it lies in, which has to fill the page and to be nobody else's: then it can be drawn smaller.
- (void)p_find:(UIView *)page {
    UIView *found = nil, *list = nil;
    for (UIView *root in page.subviews) {
        if (root == self || !CGSizeEqualToSize(root.bounds.size, page.bounds.size)) continue;
        for (UIView *v in root.subviews) if ([v isKindOfClass:UITableView.class] && fabs(v.bounds.size.width - page.bounds.size.width) < 1 && v.bounds.size.height > page.bounds.size.height * 0.7) { found = root; list = v; }
        if (found) break;
    }
    if (found && found != _videos && !CATransform3DIsIdentity(found.layer.sublayerTransform)) found = nil;
    if (_videos && _videos != found) _videos.layer.sublayerTransform = CATransform3DIdentity;
    _videos = found;
    _table = list;
}

#pragma mark Moving

- (void)setLevel:(double)l {
    _level = isfinite(l) ? MIN(MAX(l, 0), 1) : 0;
    if (_calm || !self.window) { _now = _level; [self p_draw]; }
    [self p_wake];
}
- (void)p_start:(double)level { _now = level; }
- (void)p_wake { if (_link.paused) { _last = 0; _link.paused = NO; } }
- (void)step:(double)seconds {
    seconds = isfinite(seconds) ? MIN(MAX(seconds, 0), 0.1) : 0;
    _now += (_level - _now) * (1 - exp(-seconds / MAX(_hurry / 3, 0.05)));
    if (fabs(_level - _now) < 0.0005) _now = _level;
    [self p_draw];
}
- (void)p_frame:(CADisplayLink *)link {
    double dt = _last ? link.timestamp - _last : 1.0 / 60;
    _last = link.timestamp;
    [self step:dt];
    if (_now != _level) return;
    link.paused = YES;                                      // nothing to do until the next video
    if (_level <= 0) [self removeFromSuperview];
}

#pragma mark Drawing

- (void)layoutSubviews { [super layoutSubviews]; [self look]; [self p_draw]; }
- (BOOL)isOpen { return _door.alpha > 0.35; }

- (void)p_draw {
    UIView *page = self.superview;
    CGSize s = self.bounds.size;
    if (!page || s.width < 1) return;
    if (!_videos || _videos.superview != page || _table.superview != _videos) [self p_find:page];
    if (_videos && [page.subviews indexOfObjectIdenticalTo:self] < [page.subviews indexOfObjectIdenticalTo:_videos]) [page insertSubview:self aboveSubview:_videos];
    double much = s.width > s.height ? 0 : _now;           // on its side, the video has the whole screen
    // Down to TikTok's bar with the tabs.
    CGRect whole = _videos ? _table.frame : CGRectMake(0, 0, s.width, s.height - (self.window ? self.window.safeAreaInsets.bottom + 49 : 0));
    // When that is glass the list goes on behind it (SovereignGlass.h). The picture ends up clear of the tabs.
    double under = MAX(CGRectGetMaxY(whole) - SovTabsTop(page), 0), above = MAX(MIN(kAbove, 1 - (under + 10) / MAX(whole.size.height * (1 - kSmallest), 1)), 0);
    double small = 1 - (1 - kSmallest) * much;
    CGSize fits = CGSizeMake(whole.size.width * small, whole.size.height * small);
    _seen = CGRectMake(whole.origin.x + (whole.size.width - fits.width) / 2, whole.origin.y + (whole.size.height - fits.height) * above, fits.width, fits.height);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_videos) {
        CGPoint c = CGPointMake(_videos.bounds.size.width * _videos.layer.anchorPoint.x, _videos.bounds.size.height * _videos.layer.anchorPoint.y);
        CATransform3D t = CATransform3DMakeScale(small, small, 1);
        t.m41 = _seen.origin.x - whole.origin.x * small - c.x * (1 - small);
        t.m42 = _seen.origin.y - whole.origin.y * small - c.y * (1 - small);
        _videos.layer.sublayerTransform = much <= 0 ? CATransform3DIdentity : t;
    }
    double round = MIN(much * 5, 1);
    UIBezierPath *frame = [UIBezierPath bezierPathWithRoundedRect:_seen cornerRadius:26 * round];
    CGRect sky = CGRectMake(0, 0, s.width, CGRectGetMaxY(whole));
    UIBezierPath *around = [UIBezierPath bezierPathWithRect:sky];
    [around appendPath:frame];
    _world.shouldRasterize = NO;
    _world.frame = _picture.frame = _shadow.frame = _hole.frame = _rim.frame = sky;
    _hole.path = around.CGPath;
    _shadow.shadowPath = frame.CGPath;
    _rim.path = frame.CGPath;
    _rim.opacity = round;
    _world.hidden = much <= 0;
    // Still for most of the time, so it is put together once, not with every picture of the video.
    _world.rasterizationScale = page.traitCollection.displayScale ?: 2;
    _world.shouldRasterize = _now == _level;
    double dark = MIN(MAX((-_sun - 7) / 6, 0), 1);
    CGRect keep = CGRectInset(_seen, -6, -6);
    for (CALayer *l in _twinkling) {
        NSArray<NSString *> *at = [l.name componentsSeparatedByString:@" "];
        l.position = CGPointMake(at[0].doubleValue * s.width, 8 + at[1].doubleValue * sky.size.height * 0.7);
        l.hidden = !(dark > 0 && much > 0) || CGRectContainsPoint(keep, l.position);
        l.opacity = 0.75 * dark;
    }

    CGFloat top = whole.origin.y + (self.window ? self.window.safeAreaInsets.top : 0) + kTabs, room = CGRectGetMinY(_seen) - top;
    _door.frame = CGRectMake(0, top, s.width, MAX(room, 0));
    CGFloat line = ceil(_leave.intrinsicContentSize.height), tall = _time.font.lineHeight;
    double both = MIN(MAX((room - 78) / 24, 0), 1);         // the time first, and then the words under it
    CGFloat size = MIN(MAX((room - 6 - both * (line + 8)) / tall, 0.1), 1);
    CGSize digits = _time.intrinsicContentSize;
    size = MIN(size, (s.width - 48) / MAX(digits.width, 1));
    _time.transform = CGAffineTransformIdentity;
    _time.bounds = CGRectMake(0, 0, digits.width, tall);
    CGFloat height = tall * size + both * (line - 2), from = (room - height) * 0.42;
    _time.center = CGPointMake(s.width / 2, from + tall * size / 2);
    _time.transform = CGAffineTransformMakeScale(size, size);
    _leave.frame = CGRectMake(16, from + tall * size - 2, s.width - 32, line);
    double shows = MIN(MAX((room - 22) / 22, 0), 1);
    _door.alpha = shows;
    _time.alpha = 0.94;
    _leave.alpha = 0.86 * MAX(both * 2 - 1, 0);
    _door.accessibilityElementsHidden = !self.isOpen;
    [CATransaction commit];
}

#pragma mark The hour

- (void)look {
    NSDate *when = SovereignRoom.clock();
    NSTimeZone *zone = SovereignRoom.zone;
    static NSDateFormatter *hours, *spoken;
    if (!hours) {
        hours = [NSDateFormatter new]; spoken = [NSDateFormatter new];
        spoken.timeStyle = NSDateFormatterShortStyle;
        NSString *own = [NSDateFormatter dateFormatFromTemplate:@"jmm" options:0 locale:NSLocale.currentLocale] ?: @"H:mm";      // as the phone writes it, without AM and PM
        own = [[own componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"abB"]] componentsJoinedByString:@""];
        hours.dateFormat = [own stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    hours.timeZone = spoken.timeZone = zone;
    NSString *text = [hours stringFromDate:when];
    if (![text isEqual:_time.text]) { _time.text = text; _door.accessibilityValue = [spoken stringFromDate:when]; [self p_draw]; }
    BOOL rising = NO;
    double sun = SovRoomSun(when, zone, &rising), moon = SovRoomMoon(when);
    CGSize size = CGSizeMake(self.bounds.size.width, _videos ? CGRectGetMaxY(_table.frame) : self.bounds.size.height - (self.window ? self.window.safeAreaInsets.bottom + 49 : 0));
    if (size.width < 1 || size.height < 1) return;
    if (fabs(sun - _sun) < 0.4 && CGSizeEqualToSize(size, _painted)) return;
    BOOL first = isnan(_sun);
    _sun = sun; _moon = moon; _painted = size;
    NSUInteger mine = ++_painting;
    double hour = fmod(fmod(when.timeIntervalSince1970 + [zone secondsFromGMTForDate:when] - [zone daylightSavingTimeOffsetForDate:when], 86400) + 86400, 86400) / 3600;
    if (first) _picture.backgroundColor = SovRoomSky(sun, rising)[1].CGColor;
    __weak SovRoomView *me = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *image = sovPicture(size, sun, rising, moon, hour);
        dispatch_async(dispatch_get_main_queue(), ^{ [me p_hang:image turn:mine]; });
    });
    [self p_draw];
}
- (void)p_hang:(UIImage *)image turn:(NSUInteger)turn {
    if (turn != _painting) return;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.5];
    _picture.contents = (id)image.CGImage;
    [CATransaction commit];
}
- (void)p_twinkle {
    if (_calm) return;
    for (CALayer *l in _twinkling) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        double chance = [[l.name componentsSeparatedByString:@" "][2] doubleValue];
        a.fromValue = @1; a.toValue = @0.35;
        a.duration = 1.6 + 2.6 * chance; a.timeOffset = 3 * chance;
        a.autoreverses = YES; a.repeatCount = HUGE_VALF;
        a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [l addAnimation:a forKey:@"twinkle"];
    }
}

#pragma mark Touches

// Inside the frame everything is TikTok's.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (_now <= 0.02 || _world.hidden || CGRectContainsPoint(_seen, p) || p.y > CGRectGetMaxY(_world.frame)) return nil;
    return [super hitTest:p withEvent:e];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t { return ![t.view isDescendantOfView:_door]; }
- (void)p_leave {
    if (!self.isOpen) return;                               // a thin edge is not a door yet
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft] impactOccurred];
    if (SovereignRoom.onLeave) SovereignRoom.onLeave();
}
- (void)p_swiped:(UISwipeGestureRecognizer *)s {
    SEL go = NSSelectorFromString(s.direction == UISwipeGestureRecognizerDirectionUp ? @"scrollToNextVideo" : @"scrollToPreviousVideo");     // v16@0:8
    for (UIResponder *r = self.superview; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) {
        if ([r respondsToSelector:go]) ((void (*)(id, SEL))objc_msgSend)(r, go);
        return;
    }
}
- (BOOL)accessibilityElementsHidden { return !self.isOpen; }
- (NSArray *)accessibilityElements { return self.isOpen ? @[_door] : @[]; }
@end

// A VPN can look like a network in airplane mode. TikTok decides by its own answer when to offer
// its offline videos.   AWEOfflineVideoConfigUtils +getCurrentNetworkStatus  q16@0:8   0 none, 1 Wi-Fi, 2 cellular
static BOOL sovTikTokOffline(void) {
    Class c = NSClassFromString(@"AWEOfflineVideoConfigUtils");
    SEL ask = NSSelectorFromString(@"getCurrentNetworkStatus");
    return [c respondsToSelector:ask] && ((NSInteger (*)(id, SEL))objc_msgSend)(c, ask) == 0;
}

@implementation SovereignRoom
static SovRoomView *_view;
static double _amount, _wanted;                             // asked for; and what "Try the room" makes of it
static __weak UIView *_page;
static NSUInteger _showing;
static BOOL _comments, _offline, _noPath;                   // what iOS says; TikTok is asked too
static dispatch_block_t _onLeave;
static NSDate *(^_clock)(void);
static NSTimeZone *_zone;

+ (SovRoomView *)view { return _view; }
+ (double)amount { return _amount; }
+ (dispatch_block_t)onLeave { return _onLeave; }
+ (void)setOnLeave:(dispatch_block_t)b { _onLeave = [b copy]; }
+ (NSDate *(^)(void))clock { return _clock ?: ^{ return [NSDate date]; }; }
+ (void)setClock:(NSDate *(^)(void))c { _clock = [c copy]; }
+ (NSTimeZone *)zone { return _zone ?: NSTimeZone.localTimeZone; }
+ (void)setZone:(NSTimeZone *)z { _zone = z; }

+ (void)p_to:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds {
    _wanted = amount;
    if (host) _page = host;
    host = _page;
    if (amount > 0) [self p_followNetwork];
    if (_comments || _offline || host.bounds.size.width > host.bounds.size.height) amount = 0;
    if (amount > 0 && host && _view.superview != host) {
        double had = _view.superview ? _view.now : 0;
        [_view removeFromSuperview];
        SovRoomView *v = _view = [[SovRoomView alloc] initWithFrame:host.bounds];
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        // Right over the videos: what we and TikTok put on the page after them stays in front of the sky.
        [host addSubview:v];
        [v p_find:host];
        if (v.videos) [host insertSubview:v aboveSubview:v.videos];
        [v look];
        if (had > 0) [v p_start:had];                       // as small as before on a new page
    }
    _view.hurry = seconds;
    _view.level = amount;
    if (amount <= 0 && !_view.window) { [_view removeFromSuperview]; _view = nil; }
}
+ (void)set:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds {
    _amount = isfinite(amount) ? MIN(MAX(amount, 0), 1) : 0;
    // Another screen may have closed its comments without a word.
    SEL ask = NSSelectorFromString(@"isCommentPanelShowing");                   // B16@0:8
    for (UIResponder *r = _comments ? host : nil; r; r = r.nextResponder) if ([r respondsToSelector:ask]) { _comments = ((BOOL (*)(id, SEL))objc_msgSend)(r, ask); break; }
    _offline = _noPath || sovTikTokOffline();               // each video asks again
    if (!_showing) [self p_to:_amount on:host over:seconds];
}
+ (void)commentsShowing:(BOOL)showing {
    if (_comments == showing) return;
    _comments = showing;
    if (_wanted > 0) [self p_to:_wanted on:nil over:showing ? 0.35 : 0.9];
}
+ (BOOL)offline { return _offline; }
+ (void)setOffline:(BOOL)off {
    _noPath = off;
    off = off || sovTikTokOffline();
    if (_offline == off) return;
    _offline = off;
    if (_wanted > 0) [self p_to:_wanted on:nil over:off ? 0.35 : 2];
}
+ (void)p_followNetwork {
    static nw_path_monitor_t eye; static dispatch_once_t once;
    dispatch_once(&once, ^{
        eye = nw_path_monitor_create();
        nw_path_monitor_set_queue(eye, dispatch_get_main_queue());
        nw_path_monitor_set_update_handler(eye, ^(nw_path_t path) { self.offline = nw_path_get_status(path) == nw_path_status_unsatisfied; });
        nw_path_monitor_start(eye);
    });
}
+ (void)showOn:(UIView *)host {
    NSUInteger mine = ++_showing;
    [self p_to:0.9 on:host over:5];
    __weak UIView *weak = host;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(11 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (_showing == mine) { _showing = 0; [self p_to:_amount on:weak over:4]; }
    });
}
@end
