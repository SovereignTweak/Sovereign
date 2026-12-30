// Just the good ones, What stayed with you, Take a breath. tests/run.sh wow
#import "../src/SovereignBreath.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignGood.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignKeep.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignRecap.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignPoint.h"
#import "../src/Settings/SovHomeCatalog.h"

#import <objc/runtime.h>
#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID, *customID, *nickname; @property id followStatus;)
MODEL(AWEURLModel, @property NSArray *originURLList;)
MODEL(AWEVideoMetaModel, @property NSString *volumeInfo;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property AWEVideoMetaModel *meta; @property AWEURLModel *coverURL, *originCover;)
MODEL(AWEAwemeStatisticsModel, @property NSNumber *playCount, *diggCount, *favoriteCount, *shareCount, *commentCount;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *title; @property AWEUserModel *author; @property AWEVideoModel *video; @property AWEAwemeStatisticsModel *statistics;
    @property id photoAlbum, live, music, textExtras, commerceModel; @property BOOL userDigged, userFavorited, isAds; @property NSNumber *createTime;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSDate *now;
static void pass(double s) { now = [now dateByAddingTimeInterval:s]; }

static AWEAwemeModel *video(NSString *who, double seconds, double plays, double likes, double saves, double shares) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(n++).stringValue;
    m.descriptionString = @"soup";
    m.author = [AWEUserModel new]; m.author.customID = who; m.author.userID = @"1";
    m.video = [AWEVideoModel new]; m.video.duration = @(seconds * 1000);
    m.statistics = [AWEAwemeStatisticsModel new];
    m.statistics.playCount = @(plays); m.statistics.diggCount = @(likes); m.statistics.favoriteCount = @(saves); m.statistics.shareCount = @(shares);
    return m;
}
static void show(AWEAwemeModel *m) { [SovereignBus postShown:m]; }

