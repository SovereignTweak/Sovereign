#import "SovHomePhone.h"

// Everything is drawn on a stage of this size, and the stage is scaled to the view.
static const CGFloat kW = 100, kH = 190;

#pragma mark - Pieces

static UIColor *hex(uint32_t c) { return [UIColor colorWithRed:(c >> 16 & 255) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1]; }
static UIColor *white(CGFloat a) { return [UIColor colorWithWhite:1 alpha:a]; }
static UIColor *black(CGFloat a) { return [UIColor colorWithWhite:0 alpha:a]; }
static UIColor *grayOf(UIColor *c) { CGFloat r, g, b, a; [c getRed:&r green:&g blue:&b alpha:&a]; return [UIColor colorWithWhite:0.3 * r + 0.59 * g + 0.11 * b alpha:a]; }

static CALayer *box(CALayer *in, CGRect r, CGFloat radius, UIColor *c) {
    CALayer *l = [CALayer layer];
    l.frame = r; l.cornerRadius = radius; l.backgroundColor = c.CGColor;
    if (radius) l.cornerCurve = kCACornerCurveContinuous;
    [in addSublayer:l];
    return l;
}
static CALayer *blend(CALayer *in, CGRect r, NSArray<UIColor *> *colors) {
    CAGradientLayer *l = [CAGradientLayer layer];
    l.frame = r;
    NSMutableArray *a = [NSMutableArray array]; for (UIColor *c in colors) [a addObject:(id)c.CGColor];
    l.colors = a;
    [in addSublayer:l];
    return l;
}
static CALayer *symbol(CALayer *in, NSString *name, CGFloat size, UIColor *c, CGFloat x, CGFloat y) {
    UIImage *i = [[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold]] imageWithTintColor:c renderingMode:UIImageRenderingModeAlwaysOriginal];
    CALayer *l = [CALayer layer];
    [in addSublayer:l];
    if (!i) return l;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat]; f.scale = 4;
    UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:i.size format:f] imageWithActions:^(UIGraphicsImageRendererContext *_) { [i drawAtPoint:CGPointZero]; }];
    l.contents = (id)drawn.CGImage;
    l.bounds = (CGRect){CGPointZero, i.size}; l.position = CGPointMake(x, y);
    return l;
}
static CALayer *words(CALayer *in, NSString *text, CGFloat size, UIFontWeight weight, UIColor *c, CGFloat x, CGFloat y) {
    CATextLayer *l = [CATextLayer layer];
    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    l.string = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: c}];
    l.contentsScale = 4;
    CGSize s = [(NSAttributedString *)l.string size];
    l.bounds = CGRectMake(0, 0, ceil(s.width) + 1, ceil(s.height)); l.position = CGPointMake(x, y);
    [in addSublayer:l];
    return l;
}
// The mark on something that goes away.
static CALayer *gone(CALayer *in, CGFloat x, CGFloat y) {
    CALayer *d = box(in, CGRectMake(x - 9, y - 9, 18, 18), 9, hex(0xFF3B30));
    symbol(d, @"xmark", 9, UIColor.whiteColor, 9, 9);
    return d;
}
// A symbol on a dark disc, in the middle of a video.
static CALayer *disc(CALayer *in, NSString *name, CGFloat x, CGFloat y) {
    CALayer *d = box(in, CGRectMake(x - 19, y - 19, 38, 38), 19, black(0.55));
    symbol(d, name, 17, UIColor.whiteColor, 19, 19);
    return d;
}

#pragma mark - Movement

static void run(CALayer *l, NSString *path, NSArray *values, NSArray *times, double seconds) {
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:path];
    a.values = values; a.keyTimes = times; a.duration = seconds; a.repeatCount = HUGE_VALF; a.removedOnCompletion = NO;
    NSMutableArray *ease = [NSMutableArray array];
    for (NSUInteger i = 1; i < values.count; i++) [ease addObject:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    a.timingFunctions = ease;
    [l addAnimation:a forKey:path];
}

#pragma mark - Videos

