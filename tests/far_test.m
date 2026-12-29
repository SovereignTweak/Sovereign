// How far you scrolled: the length of a page, the numbers of the real things, that no comparison is off by more than
// 2 %, what the history says, and when the feed says a line. tests/run.sh far
#import "../src/SovereignFar.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"
#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeModel, @property NSString *itemID;)
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void in(NSString *place) { NSLocale *l = [NSLocale localeWithLocaleIdentifier:place]; SovFarLocale = ^{ return l; }; }
static BOOL near(double a, double b, double by) { return fabs(a / b - 1) <= by; }

// On the ellipsoid (Vincenty 1975), which is what a map would say.
static double between(CGPoint from, CGPoint to) {
    double a = 6378137, f = 1 / 298.257223563, b = a * (1 - f), rad = M_PI / 180, L = (to.x - from.x) * rad, U1 = atan((1 - f) * tan(from.y * rad)), U2 = atan((1 - f) * tan(to.y * rad)), l = L, before, ss, cs, s, ca2, cm;
    int left = 200;
    do {
        ss = hypot(cos(U2) * sin(l), cos(U1) * sin(U2) - sin(U1) * cos(U2) * cos(l));
        cs = sin(U1) * sin(U2) + cos(U1) * cos(U2) * cos(l); s = atan2(ss, cs);
        double sa = cos(U1) * cos(U2) * sin(l) / ss; ca2 = 1 - sa * sa; cm = cs - 2 * sin(U1) * sin(U2) / ca2;
        double C = f / 16 * ca2 * (4 + f * (4 - 3 * ca2)); before = l;
        l = L + (1 - C) * f * sa * (s + C * ss * (cm + C * cs * (2 * cm * cm - 1)));
    } while (fabs(l - before) > 1e-12 && --left);
    double u2 = ca2 * (a * a - b * b) / (b * b), A = 1 + u2 / 16384 * (4096 + u2 * (u2 * (320 - 175 * u2) - 768)), B = u2 / 1024 * (256 + u2 * (u2 * (74 - 47 * u2) - 128));
    return b * A * (s - B * ss * (cm + B / 4 * (cs * (2 * cm * cm - 1) - B / 6 * cm * (4 * ss * ss - 3) * (4 * cm * cm - 3))));
}

static void page(void) {
    printf("-- one page\n");
    double pro = [SovereignFar pageOf:873 scale:3 pixels:CGSizeMake(1320, 2868) pad:NO];
    check(near(pro, 0.1446, 0.001), [NSString stringWithFormat:@"iPhone 17 Pro Max, 873 of 956 points: %.2f cm", pro * 100]);
    // The whole screen has to come out as the diagonal Apple gives.
    struct { NSString *name; double w, h, scale; CGSize pixels; BOOL pad; double inches; } phones[] = {
        {@"17 Pro Max", 440, 956, 3, {1320, 2868}, NO, 6.86}, {@"13 mini", 375, 812, 2.88, {1080, 2340}, NO, 5.42}, {@"SE", 375, 667, 2, {750, 1334}, NO, 4.7},
        {@"11", 414, 896, 2, {828, 1792}, NO, 6.06}, {@"8 Plus", 414, 736, 1080 / 414.0, {1080, 1920}, NO, 5.5}, {@"iPad Air 11", 820, 1180, 2, {1640, 2360}, YES, 10.86}, {@"iPad mini", 744, 1133, 2, {1488, 2266}, YES, 8.3}};
    for (int i = 0; i < 7; i++) {
        double wide = [SovereignFar pageOf:phones[i].w scale:phones[i].scale pixels:phones[i].pixels pad:phones[i].pad], high = [SovereignFar pageOf:phones[i].h scale:phones[i].scale pixels:phones[i].pixels pad:phones[i].pad];
        check(near(hypot(wide, high) / 0.0254, phones[i].inches, 0.012), [NSString stringWithFormat:@"%@: %.2f inches from corner to corner", phones[i].name, hypot(wide, high) / 0.0254]);
    }
    check(near([SovereignFar film:60], 27.36, 1e-9) && near([SovereignFar film:3600], 90 * 60 * 0.3048, 0.003), @"a minute of film is 27.4 m, ninety feet");
}