static void good(void) {
    printf("-- just the good ones\n");
    NSString *why = nil;
    double loved = [SovereignGood othersThink:video(@"a", 30, 1e6, 1.8e5, 3e4, 9e3).statistics why:&why], plain = [SovereignGood othersThink:video(@"a", 30, 1e6, 4e4, 2e3, 6e2).statistics why:nil];
    check(loved > 0.9 && plain < 0.35 && [why containsString:@"saved"], [NSString stringWithFormat:@"saved and liked by many %.2f, by few %.2f (%@)", loved, plain, why]);
    check([SovereignGood othersThink:video(@"a", 30, 500, 40, 2, 0).statistics why:nil] < 0, @"too few to say");
    double hidden = [SovereignGood othersThink:video(@"a", 30, 0, 1e5, 4e4, 2e3).statistics why:nil];
    check(hidden > 0.5, [NSString stringWithFormat:@"without the number of plays it goes by the likes: %.2f", hidden]);

    NSMutableArray *rows = [NSMutableArray array];
    for (int i = 0; i < 8; i++) [rows addObject:@[@"noodle.nook", @"Food & Drink", @30, @32, @1]];
    for (int i = 0; i < 40; i++) [rows addObject:@[@"loud", @"Comedy", @30, @4, @1]];
    [rows addObject:@[@"once", @"Travel", @30, @40, @1]];
    [rows addObject:@[[NSNull null], [NSNull null], @0, @5, @1]];
    SovTaste *taste = [SovTaste tasteFrom:rows];
    why = nil;
    double food = [taste for:@"noodle.nook" topics:@[@"Food & Drink"] why:&why], fun = [taste for:@"loud" topics:@[@"Comedy"] why:nil], new = [taste for:@"nobody" topics:@[] why:nil], once = [taste for:@"once" topics:@[] why:nil];
    check(food > 0.8 && fun < 0.5 && new == 0.5 && once < 0.75 && once > 0.5, [NSString stringWithFormat:@"what you stay for %.2f, what you skip %.2f, unknown %.2f, one time only %.2f", food, fun, new, once]);
    check([why hasPrefix:@"You usually watch @"], why);
    check([[SovTaste tasteFrom:@[]] for:@"x" topics:@[@"y"] why:nil] == 0.5, @"an empty history has no opinion");

    AWEAwemeModel *best = video(@"noodle.nook", 40, 1e6, 1.5e5, 2.5e4, 5e3), *poor = video(@"loud", 40, 1e6, 2e4, 9e2, 2e2), *bait = video(@"noodle.nook", 40, 1e6, 1.5e5, 2.5e4, 5e3), *ad = video(@"noodle.nook", 40, 1e6, 1.5e5, 2.5e4, 5e3);
    bait.descriptionString = @"wait for it... part 2 tomorrow"; ad.isAds = YES;
    double b = [SovereignGood worthOf:best taste:taste why:nil];
    check(b > 0.6 && [SovereignGood worthOf:poor taste:taste why:nil] < 0.35 && [SovereignGood worthOf:bait taste:taste why:nil] < b && [SovereignGood worthOf:ad taste:taste why:nil] < 0, @"the best before the poor, bait costs, something for sale never");

    // --- a page of the feed ---
    NSArray *(^page)(void) = ^{ NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i < 7; i++) [a addObject:video(@"loud", 30, 1e6, 2e4 + i, 5e2, 1e2)]; [a insertObject:video(@"noodle.nook", 40, 1e6, 1.6e5, 2.6e4, 5e3) atIndex:4]; return a; };
    NSArray *off = page();
    check([SovereignFeedFilter filter:off where:@"t"].count == 8, @"off: a page is left alone");
    SovereignGood *g = [SovereignGood shared];
    g.taste = taste;
    [g start:3];
    NSArray *left = [SovereignFeedFilter filter:page() where:@"t"];
    check(left.count == 1 && [[left[0] author].customID isEqual:@"noodle.nook"] && g.looked == 8, @"on: the best one of eight");
    NSMutableArray *two = [page() mutableCopy]; [two addObject:video(@"noodle.nook", 40, 1e6, 1.7e5, 2.7e4, 5e3)];
    check([SovereignFeedFilter filter:two where:@"t"].count == 2, @"two, when both are good");
    NSArray *all = @[video(@"loud", 30, 1e6, 1e4, 1e2, 1e2), video(@"loud", 30, 1e6, 1e4, 1e2, 1e2)];
    check([SovereignFeedFilter filter:all where:@"t"].count == 1, @"a poor page keeps one, so the feed goes on");
    check([SovereignGood reasonToSkip:video(@"loud", 30, 1e6, 1e4, 1e2, 1e2)] && ![SovereignGood reasonToSkip:left[0]] && ![SovereignGood reasonToSkip:best], @"one that was loaded before is skipped, unless it is good");

    // --- counting ---
    show(left[0]); pump(2.7);
    check(g.seen == 1, @"one that stayed counts");
    AWEAwemeModel *x = video(@"noodle.nook", 40, 1e6, 1.6e5, 2.6e4, 5e3); show(x); pump(0.3); show(left[0]); pump(2.7);
    check(g.seen == 1, @"one that you left at once does not, and neither does going back");
    [g stop];
    check(![SovereignGood on] && [SovereignFeedFilter filter:page() where:@"t"].count == 8, @"stopped: all videos again");
    [g start:5]; [[SovereignListen shared] startFor:0];
    check(![SovereignGood on] && [SovereignListen on], @"Listen takes over"); [g start:5];
    check([SovereignGood on] && ![SovereignListen on], @"and the other way round");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_good"];
    check(![SovereignGood on] && [SovereignFeedFilter filter:page() where:@"t"].count == 8, @"switched off in the settings: over at once");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_good"]; [g stop];
}

static void room(void);
static void recap(void) {
    printf("-- what stayed with you\n");
    SovereignRecap *r = [SovereignRecap shared];
    r.clock = ^{ return now; };
    check(!r.strip, @"nothing yet, nothing shown");
    AWEAwemeModel *a = video(@"a", 20, 1, 1, 1, 1), *b = video(@"b", 60, 1, 1, 1, 1), *c = video(@"c", 30, 1, 1, 1, 1), *d = video(@"d", 90, 1, 1, 1, 1), *e = video(@"e", 40, 1, 1, 1, 1);
    show(a); pass(20); show(b); pass(3); show(c); pass(5); c.userDigged = YES; show(d); pass(30); show(e); pass(2);
    NSArray<SovStay *> *best = [r best:3];
    check(best.count == 3 && [best[0].handle isEqual:@"c"] && [[best valueForKey:@"handle"] containsObject:@"a"] && [[best valueForKey:@"handle"] containsObject:@"d"], [NSString stringWithFormat:@"liked first, then the ones you stayed with: %@", [[best valueForKey:@"handle"] componentsJoinedByString:@" "]]);
    check(r.strip != nil, @"there is something to show");
    room();
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil]; pass(600);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil]; pass(1);
    check(![[[r best:9] valueForKey:@"handle"] containsObject:@"e"], @"ten minutes away do not count as watching");
    AWEAwemeModel *f = video(@"f", 20, 1, 1, 1, 1); show(f); pass(25); [SovereignBus postBlocked:f reason:nil where:@"on screen"];
    check(![[[r best:9] valueForKey:@"handle"] containsObject:@"f"], @"one that Sovereign skipped is not one of them");
    SovCalmCard *card = [[SovCalmCard alloc] initWithWhy:SovCalmLast night:NO bedtime:nil];
    check([card.text containsString:@"last video"], @"the card still says why");
    card = [[SovCalmCard alloc] initWithPicked:10 of:84];
    check([card.text isEqual:@"The best 10 out of 84 videos."] && card.why == SovCalmPicked, card.text);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil]; pass(1900);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check([r best:3].count == 0, @"after half an hour it starts over");
}

