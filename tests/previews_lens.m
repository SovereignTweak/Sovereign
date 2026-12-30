// The button on the fake feed, its real menu, and "About this video" with sample
// videos.
//   SovLensQuiet  SovLensBright  SovLensMenu
//   SovAboutBoosted  SovAboutPaid  SovAboutClean  SovAboutNoVideo  SovAboutFull  SovAboutBigText
#import "../src/SovereignLens.h"
#import "../src/SovereignNews.h"
#import "../src/Settings/SovHomeUI.h"
#import "../src/Settings/SovHomeScreen.h"
#import "../src/SovereignManager.h"
#import <objc/message.h>

@interface SovLensVideo : NSObject   // answers any property a video is asked for
@property (nonatomic, strong) NSDictionary *d;
@end
@implementation SovLensVideo
- (id)valueForUndefinedKey:(NSString *)k { return self.d[k]; }
+ (id)with:(NSDictionary *)d {
    SovLensVideo *v = [self new];
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    [d enumerateKeysAndObjectsUsingBlock:^(NSString *k, id x, BOOL *stop) {
        if ([x isKindOfClass:[NSDictionary class]]) x = [self with:x];
        if ([x isKindOfClass:[NSArray class]]) {
            NSMutableArray *a = [NSMutableArray array];
            for (id e in x) [a addObject:[e isKindOfClass:[NSDictionary class]] ? [self with:e] : e];
            x = a;
        }
        m[k] = x;
    }];
    v.d = m;
    return v;
}
@end

void sovInstallModules(void);   // previews_home.m

static NSNumber *daysFromNow(double d) { return @((long long)([NSDate date].timeIntervalSince1970 + d * 86400)); }

static id sovBoosted(void) {
    return [SovLensVideo with:@{
        @"itemID": @"7451234567890123456", @"descriptionString": @"the crane finally lifted it", @"region": @"US",
        @"author": @{@"customID": @"harbour.diaries"}, @"createTime": daysFromNow(-9), @"hasEverAdvertised": @NO,
        @"statistics": @{@"playCount": @1431208},
        @"boostInfo": @[@{@"region": @"US", @"targetVV": @2000000, @"endTime": daysFromNow(3)}],
        @"recReason": @{@"recReasons": @[@{@"desc": @"You watched videos like this"}, @{@"desc": @"This video is popular in the United States"}]},
        @"groupID": @"7172900000000000000",
        @"video": @{@"duration": @145404, @"interestSelectionTags": @[@"Science & Education", @"Learning"]},
        @"preloadModel": @{@"predictConfigStr": @"{\"staytime_ds\":31.36,\"finish\":0.0586,\"skip\":0.361,\"click_comment\":0.335,\"like\":0.0054,\"share_in\":0.014,\"follow\":0.0004}"},
    }];
}
static id sovPaid(void) {
    return [SovLensVideo with:@{
        @"itemID": @"7451234567890123457", @"descriptionString": @"Buldak PRICING MISTAKE on TikTok Shop, run don't walk", @"region": @"US",
        @"author": @{@"customID": @"noodle.nook"}, @"createTime": daysFromNow(-2), @"hasEverAdvertised": @YES,
        @"statistics": @{@"playCount": @88214},
        @"commerceModel": @{@"isPseudoAd": @YES, @"bcLabelTestText": @"Creator earns commission"},
        @"i18nAnchors": @[@{@"type": @33, @"keyword": @"Buldak Carbonara 5 pack"}],
    }];
}
static id sovPlain(void) {
    return [SovLensVideo with:@{
        @"itemID": @"7451234567890123458", @"descriptionString": @"my cat fell off the couch", @"region": @"CA",
        @"author": @{@"customID": @"mochi.thecat"}, @"createTime": daysFromNow(-0.2), @"statistics": @{@"playCount": @3121},
    }];
}

#define WHY(cls, video) @interface cls : NSObject @end @implementation cls \
+ (UIViewController *)sovPreview { return [SovereignAboutViewController sheetForModel:video]; } @end
WHY(SovAboutBoosted, sovBoosted())
WHY(SovAboutPaid, sovPaid())
WHY(SovAboutClean, sovPlain())
WHY(SovAboutNoVideo, nil)

