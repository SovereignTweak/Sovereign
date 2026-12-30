// The settings catalog, presets, backup, the launch guard, today's tally and
// the health check, without TikTok.
#import "../src/SovereignCore.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignCopies.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignInspector.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignLinks.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignRecorder.h"
#import "../src/SovereignRules.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignShare.h"
#import "../src/Settings/SovHomeUI.h"
#import "../src/Settings/SovHomeCatalog.h"
#import "../src/Settings/SovHomeHealth.h"
#import "../src/Settings/SovHomeToday.h"
#import <spawn.h>
#import <crt_externs.h>
#import <sys/wait.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property BOOL isAds; @property AWEUserModel *author;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static NSDictionary *preset(NSString *title) {
    for (NSDictionary *p in [SovHomeCatalog presets]) if ([p[@"title"] isEqual:title]) return p;
    return nil;
}
static NSString *text(NSString *path) { return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil]; }

int main(void) { @autoreleasepool {
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignCopies install];
    [SovereignCalm install];
    // The rows the tweak really registers.
    [[SovereignLens shared] install]; [SovereignRules install]; [SovereignPlayer install]; [SovereignJournal install]; [SovereignSession install]; [SovereignRecorder install];
    [SovereignLinks install]; [SovereignShare install];

    // --- every switch leads somewhere, and every hook's switch has a row ----
    NSMutableDictionary *code = [NSMutableDictionary dictionary];
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:@"src" error:nil]) {
        if ([f hasSuffix:@".x"] || ([f hasSuffix:@".m"] && ![f isEqual:@"SovereignGuard.m"])) code[f] = text([@"src/" stringByAppendingString:f]);
    }
    NSString *all = [code.allValues componentsJoinedByString:@"\n"];
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger rows = 0;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) {
        rows++;
        if (![r[@"title"] length]) check(NO, @"every row has a title");
        if ([[NSString stringWithFormat:@"%@%@%@%@", r[@"title"], r[@"detail"], r[@"note"], r[@"risk"]] rangeOfString:@"\u2014"].length) check(NO, [@"no em dashes: " stringByAppendingString:r[@"title"]]);
        NSString *key = r[@"key"];
        if (!key) continue;
        if ([seen containsObject:key]) check(NO, [@"shown twice: " stringByAppendingString:key]);
        [seen addObject:key];
        for (NSString *k in [@[key] arrayByAddingObjectsFromArray:r[@"also"] ?: @[]]) {
            if (![all containsString:[NSString stringWithFormat:@"@\"%@\"", k]]) check(NO, [@"nothing reads " stringByAppendingString:k]);
            if (![SovereignGuard coversKey:k] && ![@[@"sov_oneSpeedRate", @"sov_liveButtonOpens"] containsObject:k]) check(NO, [@"the guard misses " stringByAppendingString:k]);
        }
        if (r[@"needs"] && ![SovHomeCatalog rowForKey:r[@"needs"]]) check(NO, [@"needs a row that is not there: " stringByAppendingString:key]);
    }
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults; NSDictionary *how = [SovHomeCatalog rowForKey:@"sov_calm_drainHow"];
    NSString *(^basics)(void) = ^{ return [[[SovHomeCatalog basics] valueForKey:@"title"] componentsJoinedByString:@", "]; };
    [d setBool:NO forKey:@"sov_calm_drain"]; [d setBool:YES forKey:@"sov_calm_color"];
    check([[SovHomeCatalog waitsFor:how] isEqual:@"sov_calm_drain"] && ![basics() containsString:@"Fade the"], @"nothing fades: how it fades waits for that, not for the color");
    [d setBool:YES forKey:@"sov_calm_drain"]; check(![SovHomeCatalog waitsFor:how] && [basics() containsString:@"Fade the picture, How your videos fade, Fade the sound"], basics());
    [d setBool:NO forKey:@"sov_calm_color"]; check([[SovHomeCatalog waitsFor:how] isEqual:@"sov_calm_color"] && [basics() containsString:@"Fade the picture, Fade the sound"], basics());
    [d removeObjectForKey:@"sov_calm_color"]; [d removeObjectForKey:@"sov_calm_drain"];
    check(rows > 100, [NSString stringWithFormat:@"%lu rows, each with a reader", (unsigned long)rows]);
    pid_t pid; int status = 1;
    char *const args[] = {"python3", "-I", "re/hooklist.py", "src", "--check", NULL};
    if (!posix_spawnp(&pid, "python3", NULL, NULL, args, *_NSGetEnviron())) waitpid(pid, &status, 0);
    check(status == 0, @"the Health screen knows every hook (if not: python3 re/hooklist.py src --write)");
    for (NSString *line in [SovHomeHealth hooks]) {
        for (NSString *key in [[line componentsSeparatedByString:@"|"][3] componentsSeparatedByString:@","]) {
            if (key.length && ![SovHomeCatalog titleForKey:key]) check(NO, [@"a hook reads a switch that has no row: " stringByAppendingString:key]);
        }
    }
    NSDictionary *where = @{@"Repeats in your feed": @"Your feed", @"Watch history": @"History", @"Rules": @"Your feed", @"Session": @"Calm", @"Playback": @"Playing and saving", @"Sovereign crown": @"Screen and buttons", @"Feed recorder": @"Region and extras"};
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *sec in g.sections) {
        if (where[sec[@"title"]] && ![where[sec[@"title"]] isEqual:g.title]) check(NO, [NSString stringWithFormat:@"%@ landed in %@", sec[@"title"], g.title]);
    }
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *sec in g.sections) if ([sec[@"title"] isEqual:@"Stopping for the day"]) check([g.title isEqual:@"Calm"], @"Knowing when to stop is under Calm");
    check([SovHomeCatalog groups].count == 10, @"every module's section lands in the group it belongs to");

    // --- what a group shows ----------------------------------------------------
    NSArray *(^shows)(NSString *) = ^(NSString *group) {
        NSMutableArray *titles = [NSMutableArray array];
        for (NSDictionary *sec in [[[SovHomeGroupScreen alloc] initWithGroup:group] build]) [titles addObjectsFromArray:[sec[@"rows"] valueForKey:@"title"]];
        return titles;
    };
    check(![shows(@"Your feed") containsObject:@"Shortest video"] && ![shows(@"Calm") containsObject:@"Every"], @"a choice that waits for a switch is not in the way");
    [ud() setBool:YES forKey:@"sov_feed_filter"];
    check([shows(@"Your feed") containsObject:@"Shortest video"], @"until the switch is on");
    [ud() removeObjectForKey:@"sov_feed_filter"];
    check(![shows(@"Your feed") containsObject:@"Words"] && ![shows(@"Your feed") containsObject:@"Move to rules"], @"empty older lists are gone");
    [ud() setObject:@"gym" forKey:@"sov_kw_block"];
    check([shows(@"Your feed") containsObject:@"Words"] && ![shows(@"Your feed") containsObject:@"Hashtags"] && [shows(@"Your feed") containsObject:@"Move to rules"], @"one with something in it is there, with a way out");
    [ud() removeObjectForKey:@"sov_kw_block"];
    check([SovHomeCatalog search:@"shortest"].count == 1, @"search still finds what waits");
    [SovereignRegistry addSection:@"Something new" rows:@[@{@"key": @"sov_testNew", @"title": @"New thing", @"detail": @""}]];
    check([[SovHomeCatalog groups].lastObject.sections.firstObject[@"title"] isEqual:@"Something new"], @"an unknown section gets a group of its own");

    // --- search ---------------------------------------------------------------
    check([[SovHomeCatalog search:@"ghost read"].firstObject[@"rows"] count] == 1, @"an old name still finds its switch");
    check([SovHomeCatalog search:@"SPEED"].count > 0, @"search ignores case");
    check([SovHomeCatalog search:@"  "].count == 0 && [SovHomeCatalog search:@"zzzz"].count == 0, @"nothing for nothing");

    // --- switches -------------------------------------------------------------
    [ud() setBool:YES forKey:@"sov_loopKiller"];
    [SovHomeCatalog set:NO row:[SovHomeCatalog rowForKey:@"sov_loopKiller"]];
    check(![SovereignManager on:@"sov_loopKiller"], @"and turning the row off turns it off too");
    [ud() setBool:YES forKey:@"sov_ghost"];
    check([SovHomeCatalog conflicts].count == 1 && [[SovHomeCatalog conflictFor:@"sov_ghost"] containsString:@"sends it again"], @"hiding watch time works against having no repeats");
    [ud() setBool:NO forKey:@"sov_dedupe"];
    check([SovHomeCatalog conflicts].count == 0 && ![SovHomeCatalog conflictFor:@"sov_ghost"], @"until one of them is off");
    [ud() removeObjectForKey:@"sov_dedupe"];

    // --- presets --------------------------------------------------------------
    for (NSDictionary *p in [SovHomeCatalog presets]) {
        for (NSString *k in p[@"values"]) if (![SovHomeCatalog rowForKey:k]) check(NO, [NSString stringWithFormat:@"%@ sets %@, which has no row", p[@"title"], k]);
        NSUInteger fights = [SovHomeCatalog conflicts].count;
        NSDictionary *before = [SovHomeCatalog snapshot];
        NSArray<SovHomeChange *> *changes = [SovHomeCatalog changesTo:p[@"values"]];
        check([before isEqual:[SovHomeCatalog snapshot]], [p[@"title"] stringByAppendingString:@": looking changes nothing"]);
        [SovHomeCatalog apply:changes named:p[@"title"]];
        check([SovHomeCatalog changesTo:p[@"values"]].count == 0, [p[@"title"] stringByAppendingString:@": applying does all of it"]);
        // Private leaves most switches alone, also two that were fighting before. It must not start a fight.
        check([SovHomeCatalog conflicts].count <= ([p[@"title"] isEqual:@"Private"] ? fights : 0), [p[@"title"] stringByAppendingString:@": leaves no switches fighting"]);
        check([SovHomeCatalog isOn:@"sov_ads"], [p[@"title"] stringByAppendingString:@": no ads"]);
        [SovHomeCatalog undo];
        check([before isEqual:[SovHomeCatalog snapshot]] && ![SovHomeCatalog undoName], [p[@"title"] stringByAppendingString:@": undo puts everything back"]);
    }
    NSDictionary *everything = preset(@"Everything on")[@"values"];
    for (NSString *k in @[@"sov_eventPipeDrop", @"sov_heimdallrStub", @"sov_killFeedCards", @"sov_ghost", @"sov_player_even"])
        if ([everything[k] boolValue]) check(NO, [@"Everything on should leave alone " stringByAppendingString:k]);
    NSDictionary *justAds = preset(@"Just the ads")[@"values"];
    for (NSString *k in @[@"sov_rules", @"sov_player", @"sov_player_keep", @"sov_journal", @"sov_hub"]) if (justAds[k]) check(NO, [@"Just the ads should leave alone " stringByAppendingString:k]);
    NSDictionary *private = preset(@"Private")[@"values"];
    for (NSString *k in @[@"sov_ghostRead", @"sov_storyQuiet", @"sov_profileQuiet", @"sov_silentTyping", @"sov_appearOffline", @"sov_contactsBlock", @"sov_idfaZero"]) if (![private[k] boolValue]) check(NO, [@"Private should turn on " stringByAppendingString:k]);
    for (NSString *k in @[@"sov_pasteboardBlock", @"sov_locationStarve", @"sov_motionFreeze", @"sov_eventPipeDrop", @"sov_heimdallrStub", @"sov_lock", @"sov_session"]) if (private[k]) check(NO, [@"Private should leave alone " stringByAppendingString:k]);
    check([SovHomeCatalog leftAlone].count > 10, @"and what it leaves alone is listed with a reason");
    NSArray<SovHomeChange *> *some = [SovHomeCatalog changesTo:preset(@"Calm")[@"values"]];
    some.firstObject.skipped = YES;
    [SovHomeCatalog apply:some named:@"Calm"];
    check([[SovHomeCatalog changesTo:preset(@"Calm")[@"values"]] count] == 1, @"an unticked change is not made");
    [SovHomeCatalog undo];

    // --- backup ---------------------------------------------------------------
    [ud() setObject:@"gym, spoiler" forKey:@"sov_kw_block"];
    [ud() setObject:@{@"area": @"Japan", @"name": @"Japan", @"code": @"JP", @"mcc": @"440", @"mnc": @"00"} forKey:@"sov_region"];
    [ud() setObject:@[@"1", @"2"] forKey:@"sov_seen_ids"];
    [ud() setObject:@1.5 forKey:@"sov_oneSpeedRate"];
    // What other screens keep, and an age filter that would leave the feed nearly empty.
    NSDictionary *others = @{@"sov_rulesMaxAge": @86400, @"sov_rulesLanguages": @[@"hi"], @"sov_rulesQuiet": @YES, @"sov_session_videos": @50, @"sov_session_cutoff": @60,
                             @"sov_journalDays": @30, @"sov_player_speeds": @{@"7": @{@"rate": @2, @"name": @"x"}}, @"sov_hubY": @400.0};
    [others enumerateKeysAndObjectsUsingBlock:^(NSString *k, id v, BOOL *stop) { [ud() setObject:v forKey:k]; }];
    [ud() setObject:@4e9 forKey:@"sov_session_tonight"];
    SovereignRules *R = [SovereignRules shared];
    [R add:@[[SovRule ruleFromText:@"#grwm"], [SovRule ruleFromText:@"giveaway"]] saying:nil];
    NSData *file = [SovHomeCatalog backup];
    NSDictionary *was = [SovHomeCatalog snapshot];
    check(![text(@"/dev/null") length] && ![[[NSString alloc] initWithData:file encoding:NSUTF8StringEncoding] containsString:@"sov_seen_ids"], @"viewing history stays out of the file");
    [SovHomeCatalog apply:[SovHomeCatalog changesTo:[SovHomeCatalog defaultValues]] named:@"Start over"];
    [ud() removeObjectForKey:@"sov_region"];
    for (NSString *k in others) {
        id first = [ud() volatileDomainForName:NSRegistrationDomain][k], now = [ud() objectForKey:k];
        if (!(first == now || [first isEqual:now])) check(NO, [NSString stringWithFormat:@"start over leaves %@ at %@", k, now]);
    }
    check([ud() doubleForKey:@"sov_session_tonight"] == 0, @"start over also ends what was only for tonight");
    check([SovHomeCatalog changesTo:[SovHomeCatalog defaultValues]].count == 0, @"and there is nothing left to start over");
    check(R.rules.count == 2, @"your rules stay");
    [R remove:@[[R ruleLike:[SovRule ruleFromText:@"giveaway"]]] saying:nil];
    [R add:@[[SovRule ruleFromText:@"@later"]] saying:nil];
    check([[ud() stringForKey:@"sov_kw_block"] length] == 0 && ![SovHomeCatalog isOn:@"sov_ghost"] && [SovHomeCatalog isOn:@"sov_saveButton"], @"start over is a first day");
    NSString *problem = nil;
    NSDictionary *read = [SovHomeCatalog readBackup:file error:&problem];
    NSArray<SovHomeChange *> *back = [SovHomeCatalog changesTo:read];
    [SovHomeCatalog apply:back named:@"Restore"];
    check([was isEqual:[SovHomeCatalog snapshot]], @"a backup brings everything back");
    check([[back valueForKey:@"title"] containsObject:@"Adds 1 rule"] && R.rules.count == 3, @"with the rules you no longer have, and none lost");
    [SovHomeCatalog undo];
    check(R.rules.count == 2 && ![R ruleLike:[SovRule ruleFromText:@"giveaway"]], @"undo takes only those back");
    [SovHomeCatalog apply:back named:@"Restore"];
    [R remove:R.rules saying:nil];
    check([[back filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"key == 'sov_kw_block'"]].firstObject.detail isEqual:@"From nothing to gym, spoiler"], @"and says what each change is");
    check(![SovHomeCatalog readBackup:[@"hello" dataUsingEncoding:NSUTF8StringEncoding] error:&problem] && problem.length, @"a random file is refused");
    check(![SovHomeCatalog readBackup:nil error:nil], @"so is no file");
    NSDictionary *odd = @{@"Sovereign": @2, @"settings": @{@"sov_ads": @"yes please", @"sov_region": @{@"code": @7}, @"sov_seen_ids": @[], @"AppleLanguages": @[@"xx"], @"sov_oneSpeedRate": @"fast", @"sov_grayscale": @YES}};
    read = [SovHomeCatalog readBackup:[NSPropertyListSerialization dataWithPropertyList:odd format:NSPropertyListXMLFormat_v1_0 options:0 error:nil] error:nil];
    check([read isEqual:@{@"sov_grayscale": @YES}], @"values of the wrong kind, and keys that aren't ours, are left out");

    // --- guard ----------------------------------------------------------------
    NSDictionary *s = [SovereignGuard stateAtLaunch:nil];
    check(!s[@"off"], @"a first start is a normal one");
    s = [SovereignGuard stateAtLaunch:s];
    check(!s[@"off"], @"one failed start changes nothing");
    s = [SovereignGuard stateAtLaunch:s];
    check([s[@"off"] isEqual:@"itself"], @"two in a row and Sovereign steps aside");
    s = [SovereignGuard state:s survivedWith:@{@"x": @1}];
    check([s[@"off"] isEqual:@"itself"] && !s[@"good"], @"it stays off after a good start, and that start proves nothing");
    check([[SovereignGuard stateAtLaunch:s][@"off"] isEqual:@"itself"], @"and next time too, until you say so");
    s = [SovereignGuard stateAtLaunch:[SovereignGuard stateAtLaunch:nil]];
    s = [SovereignGuard stateAtLaunch:[SovereignGuard stateLeftEarly:s]];
    s = [SovereignGuard stateAtLaunch:s];
    check(!s[@"off"], @"leaving TikTok early is not a crash");
    s = [SovereignGuard state:s survivedWith:@{@"sov_ads": @YES}];
    check([s[@"good"] isEqual:@{@"sov_ads": @YES}] && ![s[@"open"] boolValue], @"a good start remembers the settings it had");

    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [SovereignGuard useFolder:dir];
    [ud() setBool:YES forKey:@"sov_askLike"];
    [ud() setBool:YES forKey:@"someone_elses_key"];
    check(!SovereignGuard.isOff && [SovereignManager on:@"sov_ads"] && [SovereignManager on:@"sov_askLike"], @"on: the switches answer for themselves");
    [SovereignGuard turnOff];
    check(SovereignGuard.isOff && ![SovereignManager on:@"sov_ads"] && ![SovereignManager on:@"sov_killAnchors"] && ![SovereignManager on:@"sov_askLike"], @"off: every hook reads no");
    check([ud() boolForKey:@"someone_elses_key"], @"TikTok's own settings are not touched");
    check([SovHomeCatalog isOn:@"sov_ads"]  , @"and the settings screen still shows what you chose");
    check(!SovereignGuard.turnedItselfOff, @"your choice is not a crash");
    [SovereignGuard useFolder:dir];
    check(SovereignGuard.isOff && ![SovereignManager on:@"sov_ads"], @"it is still off after a restart");
    [SovereignGuard turnOn];
    check([SovereignManager on:@"sov_ads"] && [SovereignManager on:@"sov_askLike"], @"back on at once");
    [[SovereignGuard state:@{} survivedWith:[SovHomeCatalog snapshot]] writeToFile:[dir stringByAppendingPathComponent:@"launch.plist"] atomically:YES];
    [SovereignGuard useFolder:dir];
    check([SovHomeCatalog changesTo:SovereignGuard.lastGoodSettings].count == 0, @"nothing changed since the last good start");
    [ud() setBool:YES forKey:@"sov_forceHDR"];
    check([[[SovHomeCatalog changesTo:SovereignGuard.lastGoodSettings] valueForKey:@"key"] isEqual:@[@"sov_forceHDR"]], @"the switch you flipped is the suspect");

    // --- today ----------------------------------------------------------------
    NSString *path = [dir stringByAppendingPathComponent:@"today.plist"];
    SovHomeToday *t = [[SovHomeToday alloc] initWithFile:path];
    [ud() setBool:YES forKey:@"sov_ads"];
    for (int i = 0; i < 5; i++) {
        AWEAwemeModel *m = [AWEAwemeModel new];
        m.itemID = [NSString stringWithFormat:@"%d", i / 2];     // 0 0 1 1 2
        m.isAds = YES;
        m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
        NSMutableDictionary *info = [@{@"model": m, @"verdict": [SovereignVerdict verdictForModel:m], @"where": @"t"} mutableCopy];
        if (i == 4) { info[@"rule"] = @"You muted #ramen"; info[@"source"] = @"R1"; }
        [t note:info];
    }
    check(t.total == 3, @"a video reported twice counts once");
    check([t.kinds.firstObject[@"count"] isEqual:@2] && [t.kinds.lastObject[@"kind"] isEqual:@(SovKindRule)], @"counted by kind, biggest first");
    check([t.items.firstObject[@"why"] isEqual:@"You muted #ramen"] && [t.items.firstObject[@"who"] isEqual:@"@noodle.nook"], @"with who and why");
    [t flush];
    check([[SovHomeToday alloc] initWithFile:path].total == 3, @"it survives a restart");
    NSMutableDictionary *old = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    old[@"day"] = @"2020-01-01";
    [old writeToFile:path atomically:YES];
    check([[SovHomeToday alloc] initWithFile:path].total == 0, @"and starts again the next day");

    // --- health ---------------------------------------------------------------
    SovHomeHealth *h = [SovHomeHealth checkHooks:@[@"A.x|NSString|-length|sov_ads", @"A.x|NSString|+string|sov_ads", @"A.x|NSString|-nope|sov_ads",
                                                   @"A.x|NoSuchClass|-x|sov_forceHDR", @"Tweak.x|NSBundle|-bundlePath|"]
                                             log:@"hello\nno property: AWEAwemeModel.shareInfo\nno property: AWEAwemeModel.shareInfo"];
    NSDictionary *(^item)(NSString *) = ^NSDictionary *(NSString *title) {
        for (SovHealthItem *i in h.items) if ([i.title isEqual:title]) return @{@"s": @(i.state), @"m": i.missing};
        return nil;
    };
    check([item(@"Block ads") isEqual:@{@"s": @(SovHealthPart), @"m": @[@"NSString -nope"]}], @"a feature with a missing piece says which");
    check([item(@"Always use HDR")[@"s"] integerValue] == SovHealthGone, @"a feature with nothing left is gone");
    check([item(@"Hiding that TikTok is modified")[@"s"] integerValue] == SovHealthGood, @"a hook without a switch is named for what it does");
    check([h.unread isEqual:@[@"shareInfo on AWEAwemeModel"]], @"reads that failed are listed once");
    check([h.report containsString:@"missing NoSuchClass -x"], @"the report has the technical names");

    [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
