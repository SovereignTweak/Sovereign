// Rules by topic and by time of day, against stand-ins with TikTok's real property
// names (48.3.0: AWEVideoModel interestSelectionTags, an NSArray of NSString).
//   tests/run.sh topics
#import "../src/SovereignCore.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignTopics.h"
#import <objc/runtime.h>
#import <stdatomic.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID; @property NSInteger followStatus;)
MODEL(AWEAwemeTextExtraModel, @property NSString *hashtagName;)
MODEL(AWEVideoModel, @property NSArray *interestSelectionTags; @property NSNumber *duration;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEUserModel *author; @property AWEVideoModel *video;
      @property NSArray *textExtras; @property BOOL isAds;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void is(id got, id want, NSString *what) {
    BOOL ok = got == want || [got isEqual:want];
    check(ok, ok ? what : [NSString stringWithFormat:@"%@: got %@, wanted %@", what, got, want]);
}

static SovereignRules *R;
static void set(NSString *key, id value) { [NSUserDefaults.standardUserDefaults setObject:value forKey:key]; }
static void settle(void) { [R flush]; [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]]; }
static void only(NSArray *rules) { [R remove:R.rules saying:nil]; [R add:rules saying:nil]; }

// What time it is, for everything in the rules.
static double hands;
static double clockNow(void) { return hands; }
static double at(NSInteger y, NSInteger mo, NSInteger d, NSInteger h, NSInteger mi) {
    NSDateComponents *c = [NSDateComponents new];
    c.year = y; c.month = mo; c.day = d; c.hour = h; c.minute = mi;
    return [NSCalendar.currentCalendar dateFromComponents:c].timeIntervalSince1970;
}
static void zone(NSString *name) {
    setenv("TZ", name.UTF8String, 1);
    tzset();
    NSTimeZone.defaultTimeZone = [NSTimeZone timeZoneWithName:name];
}

