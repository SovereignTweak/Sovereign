// Knowing when to stop: when each of the six speaks or acts, that only one of them does
// at a time, and that it all gets on with Session. tests/run.sh calm
#import "../src/SovereignCalm.h"
#import "../src/SovereignSoft.h"
#import "../src/SovereignGray.h"
#import "../src/SovereignAdvance.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEVideoModel, @property NSNumber *duration;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEVideoModel *video; @property AWEUserModel *author; @property BOOL isAds, userDigged, userFavorited; @property id photoAlbum;)

@interface AWENewFeedTableViewController : UIViewController
@property (nonatomic, strong) AWEAwemeModel *currentAweme;
@property (nonatomic) BOOL isPlaying, isCommentPanelShowing;
@property (nonatomic) int plays, pauses;
@end
@implementation AWENewFeedTableViewController
- (void)play { self.plays++; self.isPlaying = YES; }
- (void)pause { self.pauses++; self.isPlaying = NO; }
@end

@interface FakePlayer : NSObject
@property BOOL isPlaying;
@property double currentPlaybackTime, duration, playbackRate, volume;
@property AWEAwemeModel *model;
@property UIViewController *container;
@property NSMutableArray *seeks;
@end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { [self.seeks addObject:@(t)]; self.currentPlaybackTime = t; done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v { self.volume = [SovereignPlayer volume:v forService:nil]; }      // with the hook on it
- (UIImage *)currentFrameAsImage {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(720, 1280)] imageWithActions:^(UIGraphicsImageRendererContext *c) { [UIColor.brownColor setFill]; [c fillRect:CGRectMake(0, 0, 720, 1280)]; }];
}
@end

@interface SovereignSession (Test)
@property (nonatomic, strong) SovSessionState *state;
@property (nonatomic, strong) NSTimer *timer;
- (void)ticked;
- (void)willResign;
- (void)didActivate;
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(NSString *got, NSString *want) { check(got == want || [got isEqual:want], [NSString stringWithFormat:@"\"%@\"%@", want, got == want || [got isEqual:want] ? @"" : [NSString stringWithFormat:@"  but got \"%@\"", got]]); }
static void set(NSString *key, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

static SovereignCalm *C;
static SovereignSession *S;
static SovereignPlayer *P;
static AWENewFeedTableViewController *feed;
static FakePlayer *player;                    // of the video on screen
@interface SovereignCalm (Drain) @property (readonly) NSNumber *drained_; @end
@implementation SovereignCalm (Drain) - (NSNumber *)drained_ { return [self valueForKey:@"drained"]; } @end
static NSDate *now;
static double wall = 1000;                    // the player's own clock

static void clockAt(NSInteger hour, NSInteger minute) {
    now = [NSCalendar.currentCalendar dateBySettingHour:hour minute:minute second:0 ofDate:[NSDate dateWithTimeIntervalSince1970:1798383758] options:0];
}
static AWEAwemeModel *video(double seconds) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(n++).stringValue;
    m.descriptionString = @"soup";
    m.author = [AWEUserModel new];
    m.author.customID = @"noodle.nook";
    m.video = [AWEVideoModel new];
    m.video.duration = @(seconds * 1000);
    return m;
}
static void touch(void) { [[SovereignAdvance shared] touched]; }
static void pass(double seconds) { now = [now dateByAddingTimeInterval:seconds]; wall += seconds; player.currentPlaybackTime += seconds; }

// The next video comes up, the way the hooks report it.
static void arrive(AWEAwemeModel *m) {
    if (player) [P playerDidHide:(id)player];
    player = [FakePlayer new];
    player.model = m; player.duration = m.video.duration.doubleValue / 1000; player.playbackRate = 1; player.volume = 1; player.isPlaying = YES;
    player.seeks = [NSMutableArray array];
    player.container = [UIViewController new];
    if (feed) [feed addChildViewController:player.container];
    feed.currentAweme = m;
    feed.isPlaying = YES;
    [SovereignBus postShown:m];
    if (!m.photoAlbum) [P playerDidShow:(id)player];
}
static AWEAwemeModel *swipe(double seconds) { touch(); AWEAwemeModel *m = video(seconds); arrive(m); return m; }
static BOOL resting(SovCalmWhy why) { return C.card && C.card.why == why && S.cover == C.card && [S isHolding:feed]; }
static void back(void) { if (C.card) C.card.onBack(); else check(NO, @"there is no card to go back from"); }
static NSArray<NSString *> *menu(void) { return [[SovereignHub actions] valueForKey:@"title"]; }

// Everything as on the first evening.
static void fresh(void) {
    if (C.card) C.card.onBack();
    if (feed) [S feedLeft:feed];
    now = [now ?: NSDate.date dateByAddingTimeInterval:7200];      // long enough away: nothing goes on
    feed = [AWENewFeedTableViewController new];
    feed.view.frame = CGRectMake(0, 0, 393, 852);
    [S feedAppeared:feed];
    player = nil;
    S.state = [SovSessionState new];
}

