// The journal, on a Mac, against stand-ins for TikTok's model classes.
//   tests/run.sh journal          SOV_BIG=300000 for the speed test at that size
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"
#import <sqlite3.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeCommerceModel, @property BOOL isPseudoAd; @property NSString *bcLabelTestText; @property NSInteger brandedContentType;)
MODEL(TTKBoostInfo, @property NSString *targetVV, *endTime, *region;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *socialName, *userID;)
MODEL(AWEMusicModel, @property NSString *musicName, *authorName;)
MODEL(AWEVideoModel, @property NSNumber *duration;)
MODEL(AWEAwemeTextExtraModel, @property NSString *hashtagName;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *title; @property BOOL isAds, isSoftAds;
      @property AWEAwemeCommerceModel *commerceModel; @property id originAdInfo, i18nAnchorsExtras, photoAlbum;
      @property NSArray *i18nAnchors, *boostInfo, *textExtras; @property AWEUserModel *author; @property AWEMusicModel *music;
      @property AWEVideoModel *video; @property NSNumber *createTime; @property BOOL isUserRecommendBigCard;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void pump(NSTimeInterval s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
// Runs an asynchronous question to its answer.
static id ask(void (^question)(void (^)(id))) {
    __block id answer = nil;
    __block BOOL back = NO;
    question(^(id a) { answer = a; back = YES; });
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:120];
    while (!back && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    if (!back) check(NO, @"an answer arrived in time");
    return answer;
}
static NSArray<SovJournalEntry *> *find(SovereignJournal *j, NSString *text) { return ask(^(void (^r)(id)) { [j find:text before:nil then:r]; }); }
static NSString *ids(NSArray<SovJournalEntry *> *list) { return [[list valueForKey:@"item"] componentsJoinedByString:@" "]; }
static NSInteger today(NSInteger back) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyyMMdd";
    return [f stringFromDate:[NSCalendar.currentCalendar dateByAddingUnit:NSCalendarUnitDay value:-back toDate:[NSDate date] options:0]].integerValue;
}
static SovJournalStats *stats(SovereignJournal *j, NSInteger from, NSInteger to) { return ask(^(void (^r)(id)) { [j statsFrom:today(from) to:today(to) then:r]; }); }

static NSDictionary *event(NSString *item, NSString *handle, NSString *caption, NSArray *tags, NSTimeInterval ago, double seconds) {
    NSMutableDictionary *e = [@{@"item": item, @"handle": handle, @"caption": caption, @"at": [NSDate dateWithTimeIntervalSinceNow:-ago], @"seconds": @(seconds)} mutableCopy];
    if (tags) e[@"tags"] = tags;
    return e;
}
static NSDictionary *plus(NSDictionary *e, NSDictionary *more) { NSMutableDictionary *m = [e mutableCopy]; [m addEntriesFromDictionary:more]; return m; }

static AWEAwemeModel *video(NSString *item, NSString *caption) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = item;
    m.descriptionString = caption;
    m.author = [AWEUserModel new];
    m.author.customID = @"some.one";
    m.author.userID = @"42";
    m.commerceModel = [AWEAwemeCommerceModel new];
    m.music = [AWEMusicModel new];
    m.music.musicName = @"original sound"; m.music.authorName = @"Maya";
    return m;
}