// The same sheet pulled up, and with accessibility text sizes.
@interface SovAboutFull : NSObject @end
@implementation SovAboutFull
+ (UIViewController *)sovPreview {
    UIViewController *vc = [SovereignAboutViewController sheetForModel:sovBoosted()];
    vc.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
    return vc;
}
@end
@interface SovAboutBigText : SovAboutFull @end
@implementation SovAboutBigText
+ (UIViewController *)sovPreview {
    UIViewController *vc = [super sovPreview];
    if (@available(iOS 17.0, *)) vc.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return vc;
}
@end

static UIViewController *sovFeed(void) {
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) return s.windows.firstObject.rootViewController;
    return nil;
}
static void after(double s, dispatch_block_t b) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), b); }

@interface SovLensBright : NSObject @end
@implementation SovLensBright
+ (void)sovPrepare {
    sovInstallModules();
    [[SovereignLens shared] resetPosition];
}
+ (id)video { static id v; return v = v ?: sovBoosted(); }
+ (UIViewController *)sovPreview {
    [[SovereignLens shared] attachTo:sovFeed()];
    [SovereignBus postShown:[self video]];
    return nil;
}
@end

@interface SovLensQuiet : SovLensBright @end
@implementation SovLensQuiet
+ (id)video { static id v; return v = v ?: sovPaid(); }
+ (UIViewController *)sovPreview {
    [super sovPreview];
    [[SovereignLens shared] performSelector:@selector(rest)];
    return nil;
}
@end

@interface SovLensMenu : SovLensBright @end
@implementation SovLensMenu
+ (id)video { static id v; return v = v ?: sovPaid(); }
+ (UIViewController *)sovPreview {
    [super sovPreview];
    after(0.2, ^{ [[SovereignLens shared] openMenu]; });
    return nil;
}
@end

// A newer Sovereign: the badge, the menu, About and the settings.
static void sovNews(void) {
    [SovereignNews install];
    [NSUserDefaults.standardUserDefaults setObject:@{@"latest": @"9.0.2", @"line": @"The end card fits on one screen, and videos save twice as fast.", @"asked": NSDate.date, @"found": NSDate.date} forKey:@"sov_newsState"];
}
@interface SovNewsBadge : SovLensBright @end
@implementation SovNewsBadge
+ (void)sovPrepare { [super sovPrepare]; sovNews(); }
+ (id)video { return nil; }
@end
@interface SovNewsMenu : SovNewsBadge @end
@implementation SovNewsMenu
+ (UIViewController *)sovPreview { [super sovPreview]; after(0.2, ^{ [[SovereignLens shared] openMenu]; }); return nil; }
@end
@interface SovNewsAbout : NSObject @end
@implementation SovNewsAbout
+ (void)sovPrepare { sovInstallModules(); sovNews(); }
+ (UIViewController *)sovPreview { return [[UINavigationController alloc] initWithRootViewController:[SovHomeAboutScreen new]]; }
@end
@interface SovNewsNone : SovNewsAbout @end
@implementation SovNewsNone
+ (void)sovPrepare { [super sovPrepare]; [NSUserDefaults.standardUserDefaults setObject:@{@"latest": SovVersion, @"asked": NSDate.date} forKey:@"sov_newsState"]; }
@end
static void sovTold(void) {
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd";
    [NSUserDefaults.standardUserDefaults setObject:@{@"told": @[@{@"id": @"a", @"title": @"Don\u2019t update TikTok yet", @"text": @"TikTok 49 breaks a few things. A fix is on the way.", @"until": [f stringFromDate:[NSDate dateWithTimeIntervalSinceNow:86400 * 5]], @"link": @"https://github.com/SovereignTweak/Sovereign/issues/1"}]} forKey:@"sov_newsState"];
}
@interface SovNewsTold : SovNewsMenu @end
@implementation SovNewsTold
+ (void)sovPrepare { [super sovPrepare]; sovTold(); }
@end
@interface SovNewsToldBadge : SovNewsBadge @end
@implementation SovNewsToldBadge
+ (void)sovPrepare { [super sovPrepare]; sovTold(); }
@end
@interface SovNewsRead : SovNewsToldBadge @end
@implementation SovNewsRead
+ (UIViewController *)sovPreview { [super sovPreview]; after(0.2, ^{ [SovereignNews.shared read:SovereignNews.shared.announcement from:sovFeed()]; }); return nil; }
@end
@interface SovNewsHome : SovNewsAbout @end
@implementation SovNewsHome
+ (UIViewController *)sovPreview { return [[UINavigationController alloc] initWithRootViewController:[SovHomeScreen new]]; }
@end
