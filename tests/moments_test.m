// When life interrupts: what goes back, what does not. tests/run.sh moments
#import "../src/SovereignMoments.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignLock.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSession.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMotion/CoreMotion.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeModel, @property NSString *itemID;)
MODEL(TTKMediaPlayControlService, @property id playbackTimeWhenStop;)

// What TTKMediaVideoPlayerController is to Sovereign. Tells of each change, as the hook does.
@interface FakePlayer : NSObject
@property (nonatomic) BOOL isPlaying;
@property BOOL pauseBySingleClick, slow, forgets;    // forgets: says no place while it is put away
@property double place, duration, playbackRate;
@property NSMutableArray<NSNumber *> *seeks;
@property AWEAwemeModel *model;
@property id playControlService;
@end
static void (^changed)(void);
@implementation FakePlayer
- (BOOL)play { self.isPlaying = YES; self.pauseBySingleClick = NO; changed(); return YES; }
- (BOOL)pause { self.isPlaying = NO; changed(); return YES; }
- (double)currentPlaybackTime { return self.forgets && !self.isPlaying ? 0 : self.place; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { [self.seeks addObject:@(t)]; if (!self.slow) self.place = t; done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v {}
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void run(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static double now = 5000;
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }

static FakePlayer *video(double place) {
    static long long n = 7514830000000000000;
    FakePlayer *p = [FakePlayer new];
    p.model = [AWEAwemeModel new];
    p.model.itemID = @(n++).stringValue;
    p.duration = 60; p.playbackRate = 1; p.place = place; p.seeks = [NSMutableArray array];
    [[SovereignPlayer shared] playerDidShow:(id)p];
    [p play];
    return p;
}
static void tap(FakePlayer *p) { p.pauseBySingleClick = YES; [p pause]; }

static void goingBack(void) {
    SovereignRewind *r = [SovereignRewind shared];
    r.clock = ^{ return now; };
    changed = ^{ [r playbackChanged]; };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^leave)(void) = ^{ [nc postNotificationName:UIApplicationWillResignActiveNotification object:nil]; };
    void (^back)(void) = ^{ [nc postNotificationName:UIApplicationDidBecomeActiveNotification object:nil]; };
    void (^sound)(BOOL, NSInteger) = ^(BOOL began, NSInteger why) {
        [nc postNotificationName:AVAudioSessionInterruptionNotification object:nil userInfo:
            @{AVAudioSessionInterruptionTypeKey: @(began ? AVAudioSessionInterruptionTypeBegan : AVAudioSessionInterruptionTypeEnded), AVAudioSessionInterruptionReasonKey: @(why)}];
        run(0.02);
    };

    FakePlayer *p = video(20);
    [p pause]; now += 60; [p play];
    check(!p.seeks.count, @"an ordinary pause, however long: it goes on where it was");
    tap(p); now += 0.2; leave(); now += 60; back(); [p play];
    check(!p.seeks.count, @"you paused it, then left: no going back");

    p = video(20);
    leave(); [p pause]; now += 60; back(); [p play];
    check([p.seeks isEqual:@[@15]], @"a minute away: from 5 seconds earlier");
    [p pause]; now += 60; [p play];
    check(p.seeks.count == 1, @"once per interruption");

    p = video(20);
    [p pause]; now += 0.1; leave(); now += 60; back(); [p play];
    check([p.seeks isEqual:@[@15]], @"TikTok hears about it first and has paused already: the same");
    p = video(20);
    [p pause]; now += 10; leave(); now += 60; back(); [p play];
    check(!p.seeks.count, @"it stood still for longer before that: not");

    p = video(20);
    leave(); [p pause]; now += 2; back(); [p play];
    check(!p.seeks.count, @"away for two seconds: you still know where you were");

    p = video(20);
    sound(YES, 0); [p pause]; now += 2; sound(NO, 0); [p play];
    check([p.seeks isEqual:@[@15]], @"a call that rings for two seconds while you watch: goes back");
    p = video(20);
    sound(YES, 1); [p pause]; now += 60; [p play];
    check(!p.seeks.count, @"iOS reporting that TikTok was asleep is not a call");

    p = video(20);
    leave(); sound(YES, 0); [p pause]; now += 8; sound(NO, 0); back(); [p play];
    check([p.seeks isEqual:@[@15]], @"Siri is both at once: goes back once");

    p = video(20);
    leave(); now += 60; p.place = 50; back(); run(1.1);
    [p pause]; now += 60; [p play];
    check(!p.seeks.count, @"it kept playing while you were away: the next ordinary pause stays ordinary");

    p = video(3);
    leave(); [p pause]; now += 60; back(); [p play];
    check([p.seeks isEqual:@[@0]], @"near the beginning: from the start");
    p = video(0.2);
    leave(); [p pause]; now += 60; back(); [p play];
    check(!p.seeks.count, @"it had only just begun: nothing to do");

    p = video(20); p.forgets = YES;
    [p pause]; now += 0.1; leave(); now += 60; back(); p.place = 0; [p play];
    check(!p.seeks.count, @"a player that never told its place is left alone");
    p = video(20); p.forgets = YES;
    TTKMediaPlayControlService *kept = p.playControlService = [TTKMediaPlayControlService new];
    kept.playbackTimeWhenStop = @20;
    [p pause]; now += 0.1; leave(); now += 60; back(); p.place = 0; [p play];
    check([p.seeks isEqual:@[@15]], @"one that was put away: from the place TikTok kept");
    p = video(20); p.forgets = YES;
    kept = p.playControlService = [TTKMediaPlayControlService new];
    kept.playbackTimeWhenStop = [NSObject new];
    [p pause]; now += 0.1; leave(); now += 60; back(); p.place = 0; [p play];
    check(!p.seeks.count, @"unless what it kept is not a number");
    p = video(20); p.forgets = YES;
    leave(); [p pause]; now += 60; back(); p.place = 0; [p play];
    check([p.seeks isEqual:@[@15]], @"or from where it was when you left");

    p = video(20);
    leave(); [p pause]; now += 60; back(); p.slow = YES; [p play];
    p.slow = NO; p.place = 20.6; run(0.8);
    check([p.seeks isEqual:(@[@15, @15])], @"a player that went back to its old place after loading is asked again, once");
    run(0.8);
    check(p.seeks.count == 2, @"and not for ever");

    p = video(20);
    leave(); [p pause];
    [[SovereignPlayer shared] playerDidHide:(id)p]; changed();
    now += 60; back();
    [[SovereignPlayer shared] playerDidShow:(id)p]; [p play];
    check([p.seeks isEqual:@[@15]], @"TikTok put the page away while it slept: the same video still goes back");

    p = video(20);
    leave(); [p pause]; now += 60; back();
    FakePlayer *next = video(30);
    check(!p.seeks.count && !next.seeks.count, @"you moved on instead: the next video starts as it is");

    p = video(20);
    [[SovereignPlayer shared] scrubTo:18]; [[SovereignPlayer shared] markStart]; p.place = 30; [[SovereignPlayer shared] scrubTo:30]; [[SovereignPlayer shared] markEnd];
    p.place = 20; [p.seeks removeAllObjects];
    leave(); [p pause]; now += 60; back(); [p play];
    check([p.seeks.firstObject isEqual:@18], @"inside a loop: not from before it");
    [[SovereignPlayer shared] clearLoop];

    [ud() setBool:NO forKey:@"sov_player_rewind"];
    p = video(20);
    leave(); [p pause]; now += 60; back(); [p play];
    check(!p.seeks.count, @"switched off: TikTok as it is");
    [ud() removeObjectForKey:@"sov_player_rewind"];
}

static void flip(void) {
    SovereignFlip *f = [SovereignFlip shared];
    SovereignRewind *r = [SovereignRewind shared];
    changed = ^{ [r playbackChanged]; [f playbackChanged]; };
    __block int sensor = 0, asked = 0;
    __block BOOL asking = NO, onTable = NO;
    f.clock = ^{ return now; };
    f.sense = ^(BOOL on) { sensor += on ? 1 : -1; };
    f.ask = ^BOOL(BOOL on) { asked += on && !asking; asking = on; return on && onTable; };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    // seconds of readings, four a second, with a hand's tremble
    void (^feel)(double, double, double) = ^(double z, double shake, double seconds) {
        for (int i = 0; i < seconds * 4; i++) {
            now += 0.25;
            double s = i % 2 ? shake / 2 : -shake / 2;
            [f feltX:0.05 + s y:-sqrt(MAX(0, 1 - z * z)) z:z + s];
        }
    };

    FakePlayer *p = video(10);
    check(!sensor && !f.feeling, @"off until you switch it on: no sensor runs");
    [ud() setBool:YES forKey:@"sov_player_flip"]; run(0.02);
    check(sensor == 1 && f.feeling, @"switched on: it runs, because a video plays");
    [p pause]; run(0.02);
    check(sensor == 0, @"paused by you: it does not run");
    [p play]; run(0.02);
    check(sensor == 1, @"playing again: it runs");

    feel(-0.7, 0.1, 5); feel(0.2, 0.3, 1);
    check(p.isPlaying && !asked, @"in your hand: nothing");
    feel(0.95, 0.12, 8);
    check(p.isPlaying && !asked, @"in bed, held over your face: looks down but is not still");
    feel(0.95, 0.03, 8);
    check(p.isPlaying && asked == 1 && !asking, @"in bed with a steady hand: the other sensor is asked, once, and nothing is close");

    feel(-0.7, 0.1, 5); onTable = YES; feel(1.0, 0.004, 0.75);
    check(!p.isPlaying && f.paused && asking, @"face down on a table: paused after three readings");
    run(0.02);
    check(sensor == 1, @"and it keeps feeling for when you pick it up");
    feel(1.0, 0.004, 30);
    check(!p.isPlaying, @"it stays paused while it lies there");
    onTable = NO; feel(0.5, 0.2, 0.25);
    check(!p.isPlaying, @"on its way up: not yet");
    feel(-0.4, 0.2, 0.25);
    check(p.isPlaying && !f.paused && !asking, @"the screen looks up: it plays, and the other sensor is off again");

    onTable = YES; tap(p); feel(1.0, 0.004, 5); feel(-0.7, 0.1, 1);
    check(!p.isPlaying, @"you paused it, then turned it over and back: it stays paused");
    [p play]; run(0.02);

    now += 10; feel(1.0, 0.004, 1);
    check(f.paused, @"(face down again)");
    now += 1; [p play];
    check(!f.paused && !asking, @"something else starts it: no longer ours");
    now += 10; feel(-0.7, 0.1, 1); feel(1.0, 0.004, 1);
    check(f.paused, @"(and again)");
    now += 1; FakePlayer *next = video(5); [next pause]; run(0.02);
    feel(-0.7, 0.1, 1);
    check(!next.isPlaying && !p.isPlaying && !f.paused && sensor == 0, @"another video on screen: picking the phone up starts nothing");

    // Late answer of the proximity sensor, by notification.
    p = video(10); run(0.02); onTable = NO; now += 10; feel(1.0, 0.004, 0.75);
    check(p.isPlaying && asking, @"nothing close yet");
    [f somethingIsClose:YES];
    check(!p.isPlaying && f.paused, @"it answers a moment later: paused then");
    feel(-1, 0.01, 0.25);
    check(p.isPlaying, @"flat on its back: plays");
    [f somethingIsClose:YES];
    check(p.isPlaying, @"a hand over the camera at any other time: nothing");

    // A phone that locks itself while it lies there.
    [p.seeks removeAllObjects]; p.place = 30;
    onTable = YES; now += 10; feel(1.0, 0.004, 1);
    check(f.paused, @"(face down)");
    now += 20; [nc postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    check(sensor == 0 && !asking, @"TikTok goes to sleep: both sensors are off");
    now += 300; [nc postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(sensor == 1, @"back: feels again");
    onTable = NO; feel(-0.7, 0.1, 0.25);
    check(p.isPlaying && [p.seeks isEqual:@[@25]], @"face up: plays, and goes back 5 seconds, because you were away");

    [ud() removeObjectForKey:@"sov_player_flip"]; run(0.02);
    check(sensor == 0 && !f.feeling, @"switched off: the sensor stops at once");

    // The real sensors, as far as a Mac has them: nothing may crash.
    SovereignFlip *real = [SovereignFlip new];
    real.sense(YES); real.sense(NO); real.ask(YES); real.ask(NO);
    check(YES, @"asking a device without these sensors is harmless");

    // "Hide how the phone moves" and TikTok's own list both sit in front of the sensor's
    // start. Load CoreMotion, let the feature see it as it does on the phone, then put
    // something in front of it.
    dlopen("/System/iOSSupport/System/Library/Frameworks/CoreMotion.framework/CoreMotion", RTLD_NOW) ?: dlopen("/System/Library/Frameworks/CoreMotion.framework/CoreMotion", RTLD_NOW);
    Class motion = NSClassFromString(@"CMMotionManager");
    if (!motion) { printf("--    no CoreMotion on this Mac: whether it gets past Hide how the phone moves was not tried\n"); return; }
    __block int real_ = 0, blocked = 0;
    SEL start = @selector(startAccelerometerUpdatesToQueue:withHandler:);
    Method m = class_getInstanceMethod(motion, start);
    method_setImplementation(m, imp_implementationWithBlock(^(id me, NSOperationQueue *q, CMAccelerometerHandler h) { real_++; }));   // stands in for Apple's
    method_setImplementation(class_getInstanceMethod(motion, @selector(isAccelerometerAvailable)), imp_implementationWithBlock(^BOOL(id me) { return YES; }));
    ((void (*)(id, SEL))[SovereignFlip methodForSelector:NSSelectorFromString(@"load")])(SovereignFlip.class, NSSelectorFromString(@"load"));
    method_setImplementation(m, imp_implementationWithBlock(^(id me, NSOperationQueue *q, CMAccelerometerHandler h) { blocked++; }));
    SovereignFlip *past = [SovereignFlip new];
    past.sense(YES);
    [[motion new] startAccelerometerUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMAccelerometerData *d, NSError *e) {}];
    check(real_ == 1 && blocked == 1, @"TikTok's request is stopped, ours goes through");
}

// TTKMainOwnPlayer with the hook on it.
@interface FakeSound : NSObject @property (nonatomic) double volume; @end
@implementation FakeSound
- (void)setVolume:(double)v { _volume = [SovereignHush volume:v for:self]; }
@end
@interface SovereignHush (Test) <UIGestureRecognizerDelegate>
@property (nonatomic, strong) SovHushSign *sign;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@end
@interface FakeTouch : UITouch @property (strong) UIView *on; @end
@implementation FakeTouch
- (UIView *)view { return self.on; }
@end
@interface Room : NSObject @property UIView *top; @end
@implementation Room
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e { return self.top; }
@end
@interface SeenSign : UIView @property Room *room; @end
@implementation SeenSign
- (UIWindow *)window { return (id)self.room; }
- (CGPoint)convertPoint:(CGPoint)p toView:(UIView *)v { return p; }
@end
@interface FakeScreen : NSObject @property UIView *view; @end
@implementation FakeScreen
- (UIView *)viewIfLoaded { return self.view; }
@end
@interface AWEStorage : NSObject @end
static BOOL theirs;
@implementation AWEStorage
+ (id)commonStorage { static AWEStorage *s; return s = s ?: [self new]; }
- (BOOL)boolForKey:(NSString *)k { return [k isEqual:@"AWEEnableMuteLaunch"] && theirs; }
@end
static BOOL near(double a, double b) { return fabs(a - b) < 1e-6; }

static void hush(void) {
    SovereignHush *h = [SovereignHush shared];
    changed = ^{ [h playbackChanged]; };
    __block BOOL loud = YES;
    h.clock = ^{ return now; };
    h.outLoud = ^{ return loud; };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^post)(NSNotificationName) = ^(NSNotificationName n) { [nc postNotificationName:n object:nil]; run(0.02); };
    FakeSound *a = [FakeSound new];
    a.volume = 1;
    FakePlayer *p = video(0);

    post(UIApplicationDidFinishLaunchingNotification);
    check(!h.level && near(a.volume, 1) && ![h tapped], @"off until you choose it");

    [ud() setInteger:SovHushQuiet forKey:@"sov_player_hush"];
    post(UIApplicationDidFinishLaunchingNotification);
    check(h.level == SovHushQuiet && near(a.volume, 0.15), @"quiet: the sound that was already there goes down");
    FakeSound *b = [FakeSound new];
    b.volume = 0.8;
    check(near(b.volume, 0.12), @"and so does the next one, in proportion");
    b.volume = a.volume;
    check(near(b.volume, 0.15 * 0.15) || near(b.volume, 0.12), @"(a volume copied from another player)");
    b.volume = b.volume;
    FakeSound *copy = [FakeSound new];
    copy.volume = a.volume;
    check(near(copy.volume, 0.15), @"a new player that gets the volume of the last one is not turned down twice");
    b.volume = 1;
    [nc postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(h.level == SovHushQuiet, @"still quiet once it is in front");

    check([h tapped] && !h.level, @"the first tap on the video is for the sound: TikTok does not see it, so it does not pause");
    check(a.volume < 0.5, @"it does not jump");
    run(0.7);
    check(near(a.volume, 1) && near(b.volume, 1) && near(copy.volume, 1), @"it rises to what TikTok wanted, on every player");
    now += 0.2; check([h tapped], @"the second half of a double tap goes the same way");
    now += 1; check(![h tapped], @"after that a tap is a tap");

    post(UIApplicationDidEnterBackgroundNotification); now += 60; post(UIApplicationWillEnterForegroundNotification);
    check(!h.level, @"back after a minute: nothing changes");
    id<SovFeedPlayer> heard = [SovereignPlayer shared].player;
    [heard play];
    post(UIApplicationDidEnterBackgroundNotification); now += 600; post(UIApplicationWillEnterForegroundNotification);
    check(!heard || !h.level, @"back after ten, and it was playing all along: nothing changes");
    [heard pause];
    post(UIApplicationDidEnterBackgroundNotification); now += 600; post(UIApplicationWillEnterForegroundNotification);
    check(h.level == SovHushQuiet && near(a.volume, 0.15), @"back after ten: that is opening it");
    loud = NO; post(AVAudioSessionRouteChangeNotification); run(0.7);
    check(!h.level && near(a.volume, 1), @"headphones arrive: over");
    post(UIApplicationDidEnterBackgroundNotification); now += 600; post(UIApplicationWillEnterForegroundNotification);
    check(!h.level && near(a.volume, 1), @"with headphones nothing changes");
    loud = YES;

    [ud() setInteger:SovHushMuted forKey:@"sov_player_hush"];
    [h openedFresh:YES];
    check(h.level == SovHushMuted && a.volume == 0, @"muted: nothing to hear");
    a.volume = 0;
    FakeSound *c = [FakeSound new]; c.volume = 1;
    check(c.volume == 0, @"nor from the next video");
    [p pause]; now += 1;
    check(![h tapped] && !h.level, @"a video that stands still: the tap turns the sound on and is TikTok's as well, so it plays");
    run(0.7);
    check(near(a.volume, 1) && near(c.volume, 1), @"and nothing stays silent");
    [p play];

    now += 10; [h openedFresh:YES];
    [h observeValueForKeyPath:@"outputVolume" ofObject:nil change:@{NSKeyValueChangeOldKey: @0.5, NSKeyValueChangeNewKey: @0.4} context:NULL];
    check(h.level == SovHushMuted, @"(muted again)");
    [h openedFresh:YES];
    check(h.level == SovHushMuted, @"asking twice changes nothing");
    theirs = YES; [h openedFresh:YES];
    check(!h.level, @"TikTok's own Open on mute is on: a fresh start is left to it");
    [h openedFresh:NO];
    check(h.level == SovHushMuted, @"but it does not cover coming back, so that is ours");
    theirs = NO;
    [ud() setBool:YES forKey:@"sov_persistentMute"]; [h openedFresh:YES]; run(0.7);
    check(!h.level && near(a.volume, 1), @"Start every video muted is on: it stays out of the way");
    [ud() removeObjectForKey:@"sov_persistentMute"];

    // The sign itself. Where it sits needs a real window: tests/previews_moments.m.
    for (NSNumber *l in @[@(SovHushQuiet), @(SovHushMuted)]) {
        SovHushSign *sign = [[SovHushSign alloc] initWithLevel:l.integerValue];
        UIView *room = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 440, 200)];
        [room addSubview:sign];
        [NSLayoutConstraint activateConstraints:@[[sign.centerXAnchor constraintEqualToAnchor:room.centerXAnchor], [sign.topAnchor constraintEqualToAnchor:room.topAnchor]]];
        [room layoutIfNeeded];
        CGSize size = sign.frame.size;
        check([sign.configuration.title containsString:l.integerValue == SovHushMuted ? @"Sound off" : @"Sound low"] && size.height >= 44 && size.width > 100, [NSString stringWithFormat:@"the sign says which, and is big enough to touch: %g x %g", size.width, size.height]);
        [sign shrink];
        [sign layoutIfNeeded]; [room setNeedsLayout]; [room layoutIfNeeded];
        CGSize small = sign.frame.size;
        check(!sign.configuration.title && small.width >= 44 && small.width < 60 && sign.accessibilityLabel.length, [NSString stringWithFormat:@"later only the symbol, and VoiceOver still says it: %g x %g", small.width, small.height]);
    }
    FakeScreen *screen = [FakeScreen new];
    screen.view = [UIView new];
    UIView *tabs = [UIView new], *button = [UIView new], *on = [UIView new];
    SovSessionCover *card = [SovSessionCover new];
    [card addSubview:button]; [screen.view addSubview:card]; [screen.view addSubview:on];
    FakeTouch *(^at)(UIView *) = ^(UIView *v) { FakeTouch *t = [FakeTouch new]; t.on = v; return t; };
    check([h gestureRecognizer:nil shouldReceiveTouch:at(on)] && ![h gestureRecognizer:nil shouldReceiveTouch:at(button)], @"no sign to be seen: any tap counts, but not on the question how long you want to scroll");
    [[SovereignLock shared] cover];
    check(![h gestureRecognizer:nil shouldReceiveTouch:at(on)], @"nor on the passcode");
    [SovereignLock shared].ask = ^(void (^answer)(BOOL)) { answer(YES); };
    [[SovereignLock shared] unlock];
    [h pageAppeared:(id)screen];
    SeenSign *seen = [SeenSign new]; seen.room = [Room new]; seen.room.top = (id)seen;
    h.sign = (id)seen;
    check([h gestureRecognizer:nil shouldReceiveTouch:at(on)] && ![h gestureRecognizer:nil shouldReceiveTouch:at(tabs)] && ![h gestureRecognizer:nil shouldReceiveTouch:at(button)],
          @"while the sign is seen: on the video counts, on the tabs does not");
    seen.room.top = tabs;
    check([h gestureRecognizer:nil shouldReceiveTouch:at(tabs)], @"another screen lies over it: there a tap counts again");
    h.sign = nil;
    [h openedFresh:YES];
    check(h.level == SovHushMuted && !h.sign, @"a page that is not in a window gets no sign, and nothing breaks");
    [h tapped]; run(0.7);
    check(near(a.volume, 1) && near(c.volume, 1), @"(up again)");

    [ud() removeObjectForKey:@"sov_player_hush"];
    [h openedFresh:YES];
    check(!h.level, @"switched off: TikTok as it is");
}

