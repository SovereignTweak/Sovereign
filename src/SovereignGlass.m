#import "SovereignGlass.h"

static NSString *const kBar = @"ttk_tabbar_liquid_glass_config", *const kBehind = @"enable_liquid_glass_smaller_450";
static NSString *const kKit = @"tux_liquid_glass_enabled", *const kParts = @"tux_liquid_glass_component_versions", *const kBanner = @"social_iap_liquid_glass_enable";
static NSString *const kSince = @"48.3.0";      // the TikTok this was read in. An older one goes on without
static NSString *const kPartNames = @"button menu intro_panel toast center_toast bottom_toast floating_notice in_app_push modal popover sheet dialog";

NSDictionary<NSString *, id> *SovGlassAnswers(BOOL bar, BOOL menus, NSString *only) {
    NSArray *some = only.length ? [only componentsSeparatedByString:@" "] : nil;
    BOOL (^wanted)(NSString *) = ^BOOL(NSString *name) { return !some || [some containsObject:name]; };
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (bar && wanted(kBar)) d[kBar] = @{@"ttk_tabbar_liquid_glass_enabled": @YES, @"ttk_tabbar_non_fullscreen_liquid_glass_enabled": @YES,
                                         @"ttk_tabbar_fold_screen_liquid_glass_enabled": @YES};
    if (bar && wanted(kBehind)) d[kBehind] = @YES;
    NSMutableDictionary *parts = [NSMutableDictionary dictionary];
    if (menus) for (NSString *p in [kPartNames componentsSeparatedByString:@" "]) if (wanted(p)) parts[p] = kSince;
    if (parts.count) { d[kKit] = @YES; d[kParts] = [parts copy]; }
    if (parts[@"in_app_push"]) d[kBanner] = @YES;
    return d;
}

CGFloat SovTabsTop(UIView *page) {
    for (UIResponder *r = page; r; r = r.nextResponder) {
        if (![r isKindOfClass:[UITabBarController class]]) continue;
        UITabBar *bar = ((UITabBarController *)r).tabBar;
        return bar.superview && !bar.hidden ? CGRectGetMinY([page convertRect:bar.bounds fromView:bar]) : CGFLOAT_MAX;
    }
    return CGFLOAT_MAX;
}

@implementation SovereignGlass

+ (BOOL)offered {
    if (@available(iOS 26.0, *)) return YES;
    return NO;
}

+ (NSDictionary<NSString *, id> *)answersForBar:(BOOL)bar menus:(BOOL)menus {
    if (![self offered]) return @{};
    NSString *only = nil;
    return SovGlassAnswers(bar, menus, only);
}

+ (BOOL)owns:(NSString *)flag { return [flag isEqual:kBar] || [flag isEqual:kParts]; }

@end
