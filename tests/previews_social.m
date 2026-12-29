// The line about a follow, over the feed: the first time with the reason, then without, and in large type.
//   SovSocialFirst  SovSocialAgain  SovSocialLarge
#import "../src/SovereignSocial.h"

static UIWindow *sovFeed(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)s).windows.firstObject;
    return nil;
}
@interface SovSocialPerson : NSObject
@property (nonatomic, copy) NSString *userID, *customID;
@end
@implementation SovSocialPerson @end
static void sovUndone(BOOL told) {
    [NSUserDefaults.standardUserDefaults setBool:told forKey:@"SovereignFollowTold"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_followCheck"];
    SovSocialPerson *p = [SovSocialPerson new];
    p.userID = @"1"; p.customID = @"noodle.nook";
    [SovereignSocial shared].say = ^(NSString *text, NSString *detail) { [SovSocialLine show:text detail:detail in:sovFeed()]; };
    [[SovereignSocial shared] followed:p status:0 error:nil];
}
#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovSocialFirst) { sovUndone(NO); return nil; } @end
SCREEN(SovSocialAgain) { sovUndone(YES); return nil; } @end
SCREEN(SovSocialLarge) {
    if (@available(iOS 17.0, *)) sovFeed().traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    sovUndone(NO); return nil;
} @end