static void things(void) {
    printf("-- the real things\n");
    NSArray<SovFarThing *> *all = [SovFarThing all];
    BOOL rising = YES, said = YES, clean = YES, drawn = YES;
    for (NSUInteger i = 0; i < all.count; i++) {
        SovFarThing *t = all[i];
        if (i && t.metres <= all[i - 1].metres) { rising = NO; printf("      %s\n", t.ident.UTF8String); }
        said &= t.line.length || i == 0;
        for (NSString *s in @[t.name, t.note, t.line ?: @""]) clean &= [s rangeOfString:@"\u2014"].length == 0;
        // Two of them, and it has to put some ink there.
        UIImage *p = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40) format:({ UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new]; f.scale = 1; f.preferredRange = UIGraphicsImageRendererFormatRangeStandard; f; })] imageWithActions:^(UIGraphicsImageRendererContext *c) { SovFarDraw(t, 1, CGRectMake(0, 0, 40, 40), UIColor.grayColor); }];
        CFDataRef bits = CGDataProviderCopyData(CGImageGetDataProvider(p.CGImage));
        long ink = 0; for (CFIndex b = 0; b < CFDataGetLength(bits); b++) ink += CFDataGetBytePtr(bits)[b] > 0; CFRelease(bits);
        if (ink < 200) { drawn = NO; printf("      no drawing: %s\n", t.ident.UTF8String); }
        if (t.kind == SovFarRoute) { double real = between(t.from, t.to); check(near(t.metres, real, 0.005), [NSString stringWithFormat:@"%@: %.1f km", t.name, real / 1000]); }
    }
    check(all.count >= 40 && rising, [NSString stringWithFormat:@"%lu of them, each farther than the one before", (unsigned long)all.count]);
    check(said && clean && drawn, @"each has its line and its drawing");
    // Where a satellite has to be to go round once in a day (Kepler), and the lap of a circle.
    double day = 86164.0905, gm = 3.986004418e14;
    check(near([SovFarThing named:@"satellite"].metres, cbrt(gm * day * day / (4 * M_PI * M_PI)) - 6378137, 0.001), @"a TV satellite hangs still at that height");
    check(near([SovFarThing named:@"world"].metres, 2 * M_PI * 6378137, 0.001) && near([SovFarThing named:@"earth"].metres, 2 * 6371000, 0.001) && [SovFarThing named:@"home"].metres == 2 * [SovFarThing named:@"moon"].metres, @"around and through the Earth, and back from the Moon");
    struct { NSString *ident; double feet; } feet[] = {{@"dollar", 6.14 / 12}, {@"shaq", 7 + 1 / 12.0}, {@"hoop", 10}, {@"giraffe", 18}, {@"trex", 40.5}, {@"bowling", 60}, {@"whale", 94}, {@"jumbo", 231 + 10 / 12.0}, {@"liberty", 305 + 1 / 12.0}, {@"saturn", 363},
        {@"titanic", 882.75}, {@"eiffel", 1083}, {@"empire", 1454}, {@"wtc", 1776}, {@"burj", 2717}, {@"washington", 6288}, {@"gate", 8981}, {@"everest", 29032}};
    BOOL same = YES;
    for (int i = 0; i < 18; i++) if (!near([SovFarThing named:feet[i].ident].metres, feet[i].feet * 0.3048, 0.004)) { same = NO; printf("      %s\n", feet[i].ident.UTF8String); }
    check(same, @"in feet they are what their own pages say");
}

