// The settings screens with believable data. Each class here is a name for
// tests/shot.sh.
#import "../src/Settings/SovHomeScreen.h"
#import "../src/Settings/SovHomeHealth.h"
#import "../src/Settings/SovHomeToday.h"
#import "../src/SovereignCopies.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignFar.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignRecorder.h"
#import "../src/SovereignRules.h"
#import "../src/SovereignSave.h"
#import "../src/SovereignSession.h"
#import <objc/runtime.h>

static NSString *support(NSString *file) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Sovereign"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:file];
}

// Writes today's file before anything reads it, and fresh settings.
NSString *sovSampleDay(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    for (NSString *k in [d persistentDomainForName:NSBundle.mainBundle.bundleIdentifier].allKeys) [d removeObjectForKey:k];
    for (NSString *k in @[@"sov_ads", @"sov_saveButton", @"sov_eyeButton", @"sov_progressBar", @"sov_savePictures", @"sov_copyBios", @"sov_longBio", @"sov_longComments"]) [d setBool:YES forKey:k];
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyy-MM-dd";
    NSString *day = [f stringFromDate:NSDate.date];
    [d setObject:day forKey:@"sov_today_stamp"];
    [d setInteger:143 forKey:@"sov_vids_today"];
    NSArray *items = @[
        @[@"@dailyfinds.co", @"the viral ice roller is finally back in stock, link below", @(SovKindPitch), @"Caption says \"link below\" and \"back in stock\"", @4100],
        @[@"@marcus.lifts", @"leg day but make it loud", @(SovKindRule), @"You muted #gymtok until Friday", @3300],
        @[@"@glowkitchen", @"3 ingredient noodles that changed my life", @(SovKindShop), @"Sells a TikTok Shop product: Ceramic Ramen Bowl Set", @2400],
        @[@"@studio.lena", @"my morning routine", @(SovKindDisguised), @"Disclosure label: \"studio.lena earns commission\"", @1500],
        @[@"@noodle.nook", @"Buldak PRICING MISTAKE?? run don't walk before they fix it", @(SovKindDisguised), @"Someone paid for this video, but TikTok treats it like a normal one", @600],
        @[@"@petcornershop", @"he LOVES this thing", @(SovKindShop), @"Sells a TikTok Shop product: Self-Heating Cat Bed", @120]];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *i in items) [rows addObject:@{@"who": i[0], @"text": i[1], @"kind": [i[2] stringValue], @"why": i[3], @"when": [NSDate dateWithTimeIntervalSinceNow:-[i[4] doubleValue]]}];
    NSString *path = support(@"today.plist");
    [@{@"day": day, @"counts": @{@(SovKindShop).stringValue: @14, @(SovKindDisguised).stringValue: @9, @(SovKindPitch).stringValue: @4, @(SovKindRule).stringValue: @3}, @"items": rows, @"seen": @[]} writeToFile:path atomically:YES];
    [NSFileManager.defaultManager removeItemAtPath:support(@"launch.plist") error:nil];
    return path;
}

// What each module adds from its %ctor: the real rows and the real menu.
void sovInstallModules(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [SovereignCopies install];
        for (NSString *n in @[@"SovereignCalm", @"SovereignAfter", @"SovereignMeet", @"SovereignPack", @"SovereignBreath", @"SovereignChapters", @"SovereignTidy"]) if ([NSClassFromString(n) respondsToSelector:@selector(install)]) [NSClassFromString(n) performSelector:@selector(install)];
        [[SovereignLens shared] install];
        [SovereignRules install];
        [SovereignPlayer install];
        [SovereignJournal install];
        [SovereignFar install];
        [SovereignSession install];
        [SovereignRecorder install];
    });
}

