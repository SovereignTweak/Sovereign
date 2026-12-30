// The session logic, away from TikTok and the screen: when the feed ends, what
// an extension does, how the words come out, and that a day's totals survive
// being saved. tests/run.sh session
#import "../src/SovereignSession.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignWellbeing.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeTextExtraModel, @property NSString *hashtagName;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property NSArray *textExtras; @property BOOL isAds;)

// Stands in for the For You controller: the same selectors, and it remembers
// whether it was told to play.
@interface AWENewFeedTableViewController : UIViewController
@property (nonatomic, strong) AWEAwemeModel *currentAweme;
@property (nonatomic) BOOL isPlaying;
@property (nonatomic) int plays, pauses;
@end
@implementation AWENewFeedTableViewController
- (void)play { self.plays++; self.isPlaying = YES; }
- (void)pause { self.pauses++; self.isPlaying = NO; }
@end
MODEL(FakeContext, @property (weak) id container;)
MODEL(FakePlayService, @property FakeContext *context;)

@interface SovereignSession (Test)
@property (nonatomic, strong) SovSessionState *state;
@property (nonatomic, strong) SovSessionLog *log;
@property (nonatomic, strong) SovSessionCover *cover;
@property (nonatomic, strong) SovSessionLine *line;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) NSTimer *timer;
- (void)ticked;
- (void)willResign;
- (void)didActivate;
+ (NSString *)path;
@end

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void same(NSString *got, NSString *want) { check([got isEqual:want], [NSString stringWithFormat:@"\"%@\"%@", want, [got isEqual:want] ? @"" : [NSString stringWithFormat:@"  but got \"%@\"", got]]); }
static void set(NSString *key, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; }
static NSDate *at(NSString *s) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyy-MM-dd HH:mm";
    return [f dateFromString:s];
}
static AWEAwemeModel *video(NSString *caption, NSArray *tags) {
    static int n;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"%d", ++n];
    m.descriptionString = caption;
    NSMutableArray *x = [NSMutableArray array];
    for (NSString *t in tags) { AWEAwemeTextExtraModel *e = [AWEAwemeTextExtraModel new]; e.hashtagName = t; [x addObject:e]; }
    m.textExtras = x;
    return m;
}
static void watch(SovSessionState *s, int n, NSArray *tags) {
    static int k;
    for (int i = 0; i < n; i++) [s count:[NSString stringWithFormat:@"w%d", ++k] commercial:NO tags:tags];
}