static void last(void) {
    printf("\n-- my last one\n");
    clockAt(22, 0); fresh(); clockAt(23, 30);
    swipe(30);
    check([menu() containsObject:@"This is my last video"] && ![menu() containsObject:@"Keep scrolling after this video"], @"it is in the menu");
    pass(10);
    [C lastOne:feed.currentAweme];
    check(C.isLast && !resting(SovCalmLast) && feed.pauses == 0, @"the video goes on");
    same(C.line.text, @"This is your last video. Enjoy it.");
    check([menu() containsObject:@"Keep scrolling after this video"] && ![menu() containsObject:@"This is my last video"], @"and the menu has the way out");
    [P tick]; pass(17); [P tick];
    check(player.isPlaying && player.volume == 1, @"with all of its sound, three seconds before the end too");
    pass(2.9); [P tick];
    check(!player.isPlaying && resting(SovCalmLast) && !C.line, @"at the end the feed rests");
    check(feed.pauses > 0 && !C.isLast, @"and is quiet");
    same(C.card.title, @"Good night"); same(C.card.text, @"That was your last video.");
    int plays = feed.plays;
    back();
    check(!S.cover && !C.card && feed.plays == plays + 1, @"one tap goes back");
    check(!S.timer, @"and leaves no clock running");

    AWEAwemeModel *m = swipe(30);
    [C lastOne:m]; [C.line pick:0];
    check(!C.isLast && !C.line && P.sleep == SovSleepOff, @"never mind means that");
    pass(29.9); [P tick]; [C looped:(id)player];
    check(!S.cover, @"and nothing happens at the end");

    m = swipe(8);
    [C lastOne:m]; pass(2);
    swipe(20);
    check(resting(SovCalmLast), @"swiping on from the last one ends it too");
    back();
    AWEAwemeModel *photo = video(0); photo.photoAlbum = @1;
    touch(); arrive(photo);
    [C lastOne:photo];
    check(P.sleep == SovSleepOff && C.isLast, @"a photo post has no end of its own");
    swipe(20);
    check(resting(SovCalmLast), @"so the next swipe is its end");
    back();

    m = swipe(20);
    [P sleepAfterMinutes:30]; [C lastOne:m];
    check(P.sleep == SovSleepEndOfVideo, @"it takes the place of a sleep timer");
    [C notLastOne];
    check(P.sleep == SovSleepTimer && fabs(P.sleepLeft - 1800) < 5, @"and gives it back");
    [P cancelSleep]; [C lastOne:m]; [P cancelSleep];
    [C looped:(id)player];
    check(resting(SovCalmLast), @"a video that starts again has ended, whatever the timer missed");
    // Away and back.
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil]; now = [now dateByAddingTimeInterval:600]; [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(resting(SovCalmLast), @"ten minutes later it still rests");
    AWENewFeedTableViewController *old = feed;
    [S feedLeft:feed]; feed = [AWENewFeedTableViewController new]; [S feedAppeared:feed];
    check(resting(SovCalmLast) && ![S isHolding:old], @"on a new page too, if TikTok makes one");
    [S feedLeft:feed]; now = [now dateByAddingTimeInterval:3600]; [S feedAppeared:feed];
    check(!S.cover && !C.card, @"an hour later it is over");

    clockAt(14, 0);
    m = swipe(20); [C lastOne:m]; [S feedLeft:feed]; [P playerDidHide:(id)player]; [C looped:(id)player];
    check(!S.cover, @"nothing covers a feed that is not in front");
    [S feedAppeared:feed];
    check(resting(SovCalmLast), @"it waits until it is");
    same(C.card.title, @"See you later");
    back();

    // With Session: its own question comes after, never on top.
    set(@"sov_session", @YES); set(@"sov_session_videos", @10);
    m = swipe(20); [C lastOne:m]; pass(19.9); [P tick];
    check(resting(SovCalmLast), @"with Session on it rests just the same");
    [S ticked]; [S feedLeft:feed]; [S feedAppeared:feed];
    check(resting(SovCalmLast), @"and Session does not push it aside");
    back();
    check([S.cover isKindOfClass:[SovSessionAskCard class]] && !C.card, @"going back, Session asks how long");
    ((SovSessionAskCard *)S.cover).onPick(SovPlanVideos, NO);
    m = swipe(20); [C lastOne:m];
    for (int i = 0; i < 12 && !S.cover; i++) { [C notLastOne]; pass(5); m = swipe(20); }
    check([S.cover isKindOfClass:[SovSessionEndCard class]] && !C.line, @"Session ends as always");
    set(@"sov_session", @NO);
    [S feedLeft:feed]; [S feedAppeared:feed];

    m = swipe(20); [C lastOne:m]; pass(19.9); [P tick];
    [SovereignGuard useFolder:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    [SovereignGuard turnOff];
    check(!S.cover && !C.card, @"turning Sovereign off takes it all away");
    check(![menu() containsObject:@"This is my last video"], @"from the menu too");
    [SovereignGuard turnOn];
    [S feedLeft:feed]; [S feedAppeared:feed];
    check(!S.cover, @"and nothing comes back by itself");
}

// Minutes go by and videos play, with nobody there: each one three times, then the next.
static NSInteger alone(double minutes, double each) {
    NSInteger more = 0;
    NSDate *until = [now dateByAddingTimeInterval:minutes * 60];
    int plays = 0;
    double left = each;
    while ([now compare:until] == NSOrderedAscending && !S.cover) {
        double step = MIN(5, left);
        pass(step); left -= step;
        [C tick];
        if (left > 0 || S.cover) continue;
        left = each;
        player.currentPlaybackTime = 0;
        [C looped:(id)player];
        if (++plays % 3 == 0) { arrive(video(each)); more++; }
    }
    return more;
}
static id kept(NSString *key) {
    spin(0.2);
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSData *d = [NSData dataWithContentsOfFile:[docs stringByAppendingPathComponent:@"Sovereign/calm.json"]];
    return d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil][key] : nil;
}
static NSDictionary *stored(void) { return kept(@"asleep"); }
static UIView *find(UIView *v, BOOL (^is)(UIView *)) {
    if (is(v)) return v;
    for (UIView *s in v.subviews) { UIView *hit = find(s, is); if (hit) return hit; }
    return nil;
}
static UIButton *button(UIView *in, NSString *title) {
    return (UIButton *)find(in, ^BOOL(UIView *v) { return [v isKindOfClass:UIButton.class] && !v.hidden && [((UIButton *)v).configuration.title isEqual:title]; });
}