// There is no TikTok in the simulator, so every lookup would fail. Show a phone
// where almost all of them work.
@implementation SovHomeHealth (SovPreview)
+ (void)load {
    method_exchangeImplementations(class_getClassMethod(self, @selector(check)), class_getClassMethod(self, @selector(sovSampleCheck)));
}
+ (instancetype)sovSampleCheck {
    BOOL sick = getenv("SOV_SCREEN") && strstr(getenv("SOV_SCREEN"), "Health");
    SovHomeHealth *h = [self checkHooks:[self hooks] log:sick ? @"no property: AWEAwemeModel.shareInfo" : @""];
    NSInteger n = 0;
    for (SovHealthItem *i in h.items) {
        i.missing = @[];
        i.found = i.total;
        if (sick && [i.title isEqual:@"Always use HDR"]) { i.found = 0; i.missing = @[@"TTKMainOwnPlayer -enableHDR10", @"VELensOnekeyEnhanceAlgorithm -mDisableHdr"]; }
        if (sick && [i.title isEqual:@"Block Shop cards"]) { i.found -= 2; i.missing = @[@"TTKECSearchFYPSearchCardNormalPage -startEcomRequest", @"TTKECFeedGoodsCardBasePage -setModel:"]; }
        n++;
    }
    h.items = [h.items sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(SovHealthItem *a, SovHealthItem *b) { return [@(b.state) compare:@(a.state)]; }];
    h.version = SovBuiltFor;
    return h;
}
@end

static UIViewController *under(UIViewController *vc) {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[SovHomeScreen new]];
    nav.navigationBar.prefersLargeTitles = YES;
    if (vc) [nav pushViewController:vc animated:NO];
    return nav;
}

#define SCREEN(name, setup, vc) \
    @interface name : NSObject @end @implementation name \
    + (void)sovPrepare { sovSampleDay(); sovInstallModules(); setup; } \
    + (UIViewController *)sovPreview { return under(vc); } @end

static void on(NSArray *keys) { for (NSString *k in keys) [NSUserDefaults.standardUserDefaults setBool:YES forKey:k]; }
static SovHomeChangesScreen *preset(NSUInteger i) {
    NSDictionary *p = [SovHomeCatalog presets][i];
    return [[SovHomeChangesScreen alloc] initWithName:p[@"title"] intro:p[@"detail"] changes:[SovHomeCatalog changesTo:p[@"values"]] leftAlone:p[@"all"] ? [SovHomeCatalog leftAlone] : nil];
}

#define GROUP(title) [[SovHomeGroupScreen alloc] initWithGroup:title]
SCREEN(HomeAds, , GROUP(@"Ads and shopping"))
SCREEN(HomeFeed, on(@[@"sov_ghost", @"sov_feed_filter"]); [NSUserDefaults.standardUserDefaults setObject:@"spoiler, gym" forKey:@"sov_kw_block"], GROUP(@"Your feed"))
SCREEN(HomeHistory, , GROUP(@"History"))
SCREEN(HomeCalm, on(@[@"sov_session"]), GROUP(@"Calm"))
SCREEN(HomeButtons, , GROUP(@"Screen and buttons"))
SCREEN(HomePlaying, on(@[@"sov_oneSpeed"]), GROUP(@"Playing and saving"))
SCREEN(HomePrivacy, , GROUP(@"Privacy"))
SCREEN(HomeComments, , GROUP(@"Comments and profiles"))
SCREEN(HomeCamera, , GROUP(@"Camera and posting"))
SCREEN(HomeRegion, on(@[@"sov_regionOn"]), GROUP(@"Region and extras"))

// The pages as questions, from the top and further down.
#define ASK(title) [[NSClassFromString(@"SovHomeAskScreen") alloc] performSelector:@selector(initWithPage:) withObject:title]
SCREEN(AskAds, , ASK(@"Ads and shopping"))
SCREEN(AskFeed, on(@[@"sov_drop_ai"]), ASK(@"Your feed"))
SCREEN(AskCalm, on(@[@"sov_calm_drain", @"sov_session_night"]), ASK(@"Calm"))
SCREEN(AskCalmBoth, on(@[@"sov_calm_drain", @"sov_session"]), ASK(@"Calm"))
SCREEN(AskScreen, , ASK(@"Screen and buttons"))
SCREEN(AskStage, on(@[@"sov_hideShareElement"]), ([[NSClassFromString(@"SovHomeAskScreen") alloc] performSelector:@selector(initWithPage:at:) withObject:@"Screen and buttons" withObject:@"What do you want on a video?"]))
SCREEN(AskPlaying, , ASK(@"Playing and saving"))
SCREEN(AskPrivacy, on(@[@"sov_locationStarve"]), ASK(@"Privacy"))
SCREEN(AskComments, , ASK(@"Comments and profiles"))
SCREEN(AskHistory, , ASK(@"History"))
SCREEN(AskCamera, , ASK(@"Camera and posting"))
SCREEN(AskRegion, , ASK(@"Region and extras"))