static void logic(void) {
    SovSessionState *s = [SovSessionState new];
    check(s.progress < 0 && [s dueAt:SovMomentOpened night:NO] == SovEndNone, @"nothing chosen, nothing ends");

    [s start:SovPlanVideos videos:10 minutes:15];
    watch(s, 9, nil);
    check([s dueAt:SovMomentNextVideo night:NO] == SovEndNone, @"after 9 of 10 the next one comes");
    watch(s, 1, nil);
    check([s dueAt:SovMomentTick night:NO] == SovEndNone, @"the 10th video can be watched to the end");
    check(s.progress == 1, @"and the line is full");
    same(s.progressText, @"10 of 10 videos");
    check([s dueAt:SovMomentNextVideo night:NO] == SovEndPlanned, @"the 11th ends the feed");
    s.ended = SovEndPlanned;
    same([s titleWithCutoff:@"11:00 PM"], @"That was 10 videos");
    check(s.holdForExtension == 1.0, @"the first extension is a one second hold");
    s.seconds = 600;
    [s extend];
    check(!s.ended && s.progress == 0, @"an extension opens the feed again");
    check(s.holdForExtension > 1.0, @"the next hold is longer");
    same(s.progressText, @"0 of 5 more minutes");
    watch(s, 40, nil);
    check([s dueAt:SovMomentNextVideo night:NO] == SovEndNone, @"an extension is minutes, not videos");
    s.seconds = 901;
    check([s dueAt:SovMomentTick night:NO] == SovEndNone, @"time up mid-video: you may finish it");
    check([s dueAt:SovMomentNextVideo night:NO] == SovEndExtra, @"but the next one does not start");
    s.seconds = 931;
    check([s dueAt:SovMomentTick night:NO] == SovEndExtra, @"and after half a minute it stops anyway");
    BOOL grows = YES;
    for (NSTimeInterval hold = 0; s.extensions < 6; [s extend]) { grows = grows && s.holdForExtension > hold; hold = s.holdForExtension; }
    s.extensions = 50;
    check(grows && s.holdForExtension <= 8, @"every hold is longer, up to 8 seconds");

    s = [SovSessionState new];
    [s start:SovPlanMinutes videos:10 minutes:15];
    s.seconds = 8 * 60 + 5;
    same(s.progressText, @"8 of 15 minutes");
    s.seconds = 15 * 60;
    check([s dueAt:SovMomentOpened night:NO] == SovEndPlanned, @"coming back after the time is up ends it");
    s.ended = SovEndPlanned;
    same([s titleWithCutoff:@""], @"That was 15 minutes");

    s = [SovSessionState new];
    [s start:SovPlanOpen videos:10 minutes:15];
    s.seconds = 99999; watch(s, 500, nil);
    check([s dueAt:SovMomentNextVideo night:NO] == SovEndNone && s.progress < 0, @"until I stop means that");
    check([s dueAt:SovMomentTick night:YES] == SovEndNone, @"the cutoff lets the video finish too");
    s.seconds += 30;
    check([s dueAt:SovMomentTick night:YES] == SovEndNight, @"for half a minute");
    s.ended = SovEndNight;
    same([s titleWithCutoff:@"11:00 PM"], @"It\u2019s past 11:00 PM");
    [s extend];
    check([s dueAt:SovMomentOpened night:YES] == SovEndNone, @"five more minutes works at night");
    s.seconds += 300;
    check([s dueAt:SovMomentNextVideo night:YES] == SovEndNight, @"once at a time");

    check(SovSessionIsNight(23 * 60, 23 * 60) && SovSessionIsNight(4 * 60 + 59, 23 * 60), @"23:00 until 4:59 is night");
    check(!SovSessionIsNight(5 * 60, 23 * 60) && !SovSessionIsNight(22 * 60 + 59, 23 * 60), @"5:00 and 22:59 are not");
    check(SovSessionIsNight(45, 30) && !SovSessionIsNight(29, 30) && !SovSessionIsNight(23 * 60, 30), @"a cutoff after midnight works");

    s = [SovSessionState new];
    check([s madeOf] == nil, @"nothing watched, nothing to say");
    [s count:@"a" commercial:YES tags:@[@"cooking", @"soup"]];
    [s count:@"a" commercial:YES tags:@[@"cooking"]];
    check(s.videos == 1, @"scrolling back does not count twice");
    [s count:@"b" commercial:NO tags:@[@"cooking"]];
    [s count:@"c" commercial:NO tags:@[@"cooking"]];
    same([s madeOf], @"Mostly #cooking. 1 of 3 was selling something.");
    s.blocked = 4;
    same([s madeOf], @"Mostly #cooking. 1 of 3 was selling something, and 4 more were blocked.");
    check([s uncount:@"a" commercial:YES] && s.videos == 2 && s.commercial == 0, @"a skipped video is taken back");
    check(![s uncount:@"a" commercial:YES], @"once");
    s.blocked = 1;
    same([s madeOf], @"Mostly #cooking. 1 video was blocked.");
    s.blocked = 0;
    same([s madeOf], @"Mostly #cooking.");

    s.lastSeen = at(@"2026-12-27 20:00");
    check(![s isOverAt:at(@"2026-12-27 20:29")] && [s isOverAt:at(@"2026-12-27 20:31")], @"half an hour away starts a new sitting");
    check([s isOverAt:at(@"2026-12-27 18:00")], @"a clock set back does not lock the feed");
    NSData *json = [NSJSONSerialization dataWithJSONObject:[s saved] options:0 error:nil];
    SovSessionState *back = [SovSessionState stateFrom:[NSJSONSerialization JSONObjectWithData:json options:0 error:nil]];
    check([[back saved] isEqual:[s saved]], @"a sitting survives being saved");
    for (id junk in @[@"x", @[], @{@"plan": @99, @"ended": @"no", @"videos": @-4, @"tags": @[@1], @"lastSeen": [NSNull null]}, [NSNull null]]) {
        SovSessionState *j = [SovSessionState stateFrom:junk];
        check(j.videos == 0 && j.plan <= SovPlanOpen && !j.ended, @"a damaged file reads as a fresh start");
    }

    check([SovSessionTags(video(nil, @[@"FYP", @"Cooking", @"viral", @"cooking"])) isEqual:@[@"cooking"]], @"tags everybody uses are left out");
    check(SovSessionTags(nil).count == 0, @"no video, no tags");
}