// Four made-up videos: a sunset, the sea, a hill with trees, a cat.
static CALayer *video(int which, BOOL gray) {
    UIColor *(^c)(uint32_t) = ^(uint32_t v) { return gray ? grayOf(hex(v)) : hex(v); };
    CALayer *v = [CALayer layer];
    v.frame = CGRectMake(0, 0, kW, kH); v.masksToBounds = YES;
    switch (which % 4) {
        case 0:
            blend(v, v.bounds, @[c(0xFF9A5A), c(0xE0567A), c(0x5B2F86)]);
            box(v, CGRectMake(30, 58, 40, 40), 20, c(0xFFE08A));
            box(v, CGRectMake(-30, 118, 110, 110), 55, c(0x3B1E63)); box(v, CGRectMake(48, 128, 100, 100), 50, c(0x2C1550));
            break;
        case 1:
            blend(v, v.bounds, @[c(0x8FE0FF), c(0x3FA3E8), c(0x0F4F9A)]);
            box(v, CGRectMake(62, 26, 22, 22), 11, c(0xFFFFFF));
            box(v, CGRectMake(-20, 104, 140, 100), 0, c(0x1766B5)); box(v, CGRectMake(28, 88, 40, 20), 9, c(0xFF7A59)); box(v, CGRectMake(44, 58, 5, 32), 2, c(0xFFFFFF)); box(v, CGRectMake(50, 60, 20, 22), 4, c(0xFFF3C4));
            break;
        case 2:
            blend(v, v.bounds, @[c(0xD8F39A), c(0x7CCB6B), c(0x1F6B4A)]);
            box(v, CGRectMake(-24, 104, 150, 150), 75, c(0x2E8B57));
            for (int i = 0; i < 3; i++) { box(v, CGRectMake(18 + i * 26, 84 - i % 2 * 12, 4, 40), 1, c(0x6B4A2B)); box(v, CGRectMake(7 + i * 26, 56 - i % 2 * 12, 26, 38), 13, c(0x176B45)); }
            break;
        default:
            blend(v, v.bounds, @[c(0xFFD0E4), c(0xF587B8), c(0xA6367F)]);
            for (int i = 0; i < 2; i++) { CALayer *ear = box(v, CGRectMake(27 + i * 28, 56, 18, 18), 4, c(0xF6A64B)); ear.affineTransform = CGAffineTransformMakeRotation(M_PI_4); }
            box(v, CGRectMake(22, 62, 56, 50), 24, c(0xF6A64B)); box(v, CGRectMake(36, 80, 7, 9), 3.5, c(0x2B1608)); box(v, CGRectMake(57, 80, 7, 9), 3.5, c(0x2B1608)); box(v, CGRectMake(47, 92, 6, 4), 2, c(0xE05A6A));
    }
    blend(v, CGRectMake(0, 120, kW, 70), @[black(0), black(0.45)]);
    box(v, CGRectMake(8, 152, 36, 4), 2, white(0.95)); box(v, CGRectMake(8, 160, 52, 4), 2, white(0.6));
    for (int i = 0; i < 3; i++) box(v, CGRectMake(85, 108 + i * 15, 8, 8), 4, white(0.9));
    return v;
}
// Something that is being sold, as a video.
static CALayer *deal(NSString *name, uint32_t top, uint32_t bottom) {
    CALayer *v = [CALayer layer];
    v.frame = CGRectMake(0, 0, kW, kH);
    blend(v, v.bounds, @[hex(top), hex(bottom)]);
    symbol(v, name, 38, UIColor.whiteColor, 50, 82);
    box(v, CGRectMake(12, 140, 76, 18), 9, UIColor.whiteColor); box(v, CGRectMake(30, 147, 40, 4), 2, hex(bottom));
    CALayer *tag = box(v, CGRectMake(10, 14, 22, 13), 4, hex(0xFFD23F)); words(tag, @"Ad", 9, UIFontWeightHeavy, UIColor.blackColor, 11, 6.5);
    return v;
}
// Videos below each other. Moving: one after the other, and the first comes last so that it can start again.
static CALayer *feedOf(CALayer *in, NSArray<CALayer *> *videos, CGFloat at, BOOL moving, double each) {
    CALayer *list = [CALayer layer];
    list.frame = CGRectMake(0, 0, kW, kH * videos.count);
    [videos enumerateObjectsUsingBlock:^(CALayer *v, NSUInteger i, BOOL *_) { v.frame = CGRectMake(0, kH * i, kW, kH); [list addSublayer:v]; }];
    [in addSublayer:list];
    if (moving && videos.count > 1) {
        NSMutableArray *to = [NSMutableArray array], *when = [NSMutableArray array];
        double n = videos.count - 1;
        for (NSUInteger i = 0; i < videos.count; i++) {
            [to addObject:@(-kH * i)]; [when addObject:@(i / n)];
            if (i + 1 < videos.count) { [to addObject:@(-kH * i)]; [when addObject:@((i + MAX(1 - 0.45 / each, 0.3)) / n)]; }
        }
        run(list, @"transform.translation.y", to, when, each * n);
    } else list.affineTransform = CGAffineTransformMakeTranslation(0, at);
    return list;
}
static NSArray *some(int n, BOOL gray) { NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i <= n; i++) [a addObject:video(i % n, gray)]; return a; }