// The end of a long list.
static UIViewController *end(UIViewController *nav) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableView *t = [(SovHomeList *)((UINavigationController *)nav).topViewController tableView];
        [t setContentOffset:CGPointMake(0, t.contentSize.height - t.bounds.size.height + t.adjustedContentInset.bottom)];
    });
    return nav;
}
#define END(name, setup, vc) \
    @interface name : NSObject @end @implementation name \
    + (void)sovPrepare { sovSampleDay(); sovInstallModules(); setup; } \
    + (UIViewController *)sovPreview { return end(under(vc)); } @end
END(HomeEnd, , nil)
END(HomeCalmEnd, on(@[@"sov_session"]), GROUP(@"Calm"))
END(HomeRegionEnd, , GROUP(@"Region and extras"))
END(HomeFeedEnd, , GROUP(@"Your feed"))
END(AskAdsEnd, , ASK(@"Ads and shopping"))
END(AskCalmEnd, on(@[@"sov_calm_drain"]), ASK(@"Calm"))
END(AskScreenEnd, , ASK(@"Screen and buttons"))
END(AskPlayingEnd, , ASK(@"Playing and saving"))
END(AskPrivacyEnd, , ASK(@"Privacy"))

// A phone for every picture, standing still and moving.
@interface AskPhones : NSObject @end @implementation AskPhones
+ (UIViewController *)sovPreview {
    UIViewController *vc = [UIViewController new]; vc.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    Class phone = NSClassFromString(@"SovHomePhone"); NSArray *arts = [[phone performSelector:@selector(arts)] sortedArrayUsingSelector:@selector(compare:)];
    CGFloat w = 58; NSUInteger k = 0;
    for (NSString *a in arts) {
        UIView *p = [[phone alloc] performSelector:@selector(initWithArt:) withObject:a]; p.translatesAutoresizingMaskIntoConstraints = YES; [p removeConstraints:p.constraints];
        p.frame = CGRectMake(12 + (k % 6) * (w + 5), 62 + (k / 6) * 130, w, w * 1.9); [vc.view addSubview:p]; if (getenv("SOV_MOVES")) [p setValue:@YES forKey:@"moving"];
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12 + (k % 6) * (w + 5), 62 + (k / 6) * 130 + w * 1.9, w, 12)]; l.text = a; l.font = [UIFont systemFontOfSize:9]; l.textAlignment = NSTextAlignmentCenter; [vc.view addSubview:l]; k++;
    }
    return vc;
} @end

// Only what is wrong, on one screen: a warning under a switch, and the question before a risky one.
@interface HomeRisk : NSObject @end
@implementation HomeRisk
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); on(@[@"sov_ghost"]); }
+ (UIViewController *)sovPreview {
    SovHomeGroupScreen *s = [[SovHomeGroupScreen alloc] initWithGroup:@"Your feed"];
    UIViewController *nav = under(s);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [s.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:s.sections.count - 1] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    });
    return nav;
}
@end
@interface SovHomeList (Peek)
- (void)turn:(NSDictionary *)row on:(BOOL)on;
@end
@interface HomeAsk : NSObject @end
@implementation HomeAsk
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); }
+ (UIViewController *)sovPreview {
    SovHomeGroupScreen *s = [[SovHomeGroupScreen alloc] initWithGroup:@"Privacy"];
    UIViewController *nav = under(s);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [s turn:[SovHomeCatalog rowForKey:@"sov_eventPipeDrop"] on:YES];
    });
    return nav;
}
@end