static void sayings(void) {
    printf("-- comparisons\n");
    for (NSString *place in @[@"en_US", @"de_DE", @"en_GB"]) {
        in(place);
        double worst = 0; NSUInteger fewest = 99; BOOL clean = YES; NSCountedSet *used = [NSCountedSet set];
        for (double m = 0.1; m < 4e9; m *= 1.0013) {
            NSArray<SovFarSaying *> *list = [SovFarSaying about:m];
            fewest = MIN(fewest, list.count);
            for (SovFarSaying *s in list) { worst = MAX(worst, fabs(s.claimed / m - 1)); clean &= [s.text rangeOfString:@"\u2014"].length == 0 && [s.text rangeOfString:@"null"].length == 0 && s.text.length < 90; }
            if (list.count) [used addObject:list[0].thing.ident];
        }
        check(worst <= 0.02, [NSString stringWithFormat:@"%@: from one video to five times the way to the Moon and back, never off by more than %.2f %%", place, worst * 100]);
        check(fewest >= 1 && clean, [NSString stringWithFormat:@"%@: there is always something, at the least %lu", place, (unsigned long)fewest]);
        check(used.count > 35, [NSString stringWithFormat:@"%@: %lu of them get to be the first", place, (unsigned long)used.count]);
    }
    in(@"en_US");
    NSString *(^first)(double) = ^(double m) { return [SovFarSaying about:m].firstObject.text ?: @"nothing"; };
    check([first(330) isEqual:@"The height of the Eiffel Tower"], first(330));
    check([first(6 * 5.5) isEqual:@"6 giraffes"], first(33));
    check([first(179400 * 2) isEqual:@"San Diego to Los Angeles and back"], first(179400 * 2));
    check([first(559000 * 1.5) isEqual:@"San Francisco to Los Angeles, and halfway back"], first(559000 * 1.5));
    check([first(384.4e6) isEqual:@"All the way to the Moon"], first(384.4e6));
    check([first(768.8e6) isEqual:@"All the way to the Moon and back"], first(768.8e6));
    check([first(40075e3 / 2) hasPrefix:@"Halfway around the world"], first(40075e3 / 2));
    check([first(40075e3 * 2.31) containsString:@"2.3 times around the world"], first(40075e3 * 2.31));
    check([first(828 - 14) isEqual:@"46 feet short of the top of the Burj Khalifa"], first(828 - 14));
    in(@"de_CH"); check([[SovFarSaying about:828 - 14].firstObject.text isEqual:@"14 metres short of the top of the Burj Khalifa"], [SovFarSaying about:828 - 14].firstObject.text);
    check([SovFarSaying about:0].count == 0 && [SovFarSaying about:NAN].count == 0, @"nothing for nothing");
}

static void words(void) {
    printf("-- units and days\n");
    in(@"en_US");
    check([SovFarLength(0.1446, NO) isEqual:@"5.7 in"] && [SovFarLength(1.735, NO) isEqual:@"5.7 ft"] && [SovFarLength(722.9, NO) isEqual:@"2,372 ft"] && [SovFarLength(13013, NO) isEqual:@"8.1 mi"] && [SovFarLength(384.4e6, YES) isEqual:@"238,855 miles"],
          [@[SovFarLength(0.1446, NO), SovFarLength(1.735, NO), SovFarLength(722.9, NO), SovFarLength(13013, NO), SovFarLength(384.4e6, YES)] componentsJoinedByString:@", "]);
    in(@"en_CA"); check([SovFarLength(722.9, NO) isEqual:@"723 m"] && [SovFarLength(13013, NO) isEqual:@"13 km"] && [SovFarLength(0.1446, NO) isEqual:@"14 cm"], [@[SovFarLength(722.9, NO), SovFarLength(13013, NO), SovFarLength(0.1446, NO)] componentsJoinedByString:@", "]);
    in(@"en_GB"); check([SovFarLength(722.9, NO) isEqual:@"723 m"] && [SovFarLength(13013, NO) isEqual:@"8.1 mi"], @"in Britain a walk is in metres and a drive in miles");
    in(@"en_US");
    NSDate *now = [NSCalendar.currentCalendar dateWithEra:1 year:2026 month:12 day:28 hour:15 minute:0 second:0 nanosecond:0];
    NSArray *want = @[@"today", @"tomorrow", @"in 9 days", @"around March 28", @"in December 2027", @"in 2036", @"in the year 3995", @"in 58,000 years", @"not at this pace"];
    double days[] = {0.1, 1, 9, 90, 365, 3652, 719000, 58317 * 365.2425, INFINITY};
    NSMutableArray *got = [NSMutableArray array];
    for (int i = 0; i < 9; i++) [got addObject:SovFarWhen(days[i], now)];
    check([got isEqual:want], [got componentsJoinedByString:@", "]);
}

