// What Sovereign answers for the glass look, and that it stays out of the way otherwise.
//   tests/run.sh glass
#import "../src/SovereignCore.h"
#import "../src/SovereignGlass.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static BOOL isYes(id v) { return v == (id)kCFBooleanTrue; }         // as a "true" from the server arrives
static BOOL here(BOOL yes) { Method m = class_getClassMethod([SovereignGlass class], @selector(offered)); method_setImplementation(m, imp_implementationWithBlock(^BOOL(id me) { return yes; })); return yes; }

// TikTok's own bar hangs in its own controller, and this Mac would put it somewhere else.
@interface Tabs : UITabBarController @property (nonatomic, strong) UITabBar *own; @end
@implementation Tabs
- (UITabBar *)tabBar { return self.own ?: super.tabBar; }
@end

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];

    NSString *bar = @"ttk_tabbar_liquid_glass_config", *behind = @"enable_liquid_glass_smaller_450";
    NSString *kit = @"tux_liquid_glass_enabled", *parts = @"tux_liquid_glass_component_versions", *banner = @"social_iap_liquid_glass_enable";
    check(!SovGlassAnswers(NO, NO, nil).count, @"off: TikTok gets its own answers");
    NSDictionary *a = SovGlassAnswers(YES, NO, nil);
    check([[NSSet setWithArray:a.allKeys] isEqual:([NSSet setWithObjects:bar, behind, nil])], @"the tab bar is two flags");
    check([a[bar] count] == 3 && isYes(a[bar][@"ttk_tabbar_liquid_glass_enabled"]) && isYes(a[bar][@"ttk_tabbar_non_fullscreen_liquid_glass_enabled"]) && isYes(a[bar][@"ttk_tabbar_fold_screen_liquid_glass_enabled"]) && isYes(a[behind]), @"and all of it is a plain yes");
    a = SovGlassAnswers(NO, YES, nil);
    check([[NSSet setWithArray:a.allKeys] isEqual:([NSSet setWithObjects:kit, parts, banner, nil])] && isYes(a[kit]) && isYes(a[banner]), @"menus and pop-ups are three others");
    BOOL text = [a[parts] count] == 12;
    for (id k in a[parts]) text &= [k isKindOfClass:[NSString class]] && [a[parts][k] isEqual:@"48.3.0"];
    check(text, @"twelve parts, each with a version. One that is not text would switch them all off");
    check(SovGlassAnswers(YES, YES, nil).count == 5, @"both together");
    check([NSPropertyListSerialization propertyList:SovGlassAnswers(YES, YES, nil) isValidForFormat:NSPropertyListBinaryFormat_v1_0], @"nothing in it that a server could not send");

    a = SovGlassAnswers(YES, YES, bar);
    check(a.count == 1 && a[bar], @"to try one at a time: only the bar");
    a = SovGlassAnswers(YES, YES, @"toast sheet");
    check(a.count == 2 && isYes(a[kit]) && [a[parts] count] == 2 && a[parts][@"toast"] && a[parts][@"sheet"], @"only two of the parts");
    check(isYes(SovGlassAnswers(NO, YES, @"in_app_push")[banner]) && !SovGlassAnswers(YES, YES, @"nonsense").count && SovGlassAnswers(YES, YES, @"").count == 5, @"the banner goes with its flag, nonsense is nothing, and no words mean all");

    check([SovereignGlass owns:bar] && [SovereignGlass owns:parts] && ![SovereignGlass owns:@"feed_play_progress_continue_config"] && ![SovereignGlass owns:nil], @"both lists are answered before TikTok has one of its own");

    // From here on as a phone that has glass, and as one that does not.
    here(NO);
    check(![SovereignGlass answersForBar:YES menus:YES].count, @"before iOS 26 nothing is answered, whatever a backup brought along");
    check(![SovHomeCatalog rowForKey:@"sov_glassBar"] && ![SovHomeCatalog rowForKey:@"sov_glassMenus"], @"and nothing is offered");
    here(YES);
    check([SovereignGlass answersForBar:YES menus:YES].count == 5 && ![SovereignGlass answersForBar:NO menus:NO].count, @"with iOS 26 it is");
    [SovereignRegistry addSection:@"Something of a module" rows:@[@{@"key": @"sov_test", @"title": @"Test", @"detail": @""}]];      // the list is put together again
    NSString *place = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:@"sov_glassBar"] || [r[@"key"] isEqual:@"sov_glassMenus"]) place = [place ?: @"" stringByAppendingFormat:@"%@, ", g.title];
    check([place isEqual:@"Screen and buttons, Screen and buttons, "], @"both are under Screen and buttons");
    check([[[SovHomeCatalog search:@"liquid glass"] valueForKeyPath:@"@unionOfArrays.rows"] count] == 2, @"and found as \"liquid glass\"");
    for (NSString *k in @[@"sov_glassBar", @"sov_glassMenus"]) {
        check(![SovereignManager on:k] && [[SovHomeCatalog defaultValues][k] isEqual:@NO], [k stringByAppendingString:@" is off from the start"]);
        check([SovereignGuard coversKey:k], @"and goes off with everything else after two failed starts");
        BOOL touched = NO;
        for (NSDictionary *p in [SovHomeCatalog presets]) touched |= [p[@"values"][k] boolValue];
        check(!touched, @"no preset turns it on");
    }

    Tabs *tabs = [Tabs new];
    UIViewController *page = [UIViewController new];
    tabs.view.frame = CGRectMake(0, 0, 440, 956);
    [tabs addChildViewController:page]; page.view.frame = tabs.view.bounds; [tabs.view addSubview:page.view];
    tabs.own = [[UITabBar alloc] initWithFrame:CGRectMake(0, 873, 440, 83)]; [tabs.view addSubview:tabs.own];
    UIView *low = [[UIView alloc] initWithFrame:CGRectMake(0, 100, 440, 700)]; [page.view addSubview:low];
    check(SovTabsTop(page.view) == 873 && SovTabsTop(low) == 773, @"it asks TikTok's bar where it begins");
    tabs.own.hidden = YES;
    check(SovTabsTop(page.view) == CGFLOAT_MAX && SovTabsTop([UIView new]) == CGFLOAT_MAX && SovTabsTop(nil) == CGFLOAT_MAX, @"without a bar there is nothing to stay clear of");

    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
