// Sovereign's own names in what TikTok writes down.
//   tests/run.sh traces
#import <UIKit/UIKit.h>
#import "../src/SovereignTraces.h"
#import "../src/Settings/SovHomeScreen.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

int main(void) { @autoreleasepool {
    for (NSString *t in @[@"TTKTabBarController.SovHomeGroupScreen.UIView.UITableView", @"SovLogScreen", @"TTKTabBarController.SovHomeScreen.UIView", @"{\"page\":\"SovRegionPicker\"}",
                          @"0x1 Sovereign.dylib +120", @"/var/mobile/Documents/Sovereign/journal"])
        check(SovNamesUs(t), t);
    for (NSString *t in @[@"TTKTabBarController.UIViewController.UIView", @"SovTok", @"#Soviet history", @"Sovereign citizens explained", @"AWEFeedRootViewController", @"UINavigationController", @"", @"Sov"])
        check(!SovNamesUs(t), [@"not ours: " stringByAppendingString:t]);
    check(SovNamesUs((@{@"a": @[@1, @{@"b": @"SovHomeGroupScreen"}]})), @"inside lists and dictionaries");
    check(!SovNamesUs((@{@"a": @[@1, NSNull.null]})) && !SovNamesUs(nil) && !SovNamesUs(@5), @"nothing, numbers and other things");
    check(SovIsSigning(@"embedded", @"mobileprovision") && SovIsSigning(@"embedded.mobileprovision", nil) && !SovIsSigning(@"embedded", @"plist") && !SovIsSigning(nil, nil), @"the signing profile is told from other files");
    check(SovIsOurs([SovHomeScreen new]) && !SovIsOurs(nil) && !SovIsOurs([UIViewController new]), @"by class");
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
