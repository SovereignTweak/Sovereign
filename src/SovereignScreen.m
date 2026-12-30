#import "SovereignScreen.h"
#import "SovereignAdvance.h"
#import "SovereignCore.h"
#import "SovereignFiles.h"
#import "SovereignGood.h"
#import "SovereignJournal.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSave.h"
#import "SovereignWellbeing.h"
#import "Settings/SovHomeScreen.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kRow = @"sovereign_settings";

@implementation SovereignScreen

+ (void)install {
    [SovereignHub addAction:@"Back to normal videos" symbol:@"stop.circle" order:44 visible:^BOOL { return [SovereignFeedFilter onlyAds]; } handler:^(id model, UIViewController *from) {
        [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_onlyAds"];
    }];
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
    [c addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [SovereignFiles tidy]; }];
    [c addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [[SovereignWellbeing shared] beginSession]; }];
}

static void sovNext(UIViewController *page) {
    SEL next = NSSelectorFromString(@"scrollToNextVideo");
    if ([page respondsToSelector:next]) ((void (*)(id, SEL))objc_msgSend)(page, next);
}

#pragma mark - A video came up

// The first video after opening TikTok comes from its cache and never passes the list that
// SovereignAdShield.x filters. So everything that may not stay is asked once more here.
+ (void)shown:(id)model on:(UIViewController *)page {
    if (!model || ![page isKindOfClass:NSClassFromString(@"AWENewFeedTableViewController")]) return;
    // Only For You is filtered. What somebody opened on purpose plays.
    BOOL forYou = [sovValue(page, @"dataController") isKindOfClass:NSClassFromString(@"AWEHotListDataController")];
    [SovereignBus postShown:model forYou:forYou];
    [[SovereignAdvance shared] onPage:page];

    NSString *item = sovString(model, @"itemID");
    BOOL account = [SovereignManager on:@"sov_noAccountPages"] && sovBool(model, @"isUserRecommendBigCard");
    SovereignReason *why = account || !forYou ? nil : [SovereignFeedFilter ruleBlocking:model] ?: [SovereignListen reasonToSkip:model] ?: [SovereignGood reasonToSkip:model];
    BOOL blocked = !account && forYou && (why || [SovereignVerdict verdictForModel:model].shouldDrop);

    static NSString *counted, *passed;
    if (!account && !blocked) {
        // TikTok says it again when you come back from another screen.
        if (!sovIsVideo(model) || [item isEqual:counted]) return;
        counted = item;
        [[SovereignWellbeing shared] noteVideoAdvanced];
        // Not earlier: TikTok gets the next one ready long before it is seen.
        if ([SovereignManager dedupeSeen]) [SovereignManager markSeenAwemeId:item.lowercaseString];
        return;
    }
    // Once for each. At the end of the loaded ones a scroll does nothing, and this would be asked for ever.
    if (item && [item isEqual:passed]) return;
    passed = item;
    if (blocked) [SovereignBus postBlocked:model reason:why where:@"on screen"];
    sovNext(page);
    if (blocked && [SovereignFeedFilter onlyAds]) [self p_chase:item on:page since:CACurrentMediaTime()];
}

// Only ads: a page of eight often has one or none, so the next one is usually still on its way, and a scroll at
// the end of the list does nothing. Quiet meanwhile, and on as soon as there is something to go to.
+ (void)p_chase:(NSString *)item on:(UIViewController *)page since:(CFTimeInterval)since {
    __weak UIViewController *weak = page;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *there = weak;
        BOOL still = there.viewIfLoaded.window && [sovString(sovValue(there, @"currentAweme"), @"itemID") isEqual:item];
        if (!still || ![SovereignFeedFilter onlyAds]) return;
        double waited = CACurrentMediaTime() - since;
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || waited > 30) { [SovereignPlayer.shared.player play]; return; }     // no more to be had: then this one plays
        if (waited < 1) { [SovereignPlayer.shared.player pause]; sovJournalToast(@"Looking for the next ad", there.view, nil); }
        sovNext(there);
        [self p_chase:item on:there since:since];
    });
}

+ (void)startsOver:(id)player {
    BOOL next = [SovereignManager on:@"sov_nextByItself"];
    if (next || [SovereignAdvance plays] > 0) [[SovereignAdvance shared] looped:[sovValue(player, @"container") parentViewController]];
    if (next || ![SovereignManager on:@"sov_loopKiller"] || [SovereignListen on]) return;
    // Telling TikTok not to repeat is not enough, it starts again all the same (seen on the phone).
    __weak id<SovFeedPlayer> weak = player;
    dispatch_async(dispatch_get_main_queue(), ^{ [weak pause]; });
}

#pragma mark - Our settings

+ (void)openSettings {
    [[SovereignSave top] presentViewController:sovNav([SovHomeScreen new]) animated:YES completion:nil];
}

// A row of TikTok's own kind that knows what to do when it is tapped.
static void sovTapped(id self, SEL _cmd, NSInteger index) { [SovereignScreen openSettings]; }
static Class sovRowClass(void) {
    static Class c; static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class theirs = NSClassFromString(@"TTKSettingsBaseCellPlugin");
        if (!theirs) return;
        c = objc_allocateClassPair(theirs, "SovSettingsRow", 0);
        class_addMethod(c, NSSelectorFromString(@"didSelectItemAtIndex:"), (IMP)sovTapped, "v24@0:8q16");
        objc_registerClassPair(c);
    });
    return c;
}
static id sovRow(id section) {
    SEL make = NSSelectorFromString(@"initWithPluginContext:"), named = NSSelectorFromString(@"initWithIdentifier:");
    Class row = sovRowClass(), item = NSClassFromString(@"AWESettingItemModel");
    if (![row instancesRespondToSelector:make] || ![item instancesRespondToSelector:named]) return nil;
    id about = ((id (*)(id, SEL, id))objc_msgSend)([item alloc], named, kRow);
    id plugin = ((id (*)(id, SEL, id))objc_msgSend)([row alloc], make, sovValue(section, @"context"));
    @try {
        [about setValue:@"Sovereign" forKey:@"title"];
        [about setValue:@"Your feed, your data, your time" forKey:@"detail"];
        [about setValue:[UIImage systemImageNamed:@"crown"] forKey:@"iconImage"];
        [about setValue:@99 forKey:@"type"];                       // the ordinary look: picture, two lines, arrow
        [plugin setValue:about forKey:@"itemModel"];
    } @catch (NSException *e) { return nil; }
    return plugin;
}

// TikTok hands a section all its rows, when the page opens and each time it is made again.
+ (NSArray *)rowsWithOurs:(NSArray *)rows of:(id)section {
    if (![rows isKindOfClass:[NSArray class]]) return rows;
    for (id r in rows) if ([sovString(sovValue(r, @"itemModel"), @"identifier") isEqual:kRow]) return rows;
    // The first section of the page is "header" (seen on the phone, 48.3.0). "account" is the
    // second, for a TikTok that has no header: none came by just before.
    NSString *name = sovString(section, @"sectionIdentifier").lowercaseString;
    static CFTimeInterval header;
    BOOL first = [name isEqual:@"header"];
    if (first) header = CACurrentMediaTime();
    if (!first && !([name containsString:@"account"] && CACurrentMediaTime() - header > 10)) return rows;
    id ours = sovRow(section);
    return ours ? [@[ours] arrayByAddingObjectsFromArray:rows] : rows;
}
@end
