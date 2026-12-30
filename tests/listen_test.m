// Listen: which videos it lets through, when it moves on, when it ends. And what the
// videos already loaded would cost. tests/run.sh listen
#import "../src/SovereignListen.h"
#import "../src/SovereignAhead.h"
#import "../src/SovereignAdvance.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSession.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEVideoMetaModel, @property id volumeInfo, json;)
MODEL(AWEVideoModel, @property AWEVideoMetaModel *meta; @property NSNumber *duration;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEVideoModel *video; @property BOOL isAds; @property id photoAlbum, cellRoom; @property NSInteger awemeType;)
MODEL(AWEHotListDataController, @property NSMutableArray *dataSource;)
@interface AWENewFeedTableViewController : UIViewController
@property AWEAwemeModel *currentAweme;
@property AWEHotListDataController *dataController;
@property int moved;
@end
@implementation AWENewFeedTableViewController
- (void)scrollToNextVideo { self.moved++; }
@end

@interface SovereignListen (Test)
@property (nonatomic, strong) SovListenPill *pill;
@property (nonatomic, strong) NSTimer *timer;
- (void)ticked;
- (void)willResign;
- (void)didActivate;
@end

// The player on screen, for the end of the time.
@interface FakePlayer : NSObject @property BOOL isPlaying; @property double currentPlaybackTime, duration, playbackRate; @property AWEAwemeModel *model; @end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v {}
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(NSString *got, NSString *want) { check(got == want || [got isEqual:want], [NSString stringWithFormat:@"\"%@\"%@", want, got == want || [got isEqual:want] ? @"" : [NSString stringWithFormat:@"  but got \"%@\"", got]]); }
static void settle(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]]; }