static void story(void) {
    printf("-- the history\n");
    NSDate *now = [NSCalendar.currentCalendar dateWithEra:1 year:2026 month:12 day:28 hour:15 minute:0 second:0 nanosecond:0];
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyyMMdd";
    SovFarStory *s = [[SovFarStory alloc] initWithDays:@[@[@20261224, @100, @2000], @[@20261226, @200, @4000], @[@20261228, @10, @100]] page:0.1446 now:now];
    check(s.videos == 310 && near([s metres:SovFarThumb], 310 * 0.1446, 1e-9) && near([s metres:SovFarFilm], 6100 * 0.456, 1e-9), @"adds up the days");
    check(near([s pace:SovFarThumb], 75 * 0.1446, 1e-9), @"the pace is over the days that are done, also the quiet ones");
    check([[f stringFromDate:[s passed:[SovFarThing named:@"giraffe"] by:SovFarThumb]] isEqual:@"20261224"] && [[f stringFromDate:[s passed:[SovFarThing named:@"whale"] by:SovFarThumb]] isEqual:@"20261226"] && ![s passed:[SovFarThing named:@"pool"] by:SovFarThumb], @"knows the day a thing was passed");
    check([[s next:SovFarThumb].ident isEqual:@"pool"] && near([s daysTo:[s next:SovFarThumb] by:SovFarThumb], (50 - 310 * 0.1446) / (75 * 0.1446), 1e-9), @"and when the next one comes");
    s = [[SovFarStory alloc] initWithDays:@[@[@20261228, @12, @200]] page:0.1446 now:now];
    check(near([s pace:SovFarThumb], 12 * 0.1446, 1e-9), @"on the first day, today is all there is");
    s = [[SovFarStory alloc] initWithDays:@[@[@20260101, @900, @200]] page:0.1446 now:now];
    check([s daysTo:[s next:SovFarThumb] by:SovFarThumb] == INFINITY, @"nothing for a month: not at this pace");
    s = [[SovFarStory alloc] initWithDays:@[] page:0.1446 now:now];
    check(!s.since && [s metres:SovFarThumb] == 0 && [SovFarScreen pictureOf:s way:SovFarThumb saying:nil] != nil, @"an empty history breaks nothing");
}

static id ask(void (^question)(void (^)(id))) {
    __block id answer = nil; __block BOOL back = NO;
    question(^(id a) { answer = a; back = YES; });
    for (NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:30]; !back && limit.timeIntervalSinceNow > 0;) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    check(back, @"an answer arrived in time");
    return answer;
}
static void kept(void) {
    printf("-- days that are no longer kept\n");
    SovereignJournal *j = [SovereignJournal shared];
    for (int i = 0; i < 90; i++) [j write:@{@"item": [NSString stringWithFormat:@"75%017d", i], @"at": [NSDate dateWithTimeIntervalSinceNow:-86400.0 * (i % 30)], @"seconds": @10, @"times": @(1 + i % 2)}];
    [j write:@{@"item": @"7600000000000000001", @"blocked": @YES, @"signals": @1}];
    SovFarStory *before = ask(^(void (^r)(id)) { [SovereignFar story:r]; });
    check(before.videos == 135 && near([before metres:SovFarFilm], 900 * 0.456, 1e-6), @"counts one that came back again, and nothing that was blocked");
    ask(^(void (^r)(id)) { [j dropOlderThan:10 then:^{ r(nil); }]; });
    ask(^(void (^r)(id)) { [j dropOlderThan:10 then:^{ r(nil); }]; });
    SovFarStory *after = ask(^(void (^r)(id)) { [SovereignFar story:r]; });
    check(after.videos == before.videos && near([after metres:SovFarFilm], [before metres:SovFarFilm], 1e-9) && [after.since isEqual:before.since], @"the thumb does not go back when old videos are deleted");
    NSArray *left = ask(^(void (^r)(id)) { [j ask:@"SELECT count(*) FROM video" with:@[] then:r]; });
    check([left[0][0] integerValue] < 91, @"and the videos are gone");
    SovJournalStats *stats = ask(^(void (^r)(id)) { [j statsFrom:20200101 to:20991231 then:r]; });
    check(stats.moves > stats.videos, @"Stats gets the same count for its card");
    check([SovFarCard cardFor:stats.moves seconds:stats.seconds tap:nil] != nil && ![SovFarCard cardFor:0 seconds:0 tap:nil], @"a card for something, none for nothing");
    ask(^(void (^r)(id)) { [j eraseAll:^{ r(nil); }]; });
    after = ask(^(void (^r)(id)) { [SovereignFar story:r]; });
    check(after.videos == 0, @"erasing the history erases this too");
}

