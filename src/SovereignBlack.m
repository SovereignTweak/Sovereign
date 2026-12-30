#import "SovereignBlack.h"
#import "SovereignCore.h"
#import "SovereignManager.h"

static NSString *const kBlack = @"sov_pureBlack";
static const CGFloat kLayers[] = {1, 0, 0.09, 0.13};      // how light each may be. TikTok's are 0.07 to 0.29
static const CGFloat kDark = 0.35;                        // lighter than this is light mode, or not a surface
static const CGFloat kTint = 0.06;                        // TikTok's older dark has a little blue in it

NSInteger SovBlackLayer(NSString *name) {
    static NSDictionary<NSString *, NSNumber *> *layers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // The older names, still used on many screens.
        NSMutableDictionary *d = [@{@"BGPrimary": @1, @"BGReverse": @1, @"BGSecondary": @2, @"BGLevitation": @2, @"BGPlaceholderOpaque": @2,
                                    @"BGTertiary": @3, @"BGQuaternary": @3, @"BGQuinary": @3} mutableCopy];
        for (NSString *what in @[@"UIPageFlat", @"UIPageGrouped", @"UISheetFlat", @"UISheetGrouped"]) for (NSInteger i = 1; i <= 3; i++) {
            NSString *n = [NSString stringWithFormat:@"%@%ld", what, (long)i];
            // Constants are called TUXColorUIPageFlat1 and say UIPageFlat1; both are asked for.
            for (NSString *x in @[n, [n stringByAppendingString:@"Elevated"]]) d[x] = d[[@"TUXColor" stringByAppendingString:x]] = @(i);
        }
        layers = d;
    });
    return [name isKindOfClass:[NSString class]] ? layers[name].integerValue : 0;
}

UIColor *SovBlackened(UIColor *plain, NSInteger layer) {
    CGFloat r, g, b, a;
    if (layer < 1 || layer > 3 || ![plain getRed:&r green:&g blue:&b alpha:&a]) return plain;
    CGFloat most = MAX(r, MAX(g, b)), least = MIN(r, MIN(g, b));
    if (most > kDark || most - least > kTint || most <= kLayers[layer]) return plain;
    return [UIColor colorWithWhite:kLayers[layer] alpha:a];
}

@implementation SovereignBlack

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kBlack: @NO}];
    [SovereignRegistry addSection:@"Dark screen" rows:@[
        @{@"key": kBlack, @"title": @"Pure black", @"detail": @"Makes comments, your inbox, profiles and settings completely black when TikTok is in dark mode.",
          @"note": @"Close and reopen TikTok to see it everywhere.", @"was": @"oled amoled dark mode theme gray background night battery"},
    ]];
}

+ (BOOL)on { return [SovereignManager on:kBlack]; }

+ (UIColor *)color:(UIColor *)theirs named:(NSString *)name {
    NSInteger layer = SovBlackLayer(name);      // first: most names are for text
    if (!layer || !theirs || ![self on]) return theirs;
    // Theirs may answer differently each time it is asked, so it is asked each time.
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return SovBlackened([theirs resolvedColorWithTraitCollection:traits], layer);
    }];
}

@end
