// "Experiments on you": what is hidden, what counts as a change, and what is
// remembered between two looks, without TikTok.
//   tests/run.sh experiments
#import "../src/SovereignExperiments.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
#define E SovereignExperiments
static id clean(id v, NSString *name) { return [E clean:v name:name]; }
static NSString *words(id v, NSString *name) { return [E wordsFor:v name:name]; }
static NSString *area(NSString *name) { return [E areas][[E areaOf:name]][@"title"]; }

// Stand-in for what TikTok keeps.
@interface AWEOnlineABTestManager : NSObject
@property (copy) NSDictionary *abTestData;
+ (instancetype)sharedManager;
@end
@implementation AWEOnlineABTestManager
+ (instancetype)sharedManager { static id s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [self new]; }); return s; }
@end

@interface AWEABTestManager : NSObject
@property BOOL hasReadAllData;
+ (instancetype)sharedManager;
@end
@implementation AWEABTestManager
+ (instancetype)sharedManager { static id s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [self new]; }); return s; }
@end

static NSDictionary *server;                       // what the next look reads
static NSDate *now;
static NSString *tiktok = @"48.3.0";
static BOOL readOnMain;
static E *make(NSString *folder) {
    E *x = [[E alloc] initWithFolder:folder read:^NSDictionary *{ readOnMain |= NSThread.isMainThread; return server; }];
    x.clock = ^NSDate *{ return now; };
    x.version = ^NSString *{ return tiktok; };
    return x;
}
static id pump(void (^start)(void (^done)(id))) {   // a call that answers on the main thread
    __block id got = nil; __block BOOL ready = NO;
    start(^(id v) { check(NSThread.isMainThread, @"the answer comes on the main thread"); got = v; ready = YES; });
    while (!ready) [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    return got;
}
static SovExperimentLook *look(E *x) { return pump(^(void (^done)(id)) { [x look:done]; }); }
static NSArray *find(E *x, NSString *text, NSArray *in) { return [pump(^(void (^done)(id)) { [x find:text in:in then:done]; }) valueForKey:@"name"]; }
static NSString *counts(SovExperimentChanges *c) { return [NSString stringWithFormat:@"%lu %lu %lu %lu", (unsigned long)c.changed.count, (unsigned long)c.started.count, (unsigned long)c.stopped.count, (unsigned long)c.restless.count]; }
static NSDictionary *with(NSDictionary *base, NSDictionary *more) { NSMutableDictionary *d = [base mutableCopy]; for (NSString *k in more) { if (more[k] == NSNull.null) [d removeObjectForKey:k]; else d[k] = more[k]; } return d; }
static void later(double hours) { now = [now dateByAddingTimeInterval:hours * 3600]; }

// Our own work only: this Mac may be busy with something else.
static double cpu(void) { return clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) / 1e9; }