static CALayer *progress(CALayer *in, CGFloat y, CGFloat part, BOOL moving, double seconds) {
    box(in, CGRectMake(8, y, 84, 3), 1.5, white(0.35));
    CALayer *l = box(in, CGRectMake(8, y, 84, 3), 1.5, UIColor.whiteColor);
    l.anchorPoint = CGPointMake(0, 0.5); l.position = CGPointMake(8, y + 1.5);
    if (moving) run(l, @"bounds.size.width", @[@0, @84], @[@0, @1], seconds); else l.bounds = CGRectMake(0, 0, 84 * part, 3);
    return l;
}
static CALayer *tabs(CALayer *in, BOOL glass, NSString *second, UIColor *color, BOOL moving) {
    CALayer *bar = glass ? box(in, CGRectMake(7, 160, 86, 22), 11, white(0.24)) : box(in, CGRectMake(0, 164, kW, 26), 0, hex(0x101012));
    if (glass) { bar.borderWidth = 0.75; bar.borderColor = white(0.55).CGColor; }
    CGFloat w = bar.bounds.size.width, y = glass ? 11 : 11;
    if (glass) {
        CALayer *spot = box(bar, CGRectMake(3, 3, 18, 16), 8, white(0.35));
        if (moving) run(spot, @"transform.translation.x", @[@0, @0, @16, @16, @64, @64, @0], @[@0, @0.2, @0.3, @0.5, @0.62, @0.85, @1], 5);
    }
    NSArray *names = @[@"house.fill", second ?: @"person.2.fill", @"plus.app.fill", @"tray.fill", @"person.fill"];
    [names enumerateObjectsUsingBlock:^(NSString *n, NSUInteger i, BOOL *_) {
        CALayer *s = symbol(bar, n, 9, i == 1 && color ? color : white(i ? 0.8 : 1), w * (i + 0.5) / 5, y);
        if (i == 1 && color && moving) run(s, @"transform.scale", @[@1, @1.35, @1, @1], @[@0, @0.15, @0.3, @1], 2.4);
    }];
    return bar;
}
static void sky(CALayer *in) {
    blend(in, in.bounds, @[hex(0x0B1030), hex(0x1B1C4B), hex(0x32265E)]);
    for (int i = 0; i < 12; i++) box(in, CGRectMake((i * 37) % 92 + 4, (i * 53) % 120 + 8, 1.6, 1.6), 0.8, white(0.4 + 0.12 * (i % 5)));
}
static void bars(CALayer *in, CGFloat y, BOOL plays, BOOL moving) {
    for (int i = 0; i < 9; i++) {
        CGFloat h = plays ? 6 + (i * 7) % 17 : 2;
        CALayer *b = box(in, CGRectMake(19 + i * 7, y - h / 2, 3.4, h), 1.7, white(plays ? 0.95 : 0.45));
        if (plays && moving) run(b, @"transform.scale.y", @[@1, @0.35, @1.25, @0.6, @1], @[@0, @0.25, @0.5, @0.75, @1], 0.9 + 0.11 * (i % 4));
    }
}
static void locked(CALayer *s, NSString *with, BOOL plays, BOOL moving) {
    blend(s, s.bounds, @[hex(0x16181F), hex(0x050507)]);
    symbol(s, @"lock.fill", 9, white(0.7), 50, 22);
    words(s, @"9:41", 25, UIFontWeightSemibold, UIColor.whiteColor, 50, 45);
    symbol(s, with, 26, plays ? hex(0x5AC8FA) : white(0.5), 50, 104);
    bars(s, 142, plays, moving);
}
static void card(CALayer *s, NSString *title, CGFloat x, CGFloat y, uint32_t color, NSString *name) {
    CALayer *c = box(s, CGRectMake(x, y, 52, 40), 8, UIColor.whiteColor);
    symbol(c, name, 14, hex(color), 26, 15);
    CALayer *t = box(c, CGRectMake(8, 27, 36, 8), 4, hex(color));
    if (title) { t.frame = CGRectMake(15, 26, 22, 11); words(t, title, 8, UIFontWeightHeavy, UIColor.whiteColor, 11, 5.5); }
}
static void sheet(CALayer *s, BOOL useful, BOOL moving) {
    [s addSublayer:video(1, NO)];
    CALayer *page = box(s, CGRectMake(0, 58, kW, 140), 12, hex(0x1C1C20));
    box(page, CGRectMake(42, 5, 16, 2.5), 1.25, white(0.3));
    for (int i = 0; i < 4; i++) {
        BOOL star = useful && i == 0;
        CALayer *r = box(page, CGRectMake(5, 14 + i * 29, 90, 26), 7, star ? hex(0x2F6BFF) : UIColor.clearColor);
        box(r, CGRectMake(5, 5, 14, 14), 7, star ? white(0.95) : @[hex(0xF6A64B), hex(0x7CCB6B), hex(0xF587B8), hex(0x8FE0FF)][i]);
        if (star) symbol(r, @"checkmark", 7, hex(0x2F6BFF), 12, 12);
        box(r, CGRectMake(25, 6, star ? 52 : 40 - i * 5, 4), 2, white(star ? 1 : 0.75)); box(r, CGRectMake(25, 14, star ? 38 : 26, 4), 2, white(star ? 0.8 : 0.4));
        if (!useful) symbol(r, @"heart.fill", 8, hex(0xFF4D6D), 81, 11);
        if (!moving) continue;
        // Useful: it comes up from the third place, and the two above make room.
        if (useful && i < 3) run(r, @"transform.translation.y", i == 0 ? @[@58, @58, @0, @0] : @[@-29, @-29, @0, @0], @[@0, @0.25, @0.45, @1], 3.6);
        if (!useful) run(r.sublayers.lastObject, @"transform.scale", @[@1, @1.35, @1, @1], @[@0, @0.12, @0.25, @1], 2 + 0.3 * i);
    }
}
static CALayer *blurry(CALayer *in) {
    CALayer *v = video(3, NO);
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat]; f.scale = 1;
    UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(14, 27) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGContextScaleCTM(c.CGContext, 14 / kW, 27 / kH); [v renderInContext:c.CGContext];
    }];
    CALayer *l = [CALayer layer];
    l.frame = in.bounds; l.contents = (id)small.CGImage; l.magnificationFilter = kCAFilterNearest;
    [in addSublayer:l];
    return l;
}

