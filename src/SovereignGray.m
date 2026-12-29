#import "SovereignGray.h"

// A filter on the window's own layer is there and enabled on the phone, and changes
// nothing (measured 2026-12-27: colour 64 of 255 before and after). A gray view on top that
// passes on only its saturation takes the colour out, videos included: 64, 37 at half, 0.
static UIView *sovCover;
static NSMutableDictionary<NSString *, NSNumber *> *sovAsked;

@implementation SovereignGray

+ (double)amount {
    double most = 0;
    for (NSNumber *n in sovAsked.allValues) most = MAX(most, n.doubleValue);
    return most;
}

+ (UIWindow *)p_window {
    UIWindow *first = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow) return w;
            first = first ?: w;
        }
    }
    return first;
}

+ (void)set:(double)amount for:(NSString *)who over:(NSTimeInterval)seconds {
    sovAsked = sovAsked ?: [NSMutableDictionary dictionary];
    sovAsked[who] = isfinite(amount) && amount > 0 ? @(MIN(amount, 1)) : nil;
    double most = [self amount];
    UIWindow *w = [self p_window];
    if (most > 0 && !w) return;
    if (most > 0 && sovCover.window != w) {
        [sovCover removeFromSuperview];
        UIView *v = sovCover = [[UIView alloc] initWithFrame:w.bounds];
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        v.backgroundColor = UIColor.grayColor;
        v.layer.compositingFilter = @"saturationBlendMode";
        v.layer.zPosition = 9000;                     // under the dark of SovereignCalm
        v.userInteractionEnabled = NO;
        v.accessibilityElementsHidden = YES;
        v.alpha = 0;
        [w addSubview:v];
    }
    UIView *cover = sovCover;
    if (!cover || fabs(cover.alpha - most) < 0.001) { if (most <= 0) [self p_drop]; return; }
    [UIView animateWithDuration:seconds delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ cover.alpha = most; } completion:^(BOOL done) { if ([self amount] <= 0) [self p_drop]; }];
}
+ (void)p_drop { [sovCover removeFromSuperview]; sovCover = nil; }
@end
