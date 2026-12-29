// The rules, against stand-ins with TikTok's real property names and types
// (48.3.0: followStatus is a q, createTime an NSNumber in seconds, the rest strings).
//   tests/run.sh rules
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignRules.h"
#import <stdatomic.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID; @property NSInteger followStatus;)
MODEL(AWEMusicModel, @property NSString *musicID, *musicName, *authorName;)
MODEL(AWEAwemeTextExtraModel, @property NSString *hashtagName;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *descriptionLanguage; @property NSNumber *createTime;
      @property AWEUserModel *author; @property AWEMusicModel *music; @property NSArray *textExtras; @property BOOL isAds;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void is(id got, id want, NSString *what) {
    BOOL ok = got == want || [got isEqual:want];
    check(ok, ok ? what : [NSString stringWithFormat:@"%@: got %@, wanted %@", what, got, want]);
}
static double now(void) { return NSDate.date.timeIntervalSince1970; }

// Hashtags in the caption also arrive as textExtras, as they do in the app.
static AWEAwemeModel *video(NSString *by, NSString *caption) {
    static atomic_int n;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"v%d", ++n];
    m.descriptionString = caption;
    m.createTime = @((long long)now() - 3600 * 5);
    m.author = [AWEUserModel new];
    m.author.customID = by;
    m.author.userID = by ? [@"id-" stringByAppendingString:by] : nil;
    NSMutableArray *extras = [NSMutableArray array];
    for (NSString *w in [caption componentsSeparatedByString:@" "]) if ([w hasPrefix:@"#"]) {
        AWEAwemeTextExtraModel *x = [AWEAwemeTextExtraModel new];
        x.hashtagName = [w substringFromIndex:1];
        [extras addObject:x];
    }
    m.textExtras = extras;
    return m;
}
static AWEMusicModel *sound(NSString *musicID, NSString *name) {
    AWEMusicModel *s = [AWEMusicModel new];
    s.musicID = musicID; s.musicName = name; s.authorName = @"Someone";
    return s;
}
static SovereignRules *R;
static NSString *why(AWEAwemeModel *m) { return [SovereignFeedFilter ruleBlocking:m].text; }
static NSString *says(NSString *caption) { return why(video(@"someone", caption)); }
static SovRule *rule(NSString *text) { return [SovRule ruleFromText:text]; }
static void only(NSArray *rules) { [R remove:R.rules saying:nil]; [R add:rules saying:nil]; }
static void set(NSString *key, id value) { [NSUserDefaults.standardUserDefaults setObject:value forKey:key]; }
static void settle(void) { [R flush]; [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]]; }
static SovRule *similar(AWEAwemeModel *m) {
    for (SovRule *r in [SovereignRules suggestionsForModel:m]) if (r.kind == SovRuleSimilar) return r;
    return nil;
}
static double micros(void (^work)(void)) {
    double t = NSProcessInfo.processInfo.systemUptime;
    work();
    return (NSProcessInfo.processInfo.systemUptime - t) * 1e6;
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignRules registerDefaults];
    R = SovereignRules.shared;
    [R start];

    printf("\n-- words, hashtags, creators, sounds\n");
    check(!says(@"anything at all"), @"no rules, nothing hidden");
    only(@[rule(@"noodle"), rule(@"#FitCheck"), rule(@"@Noodle.Nook"), rule(@"run don't walk"), rule(@"caf\u00e9")]);
    is(says(@"best NOODLE ever"), @"You muted \"noodle\"", @"a word, any case");
    check(says(@"ranking noodles tonight") != nil, @"its simple plural");
    check(says(@"so good #noodles") != nil, @"a word also matches as a hashtag");
    check(!says(@"noodlehead and canoodle"), @"but not inside other words");
    check(!says(@"thanks @noodle and @best.noodle"), @"and not inside someone's name");
    check(says(@"RUN DON\u2019T WALK to this") != nil, @"a phrase, with a curly apostrophe");
    check(!says(@"run, I don't want to walk"), @"but only in order");
    check(!says(@"I would run don't"), @"a phrase cut off by the end of the caption");
    check(says(@"cafe tour") != nil && says(@"CAF\u00c9") != nil, @"accents do not matter");
    is(says(@"today #fitcheck"), @"You muted #FitCheck", @"a hashtag");
    check(!says(@"fitcheck without the hash"), @"a muted hashtag is not a muted word");
    check(!says(@"#fitchecks"), @"and has to match whole");
    is(why(video(@"noodle.nook", @"hello")), @"You muted @Noodle.Nook", @"a creator by handle");
    check(!why(video(@"noodle.nook2", @"hello")), @"but not a longer handle");
    check(!why(video(nil, nil)), @"a video with no author and no caption");
    AWEAwemeModel *bare = [AWEAwemeModel new];
    check(!why(bare), @"a video with nothing at all");
    only(@[rule(@"ラーメン"), rule(@"\U0001F98B")]);
    check(says(@"今日のラーメンは最高") != nil, @"Japanese is found inside the sentence");
    check(says(@"butterfly \U0001F98B season") != nil, @"so is an emoji");
    check(!says(@"今日の天気"), @"and other Japanese is left alone");
    check(!rule(@" ") && !rule(@"a") && !rule(@"#") && !rule(@"@") && !rule(@"@two words"), @"text with nothing to match is refused");

    AWEAwemeModel *m = video(@"old.name", @"hi there");
    SovRule *who = [SovereignRules suggestionsForModel:m].firstObject;
    only(@[who]);
    AWEAwemeModel *renamed = video(@"new.name", @"hi");
    renamed.author.userID = @"id-old.name";
    check(why(renamed) != nil, @"a muted creator stays muted after changing their handle");
    AWEAwemeModel *taken = video(@"old.name", @"hi");
    taken.author.userID = @"id-stranger";
    check(!why(taken), @"and whoever takes the old handle is not muted");

    m = video(@"x", @"hello"); m.music = sound(@"77", @"Espresso");
    only(@[[SovereignRules suggestionsForModel:m][1]]);
    AWEAwemeModel *same = video(@"y", nil); same.music = sound(@"77", @"Espresso");
    is(why(same), @"You muted the sound \"Espresso\"", @"a sound");

    printf("\n-- how long\n");
    NSDateComponents *c = [NSDateComponents new];
    c.year = 2026; c.month = 12; c.day = 28; c.hour = 10;   // a Monday
    double monday = [NSCalendar.currentCalendar dateFromComponents:c].timeIntervalSince1970;
    is(sovRuleUntil(0, monday), nil, @"for good says nothing");
    is(sovRuleUntil(sovRuleExpiry(SovRuleDay, monday), monday), @"until tomorrow", @"a day");
    is(sovRuleUntil(monday + 4 * 86400, monday), @"until Friday", @"four days");
    check([sovRuleUntil(sovRuleExpiry(SovRuleWeek, monday), monday) containsString:@"4"], sovRuleUntil(sovRuleExpiry(SovRuleWeek, monday), monday));
    check([sovRuleUntil(monday + 7200, monday) containsString:@"12"], sovRuleUntil(monday + 7200, monday));
    SovRule *t = rule(@"#fitcheck");
    t.expires = now() + 0.4;
    only(@[t]);
    check([says(@"#fitcheck") hasPrefix:@"You muted #fitcheck until "], says(@"#fitcheck"));
    [NSThread sleepForTimeInterval:0.5];
    check(!says(@"#fitcheck"), @"a rule stops by itself when its time is up");

    printf("\n-- videos like it\n");
    AWEAwemeModel *seed = video(@"noodle.nook", @"3am ramen hack you need #ramen #noodles #mukbang #fyp");
    seed.music = sound(@"900", @"original sound");
    SovRule *like = similar(seed);
    is([like termList:9], @"#mukbang, #noodles, #ramen, the sound, 3am, hack", @"what it compares, in plain sight");
    only(@[like]);
    is(says(@"instant noodles, ranked #noodles #ramen #asmr"), @"Like a video you muted: #noodles, #ramen", @"two shared hashtags are enough");
    check(!says(@"my trip to Japan #ramen #travel #tokyo"), @"one is not");
    check(!says(@"dance practice #fyp #foryou #viral"), @"hashtags everyone uses do not count");
    AWEAwemeModel *busy = video(@"z", @"#ramen #noodles #a1 #b1 #c1 #d1 #e1 #f1 #g1 #h1 #i1 #j1 #k1 #l1 #m1");
    check(!why(busy), @"nor does a caption stuffed with hashtags");
    check(!similar(video(@"q", @"lol #fyp #ramen")), @"too little to go on: not offered");
    only(@[similar(video(@"n", @"a day in the life of a nurse on night shift"))]);
    check(!says(@"a day in my life as a night owl student"), @"a shared turn of phrase is not enough");
    check(!says(@"night shift at the bakery"), @"nor are two plain words");

    printf("\n-- people you follow\n");
    only(@[rule(@"noodle"), rule(@"@friend")]);
    for (NSNumber *s in @[@-1, @0, @1, @2, @4]) {
        m = video(@"someone", @"noodle"); m.author.followStatus = s.integerValue;
        BOOL follows = s.integerValue == 1 || s.integerValue == 2;
        check((why(m) == nil) == follows, [NSString stringWithFormat:@"follow status %@ is %@", s, follows ? @"kept" : @"hidden"]);
    }
    m = video(@"friend", @"hello"); m.author.followStatus = 2;
    check(why(m) != nil, @"muting a person holds even if you follow them");
    set(@"sov_rulesKeepFollowed", @NO);
    m = video(@"someone", @"noodle"); m.author.followStatus = 1;
    check(why(m) != nil, @"and the switch turns it off");
    set(@"sov_rulesKeepFollowed", @YES);

    printf("\n-- age and language\n");
    only(@[]);
    m = video(@"a", @"hi");
    set(@"sov_rulesMaxAge", @2592000);
    check(!why(m), @"five hours old is fine");
    m.createTime = nil;
    check(!why(video(@"a", @"x")) && !why(m), @"no date, no opinion");
    m = video(@"a", @"hi"); m.createTime = @((long long)now() - 40 * 86400);
    is(why(m), @"Posted over a month ago", @"too old");
    set(@"sov_rulesMinAge", @21600);
    is(why(video(@"a", @"hi")), @"Posted less than 6 hours ago", @"too new");
    set(@"sov_rulesMaxAge", @0); set(@"sov_rulesMinAge", @0);
    set(@"sov_rulesLanguages", @[@"en", @"hi"]);
    for (NSArray *row in @[@[@"en", @YES], @[@"en-GB", @YES], @[@"hi", @YES], @[@"un", @YES], @[@"", @YES], @[@"es", @NO], @[@"pt_BR", @NO]]) {
        m = video(@"a", @"hi"); m.descriptionLanguage = row[0];
        check((why(m) == nil) == [row[1] boolValue], [NSString stringWithFormat:@"language \"%@\" is %@: %@", row[0], [row[1] boolValue] ? @"kept" : @"hidden", why(m) ?: @"-"]);
    }
    set(@"sov_rulesLanguages", @[]);

    printf("\n-- quiet hours\n");
    int (^day)(int) = ^int(int d) { return 1 << d; };
    double sunday = monday - 86400 - 10 * 3600;   // 00:00
    check(sovRuleQuietAt(sunday + 23 * 3600, 1320, 420, 127), @"23:00 is inside 22:00 to 07:00");
    check(sovRuleQuietAt(sunday + 6 * 3600, 1320, 420, 127), @"so is 06:00");
    check(!sovRuleQuietAt(sunday + 7 * 3600, 1320, 420, 127), @"07:00 is not");
    check(sovRuleQuietAt(sunday + 30 * 3600, 1320, 420, day(0)), @"Sunday night runs into Monday morning");
    check(!sovRuleQuietAt(sunday + 6 * 3600, 1320, 420, day(0)), @"Sunday morning belongs to Saturday");
    check(sovRuleQuietAt(sunday + 10 * 3600, 540, 1020, day(0)) && !sovRuleQuietAt(sunday + 18 * 3600, 540, 1020, day(0)), @"a daytime window");
    SovRule *q = rule(@"politics"); q.quietOnly = YES;
    only(@[q, like]);
    check(!says(@"politics again"), @"a quiet hours rule waits");
    AWEAwemeModel *near = video(@"a", @"soup night #noodles #ramen #recipe #kitchen #cooking #dinner");
    check(!why(near), @"and a loose match is let through");
    set(@"sov_rulesQuiet", @YES); set(@"sov_rulesQuietStart", @0); set(@"sov_rulesQuietEnd", @0);
    is(says(@"politics again"), @"Quiet hours: you muted \"politics\"", @"until quiet hours");
    check(why(near) != nil, @"when a looser match is hidden too");
    set(@"sov_rulesQuietLoose", @NO);
    check(!why(near), @"unless that is switched off");
    set(@"sov_rulesQuiet", @NO);

    printf("\n-- switches and counting\n");
    only(@[rule(@"noodle")]);
    set(@"sov_rules", @NO);   check(!says(@"noodle"), @"the switch turns everything off");
    set(@"sov_rules", @YES);  check(says(@"noodle") != nil, @"and back on");
    set(@"sov_rulesPausedUntil", @(now() + 60)); check(!says(@"noodle"), @"paused");
    set(@"sov_rulesPausedUntil", @(now() - 1));  check(says(@"noodle") != nil, @"a pause ends by itself");
    NSString *source = R.rules.firstObject.ruleID;
    AWEAwemeModel *a = video(@"a", @"noodle one"), *b = video(@"b", @"plain"), *d = video(@"d", @"noodle two");
    NSInteger before = R.blockedInAll;
    is([SovereignFeedFilter filter:@[a, b, d] where:@"t"], @[b], @"the feed filter drops them");
    [SovereignBus postBlocked:a reason:[SovereignFeedFilter ruleBlocking:a] where:@"on screen"];
    [SovereignBus postBlocked:b reason:[SovereignReason text:@"Photo post" source:@"feed.photo"] where:@"t"];
    settle();
    check([R blockedBy:source] == 2 && R.blockedInAll == before + 2, @"each video counts once, and only for the rule that hid it");
    m = video(@"ad", @"noodle ad"); m.isAds = YES; set(@"sov_ads", @YES);
    [SovereignFeedFilter filter:@[m, b] where:@"t"];
    check([R blockedBy:source] == 2, @"an ad is not credited to a rule");

    printf("\n-- editing and undo\n");
    only(@[]);
    while (R.undoTitle) [R undo];
    [R add:@[rule(@"#one"), rule(@"#two")] saying:@"Muted 2 things"];
    SovRule *one = [R ruleLike:rule(@"#ONE")];
    check(one != nil, @"looked up by what it matches");
    [R remove:@[one] saying:@"Deleted #one"];
    SovRule *two = [R ruleLike:rule(@"#two")], *edited = [two copy];
    edited.expires = now() + 9e5;
    [R replace:two with:edited];
    is(R.undoTitle, @"Deleted #one", @"undo says what it will undo");
    [R undo];
    check(says(@"#one") != nil && [R ruleLike:rule(@"#two")].expires > 0, @"undo brings it back and keeps later edits");
    [R undo];
    check(!R.rules.count && !R.undoTitle, @"and back to where it started");
    [R add:@[rule(@"#one")] saying:nil]; [R add:@[rule(@"#one")] saying:nil];
    check(R.rules.count == 1, @"the same thing is never muted twice");

    printf("\n-- what the sheet offers\n");
    NSArray<SovRule *> *offer = [SovereignRules suggestionsForModel:seed];
    is([[offer valueForKey:@"label"] componentsJoinedByString:@" | "],
       @"@noodle.nook | original sound | 3am ramen hack you need #ramen #noodles #mukbang #fyp | #ramen | #noodles | #mukbang | 3am | ramen | hack", @"for a ramen video");
    is([SovereignRules commonHashtagsForModel:seed], @[@"#fyp"], @"#fyp is left out, and said to be");
    check([SovereignRules suggestionsForModel:nil].count == 0 && [SovereignRules suggestionsForModel:bare].count == 0, @"nothing for nothing");
    only(offer);
    check(why(seed) != nil, @"every offer matches the video it came from");
    for (SovRule *r in offer) { only(@[r]); if (!why(seed)) check(NO, r.label); }

    printf("\n-- files\n");
    only(@[rule(@"#keep"), q, like, who]);
    settle();
    NSString *path = [R valueForKey:@"path"];
    NSDictionary *saved = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path] options:0 error:nil];
    check([saved[@"rules"] count] == 4, @"rules are on disk");
    SovereignRules *again = [SovereignRules new];
    [again performSelector:@selector(load)];
    is([[again.rules valueForKey:@"json"] description], [[R.rules valueForKey:@"json"] description], @"and come back the same");
    NSData *file = [R exportData];
    NSString *problem = nil;
    SovRulesImport *im = [R readImport:file error:&problem];
    check(!im.fresh.count && im.known == 4, @"importing your own file adds nothing");
    only(@[rule(@"#keep")]);
    im = [R readImport:file error:&problem];
    check(im.fresh.count == 3 && im.known == 1 && im.filters.count, @"a file from another phone adds what is missing");
    for (NSString *bad in @[@"", @"[]", @"{}", @"{\"format\":\"sovereign-rules\"}", @"not json", @"{\"format\":\"sovereign-rules\",\"rules\":{}}"]) {
        problem = nil;
        if ([R readImport:[bad dataUsingEncoding:NSUTF8StringEncoding] error:&problem] || !problem) check(NO, [@"accepted: " stringByAppendingString:bad]);
    }
    NSString *nasty = @"{\"format\":\"sovereign-rules\",\"rules\":[1,null,{},{\"kind\":\"word\"},{\"kind\":\"word\",\"value\":7},{\"kind\":\"similar\",\"value\":\"x\",\"terms\":[1]},"
        "{\"kind\":\"word\",\"value\":\"fine\",\"until\":\"soon\",\"label\":3,\"quietHoursOnly\":\"yes\"}],\"filters\":{\"maxAge\":-5,\"quietStart\":\"x\",\"languages\":[3,\"es\",\"nonsense\"]}}";
    im = [R readImport:[nasty dataUsingEncoding:NSUTF8StringEncoding] error:&problem];
    check(im.fresh.count == 1 && im.unreadable == 6, @"broken entries are skipped, good ones kept");
    [SovereignRules applyFilters:im.filters];
    is([NSUserDefaults.standardUserDefaults arrayForKey:@"sov_rulesLanguages"], @[@"es"], @"filters are checked too");
    check([NSUserDefaults.standardUserDefaults doubleForKey:@"sov_rulesMaxAge"] == 0, @"a nonsense age is ignored");
    set(@"sov_rulesLanguages", @[]);
    [@"{broken" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    again = [SovereignRules new];
    [again performSelector:@selector(load)];
    check(!again.rules.count && [NSFileManager.defaultManager fileExistsAtPath:[path stringByAppendingString:@".bad"]], @"a broken file is set aside, not deleted");

    printf("\n-- the older lists\n");
    [SovereignManager setCreatorBlocklistFromString:@"@Someone, Some Body"];
    [SovereignManager setHashtagBlocklistFromString:@"Haul, #grwm"];
    [SovereignManager setKeywordBlocklistFromString:@"giveaway, #promo"];
    is([[[SovereignRules rulesFromOldLists] valueForKey:@"label"] componentsJoinedByString:@" "], @"@someone some body #haul #grwm giveaway #promo", @"are read");
    only([SovereignRules rulesFromOldLists]);
    m = video(@"zz", @"x"); m.author.nickname = @"Some Body";
    check(why(m) && says(@"#promo") && says(@"big giveaway"), @"and work as rules");
    set(@"sov_feed_filter", @YES);
    is(says(@"a giveaway today"), @"Caption has \"giveaway\"", @"the older lists still work until they are moved");
    set(@"sov_feed_filter", @NO);
    only(@[rule(@"#haul")]);
    [R moveOldLists];
    check(R.rules.count == 6 && [SovereignRules rulesFromOldLists].count == 0, @"they can be moved here, without doubles");
    [R undo];
    check(R.rules.count == 1 && [[SovereignManager keywordBlocklistString] isEqual:@"giveaway, #promo"], @"and undo puts the lists back");
    [SovereignManager setCreatorBlocklistFromString:@""]; [SovereignManager setHashtagBlocklistFromString:@""]; [SovereignManager setKeywordBlocklistFromString:@""];

    printf("\n-- a thousand rules\n");
    NSMutableArray *many = [NSMutableArray array];
    for (int i = 0; i < 1000; i++) {
        SovRule *r;
        if (i % 5 == 0) r = rule([NSString stringWithFormat:@"@creator%d", i]);
        else if (i % 5 == 1) r = rule([NSString stringWithFormat:@"#tag%d", i]);
        else if (i % 5 == 2) r = rule([NSString stringWithFormat:@"word%dx", i]);
        else if (i % 5 == 3) r = rule([NSString stringWithFormat:@"kitchen phrase %d", i]);
        else r = similar(video(@"s", [NSString stringWithFormat:@"kitchen recipe%dq #cooking #dish%d", i, i]));
        [many addObject:r];
    }
    only(@[]);
    double build = micros(^{ [R add:many saying:nil]; });
    NSMutableArray *feed = [NSMutableArray array];
    for (int i = 0; i < 2000; i++) [feed addObject:video(@"poster", [NSString stringWithFormat:@"what I cook in my kitchen on day %d, a recipe my grandmother taught me when I was small and still my favourite one #cooking #homemade #family #dinner%d", i, i])];
    __block int hits = 0;
    double first = micros(^{ for (id v in feed) hits += [R hitForModel:v] != nil; }) / feed.count;
    double next = micros(^{ for (id v in feed) hits += [R hitForModel:v] != nil; }) / feed.count;
    printf("      %.1f ms to change, %.0f us a video the first time, %.1f us after\n", build / 1000, first, next);
    check(hits == 0, @"none of them match by accident");
    check(build < 200000 && first < 2000 && next * 4 < first, @"it stays quick");   // generous: the machine is shared

    printf("\n-- many threads at once\n");
    static atomic_bool stop;
    static atomic_int wrong;
    dispatch_group_t g = dispatch_group_create();
    [R add:@[rule(@"noodle")] saying:nil];
    for (int k = 0; k < 4; k++) dispatch_group_async(g, dispatch_get_global_queue(0, 0), ^{
        int i = 0;
        while (!stop) @autoreleasepool {
            AWEAwemeModel *yes = video(@"p", @"noodle soup"), *no = video(@"p", @"plain rice");
            if (![R hitForModel:yes] || [R hitForModel:no]) wrong++;
            [R hitForModel:feed[i++ % feed.count]];
        }
    });
    for (int i = 0; i < 60; i++) {
        SovRule *r = rule([NSString stringWithFormat:@"#burst%d", i]);
        [R add:@[r] saying:@"x"];
        if (i % 2) [R undo];
    }
    stop = YES;
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
    check(wrong == 0, @"edits never disturb a check in progress");

    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