static void days(void) {
    SovSessionLog *log = [SovSessionLog new];
    [log add:@"planned" on:at(@"2026-12-27 21:00")];
    [log add:@"planned" on:at(@"2026-12-28 00:30")];
    [log add:@"extra" on:at(@"2026-12-28 05:10")];
    check([log count:@"planned" from:20261227 to:20261228] == 2 && [log count:@"planned" from:20261228 to:20261228] == 1, @"sessions are counted per day");
    check([log count:@"extra" from:20261201 to:20261227] == 0 && [log count:@"passed" from:20261201 to:20261231] == 0, @"and only where they were");
    NSData *json = [NSJSONSerialization dataWithJSONObject:[log saved] options:0 error:nil];
    SovSessionLog *back = [SovSessionLog logFrom:[NSJSONSerialization JSONObjectWithData:json options:0 error:nil]];
    check([[back saved] isEqual:[log saved]], @"the days survive being saved");
    for (int i = 0; i < 500; i++) [log add:@"planned" on:[at(@"2027-01-01 12:00") dateByAddingTimeInterval:i * 86400]];
    check([log saved].count == 400, @"a bit more than a year is kept");
    check([[SovSessionLog logFrom:@{@"20261227": @[], @"x": @{@"planned": @1}, @"20261228": @"y"}] saved].count == 0, @"a damaged log reads as empty");
}

