// The playback logic against a stand-in for TikTok's feed player: same selectors
// and types as TTKMediaVideoPlayerController in 48.3.0 (see SovereignPlayer.h).
#import "../src/SovereignPlayer.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignSession.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEVideoMetaModel, @property NSNumber *loudness, *maximumShortTermLoudness;)
MODEL(AWEVideoModel, @property AWEVideoMetaModel *meta;)
MODEL(AWEVideoBSModel, @property NSInteger fps;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property AWEUserModel *author; @property AWEVideoModel *video;)
MODEL(TTVideoEngine, @property BOOL audioEffectEnabled;)
MODEL(IESOwnPlayerWrapper, @property id player;)
MODEL(TTKMediaPlayerRuntime, @property id engine;)
MODEL(TTKMediaPlayerViewController, @property id runtime;)
MODEL(TTKMediaPlayControlService, @property id playerController;)
MODEL(TTKMediaSharedSourceInfoService, @property id awemeModel;)
@interface TTKMediaVolumeControlService : NSObject
@property id playControlService, sharedSourceInfoService;
@property double raw;
@end
@implementation TTKMediaVolumeControlService
- (void)setVolumn:(double)v { self.raw = [SovereignPlayer volume:v forService:self]; }   // with the hook on it
@end

static double now = 1000;

@interface Speed : NSObject @property double rate, forced; @end
@implementation Speed
- (void)setPlaybackRate:(double)r { self.rate = self.forced ?: r; }     // what SovereignPlaying.x does to it
- (void)setPlaybackRate:(double)r coefficientConfig:(NSDictionary *)c { self.rate = r; }
@end