static void asleep(void) {
    printf("\n-- you fell asleep here\n");
    clockAt(22, 0); fresh(); clockAt(23, 40);
    AWEAwemeModel *here = swipe(20);
    pass(3); touch(); [C tick];
    NSInteger more = alone(19, 20);
    check(!S.cover && C.depth == 0 && player.volume == 1 && more > 10, @"for 19 minutes nothing happens");
    more += alone(1.5, 20);
    check(C.depth > 0 && C.depth < 1 && player.volume < 1 && player.volume > 0, @"then it starts to go quiet");
    double before = C.depth;
    touch();
    check(before > 0 && C.depth == 0 && player.volume == 1, @"a touch brings all of it back at once");
    here = player.model;
    more = alone(22, 20);
    check(resting(SovCalmAsleep) && C.card.isDark && !feed.isPlaying, @"nobody there: it stops, and the screen is black");
    check(find(C.card, ^BOOL(UIView *v) { return v.isAccessibilityElement && [v.accessibilityLabel isEqual:@"Your feed is taking a break"]; }) != nil, @"with nothing to read on it");
    NSDictionary *d = stored();
    check([d[@"item"] isEqual:here.itemID] && [d[@"handle"] isEqual:@"noodle.nook"] && [d[@"videos"] integerValue] == more, @"where that was is kept: the last video somebody touched");
    check(fabs([d[@"to"] doubleValue] - [d[@"from"] doubleValue] - 21 * 60) < 15, @"and how long it ran");
    spin(0.7);
    check(C.depth == 1, @"the shade stays with it: the tabs and open comments lie around the card");
    pass(120);
    C.card.onStir();
    check(!S.cover && feed.isPlaying && !stored(), @"touched two minutes later: you were awake, it just goes on");
    [C tick];
    check(C.depth == 0 && ![C valueForKey:@"shade"] && player.volume == 1, @"in full light, with sound");

    here = swipe(20);
    more = alone(22, 20);
    check(resting(SovCalmAsleep), @"(asleep again)");
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil]; now = [now dateByAddingTimeInterval:7 * 3600]; [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(resting(SovCalmAsleep) && !C.card.isDark, @"in the morning it says so");
    same(C.card.title, @"You fell asleep here");
    check([C.card.text hasSuffix:[NSString stringWithFormat:@"TikTok played %ld more videos in 21 minutes, and then Sovereign paused it.", (long)more]], C.card.text);
    check(button(C.card, @"Go back to that video") && button(C.card, @"Start with a new video"), @"and offers to go back there");
    check(find(C.card, ^BOOL(UIView *v) { return [v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image.size.height == 480; }) != nil, @"with a picture of it");
    back();
    check(!S.cover && feed.isPlaying && !stored(), @"or not, and then it is forgotten");

    // TikTok was closed in the night.
    clockAt(23, 40); fresh(); clockAt(23, 45);
    here = swipe(20);
    alone(22, 20);
    d = stored();
    C = [SovereignCalm new];
    C.clock = ^{ return now; }; S.uptime = ^{ return now.timeIntervalSinceReferenceDate; };
    [C setValue:[SovCalmSleep sleepFrom:d] forKey:@"sleep"];
    check([[C valueForKey:@"sleep"] isKindOfClass:SovCalmSleep.class], @"it survives being saved");
    C = [SovereignCalm shared];
    [C setValue:nil forKey:@"card"]; [C setValue:nil forKey:@"sleep"]; [C setValue:nil forKey:@"picture"]; [C setValue:@NO forKey:@"opened"];
    feed = [AWENewFeedTableViewController new]; feed.currentAweme = video(5);
    now = [now dateByAddingTimeInterval:8 * 3600];
    [S feedAppeared:feed];
    check(resting(SovCalmAsleep) && !C.card.isDark && C.card.onThere, @"opened new in the morning, it knows");
    check(find(C.card, ^BOOL(UIView *v) { return [v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image.size.height == 480; }) != nil, @"the picture too");
    back();
    for (id junk in @[@"x", @[], @{}, @{@"item": @7, @"from": @1, @"to": @2}, @{@"item": @"1", @"from": @5, @"to": @2}, @{@"item": @"1", @"from": NSNull.null}]) if ([SovCalmSleep sleepFrom:junk]) check(NO, @"a damaged file is no file");

    // One video that repeats, and whose it is.
    set(@"sov_calm_asleepAfter", @10);
    clockAt(23, 40); fresh(); clockAt(23, 45);
    here = swipe(30);
    for (int i = 0; i < 24 && !S.cover; i++) { pass(30); [C tick]; [C looped:(id)player]; for (int k = 0; k < 6 && [C depth] > 0 && !S.cover; k++) { pass(10); [C tick]; } }
    check(resting(SovCalmAsleep), @"one video that repeats counts too, and the minutes can be chosen");
    [C.card wake];
    check([C.card.text containsString:@"This video kept playing for 1"] && !button(C.card, @"Go back to that video") && button(C.card, @"Back to my feed"), C.card.text);
    back();
    set(@"sov_calm_asleepAfter", nil);

    // When it must leave you alone.
    clockAt(13, 0); fresh(); clockAt(14, 0);
    swipe(20); alone(40, 20);
    check(!S.cover && C.depth == 0, @"not in the afternoon");
    clockAt(23, 0); fresh(); clockAt(23, 40);
    swipe(3600);
    for (int i = 0; i < 600; i++) { pass(5); [C tick]; }
    check(!S.cover && C.depth == 0, @"not in the middle of a long video");
    swipe(20); pass(5); [P sleepAfterMinutes:60];
    for (int i = 0; i < 300; i++) { pass(5); [C tick]; if (i % 4 == 0) [C looped:(id)player]; [P tick]; }
    check(!S.cover && C.depth == 0 && P.sleep == SovSleepTimer, @"not while a sleep timer of your own runs");
    for (int i = 0; i < 480 && !S.cover; i++) { pass(5); [C tick]; if (i % 4 == 0) [C looped:(id)player]; [P tick]; }
    check(resting(SovCalmAsleep), @"but when that one stops the video, it is where you fell asleep");
    back();
    swipe(20); [P sleepAfterMinutes:1];
    for (int i = 0; i < 14; i++) { pass(5); touch(); [C tick]; [P tick]; }
    check(!S.cover && !stored(), @"unless you were there");
    set(@"sov_calm_asleep", @NO);
    swipe(20); alone(40, 20);
    check(!S.cover && ![C valueForKey:@"timer"], @"switched off, there is not even a clock");
    set(@"sov_calm_asleep", nil);
    swipe(20); alone(10, 20); now = [now dateByAddingTimeInterval:3000]; [C tick];
    check(C.depth == 0, @"time that iOS had TikTok frozen is not sleep");

    // Somewhere else: a video from a profile.
    clockAt(23, 0); fresh(); clockAt(23, 40);
    swipe(20); [S feedLeft:feed];
    AWENewFeedTableViewController *was = feed; feed = nil;
    AWEAwemeModel *m = video(20);
    [P playerDidHide:(id)player]; player = [FakePlayer new]; player.model = m; player.duration = 20; player.playbackRate = 1; player.isPlaying = YES; player.volume = 1; player.seeks = [NSMutableArray array];
    [P playerDidShow:(id)player];
    for (int i = 0; i < 300 && player.isPlaying; i++) { pass(5); [C tick]; if (i % 4 == 0) [C looped:(id)player]; }
    check(!player.isPlaying && C.depth == 1 && !S.cover, @"on a profile it goes quiet and dark as well");
    pass(600); touch();
    check(C.depth == 0 && player.volume == 1, @"until a touch");
    feed = was;
    now = [now dateByAddingTimeInterval:3600]; [S feedAppeared:feed];
    check(resting(SovCalmAsleep) && !C.card.isDark && [stored()[@"item"] isEqual:m.itemID], @"and For You tells where that was");
    back();
}

static void ticks(double seconds) { for (double t = 0; t < seconds; t += 5) { pass(5); touch(); [C tick]; } }
static BOOL near(double a, double b) { return fabs(a - b) < 0.02; }

static void dusk(void) {
    printf("\n-- fade out at bedtime\n");
    clockAt(21, 0); fresh(); clockAt(23, 10);
    swipe(30); ticks(300);
    check(C.depth == 0 && player.volume == 1 && ![C holdsNight], @"off until it is chosen");
    set(@"sov_calm_fade", @YES);
    clockAt(21, 0); fresh(); clockAt(22, 50);
    swipe(30); ticks(595);
    check(C.depth == 0, @"nothing before bedtime");
    ticks(15);
    check(C.depth > 0 && C.depth < 0.02, @"then it begins");
    ticks(595);
    check(near(C.depth, 0.5) && near(player.volume, 0.25), @"half way after ten of twenty minutes, sound and all");
    check(!S.cover && !C.line && feed.isPlaying, @"without a word, and swiping does not bring the light back");
    AWEAwemeModel *m = video(30);
    FakePlayer *coming = [FakePlayer new];
    coming.model = m; coming.volume = 1; coming.playbackRate = 1; coming.duration = 30; coming.container = [UIViewController new];
    [feed addChildViewController:coming.container];
    [P playerWillShow:(id)coming];
    check(near(coming.volume, player.volume), @"the next video does not start loud");
    // The tap.
    UITapGestureRecognizer *tap = [C valueForKey:@"tap"];
    check(tap.enabled && tap.view == feed.view, @"now a tap means light");
    check([tap.delegate gestureRecognizer:tap shouldBeRequiredToFailByGestureRecognizer:[UITapGestureRecognizer new]] &&
          ![tap.delegate gestureRecognizer:tap shouldBeRequiredToFailByGestureRecognizer:[UIPanGestureRecognizer new]], @"TikTok's own taps wait for it, swipes do not");
    BOOL (^on)(double, double) = ^(double x, double y) { return ((BOOL (*)(id, SEL, CGPoint, CGSize))[SovereignCalm methodForSelector:NSSelectorFromString(@"isVideo:in:")])(SovereignCalm.class, NSSelectorFromString(@"isVideo:in:"), CGPointMake(x, y), CGSizeMake(393, 852)); };
    check(on(180, 400) && !on(360, 500) && !on(100, 700) && !on(200, 70), @"on the video, not on its buttons, its caption or the tabs");
    [C performSelector:NSSelectorFromString(@"p_tapped")];
    check(C.depth == 0 && player.volume == 1, @"there is light");
    check(tap.enabled, @"the same finger does not reach TikTok as a tap");
    spin(0.8);
    check(!tap.enabled, @"and the next one does");
    ticks(595);
    check(C.depth == 0, @"for ten minutes");
    ticks(305);
    check(near(C.depth, 0.5), @"then it goes on with what was left");
    ticks(310);
    check(resting(SovCalmBedtime), @"and at the end the feed rests");
    same(C.card.title, @"Good night"); same(C.card.text, @"It\u2019s past 11:00\u202fPM.");
    spin(0.7);
    check(C.depth == 0 && player.volume == 1, @"the card is not dimmed");
    back(); [C tick];
    check(!S.cover && C.depth == 0, @"going back there is light again");
    ticks(600); ticks(150);
    check(near(C.depth, 0.5), @"for a while");

    [S feedLeft:feed]; [C tick];
    check(C.depth == 0, @"nothing but For You gets dark");
    [S feedAppeared:feed]; [C tick];
    check(near(C.depth, 0.5), @"and it is still as late as before");
    now = [now dateByAddingTimeInterval:6 * 3600]; [C tick];
    check(C.depth == 0, @"in the morning it is over");

    // Asleep by then.
    clockAt(21, 0); fresh(); clockAt(22, 55);
    swipe(20); alone(40, 20);
    check(resting(SovCalmAsleep), @"with nobody there it is where you fell asleep, not just bedtime");
    back();

    // Five more minutes of a session that was hours ago are not tonight's.
    clockAt(21, 0); fresh(); clockAt(22, 59);
    swipe(30); ticks(300); S.state.extensions = 1;
    [C lastOne:player.model]; swipe(30);
    check(resting(SovCalmLast), @"(resting)");
    back(); ticks(590);
    check(C.depth == 0, @"light for ten minutes, whatever Session did earlier");

    // Session ended the feed while somebody slept.
    set(@"sov_session", @YES);
    clockAt(21, 0); fresh(); clockAt(22, 10);
    [S feedLeft:feed]; [S feedAppeared:feed];
    ((SovSessionAskCard *)S.cover).onPick(SovPlanVideos, NO);
    swipe(80); S.state.limitVideos = S.state.videos + 3;
    m = player.model;
    alone(60, 80);
    check([S.cover isKindOfClass:SovSessionEndCard.class] && !C.card && [stored()[@"item"] isEqual:m.itemID], @"when Session is first, its card stays and where you slept is kept");
    spin(0.7); pass(60); touch();
    check(!stored(), @"until somebody touches it a minute later");
    set(@"sov_session", @NO); [S feedLeft:feed]; [S feedAppeared:feed];

    // Session's own cutoff. It asks the real clock, so bedtime is a minute ago.
    [S feedLeft:feed];
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:NSDate.date];
    NSInteger minute = c.hour * 60 + c.minute, before = (minute + 1439) % 1440;
    if (SovSessionIsNight(minute, before)) {
        set(@"sov_session_cutoff", @(before)); set(@"sov_session_night", @YES);
        now = [NSDate.date dateByAddingTimeInterval:-600]; fresh();
        now = NSDate.date;
        [S feedLeft:feed]; [C setValue:nil forKey:@"leftAt"]; [C setValue:@NO forKey:@"opened"]; [C setValue:@NO forKey:@"early"];
        S.state = [SovSessionState new];
        [S feedAppeared:feed];
        check([S.cover isKindOfClass:SovSessionEndCard.class], @"opened after the cutoff, Session rests the feed as it always did");
        S.state = [SovSessionState new]; [C setValue:@YES forKey:@"early"];
        [S feedLeft:feed]; [S feedAppeared:feed]; swipe(30); [S ticked]; [C tick];
        check(!S.cover && [C holdsNight], @"open since before, it gets dark first");
        ticks(600); [S ticked];
        check(near(C.depth, 0.5) && !S.cover, @"Session waits");
        [C performSelector:NSSelectorFromString(@"p_tapped")];
        check(C.depth == 0, @"a tap still gives light");
        ticks(590); [S ticked];
        check(C.depth > 0.9 && !S.cover, @"but the end does not move");
        ticks(15); swipe(30);
        check([S.cover isKindOfClass:SovSessionEndCard.class] && !C.card, @"and then Session has the last word");
        ((SovSessionEndCard *)S.cover).onMore();
        ticks(150);
        check(near(C.depth, 0.5) && !S.cover, @"five more minutes go down slowly as well");
        [C performSelector:NSSelectorFromString(@"p_tapped")];
        check(C.depth == 0, @"with a tap for light");
        S.state.seconds += 301; ticks(160); swipe(30);
        check([S.cover isKindOfClass:SovSessionEndCard.class], @"and end where Session ends them");
        set(@"sov_session_night", @NO); set(@"sov_session_cutoff", nil);
        [S feedLeft:feed]; [S feedAppeared:feed];
    } else printf("--    Session's cutoff not tried: it is just after five\n");
    set(@"sov_calm_fade", @NO);
    [C tick];
    check(C.depth == 0, @"switched off, it is light");
}

// n videos, each left after that many seconds.
static void leave(int n, double after) { for (int i = 0; i < n; i++) { swipe(30); pass(after); } }

static void dull(void) {
    printf("\n-- nothing good is coming\n");
    check(SovCalmMany(0, 0) == 7 && SovCalmMany(50, 99) == 7, @"somebody new: seven in a row are many");
    check(SovCalmMany(200, 1000) == 6 && SovCalmMany(500, 1000) == 7 && SovCalmMany(700, 1000) == 13 && SovCalmMany(980, 1000) == 20, @"the more somebody skips, the more it takes");
    clockAt(13, 0); fresh(); clockAt(14, 0); [C setValue:nil forKey:@"quietUntil"];
    swipe(30); pass(20);
    leave(7, 1);
    check(!C.line, @"seven skips: the seventh is not over yet");
    AWEAwemeModel *m = swipe(30);
    same(C.line.text, @"You\u2019ve been skipping a lot of videos. Want to stop scrolling?");
    check(button(C.line, @"Stop scrolling") && button(C.line, @"Keep scrolling"), @"with two ways to go");
    check(feed.isPlaying && ![S isHolding:feed], @"and nothing in the way");
    pass(1); swipe(30);
    check(C.line != nil, @"it can be read by somebody who goes on fast");
    [C.line pick:1];
    check(!C.line && !S.cover, @"keep going");
    leave(60, 1);
    check(!C.line && [kept(@"quiet") doubleValue] > now.timeIntervalSince1970 + 5000, @"and it does not ask again, not after a restart either");
    now = [now dateByAddingTimeInterval:89 * 60]; leave(3, 1);
    check(!C.line, @"for an hour and a half");
    now = [now dateByAddingTimeInterval:120]; [C performSelector:NSSelectorFromString(@"p_startOver")];
    swipe(30); pass(1); leave(6, 1); swipe(30);
    check(C.line != nil, @"later it may");
    [C.line pick:0];
    check(resting(SovCalmDull), @"stop here");
    same(C.card.title, @"See you later"); same(C.card.text, @"There\u2019ll be better videos later.");
    back();

    void (^again)(void) = ^{ fresh(); clockAt(23, 20); swipe(30); pass(20); [C performSelector:@selector(hush)]; [C setValue:nil forKey:@"quietUntil"]; };
    again(); leave(7, 1); swipe(30);
    same(C.line.text, @"You\u2019ve been skipping a lot of videos. Want to stop scrolling for tonight?");
    [C.line pick:-1]; pass(60);
    now = [now dateByAddingTimeInterval:40 * 60]; leave(9, 1);
    check(!C.line, @"put away is an answer too, for a good while");

    again(); leave(4, 1); swipe(30); pass(12); leave(4, 1); swipe(30);
    check(!C.line, @"one they stayed with starts it over");
    again(); leave(4, 1); m = swipe(30); m.userDigged = YES; pass(1); leave(4, 1); swipe(30);
    check(!C.line, @"so does one they liked in passing");
    again(); leave(4, 1); touch(); arrive(m); pass(1); leave(4, 1); swipe(30);
    check(!C.line, @"and going back to one");
    again();
    for (int i = 0; i < 12; i++) { m = video(30); m.isAds = YES; if (i == 0) touch(); arrive(m); [SovereignBus postBlocked:m reason:nil where:@"on screen"]; pass(0.5); }
    swipe(30);
    check(!C.line, @"what Sovereign skips is not counted");
    again(); feed.isCommentPanelShowing = YES; leave(7, 1); swipe(30);
    check(!C.line, @"not over open comments");
    pass(1); feed.isCommentPanelShowing = NO; swipe(30);
    check(C.line != nil, @"but as soon as they are closed");
    [C.line pick:-1];
    again(); set(@"sov_calm_dull", @NO); leave(9, 1);
    check(!C.line, @"switched off, not a word");
    set(@"sov_calm_dull", @YES);

    // What is usual comes from the journal.
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal"];
    SovereignJournal *j = [SovereignJournal shared];
    for (int i = 0; i < 200; i++) [j write:@{@"item": @(900 + i).stringValue, @"seconds": @(i % 10 < 7 ? 1.5 : 20), @"times": @1, @"at": [now dateByAddingTimeInterval:-86400 * (i % 9)], @"elsewhere": @0}];
    for (int i = 0; i < 300; i++) [j write:@{@"item": @(5000 + i).stringValue, @"seconds": @40, @"times": @1, @"at": [now dateByAddingTimeInterval:-86400 * 60], @"elsewhere": @0}];
    [C setValue:nil forKey:@"askedAt"];
    [S feedLeft:feed]; [S feedAppeared:feed]; spin(1);
    check([[C valueForKey:@"many"] integerValue] == 13, @"somebody who skipped seven of ten this month gets thirteen");
    [C setValue:@7 forKey:@"many"];
}

static void good(void) {
    printf("\n-- end on a good one\n");
    void (^at)(int, int) = ^(int hour, int minute) { clockAt(hour, minute); now = [now dateByAddingTimeInterval:-7200]; fresh(); clockAt(hour, minute); swipe(60); pass(5); swipe(60); pass(5); [C performSelector:@selector(hush)]; [C setValue:nil forKey:@"quietUntil"]; };
    at(15, 0);
    swipe(30); pass(30); [C looped:(id)player];
    check(!C.line, @"not in the afternoon");
    at(23, 20);
    swipe(30); pass(12); swipe(30);
    check(!C.line, @"late, but that one was left half way");
    pass(30); [C looped:(id)player];
    same(C.line.text, @"That was a good video to end on. Want to stop scrolling?");
    check(feed.isPlaying && ![C.line hitTest:CGPointMake(30, 20) withEvent:nil], @"the video goes on, and a swipe over the words is for the feed");
    [C.line pick:0];
    check(resting(SovCalmGood), @"stop here, and it is right there that it stops");
    same(C.card.text, @"That was a good video to end on.");
    back(); [C looped:(id)player];
    check(!C.line, @"back again, it does not ask again");

    at(23, 20);
    AWEAwemeModel *m = swipe(30); pass(8); m.userDigged = YES; pass(2); swipe(30);
    check(C.line != nil, @"after one they liked, on the way to the next");
    swipe(30);
    check(!C.line, @"a swipe is an answer");
    m = swipe(30); m.userFavorited = YES; pass(5); swipe(30);
    check(!C.line, @"and it holds for a while");
    at(23, 20);
    swipe(30); pass(29);
    m = video(30); m.isAds = YES; touch(); arrive(m); [SovereignBus postBlocked:m reason:nil where:@"on screen"];
    pass(0.4); arrive(video(30));
    check(C.line != nil, @"an ad that Sovereign skips in between is not an answer");
    at(23, 20);
    m = swipe(30); pass(5); m.userFavorited = YES; swipe(30);
    check(C.line != nil, @"saved counts too");
    at(23, 20);
    m = video(30); m.userDigged = YES; touch(); arrive(m); pass(5); swipe(30);
    check(!C.line, @"liked long ago does not");
    at(23, 20);
    swipe(6); pass(6); [C looped:(id)player];
    check(!C.line, @"six seconds to the end say nothing");
    at(22, 50);
    swipe(30); pass(28); swipe(30);
    check(C.line != nil, @"a few minutes before bedtime is late enough");
    at(23, 20); set(@"sov_calm_good", @NO);
    swipe(30); pass(28); swipe(30);
    check(!C.line, @"switched off, not a word");
    set(@"sov_calm_good", @YES);
    at(23, 20);
    swipe(30); pass(4);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil]; now = [now dateByAddingTimeInterval:300]; [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    pass(1); swipe(30);
    check(!C.line, @"five minutes in another app are not watching to the end");

    // Near a limit of Session, at any hour.
    clockAt(13, 0); fresh(); clockAt(15, 0); [C setValue:nil forKey:@"quietUntil"];
    set(@"sov_session", @YES);
    [S feedLeft:feed]; [S feedAppeared:feed];
    ((SovSessionAskCard *)S.cover).onPick(SovPlanVideos, NO);
    for (int i = 0; i < 5; i++) { swipe(30); pass(29); }
    check(!C.line && !S.cover, @"in the middle of a session nothing is said");
    for (int i = 0; i < 4 && !C.line; i++) { swipe(30); pass(29); [C looped:(id)player]; }
    check(C.line != nil && !S.cover && S.state.limitVideos - S.state.videos <= 2, @"with two videos to go it is");
    for (int i = 0; i < 5 && !S.cover; i++) { swipe(30); pass(29); }
    check([S.cover isKindOfClass:SovSessionEndCard.class] && !C.line, @"and at the limit there is Session's card, and no line on it");
    set(@"sov_session", @NO);
    [S feedLeft:feed]; [S feedAppeared:feed];
}

// With the hook that says a video is about to scroll in.
static AWEAwemeModel *scroll(AWEAwemeModel *m) {
    FakePlayer *old = player;
    FakePlayer *p = [FakePlayer new];
    p.model = m; p.duration = m.video.duration.doubleValue / 1000; p.playbackRate = 1; p.volume = 1; p.isPlaying = YES; p.seeks = [NSMutableArray array];
    p.container = [UIViewController new];
    [feed addChildViewController:p.container];
    [P playerWillShow:(id)p]; [C willShow:(id)p];
    touch();
    if (old) { [P playerDidHide:(id)old]; [C gone:(id)old]; }
    player = p;
    feed.currentAweme = m;
    [SovereignBus postShown:m];
    [P playerDidShow:(id)p];
    return m;
}
static SovCalmVeil *veil(void) { return [SovCalmVeil on:player.container]; }

static void slow(void) {
    printf("\n-- a slower feed\n");
    BOOL grows = YES;
    for (int i = 1; i < 60; i++) grows = grows && SovCalmWait(i + 1) >= SovCalmWait(i);
    check(SovCalmWait(1) == 0.3 && grows && SovCalmWait(500) == 4 && SovCalmWait(0) == 0, @"it grows slowly, up to four seconds");
    clockAt(21, 0); fresh(); clockAt(23, 30);
    AWEAwemeModel *m = scroll(video(30));
    m = scroll(video(30));
    check(!veil() && player.volume == 1, @"off until it is chosen");
    set(@"sov_calm_slow", @YES);
    clockAt(20, 0); fresh(); clockAt(21, 30);
    scroll(video(30)); scroll(video(30));
    check(!veil(), @"not before bedtime");
    clockAt(21, 0); fresh(); clockAt(23, 30);
    AWEAwemeModel *first = scroll(video(30));
    check(!veil(), @"what is there when you come is there");
    AWEAwemeModel *second = scroll(video(30));
    check(veil() && player.volume == 0 && !veil().userInteractionEnabled, @"the next one is not there yet, and touches go through");
    check(!S.cover && !C.line && player.isPlaying, @"nothing is blocked");
    player.currentPlaybackTime = 0.4;
    spin(0.6);
    check(!veil() && player.volume == 1 && player.seeks.count == 1 && player.currentPlaybackTime == 0, @"a moment later it starts, from its beginning");
    scroll(first);
    check(!veil() && player.volume == 1, @"going back is at once");
    scroll(second);
    check(!veil(), @"and so is coming back from there");
    for (int i = 0; i < 40; i++) scroll(video(30));
    check([[C valueForKey:@"waited"] doubleValue] == 4, @"after forty more it is four seconds");
    FakePlayer *left = player; SovCalmVeil *over = veil();
    scroll(video(30));
    check(left.volume == 1 && over && ![SovCalmVeil on:left.container], @"moving on before it came leaves nothing behind");
    scroll(video(2));
    check(fabs([[C valueForKey:@"waited"] doubleValue] - 1.3) < 0.01, @"a video of two seconds is not over before it began");
    set(@"sov_calm_fade", @YES);
    [C setValue:[now dateByAddingTimeInterval:-600] forKey:@"fadeFrom"]; [C setValue:@1200 forKey:@"fadeOver"]; [C tick];
    check(player.volume == 0 && near(C.depth, 0.5), @"getting dark does not make it heard");
    spin(1.6);
    check(near(player.volume, 0.25), @"and when it comes it is as quiet as the rest");
    set(@"sov_calm_fade", @NO); [C tick];
    m = scroll(video(30)); [veil() lift];
    AWEAwemeModel *photo = video(0); photo.photoAlbum = @1; touch(); arrive(photo);
    check(!veil() && [[C valueForKey:@"waited"] doubleValue] == 0, @"a photo post comes at once");
    scroll(video(30));
    now = [now dateByAddingTimeInterval:6 * 3600]; scroll(video(30)); scroll(video(30));
    check(!veil(), @"in the morning they come as always");
    clockAt(23, 30); scroll(video(30));
    check([[C valueForKey:@"waited"] doubleValue] < 0.31, @"and the next night begins gently again");
    set(@"sov_calm_slow", @NO);
    scroll(video(30));
    check(!veil(), @"switched off, nothing waits");
}

static void each(UIView *v, void (^with)(UIView *)) { if (v.hidden) return; with(v); for (UIView *s in v.subviews) each(s, with); }
// Nothing cut off, nothing on top of something else, everything big enough to touch.
static void fits(UIView *v, NSString *name) {
    [v layoutIfNeeded];
    NSMutableArray<UIView *> *buttons = [NSMutableArray array], *labels = [NSMutableArray array];
    each(v, ^(UIView *x) {
        if ([x isKindOfClass:UIButton.class]) [buttons addObject:x];
        else if ([x isKindOfClass:UILabel.class] && ((UILabel *)x).text.length) {
            for (UIView *up = x.superview; up; up = up.superview) if ([up isKindOfClass:UIButton.class]) return;
            [labels addObject:x];
        }
    });
    BOOL ok = buttons.count > 0 && labels.count > 0;
    for (UIButton *b in buttons) {
        CGRect f = [b convertRect:b.bounds toView:v];
        CGSize want = [b.titleLabel.text sizeWithAttributes:@{NSFontAttributeName: b.titleLabel.font}];
        if (f.size.height < 43.9 || !CGRectContainsRect(CGRectInset(v.bounds, -0.5, -0.5), f) || want.width > f.size.width) { ok = NO; printf("      %s: button %s %s\n", name.UTF8String, b.titleLabel.text.UTF8String, NSStringFromCGRect(f).UTF8String); }
    }
    for (UILabel *l in labels) {
        CGRect f = [l convertRect:l.bounds toView:v];
        CGFloat want = [l sizeThatFits:CGSizeMake(f.size.width, 10000)].height;
        BOOL hit = NO;
        for (UIView *o in [labels arrayByAddingObjectsFromArray:buttons]) if (o != l && CGRectIntersectsRect(CGRectInset(f, 0, 0.5), CGRectInset([o convertRect:o.bounds toView:v], 0, 0.5))) hit = YES;
        if (want > f.size.height + 0.6 || hit || f.origin.x < 11.5 || CGRectGetMaxX(f) > v.bounds.size.width - 11.5) { ok = NO; printf("      %s: %s %s wants %.0f\n", name.UTF8String, l.text.UTF8String, NSStringFromCGRect(f).UTF8String, want); }
    }
    check(ok, name);
}

static void looks(void) {
    printf("\n-- how it is laid out\n");
    SovCalmSleep *sleep = [SovCalmSleep new];
    sleep.item = @"1"; sleep.handle = @"noodle.nook"; sleep.caption = @"The broth takes nine hours and it is worth every one of them, and this is a caption that goes on for longer than two lines of a small phone. Part 4";
    sleep.from = NSDate.date; sleep.to = [NSDate dateWithTimeIntervalSinceNow:1260]; sleep.videos = 34;
    UIImage *picture = [[FakePlayer new] currentFrameAsImage];
    for (NSValue *size in @[@(CGSizeMake(375, 667)), @(CGSizeMake(440, 956))]) {
        CGSize s = size.CGSizeValue;
        for (int why = SovCalmLast; why <= SovCalmBedtime; why++) {
            SovCalmCard *c = [[SovCalmCard alloc] initWithWhy:why night:why % 2 bedtime:@"11:00 PM"];
            c.frame = (CGRect){CGPointZero, s};
            fits(c, [NSString stringWithFormat:@"%@ %@ (%.0f wide)", c.title, c.text, s.width]);
        }
        for (int i = 0; i < 3; i++) {
            SovCalmCard *c = [[SovCalmCard alloc] initWithSleep:sleep picture:i ? picture : nil here:i == 2];
            c.frame = (CGRect){CGPointZero, s};
            [c wake]; spin(1);
            fits(c, [NSString stringWithFormat:@"You fell asleep here, %@ (%.0f wide)", @[@"no picture", @"picture", @"same video"][i], s.width]);
        }
        for (NSArray *l in @[@[@"This is your last video. Enjoy it.", @[@"Never mind"]], @[@"You\u2019ve been skipping a lot of videos. Want to stop scrolling?", @[@"Stop scrolling", @"Keep scrolling"]]]) {
            SovCalmLine *line = [[SovCalmLine alloc] initWithText:l[0] buttons:l[1] picked:nil];
            line.frame = CGRectMake(0, 0, s.width - 88, 300); [line layoutIfNeeded];       // small phones put the answers below each other
            CGFloat h = [line systemLayoutSizeFittingSize:CGSizeMake(s.width - 88, 0) withHorizontalFittingPriority:1000 verticalFittingPriority:50].height;
            line.frame = CGRectMake(0, 0, s.width - 88, h);
            fits(line, l[0]);
            check(h < (s.width < 350 ? 210 : 150), [NSString stringWithFormat:@"%.0f pt high: the video is still there", h]);
        }
    }
    UINavigationController *nav = (UINavigationController *)[SovCalmBedtimeSheet sheetThen:nil];
    UIView *pick = nav.topViewController.view;
    pick.frame = CGRectMake(0, 0, 375, 420);
    [pick layoutIfNeeded];
    check(find(pick, ^BOOL(UIView *v) { return [v isKindOfClass:UIDatePicker.class] && v.bounds.size.height > 100; }) != nil, @"the bedtime wheel has room");
    for (NSString *t in @[@"This is your last video. Enjoy it.", @"You\u2019ve been skipping a lot of videos. Want to stop scrolling for tonight?", @"That was a good video to end on. Want to stop scrolling?", @"That was your last video.", @"There\u2019ll be better videos later."]) if (t.length > 85) check(NO, @"three lines at most");
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignSession install]; [SovereignPlayer install]; [SovereignCalm install];
    set(@"sov_calm_dull", @YES); set(@"sov_calm_good", @YES);          // off until the first run asks
    C = [SovereignCalm shared]; S = [SovereignSession shared]; P = [SovereignPlayer shared];
    C.clock = ^{ return now; }; S.uptime = ^{ return now.timeIntervalSinceReferenceDate; };
    P.clock = ^{ return wall; };
    last();
    asleep();
    dusk();
    dull();
    good();
    slow();
    looks();
    // --- drain the color ---
    printf("\n-- drain the color\n");
    set(@"sov_calm_drain", @YES); set(@"sov_calm_drainAfter", @10);
    check(SovCalmDrain(10, 10) == 0 && near(SovCalmDrain(11, 10), 0.1) && near(SovCalmDrain(15, 10), 0.5) && SovCalmDrain(20, 10) == 1 && SovCalmDrain(90, 10) == 1 && SovCalmDrain(9, 0) == 0, @"color for ten, drained over ten more");
    check(SovCalmDrainEnd(10, 0) == 25 && SovCalmDrainEnd(10, 1) == 40 && SovCalmDrainEnd(10, 2) == 25, @"and five in gray, twenty after going back once");
    fresh();
    for (int k = 0; k < 10; k++) { swipe(20); pass(5); }
    check([SovereignGray amount] == 0, @"ten videos in full color");
    swipe(20); check(near([SovereignGray amount], 0.1), @"then a little goes");
    AWEAwemeModel *seen = feed.currentAweme; pass(5); AWEAwemeModel *next = swipe(20); double had = [SovereignGray amount];
    touch(); arrive(seen); check(near([SovereignGray amount], had), @"going back costs nothing");
    pass(5); touch(); arrive(next); pass(5);
    AWEAwemeModel *ad = swipe(20); [SovereignBus postBlocked:ad reason:nil where:@"on screen"];
    check(near([SovereignGray amount], had), @"and neither does one that Sovereign skipped");
    for (int k = 0; k < 4; k++) { pass(5); swipe(20); }
    double half = [SovereignGray amount];
    [S feedLeft:feed]; spin(0.8);
    check([SovereignGray amount] == 0, @"on a profile or in messages there is color");
    pass(60); [S feedAppeared:feed]; spin(0.3);
    check(near([SovereignGray amount], half), @"back in a minute, it is as gray as it was");
    for (int k = 0; k < 40 && !S.cover; k++) { pass(5); swipe(20); }
    check(resting(SovCalmDrained) && [C.drained_ integerValue] == 26, [NSString stringWithFormat:@"after 25 the feed rests (%@)", C.drained_]);
    back();
    [C performSelector:@selector(p_save)]; spin(0.2); [C setValue:@0 forKey:@"returned"]; [C performSelector:@selector(p_load)];
    check([[[C rightNow].firstObject objectForKey:@"title"] containsString:@"in about 20 videos"], [[C rightNow].firstObject objectForKey:@"title"] ?: @"nothing in the crown");
    int more5 = 0; while (!S.cover && more5 < 40) { pass(5); swipe(20); more5++; }
    check(more5 == 20 && resting(SovCalmDrained) && [SovereignGray amount] == 1, [NSString stringWithFormat:@"go back the first time, and there are twenty, still gray, also after TikTok was closed (%d)", more5]);
    back(); more5 = 0; while (!S.cover && more5 < 40) { pass(5); swipe(20); more5++; }
    check(more5 == 5 && resting(SovCalmDrained) && [SovereignGray amount] == 1, [NSString stringWithFormat:@"go back again, and there are five, still gray (%d)", more5]);
    check([[C.card valueForKey:@"text"] containsString:@"50 videos"], [NSString stringWithFormat:@"and the card counts all of them: %@", [C.card valueForKey:@"text"]]);
    fresh(); swipe(20);
    check([SovereignGray amount] == 0, @"long enough away: full color");
    for (int k = 0; k < 40 && !S.cover; k++) { pass(20); arrive(video(20)); }
    check(SovCalmAfter(40, 60) == 40 && SovCalmAfter(40, 900) == 20 && SovCalmAfter(40, 5000) == 0, @"a quarter of an hour brings half of it back");
    check(near(SovCalmWater(10, 10), 0.5) && SovCalmWater(20, 10) == 1 && SovCalmWater(0, 10) == 0, @"water stands half as high after half of them");
    check([SovereignGray amount] == 0 && C.drained_.integerValue < 12, @"videos that move on by themselves with nobody there do not count");
    // Not every video drains the same.
    check(SovCalmFifths(1, 20) == -4 && SovCalmFifths(2.9, 0) == -4 && SovCalmFifths(3, 20) == 0 && SovCalmFifths(12, 60) == 0, @"left within three seconds hardly counts");
    check(SovCalmFifths(19, 20) == -2 && SovCalmFifths(61, 600) == -2 && SovCalmFifths(61, 0) == -2, @"watched to its end, or for a minute, two fifths less");
    check(SovCalmFifths(2, 2) == 0 && SovCalmFifths(6, 5) == 0, @"a very short one that is over was neither");
    NSInteger (^all)(void) = ^NSInteger { return C.drained_.integerValue + [[C valueForKey:@"drainedBefore"] integerValue]; };
    fresh(); for (int k = 0; k < 11; k++) { swipe(20); pass(1); }
    check(C.drained_.integerValue == 3 && all() == 11, [NSString stringWithFormat:@"eleven skipped drain like three, and were eleven (%@, %ld)", C.drained_, (long)all()]);
    [C performSelector:@selector(p_save)]; spin(0.2);
    [C setValue:@0 forKey:@"drained"]; [C setValue:@0 forKey:@"drainedBefore"]; [C performSelector:@selector(p_load)];
    check(C.drained_.integerValue == 3 && all() == 11, @"also after TikTok was closed");
    fresh(); for (int k = 0; k < 11; k++) { swipe(20); pass(19); }
    check(C.drained_.integerValue == 7 && all() == 11, [NSString stringWithFormat:@"eleven watched drain like seven (%@)", C.drained_]);
    fresh(); for (int k = 0; k < 16; k++) { swipe(20); pass(k % 5 == 0 ? 19 : k % 5 < 3 ? 1 : 8); }
    check(C.drained_.integerValue == 10 && all() == 16, [NSString stringWithFormat:@"an ordinary evening: of sixteen, ten count (%@)", C.drained_]);
    fresh(); for (int k = 0; k < 11; k++) { AWEAwemeModel *m = video(20); m.userDigged = YES; touch(); arrive(m); pass(1); }
    check(C.drained_.integerValue == 3, @"one that came liked is skipped like any other");
    fresh(); NSMutableArray *held = [NSMutableArray array];      // the feed holds on to its videos
    for (int k = 0; k < 11; k++) { AWEAwemeModel *m = swipe(20); [held addObject:m]; pass(1); m.userDigged = YES; }
    check(C.drained_.integerValue == 11, [NSString stringWithFormat:@"liked at once is not skipped (%@)", C.drained_]);
    fresh(); int n = 0; for (; n < 200 && !S.cover; n++) { pass(1); swipe(20); }
    check(resting(SovCalmDrained) && n > 110 && n < 140 && [[C.card valueForKey:@"text"] containsString:[NSString stringWithFormat:@"%d videos", n - 1]], [NSString stringWithFormat:@"skip everything and it rests after %d, and says so: %@", n - 1, [C.card valueForKey:@"text"]]);
    back(); [C setValue:@2 forKey:@"returned"]; more5 = 0; while (!S.cover && more5 < 60) { pass(1); swipe(20); more5++; }
    check(more5 > 14 && more5 < 30, [NSString stringWithFormat:@"five more are five that were watched (%d skipped)", more5]);
    // Set from outside, as the live test does: nothing is saved up from before.
    fresh(); for (int k = 0; k < 5; k++) { swipe(20); pass(1); }
    [C setValue:@0 forKey:@"drainedBefore"]; [C setValue:@8 forKey:@"drained"];
    NSMutableArray *got = [NSMutableArray array]; for (int k = 0; k < 4; k++) { pass(1.8); swipe(20); [got addObject:@(lround([SovereignGray amount] * 100))]; }
    check([got isEqual:@[@0, @0, @0, @0]], [NSString stringWithFormat:@"four quick swipes after the eighth: %@", [got componentsJoinedByString:@" "]]);
    [C setValue:@0 forKey:@"drainedBefore"]; [C setValue:@25 forKey:@"drained"]; pass(5); swipe(20);
    check(resting(SovCalmDrained) && [[C.card valueForKey:@"text"] containsString:@"25"], [C.card valueForKey:@"text"]);
    fresh(); swipe(20);
    for (int k = 0; k < 20; k++) { pass(5); swipe(20); }
    // --- on purpose ---
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSArray *(^odd)(void) = ^{ return [C performSelector:@selector(rightNow)]; };
    BOOL (^has)(NSString *) = ^BOOL(NSString *row) { for (NSDictionary *d in odd()) for (NSArray *r in d[@"rows"]) if ([r[0] isEqual:row]) return YES; return NO; };
    void (^press)(NSString *) = ^(NSString *row) { for (NSDictionary *d in odd()) for (NSArray *r in d[@"rows"]) if ([r[0] isEqual:row]) { ((dispatch_block_t)r[2])(); return; } check(NO, [@"no such row: " stringByAppendingString:row]); };
    fresh(); [C setValue:@0 forKey:@"drainedBefore"]; [C setValue:@5 forKey:@"drained"]; check(!odd().count, @"as long as nothing is different the menu says nothing");
    [C setValue:@15 forKey:@"drained"]; NSString *why = [odd().firstObject objectForKey:@"title"];
    check([why containsString:@"the sound is getting quieter on purpose"] && [why containsString:@"about 11 videos"], why);
    [ud removeObjectForKey:@"sov_calm_fadeTold"]; pass(5); swipe(20); spin(1.8); check([C.line.text hasPrefix:@"Your phone isn\u2019t broken"], C.line.text ?: @"(nothing was said)");
    [C.line pick:0]; [C setValue:nil forKey:@"line"]; pass(5); swipe(20); spin(1.8); check(!C.line, @"it says so once");
    press(@"Bring everything back to normal"); check([C.drained_ integerValue] == 0 && !odd().count, @"start over: full color, and nothing to explain"); [C hush];
    [C setValue:@15 forKey:@"drained"]; press(@"Stop fading TikTok"); check(![ud boolForKey:@"sov_calm_drain"] && !odd().count && [C.line.text isEqual:@"TikTok won\u2019t fade anymore."], @"off, from the crown"); [C hush]; set(@"sov_calm_drain", @YES);
    [C setValue:@15 forKey:@"drained"]; [ud setInteger:3 forKey:@"sov_calm_drainHow"]; check(has(@"Stop shrinking my videos"), @"the menu names what it stops");
    [ud setInteger:1 forKey:@"sov_calm_drainHow"]; check(has(@"Stop the water"), @"the water as well"); [ud setInteger:0 forKey:@"sov_calm_drainHow"];
    [C setValue:@15 forKey:@"drained"]; press(@"Stop fading the color"); [C performSelector:@selector(p_soften)]; check([SovereignGray amount] == 0 && SovSoftAmount() > 0.4 && [ud boolForKey:@"sov_calm_drain"] && [[odd().firstObject objectForKey:@"title"] hasPrefix:@"The sound is getting quieter on purpose"], @"the color stays, and the sound still fades"); [C hush];
    NSString *(^stops)(void) = ^{ return [[[SovCalmCard alloc] initWithWhy:SovCalmDrained night:NO bedtime:@"100"] text]; };
    check([stops() containsString:@"sound again"] && ![stops() containsString:@"color"], [@"only the sound: the stop does not talk about color: " stringByAppendingString:stops()]);
    set(@"sov_calm_color", @YES); check([stops() containsString:@"color comes back"], stops());
    press(@"Stop fading the sound"); check(SovSoftAmount() == 0 && ![ud boolForKey:@"sov_calm_soft"] && [[odd().firstObject objectForKey:@"title"] hasPrefix:@"The color is fading on purpose"], @"or the other way around"); [C hush]; set(@"sov_calm_soft", @YES);
    // The card that asks how long says so, too.
    NSString *(^ahead)(NSInteger) = ^(NSInteger seen) { [C setValue:@(seen) forKey:@"drained"]; return [C fadeAhead]; };
    [ud setBool:YES forKey:@"sov_calm_drain"]; [ud setInteger:50 forKey:@"sov_calm_drainAfter"];
    check([ahead(0) isEqual:@"TikTok fades after 50 videos"] && [ahead(12) isEqual:@"TikTok fades after 38 more videos"] && [ahead(49) isEqual:@"TikTok fades after 1 more video"] && [ahead(60) isEqual:@"TikTok will keep fading"], ahead(12));
    [ud setInteger:2 forKey:@"sov_calm_drainHow"]; check([ahead(0) isEqual:@"The water rises as you scroll"], ahead(0)); [ud setInteger:0 forKey:@"sov_calm_drainHow"];
    [ud setBool:NO forKey:@"sov_calm_color"]; check([ahead(0) isEqual:@"TikTok fades after 50 videos"], @"the sound alone fades as well");
    [ud setBool:NO forKey:@"sov_calm_soft"]; check([ahead(0) isEqual:@"Your feed stops after 105 videos"], ahead(0)); [ud setBool:YES forKey:@"sov_calm_color"]; [ud setBool:YES forKey:@"sov_calm_soft"];
    NSString *(^options)(void) = ^{ NSMutableArray *all = [NSMutableArray array], *todo = [NSMutableArray arrayWithObject:[[SovSessionAskCard alloc] initWithVideos:30 minutes:15 last:SovPlanVideos]];
        while (todo.count) { UIView *v = todo.firstObject; [todo removeObjectAtIndex:0]; [todo addObjectsFromArray:v.subviews]; if ([v isKindOfClass:UIButton.class]) [all addObject:[NSString stringWithFormat:@"%@/%@", ((UIButton *)v).configuration.title, ((UIButton *)v).configuration.subtitle ?: @""]]; }
        return [all componentsJoinedByString:@", "]; };
    ahead(0); check([options() isEqual:@"30 videos/, 15 minutes/, Until I stop scrolling/TikTok fades after 50 videos"], options());
    [ud setBool:NO forKey:@"sov_calm_drain"]; check(!ahead(0) && [options() hasSuffix:@"Until I stop scrolling/"], options()); [ud setInteger:10 forKey:@"sov_calm_drainAfter"];
    set(@"sov_grayscale", @YES); check([[odd().lastObject objectForKey:@"title"] isEqual:@"Gray screen is on."], @"the gray screen as well"); press(@"Bring the color back"); check(![ud boolForKey:@"sov_grayscale"], @"and back"); [C hush];
    fresh(); swipe(20);
    for (int k = 0; k < 20; k++) { pass(5); swipe(20); }
    set(@"sov_calm_drain", @NO); [C tick]; check([SovereignGray amount] == 0, @"switched off: color at once");
    set(@"sov_calm_drain", @YES);

    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