SCREEN(HomePresets, , [SovHomePresetsScreen new])
SCREEN(HomeCalmPreset, , preset(1))
SCREEN(HomeEverything, , preset(2))
SCREEN(HomeBackup, , [SovHomeBackupScreen new])
SCREEN(HomeHealth, , [[SovHomeHealthScreen alloc] initWithHealth:[SovHomeHealth check]])
SCREEN(HomeToday, [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_journal"], [[SovHomeTodayScreen alloc] initWithToday:SovHomeToday.shared])
SCREEN(HomeAbout, , [SovHomeAboutScreen new])
SCREEN(HomeConflicts, on(@[@"sov_ghost", @"sov_nextByItself", @"sov_loopKiller"]), nil)

// After two failed starts, with one switch flipped since the last good one.
static void crashed(void) {
    NSMutableDictionary *good = [[SovHomeCatalog snapshot] mutableCopy];
    on(@[@"sov_forceHDR", @"sov_heimdallrStub"]);
    NSString *dir = support(@"crashed");
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    [@{@"off": @"itself", @"failed": @2, @"open": @NO, @"good": good} writeToFile:[dir stringByAppendingPathComponent:@"launch.plist"] atomically:YES];
    [SovereignGuard useFolder:dir];
}
SCREEN(HomeOff, crashed(), nil)

// The largest text most people pick, where rows have to grow instead of cutting off.
@interface HomeLarge : NSObject @end
@implementation HomeLarge
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); on(@[@"sov_ghost"]); }
+ (UIViewController *)sovPreview {
    UIViewController *nav = under([[SovHomeGroupScreen alloc] initWithGroup:@"Your feed"]);
    if (@available(iOS 17, *)) nav.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return nav;
}
@end
#define LARGE(name, page) @interface name : NSObject @end @implementation name \
    + (void)sovPrepare { sovSampleDay(); sovInstallModules(); on(@[@"sov_calm_drain"]); } \
    + (UIViewController *)sovPreview { UIViewController *nav = under(ASK(page)); if (@available(iOS 17, *)) nav.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge; return nav; } @end
LARGE(AskLargeCalm, @"Calm")
LARGE(AskLargeFeed, @"Your feed")
@interface HomeLargeFront : NSObject @end
@implementation HomeLargeFront
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); }
+ (UIViewController *)sovPreview {
    UIViewController *nav = under(nil);
    if (@available(iOS 17, *)) nav.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return nav;
}
@end

@interface HomeNotice : NSObject @end
@implementation HomeNotice
+ (UIViewController *)sovPreview {
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) [SovGuardNotice showIn:s.windows.firstObject];
    return nil;
}
@end

@interface HomeSearch : NSObject @end
@implementation HomeSearch
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); }
+ (UIViewController *)sovPreview {
    UINavigationController *nav = (UINavigationController *)under(nil);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UISearchController *s = nav.topViewController.navigationItem.searchController;
        s.searchBar.text = @"speed";
        [s.searchResultsUpdater updateSearchResultsForSearchController:s];
    });
    return nav;
}
@end

// The save button on the fake feed, with its menu open.
@interface SovSaveMenu : NSObject @end
@implementation SovSaveMenu
+ (UIViewController *)sovPreview {
    UIWindow *w = nil;
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) w = s.windows.firstObject;
    UIView *page = w.rootViewController.view;
    [SovereignSave addButtonTo:page];
    UIButton *b = [page viewWithTag:998];
    NSDictionary *url = @{@"originURLList": @[@"https://example.com/video_mp4/1"]};
    b.menu = [UIMenu menuWithChildren:[SovereignSave menuFor:@{@"itemID": @"7412", @"descriptionString": @"hello", @"video": @{@"playURL": url}, @"music": @{@"playURL": url}}]];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [b performSelector:@selector(performPrimaryAction)]; });
    return nil;
}
@end
