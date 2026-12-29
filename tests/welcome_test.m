// The first run: what is on without a choice, what an update leaves alone, and the three cards. tests/run.sh welcome
#import "../src/SovereignWelcome.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignBreath.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignLens.h"
#import "../src/Settings/SovHomeCatalog.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static void modules(void) { [SovereignManager registerDefaults]; [SovereignCalm install]; [SovereignBreath install]; [(id)[SovereignLens shared] install]; }
static void wipe(void) { [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName]; }
static NSString *differs(NSDictionary *want) {
    NSMutableArray *bad = [NSMutableArray array];
    for (NSString *k in want) if ([ud() integerForKey:k] != [want[k] integerValue]) [bad addObject:[NSString stringWithFormat:@"%@ is %ld", k, (long)[ud() integerForKey:k]]];
    return bad.count ? [bad componentsJoinedByString:@", "] : nil;
}

int main(void) { @autoreleasepool {
    printf("-- a fresh start\n");
    wipe(); modules(); [SovereignWelcome launched];
    check(!differs([SovereignWelcome defaults]), [@"what is on and off from the start" stringByAppendingString:differs([SovereignWelcome defaults]) ? [@": " stringByAppendingString:differs([SovereignWelcome defaults])] : @""]);
    check([ud() boolForKey:@"sov_ads"] && [ud() boolForKey:@"sov_dropDisguised"], @"no ads, dressed up or not");
    check(![ud() boolForKey:@"sov_killFeedCards"], @"Amber Alerts still come through");
    check(![ud() boolForKey:@"sov_welcomed"], @"the welcome is still to come");

    printf("-- the answer\n");
    [SovereignWelcome choose:SovWelcomeWater];
    check([ud() boolForKey:@"sov_calm_drain"] && [ud() integerForKey:@"sov_calm_drainHow"] == 1 && [ud() integerForKey:@"sov_calm_breath"] == 1 && [ud() boolForKey:@"sov_calm_good"], @"water, and a nudge now and then");
    [SovereignWelcome choose:SovWelcomeColor];
    check([ud() boolForKey:@"sov_calm_drain"] && [ud() integerForKey:@"sov_calm_drainHow"] == 0, @"color");
    [SovereignWelcome choose:SovWelcomeNothing];
    check(![ud() boolForKey:@"sov_calm_drain"] && [ud() integerForKey:@"sov_calm_breath"] == 0 && ![ud() boolForKey:@"sov_calm_dull"], @"nothing means nothing");

    printf("-- an update\n");
    wipe(); [ud() setBool:YES forKey:@"sov_hadBefore"]; [ud() setBool:NO forKey:@"sov_calm_good"]; [ud() setBool:YES forKey:@"sov_noLive"];
    modules(); [SovereignWelcome launched];
    NSMutableDictionary *was = [[SovereignWelcome before] mutableCopy]; was[@"sov_calm_good"] = @NO; was[@"sov_noLive"] = @YES;
    check(!differs(was), [@"everything stays as it was, also what was chosen" stringByAppendingString:differs(was) ? [@": " stringByAppendingString:differs(was)] : @""]);
    check([ud() boolForKey:@"sov_welcomed"], @"and nobody is welcomed twice");
    check([ud() boolForKey:@"sov_dropDisguised"], @"the other defaults are still there");
    [ud() removeObjectForKey:@"sov_calm_drain"]; [SovereignWelcome launched];
    check(![ud() boolForKey:@"sov_calm_drain"], @"it is done once");
    check(![SovHomeCatalog snapshot][@"sov_welcomed"] && ![SovHomeCatalog snapshot][@"sov_setup"], @"and is not in a backup");

    printf("-- the settings\n");
    NSDictionary *first = [SovHomeCatalog presets].firstObject;
    check([first[@"title"] isEqual:@"Recommended"] && [first[@"values"][@"sov_noLive"] boolValue] && ![first[@"values"][@"sov_calm_drain"] boolValue] && [first[@"values"][@"sov_saveButton"] boolValue] && ![first[@"values"][@"sov_ghost"] boolValue], @"\"Recommended\" is how it starts");
    NSArray *basics = [SovHomeCatalog basics];
    check(basics.count >= 7 && basics.count <= 10, [NSString stringWithFormat:@"%lu basics", (unsigned long)basics.count]);
    [SovHomeCatalog set:NO row:basics[0]];
    check(![ud() boolForKey:@"sov_ads"] && ![ud() boolForKey:@"sov_skipShopVideos"] && ![ud() boolForKey:@"sov_idfaZero"], @"one switch for all ads");
    [SovHomeCatalog set:YES row:basics[0]];
    check([ud() boolForKey:@"sov_ads"] && [ud() boolForKey:@"sov_killSearchAds"], @"and back");

    printf("-- the cards\n");
    SovWelcomeScreen *s = [SovWelcomeScreen new];
    NSMutableArray *shown = [NSMutableArray array]; __block NSString *end = nil;
    s.preview = ^(SovWelcomeEnd e) { [shown addObject:@(e)]; };
    s.done = ^(SovWelcomeEnd e, BOOL skipped) { end = [NSString stringWithFormat:@"%ld %d", (long)e, skipped]; };
    s.view.frame = CGRectMake(0, 0, 402, 874);
    [s pick:SovWelcomeWater]; check(!shown.count && s.page == 0, @"nothing to pick on the first");
    [s next]; [s pick:SovWelcomeWater]; [s pick:SovWelcomeColor];
    check([shown isEqual:(@[@(SovWelcomeWater), @(SovWelcomeColor)])], @"each answer shows itself");
    [s next]; check([shown.lastObject integerValue] == SovWelcomeNothing && s.page == 2 && !end, @"and the feed is itself again on the last card");
    [s next]; check([end isEqual:@"1 0"], @"the color it is");
    s = [SovWelcomeScreen new]; s.done = ^(SovWelcomeEnd e, BOOL skipped) { end = [NSString stringWithFormat:@"%ld %d", (long)e, skipped]; };
    s.view.frame = CGRectMake(0, 0, 402, 874); [s next]; [s pick:SovWelcomeWater]; [s skip];
    check([end isEqual:@"0 1"], @"skipping is no");
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