static void searching(NSString *dir, BOOL fts) {
    SovereignJournal *j = [[SovereignJournal alloc] initWithFolder:dir fullText:fts];
    NSString *how = fts ? @"index: " : @"scan: ";
    [j write:event(@"1", @"noodle.nook", @"Buldak carbonara in five minutes", @[@"ramen", @"easyrecipe"], 400, 12)];
    [j write:event(@"2", @"maya_k", @"My cat Büşra fell off the couch \U0001F602 100% real", @[@"cats"], 300, 8)];
    [j write:event(@"3", @"rameniac", @"ranking every noodle shop", nil, 200, 30)];
    [j write:event(@"4", @"tokyo", @"今日のラーメンは最高 नमस्ते दुनिया", @[@"ラーメン"], 100, 5)];
    [j write:plus(event(@"5", @"seller", @"noodle deal", nil, 50, 0), @{@"blocked": @YES, @"signals": @(SovSignalShop), @"reasons": @[@"Sells a TikTok Shop product"]})];
    NSArray *cases = @[@[@"", @"4 3 2 1", @"no text lists everything, newest first"], @[@"noo", @"3 1", @"the start of a word is enough, in caption or name"],
        @[@"noodle rank", @"3", @"every word has to be there"], @[@"@ramen", @"3", @"@ looks at creators only"], @[@"#ramen", @"1", @"# looks at hashtags only"],
        @[@"@noodle.nook", @"1", @"a name with a dot"], @[@"@maya_k", @"2", @"a name with an underscore"], @[@"\U0001F602", @"2", @"an emoji"],
        @[@"ラーメン", @"4", @"Japanese, in the middle of a run"], @[@"नमस्ते", @"4", @"Hindi"], @[@"100%", @"2", @"a percent sign is not a wildcard"],
        @[@"\"* OR (", @"", @"query punctuation is harmless"], @[@"deal", @"", @"blocked videos are not in what you have seen"], @[@"@", @"4 3 2 1", @"a lone @ is ignored"]];
    for (NSArray *c in cases) {
        NSString *got = ids(find(j, c[0]));
        check([got isEqualToString:c[1]], [NSString stringWithFormat:@"%@%@%@", how, c[2], [got isEqualToString:c[1]] ? @"" : [@", got: " stringByAppendingString:got]]);
    }
    if (fts) check([ids(find(j, @"busra")) isEqualToString:@"2"], [how stringByAppendingString:@"accents do not matter"]);

    __block NSInteger answers = 0;
    for (NSString *t in @[@"n", @"no", @"noo"]) [j find:t before:nil then:^(NSArray *a) { answers++; }];
    pump(0.3);
    check(answers == 1, [how stringByAppendingString:@"only the last of three quick searches answers"]);
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal"];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];

    searching([tmp stringByAppendingPathComponent:@"fts"], YES);
    searching([tmp stringByAppendingPathComponent:@"scan"], NO);

    // --- totals ---
    NSString *dir = [tmp stringByAppendingPathComponent:@"totals"];
    SovereignJournal *j = [[SovereignJournal alloc] initWithFolder:dir fullText:YES];
    NSTimeInterval day = 86400;
    [j write:event(@"a", @"ann", @"one", @[@"cats", @"fyp"], 0, 100)];
    [j write:plus(event(@"a", @"ann", @"one", @[@"cats", @"fyp"], 0, 20), @{@"times": @0})];
    [j write:event(@"b", @"bob", @"two", @[@"cats", @"fyp"], 0, 2)];
    [j write:plus(event(@"c", @"bob", @"three", @[@"dogs", @"fyp"], 0, 60), @{@"elsewhere": @1, @"signals": @(SovSignalShop)})];
    [j write:plus(event(@"d", @"ann", @"four", nil, 0, 10), @{@"signals": @(SovSignalHeated)})];
    NSDictionary *hidden = plus(event(@"e", @"shop", @"five", nil, 0, 0), @{@"blocked": @YES, @"signals": @(SovSignalPseudoAd | SovSignalShop), @"reasons": @[@"because"]});
    [j write:hidden];
    [j write:hidden];
    [j write:plus(event(@"f", @"dan", @"six", nil, 0, 0), @{@"blocked": @YES, @"rule": @"You muted @dan", @"source": @"R1"})];
    [j write:event(@"g", @"old", @"seven", nil, 10 * day, 40)];
    SovJournalStats *s = stats(j, 0, 0);
    check(s.videos == 4 && fabs(s.seconds - 192) < 0.01, @"today: four videos, 192 seconds");
    check(s.skipped == 1, @"one was left within three seconds");
    check(s.blocked == 2 && s->blockedBy[SovKindDisguised] == 1 && s->blockedBy[SovKindRule] == 1, @"the same video blocked twice counts once, under the right kind");
    check(s.arrived == 5 && s.commercial == 1 && s.boosted == 1, @"a video from another place is not the feed's doing");
    check([s.creators.firstObject.name isEqual:@"ann"] && fabs(s.creators.firstObject.seconds - 130) < 0.01, @"most watched creator");
    check([s.hashtags.firstObject.name isEqual:@"cats"] && s.hashtags.count == 2, @"most seen hashtag, without #fyp");
    check(stats(j, 10, 1).videos == 1, @"another stretch of days");
    double hours = 0;
    for (int h = 0; h < 24; h++) hours += s->hours[h];
    check(fabs(hours - 192) < 0.01, @"the hours add up");
    SovJournalEntry *a = find(j, @"one").firstObject;
    check(a.times == 1 && fabs(a.seconds - 120) < 0.01, @"a second write adds time, not a view");
    NSArray<SovJournalEntry *> *blocked = ask(^(void (^r)(id)) { [j blockedOfKind:-1 before:nil then:r]; });
    check(blocked.count == 2 && [blocked[0].rule isEqual:@"You muted @dan"] && [blocked[1].reasons isEqual:@[@"because"]], @"the blocked list keeps the reasons");
    blocked = ask(^(void (^r)(id)) { [j blockedOfKind:SovKindDisguised before:nil then:r]; });
    check(blocked.count == 1, @"and can show one kind");
    check(sovKindOf(SovSignalDisclosed, nil, nil) == SovKindDisguised && sovKindOf(SovSignalDisclosed | SovSignalShop, nil, nil) == SovKindShop, @"a paid label counts as a disguised ad, a Shop video as a Shop video");
    check(sovKindOf(0, @"Photo post", @"feed.photo") == SovKindFilter && sovKindOf(0, @"You muted #x", @"A1B2") == SovKindRule, @"a filter and a rule are told apart");
    NSDictionary *days = ask(^(void (^r)(id)) { [j daysFrom:today(20) to:today(0) then:r]; });
    check(days.count == 2 && fabs([days[@(today(10))] doubleValue] - 40) < 0.01, @"seconds per day");

    NSURL *file = ask(^(void (^r)(id)) { [j exportJSON:r]; });
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:file] ?: NSData.data options:0 error:nil];
    check([json[@"videos"] count] == 7 && [json[@"days"] count] == 7, @"the export is valid JSON with everything in it");
    check([[json[@"videos"] firstObject][@"link"] isEqual:@"https://www.tiktok.com/@ann/video/a"], @"with links");

    // --- TikTok's guess, in a history that began before there was one ---
    check(s.guessed == 0 && a.guess == 0, @"without a guess nothing is compared");
    NSString *older = [tmp stringByAppendingPathComponent:@"older"];
    [NSFileManager.defaultManager createDirectoryAtPath:older withIntermediateDirectories:YES attributes:nil error:nil];
    sqlite3 *db = NULL;
    sqlite3_open([older stringByAppendingPathComponent:@"journal.db"].fileSystemRepresentation, &db);
    sqlite3_exec(db, "CREATE TABLE video(id INTEGER PRIMARY KEY, item TEXT NOT NULL UNIQUE, uid TEXT, handle TEXT, name TEXT,"
        " caption TEXT, sound TEXT, tags TEXT, photo INTEGER, length INTEGER, posted INTEGER, signals INTEGER, reasons TEXT,"
        " rule TEXT, kind INTEGER, seen REAL, blocked REAL, seconds REAL NOT NULL DEFAULT 0, times INTEGER NOT NULL DEFAULT 0);"
        "INSERT INTO video(item, handle, caption, seen, seconds, times) VALUES('old1', 'ann', 'from before', 1000, 7, 1);", NULL, NULL, NULL);
    sqlite3_close(db);
    SovereignJournal *g = [[SovereignJournal alloc] initWithFolder:older fullText:YES];
    check(find(g, @"before").count == 1, @"the older history is still there");
    for (int i = 0; i < 6; i++) {
        [g write:plus(event([NSString stringWithFormat:@"p%d", i], @"ann", @"liked", nil, 0, 40), @{@"guess": @10, @"topics": @[@"Pets", @"Comedy"]})];
        [g write:plus(event([NSString stringWithFormat:@"q%d", i], @"bob", @"disliked", nil, 0, 5), @{@"guess": @20, @"topics": @[@"News", @"Comedy"]})];
    }
    [g write:plus(event(@"r", @"bob", @"rare", nil, 0, 500), @{@"guess": @1, @"topics": @[@"Rare"]})];
    [g write:plus(event(@"x", @"bob", @"on a profile", nil, 0, 500), @{@"guess": @1, @"elsewhere": @1, @"topics": @[@"News"]})];
    [g write:plus(event(@"q0", @"bob", @"disliked", nil, 0, 5), @{@"guess": @20, @"topics": @[@"News", @"Comedy"]})];   // the same video again
    SovJournalStats *v = stats(g, 0, 0);
    check(v.guessed == 13 && fabs(v.expected - (60 + 140 + 1)) < 0.01 && fabs(v.stayed - (240 + 35 + 500)) < 0.01 && v.longer == 7, [NSString stringWithFormat:@"expected and stayed add up, For You only (%ld, %.0f, %.0f, %ld)", (long)v.guessed, v.expected, v.stayed, (long)v.longer]);
    check([[[v.topics valueForKey:@"name"] componentsJoinedByString:@" "] isEqual:@"Pets Comedy News"], @"topics from most to least underrated, without the rare one");
    check(find(g, @"liked").firstObject.guess == 10, @"each video keeps its guess");
    NSDictionary *more = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:ask(^(void (^r)(id)) { [g exportJSON:r]; })] ?: NSData.data options:0 error:nil];
    check([[more[@"videos"] valueForKey:@"secondsTikTokExpected"] containsObject:@10] && [more[@"videos"][0][@"lastSeen"] hasPrefix:@"1970"], @"and the export has it, with the dates in their place");
    ask(^(void (^r)(id)) { [g close:^{ r(nil); }]; });
    g = [[SovereignJournal alloc] initWithFolder:older fullText:YES];
    check(stats(g, 0, 0).guessed == 13, @"opening it again changes nothing");
    ask(^(void (^r)(id)) { [g close:^{ r(nil); }]; });

    // --- what other modules remember ---
    [SovereignJournal remember:@"mood" type:@"TEXT" from:^id(id m) { return @[@"calm", [m valueForKey:@"itemID"]]; }];
    [SovereignJournal remember:@"score" type:@"REAL" from:nil];
    g = [[SovereignJournal alloc] initWithFolder:older fullText:YES];
    [g start];
    AWEAwemeModel *extra = video(@"555", @"with a mood");
    [g shown:extra elsewhere:NO];
    [g ended:extra];
    [g note:@{@"score": @2.5, @"nope; DROP TABLE video": @1} item:@"555"];
    NSArray *rows = ask(^(void (^r)(id)) { [g ask:@"SELECT mood, score, topics FROM video WHERE item=?" with:@[@"555"] then:r]; });
    check([rows isEqual:(@[@[@"calm\n555", @2.5, NSNull.null]])], [@"a module's own columns: " stringByAppendingString:[rows.description stringByReplacingOccurrencesOfString:@"\n" withString:@""] ?: @"nothing"]);
    check(stats(g, 0, 0).guessed == 13, @"and nothing else moved");
    ask(^(void (^r)(id)) { [g close:^{ r(nil); }]; });

    [j forget:a];
    check(find(j, @"one").count == 0 && stats(j, 0, 0).videos == 3, @"a forgotten video is gone from search and totals");
    ask(^(void (^r)(id)) { [j dropOlderThan:0 then:^{ r(nil); }]; });
    check(find(j, @"seven").count == 1, @"0 days means keep everything");
    ask(^(void (^r)(id)) { [j dropOlderThan:7 then:^{ r(nil); }]; });
    check(find(j, @"seven").count == 0 && find(j, @"").count == 3, @"old history goes, the rest stays");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });

    j = [[SovereignJournal alloc] initWithFolder:dir fullText:YES];
    check(find(j, @"").count == 3, @"it is all there after a restart");
    ask(^(void (^r)(id)) { [j eraseAll:^{ r(nil); }]; });
    check(find(j, @"").count == 0 && ask(^(void (^r)(id)) { [j firstDay:r]; }) == nil, @"erasing leaves nothing");
    [j write:event(@"z", @"zed", @"again", nil, 0, 1)];
    check(find(j, @"again").count == 1, @"and it works afterwards");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });

    [[@"this is not a database, it is a sentence that goes on for a while" stringByPaddingToLength:9000 withString:@"!" startingAtIndex:0]
        writeToFile:[dir stringByAppendingPathComponent:@"journal.db"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    j = [[SovereignJournal alloc] initWithFolder:dir fullText:YES];
    [j write:event(@"y", @"yan", @"fresh", nil, 0, 1)];
    check(find(j, @"fresh").count == 1, @"a damaged file is replaced");
    [j write:event(@"old1", @"yan", @"forgetful", nil, 7200, 9)]; [j write:event(@"new1", @"yan", @"forgetful", nil, 1800, 30)]; [j write:event(@"new2", @"yan", @"forgetful", nil, 600, 2)];
    NSNumber *(^forget)(double) = ^(double under) { return ask(^(void (^r)(id)) { [j forgetSince:[NSDate dateWithTimeIntervalSinceNow:-3600] under:under then:^(NSInteger n) { r(@(n)); }]; }); };
    check(forget(4).integerValue == 2 && find(j, @"forgetful").count == 2 && !find(j, @"fresh").count, @"the last hour, only what went by quickly");
    check(forget(0).integerValue == 1 && find(j, @"forgetful").count == 1 && [[find(j, @"forgetful").firstObject item] isEqual:@"old1"], @"the last hour, all of it; what was before stays");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });

    // --- recording, through the shared events ---
    j = [[SovereignJournal alloc] initWithFolder:[tmp stringByAppendingPathComponent:@"live"] fullText:YES];
    [j start];
    AWEAwemeModel *one = video(@"101", @"first"), *two = video(@"102", @"second"), *ad = video(@"103", @"third");
    one.title = @"Headline"; one.photoAlbum = @"photos"; one.video = [AWEVideoModel new]; one.video.duration = @12345;
    AWEAwemeTextExtraModel *tag = [AWEAwemeTextExtraModel new];
    tag.hashtagName = @"Cats";
    one.textExtras = @[tag, tag, [AWEAwemeTextExtraModel new]];
    [SovereignBus postShown:one];
    [j shown:one elsewhere:NO];
    pump(0.2);
    [SovereignBus postShown:two];
    pump(0.1);
    [j covered:two];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    pump(0.3);
    [j ended:one];           // not on screen any more: no effect
    [j resumed:two];
    pump(0.1);
    // A photo in a message opens in the same page class as a video from a profile, and
    // that page says "I appeared" with it. It must leave no trace.
    AWEAwemeModel *message = video(@"999", @"for your eyes only");
    [j covered:two];
    [j resumed:message];
    pump(0.05);
    [j ended:message];
    [j resumed:two];
    [j ended:two];
    [j resumed:two];         // over: coming back does not start it again
    ad.commerceModel.isPseudoAd = YES;
    [j shown:ad elsewhere:NO];
    [SovereignBus postShown:ad];
    [SovereignBus postBlocked:ad reason:nil where:@"on screen"];
    AWEAwemeModel *native = video(@"104", @"fourth");
    native.isAds = YES;
    [SovereignFeedFilter adsRemoved:@[one, native] kept:@[one]];
    pump(0.05);
    NSArray<SovJournalEntry *> *seen = find(j, @"");
    check([ids(seen) isEqualToString:@"102 101"], [@"seen: " stringByAppendingString:ids(seen)]);
    SovJournalEntry *first = seen.lastObject, *second = seen.firstObject;
    check(first.seconds > 0.15 && first.seconds < 0.4 && first.times == 1, [NSString stringWithFormat:@"both events together count once (%.2f s)", first.seconds]);
    check(second.seconds > 0.15 && second.seconds < 0.35, [NSString stringWithFormat:@"the clock stops while the page is covered (%.2f s)", second.seconds]);
    check([first.caption isEqual:@"Headline\nfirst"] && first.photo && [first.tags isEqual:@[@"cats"]] && [first.sound isEqual:@"original sound - Maya"] && [first.uid isEqual:@"42"], @"a photo post keeps its headline, hashtags and sound");
    blocked = ask(^(void (^r)(id)) { [j blockedOfKind:-1 before:nil then:r]; });
    check(find(j, @"eyes").count == 0, @"media from a message is never recorded");
    check([[NSSet setWithArray:[blocked valueForKey:@"item"]] isEqual:[NSSet setWithArray:@[@"103", @"104"]]], @"a skipped video and one TikTok's own remover took are both on the blocked list");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_journal"];
    [SovereignBus postShown:video(@"105", @"fifth")];
    [SovereignBus postBlocked:ad reason:nil where:@"on screen"];
    pump(0.05);
    check(find(j, @"fifth").count == 0, @"off means off, at once");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal"];
    AWEAwemeModel *card = video(@"106", @"sixth");
    card.isUserRecommendBigCard = YES;
    [SovereignBus postShown:card];
    AWEAwemeModel *promo = video(@"card_4990237444_1798383758", @"sixth and a half");
    [SovereignBus postShown:promo];
    [SovereignBus postShown:[NSObject new]];
    [j shown:nil elsewhere:NO]; [j ended:nil]; [j covered:nil];
    [j resumed:nil];
    check(find(j, @"sixth").count == 0, @"suggested accounts, cards and odd objects are ignored");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });

    // --- speed ---
    NSInteger n = NSProcessInfo.processInfo.environment[@"SOV_BIG"].integerValue ?: 20000;
    j = [[SovereignJournal alloc] initWithFolder:[tmp stringByAppendingPathComponent:@"big"] fullText:YES];
    NSArray *words = [@"the a my cat dog noodle ramen couch dance recipe morning night story time funny song tokyo train coffee garden window paint river bike snow summer market shoes guitar" componentsSeparatedByString:@" "];
    CFTimeInterval t = CACurrentMediaTime();
    srandom(7);
    for (NSInteger i = 0; i < n; i++) { @autoreleasepool {
        NSMutableArray *w = [NSMutableArray array], *g = [NSMutableArray array];
        for (int k = 0; k < 14; k++) [w addObject:words[random() % words.count]];
        for (int k = 0; k < 4; k++) [g addObject:[NSString stringWithFormat:@"tag%ld", random() % 5000]];
        NSDictionary *e = event([NSString stringWithFormat:@"73%017ld", (long)i], [NSString stringWithFormat:@"creator%ld", random() % 20000], [w componentsJoinedByString:@" "], g, (n - i) * 105.0, random() % 40);
        [j write:random() % 5 ? e : plus(e, @{@"blocked": @YES, @"signals": @(1 << random() % 6)})];
        if (i % 5000 == 0) ask(^(void (^r)(id)) { [j firstDay:r]; });
    } }
    find(j, @"");
    printf("      %ld rows written in %.1f s\n", (long)n, CACurrentMediaTime() - t);
    __block double worst = 0;
    void (^timed)(NSString *, void (^)(void)) = ^(NSString *what, void (^go)(void)) {
        CFTimeInterval s = CACurrentMediaTime();
        go();
        double ms = (CACurrentMediaTime() - s) * 1000;
        printf("      %7.1f ms  %s\n", ms, what.UTF8String);
        worst = MAX(worst, ms);
    };
    for (NSString *q in @[@"", @"t", @"the", @"noodle tok", @"@creator123", @"#tag77", @"couch dance zzz", @"\U0001F602"]) timed([NSString stringWithFormat:@"search \"%@\"", q], ^{ find(j, q); });
    timed(@"one week", ^{ stats(j, 6, 0); });
    timed(@"eight weeks", ^{ stats(j, 55, 0); });
    timed(@"a year", ^{ stats(j, 364, 0); });
    timed(@"blocked list", ^{ ask(^(void (^r)(id)) { [j blockedOfKind:SovKindShop before:nil then:r]; }); });
    printf("      %.0f MB on disk\n", [[NSFileManager.defaultManager attributesOfItemAtPath:[tmp stringByAppendingPathComponent:@"big/journal.db"] error:nil] fileSize] / 1e6);
    timed(@"dropping all but 30 days", ^{ ask(^(void (^r)(id)) { [j dropOlderThan:30 then:^{ r(nil); }]; }); });
    if (n <= 20000) check(worst < 400, @"nothing took more than 400 ms");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });

    [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