@interface FakePlayer : NSObject <SovFeedPlayer>
@property (strong) AWEAwemeModel *model;
@property (strong) AWEVideoBSModel *bsModel;
@property (strong) Speed *speedControlService;
@property (strong) TTKMediaVolumeControlService *volumeControlService;
@property double duration, currentPlaybackTime, volume;
@property BOOL isPlaying, slow, silent;     // slow: answers when told to. silent: never answers.
@property (copy) void (^waiting)(BOOL);
@property (strong) UIViewController *container;
@property NSMutableArray *seeks;
@end
@implementation FakePlayer
- (BOOL)play { self.isPlaying = YES; return YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (double)playbackRate { return self.speedControlService.rate; }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q { [self.speedControlService setPlaybackRate:r]; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done {
    [self.seeks addObject:@(t)];
    self.currentPlaybackTime = t;
    if (self.silent) return;
    if (self.slow) self.waiting = done; else done(YES);
}
- (void)setVolumn:(double)v { self.volume = [SovereignPlayer volume:v forService:self.volumeControlService]; }
- (UIImage *)currentFrameAsImage { return nil; }
@end

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static BOOL near(double a, double b) { return fabs(a - b) < 0.011; }

static TTVideoEngine *engine;
static FakePlayer *video(NSString *creator, double duration) {
    static int n;
    FakePlayer *p = [FakePlayer new];
    p.model = [AWEAwemeModel new];
    p.model.itemID = [NSString stringWithFormat:@"%d", ++n];
    p.model.author = [AWEUserModel new];
    p.model.author.userID = creator;
    p.model.author.customID = creator;
    p.model.video = [AWEVideoModel new];
    p.model.video.meta = [AWEVideoMetaModel new];
    p.bsModel = [AWEVideoBSModel new];
    p.bsModel.fps = 30;
    p.speedControlService = [Speed new];
    p.speedControlService.rate = 1;
    p.duration = duration;
    p.volume = 1;
    p.isPlaying = YES;
    p.seeks = [NSMutableArray array];
    TTKMediaVolumeControlService *v = [TTKMediaVolumeControlService new];
    TTKMediaPlayControlService *c = [TTKMediaPlayControlService new];
    IESOwnPlayerWrapper *w = [IESOwnPlayerWrapper new];
    engine = [TTVideoEngine new];
    w.player = engine;
    c.playerController = w;
    TTKMediaSharedSourceInfoService *s = [TTKMediaSharedSourceInfoService new];
    s.awemeModel = p.model;
    v.playControlService = c;
    v.sharedSourceInfoService = s;
    p.volumeControlService = v;
    return p;
}
static void set(NSString *key, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; }
// Lets time pass: the video plays on, the player's tick runs.
static void run(FakePlayer *p, double seconds) {
    for (double t = 0; t < seconds; t += 1 / 60.0) {
        now += 1 / 60.0;
        if (p.isPlaying) {
            p.currentPlaybackTime += p.playbackRate / 60;
            if (p.currentPlaybackTime >= p.duration) p.currentPlaybackTime = 0;   // TikTok loops
        }
        [[SovereignPlayer shared] tick];
    }
}
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    set(@"sov_player", @YES); set(@"sov_player_keep", @YES); set(@"sov_player_even", @NO);
    SovereignPlayer *s = [SovereignPlayer shared];
    s.clock = ^{ return now; };

    // Arithmetic
    check([SovTimeText(64.254) isEqual:@"1:04.25"] && [SovTimeText(3661.5) isEqual:@"1:01:01.50"], @"times read well");
    check([SovTimeText(59.999) isEqual:@"1:00.00"] && [SovTimeText(NAN) isEqual:@"0:00.00"], @"rounding and nonsense times");
    check([SovRateText(1.25) isEqual:@"1.25x"] && [SovRateText(1) isEqual:@"1x"], @"speeds read well");
    check(near(SovSnapRate(1.27), 1.25) && near(SovSnapRate(9), 3) && near(SovSnapRate(0), 0.5), @"speed snaps and stays in range");
    check(SovScrubScale(0) == 1 && SovScrubScale(80) == 0.5 && SovScrubScale(300) == 0.1, @"further away scrubs finer");

    // Loudness
    AWEVideoMetaModel *meta = [AWEVideoMetaModel new];
    check(SovLoudnessGain(nil) == 1 && SovLoudnessGain(meta) == 1, @"unmeasured loudness is left alone");
    meta.loudness = @(-20);
    check(SovLoudnessGain(meta) == 1, @"a quiet video is left alone");
    meta.loudness = @(-8);
    check(near(SovLoudnessGain(meta), 0.501), @"6 dB too loud is halved");
    meta.loudness = @(-20); meta.maximumShortTermLoudness = @(-3);
    check(near(SovLoudnessGain(meta), 0.501), @"one scream in a quiet video counts");
    meta.loudness = @(-0.1);
    check(SovLoudnessGain(meta) == 0.25, @"never below a quarter");
    meta.loudness = (id)@"-8.0"; meta.maximumShortTermLoudness = nil;
    check(near(SovLoudnessGain(meta), 0.501), @"loudness sent as text works");

    // Scrubbing
    FakePlayer *p = video(@"anna", 30);
    [s playerDidShow:p];
    p.slow = YES;
    [s beginScrub];
    check(!p.isPlaying, @"scrubbing pauses");
    [s scrubTo:5]; [s scrubTo:6]; [s scrubTo:7];
    check(p.seeks.count == 1 && near(s.time, 7), @"one seek at a time, the readout does not wait");
    void (^answer)(BOOL) = p.waiting; answer(YES);
    check(p.seeks.count == 2 && near([p.seeks[1] doubleValue], 7), @"then only the latest position");
    [s endScrub];
    check(!p.isPlaying, @"still paused until the last seek lands");
    p.waiting(YES);
    check(p.isPlaying, @"then plays on");
    answer(YES);
    check(p.isPlaying && near(s.time, 7), @"a late answer changes nothing");
    p.slow = NO; p.silent = YES;
    [s beginScrub]; [s scrubTo:12]; [s endScrub];
    run(p, 0.8);
    check(p.isPlaying, @"an engine that never answers does not leave it paused");
    p.silent = NO;
    [s scrubTo:99];
    check(near(p.currentPlaybackTime, 29.98), @"scrubbing stops short of the end");

    // Frames
    p.currentPlaybackTime = 10;
    [s step:1];
    check(!p.isPlaying && s.steppedFrame == 301, @"stepping pauses and moves one frame");
    for (int i = 0; i < 5; i++) [s step:1];
    check(s.steppedFrame == 306 && near(p.currentPlaybackTime, 305.75 / 30), @"five more steps are five more frames");
    [s step:-1];
    check(s.steppedFrame == 305, @"and back");
    p.currentPlaybackTime = 20;
    [s step:1];
    check(s.steppedFrame == 601, @"after a jump it counts from the new place");
    p.currentPlaybackTime = 0; [s step:-1];
    check(s.steppedFrame == 0, @"not before the start");
    p.currentPlaybackTime = 29.99; [s step:1]; [s step:1];
    check(s.steppedFrame == 899, @"not past the last frame");
    [s togglePlay];
    check(p.isPlaying && s.steppedFrame == -1, @"play ends stepping");

    // Loop
    p.currentPlaybackTime = 4; [s markStart];
    p.currentPlaybackTime = 4.1;
    check(![s markEnd] && !s.looping, @"too short a loop is refused");
    p.currentPlaybackTime = 6; [s markEnd];
    [p.seeks removeAllObjects];
    run(p, 9);
    check(p.seeks.count >= 4 && p.currentPlaybackTime >= 3.9 && p.currentPlaybackTime <= 6.05, @"the section repeats");
    double top = 0;
    for (int i = 0; i < 200; i++) { run(p, 1 / 60.0); top = MAX(top, p.currentPlaybackTime); }
    check(top < 6.02, @"and ends on time");
    p.currentPlaybackTime = 2; [s markEnd];
    check(near(s.loopStart, 2) && near(s.loopEnd, 4), @"an end before the start swaps them");
    [s clearLoop];
    p.currentPlaybackTime = 29; [s markStart]; p.currentPlaybackTime = 29.99; [s markEnd];
    check(s.loopEnd < 29.9, @"a loop to the end stops before TikTok restarts the video");
    [p pause]; [p.seeks removeAllObjects]; p.currentPlaybackTime = 29.95; run(p, 1);
    check(p.seeks.count == 0, @"a paused loop stays where you put it");
    [p play];

    // A new video starts clean
    [s setRate:1.4];
    check(near(p.playbackRate, 1.4), @"fine speed");
    FakePlayer *q = video(@"ben", 30);
    [s playerDidShow:q];
    [s playerDidHide:p];
    check(s.player == q && !s.looping && s.steppedFrame == -1 && near(s.rate, 1), @"the next video has no loop and normal speed");
    check(near(p.playbackRate, 1), @"the old one is handed back at its own speed");
    q.currentPlaybackTime = 5; [s markStart];
    [s playerDidShow:q];
    check(near(s.loopStart, 5), @"coming back to the same video keeps its loop");
    q.model = video(@"ben", 30).model;
    [s playerDidShow:q];
    check(s.loopStart < 0, @"the same player with another video does not");

    // Speed: the older setting forces every setPlaybackRate:
    q.speedControlService.forced = 2;
    [s setRate:1.5];
    check(near(q.playbackRate, 1.5), @"your pick beats the global speed setting");

    // Speed per creator
    check(!s.keepsRateForCreator, @"nothing is kept unless asked");
    s.keepsRateForCreator = YES;
    [s setRate:1.75];
    check(near([[SovereignPlayer creatorRates][@"ben"][@"rate"] doubleValue], 1.75), @"kept, and follows later changes");
    FakePlayer *r = video(@"anna", 30);
    [s playerDidShow:r];
    check(near(s.rate, 1), @"someone else plays normally");
    r = video(@"ben", 30);
    [s playerDidShow:r];
    check(near(s.rate, 1.75) && s.keepsRateForCreator, @"that creator plays at the kept speed");
    r.speedControlService.rate = 1; settle(0.8);
    check(near(s.rate, 1.75), @"even if TikTok sets its own while loading");
    r = video(@"ben", 30);
    [s playerDidShow:r];
    [s setRate:1]; s.keepsRateForCreator = NO;
    settle(0.8);
    check(near(s.rate, 1) && ![SovereignPlayer creatorRates].count, @"a pick in the first second stands, and forgetting works");
    set(@"sov_player_speeds", @{@"cat": @"garbage"});
    r = video(@"cat", 30);
    [s playerDidShow:r];
    check(near(s.rate, 1), @"a damaged entry is ignored");
    set(@"sov_player_speeds", @{@"cat": @{@"rate": @2, @"name": @"cat"}});
    set(@"sov_player_keep", @NO);
    r = video(@"cat", 30);
    [s playerDidShow:r];
    check(near(s.rate, 1), @"the switch turns kept speeds off");
    set(@"sov_player_keep", @YES);

    // Sleep after minutes
    p = video(@"anna", 600);
    [s playerDidShow:p];
    [s sleepAfterMinutes:1];
    run(p, 50);
    check(p.volume == 1 && p.isPlaying, @"nothing happens until the last seconds");
    run(p, 6);
    check(p.volume < 0.6 && p.volume > 0.05 && p.isPlaying, @"then it fades");
    q = video(@"anna", 600);
    [s playerDidShow:q];
    run(q, 1);
    check(p.volume == 1 && q.volume < 0.5 && s.sleep == SovSleepTimer, @"the timer and the fade carry over to the next video");
    run(q, 4);
    check(!q.isPlaying && s.sleep == SovSleepOff, @"and it pauses");
    settle(0.7);
    check(q.volume == 1, @"volume is back for the next play");
    [q play];
    [s sleepAfterMinutes:1]; run(q, 55); [s cancelSleep];
    check(q.volume == 1, @"turning it off mid-fade restores the volume");
    [s sleepAfterMinutes:1]; run(q, 5); now += 3600; [s tick];
    check(q.isPlaying && s.sleep == SovSleepOff, @"a timer that passed while iOS had TikTok frozen is dropped");
    [s sleepAfterMinutes:1]; [s playerDidHide:q];
    run(nil, 65);
    q = video(@"anna", 600);
    [s playerDidShow:q]; run(q, 0.1);
    check(!q.isPlaying, @"with no video at the deadline, the next one stops");

    // Sleep at the end of the video
    p = video(@"anna", 30);
    [s playerDidShow:p];
    p.currentPlaybackTime = 10; [s markStart]; p.currentPlaybackTime = 12; [s markEnd];
    [s sleepAtEndOfVideo];
    check(!s.looping, @"end of video needs the loop gone");
    p.currentPlaybackTime = 15;
    run(p, 5);
    check(p.isPlaying && p.volume == 1, @"plays on");
    run(p, 9.5);
    check(p.volume < 0.2, @"fades towards the end");
    run(p, 0.6);
    check(!p.isPlaying && p.currentPlaybackTime > 29, @"pauses before it starts over");
    [p play];
    [s sleepAtEndOfVideo];
    [s playerDidShow:video(@"anna", 30)];
    check(s.sleep == SovSleepOff, @"moving on drops it");

    // Volume
    p = video(@"loud", 30);
    p.model.video.meta.loudness = @(-8);
    [s playerDidShow:p];
    check(p.volume == 1, @"off means untouched");
    set(@"sov_player_even", @YES);
    p = video(@"loud", 30);
    p.model.video.meta.loudness = @(-8);
    [s playerDidShow:p];
    check(near(p.volume, 0.501), @"a loud video is turned down");
    [s playerDidHide:p];
    check(p.volume == 1, @"and handed back at full volume");
    p = video(@"loud", 30);
    p.model.video.meta.loudness = @(-8);
    engine.audioEffectEnabled = YES;
    [s playerDidShow:p];
    check(p.volume == 1, @"not when TikTok levels it already");
    p = video(@"loud", 30);
    p.model.video.meta.loudness = @(-8);
    TTKMediaPlayerViewController *box = [TTKMediaPlayerViewController new];
    box.runtime = [TTKMediaPlayerRuntime new];
    [box.runtime setEngine:[TTVideoEngine new]];
    [p.volumeControlService.playControlService setPlayerController:box];
    [s playerDidShow:p];
    check(near(p.volume, 0.501), @"works on TikTok's other player stack");
    [p.volumeControlService.playControlService setPlayerController:nil];
    [p setVolumn:1];
    check(p.volume == 1, @"no engine to ask, no change");

    // A session card covers the feed: nothing here may start a video under it.
    UIViewController *feed = [UIViewController new], *cell = [UIViewController new];
    [feed addChildViewController:cell];
    p = video(@"rest", 30);
    p.container = cell;
    [s playerDidShow:p];
    [s beginScrub]; [s scrubTo:4];
    set(@"sov_session", @YES);
    [[SovereignSession shared] feedAppeared:feed];
    check([[SovereignSession shared] isHolding:feed], @"a card is up");
    [s endScrub]; run(p, 0.8);
    check(!p.isPlaying, @"letting go of the bar does not start the video under it");
    [s togglePlay];
    check(!p.isPlaying, @"nor does the play button");
    set(@"sov_session", @NO);
    [[SovereignSession shared] performSelector:@selector(open)];
    [s togglePlay];
    check(p.isPlaying, @"afterwards it plays again");
    [p pause]; [s togglePlay];

    // Switched off in the middle of a loud video, by way of the settings.
    [SovereignPlayer install];
    set(@"sov_player_even", @YES);
    p = video(@"loud", 30);
    p.model.video.meta.loudness = @(-8);
    TTKMediaVolumeControlService *cellVolume = p.volumeControlService;
    [cellVolume setVolumn:1];
    check(near(cellVolume.raw, 0.501), @"turned down");
    set(@"sov_player_even", @NO);
    settle(0.2);
    check(cellVolume.raw == 1, @"and set back at once, also for the next video in that cell");

    // Nothing to control
    [s playerDidShow:p];
    [s playerDidShow:(id)[NSObject new]];
    check(s.player == p, @"an unknown player is ignored");
    @autoreleasepool { FakePlayer *gone = video(@"x", 30); [s playerDidShow:gone]; }
    [s tick]; [s step:1]; [s togglePlay]; [s markStart]; [s setRate:2]; [s scrubTo:4]; [s sleepAtEndOfVideo];
    check(s.player == nil && s.duration == 0 && s.sleep == SovSleepOff, @"a released player is harmless");
    __block NSString *said = nil;
    [s saveFrame:^(BOOL ok, NSString *m) { said = ok ? nil : m; }];
    check([said isEqual:@"Couldn\u2019t read this frame"], @"saving with no frame says so");

    printf(failed ? "%d FAILED\n" : "all passed\n", failed);
    return failed != 0;
} }