static void lines(void) {
    printf("-- the line on the feed\n");
    SovereignFar *far = [SovereignFar shared];
    __block NSDate *now = [NSDate dateWithTimeIntervalSince1970:1798400000];
    __block double thumb = 0, film = 0; __block BOOL may = YES; __block int asked = 0;
    __block NSMutableArray *said = [NSMutableArray array];
    double one = [SovereignFar page];
    far.clock = ^{ return now; };
    far.mayTalk = ^{ return may; };
    far.talk = ^(SovFarThing *t) { [said addObject:t.ident]; };
    far.read = ^(void (^done)(SovFarStory *)) { asked++; done([[SovFarStory alloc] initWithDays:@[@[@20261228, @(lround(thumb / one)), @(film / 0.456)]] page:one now:now]); };
    static long long n = 7514830000000000000;
    void (^videos)(int, double) = ^(int count, double stay) { for (int i = 0; i < count; i++) { AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = @(n++).stringValue; thumb += one; [far shown:m]; now = [now dateByAddingTimeInterval:stay]; film += stay * 0.456; } };

    void (^again)(void) = ^{ [far setValue:@NO forKey:@"known"]; };            // TikTok was closed and opened
    thumb = 100; film = 200000;
    videos(3, 20); check(!said.count && asked == 1, @"what was passed before is not news");
    videos((int)ceil((110.6 - 100) / one), 20); check([said isEqual:@[@"saturn"]], [@"passed while scrolling: " stringByAppendingString:[said componentsJoinedByString:@" "]]);
    check(asked <= 3, @"asks the history only when something may have been passed");
    [said removeAllObjects]; thumb = 138.4; again(); videos(3, 20); videos(40, 20); check([said isEqual:@[@"pyramid"]], @"the next one");
    [said removeAllObjects]; videos(200, 20); check(!said.count, @"and none of them twice");
    may = NO; thumb = 269; again(); videos(6, 20); check(!said.count, @"not while something else is there"); may = YES; videos(2, 20); check([said isEqual:@[@"titanic"]], @"but as soon as there is room");
    [said removeAllObjects]; thumb = 330.1; again(); videos(2, 1); [far shown:nil]; videos(3, 1); check(!said.count, @"never two within ten minutes"); now = [now dateByAddingTimeInterval:601]; videos(2, 1); check([said isEqual:@[@"eiffel"]], @"then it comes");
    [said removeAllObjects]; now = [now dateByAddingTimeInterval:700]; film = 327800; again(); videos(20, 20); check([said isEqual:@[@"dc"]], @"far things are told by the film");
    [said removeAllObjects]; now = [now dateByAddingTimeInterval:700]; thumb = 700; again(); videos(3, 1); check(!said.count, @"what lies far behind is not told late");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_farLine"]; thumb = 827.9; again(); videos(20, 60); check(!said.count, @"not with its switch off"); [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_farLine"];
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_journal"]; int before = asked; videos(5, 60);
    check(!said.count && asked == before && ![SovFarCard cardFor:500 seconds:500 tap:nil] && ![SovereignFar recapFor:200], @"and nothing at all without a history");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_journal"];
    in(@"en_US"); check([[SovereignFar recapFor:200] hasPrefix:@"What stayed with you from "] && ![SovereignFar recapFor:4], [SovereignFar recapFor:200]);
    SovCalmLine *line = [[SovCalmLine alloc] initWithText:[SovFarThing named:@"giraffe"].line buttons:@[] picked:nil];
    __block int taps = 0; [line lead:[SovFarPicture of:[SovFarThing named:@"giraffe"] ratio:1] tap:^{ taps++; }];
    line.frame = CGRectMake(0, 0, 370, 80); [line layoutIfNeeded];
    [line performSelector:NSSelectorFromString(@"p_tapped")]; check(taps == 1, @"a tap on it opens the way up");
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults]; [SovereignJournal install]; [SovereignFar install];
    page(); things(); sayings(); words(); story(); kept(); lines();
    if (getenv("SOV_SAY")) for (NSString *place in @[@"en_US", @"en_CA"]) { in(place); for (NSNumber *v in @[@1, @12, @40, @226, @840, @5000, @20000, @90000]) for (int w = 0; w < 2; w++) {
        double m = w ? [SovereignFar film:v.doubleValue * 20] : v.doubleValue * 0.14461; NSArray<SovFarSaying *> *s = [SovFarSaying about:m];
        printf("%6ld %s  %-9s %s\n", v.longValue, w ? "film " : "thumb", SovFarLength(m, NO).UTF8String, [[[s subarrayWithRange:NSMakeRange(0, MIN(9, s.count))] valueForKey:@"text"] componentsJoinedByString:@" | "].UTF8String);
    } }
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