// "Remember your place in videos"
static void place(void) {
    changed = ^{};
    SovereignPlayer *P = [SovereignPlayer shared];
    void (^next)(FakePlayer *) = ^(FakePlayer *p) { FakePlayer *old = (id)P.player; [P playerWillShow:(id)p]; old.forgets = YES; [old pause]; [P playerDidHide:(id)old]; [P playerDidShow:(id)p]; };
    FakePlayer *a = video(23), *b = [FakePlayer new], *again = [FakePlayer new];
    b.model = [AWEAwemeModel new]; b.model.itemID = @"77"; b.duration = 60; b.seeks = [NSMutableArray array];
    next(b);
    check(!b.seeks.count, @"a new video starts at the beginning");
    again.model = a.model; again.duration = 60; again.seeks = [NSMutableArray array];
    b.place = 2; next(again);
    check([again.seeks isEqual:@[@23]], @"back to one you left at 23 seconds: it goes on there");
    again.place = 58; next(b);
    check(!b.seeks.count, @"left after two seconds: from the beginning");
    a.seeks = [NSMutableArray array]; a.place = 0; a.forgets = NO; next(a);
    check(!a.seeks.count, @"seen to the end: from the beginning");
    a.duration = 15; a.place = 9; next(b); a.place = 0; next(a);
    check(!a.seeks.count, @"a short one: always from the beginning");
    [ud() setBool:NO forKey:@"sov_resumeMore"]; a.duration = 60; a.place = 30; next(b); a.place = 0; next(a);
    check(!a.seeks.count, @"switched off: nothing");
    [ud() removeObjectForKey:@"sov_resumeMore"];
}

int main(void) { @autoreleasepool {
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    changed = ^{};
    [SovereignPlayer install]; [SovereignMoments install];
    [SovereignPlayer shared].clock = ^{ return now; };
    goingBack();
    place();
    flip();
    hush();

    // --- settings ---------------------------------------------------------------
    for (NSString *key in @[@"sov_player_rewind", @"sov_player_flip", @"sov_player_hush"]) {
        NSDictionary *row = [SovHomeCatalog rowForKey:key];
        check(row && [SovereignGuard coversKey:key], [key stringByAppendingString:@" has a row, and the launch guard knows it"]);
        check([[row description] rangeOfString:@"\u2014"].length == 0, @"no em dash");
    }
    int sections = 0;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *s in g.sections)
        if ([s[@"title"] isEqual:@"When life interrupts"] && ++sections) check([g.title isEqual:@"Playing and saving"], [@"the section is in " stringByAppendingString:g.title]);
    check(sections == 1, @"and there is one of it");
    printf(failed ? "%d FAILED\n" : "all passed\n", failed);
    return failed != 0;
} }