static NSString *titles(NSArray *sections) {
    NSMutableArray *all = [NSMutableArray array];
    for (NSDictionary *s in sections) { if (s[@"title"]) [all addObject:s[@"title"]]; for (NSDictionary *r in s[@"rows"]) [all addObject:[NSString stringWithFormat:@"%@|%@|%@", r[@"title"] ?: @"(card)", r[@"detail"] ?: @"", r[@"value"] ?: @""]]; }
    return [all componentsJoinedByString:@"\n"];
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    now = [NSDate dateWithTimeIntervalSince1970:1797958800];   // Tuesday 22 Dec 2026, noon in New York

    // --- names ------------------------------------------------------------------
    check([area(@"comment_suggested_search") isEqual:@"Comments"] && [area(@"search_photo_comment_count") isEqual:@"Search"], @"the first word that says anything decides");
    check([area(@"enable_feed_ads_gap") isEqual:@"Ads"] && [area(@"brand_ad_request") isEqual:@"Ads"] && ![area(@"loadmore_address") isEqual:@"Ads"], @"an ad is an ad wherever it is, and only as a whole word");
    check([area(@"effect_config_ve_record_enable_x") isEqual:@"Camera and editing"] && [area(@"VEKKeyIsHDRAutomaticIdentification") isEqual:@"Camera and editing"] && [area(@"VCKeyOptionSelectBitrateMode") isEqual:@"Playing and sound"], @"the camera's and the player's own names");
    check([area(@"liveRoomGift") isEqual:@"LIVE"] && [area(@"tako_entrance_hide_feed") isEqual:@"AI"] && [area(@"im_read_receipt") isEqual:@"Messages and inbox"] && [area(@"pns_ios_sensor_config") isEqual:@"Privacy and sign-in"] && [area(@"mall_preload") isEqual:@"Shop and places"], @"LIVE, AI, messages, privacy and Shop");
    check([area(@"roma_global_dynamic_params") isEqual:@"Everything else"] && [area(@"") isEqual:@"Everything else"], @"and a place for the rest");
    check([[E titleOf:@"comment_suggested_search"] isEqual:@"Comment suggested search"] && [[E titleOf:@"enable_repost_clientAI"] isEqual:@"Enable repost client AI"] && [[E titleOf:@"HdrMode"] isEqual:@"HDR mode"] && [[E titleOf:@"tt_im_poi"] isEqual:@"TT IM POI"] && [[E titleOf:@"__"] isEqual:@"__"], @"a name reads like words");

    // --- values in words -----------------------------------------------------------
    check([words(@YES, @"x") isEqual:@"On"] && [words(@NO, @"x") isEqual:@"Off"] && [words(@1, @"x") isEqual:@"1"], @"on and off are not 1 and 0");
    check([words(@168, @"offline_mode_expire_interval_hour_settings") isEqual:@"7 days"] && [words(@10800, @"background_expire_time_insecond") isEqual:@"3h"] && [words(@500, @"delay_ms") isEqual:@"500 ms"] && [words(@30000, @"delay_ms") isEqual:@"30s"] && [words(@1500, @"delay_ms") isEqual:@"1.5s"], @"a unit in the name is used");
    check([words(@1048576, @"cache_size") isEqual:@"1,048,576"] && [words(@0.25, @"ratio") isEqual:@"0.25"] && [words(@"", @"x") isEqual:@"Empty"] && [words(@{}, @"x") isEqual:@"Empty"], @"plain numbers, and nothing");
    check([words(@1788100934, @"first_install_time") containsString:@"2026"] && [words(@1788100934, @"some_number") isEqual:@"1,788,100,934"], @"a moment is a date only where the name says so");
    check([words(@[@1, @2], @"x") isEqual:@"1, 2"] && [words(@[@1, @2, @3, @4, @5], @"x") isEqual:@"5 items"] && [words(@{@"a": @1}, @"x") isEqual:@"1 setting"] && [words(nil, @"x") isEqual:@"Not sent"], @"short lists in full, the rest counted");

    // --- what is hidden ---------------------------------------------------------------
    NSString *account = @"6812345678901234567", *mail = @"someone.else@example.com", *log = @"2026122719000000000000000000000001", *hash = @"0da04670c45fcb4f5dee6049f06a9d77";
    NSDictionary *secret = @{
        @"by_account": @{account: @{@"enable": @1}, @"7012345678901234567": @{@"enable": @2}, @"107955": @{@"enable": @3}, @"12": @{@"enable": @4}},
        @"uid": @"8123456", @"user_id": @7123456, @"small_user_id": @12, @"device_id": @"abc", @"api_key": @"k", @"common_log_id": log, @"nickname": @"Someone",
        @"list_of_keys": @[hash, @"video"], @"number": @6812345678901234567, @"home_latitude": @41.8077,
        @"contact": mail, @"text": [@"write to " stringByAppendingString:mail], @"server": @"34.102.215.99",
        @"phone_login_opt": @YES, @"token_count": @3, @"resource": [@"ug_resource_" stringByAppendingString:account],
        @"google": @"417228529645-jdo9meeg0hj7ouonvqnd27euu73dekom.apps.example", @"gkey": @"AIzaSyD-9tSrke72PouQMnMX-a7eZSW0jkFMBWY", @"some_uuid": @"E621E1F8-C36C-495A-93FC-0C247A3E6E5F",
        @"picture": @"https://p16-common-sign.tiktokcdn-us.com/obj/cover.jpg?refresh_token=31a0b017&x-signature=HiuGfDPUc4y4JW4FDqDIREwLXPw",
        @"packed": [NSString stringWithFormat:@"{\"nickname\":\"Someone\",\"aweme_id\":\"%@\",\"size\":3}", account],
        @"date": [NSDate dateWithTimeIntervalSince1970:5], @"bytes": [NSData dataWithBytes:"abc" length:3], @"null": NSNull.null, @"nan": @(NAN), @"long": [@"" stringByPaddingToLength:900 withString:@"\U0001F600 ab" startingAtIndex:0], @"url": [NSURL URLWithString:@"https://x.com/a?b=c"],
        @"keep": @[@"homepage_hot", @"others_homepage", @"play_15s+draw_ad", @"/aweme/v1/search/ecom/stream/", @"H264", @"iPhone17ProMax"],
    };
    NSDictionary *c = clean(secret, @"flag");
    NSString *all = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:c options:NSJSONWritingWithoutEscapingSlashes error:nil] encoding:NSUTF8StringEncoding];
    for (NSString *s in @[account, @"7012345678901234567", @"107955", @"8123456", @"7123456", @"abc", log, hash, @"Someone", mail, @"example.com", @"41.8", @"34.102", @"jdo9meeg", @"417228529645", @"9tSrke72", @"a7eZSW0j", @"E621E1F8", @"31a0b017", @"HiuGf", @"b=c"]) {
        if ([all containsString:s]) check(NO, [@"still shown: " stringByAppendingString:s]);
    }
    check([c[@"by_account"][@"(hidden)"] count] == 3 && c[@"by_account"][@"12"], @"accounts used as keys are hidden, one row each, and small numbers stay");
    check([c[@"small_user_id"] isEqual:@12] && [c[@"phone_login_opt"] isEqual:@YES] && [c[@"token_count"] isEqual:@3], @"a switch or a count is not an account, whatever its name");
    check([c[@"resource"] isEqual:@"ug_resource_(hidden)"] && [c[@"picture"] isEqual:@"https://p16-common-sign.tiktokcdn-us.com/obj/cover.jpg"], @"the words around stay, a link's signature goes");
    check([c[@"packed"][@"size"] isEqual:@3] && [c[@"packed"][@"nickname"] isEqual:@"(hidden)"], @"settings packed in a string are opened, and cleaned the same way");
    check([c[@"keep"] isEqual:secret[@"keep"]], @"ordinary words are left alone");
    check([NSPropertyListSerialization propertyList:c isValidForFormat:NSPropertyListBinaryFormat_v1_0] && !c[@"null"] && !c[@"nan"], @"and all of it can be saved");
    check([NSJSONSerialization isValidJSONObject:c] && [c[@"long"] length] <= 601 && [c[@"long"] dataUsingEncoding:NSUTF8StringEncoding], @"a long text is cut between two characters");
    check([clean(@{@"a": @"[not json"}, @"x")[@"a"] isEqual:@"[not json"], @"a string that only looks packed stays a string");

    // --- first look ----------------------------------------------------------------------
    E *x = make(folder);
    server = nil;
    check(look(x).all.count == 0 && ![NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil].count, @"nothing to read: nothing shown, nothing written");
    NSDictionary *box = @{@"enable": @YES, @"interval_ms": @3000, @"scenes": @[@{@"name": @"feed", @"on": @1}, @{@"name": @"search", @"on": @0}], @"current_ts": @1797958800,
                          @"covers": @[@"https://p16-sign.x.com/a.jpg?e=1", @"https://p19-sign.x.com/a.jpg?e=2"]};
    NSDictionary *base = @{@"comment_suggested_search": @3, @"tako_entrance_hide_feed": @NO, @"feed_box": box, @"old_feed_test": @1, @"common_log_id": log, @"dm_flag": @"a", @"6812345678901234567": @1};
    server = base;
    SovExperimentLook *l = look(x);
    check(l.all.count == 6 && !l.since && l.changes.count == 0 && !l.days.count, @"the first look has nothing to compare with");
    check(!readOnMain, @"reading is never on the main thread");
    check([l named:@"dm_flag"] && ![l named:account] && [l inArea:[E areaOf:@"feed_box"]].count == 2 && [l inArea:99].count == 0, @"found by name and by area");
    check([find(x, @"suggested COMMENT", l.all) isEqual:@[@"comment_suggested_search"]] && [find(x, @"dm_fl", l.all) isEqual:@[@"dm_flag"]] && [find(x, @"button on videos", l.all) isEqual:@[@"tako_entrance_hide_feed"]] && !find(x, @"zzz", l.all).count, @"search takes words in any order, TikTok's name, and what we call it");

    // --- what is not a change --------------------------------------------------------------
    later(24);
    server = with(base, @{@"common_log_id": @"2026122719000000000000000000000002", @"tako_entrance_hide_feed": @0, @"feed_box": with(box, @{
        @"scenes": @[@{@"name": @"search", @"on": @0}, @{@"name": @"feed", @"on": @1}], @"current_ts": @1798045200, @"covers": @[@"https://p19-sign.x.com/a.jpg?e=7", @"https://p16-sign.x.com/a.jpg?e=8"]})});
    l = look(x);
    check([counts(l.changes) isEqual:@"0 0 0 0"] && l.since, @"another request ID, order, signature, time, or 0 for no: nothing changed");

    // --- what is, and since when ------------------------------------------------------------
    later(24);   // Thursday
    server = with(server, @{@"comment_suggested_search": @0, @"old_feed_test": NSNull.null, @"new_live_test": @YES, @"feed_box": with(server[@"feed_box"], @{@"interval_ms": @5000, @"extra": @"x"})});
    [x compareIfDue]; [x wait];
    check([NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil].count == 2, @"two small files, no more");
    server = with(server, @{@"dm_flag": @"b"});
    later(1);
    [x compareIfDue]; [x wait];
    later(1);
    l = look(x);
    check([counts(l.changes) isEqual:@"3 1 1 0"] && l.days.count == 2, @"the look once a day and your own add up");
    check([[E since:l.since now:now] isEqual:@"since yesterday"], @"counted from your last visit, not from the look in between");
    check([[l.changes.changed valueForKey:@"name"] isEqual:@[@"feed_box", @"comment_suggested_search", @"dm_flag"]], @"what you can see comes first: feed, comments, messages");
    SovExperiment *b = l.changes.changed[0], *s = l.changes.changed[1];
    check([s.wordsBefore isEqual:@"3"] && [s.words isEqual:@"0"], @"old and new");
    check(b.partCount == 2 && [b.parts isEqual:@[@[@"extra", @"", @"x"], @[@"interval_ms", @"3s", @"5s"]]], @"inside a group of settings, only what differs");
    NSDictionary *keep = server;
    NSArray *was = @[@1, @2, @3], *is = @[@3, @4, @5];
    E *z = make([folder stringByAppendingString:@"-list"]);
    server = @{@"cards": was}; look(z); later(0.1); server = @{@"cards": is};
    check([look(z).changes.changed.firstObject.parts isEqual:@[@[@"", @"1", @""], @[@"", @"2", @""], @[@"", @"", @"4"], @[@"", @"", @"5"]]], @"in a list, what went and what came");
    server = keep;
    check([l.changes.started.firstObject.name isEqual:@"new_live_test"] && [l.changes.stopped.firstObject.before isEqual:@1] && !l.changes.stopped.firstObject.value, @"started and stopped");
    x = make(folder);
    later(1);
    check([counts(look(x).changes) isEqual:@"3 1 1 0"], @"the same evening, after a restart, it is still there");

    later(20);   // Friday
    server = with(server, @{@"dm_flag": @"a"});
    l = look(x);
    check([counts(l.changes) isEqual:@"1 0 0 0"] && [l.changes.changed[0].wordsBefore isEqual:@"b"], @"the next visit starts over");
    later(2);
    server = with(server, @{@"dm_flag": @"b"});
    l = look(x);
    check(l.changes.count == 0 && l.days.count == 4, @"there and back again is no change, but the days still tell");
    check([[l.days valueForKey:@"when"] isEqual:[[l.days valueForKey:@"when"] sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"self" ascending:NO]]]], @"newest day first");

    // --- a day is a day --------------------------------------------------------------------------
    server = with(server, @{@"comment_suggested_search": @5});
    NSUInteger had = l.days.count;
    [x compareIfDue]; [x wait];
    server = with(server, @{@"comment_suggested_search": @6});
    l = look(x);
    check(l.days.count == had + 1 && [l.days.firstObject.changed.firstObject.words isEqual:@"6"], @"the daily look has had its turn today, yours always counts");

    // --- an update, and values that never sit still --------------------------------------------------
    later(24);
    tiktok = @"48.4.0";
    server = with(server, @{@"brand_new": @2});
    l = look(x);
    check([l.changes.version isEqual:@"48.4.0"] && [l.days.firstObject.version isEqual:@"48.4.0"], @"an update of TikTok is named");
    for (int i = 0; i < 12; i++) {
        later(24);
        server = with(server, @{@"rotating_feed_tip": @(i), @"comment_flag": i % 2 ? @1 : NSNull.null, @"steady": @7});
        l = look(x);
    }
    later(24);
    server = with(server, @{@"rotating_feed_tip": @99, @"steady": @8, @"comment_flag": @1});
    l = look(x);
    check([[l.changes.changed valueForKey:@"name"] isEqual:@[@"steady"]] && [[l.changes.restless valueForKey:@"name"] containsObject:@"rotating_feed_tip"], @"what differs nearly every time is set aside");

    // --- nothing private on the disk ---------------------------------------------------------------------
    server = with(server, @{@"secret": secret, @"packed_secret": secret[@"packed"]});
    later(24);
    look(x);
    NSMutableString *disk = [NSMutableString string];
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
        NSData *d = [[NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:f]] decompressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:nil];
        id v = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] ?: [NSPropertyListSerialization propertyListWithData:d options:0 format:nil error:nil];
        check([v isKindOfClass:[NSDictionary class]], [f stringByAppendingString:@" can be read back"]);
        [disk appendString:[v description]];
    }
    for (NSString *w in @[account, hash, @"Someone", @"HiuGf", log, @"8123456", @"9tSrke72"]) if ([disk containsString:w]) check(NO, [@"on the disk: " stringByAppendingString:w]);
    [[@"rubbish" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:[folder stringByAppendingPathComponent:@"experiments-now"] atomically:YES];
    later(24);
    l = look(x);
    check(l.all.count > 5 && !l.since, @"a damaged file means starting again, not a crash");

    // --- as many as TikTok has -----------------------------------------------------------------------------
    NSMutableDictionary *many = [NSMutableDictionary dictionary];
    NSArray *kinds = @[@"feed", @"comment", @"search", @"live", @"effect_config_ve", @"im", @"prf", @"profile", @"roma"];
    for (int i = 0; i < 12700; i++) {
        NSString *name = [NSString stringWithFormat:@"%@_some_longer_flag_name_%d", kinds[i % kinds.count], i];
        many[name] = i % 10 == 0 ? (id)@{@"enable": @(i % 2), @"interval_ms": @(i), @"list": @[@"homepage_hot", @"others_homepage", @{@"id": @(i), @"url": @"https://p16-x.com/a?b=1"}], @"names": @{@"a": @1.5, @"b": @"some text here", @"c": @YES}} : i % 3 ? (id)@(i % 2 == 0) : @(i);
    }
    NSString *big = [folder stringByAppendingPathComponent:@"big"];
    E *y = make(big);
    server = many;
    [y look:^(SovExperimentLook *_) {}]; [y wait];
    later(24);
    NSMutableDictionary *more = [many mutableCopy];
    for (int i = 0; i < 6000; i++) more[[NSString stringWithFormat:@"%@_some_longer_flag_name_%d", kinds[i % kinds.count], i]] = @"moved";
    server = more;
    double t = CFAbsoluteTimeGetCurrent();
    l = look(y);
    double took = CFAbsoluteTimeGetCurrent() - t;
    unsigned long long size = 0;
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:big error:nil]) size += [[NSFileManager.defaultManager attributesOfItemAtPath:[big stringByAppendingPathComponent:f] error:nil] fileSize];
    check(l.all.count == 12700 && l.changes.changed.count == 6000, [NSString stringWithFormat:@"12,700 values, 6,000 of them different: %.2f s, %llu KB on disk", took, size / 1024]);
    check(took < 5, @"and that is quick enough even on a busy Mac");

    // --- the screens ---------------------------------------------------------------------------------------------
    later(-24);
    SovExperimentsScreen *screen = [[SovExperimentsScreen alloc] initWithSource:x];
    check([titles([screen build]) hasPrefix:@"Reading TikTok's values"], @"it opens before anything is read");
    [screen setValue:l forKey:@"_look"];
    double b0 = cpu();
    NSArray *front = [screen build];
    double front0 = cpu() - b0;
    check(front0 < 0.1, [NSString stringWithFormat:@"the front page is built at once: %.0f ms", front0 * 1000]);
    check([titles(front) containsString:@"Search|"] && [titles(front) containsString:@"AI button on videos"] && [titles(front) containsString:@"Not sent"], @"areas, and the ones worth knowing even when they are not sent");
    UIViewController *(^push)(void) = [front[0][@"rows"] firstObject][@"push"];
    SovHomeList *changed = (SovHomeList *)push();
    b0 = cpu();
    NSArray *sections = [changed build];
    check([[sections[0][@"rows"] firstObject][@"detail"] isEqual:@"Feed, was 4 settings"] && cpu() - b0 < 0.05, @"a list of 6,000 makes a row when it is asked for");
    push = [sections[0][@"rows"] firstObject][@"push"];
    check([titles([(SovHomeList *)push() build]) containsString:@"Became moved|Was 4 settings"], @"and one value tells its story");
    for (NSDictionary *k in [E known]) {
        for (id v in @[@0, @1, @2, @3, @YES, @NO, @"odd", @{}, @[], @{@"is_enable": @"x", @"ratio": @"y", @"min_vv_interval": NSNull.null}]) {
            NSString *w = ((NSString *(^)(id))k[@"words"])(v), *what = [E whatOf:k[@"name"] value:v];
            if ((w && !w.length) || !what.length || [what containsString:@"\u2014"] || [k[@"title"] containsString:@"\u2014"]) check(NO, [@"no words for " stringByAppendingString:k[@"name"]]);
        }
        check(![[E areas][[E areaOf:k[@"name"]]][@"title"] isEqual:@"Everything else"], [k[@"title"] stringByAppendingString:@": in an area"]);
    }
    NSString *(^of)(NSString *, id) = ^(NSString *name, id v) { return [NSString stringWithFormat:@"%@. %@", ((NSString *(^)(id))[E knownNamed:name][@"words"])(v), [E whatOf:name value:v]]; };
    check([of(@"low_active_survey", @{@"is_enable": @YES, @"min_vv_interval": @8, @"ratio": @0.25}) containsString:@"On. TikTok asks people who don\u2019t use it much what they think of a video. At least 8 videos apart, and then one time in 4."], @"the numbers in the words are TikTok's");
    check([of(@"refresh_recovery_config", @{@"enable_background_exit_recovery": @1, @"background_expire_time_insecond": @10800}) hasSuffix:@"for up to 3h."] && [of(@"feed_play_progress_continue_config", @{@"enable": @YES, @"duration": @59999, @"playback": @30000}) containsString:@"longer than 1m pick up where you left off if you watched 30s"], @"and follow when TikTok changes them");

    // --- settings ---------------------------------------------------------------------------------------------------
    [E install];
    BOOL placed = NO;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *sec in g.sections) if ([sec[@"title"] isEqual:@"Experiments"]) placed = [g.title isEqual:@"Region and extras"];
    check(placed && [SovHomeCatalog isOn:@"sov_experiments"] && [SovHomeCatalog search:@"experiments on you"].count == 1, @"next to the other tools, on from the start, found by search");
    AWEOnlineABTestManager.sharedManager.abTestData = @{@"feed_x": @1};
    check(look([E shared]).all.count == 0, @"while TikTok is still starting there is nothing to compare");
    AWEABTestManager.sharedManager.hasReadAllData = YES;
    l = look([E shared]);
    check(l.all.count == 1 && [l named:@"feed_x"], @"the real reader asks TikTok's own store");

    [NSFileManager.defaultManager removeItemAtPath:folder error:nil];
    [NSFileManager.defaultManager removeItemAtPath:[folder stringByAppendingString:@"-list"] error:nil];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
