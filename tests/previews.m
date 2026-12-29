// What the simulator host shows for each screen. One category per screen.
// This file: the home screen on a normal day. The rest are in previews_home.m.
#import "../src/Settings/SovHomeScreen.h"
#import "../src/SovereignCore.h"

NSString *sovSampleDay(void);          // previews_home.m
void sovInstallModules(void);

@implementation SovHomeScreen (SovPreview)
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); }
+ (UIViewController *)sovPreview {
    return [[UINavigationController alloc] initWithRootViewController:[SovHomeScreen new]];
}
@end