// speech below zero: the server did not measure it.
static AWEAwemeModel *video(double speech, double stay) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(n++).stringValue;
    m.descriptionString = @"";
    m.video = [AWEVideoModel new];
    m.video.meta = [AWEVideoMetaModel new];
    m.video.meta.volumeInfo = speech < 0 ? @"{\"Loudness\":-20}" : [NSString stringWithFormat:@"{\"Loudness\":-20,\"Metrics\":{\"AEDInfo\":{\"MusicRatio\":0.9,\"SingingRatio\":0,\"SpeechRatio\":%g}}}", speech];
    if (stay > 0) m.video.meta.json = @{@"rec_staytime": @(stay).stringValue};
    return m;
}
static NSArray *page(NSArray<NSNumber *> *speech) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSNumber *s in speech) [a addObject:video(s.doubleValue, 0)];
    return a;
}
static NSArray<NSNumber *> *left(NSArray *list) {
    NSMutableArray *a = [NSMutableArray array];
    for (id m in [SovereignFeedFilter filter:list where:@"t"]) [a addObject:@([SovereignListen speechIn:m])];
    return a;
}
static void show(id m, BOOL forYou) { [SovereignBus postShown:m forYou:forYou]; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignListen install]; [SovereignSession install];
    SovereignListen *L = [SovereignListen shared];
    __block NSDate *now = [NSDate dateWithTimeIntervalSince1970:1798383758];
    L.clock = ^{ return now; };
    SovereignAdvance *A = [SovereignAdvance shared];
    A.free = ^(UIViewController *p) { return YES; };
    [ud setInteger:3 forKey:@"sov_moveOn"];

    // --- reading ----------------------------------------------------------------
    check(fabs([SovereignListen speechIn:video(0.82, 0)] - 0.82) < 1e-9, @"the share of talking is read");
    check([SovereignListen speechIn:video(-1, 0)] == -1, @"not measured is not nothing");
    for (id bad in @[@"{broken", @"[]", @"{\"Metrics\":[]}", @"{\"Metrics\":{\"AEDInfo\":{\"SpeechRatio\":\"x\"}}}", @"{\"Metrics\":{\"AEDInfo\":{\"SpeechRatio\":7}}}", @3, @"{\"Metrics\":{\"AEDInfo\":{\"SpeechRatio\":null}}}"]) {
        AWEAwemeModel *m = video(1, 0);
        m.video.meta.volumeInfo = bad;
        double x = [SovereignListen speechIn:m];
        if (x != -1 && x != 0) check(NO, [NSString stringWithFormat:@"%@ gave %g", bad, x]);
    }
    check([SovereignListen speechIn:nil] == -1 && [SovereignListen speechIn:NSNull.null] == -1, @"and nothing odd breaks it");

    // --- off: nothing is touched ----------------------------------------------------
    NSArray *mixed = page(@[@0.1, @1, @0.2, @0.95]);
    check([SovereignFeedFilter filter:mixed where:@"t"] == mixed && ![SovereignListen reasonToSkip:mixed[0]] && [SovereignAdvance plays] == 3, @"off, the feed is TikTok's");

    // --- choosing -------------------------------------------------------------------
    __block NSMutableArray *blocked = [NSMutableArray array];
    [NSNotificationCenter.defaultCenter addObserverForName:SovVideoBlockedNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [blocked addObject:n.userInfo]; }];
    [L startFor:0];
    same([left(page(@[@1, @0.1, @0.82, @0.7, @0.69, @0.95])) componentsJoinedByString:@" "], @"1 0.82 0.7 0.95");
    check(blocked.count == 2 && [blocked[0][@"source"] isEqual:@"feed.listen"] && [blocked[0][@"rule"] length], @"what is left out is reported, with a reason");
    same([left(page(@[@0.1, @0.5, @0.3, @0.6, @0.2])) componentsJoinedByString:@" "], @"0.5 0.6");
    same([left(page(@[@0.1, @0.9, @0.3, @(-1), @0.2])) componentsJoinedByString:@" "], @"0.9 -1");
    same([left(page(@[@0.9, @0.9, @0.9, @(-1)])) componentsJoinedByString:@" "], @"0.9 0.9 0.9");
    same([left(page(@[@0.1, @0.2])) componentsJoinedByString:@" "], @"0.2");
    AWEAwemeModel *photo = video(-1, 0), *live = video(-1, 0), *card = video(-1, 0), *ad = video(1, 0);
    photo.photoAlbum = @1; live.awemeType = 101; card.itemID = @"card_4990237444_1798383758"; ad.isAds = YES;
    [ud setBool:YES forKey:@"sov_ads"];
    same([left(@[photo, live, card, video(0.2, 0), ad]) componentsJoinedByString:@" "], @"0.2");
    check([[SovereignFeedFilter filter:@[live, photo] where:@"t"] count] == 1, @"a page is never empty, even with nothing in it to listen to");
    check([[SovereignFeedFilter filter:@[@"not a video", video(1, 0), video(1, 0), video(1, 0), photo] where:@"t"] count] == 4, @"what is not a video is left alone");

    // --- on screen, for what was loaded before ----------------------------------------
    AWEAwemeModel *quiet = video(0.1, 0);
    show(quiet, YES);
    check([SovereignListen reasonToSkip:quiet] != nil, @"a video without talking is skipped");
    check(![SovereignListen reasonToSkip:video(0.9, 0)] && ![SovereignListen reasonToSkip:video(-1, 0)], @"one with it, or not measured, plays");
    photo = video(-1, 0); photo.photoAlbum = @1; live = video(-1, 0); live.awemeType = 101;     // not the one that was let through above
    check([SovereignListen reasonToSkip:photo] && [SovereignListen reasonToSkip:live], @"a photo post and a LIVE have nothing to say");
    NSArray *few = [SovereignFeedFilter filter:page(@[@0.1, @0.4, @0.3]) where:@"t"];
    check(few.count == 2 && ![SovereignListen reasonToSkip:few[0]], @"the best of a poor page is not skipped later");
    NSArray *none = [SovereignFeedFilter filter:page(@[@0, @0.1, @0]) where:@"t"];
    check(none.count == 1 && [SovereignListen reasonToSkip:none[0]], @"a page of songs keeps one, and that one is skipped when it comes up");
    show(video(1, 0), YES);
    int skipped = 0;
    for (int i = 0; i < 20; i++) { AWEAwemeModel *m = video(0.1, 0); show(m, YES); if ([SovereignListen reasonToSkip:m]) skipped++; else break; }
    check(skipped == 8, [NSString stringWithFormat:@"after %d in a row one may stay", skipped]);

    // --- moving on --------------------------------------------------------------------
    AWENewFeedTableViewController *feed = [AWENewFeedTableViewController new];
    feed.dataController = [AWEHotListDataController new];
    feed.currentAweme = video(1, 0);
    show(feed.currentAweme, YES);
    [A looped:feed]; settle();
    check(feed.moved == 1, @"each video plays once");
    show(feed.currentAweme, NO);
    [A looped:feed]; settle();
    check(feed.moved == 1 && ![SovereignListen playsOnce] && [SovereignListen on], @"but not in Following");
    show(feed.currentAweme, YES);
    [ud setInteger:0 forKey:@"sov_moveOn"];
    [A looped:feed]; settle();
    check(feed.moved == 2, @"also when Move on after repeats is off");
    [A onPage:feed];
    feed.currentAweme = live;
    ((void (*)(id, SEL))[A methodForSelector:NSSelectorFromString(@"p_look")])(A, NSSelectorFromString(@"p_look")); settle();
    check(feed.moved == 3, @"a LIVE is left at the first look, not after a minute");
    feed.currentAweme = video(0.1, 0);
    [L feedAppeared:feed];
    [L startFor:0];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.8]];
    check(feed.moved == 4, @"starting on a video without talking goes to the next");
    feed.currentAweme = video(1, 0);
    [L startFor:0];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.8]];
    check(feed.moved == 4, @"starting on one with it stays");

    // --- the end ------------------------------------------------------------------------
    [L stop];
    check(![SovereignListen on] && !L.timer && [SovereignAdvance plays] == 0, @"one tap and it is over");
    [L startFor:10];
    now = [now dateByAddingTimeInterval:599]; [L ticked];
    check([SovereignListen on], @"ten minutes are ten minutes");
    now = [now dateByAddingTimeInterval:2]; [L ticked];
    check([SovereignListen on], @"with nothing playing it looks again: the next video may be loading");
    for (int i = 0; i < 6; i++) [L ticked];
    check(![SovereignListen on] && !L.ending, @"and then it just ends");
    FakePlayer *p = [FakePlayer new];
    p.isPlaying = YES; p.duration = 40; p.currentPlaybackTime = 5; p.playbackRate = 1; p.model = feed.currentAweme;
    [[SovereignPlayer shared] playerDidShow:(id)p];
    [L startFor:10]; now = [now dateByAddingTimeInterval:601]; [L ticked];
    check(L.ending && ![SovereignListen on] && [SovereignPlayer shared].sleep == SovSleepEndOfVideo && p.isPlaying, @"the last video may end");
    [L ticked]; check(L.ending, @"until then it says so");
    [[SovereignPlayer shared] tick]; p.currentPlaybackTime = 39.9; [[SovereignPlayer shared] tick];
    check(!p.isPlaying, @"then it is quiet");
    [L ticked]; check(!L.ending && !L.timer, @"and nothing is left on screen");
    [p play]; p.currentPlaybackTime = 5;
    [L startFor:10]; now = [now dateByAddingTimeInterval:601]; [L ticked]; [L stop];
    check(!L.ending && [SovereignPlayer shared].sleep == SovSleepOff && p.isPlaying, @"a tap on the last one keeps the feed playing");

    [L startFor:0]; [L willResign]; now = [now dateByAddingTimeInterval:29 * 60]; [L didActivate];
    check([SovereignListen on], @"a phone call does not end it");
    [L willResign]; now = [now dateByAddingTimeInterval:31 * 60]; [L didActivate];
    check(![SovereignListen on], @"half an hour away does");
    [L startFor:10]; [L willResign]; now = [now dateByAddingTimeInterval:11 * 60]; [L didActivate];
    check(![SovereignListen on] && !L.ending && p.isPlaying, @"coming back after its time does not stop the video you come back to");
    [L startFor:0]; [ud setBool:NO forKey:@"sov_player_listen"];
    check(![SovereignListen on], @"the switch ends it");
    [L ticked]; [ud setBool:YES forKey:@"sov_player_listen"];
    check(![SovereignListen on], @"and turning it on again does not bring it back");

    // --- the menu and the settings ---------------------------------------------------------
    NSString *(^menu)(void) = ^{ return [[[SovereignHub actions] valueForKey:@"title"] componentsJoinedByString:@", "]; };
    same(menu(), @"Listen, Session");
    [L startFor:0]; same(menu(), @"Turn off Listen, Session"); [L stop];
    [ud setBool:NO forKey:@"sov_player_listen"]; same(menu(), @"Session"); [ud setBool:YES forKey:@"sov_player_listen"];
    SovListenChoices *sheet = ((UINavigationController *)[SovListenChoices sheet]).viewControllers.firstObject;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSInteger i = 0; i < [sheet tableView:sheet.tableView numberOfRowsInSection:0]; i++) {
        [rows addObject:((UIListContentConfiguration *)[sheet tableView:sheet.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]].contentConfiguration).text];
    }
    same([rows componentsJoinedByString:@", "], @"Until I turn it off, 10 minutes, 30 minutes, 1 hour");
    NSMutableDictionary *home = [NSMutableDictionary dictionary];
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *s in g.sections) for (NSDictionary *r in s[@"rows"]) if (r[@"key"]) home[r[@"key"]] = g.title;
    same(home[@"sov_player_listen"], @"Playing and saving");
    same(home[@"sov_session_ahead"], @"Calm");
    check(![[[SovHomeCatalog groups] valueForKey:@"title"] containsObject:@"Listen"] && [SovereignGuard coversKey:@"sov_player_listen"] && [SovereignGuard coversKey:@"sov_session_ahead"], @"no new group, and the guard covers both");

    // --- what is loaded -------------------------------------------------------------------
    same([SovereignAhead textFor:8 seconds:240], @"Next 8 videos: about 4 min");
    same([SovereignAhead textFor:3 seconds:20], @"Next 3 videos: under a minute");
    same([SovereignAhead textFor:4 seconds:50], @"Next 4 videos: about 1 min");
    same([SovereignAhead textFor:9 seconds:209], @"Next 9 videos: about 3 min");
    NSMutableArray *list = [NSMutableArray array];
    for (int i = 0; i < 10; i++) [list addObject:video(1, 30)];
    feed.dataController.dataSource = list;
    feed.currentAweme = list[1];
    same([SovereignAhead costIn:feed withCurrent:NO], @"Next 8 videos: about 4 min");
    same([SovereignAhead costIn:feed withCurrent:YES], @"Next 9 videos: about 5 min");
    AWEAwemeModel *twin = video(1, 30); twin.itemID = [list[1] itemID]; feed.currentAweme = twin;
    same([SovereignAhead costIn:feed withCurrent:NO], @"Next 8 videos: about 4 min");
    feed.currentAweme = list[1];
    list[4] = video(1, 30); ((AWEAwemeModel *)list[4]).isAds = YES; list[5] = video(1, 30); ((AWEAwemeModel *)list[5]).awemeType = 101; list[6] = video(1, 0); [list addObject:@"odd"];
    same([SovereignAhead costIn:feed withCurrent:NO], @"Next 5 videos: about 3 min");
    list[9] = video(0.1, 30); [L startFor:0]; show(quiet, YES);
    same([SovereignAhead costIn:feed withCurrent:NO], @"Next 4 videos: about 2 min");
    [L stop];
    feed.currentAweme = list[7];
    check(![SovereignAhead costIn:feed withCurrent:NO], @"two are not worth a line");
    feed.currentAweme = video(1, 30);
    check(![SovereignAhead costIn:feed withCurrent:NO], @"nor is a guess at where you are");
    feed.currentAweme = nil;
    check(![SovereignAhead costIn:feed withCurrent:NO] && ![SovereignAhead costIn:nil withCurrent:NO] && ![SovereignAhead costIn:[UIViewController new] withCurrent:YES], @"no feed, no line");
    feed.currentAweme = list[1]; feed.dataController.dataSource = (id)@{};
    check(![SovereignAhead costIn:feed withCurrent:NO], @"something else in its place, no line");
    feed.dataController.dataSource = list;
    [ud setBool:NO forKey:@"sov_session_ahead"];
    check(![SovereignAhead costIn:feed withCurrent:NO], @"switched off, no line");
    [ud setBool:YES forKey:@"sov_session_ahead"];

    // --- on the session cards ------------------------------------------------------------------
    SovSessionAskCard *ask = [[SovSessionAskCard alloc] initWithVideos:10 minutes:15 last:SovPlanVideos];
    check(ask.ahead.hidden && ask.ahead.superview == ask, @"the line waits until something is known");
    SovSessionState *st = [SovSessionState new];
    SovSessionEndCard *end = [[SovSessionEndCard alloc] initWithState:st cutoff:@"11 PM" reopens:@"5 AM"];
    end.ahead.hidden = NO; [end rest];
    check(end.ahead.hidden, @"and goes when you are done");
    // Where it lands, on an iPhone 17 Pro Max, a 17 and an SE.
    for (NSValue *v in @[@(CGSizeMake(440, 956)), @(CGSizeMake(402, 874)), @(CGSizeMake(375, 667))]) {
        CGRect screen = {CGPointZero, v.CGSizeValue};
        NSString *size = NSStringFromCGSize(screen.size);
        ask = [[SovSessionAskCard alloc] initWithVideos:10 minutes:15 last:SovPlanVideos];
        ask.frame = screen; [ask layoutIfNeeded];
        UIView *box = nil;
        for (UIView *s in ask.subviews) if ([s isKindOfClass:[UIVisualEffectView class]]) box = s;
        CGRect before = box.frame;
        ask.ahead.text = @"Next 8 videos: about 4 min"; ask.ahead.hidden = NO;
        [ask setNeedsLayout]; [ask layoutIfNeeded];
        check(CGRectEqualToRect(before, box.frame), [size stringByAppendingString:@": the question does not move when the line comes"]);
        CGRect l = ask.ahead.frame;
        check(l.size.height > 10 && l.origin.y >= CGRectGetMaxY(box.frame) && CGRectGetMaxY(l) < screen.size.height - 100 && CGRectContainsRect(screen, l), [size stringByAppendingFormat:@": it is under the question, at %@", NSStringFromCGRect(l)]);

        SovSessionState *full = [SovSessionState new];
        [full start:SovPlanVideos videos:10 minutes:15];
        for (int i = 0; i < 10; i++) [full count:@(i).stringValue commercial:i == 3 tags:@[@"cooking"]];
        full.seconds = 734; full.blocked = 4; full.extensions = 1; full.ended = SovEndPlanned;
        end = [[SovSessionEndCard alloc] initWithState:full cutoff:@"11 PM" reopens:@"5 AM"];
        end.onWeek = ^{};
        end.ahead.text = ask.ahead.text; end.ahead.hidden = NO;
        end.frame = screen; [end layoutIfNeeded];
        UIView *words = end.ahead.superview, *buttons = nil;
        for (UIView *s in words.superview.subviews) if (s != words) buttons = s;
        CGRect w = words.frame, b = buttons.frame;
        check(end.ahead.frame.size.height > 10 && CGRectGetMaxY(end.ahead.frame) <= w.size.height + 0.5, [size stringByAppendingString:@": it is the last line of the end card"]);
        check(CGRectGetMaxY(w) + 27 <= b.origin.y && w.origin.y >= 58, [size stringByAppendingFormat:@": words %@ stay clear of the buttons %@", NSStringFromCGRect(w), NSStringFromCGRect(b)]);
    }

    // --- the pill -----------------------------------------------------------------------------
    for (NSString *text in @[@"Listening", @"Listening, 60 min", @"Stopping after this video"]) {
        SovListenPill *pill = [SovListenPill buttonWithType:UIButtonTypeCustom];
        [pill showText:text spoken:@"x" symbol:@"waveform"];
        CGSize z = [pill systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
        check(z.height >= 44 && z.width < 375 - 128, [NSString stringWithFormat:@"\"%@\" is %.0f by %.0f, so it fits between two buttons at the edges of the smallest screen", text, z.width, z.height]);
    }

    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
