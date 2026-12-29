// The sign of a quiet start on the fake feed, and the settings.
//   SovHushMutedSign  SovHushQuietSign  SovHushSmall  SovHushLarge  SovMomentsSettings
#import "../src/SovereignMoments.h"
#import "../src/SovereignLens.h"
#import "../src/Settings/SovHomeUI.h"

void sovInstallModules(void);          // previews_home.m

static UIViewController *sovFeed(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static void sovOpen(SovHush level, BOOL small) {
    [[SovereignLens shared] install];
    [[SovereignLens shared] attachTo:sovFeed()];
    [NSUserDefaults.standardUserDefaults setInteger:level forKey:@"sov_player_hush"];
    SovereignHush *h = [SovereignHush shared];
    h.outLoud = ^{ return YES; };
    [h openedFresh:YES];
    [h pageAppeared:sovFeed()];
    if (small) [[h valueForKey:@"sign"] shrink];
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovHushMutedSign) { sovOpen(SovHushMuted, NO); return nil; } @end
SCREEN(SovHushQuietSign) { sovOpen(SovHushQuiet, NO); return nil; } @end
SCREEN(SovHushSmall) { sovOpen(SovHushMuted, YES); return nil; } @end
SCREEN(SovHushLarge) {
    if (@available(iOS 17.0, *)) sovFeed().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
    sovOpen(SovHushMuted, NO);
    return nil;
} @end
SCREEN(SovMomentsSettings) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sovInstallModules(); [SovereignMoments install]; });
    [NSUserDefaults.standardUserDefaults setInteger:SovHushMuted forKey:@"sov_player_hush"];
    return [[UINavigationController alloc] initWithRootViewController:[[SovHomeGroupScreen alloc] initWithGroup:@"Playing and saving"]];
} @end