static AWEAwemeModel *video(NSString *topics) {   // "Comedy|Funny", or nil
    static atomic_long n = 7000000000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(++n).stringValue;
    m.author = [AWEUserModel new];
    m.author.customID = @"someone";
    m.video = [AWEVideoModel new];
    m.video.interestSelectionTags = topics ? [topics componentsSeparatedByString:@"|"] : nil;
    return m;
}
// A page from letters: C Comedy, N Current Affairs, F Funny and Comedy, "." no topic, m muted by a word, a an ad.
static NSArray<AWEAwemeModel *> *page(NSString *letters) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < letters.length; i++) {
        unichar c = [letters characterAtIndex:i];
        AWEAwemeModel *m = video(c == 'C' || c == 'm' ? @"Comedy" : c == 'N' ? @"Current Affairs" : c == 'F' ? @"Funny|Comedy" : nil);
        m.descriptionString = [NSString stringWithFormat:@"%C", c];
        if (c == 'm') m.descriptionString = @"m giveaway";
        m.isAds = c == 'a';
        [out addObject:m];
    }
    return out;
}
static NSString *letters(NSArray<AWEAwemeModel *> *list) {
    NSMutableString *s = [NSMutableString string];
    for (AWEAwemeModel *m in list) [s appendString:[m.descriptionString substringToIndex:1]];
    return s;
}
static NSArray *more(NSArray *list) { return [SovereignFeedFilter filter:list where:@"For You load more"]; }
static NSString *through(NSString *in) { return letters(more(page(in))); }
// What the tweak does when a video fills the screen. YES if it plays.
static NSString *skippedFor;
static BOOL plays(AWEAwemeModel *m) {
    [SovereignBus postShown:m forYou:YES];
    SovereignReason *why = [SovereignFeedFilter ruleBlocking:m];
    skippedFor = why.text;
    if (why) [SovereignBus postBlocked:m reason:why where:@"on screen"];
    return !why;
}
static NSString *watch(NSArray *list) {
    NSMutableString *s = [NSMutableString string];
    for (AWEAwemeModel *m in list) if (plays(m)) [s appendString:letters(@[m])];
    return s;
}
// Forgets the feed, as after opening TikTok.
static void restart(void) { [R setValue:[SovSpacing new] forKey:@"spacing"]; }
static SovRule *less(NSString *topic, NSInteger every) { SovRule *r = [SovRule topic:topic]; r.every = every; return r; }
static SovRule *between(SovRule *r, NSInteger from, NSInteger to, NSInteger days) { r.timed = YES; r.starts = from; r.ends = to; r.days = days; return r; }
static NSString *why(AWEAwemeModel *m) { return [R hitForModel:m].text; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignRules registerDefaults];
    set(@"sov_ads", @YES);
    zone(@"America/New_York");
    SovRulesClock = clockNow;
    hands = at(2026, 12, 28, 12, 0);   // a Monday, noon
    R = SovereignRules.shared;
    [R start];
    settle();
    only(@[]);

    printf("\n-- names\n");
    is([SovRule topic:@" Science & Education "].value, @"science and education", @"one spelling for comparing");
    is([SovRule topic:@"science and  Education"].key, [SovRule topic:@"Science & Education"].key, @"typed another way it is the same topic");
    is([SovRule topic:@"Science & Education"].label, @"Science & Education", @"shown as TikTok writes it");
    is(sovTopicKey(@"Comédie"), @"comedie", @"accents do not matter");
    is(sovTopicKey(@"お笑い"), @"お笑い", @"Japanese stays");
    check(![SovRule topic:@"  "] && ![SovRule topic:nil] && ![SovRule topic:@""], @"nothing is no topic");
    AWEAwemeModel *odd = video(nil);
    odd.video.interestSelectionTags = (id)@"Comedy";
    check(!sovTopicKeys(odd).count && !sovTopicKeys(nil).count, @"a list that is no list is no topic");
    odd = video(nil); odd.video.interestSelectionTags = (id)@[@7, @"", @"<b>Comedy</b>", NSNull.null];
    is(sovTopicKeys(odd), @[@"comedy"], @"odd things in the list are left alone");

    printf("\n-- muting a topic\n");
    only(@[[SovRule topic:@"Current Affairs"]]);
    is(why(video(@"Comedy|Current Affairs")), @"You muted the topic Current Affairs", @"one of its topics is enough");
    check(!why(video(@"Comedy")) && !why(video(@"Current")) && !why(video(@"Affairs")), @"the whole name has to match");
    AWEAwemeModel *m = video(nil); m.descriptionString = @"current affairs #currentaffairs";
    check(!why(m), @"a video with no topic is never dropped by a topic rule");
    m = video(nil); m.video = nil;
    check(!why(m) && !why([AWEAwemeModel new]), @"nor one with nothing at all");
    m = video(@"Current Affairs"); m.author.followStatus = 1;
    check(!why(m), @"people you follow are kept");
    set(@"sov_rulesKeepFollowed", @NO);
    m = video(@"Current Affairs"); m.author.followStatus = 1;
    check(why(m) != nil, @"unless that is off");
    set(@"sov_rulesKeepFollowed", @YES);
    is(through(@"C.N.CN"), @"C..C", @"gone from a page");
    SovRule *t = [SovRule topic:@"Current Affairs"];
    t.expires = hands + 3 * 86400;
    only(@[t]);
    is(why(video(@"Current Affairs")), @"You muted the topic Current Affairs until Thursday", @"for some days");
    hands += 4 * 86400;
    check(!why(video(@"Current Affairs")), @"and it stops by itself");
    hands -= 4 * 86400;

    printf("\n-- less of a topic\n");
    only(@[less(@"Comedy", 2)]); restart();
    is(through(@"CCC.CC.C"), @"C.C.C", @"never two in a row");
    is(through(@"CC"), @"C", @"a page of nothing else still gives one");
    is(through(@".CC"), @".C", @"and the next page goes on from there");
    only(@[less(@"Comedy", 5)]); restart();
    is(through(@"CCCCCCCCC"), @"C", @"a whole page of one topic is not an empty page");
    is(through(@"C....C.C."), @"....C..", @"at most 1 in 5: four others in between, across pages");
    is(through(@"..C.."), @"..C..", @"counted from the last one let through");
    only(@[less(@"Comedy", 5)]); restart();
    NSString *left = through(@"C.C...C...C....C");
    NSUInteger last = NSNotFound; BOOL spaced = YES;
    for (NSUInteger i = 0; i < left.length; i++) if ([left characterAtIndex:i] == 'C') { spaced = spaced && (last == NSNotFound || i - last >= 5); last = i; }
    check(spaced && [left componentsSeparatedByString:@"C"].count > 2, [@"no five in a row have two: " stringByAppendingString:left]);
    restart();
    AWEAwemeModel *friend = video(@"Comedy"); friend.author.followStatus = 2; friend.descriptionString = @"f";
    NSArray *with = [[page(@"C") arrayByAddingObject:friend] arrayByAddingObjectsFromArray:page(@"..C...")];
    is(letters(more(with)), @"Cf.....", @"someone you follow is kept, and counts as one");
    restart();
    AWEAwemeModel *card = video(@"Comedy"); card.itemID = @"card_4990237444_1798383758"; card.descriptionString = @"k";
    is(letters(more([[page(@"C") arrayByAddingObject:card] arrayByAddingObjectsFromArray:page(@".")])), @"Ck.", @"a card is not a video");
    __block NSDictionary *said = nil;
    id watcher = [NSNotificationCenter.defaultCenter addObserverForName:SovVideoBlockedNotification object:nil queue:nil usingBlock:^(NSNotification *n) { said = n.userInfo; }];
    restart(); through(@"CC.");
    is(said[@"rule"], @"Less Comedy: at most 1 in 5", @"the reason, in words");
    is(said[@"source"], R.rules.firstObject.ruleID, @"and whose it is");
    settle();
    check([R blockedBy:R.rules.firstObject.ruleID] > 0, @"it counts for that rule");

    printf("\n-- several rules at once\n");
    only(@[less(@"Comedy", 2), less(@"Current Affairs", 5), [SovRule ruleFromText:@"giveaway"]]); restart();
    is(through(@"CmCNNaC.N"), @"CNC.", @"ads and muted words go first, then the order is looked at");
    restart();
    is(through(@"CmmC.C"), @"C.C", @"what never reached the feed does not separate anything");
    restart();
    is(through(@"mamC"), @"C", @"the last one standing");
    is(through(@"mamC"), @"C", @"stays, even right after another");
    is(through(@"aamm"), @"m", @"a page with nothing left keeps one that was muted, not an ad");
    is(through(@"maaa"), @"m", @"wherever it is");
    is(through(@"aaaa"), @"a", @"or an ad if there is only that");
    only(@[[SovRule topic:@"Comedy"], [SovRule topic:@"Current Affairs"], less(@"Funny", 2), [SovRule ruleFromText:@"giveaway"]]); restart();
    BOOL empty = NO;
    for (int i = 0; i < 400; i++) {
        NSMutableString *s = [NSMutableString string];
        for (int k = 0; k < 1 + i % 9; k++) [s appendFormat:@"%c", "CNFma."[(i * 7 + k * (i % 5 + 1)) % 6]];
        empty = empty || !through(s).length;
    }
    check(!empty, @"400 pages of every mix, never an empty one");
    check([SovereignFeedFilter filter:@[] where:@"For You load more"].count == 0, @"an empty page stays as it is");
    // Rules of other modules about order go through the same door.
    __block BOOL greedy = NO;
    [SovereignFeedFilter addPageRule:^NSDictionary *(NSArray *p, NSString *w) {
        if (!greedy) return nil;
        NSMutableDictionary *all = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; i < p.count; i++) all[@(i)] = [SovereignReason text:@"x" source:@"y"];
        return all;
    }];
    greedy = YES;
    only(@[]);
    is(through(@"C.N"), @"C.N", @"a rule that wants the whole page gets none of it");
    greedy = NO;

    printf("\n-- on screen\n");
    only(@[less(@"Comedy", 5)]); restart();
    AWEAwemeModel *cached = page(@"C")[0];
    check(plays(cached), @"the first video, from TikTok's cache, plays");
    NSArray *first = more(page(@"C.C...C"));
    is(letters(first), @"....C", @"and the first page knows about it");
    is(watch(first), @"....C", @"what was let into the feed plays");
    check(plays(first.lastObject) && plays(cached), @"so does one you go back to");
    NSArray *forced = more(page(@"CC"));
    is(watch(forced), @"C", @"one that was let through because there was nothing else is not skipped after all");
    m = page(@"C")[0];
    [SovereignBus postShown:m forYou:NO];
    check(![R hitForModel:m], @"a video you opened yourself plays");

    printf("\n-- changed while scrolling\n");
    only(@[]); restart();
    NSArray *loaded = more(page(@"C.CCC.CN.C"));
    is(letters(loaded), @"C.CCC.CN.C", @"no rules yet: everything is loaded");
    is(watch([loaded subarrayWithRange:NSMakeRange(0, 2)]), @"C.", @"two are watched");
    [R add:@[less(@"Comedy", 5)] saying:@"Less Comedy"];
    check(!plays(loaded[2]) && [skippedFor isEqual:@"Less Comedy: at most 1 in 5"], @"a new rule counts from the next video");
    check(!plays(loaded[3]) && !plays(loaded[4]), @"and the one after");
    is(watch([loaded subarrayWithRange:NSMakeRange(5, 5)]), @".N.C", @"until four others have played");
    check(plays(loaded[2]), @"one it skipped plays if you go back to it");
    only(@[]); restart();
    loaded = more(page(@"CCCCCCCCC."));
    plays(loaded[0]);
    [R add:@[less(@"Comedy", 20)] saying:nil];
    NSMutableString *run = [NSMutableString string];
    for (AWEAwemeModel *v in loaded) if (v != loaded[0]) [run appendString:plays(v) ? @"C" : @"-"];
    is(run, @"---C---CC", @"never more than three skips in a row: then one plays");
    // Watching one, then asking for less of it, must not cut it off.
    only(@[]); restart();
    loaded = more(page(@"C.C"));
    check(plays(loaded[0]), @"playing");
    [R add:@[less(@"Comedy", 5)] saying:nil];
    check(![R hitForModel:loaded[0]], @"asking for less of what is playing lets it play on");
    [R replace:R.rules.firstObject with:[SovRule topic:@"Comedy"]];
    check([R hitForModel:loaded[0]] != nil, @"muting it moves on");
    // Another rule changing does not reopen what was settled.
    only(@[less(@"Comedy", 3)]); restart();
    forced = more(page(@"CC"));
    [R add:@[[SovRule ruleFromText:@"#other"]] saying:nil];
    is(watch(forced), @"C", @"adding some other rule changes nothing here");
    // Skipped for another reason: does not count as one.
    only(@[less(@"Comedy", 3)]); restart();
    loaded = more(page(@"C..C"));
    [R add:@[[SovRule ruleFromText:@"giveaway"]] saying:nil];
    ((AWEAwemeModel *)loaded[0]).descriptionString = @"m giveaway";
    objc_removeAssociatedObjects(loaded[0]);
    check(!plays(loaded[0]), @"skipped on screen by a word");
    [R add:@[less(@"Comedy", 4)] saying:nil];
    is(watch([loaded subarrayWithRange:NSMakeRange(1, 3)]), @"..C", @"so the next comedy is the first");
    // Pull to refresh.
    only(@[less(@"Comedy", 3)]); restart();
    loaded = more(page(@"..C.."));
    is(watch([loaded subarrayWithRange:NSMakeRange(0, 2)]), @"..", @"the comedy ahead was never reached");
    is(letters([SovereignFeedFilter filter:page(@"C.") where:@"For You refresh"]), @"C.", @"so after a refresh it does not count");
    AWEAwemeModel *playing = page(@"C")[0];
    plays(playing);
    is(letters([SovereignFeedFilter filter:@[playing, page(@"C")[0], page(@".")[0]] where:@"For You refresh"]), @"C.", @"the one that is playing is never taken out of a new list");

    printf("\n-- hours\n");
    hands = at(2026, 12, 28, 21, 59);
    only(@[between([SovRule topic:@"Current Affairs"], 1320, 420, 127), between([SovRule ruleFromText:@"#grwm"], 540, 1020, 0x3e), [SovRule topic:@"Pets"]]);
    m = video(@"Current Affairs");
    check(!why(m), @"21:59: not yet");
    hands += 60;
    check(why(m) != nil, @"22:00: the same video, already loaded, is skipped when it comes up");
    check([why(m) hasPrefix:@"You muted the topic Current Affairs from "] && [why(m) containsString:@" to "], why(m));
    hands = at(2026, 12, 29, 0, 0);  check(why(video(@"Current Affairs")) != nil, @"midnight: still on");
    hands = at(2026, 12, 29, 6, 59); check(why(m) != nil, @"06:59: still on");
    hands = at(2026, 12, 29, 7, 0);  check(!why(m), @"07:00: over");
    check(why(video(@"Pets")) != nil, @"a rule without hours holds at any time");
    AWEAwemeModel *tagged = video(nil); tagged.descriptionString = @"morning #grwm";
    hands = at(2026, 12, 29, 9, 0);  check(why(tagged) != nil, @"hours work on any kind of rule: a hashtag on Tuesday at 09:00");
    hands = at(2026, 12, 27, 9, 0);  check(!why(tagged), @"but not on a Sunday");
    hands = at(2026, 12, 29, 17, 0); check(!why(tagged), @"and not at 17:00");
    // Friday and Saturday nights.
    only(@[between([SovRule topic:@"Comedy"], 1380, 120, 1 << 5 | 1 << 6)]);
    for (NSArray *row in @[@[@1, @23, @NO, @"Friday 1 January 23:00"], @[@2, @1, @YES, @"Saturday 01:00 belongs to Friday"], @[@2, @23, @YES, @"Saturday 23:00"],
                           @[@3, @1, @YES, @"Sunday 01:00 belongs to Saturday"], @[@3, @23, @NO, @"Sunday 23:00"], @[@4, @1, @NO, @"Monday 01:00"], @[@1, @1, @NO, @"Friday 01:00 belongs to Thursday"]]) {
        hands = at(2027, 1, [row[0] intValue], [row[1] intValue], 30);
        BOOL want = [row[2] boolValue] || [row[3] hasPrefix:@"Friday 1 J"];
        check((why(video(@"Comedy")) != nil) == want, [NSString stringWithFormat:@"%@: %@", row[3], want ? @"on" : @"off"]);
    }
    // Quiet hours and own hours at once can only come from a file; then both have to hold.
    SovRule *both = between([SovRule topic:@"Comedy"], 1320, 420, 127); both.quietOnly = YES;
    only(@[both]);
    hands = at(2026, 12, 28, 23, 0);
    check(!why(video(@"Comedy")), @"both hours are needed");
    set(@"sov_rulesQuiet", @YES);
    is([why(video(@"Comedy")) substringToIndex:44], @"Quiet hours: you muted the topic Comedy from", @"when a rule has both");
    set(@"sov_rulesQuiet", @NO);

    printf("\n-- the days clocks change\n");
    // New York, 1 November 2026: 02:00 goes back to 01:00. 14 March 2027: 02:00 becomes 03:00.
    only(@[between([SovRule topic:@"Comedy"], 1320, 90, 127)]);   // 22:00 to 01:30
    double night = at(2026, 11, 1, 0, 0);
    NSString *(^line)(double, int) = ^(double from, int half) {
        NSMutableString *s = [NSMutableString string];
        for (int i = 0; i < half; i++) { hands = from + i * 1800; [s appendString:why(video(@"Comedy")) ? @"x" : @"-"]; }
        return s;
    };
    is(line(night, 8), @"xxx-x---", @"autumn: 01:00 comes twice, and the clock on the wall decides each time");
    only(@[between([SovRule topic:@"Comedy"], 1320, 420, 127)]);
    is(line(at(2026, 10, 31, 21, 30), 22), [NSString stringWithFormat:@"-%@-", [@"" stringByPaddingToLength:20 withString:@"x" startingAtIndex:0]], @"22:00 to 07:00 lasts ten hours that night");
    is(line(at(2027, 3, 13, 21, 30), 18), [NSString stringWithFormat:@"-%@-", [@"" stringByPaddingToLength:16 withString:@"x" startingAtIndex:0]], @"and eight in spring");
    only(@[between([SovRule topic:@"Comedy"], 120, 180, 127)]);
    is(line(at(2027, 3, 14, 1, 0), 6), @"------", @"02:00 to 03:00 does not exist on that day");
    only(@[between([SovRule topic:@"Comedy"], 150, 240, 127)]);
    is(line(at(2027, 3, 14, 1, 0), 6), @"--xx--", @"02:30 to 04:00 starts at 03:00");
    hands = at(2026, 12, 28, 23, 0);
    only(@[between([SovRule topic:@"Comedy"], 1320, 420, 127)]);
    check(why(video(@"Comedy")) != nil, @"23:00 in New York");
    zone(@"America/Los_Angeles");
    check(!why(video(@"Comedy")), @"land in Los Angeles and it is 20:00");
    zone(@"America/New_York");

    printf("\n-- less, at some hours, while scrolling\n");
    hands = at(2026, 12, 28, 21, 58);
    only(@[between(less(@"Comedy", 5), 1320, 420, 127)]); restart();
    loaded = more(page(@"CCCC..CC"));
    is(letters(loaded), @"CCCC..CC", @"before 22:00 nothing is limited");
    is(watch([loaded subarrayWithRange:NSMakeRange(0, 2)]), @"CC", @"two are watched");
    hands += 180;
    is(watch([loaded subarrayWithRange:NSMakeRange(2, 6)]), @"..", @"22:01: the ones already loaded are held to it");
    check([skippedFor hasPrefix:@"Less Comedy: at most 1 in 5, 10:00"], skippedFor);
    check([[R valueForKey:@"limits"] count] == 1, @"in force");
    is(through(@"C.C"), @".", @"and the next page too");
    hands = at(2026, 12, 29, 7, 0);
    is(through(@"CCC"), @"CCC", @"07:00: back to normal");
    set(@"sov_rulesPausedUntil", @(hands + 60));
    [R add:@[less(@"Comedy", 2)] saying:nil];
    is(through(@"CCC"), @"CCC", @"paused rules limit nothing");
    set(@"sov_rulesPausedUntil", @0);
    is(through(@".CC"), @".C", @"and work again after");
    set(@"sov_rules", @NO);
    is(through(@"CCC"), @"CCC", @"off is off");
    check(watch(page(@"CC")).length == 2, @"on screen as well");
    set(@"sov_rules", @YES);

    printf("\n-- words for hours\n");
    is(sovRuleHours([SovRule topic:@"Comedy"]), nil, @"none");
    NSString *hours = sovRuleHours(between([SovRule topic:@"x1"], 1320, 420, 127));
    check([hours containsString:@" to "] && [hours containsString:@"7"], hours);
    check([sovRuleHours(between([SovRule topic:@"x1"], 1320, 420, 0x3e)) hasSuffix:@", weekdays"] && [sovRuleHours(between([SovRule topic:@"x1"], 0, 0, 0x41)) isEqual:@"all day, weekends"], @"weekdays, weekends, all day");
    is(sovRuleHours(between([SovRule topic:@"x1"], 60, 60, 1 << 2 | 1 << 5)), @"all day, Tue Fri", @"or by name");

    printf("\n-- saved, exported, imported, undone\n");
    SovRule *news = between([SovRule topic:@"Current Affairs"], 1320, 420, 0x3e), *few = less(@"Comedy", 5), *word = between([SovRule ruleFromText:@"giveaway"], 60, 120, 127);
    only(@[news, few, word, [SovRule topic:@"Pets"]]);
    settle();
    NSString *path = [R valueForKey:@"path"];
    SovereignRules *again = [SovereignRules new];
    [again performSelector:@selector(load)];
    is([[again.rules valueForKey:@"json"] description], [[R.rules valueForKey:@"json"] description], @"on disk and back the same");
    SovRule *back = again.rules[0];
    check(back.timed && back.starts == 1320 && back.ends == 420 && back.days == 0x3e && again.rules[1].every == 5 && again.rules[3].every == 0 && !again.rules[3].timed, @"every part of it");
    NSData *file = [R exportData];
    NSString *problem = nil;
    check([R readImport:file error:&problem].known == 4, @"your own file adds nothing");
    only(@[]);
    SovRulesImport *im = [R readImport:file error:&problem];
    check(im.fresh.count == 4 && !im.unreadable, @"on another phone it adds all four");
    [R add:im.fresh saying:@"Imported 4 new rules"];
    hands = at(2026, 12, 28, 23, 0); restart();
    is(through(@"NCC.N"), @"C.", @"and they work there");
    [R undo];
    check(!R.rules.count, @"undo takes them back");
    only(@[few]);
    while (R.undoTitle) [R undo];
    [R remove:@[R.rules.firstObject] saying:@"Deleted Comedy"];
    [R undo];
    check(R.rules.firstObject.every == 5, @"undo brings back how much, too");
    [R add:@[[SovRule topic:@"COMEDY"]] saying:@"Muted COMEDY"];
    check(R.rules.count == 1 && !R.rules.firstObject.every, @"one topic has one rule");
    [R undo];
    check(R.rules.count == 1 && R.rules.firstObject.every == 5, @"and undo gives the old one back");

    // A file from before there were topics or hours, as it was written then.
    NSString *old = @"{\"format\":\"sovereign-rules\",\"version\":1,\"hiddenInAll\":7,\"hidden\":{\"A\":[7,1798000000]},\"rules\":["
        "{\"id\":\"A\",\"kind\":\"hashtag\",\"value\":\"fitcheck\",\"label\":\"#FitCheck\",\"added\":1798000000,\"until\":0},"
        "{\"id\":\"B\",\"kind\":\"word\",\"value\":\"politics\",\"label\":\"politics\",\"added\":1798000000,\"until\":0,\"quietHoursOnly\":true},"
        "{\"id\":\"C\",\"kind\":\"creator\",\"value\":\"noodle.nook\",\"label\":\"@noodle.nook\",\"userID\":\"11\",\"added\":1798000000,\"until\":0},"
        "{\"id\":\"D\",\"kind\":\"similar\",\"value\":\"7412\",\"label\":\"x\",\"terms\":{\"ramen\":2,\"noodles\":2,\"hack\":1},\"added\":1798000000,\"until\":0}]}";
    [NSThread sleepForTimeInterval:0.5];             // the last save of the rules above may still be on its way to the same file
    [old writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    again = [SovereignRules new];
    [again performSelector:@selector(load)];
    BOOL plain = again.rules.count == 4;
    for (SovRule *r in again.rules) plain = plain && !r.timed && !r.every;
    check(plain && again.rules[1].quietOnly && [again blockedBy:@"A"] == 7, @"older saved rules load, without hours or limits");
    AWEAwemeModel *fit = video(@"Comedy"); fit.descriptionString = @"#fitcheck";
    check([again hitForModel:fit] != nil, @"and still work");
    NSMutableArray *kinds = [NSMutableArray array];
    for (SovRule *r in again.rules) if (r.json[@"hours"] || r.json[@"atMostOneIn"]) [kinds addObject:r.label];
    check(!kinds.count, @"and are written as before");

    NSString *(^one)(NSString *) = ^(NSString *extra) { return [NSString stringWithFormat:@"{\"kind\":\"topic\",\"value\":\"Pets\"%@}", extra]; };
    NSArray *bad = @[@",\"atMostOneIn\":1", @",\"atMostOneIn\":\"5\"", @",\"atMostOneIn\":2.5", @",\"atMostOneIn\":-3", @",\"atMostOneIn\":null", @",\"hours\":7", @",\"hours\":{}",
        @",\"hours\":{\"from\":1440,\"to\":0,\"days\":1}", @",\"hours\":{\"from\":0,\"to\":10,\"days\":128}", @",\"hours\":{\"from\":\"22\",\"to\":10,\"days\":1}"];
    BOOL strict = YES;
    for (NSString *b in bad) {
        id j = [NSJSONSerialization JSONObjectWithData:[one(b) dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if (!j || [SovRule ruleFromJSON:j]) { strict = NO; printf("      accepted %s\n", b.UTF8String); }
    }
    check(strict, @"a limit or hours that make no sense never turn into a plain mute");
    check([SovRule ruleFromJSON:@{@"kind": @"topic", @"value": @"Pets"}] && ![SovRule ruleFromJSON:@{@"kind": @"topic", @"value": @" "}], @"a plain one is fine, an empty one is not");
    is([SovRule ruleFromJSON:@{@"kind": @"topic", @"value": @"Science & Education"}].value, @"science and education", @"written by hand");

    printf("\n-- offered for a video\n");
    only(@[]);
    m = video(@"Science & Education|Learning"); m.descriptionString = @"why the sky is blue #science";
    NSMutableArray *offered = [NSMutableArray array];
    for (SovRule *r in [SovereignRules suggestionsForModel:m]) if (r.kind == SovRuleTopic) [offered addObject:r.label];
    is(offered, (@[@"Science & Education", @"Learning"]), @"its topics");
    check(![[[SovereignRules suggestionsForModel:video(nil)] valueForKey:@"kind"] containsObject:@(SovRuleTopic)], @"none when it has none");
    NSArray *(^items)(UIMenu *) = ^(UIMenu *menu) { NSMutableArray *a = [NSMutableArray array]; for (UIMenu *g in menu.children) [a addObjectsFromArray:g.children]; return a; };
    void (^press)(NSString *, SovRule *, SovRuleSpan) = ^(NSString *title, SovRule *topic, SovRuleSpan span) {
        for (UIAction *a in items(sovTopicMenu(topic, span, nil))) if ([a.title hasPrefix:title]) { [a performWithSender:nil target:nil]; return; }
        check(NO, [@"not in the menu: " stringByAppendingString:title]);
    };
    NSString *(^ticked)(SovRule *) = ^(SovRule *topic) {
        NSMutableArray *on = [NSMutableArray array];
        for (UIAction *a in items(sovTopicMenu(topic, SovRuleWeek, nil))) if (a.state == UIMenuElementStateOn) [on addObject:a.title];
        return [on componentsJoinedByString:@"+"];
    };
    SovRule *pets = [SovRule topic:@"Pets"];
    is(ticked(pets), @"The usual amount", @"the menu starts at as usual");
    press(@"At most 1 in 5", pets, SovRuleWeek);
    SovRule *now = [R ruleLike:pets];
    check(now.every == 5 && fabs(now.expires - now.created - 7 * 86400) < 1, @"less, for as long as the sheet says");
    is(ticked(pets), @"At most 1 in 5", @"and says so");
    is(R.undoTitle, @"Less Pets", @"undo knows it");
    press(@"Mute from", pets, SovRuleDay);
    SovRule *then = [R ruleLike:pets];
    check(then.timed && then.starts == 1320 && then.ends == 420 && !then.every && [then.ruleID isEqual:now.ruleID] && then.expires == now.expires, @"at night only: the same rule, its count and its end go on");
    check([ticked(pets) hasPrefix:@"Mute from "], ticked(pets));
    press(@"Never two", pets, SovRuleDay);
    check([R ruleLike:pets].every == 2 && ![R ruleLike:pets].timed, @"those hours were for muting");
    press(@"Mute", pets, SovRuleDay);
    is(ticked(pets), @"Mute", @"mute is mute");
    press(@"The usual amount", pets, SovRuleDay);
    check(![R ruleLike:pets] && [R.undoTitle isEqual:@"Pets as usual"], @"and back to as usual");

    printf("\n-- what this phone has seen\n");
    SovTopicsSeen *seen = [SovTopicsSeen from:@[@[NSNull.null, @30], @[@"Comedy", @25], @[@"Comedy\nFunny", @20], @[@"Funny\nMemes\nFunny", @10], @[@"Current Affairs", @10], @[@"COMEDY", @5]]];
    is([[seen.topics valueForKey:@"name"] componentsJoinedByString:@" "], @"Comedy Funny Current Affairs Memes", @"most seen first");
    is([[seen.topics valueForKey:@"videos"] componentsJoinedByString:@" "], @"50 30 10 10", @"each video once per topic, any spelling");
    check(seen.videos == 100 && seen.tagged == 70, @"videos with and without");
    check(fabs([seen share:[NSSet setWithArray:@[@"comedy", @"funny"]]] - 0.6) < 1e-9 && ![seen share:NSSet.set], @"two topics on one video are not counted twice");
    // And from the real journal, through its own way of writing.
    set(@"sov_journal", @YES);
    SovereignJournal *J = [SovereignJournal shared];
    [J start];
    for (NSString *s in @[@"C", @"C", @"N", @"F", @"."]) [SovereignBus postShown:page(s)[0] forYou:YES];
    only(@[[SovRule topic:@"Current Affairs"]]);
    hands = NSDate.date.timeIntervalSince1970;
    more(page(@".N"));
    AWEAwemeModel *lastOne = page(@".")[0];
    [SovereignBus postShown:lastOne forYou:YES];
    __block SovTopicsSeen *real = nil;
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:20];
    [SovTopicsSeen load:^(SovTopicsSeen *s) { real = s; }];
    while (!real && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    NSMutableDictionary *got = [NSMutableDictionary dictionary];
    for (SovTopicCount *c in real.topics) got[c.name] = @(c.videos);
    is(got, (@{@"Comedy": @3, @"Current Affairs": @2, @"Funny": @1}), @"from the journal: watched and blocked ones");

    printf("\n-- quick, and from many threads\n");
    NSMutableArray *rules = [NSMutableArray array];
    for (int i = 0; i < 40; i++) [rules addObject:less([NSString stringWithFormat:@"Topic %d", i], 2 + i % 19)];
    [rules addObject:[SovRule topic:@"Comedy"]];
    only(rules); restart();
    NSMutableArray *pages = [NSMutableArray array];
    for (int i = 0; i < 200; i++) {
        NSMutableArray *p = [NSMutableArray array];
        for (int k = 0; k < 9; k++) [p addObject:video([NSString stringWithFormat:@"Topic %d|Topic %d|Other %d", (i + k * 3) % 40, (i * 5 + k) % 40, k])];
        [pages addObject:p];
    }
    double t0 = NSProcessInfo.processInfo.systemUptime;
    for (NSArray *p in pages) for (id v in p) [R hitForModel:v];
    double t1 = NSProcessInfo.processInfo.systemUptime;
    NSUInteger kept = 0;
    for (NSArray *p in pages) kept += p.count - [[R performSelector:@selector(tooManyIn:where:) withObject:p withObject:@"For You load more"] count];
    double each = (NSProcessInfo.processInfo.systemUptime - t0) / pages.count * 1e6;
    printf("      %.0f us a page of nine, %.0f of it for the order; 41 topic rules, %lu of 1800 kept\n", each, (NSProcessInfo.processInfo.systemUptime - t1) / pages.count * 1e6, (unsigned long)kept);
    check(each < 20000, @"it stays quick");   // generous: the machine is shared
    static atomic_int blank;
    dispatch_apply(8, dispatch_get_global_queue(0, 0), ^(size_t w) {
        for (int i = 0; i < 100; i++) @autoreleasepool {
            NSArray *p = [SovereignFeedFilter filter:page(i % 2 ? @"CNC.FC" : @"CCC") where:i % 5 ? @"For You load more" : @"For You refresh"];
            if (!p.count) blank++;
            if (w == 0 && i % 10 == 0) dispatch_async(dispatch_get_main_queue(), ^{ plays(p.firstObject); });
        }
    });
    settle();
    check(!blank, @"pages from eight threads at once, none empty");

    only(@[]);
    [NSNotificationCenter.defaultCenter removeObserver:watcher];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
