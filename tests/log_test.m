// What TikTok logs: the doors, the counting, the words and what is hidden, with the
// names, types and shapes of real entries (values made up).
//   tests/run.sh log
#import "../src/SovereignLog.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <mach/mach_time.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(TTHttpRequestChromium, @property NSString *urlString;)
MODEL(TTHttpTaskChromium, @property TTHttpRequestChromium *request;)
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property AWEUserModel *author;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static SovLogNow *ask(SovereignLog *log) { return [log nowAtOnce]; }
static SovLogFact *fact(NSDictionary *said, NSString *path) {
    for (SovLogFact *f in SovLogFacts(said)) if ([f.path isEqual:path]) return f;
    return nil;
}
static NSString *hides(NSString *key, id value) {
    SovLogFact *f = fact(@{key: value}, key);
    return f.hidden ? f.value : nil;
}
static NSString *reads(NSString *name, NSDictionary *said) { return SovLogReading([SovLogEntry name:name said:said when:0 fate:SovLogPassedOn video:nil]); }

// TikTok's chain, as it is in 48.3.0: a front door, the methods that call each other,
// the place where Sovereign may stop it, and the part that sends.
static BOOL drops, twoWays, throws;
static void sends(id name, id params) { SovLogMark(name, params, SovLogPassedOn); }
static void implementation(id name, id params) {
    if (drops) { SovLogMark(name, params, SovLogHeld); return; }
    sends(name, params);
}
static void front(id name, id params, int again) {
    SovLogDoor door;
    BOOL first = SovLogEnter(&door, name);
    @try {
        if (throws) [NSException raise:@"x" format:@"y"];
        if (again > 0) front([name mutableCopy], params, again - 1);
        else {
            if (twoWays) { twoWays = NO; front(@"started_by_the_other", @{@"a": @1}, 0); }
            NSMutableDictionary *more = [params isKindOfClass:NSDictionary.class] ? [params mutableCopy] : [NSMutableDictionary dictionary];
            more[@"btm"] = @"a2270.b2001";
            implementation(name, more);
        }
    } @finally { if (first) SovLogLeave(&door, params); }
}

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignLog install];
    SovereignLog *log = [SovereignLog shared];

    // --- each entry once, and what became of it --------------------------------
    SovLogDoor early;
    if (SovLogEnter(&early, @"early")) SovLogLeave(&early, @{});
    check(ask(log).entries[0].fate == SovLogUnknown && !ask(log).today.dropped, @"until one entry has arrived, nothing is said about those that do not");
    [log forgetEverything];
    front(@"play_time", @{@"duration": @"4000"}, 12);
    SovLogNow *n = ask(log);
    check(n.entries.count == 1 && n.today.entries == 1, @"thirteen doors inside each other are one entry");
    check(n.entries[0].fate == SovLogPassedOn && !n.today.held && !n.today.dropped, @"it reached the part that sends");
    check([n.entries[0].said[@"btm"] isEqual:@"a2270.b2001"] && [n.entries[0].said[@"duration"] isEqual:@"4000"], @"kept in its last form, with what TikTok added on the way");
    front(@"play_time", @{}, 2); front(@"play_time", @{}, 0);
    check(ask(log).today.entries == 3, @"the same kind again is a new entry");
    twoWays = YES;
    front(@"video_play", @{}, 3);
    n = ask(log);
    check(n.today.entries == 5 && [n.today.kinds[@"started_by_the_other"] isEqual:@1] && [n.today.kinds[@"video_play"] isEqual:@1], @"an entry that sets off another counts as two");
    sends(@"straight_in", @{@"b": @2});
    check(ask(log).today.entries == 6, @"one that takes the back door counts too");
    drops = YES;
    front(@"video_pause", @{@"group_id": @"77"}, 4);
    n = ask(log);
    check(n.today.held == 1 && n.entries[0].fate == SovLogHeld && [n.entries[0].said[@"group_id"] isEqual:@"77"], @"what Sovereign stops is held back, and says what it would have said");
    implementation(@"not_through_the_front", @{});
    n = ask(log);
    check(n.today.held == 2 && n.today.entries == 8, @"also when it did not come through the front door");
    drops = NO;
    SovLogDoor door;
    if (SovLogEnter(&door, @"left_out")) SovLogLeave(&door, @{@"c": @3});
    n = ask(log);
    check(n.entries[0].fate == SovLogDropped && n.today.dropped == 1 && n.today.held == 2, @"one that goes no further, without us, is not called held back");
    throws = YES;
    @try { front(@"boom", @{}, 2); } @catch (id e) {}
    throws = NO;
    front(@"after", @{}, 1);
    n = ask(log);
    check([n.today.kinds[@"boom"] isEqual:@1] && [n.today.kinds[@"after"] isEqual:@1] && n.entries[0].fate == SovLogPassedOn, @"an exception on the way out leaves no door open");
    front(nil, nil, 1); front((id)@5, @[@1], 0); SovLogMark(nil, nil, SovLogHeld);
    front(@"odd", nil, 0);
    n = ask(log);
    check([n.today.kinds[@"odd"] isEqual:@1] && n.today.kinds[@"5"] == nil, @"no name, no entry; no parameters, an empty one");
    NSInteger before = n.today.entries;
    dispatch_apply(8, DISPATCH_APPLY_AUTO, ^(size_t i) { for (int k = 0; k < 50; k++) front([NSString stringWithFormat:@"t%zu", i], @{@"k": @(k)}, 3); });
    n = ask(log);
    check(n.today.entries == before + 400 && [n.today.kinds[@"t3"] isEqual:@50], @"eight threads at once: none lost, none twice");

    __block SovLogNow *later = nil;
    [log now:^(SovLogNow *x) { later = x; }];
    while (!later) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    check(later.today.entries == n.today.entries && later.entries[0] == n.entries[0], @"the screen gets the same, without waiting");

    // --- the switch ------------------------------------------------------------
    before = n.today.entries;
    [ud setBool:NO forKey:SovLogOn];
    front(@"unseen", @{}, 3); sends(@"unseen", @{}); drops = YES; front(@"unseen", @{}, 0); drops = NO;
    n = ask(log);
    check(n.today.entries == before && !n.entries.count, @"off: nothing is counted, and what the entries said is gone at once");
    [ud setBool:YES forKey:SovLogOn];

    // --- the copy --------------------------------------------------------------
    NSMutableDictionary *inner = [@{@"x": [@"now" mutableCopy]} mutableCopy];
    NSMutableDictionary *mine = [@{@"in": inner, @"list": [@[@1, @[@2]] mutableCopy], @"self": log, @"null": NSNull.null, @7: @"seven"} mutableCopy];
    NSDictionary *copy = SovLogCopy(mine);
    [inner[@"x"] setString:@"later"]; inner[@"y"] = @1; [mine removeAllObjects];
    check([copy[@"in"] isEqual:@{@"x": @"now"}] && [copy[@"list"] isEqual:@[@1, @[@2]]], @"what TikTok changes afterwards does not change it");
    check([copy[@"self"] isEqual:@"(SovereignLog)"] && [copy[@"null"] isEqual:@""] && [copy[@"7"] isEqual:@"seven"], @"none of TikTok's objects are kept alive");
    NSMutableDictionary *wide = [NSMutableDictionary dictionary];
    for (int i = 0; i < 478; i++) wide[[NSString stringWithFormat:@"key_%d", i]] = i % 3 ? @(i) : [NSString stringWithFormat:@"value %d", i];
    check(SovLogCopy(wide).count == 478, @"the widest entry in the map, 478 values, is whole");
    check(SovLogCopy(@[@1]).count == 0 && SovLogCopy(nil).count == 0, @"anything but a dictionary is an empty one");
    NSString *longText = [@"" stringByPaddingToLength:90000 withString:@"ab\U0001F600" startingAtIndex:0];
    check([SovLogCopy(@{@"t": longText})[@"t"] length] < 20100, @"a very long value is cut");

    // --- counting --------------------------------------------------------------
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@"/log.plist"]];
    SovereignLog *l = [[SovereignLog alloc] initWithFile:file];
    double noon = [NSCalendar.currentCalendar startOfDayForDate:[NSDate date]].timeIntervalSinceReferenceDate + 1, yesterday = noon - 86000;
    void (^log_)(int, double) = ^(int many, double at) { for (int i = 0; i < many; i++) [l note:@"k" said:nil fate:SovLogPassedOn when:at]; };
    [l video:@"0" who:@"@a" when:yesterday]; log_(5, yesterday);
    [l video:@"1" who:@"@a" when:yesterday]; log_(5, yesterday);
    [l video:@"2" who:@"@a" when:yesterday]; log_(5, yesterday); [l note:@"k" said:nil fate:SovLogHeld when:yesterday];
    [l video:@"3" who:@"@a" when:yesterday];
    log_(9, noon);                                             // before the first video of the day
    [l video:@"4" who:@"@noodle.nook" when:noon]; log_(60, noon);
    [l video:@"4" who:@"@noodle.nook" when:noon]; log_(2, noon);     // back from another screen
    [l video:@"5" who:@"@b" when:noon]; log_(50, noon);
    [l video:@"6" who:@"@c" when:noon]; log_(900, noon);            // a long detour
    [l video:@"7" who:@"@d" when:noon]; log_(1, noon);
    n = ask(l);
    check(n.today.entries == 1022 && n.today.videos == 4, @"midnight starts a new day");
    check(n.days.count == 1 && n.days[0].entries == 16 && n.days[0].held == 1 && n.days[0].typical == 5 && !n.days[0].kinds, @"yesterday is kept as counts, without the kinds");
    check(n.today.typical == 62, @"entries from one video to the next: the middle one, so a detour does not count");
    check([n.entries[0].video.who isEqual:@"@d"] && n.entries[0].video.count == 1 && [n.entries[1].video.who isEqual:@"@c"], @"each entry knows which video was on screen");
    check(n.entries.count <= 1100 && n.entries.count >= 1000, @"at most about a thousand entries are held");
    for (NSString *a in @[@"https://log-va.tiktokv.com/service/2/app_log/?device_id=7", @"https://log-dr.tiktokv.com/service/2/app_log_forward/?iid=7", @"https://log-va.tiktokv.com/service/2/app_alert_check/", @"https://api-va.tiktokv.com/aweme/v2/feed/?x=1", @"not an address", @""])
        [l request:a when:noon];
    n = ask(l);
    check(n.today.requests == 4 && n.today.batches == 2 && [n.today.servers[@"log-va.tiktokv.com"] isEqual:@2], @"requests by server, and which carry the log");
    [l flush];
    NSString *raw = [[NSDictionary dictionaryWithContentsOfFile:file] description];
    check(raw.length && ![raw containsString:@"noodle"] && ![raw containsString:@"device_id"], @"names and addresses are not in the file");
    SovereignLog *again = [[SovereignLog alloc] initWithFile:file];
    n = ask(again);
    check(n.today.entries == 1022 && n.today.typical == 62 && n.today.batches == 2 && [n.today.kinds[@"k"] isEqual:@1022] && n.days.count == 1, @"the counts are there after a restart");
    check(!n.entries.count, @"the entries are not");
    [again forgetEverything];
    n = ask(again);
    check(!n.today.entries && !n.today.kinds.count && !n.days.count && n.today.day.length == 10, @"forget everything");
    [@"rubbish" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    n = ask([[SovereignLog alloc] initWithFile:file]);
    check(!n.today.entries && n.today.day.length, @"a broken file is an empty one");
    [@{@"today": @{@"day": @5}, @"days": @[@1, @{}], @"kinds": @[], @"between": @"x"} writeToFile:file atomically:YES];
    check(ask([[SovereignLog alloc] initWithFile:file]).days.count == 0, @"so is one with the wrong things in it");

    // --- TikTok's objects ------------------------------------------------------
    TTHttpTaskChromium *task = [TTHttpTaskChromium new];
    task.request = [TTHttpRequestChromium new];
    task.request.urlString = @"https://mon.tiktokv.com/monitor/collect/batch/?x=1";
    before = ask(log).today.requests;
    SovLogAsk(task); SovLogAsk(nil); SovLogAsk([TTHttpTaskChromium new]);
    check(ask(log).today.requests == before + 1, @"a request is read off the task");
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @"7714000000000000010"; m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    [SovereignBus postShown:m];
    front(@"video_show", @{}, 0);
    check([ask(log).entries[0].video.who isEqual:@"@noodle.nook"], @"and the name off the video");

    // --- what is hidden --------------------------------------------------------
    for (NSString *k in @[@"author_id", @"to_user_id", @"from_user_ids", @"rec_uid", @"comment_author_uid", @"repost_uid_str", @"homepage_uid", @"page_uid", @"profile_user_id", @"conversation_id", @"author_list", @"nick_name", @"userID"])
        if (![hides(k, @"107955") isEqual:@"an account"]) check(NO, [@"an account shows: " stringByAppendingString:k]);
    for (NSString *k in @[@"token_type", @"source_btm_token", @"inbox_session_id", @"app_sessionid", @"nxet_sessid", @"access_key", @"_res_access_key", @"csrf", @"x_signature"])
        if (![hides(k, @"abc12") isEqual:@"a key"]) check(NO, [@"a key shows: " stringByAppendingString:k]);
    for (NSString *k in @[@"device_id", @"openudid", @"idfa", @"idfv", @"iid", @"cdid", @"did"]) if (![hides(k, @"abc12") isEqual:@"this phone"]) check(NO, [@"the phone shows: " stringByAppendingString:k]);
    for (NSString *k in @[@"local_contact_count", @"email", @"phone_number", @"birthday"]) if (![hides(k, @214) isEqual:@"a contact"]) check(NO, [@"a contact shows: " stringByAppendingString:k]);
    check([hides(@"longitude", @-72.25) isEqual:@"a place"], @"names of accounts, keys, phones, contacts and places are hidden");
    for (NSString *k in @[@"earphone_status", @"has_user_name", @"tab_name", @"enter_from", @"duration", @"is_verify", @"user_level", @"volume_value", @"music_name", @"thermal", @"identity"]) if (hides(k, @"1")) check(NO, [@"hidden for nothing: " stringByAppendingString:k]);
    check(!hides(@"is_recent_contact", @YES) && !hides(@"has_bio_signature", @"1"), @"yes or no gives nobody away");
    check(!hides(@"group_id", @"7714000000000000010") && !hides(@"aweme_ids", @"7663000000000000009,7717000000000000013") && !hides(@"hashtag_id", @"1667427454767109") && !hides(@"comment_id", @"7724000000000000016")
          && !hides(@"request_id", @"2026122719000000000000000000000003") && !hides(@"btm_unit_id", @"a2270.b2001.c0.d0.1798398578589280") && !hides(@"last_ts", @1798398578589280) && !hides(@"err_code", @9223372036854775807), @"public numbers stay: videos, sounds, comments, times");
    check([hides(@"something", @"7139000000000000005") isEqual:@"an account"] && [hides(@"something", @7139000000000000005) isEqual:@"an account"], @"a long number without a public name does not");
    check([hides(@"s_url", @"aweme://user/profile/107955") isEqual:@"an account"] && !hides(@"s_url", @"aweme://setting"), @"nor the address of a profile");
    check([hides(@"note", @"write to jo@example.com") isEqual:@"a contact"] && [hides(@"note", @"call +1 (860) 555-0142") isEqual:@"a contact"], @"nor an e-mail address or a phone number inside a value");
    check([hides(@"note", @"10.0.0.21") isEqual:@"a place"] && !hides(@"sdk_version", @"3.12.90.1"), @"nor an address on the network, but a version is not one");
    check([hides(@"note", @"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9abcdef0123456789") isEqual:@"a key"], @"nor anything that looks like a key");
    check([hides(@"percentage", @0.6006788198977163) length] == 0 && !hides(@"x", @"0.38241996389891697"), @"decimals are not account numbers");
    NSDictionary *story = @{@"author_list": @"6916000000000000003,6936000000000000004", @"group_id": @"6916000000000000003", @"num": @2};
    check([fact(story, @"group_id").value isEqual:@"an account"] && fact(story, @"num").hidden == NO, @"an account under a second name is hidden there too");
    NSDictionary *deep = @{@"log_pb": @{@"impr_id": @"2026", @"user_id": @"12"}, @"trans_params": @"{\"a\":{\"token\":\"tt\",\"cold\":\"0\",\"author\":{\"id\":\"99\",\"region\":\"US\"}}}", @"7139000000000000005": @"x"};
    check([fact(deep, @"log_pb.impr_id").value isEqual:@"2026"] && fact(deep, @"log_pb.user_id").hidden && fact(deep, @"trans_params.a.token").hidden && fact(deep, @"trans_params.a.author.id").hidden
          && [fact(deep, @"trans_params.a.author.region").value isEqual:@"US"] && fact(deep, @"trans_params.a.cold").empty, @"values inside values are opened and looked at one by one");
    check([fact(@{@"p": @0.00002445}, @"p").value isEqual:@"0.0000245"] && [fact(@{@"p": @19.503}, @"p").value isEqual:@"19.503"], @"small numbers are written out");
    check(fact(deep, @"(hidden)") && !fact(deep, @"7139000000000000005"), @"even a name can be an account");
    check([fact(@{@"url": @"https://p16.tiktokcdn-us.com/a.heic?x-signature=abc&t=1"}, @"url").value isEqual:@"https://p16.tiktokcdn-us.com/a.heic?\u2026"], @"what follows an address is cut off");
    NSString *text = SovLogText([SovLogEntry name:@"chat_show" said:@{@"conversation_id": @"0:1:6565000000000000001:7139000000000000005", @"unread_cnt": @3} when:0 fate:SovLogPassedOn video:nil]);
    check([text isEqual:@"chat_show\nconversation_id: (hidden: an account)\nunread_cnt: 3\n"], @"a copy hides the same");
    NSMutableDictionary *loop = [NSMutableDictionary dictionary]; NSMutableDictionary *at = loop;
    for (int i = 0; i < 40; i++) { NSMutableDictionary *next = [NSMutableDictionary dictionary]; at[@"d"] = next; at = next; }
    at[@"user_id"] = @"7139000000000000005";
    check(SovLogFacts(SovLogCopy(loop)).count == 1 && ![SovLogFacts(loop)[0].value containsString:@"71395"] , @"very deep values end somewhere");

    // --- the words -------------------------------------------------------------
    NSUInteger you = 0;
    NSMutableSet *names = [NSMutableSet set];
    for (SovLogKind *k in [SovLogKind all]) {
        if ([names containsObject:k.name]) check(NO, [@"twice: " stringByAppendingString:k.name]);
        [names addObject:k.name];
        you += k.aboutYou;
        NSString *all = [NSString stringWithFormat:@"%@ %@", k.title, k.line];
        if (!k.title.length || !k.line.length || !k.symbol.length || k.title.length > 44 || k.line.length > 190) check(NO, [@"title or line: " stringByAppendingString:k.name]);
        if ([all containsString:@"\u2014"] || [all containsString:@"_"] || ![k.line hasSuffix:@"."]) check(NO, [@"words: " stringByAppendingString:k.name]);
        if (![UIImage systemImageNamed:k.symbol]) check(NO, [@"no such symbol: " stringByAppendingString:k.symbol]);
    }
    check(names.count >= 60 && you >= 50, [NSString stringWithFormat:@"%lu kinds have words, %lu of them about you", (unsigned long)names.count, (unsigned long)you]);
    SovLogKind *odd = [SovLogKind named:@"nxet_brand_new"];
    check(!odd.known && !odd.aboutYou && [odd.title isEqual:@"nxet_brand_new"] && !odd.line && [UIImage systemImageNamed:odd.symbol], @"the rest keep TikTok's name");

    NSString *preload = @"{\"head\":0.0038,\"staytime_ds\":19.503,\"skip\":0.4658,\"finish\":0.3747,\"click_comment\":0.163,\"dislike\":0.00004,\"like\":0.006}";
    check([reads(@"play_time", @{@"duration": @"39704", @"video_duration": @65113, @"preload": preload}) isEqual:@"You watched 40s of 1m 5s. TikTok expected 20s."], @"play_time: how long you stayed, next to TikTok's guess");
    check([reads(@"play_time", @{@"duration": @4935, @"video_duration": @0}) isEqual:@"You stayed for 4.9s."] && !reads(@"play_time", @{@"duration": @""}) && !reads(@"play_time", @{}), @"and only what is there");
    NSArray *g = SovLogGuesses(@{@"preload": preload});
    check(g.count == 6 && [g[0] isEqual:@[@"You\u2019ll watch for", @"20s"]] && [g[1] isEqual:@[@"You\u2019ll watch to the end", @"37%"]] && [g.lastObject isEqual:@[@"You\u2019ll say you\u2019re not interested", @"Under 0.1%"]], @"its other guesses are read out");
    check(!SovLogGuesses(@{@"preload": @"{broken"}).count && !SovLogGuesses(@{@"preload": @[]}).count && !SovLogGuesses(@{}).count, @"or nothing");
    check([reads(@"perf_feed_response", @{@"recent_video_playtime": @"00022222"}) isEqual:@"You watched all of the last 5 videos for more than 2 seconds."], @"perf_feed_response: 2 is a stay");
    check([reads(@"perf_feed_response", @{@"recent_video_playtime": @"12211222"}) isEqual:@"Of the last 8 videos, you left 3 within 2 seconds."], @"1 is leaving within 2 seconds");
    check(!reads(@"perf_feed_response", @{@"recent_video_playtime": @"00000000"}) && !reads(@"perf_feed_response", @{@"recent_video_playtime": @"00021230"}) && !reads(@"perf_feed_response", @{}), @"a code nobody knows is not read");
    check([reads(@"nxet_page_stay", @{@"nxet_duration": @6007, @"nxet_undefined_xpath": @"TTKTabBarController.SovHomeGroupScreen.UIView"}) isEqual:@"This entry names one of Sovereign\u2019s screens: SovHomeGroupScreen."], @"an entry that names one of our screens says so");
    check([reads(@"nxet_page_stay", @{@"nxet_duration": @6007, @"s_class_name": @"AWEFeedRootViewController"}) isEqual:@"6.0s on AWEFeedRootViewController."], @"one that does not, does not");
    check([reads(@"tt_ad_feature_upload", @{@"content": @"{\"cl_is_wifi\": 1, \"cnt_video_click_comment_button_7d\": 258}"}) isEqual:@"2 numbers. You opened the comments 258 times in 7 days."], @"the summary for ads is read");
    check([reads(@"play_session_events", @{@"audio_route": @"BluetoothA2DPOutput", @"access": @"wifi"}) isEqual:@"The sound went to Bluetooth, the video came over Wi-Fi."] && !reads(@"play_session_events", @{@"audio_route": @"New"}), @"where the sound went");
    NSUInteger spoke = 0;
    for (NSString *name in [names setByAddingObject:@"x"]) for (NSDictionary *odd in @[@{}, @{@"duration": NSNull.null, @"preload": @5, @"content": @[@1], @"search_keyword": @{}, @"input_features": @"[]", @"audio_route": @3, @"scene": @1, @"nxet_duration": @[], @"rank_num": @"x"}, story, deep])
        spoke += SovLogReading([SovLogEntry name:name said:odd when:0 fate:SovLogHeld video:nil]).length > 0;
    check(YES, [NSString stringWithFormat:@"no kind trips over wrong values (%lu said something)", (unsigned long)spoke]);
    for (NSString *h in @[@"log-va.tiktokv.com", @"log-dr.tiktokv.com"]) check([SovLogServer(h)[0] isEqual:@"The log itself"], h);
    for (NSArray *p in @[@[@"mon.tiktokv.com", @"Performance reports"], @[@"api-va.tiktokv.com", @"TikTok's main server"], @[@"p16-common-sign.tiktokcdn-us.com", @"Pictures"], @[@"lf16-geckocdn.tiktokcdn-us.com", @"Parts of the app"], @[@"lf16-effectcdn-us.tiktokcdn-us.com", @"Effects"],
                         @[@"webcast-va.tiktokv.com", @"LIVE"], @[@"im-va.tiktokv.com", @"Messages"], @[@"oec-api.tiktokv.com", @"Shop"], @[@"jsb-va.tiktokv.com", @"Parts of the app"], @[@"search.tiktokv.com", @"Search"], @[@"example.com", @"Other"]])
        if (![SovLogServer(p[0])[0] isEqual:p[1]]) check(NO, p[0]);

    // --- the way in ------------------------------------------------------------
    BOOL placed = NO;
    for (SovHomeGroup *grp in [SovHomeCatalog groups]) for (NSDictionary *s in grp.sections) if ([s[@"title"] isEqual:@"What TikTok logs"]) placed = [grp.title isEqual:@"Privacy"];
    check(placed && [SovHomeCatalog rowForKey:SovLogOn], @"the switch and the screen are in Privacy");
    for (Class c in @[[SovLogScreen class], [SovLogEntryScreen class], [SovLogKindsScreen class], [SovLogServersScreen class], [SovLogDaysScreen class]]) if (![c isSubclassOfClass:[UITableViewController class]]) check(NO, @"screens");

    // --- what it costs ---------------------------------------------------------
    [log forgetEverything]; ask(log);
    NSMutableDictionary *usual = [NSMutableDictionary dictionary];
    for (int i = 0; i < 90; i++) usual[[NSString stringWithFormat:@"key_%d", i]] = i % 4 ? @(i) : [NSString stringWithFormat:@"value %d", i];
    mach_timebase_info_data_t tb; mach_timebase_info(&tb);
    uint64_t t0 = mach_absolute_time();
    for (int i = 0; i < 3000; i++) { SovLogDoor d; if (SovLogEnter(&d, @"cost")) { SovLogMark(@"cost", usual, SovLogPassedOn); SovLogLeave(&d, usual); } }
    double us = (mach_absolute_time() - t0) * tb.numer / tb.denom / 1000.0 / 3000;
    printf("      %.1f microseconds on TikTok's thread for an entry of 90 values, so %.2f ms for the 60 of a swipe (this Mac, not optimised)\n", us, us * 60 / 1000);
    check(us < 200, @"an entry costs little on the thread it came from");

    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed != 0;
} }
