// The creator's own caption and no coins, against stand-ins with the names of TikTok's classes.
//   tests/run.sh tidy
#import "../src/SovereignTidy.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

@interface TTKNormalPendantController : NSObject @end @implementation TTKNormalPendantController @end
@interface TTKTimerPendantBaseController : NSObject @end @implementation TTKTimerPendantBaseController @end
@interface TTKTaskEventTimerPendantController : TTKTimerPendantBaseController @end @implementation TTKTaskEventTimerPendantController @end
@interface TTKReferralPopupController : NSObject @end @implementation TTKReferralPopupController @end
@interface TTKProfileActivityIconController : NSObject @end @implementation TTKProfileActivityIconController @end
@interface TTKShortDramaBottomButtonController : NSObject @end @implementation TTKShortDramaBottomButtonController @end

@interface AWEAwemeModel : NSObject @property BOOL isAds; @end @implementation AWEAwemeModel @end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void set(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; }
// Swift classes have the name of their module in front.
static id swift(NSString *name, Class super_) {
    Class c = objc_allocateClassPair(super_, name.UTF8String, 0);
    objc_registerClassPair(c);
    return [c new];
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    id bar = swift(@"TTKTouchPointCoreImpl.FeedBottomBarController", NSObject.class);
    id newUser = swift(@"TTKTouchPointCoreImpl.NewUserNormalTipPendantController", TTKNormalPendantController.class);
    [SovereignTidy install];

    check([SovereignTidy ownCaption], @"the creator's caption, from the start");
    AWEAwemeModel *video = [AWEAwemeModel new], *ad = [AWEAwemeModel new]; ad.isAds = YES;
    check([SovereignTidy ownCaptionOf:video] && ![SovereignTidy ownCaptionOf:ad], @"of every video, but an ad opens its own way");
    set(@"sov_ownCaption", NO);
    check(![SovereignTidy ownCaptionOf:video], @"off, of no video");
    check(![SovereignTidy ownCaption], @"off is TikTok's way");

    for (id o in @[[TTKNormalPendantController new], [TTKTaskEventTimerPendantController new], [TTKReferralPopupController new], [TTKProfileActivityIconController new], bar, newUser])
        check([SovereignTidy holdsBack:o], [NSString stringWithFormat:@"nothing for %@", [o class]]);
    for (id o in @[[TTKShortDramaBottomButtonController new], [NSObject new]])
        check(![SovereignTidy holdsBack:o], [NSString stringWithFormat:@"%@ still gets its own", [o class]]);
    check(![SovereignTidy holdsBack:nil], @"nobody");
    set(@"sov_noRewards", NO);
    check(![SovereignTidy holdsBack:[TTKNormalPendantController new]] && ![SovereignTidy holdsBack:bar], @"off is off, also after it was on");

    for (NSString *key in @[@"sov_ownCaption", @"sov_noRewards"]) {
        NSString *at = nil;
        for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:key]) at = g.title;
        check([at isEqual:@"Your feed"], [NSString stringWithFormat:@"%@ is under %@", key, at]);
    }
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