#pragma mark - The pictures

typedef void (^SovDraw)(CALayer *s, BOOL moving);

static NSDictionary<NSString *, SovDraw> *pictures(void) {
    static NSDictionary *all; static dispatch_once_t once;
    dispatch_once(&once, ^{ all = @{
        // --- how the feed ends
        @"fade": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.6);
            CALayer *g = feedOf(s, some(4, YES), 0, moving, 1.6), *hold = [CALayer layer];
            hold.frame = s.bounds; hold.masksToBounds = YES; [g removeFromSuperlayer]; [hold addSublayer:g]; [s addSublayer:hold];
            CALayer *loud = symbol(s, @"speaker.wave.3.fill", 11, UIColor.whiteColor, 18, 16), *low = symbol(s, @"speaker.fill", 11, UIColor.whiteColor, 13, 16);
            if (moving) {
                run(hold, @"opacity", @[@0, @0, @1, @1], @[@0, @0.12, @0.85, @1], 6.4);
                run(loud, @"opacity", @[@1, @1, @0, @0], @[@0, @0.12, @0.7, @1], 6.4); run(low, @"opacity", @[@0, @0, @0.6, @0.6], @[@0, @0.4, @0.8, @1], 6.4);
            } else {
                low.opacity = 0;
                CAGradientLayer *m = [CAGradientLayer layer]; m.frame = s.bounds; m.colors = @[(id)black(0).CGColor, (id)black(0).CGColor, (id)black(1).CGColor, (id)black(1).CGColor]; m.locations = @[@0, @0.3, @0.62, @1];
                hold.mask = m;
            }
        },
        @"fadewater": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.6);
            CALayer *sea = [CALayer layer]; sea.frame = CGRectMake(0, 84, kW, kH); [s addSublayer:sea];
            blend(sea, CGRectMake(0, 5, kW, kH), @[[hex(0x2AA7D8) colorWithAlphaComponent:0.72], [hex(0x0B3C77) colorWithAlphaComponent:0.9]]);
            CALayer *top = [CALayer layer]; top.frame = CGRectMake(-20, 0, kW + 60, 10); [sea addSublayer:top];
            for (int i = 0; i < 8; i++) box(top, CGRectMake(i * 20, 0, 20, 10), 5, white(0.5));
            if (moving) { run(sea, @"transform.translation.y", @[@100, @-78, @-78], @[@0, @0.88, @1], 6.4); run(top, @"transform.translation.x", @[@0, @-20], @[@0, @1], 1.6); }
        },
        @"fadeshrink": ^(CALayer *s, BOOL moving) {
            sky(s); words(s, @"9:41", 11, UIFontWeightRegular, white(0.9), 50, 22);
            CALayer *v = [CALayer layer]; v.frame = s.bounds; v.masksToBounds = YES; v.cornerRadius = 14; [s addSublayer:v];
            feedOf(v, some(4, NO), 0, moving, 1.6);
            if (moving) run(v, @"transform.scale", @[@1, @1, @0.5, @0.5], @[@0, @0.1, @0.88, @1], 6.4); else v.transform = CATransform3DMakeScale(0.62, 0.62, 1);
        },
        @"fadesound": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.6);
            CALayer *d = box(s, CGRectMake(28, 62, 44, 44), 22, black(0.55)), *loud = symbol(d, @"speaker.wave.3.fill", 19, UIColor.whiteColor, 23, 22), *low = symbol(d, @"speaker.wave.1.fill", 19, white(0.65), 19, 22);
            if (moving) { run(loud, @"opacity", @[@1, @1, @0, @0], @[@0, @0.12, @0.7, @1], 6.4); run(low, @"opacity", @[@0, @0, @1, @1], @[@0, @0.4, @0.8, @1], 6.4); } else loud.opacity = 0;
        },
        @"limit": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.5);
            progress(s, 9, 0.7, moving, 6);
            CALayer *d = box(s, CGRectMake(28, 62, 44, 44), 22, black(0.6));
            if (!moving) { words(d, @"30", 21, UIFontWeightBold, UIColor.whiteColor, 22, 22); return; }
            CALayer *end = box(s, s.bounds, 0, black(0.72)); symbol(end, @"checkmark.circle.fill", 34, UIColor.whiteColor, 50, 84);
            for (int i = 0; i < 4; i++) {
                CALayer *n = words(d, @[@"3", @"2", @"1", @"0"][i], 21, UIFontWeightBold, UIColor.whiteColor, 22, 22);
                NSMutableArray *on = [NSMutableArray array]; for (int k = 0; k < 4; k++) [on addObject:@(k == i)];
                CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"opacity"]; a.calculationMode = kCAAnimationDiscrete; a.values = on; a.keyTimes = @[@0, @0.25, @0.5, @0.75, @1]; a.duration = 6; a.repeatCount = HUGE_VALF; a.removedOnCompletion = NO;
                [n addAnimation:a forKey:@"on"];
            }
            run(end, @"opacity", @[@0, @0, @1, @1], @[@0, @0.78, @0.84, @1], 6);
        },
        @"endless": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), -96, moving, 0.9); disc(s, @"infinity", 50, 92); },
        // --- at night
        @"dusk": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.9);
            CALayer *dark = moving ? box(s, s.bounds, 0, black(0.92)) : blend(s, s.bounds, @[black(0.2), black(0.55), black(0.95)]);
            CALayer *moon = symbol(s, @"moon.fill", 24, hex(0xFFE9A8), 50, 46);
            if (moving) { run(dark, @"opacity", @[@0, @1, @1], @[@0, @0.8, @1], 7.6); run(moon, @"transform.translation.y", @[@90, @0, @0], @[@0, @0.8, @1], 7.6); run(moon, @"opacity", @[@0, @1, @1], @[@0, @0.5, @1], 7.6); }
        },
        @"cutoff": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(4, NO), 0, moving, 1.3);
            CALayer *shut = [CALayer layer]; shut.frame = s.bounds; sky(shut); [s addSublayer:shut];
            symbol(shut, @"moon.zzz.fill", 24, hex(0xFFE9A8), 50, 70); words(shut, @"11:00", 18, UIFontWeightBold, UIColor.whiteColor, 50, 106);
            if (moving) run(shut, @"transform.translation.y", @[@-190, @-190, @0, @0, @-190], @[@0, @0.45, @0.55, @0.94, @1], 5.2);
        },
        @"night": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), 0, moving, 1.5); CALayer *d = box(s, CGRectMake(8, 10, 24, 24), 12, black(0.5)); symbol(d, @"moon.fill", 11, hex(0xFFE9A8), 12, 12); },
        @"asleep": ^(CALayer *s, BOOL moving) {
            [s addSublayer:video(0, NO)];
            CALayer *dark = box(s, s.bounds, 0, black(0.72)), *z = symbol(s, @"moon.zzz.fill", 22, hex(0xFFE9A8), 50, 54), *p = disc(s, @"pause.fill", 50, 104);
            if (moving) { run(dark, @"opacity", @[@0, @0, @1, @1], @[@0, @0.25, @0.6, @1], 4.8); run(p, @"opacity", @[@0, @0, @1, @1], @[@0, @0.5, @0.6, @1], 4.8); run(z, @"opacity", @[@0, @1, @1], @[@0, @0.3, @1], 4.8); }
        },
        @"awake": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), 0, moving, 1.4); CALayer *d = box(s, CGRectMake(33, 40, 34, 34), 17, black(0.5)); symbol(d, @"zzz", 16, UIColor.whiteColor, 17, 17); },
        // --- ads
        @"noads": ^(CALayer *s, BOOL moving) {
            feedOf(s, moving ? @[video(0, NO), video(2, NO), video(0, NO)] : @[video(0, NO)], 0, moving, 2.4);
            CALayer *a = [CALayer layer]; a.frame = CGRectMake(0, 0, 60, 48); [s addSublayer:a]; a.position = CGPointMake(50, 80);
            card(a, @"Ad", 4, 4, 0xFF9500, @"tag.fill");
            CALayer *x = gone(a, 55, 6);
            if (moving) {
                run(a, @"transform.translation.x", @[@0, @0, @0, @110, @110], @[@0, @0.2, @0.55, @0.8, @1], 2.4); run(a, @"transform.rotation.z", @[@0, @0, @0, @0.7, @0.7], @[@0, @0.2, @0.55, @0.8, @1], 2.4);
                run(a, @"opacity", @[@0, @1, @1, @1, @0, @0], @[@0, @0.12, @0.55, @0.75, @0.82, @1], 2.4); run(x, @"transform.scale", @[@0.01, @0.01, @1.2, @1, @1], @[@0, @0.3, @0.42, @0.5, @1], 2.4);
            } else { a.affineTransform = CGAffineTransformMakeRotation(0.24); a.position = CGPointMake(60, 78); }
        },
        @"labeled": ^(CALayer *s, BOOL moving) {
            [s addSublayer:video(1, NO)];
            CALayer *a = [CALayer layer], *b = [CALayer layer]; a.frame = CGRectMake(20, 22, 60, 48); b.frame = CGRectMake(20, 84, 60, 48); [s addSublayer:a]; [s addSublayer:b];
            card(a, @"Ad", 4, 4, 0xFF9500, @"tag.fill"); gone(a, 55, 6); card(b, nil, 4, 4, 0x8E8E93, @"cart.fill");
            a.opacity = 0.75;
            if (moving) run(a, @"opacity", @[@1, @1, @0, @0, @1], @[@0, @0.35, @0.5, @0.9, @1], 3);
        },
        @"ads": ^(CALayer *s, BOOL moving) { feedOf(s, moving ? @[deal(@"tag.fill", 0xFFB340, 0xE5631E), video(0, NO), deal(@"cart.fill", 0x5AC8FA, 0x2F5BD8), video(2, NO), deal(@"tag.fill", 0xFFB340, 0xE5631E)] : @[video(0, NO), deal(@"tag.fill", 0xFFB340, 0xE5631E)], -84, moving, 1.5); },
        @"onlyads": ^(CALayer *s, BOOL moving) { feedOf(s, @[deal(@"tag.fill", 0xFFB340, 0xE5631E), deal(@"cart.fill", 0x5AC8FA, 0x2F5BD8), deal(@"percent", 0xF587B8, 0xB0267A), deal(@"tag.fill", 0xFFB340, 0xE5631E)], moving ? 0 : 0, moving, 1.3); },
        // --- the Shop
        @"shopnone": ^(CALayer *s, BOOL moving) { feedOf(s, some(2, NO), 0, moving, 1.9); tabs(s, NO, nil, nil, moving); },
        @"shopsome": ^(CALayer *s, BOOL moving) { feedOf(s, some(2, NO), 0, moving, 1.9); tabs(s, NO, @"bag.fill", hex(0xFFD23F), moving); },
        @"shopall": ^(CALayer *s, BOOL moving) {
            feedOf(s, some(2, NO), 0, moving, 1.9); tabs(s, NO, @"bag.fill", hex(0xFFD23F), moving);
            CALayer *c = box(s, CGRectMake(8, 116, 62, 28), 7, UIColor.whiteColor); CALayer *t = box(c, CGRectMake(4, 4, 20, 20), 5, hex(0xFFE7B0)); symbol(t, @"bag.fill", 10, hex(0xE5631E), 10, 10);
            box(c, CGRectMake(29, 7, 28, 4), 2, black(0.65)); box(c, CGRectMake(29, 16, 17, 5), 2.5, hex(0xFF3B30));
            if (moving) run(c, @"transform.translation.x", @[@-76, @0, @0, @-76], @[@0, @0.2, @0.88, @1], 1.9);
        },
        // --- the look
        @"plain": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), 0, moving, 1.7); tabs(s, NO, nil, nil, moving); },
        @"glass": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), 0, moving, 1.7); tabs(s, YES, nil, nil, moving); },
        // --- the end of a video
        @"loop": ^(CALayer *s, BOOL moving) { [s addSublayer:video(3, NO)]; progress(s, 176, 0.8, moving, 2.2); CALayer *d = disc(s, @"arrow.counterclockwise", 50, 36); if (moving) run(d, @"transform.rotation.z", @[@0, @0, @(-2 * M_PI)], @[@0, @0.6, @1], 2.2); },
        @"repeats": ^(CALayer *s, BOOL moving) {
            feedOf(s, moving ? @[video(3, NO), video(1, NO), video(3, NO)] : @[video(3, NO)], 0, moving, 4.5); progress(s, 176, 0.8, moving, 1.5);
            CALayer *d = box(s, CGRectMake(24, 24, 52, 24), 12, black(0.55));
            for (int i = 0; i < 3; i++) { box(d, CGRectMake(9 + i * 13, 8, 8, 8), 4, white(0.3)); CALayer *on = box(d, CGRectMake(9 + i * 13, 8, 8, 8), 4, UIColor.whiteColor); if (moving) run(on, @"opacity", i == 0 ? @[@1, @1, @1, @1] : i == 1 ? @[@0, @0, @1, @1] : @[@0, @0, @1, @1], i == 1 ? @[@0, @0.31, @0.35, @1] : @[@0, @0.64, @0.68, @1], 4.5); }
        },
        @"next": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), -92, moving, 2); if (moving) progress(s, 176, 1, YES, 2); else disc(s, @"arrow.up", 50, 98); },
        @"stops": ^(CALayer *s, BOOL moving) {
            [s addSublayer:video(3, NO)]; CALayer *dark = box(s, s.bounds, 0, black(0.35)), *p = disc(s, @"pause.fill", 50, 92), *l = progress(s, 176, 1, NO, 1);
            if (moving) { run(l, @"bounds.size.width", @[@0, @84, @84], @[@0, @0.5, @1], 4.4); for (CALayer *x in @[dark, p]) run(x, @"opacity", @[@0, @0, @1, @1], @[@0, @0.5, @0.56, @1], 4.4); }
        },
        // --- a locked phone
        @"lockstop": ^(CALayer *s, BOOL moving) { locked(s, @"speaker.slash.fill", NO, moving); },
        @"lockheadphones": ^(CALayer *s, BOOL moving) { locked(s, @"headphones", YES, moving); },
        @"lockspeaker": ^(CALayer *s, BOOL moving) { locked(s, @"speaker.wave.3.fill", YES, moving); },
        // --- no connection
        @"offline": ^(CALayer *s, BOOL moving) { feedOf(s, some(4, NO), 0, moving, 1.6); CALayer *d = box(s, CGRectMake(8, 10, 26, 24), 12, black(0.55)); symbol(d, @"wifi.slash", 11, UIColor.whiteColor, 13, 12); },
        @"offlinestop": ^(CALayer *s, BOOL moving) {
            box(s, s.bounds, 0, hex(0x1C1C20)); symbol(s, @"wifi.slash", 30, white(0.55), 50, 82); box(s, CGRectMake(24, 114, 52, 4), 2, white(0.3)); box(s, CGRectMake(33, 123, 34, 4), 2, white(0.2));
            if (moving) run(s.sublayers[1], @"opacity", @[@1, @0.35, @1], @[@0, @0.5, @1], 2.4);
        },
        // --- comments, posts
        @"useful": ^(CALayer *s, BOOL moving) { sheet(s, YES, moving); },
        @"theirs": ^(CALayer *s, BOOL moving) { sheet(s, NO, moving); },
        @"sharp": ^(CALayer *s, BOOL moving) {
            [s addSublayer:video(3, NO)]; CALayer *b = blurry(s); b.hidden = !moving; if (moving) run(b, @"opacity", @[@1, @1, @0, @0], @[@0, @0.2, @0.4, @1], 3.6);
            CALayer *t = box(s, CGRectMake(9, 11, 27, 16), 5, UIColor.whiteColor); words(t, @"HD", 11, UIFontWeightHeavy, UIColor.blackColor, 13.5, 8);
        },
        @"soft": ^(CALayer *s, BOOL moving) { [s addSublayer:video(3, NO)]; CALayer *b = blurry(s); if (moving) run(b, @"opacity", @[@0, @0, @1, @1], @[@0, @0.2, @0.4, @1], 3.6); },
    }; });
    return all;
}