static void breath(void) {
    printf("-- take a breath\n");
    SovereignBreath *b = [SovereignBreath shared];
    [NSUserDefaults.standardUserDefaults setInteger:SovBreathReflex forKey:@"sov_calm_breath"];       // off until the first run asks
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_calm_breathLog"]; [b setValue:nil forKey:@"_log"];      // the notifications above were heard here too
    b.clock = ^{ return now; };
    __block NSString *shown = nil; __block BOOL free = YES;
    b.show = ^(NSString *why) { shown = why; };
    b.mayShow = ^BOOL { return free; };
    __block BOOL before = NO, plays = NO; b.playing = ^BOOL { return plays; };
    now = [NSCalendar.currentCalendar dateBySettingHour:14 minute:0 second:0 ofDate:[NSDate dateWithTimeIntervalSince1970:1798383758] options:0];
    void (^visit)(double, double) = ^(double away, double stay) { shown = nil; pass(away); plays = before; [b coming]; plays = YES; [b opened]; pump(0.02); pass(stay); plays = NO; [b left]; };      // TikTok plays again before it says that it is open
    visit(0, 60); check(!shown, @"the first time: nothing");
    visit(120, 60); check(!shown, @"the second: nothing");
    visit(120, 30); check([shown isEqual:@"This is the third time you\u2019ve opened your feed this hour"], shown ?: @"the third time in an hour, straight back: it asks");
    before = YES; visit(60, 30); check(!shown, @"it played on with the screen off: that was listening"); before = NO;
    visit(1, 30); check(!shown && b.today == 4, @"a look at a notification is not leaving");
    visit(1200, 30); check(!shown, @"twenty minutes later is no reflex");
    visit(60, 30); check([shown isEqual:@"This is the sixth time you\u2019ve opened your feed this hour"], shown ?: @"but the next one is");
    visit(2 * 3600, 30); check(!shown, @"two hours later: nothing");
    free = NO; shown = nil; pass(60); [b opened]; pass(60); [b left]; pass(60); [b opened]; pump(0.05); check(!shown, @"not over another screen");
    free = YES; pump(0.4); check(shown != nil, @"but when the feed is there a moment later");
    [b forgive]; shown = nil; pass(5); [b opened]; pump(0.02); check(!shown, @"not when Sovereign itself opened it again"); [b left];
    [NSUserDefaults.standardUserDefaults setInteger:SovBreathOff forKey:@"sov_calm_breath"]; visit(60, 5); visit(60, 5); visit(60, 5); check(!shown, @"never, when it is off");
    [NSUserDefaults.standardUserDefaults setInteger:SovBreathAlways forKey:@"sov_calm_breath"]; visit(5 * 3600, 5); check(shown != nil, shown ?: @"every time, when you want that");
    pass(86400); visit(0, 5); check([shown isEqual:@"This is the first time you\u2019ve opened your feed today"], shown);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_calm_breath"];

    SovBreathCard *c = [[SovBreathCard alloc] initWithWhy:@"This is the third time you\u2019ve opened your feed this hour" turned:2 asked:5];
    __block int opened = 0, turned = 0; c.onOpen = ^{ opened++; }; c.onTurn = ^{ turned++; };
    c.frame = CGRectMake(0, 0, 393, 700); [c layoutIfNeeded];
    check(!c.asking, @"first the breath"); [c finish]; check(c.asking, @"then the question");
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    __block void (^find)(UIView *) = nil; find = ^(UIView *v) { if ([v isKindOfClass:UIButton.class]) [buttons addObject:(id)v]; for (UIView *s in v.subviews) find(s); }; find(c);
    for (UIButton *x in buttons) [x sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(buttons.count == 2 && opened == 1 && turned == 1, @"two answers, each does its own thing");
}

// The card at the end, with everything that can be on it, on every size of iPhone: on one screen
// and clear of TikTok's tabs. 49 points of tabs at the bottom, 41 at the top.
static UIEdgeInsets safe;          // there is no window here
static UIView *inside(UIView *v, Class c) { if ([v isKindOfClass:c]) return v; for (UIView *s in v.subviews) { UIView *hit = inside(s, c); if (hit) return hit; } return nil; }
static BOOL fits(CGSize phone, SovSessionCover *card, NSString **why) {
    card.frame = (CGRect){CGPointZero, phone}; [card setNeedsLayout]; [card layoutIfNeeded]; [card layoutIfNeeded];
    UIScrollView *scroll = (UIScrollView *)inside(card, UIScrollView.class);
    UIView *page = scroll.subviews.firstObject, *words = page.subviews[0], *buttons = page.subviews[1];
    CGFloat h = phone.height, top = CGRectGetMinY(words.frame), gap = CGRectGetMinY(buttons.frame) - CGRectGetMaxY(words.frame), end = CGRectGetMaxY(buttons.frame);
    NSMutableString *left = [NSMutableString string];
    for (UIView *v in ((UIStackView *)words).arrangedSubviews) if (v.hidden) [left appendFormat:@" %@", NSStringFromClass(v.class)];
    *why = [NSString stringWithFormat:@"%.0f tall: words from %.0f, %.0f to the buttons, which end at %.0f, content %.0f, left out:%@", h, top, gap, end, scroll.contentSize.height, left];
    return scroll.contentInsetAdjustmentBehavior == UIScrollViewContentInsetAdjustmentNever && scroll.contentSize.height <= h + 0.5 && top >= safe.top + 41 && gap >= 27 && end <= h - safe.bottom - 49 - 12;
}
static void room(void) {
    printf("-- on one screen\n");
    method_setImplementation(class_getInstanceMethod(SovSessionCover.class, NSSelectorFromString(@"p_safe")), imp_implementationWithBlock(^UIEdgeInsets(id me) { return safe; }));
    double sizes[][4] = {{375, 667, 20, 0}, {375, 812, 50, 34}, {393, 852, 59, 34}, {402, 874, 62, 34}, {430, 932, 59, 34}, {440, 956, 62, 34}};
    BOOL later = [SovereignManager on:@"sov_journal_later"]; [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal_later"];
    for (int i = 0; i < 6; i++) {
        CGSize w = CGSizeMake(sizes[i][0], sizes[i][1]); safe = UIEdgeInsetsMake(sizes[i][2], 0, sizes[i][3], 0);
        SovSessionState *s = [SovSessionState new]; [s start:SovPlanVideos videos:30 minutes:15];
        for (int n = 0; n < 30; n++) [s count:@(n).stringValue commercial:n % 4 == 1 tags:@[@"cookingwithgrandma"]];
        s.videos = 30; s.seconds = 640; s.blocked = 22; s.extensions = 1; s.ended = SovEndExtra;
        SovSessionEndCard *end = [[SovSessionEndCard alloc] initWithState:s cutoff:@"11:00 PM" reopens:@"5:00 AM"]; end.onWeek = ^{};
        NSString *why; BOOL ok = fits(w, end, &why); check(ok, [@"the end, " stringByAppendingString:why]);
        check([end valueForKey:@"_title"] && inside(end, SovRecapStrip.class) && (sizes[i][1] < 800 || !inside(end, SovRecapStrip.class).hidden), @"with the pictures, where there is room");
        [end performSelector:@selector(rest)]; ok = fits(w, end, &why); check(ok, [@"after Done, " stringByAppendingString:why]);
        SovCalmCard *calm = [[SovCalmCard alloc] initWithPicked:10 of:84]; ok = fits(w, calm, &why); check(ok, [@"the good ones, " stringByAppendingString:why]);
    }
    [NSUserDefaults.standardUserDefaults setBool:later forKey:@"sov_journal_later"];
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    now = [NSDate dateWithTimeIntervalSince1970:1798383758];
    [SovereignRecap install]; [SovereignBreath install]; [SovereignGood install]; [SovereignListen install];
    recap(); good(); breath();
    printf("-- in the settings\n");
    [SovereignCalm install]; [SovereignPoint install];
    NSDictionary *want = @{@"sov_good": @"Your feed", @"sov_calm_breath": @"Calm", @"sov_calm_recap": @"Calm", @"sov_point": @"Playing and saving"};
    for (NSString *k in want) {
        NSString *at = nil;
        for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:k]) at = g.title;
        check([at isEqual:want[k]], [NSString stringWithFormat:@"%@ is under %@", k, at]);
    }
    [NSUserDefaults.standardUserDefaults setObject:@{@"opens": @[@1]} forKey:@"sov_calm_breathLog"];
    check(![SovHomeCatalog snapshot][@"sov_calm_breathLog"], @"when you opened TikTok is not in a backup");
    for (NSDictionary *p in [SovHomeCatalog presets]) if ([p[@"title"] isEqual:@"Calm"]) check([p[@"values"][@"sov_calm_drain"] boolValue] && [p[@"values"][@"sov_calm_breath"] integerValue] == SovBreathReflex, @"the Calm set has them");
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed;
} }