// The whole thing against a stand-in feed.
static void feed(void) {
    SovereignSession *me = [SovereignSession shared];
    AWENewFeedTableViewController *f = [AWENewFeedTableViewController new], *other = [AWENewFeedTableViewController new];
    FakePlayService *service = [FakePlayService new];
    service.context = [FakeContext new];
    service.context.container = f;
    __block double up = 1000, stays = 10; me.uptime = ^{ return up += stays; };
    void (^show)(AWEAwemeModel *) = ^(AWEAwemeModel *m) { f.currentAweme = m; [SovereignBus postShown:m]; };

    show(video(@"cat", nil));
    [me feedAppeared:f];
    check(!me.cover && !me.timer && !me.state && f.pauses == 0, @"all off: nothing happens at all");
    [me feedLeft:f];

    set(@"sov_session", @YES);
    [me feedAppeared:f];
    check([me.cover isKindOfClass:[SovSessionAskCard class]], @"it asks when For You opens");
    check([me isHolding:f] && [me isHoldingService:service] && f.pauses > 0, @"and the feed waits");
    check(![me isHolding:other] && ![me isHolding:nil] && ![me isHoldingService:nil], @"other feeds do not");
    ((SovSessionAskCard *)me.cover).onPick(SovPlanVideos, YES);
    check(!me.cover && ![me isHoldingService:service] && f.plays == 1, @"an answer starts it");
    check(me.state.videos == 1 && me.line.superview == f.view, @"the video on screen counts, and the line is there");
    check([NSUserDefaults.standardUserDefaults integerForKey:@"sov_session_last"] == SovPlanVideos, @"the choice is remembered");
    [me feedLeft:f]; [me feedAppeared:f];
    check(!me.cover, @"it does not ask again in the same sitting");
    [SovereignBus postShown:video(@"another feed", nil) forYou:NO];
    check(me.state.videos == 1, @"another feed's video does not count");
    AWEAwemeModel *cardInFeed = video(nil, nil);
    cardInFeed.itemID = @"card_4990237444_1798383758";
    show(cardInFeed);
    check(me.state.videos == 1, @"nor does a card TikTok puts between videos");

    AWEAwemeModel *ad = video(@"buy", nil); ad.isAds = YES;
    show(ad);
    [SovereignBus postBlocked:ad reason:nil where:@"on screen"];
    check(me.state.videos == 1 && me.state.blocked == 1 && me.state.commercial == 0, @"a skipped ad is not one of your ten");
    for (int i = 0; i < 9; i++) show(video(@"dog", @[@"dogs"]));
    stays = 1; for (int i = 0; i < 4; i++) show(video(@"no", nil)); check(me.state.videos == 10 && !me.cover, @"four that were left within seconds are not among them"); stays = 10;
    check(me.state.videos == 10 && !me.cover, @"ten videos play");
    int before = f.pauses;
    show(video(@"one too many", nil));
    check([me.cover isKindOfClass:[SovSessionEndCard class]] && f.pauses > before && me.state.videos == 10, @"the eleventh does not");
    check(me.line == nil && me.timer == nil, @"the line and the clock are gone");
    [me feedLeft:f];
    check([me isHolding:f], @"leaving and coming back does not lift it");
    [me feedAppeared:f];
    ((SovSessionEndCard *)me.cover).onDone();
    check(me.state.rested && [me isHolding:f], @"done leaves the feed resting");
    [me willResign]; [me didActivate];
    check([me isHolding:f], @"so does leaving the app");
    dispatch_sync(me.queue, ^{});
    me.state = nil;
    AWENewFeedTableViewController *again = [AWENewFeedTableViewController new];
    [me feedAppeared:again];
    check([me.cover isKindOfClass:[SovSessionEndCard class]] && [me isHolding:again], @"and closing TikTok");
    int plays = again.plays;
    ((SovSessionEndCard *)me.cover).onMore();
    check(!me.cover && again.plays == plays + 1 && me.state.extensions == 1, @"five more minutes plays on");
    me.state.seconds += 331;
    [me ticked];
    check(me.state.ended == SovEndExtra && me.cover, @"and ends again");
    NSInteger from = 20000101, to = 21000101;
    NSDictionary *sums = [me sessionsFrom:from to:to];
    check([sums isEqual:(@{@"planned": @1, @"passed": @1, @"extra": @1})], @"what Stats says about sessions");

    set(@"sov_session", @NO);
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.8]];
    check(!me.cover && !me.state.ended, @"switching it off lifts the card without a restart");

    me.state = [SovSessionState new];
    set(@"sov_session_night", @YES);
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:[NSDate date]];
    set(@"sov_session_cutoff", @((c.hour * 60 + c.minute + 1439) % 1440));
    BOOL night = SovSessionIsNight(c.hour * 60 + c.minute, (c.hour * 60 + c.minute + 1439) % 1440);
    [me feedAppeared:again];
    check((me.state.ended == SovEndNight) == night, @"the cutoff works on its own, without the question");
    set(@"sov_session_night", @NO);
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.8]];
    check(!me.cover, @"and lifts when it is switched off");
    [me feedLeft:again];

    // Started by hand, with every switch off.
    me.state = [SovSessionState new];
    [me feedAppeared:again];
    check(!me.cover, @"nothing asks by itself");
    [me startNow];
    check([me.cover isKindOfClass:[SovSessionAskCard class]], @"Start a session asks at once");
    ((SovSessionAskCard *)me.cover).onPick(SovPlanVideos, YES);
    again.currentAweme = video(@"x", nil);
    [SovereignBus postShown:again.currentAweme];
    [me ticked];
    check(!me.cover && me.state.plan == SovPlanVideos && me.line, @"and runs without the switch");
    [me feedLeft:again]; [me feedAppeared:again];
    check(me.state.plan == SovPlanVideos && !me.cover, @"through a look at another tab");
    int guard = 0;
    while (!me.cover && guard++ < 20) { again.currentAweme = video(@"x", nil); [SovereignBus postShown:again.currentAweme]; }
    check([me.cover isKindOfClass:[SovSessionEndCard class]] && [me isHolding:again], @"to its end");
    me.state.lastSeen = [NSDate dateWithTimeIntervalSinceNow:-3600];
    [me feedLeft:again]; me.state.lastSeen = [NSDate dateWithTimeIntervalSinceNow:-3600]; [me feedAppeared:again];
    check(!me.cover && ![SovereignManager on:@"sov_session_manual"], @"half an hour later it is over, and nothing asks again");
    [me startNow];
    ((SovSessionAskCard *)me.cover).onPick(SovPlanOpen, NO);
    check(!me.cover && ![SovereignManager on:@"sov_session_manual"], @"\"until I stop\" leaves nothing running");

    // Sovereign as a whole goes off while a card is up.
    [SovereignGuard useFolder:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    set(@"sov_session_tonight", @([NSDate date].timeIntervalSince1970 + 3600));
    me.state = [SovSessionState new];
    [me feedAppeared:again];
    check((me.cover != nil) == night, @"a cutoff for one night");
    [SovereignGuard turnOff];
    check(!me.cover && !me.state.ended, @"goes the moment Sovereign is turned off");
    [me feedLeft:again]; [me feedAppeared:again];
    check(!me.cover, @"and stays away while it is off");
    [SovereignGuard turnOn];
    check((me.cover != nil) == night, @"and is back when it is on");
    set(@"sov_session_tonight", @0);
    [me feedLeft:again]; [me feedAppeared:again];
    dispatch_sync(me.queue, ^{});
    NSDictionary *file = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[SovereignSession path]] options:0 error:nil];
    check([file[@"days"] count] == 1, @"the days are on the phone");
    [me eraseLog];
    check([[me sessionsFrom:from to:to] isEqual:(@{@"planned": @0, @"passed": @0, @"extra": @0})], @"until history is erased");
}