@implementation SovHomePhone { CALayer *_stage; }

+ (NSArray<NSString *> *)arts { return pictures().allKeys; }

- (instancetype)initWithArt:(NSString *)art {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, kW, kH)])) return nil;
    _art = [art copy];
    self.backgroundColor = UIColor.blackColor;
    self.clipsToBounds = YES;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.userInteractionEnabled = NO;
    [self.heightAnchor constraintEqualToAnchor:self.widthAnchor multiplier:kH / kW].active = YES;
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;       // iOS takes animations away in the background
    [c addObserver:self selector:@selector(draw) name:UIApplicationWillEnterForegroundNotification object:nil];
    [c addObserver:self selector:@selector(draw) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
    [self draw];
    return self;
}
- (void)setArt:(NSString *)art { if ([_art isEqual:art]) return; _art = [art copy]; [self draw]; }
- (void)setMoving:(BOOL)moving { if (_moving == moving) return; _moving = moving; [self draw]; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (_moving && self.window) [self draw]; }

- (void)draw {
    [_stage removeFromSuperlayer];
    _stage = [CALayer layer];
    _stage.anchorPoint = CGPointZero; _stage.bounds = CGRectMake(0, 0, kW, kH); _stage.masksToBounds = YES;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    SovDraw how = pictures()[_art];
    if (how) how(_stage, _moving && !UIAccessibilityIsReduceMotionEnabled());
    [self.layer addSublayer:_stage];
    [CATransaction commit];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat by = self.bounds.size.width / kW;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _stage.position = CGPointZero; _stage.transform = CATransform3DMakeScale(by, by, 1);
    self.layer.cornerRadius = 14 * by;
    [CATransaction commit];
}
@end