static UIView *find(UIView *v, NSString *cls) {
    if ([NSStringFromClass(v.class) isEqual:cls]) return v;
    for (UIView *s in v.subviews) { UIView *hit = find(s, cls); if (hit) return hit; }
    return nil;
}
static void spin(double s) { [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

// The hold, and the drags that must not reach the feed. No finger here, so the
// parts are asked directly.
static void card(void) {
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:10 minutes:15];
    s.ended = SovEndPlanned;
    SovSessionEndCard *c = [[SovSessionEndCard alloc] initWithState:s cutoff:@"" reopens:@""];
    c.frame = CGRectMake(0, 0, 393, 852);
    [c layoutIfNeeded];
    __block int more = 0;
    c.onMore = ^{ more++; };
    UIControl *hold = (UIControl *)find(c, @"SovSessionHold");
    check(hold.bounds.size.height >= 44 && hold.bounds.size.width > 200, @"the hold button is a good size");
    [hold beginTrackingWithTouch:nil withEvent:nil];
    spin(0.5);
    [hold endTrackingWithTouch:nil withEvent:nil];
    spin(0.8);
    check(more == 0, @"letting go early does nothing");
    [hold accessibilityActivate];
    spin(0.8);
    check(more == 0, @"not yet");
    spin(0.5);
    check(more == 1, @"holding for the whole second gives five more");

    UIView *above = [UIView new], *inside = find(c, @"UIScrollView");
    [above addSubview:c];
    UIPanGestureRecognizer *paging = [UIPanGestureRecognizer new];
    [above addGestureRecognizer:paging];
    UIGestureRecognizer *stop = [c valueForKey:@"stop"];
    id<UIGestureRecognizerDelegate> d = stop.delegate;
    check([d gestureRecognizer:stop shouldBeRequiredToFailByGestureRecognizer:paging] &&
          ![d gestureRecognizer:stop shouldRecognizeSimultaneouslyWithGestureRecognizer:paging], @"a drag that pages the feed waits for the card, which wins");
    UIPanGestureRecognizer *own = ((UIScrollView *)inside).panGestureRecognizer;
    check(![d gestureRecognizer:stop shouldBeRequiredToFailByGestureRecognizer:own] &&
          [d gestureRecognizer:stop shouldRecognizeSimultaneouslyWithGestureRecognizer:own], @"the card's own scrolling is left alone");
}

int main(void) { @autoreleasepool {
    // Setting HOME does not move the Documents folder on a Mac, so the test says
    // where to save itself. Otherwise one run reads what the last one left.
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"sov-session-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    method_setImplementation(class_getClassMethod([SovereignSession class], @selector(path)), imp_implementationWithBlock(^NSString *(id me) { return tmp; }));
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignSession install];
    for (NSString *key in @[@"sov_session", @"sov_session_noLine", @"sov_session_night"]) check(![SovereignManager on:key], [key stringByAppendingString:@" is off by default"]);
    check([NSUserDefaults.standardUserDefaults integerForKey:@"sov_session_videos"] == 30, @"thirty videos, unless you say otherwise: about ten minutes");
    [NSUserDefaults.standardUserDefaults setInteger:10 forKey:@"sov_session_videos"];          // ten is quicker to test
    logic();
    days();
    feed();
    card();
    dispatch_sync([SovereignSession shared].queue, ^{});
    [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
