#import "SovereignPlayer.h"
#import "SovereignCore.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignMoments.h"
#import "SovereignInspector.h"
#import "SovereignSession.h"
#import "SovereignSheet.h"
#import <Photos/Photos.h>
#import <objc/message.h>

static NSString *const kEven = @"sov_player_even";
static NSString *const kCreatorRates = @"sov_player_speeds";   // user ID: {rate, name}
static const double kFade = 8;          // seconds the sleep timer takes to go quiet
static const double kShortestLoop = 0.3;
static const double kLoud = -14;        // LUFS. Louder than this gets turned down to it.

#pragma mark - Plain arithmetic

double SovSnapRate(double rate) {
    return MIN(3, MAX(0.5, round(rate * 20) / 20));
}

NSString *SovRateText(double rate) {
    return [NSString stringWithFormat:@"%gx", round(rate * 100) / 100];
}

NSString *SovTimeText(double seconds) {
    long c = lround(MAX(0, isfinite(seconds) ? seconds : 0) * 100);
    long s = c / 100;
    return s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld.%02ld", s / 3600, s / 60 % 60, s % 60, c % 100]
                     : [NSString stringWithFormat:@"%ld:%02ld.%02ld", s / 60, s % 60, c % 100];
}

double SovScrubScale(double away) {
    return away < 50 ? 1 : away < 110 ? 0.5 : away < 170 ? 0.25 : 0.1;
}

// Loudness arrives as a number or a string, and 0 or nothing when unmeasured.
static double sovLUFS(id meta, NSString *key) {
    id v = sovValue(meta, key);
    double n = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
    return n < 0 && n > -70 ? n : -70;
}

// TikTok makes a picture from the decoder's buffer. For about one video in four there is no
// such buffer (2 of 7 on the phone); then what is on the screen is taken, from the view that
// holds only the video.
UIImage *SovFrameOf(id<SovFeedPlayer> player) {
    UIImage *frame = [player respondsToSelector:@selector(currentFrameAsImage)] ? [player currentFrameAsImage] : nil;
    if ([frame isKindOfClass:[UIImage class]] && frame.size.width >= 2 && frame.size.height >= 2) return frame;
    UIView *view = player ? sovValue(player, @"view") : nil;
    view = [view isKindOfClass:[UIView class]] ? view.subviews.firstObject : nil;
    CGSize size = view.bounds.size;
    if (!view.window || size.width < 2 || size.height < 2) return nil;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = view.window.screen.scale;
    f.opaque = YES;
    __block BOOL drawn = NO;
    frame = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        drawn = [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:NO];
    }];
    return drawn ? frame : nil;
}

double SovLoudnessGain(id meta) {
    if (!meta) return 1;
    // The loudest three seconds count as well: quiet talk with one scream in it
    // averages out as a quiet video.
    double level = MAX(sovLUFS(meta, @"loudness"), sovLUFS(meta, @"maximumShortTermLoudness") - 5);
    return level <= kLoud ? 1 : MAX(0.25, pow(10, (kLoud - level) / 20));
}

#pragma mark - The engine under the player

@protocol SovEngineParts <NSObject>
- (id)playControlService;        // on the services
- (id)sharedSourceInfoService;
- (id)playerController;          // on TTKMediaPlayControlService
- (id)awemeModel;                // on TTKMediaSharedSourceInfoService
- (id)runtime;                   // on TTKMediaPlayerViewController
- (id)engine;                    // on TTKMediaPlayerRuntime
- (id)player;                    // on IESOwnPlayerWrapper
- (BOOL)audioEffectEnabled;      // on TTVideoEngine, B16@0:8
- (void)setPlaybackRate:(double)rate coefficientConfig:(NSDictionary *)config;   // TTKMediaSpeedControlService, v32@0:8d16@24
@end

#define SOV_GET(obj, name) ([(obj) respondsToSelector:@selector(name)] ? [(id<SovEngineParts>)(obj) name] : nil)

// TikTok has two player stacks and picks one per launch. Both end in TTVideoEngine.
static id sovEngine(id playerController) {
    id runtime = SOV_GET(playerController, runtime);
    return runtime ? SOV_GET(runtime, engine) : SOV_GET(playerController, player);
}

// TikTok can level loudness itself. When it does, or when we cannot tell, keep out:
// turning a video down twice is worse than leaving it loud.
static BOOL sovTikTokLevels(id playerController) {
    id engine = sovEngine(playerController);
    return ![engine respondsToSelector:@selector(audioEffectEnabled)] || [(id<SovEngineParts>)engine audioEffectEnabled];
}

#pragma mark - The player

@interface SovereignPlayer ()
@property (nonatomic, weak, readwrite) id<SovFeedPlayer> player;
@property (nonatomic, copy) NSString *itemID;
@property (nonatomic, readwrite) double loopStart, loopEnd;
@property (nonatomic, readwrite) SovSleep sleep;
@property (nonatomic, readwrite) NSInteger steppedFrame;
@property (nonatomic) double seekTarget, seekSentAt;     // target is -1 once the engine has answered
@property (nonatomic) double queuedSeek;                 // latest scrub position not sent yet, or -1
@property (nonatomic) NSUInteger seekTicket;
@property (nonatomic) BOOL scrubbing, resumeAfterScrub;
@property (nonatomic) double rateBefore;                 // TikTok's own rate, 0 if we never changed it
@property (nonatomic) BOOL rateTouched;                  // you picked a speed for this video
@property (nonatomic) double paced;                      // the speed asked for with -paceAt:, or 1
@property (nonatomic) BOOL held;                         // TikTok went to a speed of its own since then
@property (nonatomic) BOOL faded, abrupt;                // abrupt: end with the video, without a fade
@property (nonatomic) double sleepAt, lastTick, lastTime;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) NSTimer *darkTimer;             // does the same when the screen is off
@property (nonatomic) NSTimeInterval drewAt;                  // the last time the screen called
@property (nonatomic, strong) NSTimer *slowTimer;
@end

NSNotificationName const SovPlayerShownNotification = @"SovPlayerShown";

static BOOL sovRawVolume;   // main thread: let the next setVolumn: through unscaled
static double sovHush = 1;  // main thread
static NSHashTable *sovHushed(void);
static NSHashTable *sovMuted(void);
NSNotificationName const SovPlayerSleptNotification = @"SovPlayerSlept";

// The volume services that were turned down. TikTok keeps them for the videos that
// come later in the same cell, so each is set back when it is no longer wanted.
static NSHashTable *sovTurnedDown(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}

// A session card lies over the feed. TikTok's own starts are refused there, but
// -play goes straight to the player, so it is asked here.
static BOOL sovHeld(id<SovFeedPlayer> p) {
    return [p respondsToSelector:@selector(container)] && [[SovereignSession shared] isHolding:[p container].parentViewController];
}

@implementation SovereignPlayer

+ (instancetype)shared {
    static SovereignPlayer *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

+ (void)install {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud registerDefaults:@{@"sov_player": @YES, @"sov_player_keep": @YES, kEven: @NO}];
    [ud addObserver:[self shared] forKeyPath:kEven options:0 context:NULL];
    [SovereignHub addAction:@"Playback" symbol:@"slider.horizontal.below.rectangle" order:30 visible:^BOOL { return [SovereignManager on:@"sov_player"]; }
                    handler:^(id model, UIViewController *from) { [SovPlayerPanel presentFrom:from model:model]; }];
    [SovSheetController install];
    [SovereignRegistry addSection:@"Playback" rows:@[
        @{@"key": @"sov_player", @"title": @"Playback controls",
          @"detail": @"In the Sovereign menu. You can jump around in a video, go frame by frame, loop it, change the speed or set a sleep timer."},
        @{@"key": @"sov_player_sheet", @"title": @"Preview pictures for long videos",
          @"detail": @"Shows small pictures of the video in Playback. Tap one to jump to that part."},
        @{@"key": @"sov_player_keep", @"title": @"Remember my speed for each creator",
          @"detail": @"If you change the speed in Playback, Sovereign uses it for all of that creator\u2019s videos. This comes before Always play at one speed."},
        @{@"title": @"Saved speeds", @"detail": @"See or delete the speeds Sovereign remembers for creators.",
          @"action": ^(UIViewController *from) {
            SovCreatorSpeedsController *list = [SovCreatorSpeedsController new];
            if (from.navigationController) [from.navigationController pushViewController:list animated:YES];
            else [from presentViewController:sovNav(list) animated:YES completion:nil];
        }},
        @{@"key": kEven, @"title": @"Turn down loud videos",
          @"detail": @"Turns the volume down when a video is much louder than most."},
    ]];
}

- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([SovereignManager on:kEven]) { [self.player setVolumn:1]; return; }   // scaled in +volume:forService:
        for (id service in sovTurnedDown().allObjects) {
            if ([service respondsToSelector:@selector(setVolumn:)]) [(id<SovFeedPlayer>)service setVolumn:1];
        }
        [sovTurnedDown() removeAllObjects];
    });
}

- (instancetype)init {
    if ((self = [super init])) {
        _clock = ^{ return [NSDate timeIntervalSinceReferenceDate]; };
        [self p_forgetVideo];
    }
    return self;
}

#pragma mark Which video

static BOOL sovUsable(id player) {
    return [player respondsToSelector:@selector(seekToTime:completion:)] &&
           [player respondsToSelector:@selector(currentPlaybackTime)] &&
           [player respondsToSelector:@selector(changeSpeed:logExtraDict:ignoreTrack:)] &&
           [player respondsToSelector:@selector(setVolumn:)];
}

- (void)playerDidShow:(id<SovFeedPlayer>)player {
    if (!sovUsable(player)) return;
    [self p_hush:player];
    NSString *item = sovString([player model], @"itemID");
    // TikTok says this again when you come back from another screen.
    if (player == self.player && (item == self.itemID || [item isEqual:self.itemID])) return;
    [self p_leave];
    self.player = player;
    self.itemID = item;
    if ([SovereignManager on:kEven] && ![sovMuted() containsObject:player]) [player setVolumn:1];   // scaled in +volume:forService:
    [self p_applyKeptRate];
    // The engine can still be loading here, and TikTok sets its own speed when it is done.
    __weak SovereignPlayer *weakSelf = self;
    __weak id weakPlayer = player;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SovereignPlayer *me = weakSelf;
        if (me && weakPlayer && me.player == weakPlayer && [me.itemID isEqual:item] && !me.rateTouched) [me p_applyKeptRate];
    });
    [[SovereignPlace shared] shown:player];
    [self p_changed];
    [[NSNotificationCenter defaultCenter] postNotificationName:SovPlayerShownNotification object:self];
}

- (void)playerDidHide:(id<SovFeedPlayer>)player {
    if (!player || player != self.player) return;
    [[SovereignPlace shared] note:player];
    [self p_leave];
    self.player = nil;
    self.itemID = nil;
    [self p_changed];
}

// Hands the player back the way TikTok had it, then forgets everything about it.
- (void)p_leave {
    id<SovFeedPlayer> p = self.player;
    if (p) {
        if (self.rateBefore > 0) [p changeSpeed:self.rateBefore logExtraDict:@{} ignoreTrack:YES];
        if (self.faded || [SovereignManager on:kEven]) {
            sovRawVolume = YES;
            [p setVolumn:1];
            sovRawVolume = NO;
            if (sovHush < 1) [sovHushed() addObject:p];          // so that it is put right when it comes back
        }
    }
    [self p_forgetVideo];
}

- (void)p_forgetVideo {
    self.loopStart = self.loopEnd = self.seekTarget = self.queuedSeek = -1;
    self.steppedFrame = -1;
    self.seekTicket++;                 // answers to earlier seeks no longer count
    self.scrubbing = self.resumeAfterScrub = self.faded = self.rateTouched = self.held = NO;
    self.paced = 1;
    self.rateBefore = self.lastTime = 0;
    if (self.sleep == SovSleepEndOfVideo) self.sleep = SovSleepOff;
}

- (void)p_changed {
    [self p_schedule];
    if (self.onChange) self.onChange();
}

#pragma mark Time

- (double)duration {
    double d = [self.player duration];
    return isfinite(d) && d > 0 ? d : 0;
}

- (double)time {
    if (self.queuedSeek >= 0) return self.queuedSeek;
    if (self.seekTarget >= 0 && self.clock() - self.seekSentAt < 1) return self.seekTarget;
    double t = [self.player currentPlaybackTime];
    return isfinite(t) ? MAX(0, t) : 0;
}

- (double)fps {
    double fps = sovInteger([self.player bsModel], @"fps");   // AWEVideoBSModel.fps, q
    return fps >= 10 && fps <= 120 ? fps : 30;
}

- (void)togglePlay {
    id<SovFeedPlayer> p = self.player;
    self.steppedFrame = -1;
    if ([p isPlaying]) [p pause]; else if (!sovHeld(p)) [p play];
}

- (double)p_clamp:(double)t {
    double d = self.duration;
    return MAX(0, d > 0 ? MIN(t, d - 0.02) : t);
}

// One seek at a time. A finger moves faster than the decoder can follow, so while
// one is on its way only the latest position is kept.
- (void)p_seekTo:(double)t {
    id<SovFeedPlayer> p = self.player;
    if (!p) return;
    t = [self p_clamp:t];
    if (self.seekTarget >= 0 && self.clock() - self.seekSentAt < 0.5) {
        self.queuedSeek = t;
        return;
    }
    self.queuedSeek = -1;
    self.seekTarget = t;
    self.lastTime = t;
    self.seekSentAt = self.clock();
    NSUInteger ticket = ++self.seekTicket;
    double sent = self.seekSentAt;
    __weak SovereignPlayer *weakSelf = self;
    [p seekToTime:t completion:^(BOOL ok) {
        dispatch_block_t answered = ^{
            if (ticket == weakSelf.seekTicket) [weakSelf p_logSeek:t took:weakSelf.clock() - sent];
            [weakSelf p_seekAnswered:ticket];
        };
        if ([NSThread isMainThread]) answered(); else dispatch_async(dispatch_get_main_queue(), answered);
    }];
}

- (void)p_seekAnswered:(NSUInteger)ticket {
    if (ticket != self.seekTicket) return;
    self.seekTarget = -1;
    if (self.queuedSeek >= 0) [self p_seekTo:self.queuedSeek];
    else [self p_resumeIfDone];
}

// How exact this phone's engine is, for the inspector log. The first few per launch.
- (void)p_logSeek:(double)asked took:(double)seconds {
    static int left = 30;
    if (left-- <= 0) return;
    [SovereignInspector log:[NSString stringWithFormat:@"player: seek %@ asked %.3f, engine says %.3f, %.0f ms",
        self.steppedFrame >= 0 ? @"(step)" : self.looping && !self.scrubbing ? @"(loop)" : @"(scrub)",
        asked, [self.player currentPlaybackTime], seconds * 1000]];
}

- (NSString *)report {
    id<SovFeedPlayer> p = self.player;
    if (!p) return @"player: none";
    id control = [p respondsToSelector:@selector(playerController)] ? [(id<SovEngineParts>)p playerController] : nil;
    id meta = sovValue(sovValue([p model], @"video"), @"meta");
    return [NSString stringWithFormat:@"player: %@ > %@, %.2f s, %g fps, rate %g, loudness %@, loudest %@, TikTok levels it: %@",
        [control class], [sovEngine(control) class], self.duration, self.fps, self.rate,
        sovValue(meta, @"loudness") ?: @"unknown", sovValue(meta, @"maximumShortTermLoudness") ?: @"unknown",
        sovTikTokLevels(control) ? @"yes or cannot tell" : @"no"];
}

- (void)p_resumeIfDone {
    if (self.scrubbing || !self.resumeAfterScrub) return;
    self.resumeAfterScrub = NO;
    if (!sovHeld(self.player)) [self.player play];
}

- (void)beginScrub {
    if (self.scrubbing) return;
    self.scrubbing = YES;
    self.steppedFrame = -1;
    if ([self.player isPlaying]) {
        self.resumeAfterScrub = YES;
        [self.player pause];
    }
}

- (void)scrubTo:(double)time {
    self.steppedFrame = -1;
    [self p_seekTo:time];
}

- (void)endScrub {
    self.scrubbing = NO;
    if (self.seekTarget < 0) [self p_resumeIfDone];   // otherwise when the last seek is answered, or in -tick
}

- (void)step:(NSInteger)frames {
    id<SovFeedPlayer> p = self.player;
    double fps = self.fps, d = self.duration;
    if (!p || d <= 0) return;
    if ([p isPlaying]) [p pause];
    self.resumeAfterScrub = NO;
    // Count from the last frame we asked for: the clock may report the nearest
    // audio packet, and stepping from that would stick or skip.
    NSInteger frame = self.steppedFrame;
    if (frame < 0 || fabs(self.time - frame / fps) > 0.25) frame = lround(self.time * fps);
    frame = MIN(MAX(0, frame + frames), MAX(0, lround(d * fps) - 1));
    self.steppedFrame = frame;
    // A quarter of a frame early, so rounding never lands on the one after.
    [self p_seekTo:(frame - 0.25) / fps];
}

#pragma mark Loop

- (BOOL)looping { return self.loopStart >= 0 && self.loopEnd >= 0; }

- (BOOL)markStart { return [self p_mark:YES]; }
- (BOOL)markEnd { return [self p_mark:NO]; }

- (BOOL)p_mark:(BOOL)start {
    if (!self.player) return NO;
    double now = self.time, other = start ? self.loopEnd : self.loopStart;
    // A loop that ends with the video would let TikTok restart it, or move on.
    now = MIN(now, MAX(0, self.duration - 0.15));
    if (other >= 0 && fabs(other - now) < kShortestLoop) return NO;
    if (start) self.loopStart = now; else self.loopEnd = now;
    if (self.looping && self.loopStart > self.loopEnd) {
        double t = self.loopStart;
        self.loopStart = self.loopEnd;
        self.loopEnd = t;
    }
    if (self.looping && self.sleep == SovSleepEndOfVideo) self.sleep = SovSleepOff;   // it would never end
    [self p_changed];
    return YES;
}

- (void)clearLoop {
    self.loopStart = self.loopEnd = -1;
    [self p_changed];
}

- (void)p_loopTick:(id<SovFeedPlayer>)p {
    if (!self.looping || self.scrubbing || self.seekTarget >= 0 || ![p isPlaying]) return;
    double t = [p currentPlaybackTime];
    // Half a display frame early, because the seek itself takes a moment.
    BOOL past = t >= self.loopEnd - 0.008 * MAX(1, [p playbackRate]);
    BOOL restarted = self.lastTime > self.loopEnd - 0.5 && t < self.loopStart - 0.1;
    self.lastTime = t;
    if (past || restarted) [self p_seekTo:self.loopStart];
}

#pragma mark Speed

- (double)rate {
    double r = [self.player playbackRate];
    return r > 0 ? r : 1;
}

- (void)setRate:(double)rate {
    self.rateTouched = YES;
    [self p_setRate:SovSnapRate(rate)];
    if (self.keepsRateForCreator) [self p_keep:YES];
    if (self.onChange) self.onChange();
}

- (void)p_setRate:(double)rate {
    id<SovFeedPlayer> p = self.player;
    if (!p) return;
    if (self.rateBefore <= 0) self.rateBefore = self.rate;
    [p changeSpeed:rate logExtraDict:@{} ignoreTrack:YES];
    if (fabs([p playbackRate] - rate) < 0.011) return;
    // The older "Playback speed" setting rewrites every setPlaybackRate:. A speed
    // picked for this video wins, so use the variant below it. The tiny offset
    // keeps TikTok's table from nudging exactly 0.5, 1.5 and 2.
    id service = [p respondsToSelector:@selector(speedControlService)] ? [p speedControlService] : nil;
    if ([service respondsToSelector:@selector(setPlaybackRate:coefficientConfig:)]) {
        [(id<SovEngineParts>)service setPlaybackRate:rate + 1e-6 coefficientConfig:@{}];
    }
}

// A speed TikTok is at without having been asked from here is somebody's choice: its menu,
// or a finger held down for 2x, which ends at the speed it began with or at 1. A change
// straight to 1 is "Normal" in the menu, and holds for the rest of the video.
- (BOOL)rateIsYours {
    NSNumber *all = [SovereignManager on:@"sov_oneSpeed"] ? [NSUserDefaults.standardUserDefaults objectForKey:@"sov_oneSpeedRate"] : nil;
    if (self.rateTouched || (all && fabs(all.doubleValue - 1) > 0.011)) return YES;
    if ([SovereignManager on:@"sov_player_keep"] && self.keepsRateForCreator) return YES;
    double now = self.rate;
    BOOL normal = fabs(now - 1) < 0.011, ours = fabs(now - self.paced) < 0.011;
    if (!normal && !ours) { self.held = YES; return YES; }
    if (!ours && !self.held) { self.rateTouched = YES; return YES; }
    if (!ours) self.paced = 1;             // the finger is off, and TikTok went back to normal
    self.held = NO;
    return NO;
}

// TikTok's menu came through here. So does a finger that lets go, and it goes back to the
// speed it found (-[TTKFeedInteractionMainView longPressSpeedAction:] keeps that one).
- (void)menuSet:(double)rate from:(double)before in:(id)service {
    id<SovFeedPlayer> p = self.player;
    if (!p || ![p respondsToSelector:@selector(speedControlService)] || [p speedControlService] != service) return;
    if (fabs(rate - self.paced) < 0.011 && fabs(before - self.paced) > 0.011) return;
    self.rateTouched = YES;
    if (self.rateBefore > 0) self.rateBefore = rate;     // what the player goes back to when you leave
}

- (void)paceAt:(double)rate {
    if (!self.player || self.rateIsYours) return;
    self.paced = MIN(3, MAX(1, rate));
    if (fabs(self.rate - self.paced) > 0.011) [self p_setRate:self.paced];
}

- (id)p_creator { return sovValue([self.player model], @"author"); }

- (NSString *)creatorHandle {
    id author = self.p_creator;
    return sovString(author, @"userID") ? sovString(author, @"customID") ?: sovString(author, @"nickname") : nil;
}

+ (NSDictionary *)creatorRates {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kCreatorRates];
    NSSet *good = [d keysOfEntriesPassingTest:^BOOL(id key, id kept, BOOL *stop) {
        return [kept isKindOfClass:[NSDictionary class]] && [kept[@"rate"] isKindOfClass:[NSNumber class]] &&
               [kept[@"name"] isKindOfClass:[NSString class]];
    }];
    return good.count ? [d dictionaryWithValuesForKeys:good.allObjects] : @{};
}

+ (void)forgetCreator:(NSString *)userID {
    NSMutableDictionary *d = [self.creatorRates mutableCopy];
    if (userID) [d removeObjectForKey:userID]; else [d removeAllObjects];
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kCreatorRates];
}

- (BOOL)keepsRateForCreator {
    NSString *user = sovString(self.p_creator, @"userID");
    return user && [SovereignPlayer creatorRates][user] != nil;
}

- (void)setKeepsRateForCreator:(BOOL)keeps {
    [self p_keep:keeps];
    if (self.onChange) self.onChange();
}

- (void)p_keep:(BOOL)keep {
    NSString *user = sovString(self.p_creator, @"userID");
    if (!user) return;
    if (!keep) { [SovereignPlayer forgetCreator:user]; return; }
    NSMutableDictionary *d = [[SovereignPlayer creatorRates] mutableCopy];
    d[user] = @{@"rate": @(SovSnapRate(self.rate)), @"name": self.creatorHandle ?: @""};
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kCreatorRates];
}

- (void)p_applyKeptRate {
    if (![SovereignManager on:@"sov_player_keep"]) return;
    NSString *user = sovString(self.p_creator, @"userID");
    double rate = user ? [[SovereignPlayer creatorRates][user][@"rate"] doubleValue] : 0;
    if (rate > 0 && fabs(rate - self.rate) > 0.011) [self p_setRate:SovSnapRate(rate)];
}

#pragma mark Volume

+ (double)volume:(double)volume forService:(id)service {
    if ([NSThread isMainThread]) volume *= sovHush;              // whoever asks, and for whatever: it is dark
    if (![SovereignManager on:kEven] || ([NSThread isMainThread] && sovRawVolume)) return volume;
    id control = SOV_GET(service, playControlService);
    if (sovTikTokLevels(SOV_GET(control, playerController))) return volume;
    id model = SOV_GET(SOV_GET(service, sharedSourceInfoService), awemeModel);
    double gain = SovLoudnessGain(sovValue(sovValue(model, @"video"), @"meta"));
    if (gain < 1 && [NSThread isMainThread]) [sovTurnedDown() addObject:service];
    return volume * gain;
}

// The players that are quieter than TikTok made them.
static NSHashTable *sovHushed(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
static NSHashTable *sovMuted(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
+ (void)mute:(id<SovFeedPlayer>)p on:(BOOL)on {
    if (!sovUsable(p)) return;
    if (on) [sovMuted() addObject:p]; else [sovMuted() removeObject:p];
    [p setVolumn:on ? 0 : 1];
}
- (void)p_hush:(id<SovFeedPlayer>)p {
    if (!p || [sovMuted() containsObject:p] || (sovHush >= 1 && ![sovHushed() containsObject:p])) return;
    if (sovHush < 1) [sovHushed() addObject:p]; else [sovHushed() removeObject:p];
    if (p != self.player || !self.faded) [p setVolumn:1];    // scaled in +volume:forService:
}
+ (void)setHush:(double)hush {
    hush = MIN(MAX(hush, 0), 1);
    if (hush == sovHush) return;
    sovHush = hush;
    [[self shared] p_hush:[self shared].player];
}
+ (void)keepMuted { for (id<SovFeedPlayer> p in sovMuted().allObjects) [p setVolumn:0]; }
- (void)playerWillShow:(id<SovFeedPlayer>)player {
    // The last moment at which the one on screen still knows where it is.
    if (self.player && player != self.player) [[SovereignPlace shared] note:self.player];
    if (sovUsable(player)) [self p_hush:player];
}

#pragma mark Sleep

- (double)sleepLeft { return self.sleep == SovSleepTimer ? MAX(0, self.sleepAt - self.clock()) : 0; }

- (void)sleepAfterMinutes:(double)minutes {
    [self p_unfade];
    self.sleep = SovSleepTimer;
    self.sleepAt = self.clock() + minutes * 60;
    self.lastTick = self.clock();
    [self p_changed];
}

- (void)sleepAtEndOfVideo {
    if (!self.player) return;
    [self p_unfade];
    self.loopStart = self.loopEnd = -1;   // a loop never reaches the end
    self.lastTime = 0;
    self.sleep = SovSleepEndOfVideo;
    self.abrupt = NO;
    [self p_changed];
}
- (void)stopAtEndOfVideo {
    [self sleepAtEndOfVideo];
    self.abrupt = YES;
}

- (void)cancelSleep {
    [self p_unfade];
    self.sleep = SovSleepOff;
    [self p_changed];
}

- (void)p_fade:(double)x {
    self.faded = YES;
    [self.player setVolumn:x * x];   // squared: ears hear a straight line as a sudden drop at the end
}

- (void)p_unfade {
    if (!self.faded) return;
    self.faded = NO;
    [self.player setVolumn:1];
}

- (void)p_fallAsleep {
    id<SovFeedPlayer> p = self.player;
    [p pause];
    self.resumeAfterScrub = NO;
    self.sleep = SovSleepOff;
    [self p_changed];
    [[NSNotificationCenter defaultCenter] postNotificationName:SovPlayerSleptNotification object:nil];
    // Bring the volume back only once it is silent, so play works normally later.
    __weak SovereignPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf.sleep == SovSleepOff) [weakSelf p_unfade];
    });
}

- (void)p_sleepTick:(id<SovFeedPlayer>)p {
    if (self.sleep == SovSleepTimer) {
        double now = self.clock(), left = self.sleepAt - now;
        // iOS froze TikTok in the background past the deadline. Opening it again
        // tomorrow should not be met with a video that stops.
        BOOL wasFrozen = now - self.lastTick > 10;
        self.lastTick = now;
        if (left <= 0 && wasFrozen) { [self cancelSleep]; return; }
        if (!p) return;   // a photo post or LIVE: the next video that plays is the one that stops
        if (left <= 0) [self p_fallAsleep];
        else if (left < kFade) [self p_fade:left / kFade];
    } else if (self.sleep == SovSleepEndOfVideo) {
        double d = self.duration, t = [p currentPlaybackTime];
        if (d <= 0 || self.scrubbing || self.seekTarget >= 0) return;
        double left = (d - t) / self.rate, fade = self.abrupt ? 0 : MIN(kFade, d / 3);
        BOOL startedOver = self.lastTime > d - 1.5 && t < 1;
        self.lastTime = t;
        if (left < 0.15 || startedOver) [self p_fallAsleep];
        else if (left < fade) [self p_fade:left / fade];
        else [self p_unfade];   // you scrubbed back
    }
}

#pragma mark Clockwork

// The display link runs only while something needs it: the panel, a loop, or the
// last seconds before sleep. A once-a-second timer covers the wait for sleep.
- (void)p_schedule {
    BOOL near = NO;
    if (self.sleep == SovSleepTimer) near = self.sleepAt - self.clock() < kFade + 1;
    if (self.sleep == SovSleepEndOfVideo) near = (self.duration - [self.player currentPlaybackTime]) / self.rate < kFade + 2;
    BOOL fast = self.looping || (near && self.player);
    BOOL wanted = fast || self.onTick != nil;
    if (wanted && !self.link) {
        self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(drew)];
        [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    } else if (!wanted) {
        [self.link invalidate];
        self.link = nil;
    }
    NSInteger fps = fast ? 60 : 30;
    if (self.link.preferredFramesPerSecond != fps) self.link.preferredFramesPerSecond = fps;

    // With the screen off or the phone locked it draws nothing, and the display link never calls
    // (seen on the phone, 2026-12-28). That is when a sleep timer is needed most.
    if (fast && !self.darkTimer) {
        __weak SovereignPlayer *weakSelf = self;
        self.darkTimer = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
            SovereignPlayer *me = weakSelf;
            if (me.clock() - me.drewAt > 0.2) [me tick];
        }];
        [[NSRunLoop mainRunLoop] addTimer:self.darkTimer forMode:NSRunLoopCommonModes];
    } else if (!fast) {
        [self.darkTimer invalidate];
        self.darkTimer = nil;
    }

    BOOL waiting = self.sleep != SovSleepOff;
    if (waiting && !self.slowTimer) {
        __weak SovereignPlayer *weakSelf = self;
        self.slowTimer = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [weakSelf tick]; }];
        [[NSRunLoop mainRunLoop] addTimer:self.slowTimer forMode:NSRunLoopCommonModes];
    } else if (!waiting) {
        [self.slowTimer invalidate];
        self.slowTimer = nil;
    }
}

- (void)setOnTick:(void (^)(void))onTick {
    _onTick = [onTick copy];
    [self p_schedule];
}

- (void)drew { self.drewAt = self.clock(); [self tick]; }

- (void)tick {
    id<SovFeedPlayer> p = self.player;
    // A seek the engine never answered must not hold up scrubbing or the loop.
    if (self.seekTarget >= 0 && self.clock() - self.seekSentAt > 0.6) [self p_seekAnswered:self.seekTicket];
    [self p_sleepTick:p];
    if (p) [self p_loopTick:p];
    [self p_schedule];
    if (self.onTick) self.onTick();
}

#pragma mark Frame

- (void)saveFrame:(void (^)(BOOL, NSString *))done {
    id<SovFeedPlayer> p = self.player;
    UIImage *image = SovFrameOf(p);
    if (![image isKindOfClass:[UIImage class]] || image.size.width < 2) {
        done(NO, @"Couldn\u2019t read this frame");
        return;
    }
    [SovereignPlayer saveImage:image then:done];
}

+ (void)saveImage:(UIImage *)image then:(void (^)(BOOL, NSString *))done {
    // The same permission as for saved videos (SovereignFiles.m). iOS asks the first time.
    [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        [PHAssetCreationRequest creationRequestForAssetFromImage:image];
    } completionHandler:^(BOOL ok, NSError *error) {
        PHAuthorizationStatus s = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
        BOOL refused = s == PHAuthorizationStatusDenied || s == PHAuthorizationStatusRestricted;
        dispatch_async(dispatch_get_main_queue(), ^{
            done(ok, ok ? @"Saved to Photos" : refused ? @"Allow TikTok to use Photos in the Settings app" : @"Couldn\u2019t save it to Photos");
        });
    }];
}

@end

#pragma mark - Scrubber

// A slider that knows about loop marks, and scrubs finer the further your finger
// is from it.
@interface SovScrubber : UIControl
@property (nonatomic) double value, duration;       // seconds
@property (nonatomic) double loopStart, loopEnd;    // -1 when not set
@property (nonatomic, readonly) double scale;       // of the drag in progress
@end

@implementation SovScrubber {
    UIView *_track, *_fill, *_band, *_thumb, *_a, *_b;
    CGFloat _lastX;
    NSMutableArray<UIGestureRecognizer *> *_held;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _loopStart = _loopEnd = -1;
        _scale = 1;
        UIView *(^bar)(UIColor *) = ^(UIColor *color) {
            UIView *v = [UIView new];
            v.backgroundColor = color;
            v.userInteractionEnabled = NO;
            [self addSubview:v];
            return v;
        };
        _track = bar(UIColor.tertiarySystemFillColor);
        _track.layer.cornerRadius = 3;
        _fill = bar(UIColor.secondaryLabelColor);
        _fill.layer.cornerRadius = 3;
        _band = bar([UIColor.systemOrangeColor colorWithAlphaComponent:0.55]);
        _a = bar(UIColor.systemOrangeColor);
        _b = bar(UIColor.systemOrangeColor);
        _a.layer.cornerRadius = _b.layer.cornerRadius = 1.5;
        _thumb = bar(UIColor.whiteColor);
        _thumb.layer.cornerRadius = 11;
        _thumb.layer.shadowOpacity = 0.25;
        _thumb.layer.shadowRadius = 3;
        _thumb.layer.shadowOffset = CGSizeMake(0, 1);
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = @"Position";
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    }
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 44); }

- (void)setValue:(double)value { _value = value; [self setNeedsLayout]; }
- (void)setDuration:(double)duration { _duration = duration; [self setNeedsLayout]; }
- (void)setLoopStart:(double)t { _loopStart = t; [self setNeedsLayout]; }
- (void)setLoopEnd:(double)t { _loopEnd = t; [self setNeedsLayout]; }

static const CGFloat kInset = 11;   // half the thumb

- (CGFloat)p_x:(double)seconds {
    CGFloat w = self.bounds.size.width - 2 * kInset;
    return kInset + (self.duration > 0 ? w * MIN(1, MAX(0, seconds / self.duration)) : 0);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, mid = CGRectGetMidY(self.bounds), x = [self p_x:self.value];
    _track.frame = CGRectMake(kInset, mid - 3, w - 2 * kInset, 6);
    _fill.frame = CGRectMake(kInset, mid - 3, x - kInset, 6);
    _thumb.frame = CGRectMake(x - 11, mid - 11, 22, 22);
    _a.hidden = self.loopStart < 0;
    _b.hidden = self.loopEnd < 0;
    _band.hidden = _a.hidden || _b.hidden;
    CGFloat ax = [self p_x:self.loopStart], bx = [self p_x:self.loopEnd];
    _band.frame = CGRectMake(ax, mid - 3, MAX(0, bx - ax), 6);
    _a.frame = CGRectMake(ax - 1.5, mid - 14, 3, 28);
    _b.frame = CGRectMake(bx - 1.5, mid - 14, 3, 28);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (self.duration <= 0) return NO;
    _lastX = [touch locationInView:self].x;
    _scale = 1;
    // Sliding down to scrub finer looks like "close the sheet" to the sheet.
    _held = [NSMutableArray array];
    for (UIView *v = self.superview; v && ![v isKindOfClass:[UIWindow class]]; v = v.superview) {
        for (UIGestureRecognizer *g in v.gestureRecognizers) {
            if ([g isKindOfClass:[UIPanGestureRecognizer class]] && g.enabled) { g.enabled = NO; [_held addObject:g]; }
        }
    }
    // Grab the thumb where it is; anywhere else, jump there.
    if (fabs(_lastX - [self p_x:self.value]) > 30) [self p_moveBy:_lastX - [self p_x:self.value]];
    [self sendActionsForControlEvents:UIControlEventEditingDidBegin];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGPoint p = [touch locationInView:self];
    _scale = SovScrubScale(fabs(p.y - CGRectGetMidY(self.bounds)));
    [self p_moveBy:(p.x - _lastX) * _scale];
    _lastX = p.x;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

- (void)p_moveBy:(CGFloat)points {
    CGFloat w = MAX(1, self.bounds.size.width - 2 * kInset);
    self.value = MIN(self.duration, MAX(0, self.value + points / w * self.duration));
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event { [self p_end]; }
- (void)cancelTrackingWithEvent:(UIEvent *)event { [self p_end]; }
- (void)p_end {
    _scale = 1;
    for (UIGestureRecognizer *g in _held) g.enabled = YES;
    _held = nil;
    [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}

- (NSString *)accessibilityValue {
    return [NSString stringWithFormat:@"%@ of %@", SovTimeText(self.value), SovTimeText(self.duration)];
}
- (void)accessibilityIncrement { [self p_nudge:1]; }
- (void)accessibilityDecrement { [self p_nudge:-1]; }
- (void)p_nudge:(double)seconds {
    self.value = MIN(self.duration, MAX(0, self.value + seconds));
    [self sendActionsForControlEvents:UIControlEventEditingDidBegin];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}
@end

#pragma mark - Panel

@interface SovPlayerPanel () <UIAdaptivePresentationControllerDelegate>
@end

static __weak SovPlayerPanel *sovPanel;   // the one on screen

@implementation SovPlayerPanel {
    UIStackView *_stack, *_controls, *_transport, *_speedRow;
    UILabel *_time, *_status, *_keepLabel;
    SovScrubber *_bar;
    UIButton *_play, *_a, *_b, *_clear, *_speed, *_slower, *_faster, *_sleepButton, *_save;
    UIButton *_pictures;      // only on videos that come with them
    UISwitch *_keep;
    UIView *_keepRow;
    NSString *_note;          // a short message in the status line
    double _noteUntil;
    NSInteger _sleepShown;    // which menu is installed
    BOOL _menuHadVideo;
    NSInteger _playShown;     // 0 play, 1 pause, -1 not drawn yet
    NSTimer *_repeat;
}

#pragma mark Opening

// The feed's own idea of its player, for when the panel is opened on a video that
// was already on screen before the first display callback.
//   AWENewFeedTableViewController -currentPlayer  @16@0:8
static id sovFeedPlayer(UIViewController *vc, int depth) {
    if (!vc || depth > 12) return nil;
    if ([vc isKindOfClass:NSClassFromString(@"AWENewFeedTableViewController")] && vc.viewIfLoaded.window &&
        [vc respondsToSelector:@selector(currentPlayer)]) {
        id p = ((id (*)(id, SEL))objc_msgSend)(vc, @selector(currentPlayer));
        if (sovUsable(p)) return p;
    }
    for (UIViewController *child in vc.childViewControllers) {
        id p = sovFeedPlayer(child, depth + 1);
        if (p) return p;
    }
    return nil;
}

+ (void)presentFrom:(UIViewController *)from model:(id)model {
    if (!from || sovPanel) return;   // the feed above the panel can still be touched, the button too
    SovereignPlayer *player = [SovereignPlayer shared];
    if (!player.player) {
        id found = sovFeedPlayer(from.view.window.rootViewController, 0);
        if (found) [player playerDidShow:found];
    }
    if (!player.player) {
        [self p_alertFrom:from title:@"There\u2019s no video to control"
                  message:@"Playback doesn\u2019t work with photo posts and LIVEs."];
        return;
    }
    [SovereignInspector log:[player report]];
    BOOL wasPlaying = [player.player isPlaying];
    __weak id shown = player.player;
    [from presentViewController:[self new] animated:YES completion:^{
        // TikTok pauses for some screens that cover the feed. This one should not.
        if (wasPlaying && shown && shown == player.player && ![player.player isPlaying] && !sovHeld(player.player)) [player.player play];
    }];
}

+ (void)p_alertFrom:(UIViewController *)from title:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.modalPresentationStyle = UIModalPresentationPageSheet;
        sovHalfSheet(self);                           // as dark as the others, or a bright video shows through
        UISheetPresentationController *sheet = self.sheetPresentationController;
        __weak SovPlayerPanel *weakSelf = self;
        UISheetPresentationControllerDetent *fit =
            [UISheetPresentationControllerDetent customDetentWithIdentifier:@"sov.fit"
                resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> ctx) {
                    return MIN([weakSelf p_height], ctx.maximumDetentValue * 0.75);
                }];
        sheet.detents = @[fit];
        // The video above stays bright, and you can still tap and swipe it.
        sheet.largestUndimmedDetentIdentifier = fit.identifier;
        sheet.prefersGrabberVisible = YES;
        sheet.prefersEdgeAttachedInCompactHeight = YES;
        sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = YES;
        self.preferredContentSize = CGSizeMake(440, 0);
    }
    return self;
}

- (CGFloat)p_height {
    [self loadViewIfNeeded];
    CGFloat w = (self.view.bounds.size.width ?: UIScreen.mainScreen.bounds.size.width) - 40;
    CGSize s = [_stack systemLayoutSizeFittingSize:CGSizeMake(w, 0) withHorizontalFittingPriority:UILayoutPriorityRequired
                           verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return ceil(s.height) + 32;
}

#pragma mark Building

static UIButton *sovButton(NSString *symbol, NSString *title, NSString *label, UIButtonConfiguration *c) {
    if (symbol) {
        c.image = [UIImage systemImageNamed:symbol];
        c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle3];
    }
    c.title = title;
    c.titleLineBreakMode = NSLineBreakByClipping;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    b.accessibilityLabel = label;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return b;
}

static UIFont *sovDigits(UIFontTextStyle style, UIFontWeight weight) {
    CGFloat size = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style
                       compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]].pointSize;
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:size weight:weight]];
}

- (UIButton *)p_repeating:(UIButton *)b step:(SEL)step {
    [b addTarget:self action:step forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(p_hold:)];
    hold.minimumPressDuration = 0.4;
    [b addGestureRecognizer:hold];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // It has to leave the video visible, so text grows a lot but not without end.
    self.view.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    if (@available(iOS 26, *)) {
        // The system gives a partial sheet its own glass. On a bright video that
        // alone is hard to read through.
        self.view.backgroundColor = [UIColor.systemBackgroundColor colorWithAlphaComponent:0.45];
    } else {
        self.view.backgroundColor = UIColor.clearColor;
        UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        back.frame = self.view.bounds;
        back.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:back];
    }

    _time = [UILabel new];
    _time.font = sovDigits(UIFontTextStyleTitle3, UIFontWeightSemibold);
    _time.adjustsFontForContentSizeCategory = YES;
    _time.adjustsFontSizeToFitWidth = YES;
    _time.minimumScaleFactor = 0.5;
    _save = sovButton(@"camera.viewfinder", nil, @"Save this frame to Photos", [UIButtonConfiguration plainButtonConfiguration]);
    [_save addTarget:self action:@selector(p_save) forControlEvents:UIControlEventTouchUpInside];
    UIButton *close = sovButton(@"xmark", nil, @"Close", [UIButtonConfiguration plainButtonConfiguration]);
    [close addTarget:self action:@selector(p_close) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[_time, _save, close]];
    top.alignment = UIStackViewAlignmentCenter;
    _pictures = sovButton(@"square.grid.3x3", nil, @"Pictures of this video", [UIButtonConfiguration plainButtonConfiguration]);
    [_pictures addTarget:self action:@selector(p_showPictures) forControlEvents:UIControlEventTouchUpInside];
    [top insertArrangedSubview:_pictures atIndex:1];
    [_time setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];

    _bar = [SovScrubber new];
    [_bar addTarget:self action:@selector(p_scrubBegan) forControlEvents:UIControlEventEditingDidBegin];
    [_bar addTarget:self action:@selector(p_scrubbed) forControlEvents:UIControlEventValueChanged];
    [_bar addTarget:self action:@selector(p_scrubEnded) forControlEvents:UIControlEventEditingDidEnd];

    _a = sovButton(nil, @"A", @"Start the loop here", [UIButtonConfiguration grayButtonConfiguration]);
    _b = sovButton(nil, @"B", @"End the loop here", [UIButtonConfiguration grayButtonConfiguration]);
    [_a addTarget:self action:@selector(p_markA) forControlEvents:UIControlEventTouchUpInside];
    [_b addTarget:self action:@selector(p_markB) forControlEvents:UIControlEventTouchUpInside];
    UIButton *back = [self p_repeating:sovButton(@"backward.frame.fill", nil, @"Back one frame", [UIButtonConfiguration plainButtonConfiguration])
                                  step:@selector(p_frameBack)];
    UIButton *next = [self p_repeating:sovButton(@"forward.frame.fill", nil, @"Forward one frame", [UIButtonConfiguration plainButtonConfiguration])
                                  step:@selector(p_frameNext)];
    _play = sovButton(@"play.fill", nil, @"Play", [UIButtonConfiguration plainButtonConfiguration]);
    UIButtonConfiguration *big = _play.configuration;
    big.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleLargeTitle];
    _play.configuration = big;
    [_play addTarget:self action:@selector(p_playPause) forControlEvents:UIControlEventTouchUpInside];
    _transport = [[UIStackView alloc] initWithArrangedSubviews:@[_a, back, _play, next, _b]];
    _transport.distribution = UIStackViewDistributionEqualCentering;
    _transport.alignment = UIStackViewAlignmentCenter;

    _status = [UILabel new];
    _status.font = sovDigits(UIFontTextStyleFootnote, UIFontWeightRegular);
    _status.textColor = [UIColor.labelColor colorWithAlphaComponent:0.8];
    _status.adjustsFontForContentSizeCategory = YES;
    _status.numberOfLines = 0;
    _status.textAlignment = NSTextAlignmentCenter;
    UIButtonConfiguration *small = [UIButtonConfiguration plainButtonConfiguration];
    small.buttonSize = UIButtonConfigurationSizeSmall;
    small.contentInsets = NSDirectionalEdgeInsetsMake(0, 8, 0, 0);
    _clear = sovButton(nil, @"Stop looping", nil, small);
    [_clear addTarget:self action:@selector(p_clear) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[_status, _clear]];
    line.alignment = UIStackViewAlignmentCenter;
    line.spacing = 8;
    [_clear setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_clear setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [line.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;

    _slower = [self p_repeating:sovButton(@"minus", nil, @"Slower", [UIButtonConfiguration grayButtonConfiguration]) step:@selector(p_slowerTap)];
    _faster = [self p_repeating:sovButton(@"plus", nil, @"Faster", [UIButtonConfiguration grayButtonConfiguration]) step:@selector(p_fasterTap)];
    _speed = sovButton(nil, @"1x", nil, [UIButtonConfiguration plainButtonConfiguration]);
    _speed.accessibilityHint = @"Shows common speeds";
    _speed.showsMenuAsPrimaryAction = YES;
    [_speed.widthAnchor constraintGreaterThanOrEqualToConstant:76].active = YES;
    [_speed setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    NSMutableArray *rates = [NSMutableArray array];
    for (NSNumber *r in @[@0.5, @0.75, @1, @1.25, @1.5, @1.75, @2, @3]) {
        [rates addObject:[UIAction actionWithTitle:SovRateText(r.doubleValue) image:nil identifier:nil handler:^(UIAction *x) {
            [SovereignPlayer shared].rate = r.doubleValue;
        }]];
    }
    _speed.menu = [UIMenu menuWithTitle:@"Speed" children:rates];
    _speedRow = [[UIStackView alloc] initWithArrangedSubviews:@[_slower, _speed, _faster]];
    _speedRow.alignment = UIStackViewAlignmentCenter;

    _sleepButton = sovButton(@"moon.zzz", @"Sleep", @"Sleep timer", [UIButtonConfiguration grayButtonConfiguration]);
    _sleepButton.showsMenuAsPrimaryAction = YES;
    _sleepShown = _playShown = -1;
    _controls = [[UIStackView alloc] initWithArrangedSubviews:@[_speedRow, _sleepButton]];
    _controls.distribution = UIStackViewDistributionEqualSpacing;
    _controls.alignment = UIStackViewAlignmentCenter;
    _controls.spacing = 12;

    _keepLabel = [UILabel new];
    _keepLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _keepLabel.adjustsFontForContentSizeCategory = YES;
    _keepLabel.numberOfLines = 0;
    _keep = [UISwitch new];
    [_keep addTarget:self action:@selector(p_keepChanged) forControlEvents:UIControlEventValueChanged];
    UIStackView *keep = [[UIStackView alloc] initWithArrangedSubviews:@[_keepLabel, _keep]];
    keep.alignment = UIStackViewAlignmentCenter;
    keep.spacing = 12;
    [_keep setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_keep setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [keep.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    _keepRow = keep;

    _stack = [[UIStackView alloc] initWithArrangedSubviews:@[top, _bar, _transport, line, _controls, keep]];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 4;
    [_stack setCustomSpacing:8 afterView:_controls];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scroll.delaysContentTouches = NO;
    scroll.alwaysBounceVertical = NO;
    [scroll addSubview:_stack];
    [self.view addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[
        [_stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:24],
        [_stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8],
        [_stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:20],
        [_stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-20],
    ]];
    [self p_changed];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self p_layoutForTextSize];
    sovPanel = self;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:SovSessionCoverNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(p_covered) name:SovSessionCoverNotification object:nil];
    __weak SovPlayerPanel *weakSelf = self;
    [SovereignPlayer shared].onTick = ^{ [weakSelf p_tick]; };
    [SovereignPlayer shared].onChange = ^{ [weakSelf p_changed]; };
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self p_stopRepeat];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:SovSessionCoverNotification object:nil];
    if (sovPanel != self) return;
    sovPanel = nil;
    [[SovereignPlayer shared] endScrub];
    [SovereignPlayer shared].onTick = nil;
    [SovereignPlayer shared].onChange = nil;
}

// The feed came to rest behind a card: there is nothing to control any more.
- (void)p_covered { if (sovHeld([SovereignPlayer shared].player)) [self p_close]; }

- (void)traitCollectionDidChange:(UITraitCollection *)before {
    [super traitCollectionDidChange:before];
    [self p_layoutForTextSize];
}

- (void)p_layoutForTextSize {
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.view.traitCollection.preferredContentSizeCategory);
    _controls.axis = large ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    [self.sheetPresentationController invalidateDetents];
}

#pragma mark Showing

- (void)p_note:(NSString *)text {
    _note = [text copy];
    _noteUntil = CACurrentMediaTime() + 2.5;
    [self p_tick];
}

// Setting a configuration redraws the button, so only when something differs.
static void sovSetTitle(UIButton *b, NSString *title) {
    if ([b.configuration.title isEqual:title]) return;
    UIButtonConfiguration *c = b.configuration;
    c.title = title;
    b.configuration = c;
}

// Thirty times a second while the panel is up.
- (void)p_tick {
    SovereignPlayer *player = [SovereignPlayer shared];
    double t = player.time, d = player.duration;
    if (!_bar.tracking) _bar.value = t;
    _bar.duration = d;
    NSString *now = [NSString stringWithFormat:@"%@ / %@", SovTimeText(_bar.value), SovTimeText(d)];
    if (![_time.text isEqual:now]) _time.text = now;

    BOOL playing = [player.player isPlaying];
    if (_playShown != playing) {
        _playShown = playing;
        UIButtonConfiguration *c = _play.configuration;
        c.image = [UIImage systemImageNamed:playing ? @"pause.fill" : @"play.fill"];
        _play.configuration = c;
        _play.accessibilityLabel = playing ? @"Pause" : @"Play";
    }
    sovSetTitle(_speed, SovRateText(player.rate));
    _speed.accessibilityLabel = [@"Speed, " stringByAppendingString:SovRateText(player.rate)];

    if (player.sleep == SovSleepTimer) {
        long left = ceil(player.sleepLeft);
        sovSetTitle(_sleepButton, [NSString stringWithFormat:@"%ld:%02ld", left / 60, left % 60]);
        _sleepButton.accessibilityValue = [NSString stringWithFormat:@"%ld minutes left", (left + 59) / 60];
    }

    NSString *status;
    if (!player.player) status = @"No video on screen";
    else if (_note && CACurrentMediaTime() < _noteUntil) status = _note;
    else if (_bar.tracking) status = _bar.scale == 1 ? @"Slide away from the bar to scrub more precisely"
                                   : _bar.scale == 0.5 ? @"Half speed scrubbing"
                                   : _bar.scale == 0.25 ? @"Quarter speed scrubbing" : @"Fine scrubbing";
    else if (player.steppedFrame >= 0) status = [NSString stringWithFormat:@"Frame %ld of %ld, %g fps", (long)player.steppedFrame + 1,
                                                 lround(d * player.fps), player.fps];
    else if (player.looping) status = [NSString stringWithFormat:@"Looping %.2f seconds", player.loopEnd - player.loopStart];
    else if (player.loopStart >= 0) status = @"The loop starts here. Set B where you want it to end.";
    else if (player.loopEnd >= 0) status = @"The loop ends here. Set A where you want it to start.";
    else status = @"Set A and B to loop part of the video";
    if (![_status.text isEqual:status]) _status.text = status;
}

- (void)p_changed {
    SovereignPlayer *player = [SovereignPlayer shared];
    // No player when you swipe to a photo post or LIVE with the panel open.
    BOOL video = player.player != nil;
    for (UIView *v in @[_bar, _transport, _speedRow, _save]) {
        v.userInteractionEnabled = video;
        v.alpha = video ? 1 : 0.35;
    }
    _pictures.hidden = ![SovSheetController canShow:[player.player model]];
    _bar.loopStart = player.loopStart;
    _bar.loopEnd = player.loopEnd;
    void (^mark)(UIButton *, double, NSString *, NSString *) = ^(UIButton *b, double at, NSString *letter, NSString *label) {
        UIButtonConfiguration *c = at >= 0 ? [UIButtonConfiguration tintedButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
        c.title = letter;
        c.titleLineBreakMode = NSLineBreakByClipping;
        if (at >= 0) c.baseBackgroundColor = c.baseForegroundColor = UIColor.systemOrangeColor;
        b.configuration = c;
        b.accessibilityLabel = label;
        b.accessibilityValue = at >= 0 ? SovTimeText(at) : @"Not set";
    };
    mark(_a, player.loopStart, @"A", @"Start the loop here");
    mark(_b, player.loopEnd, @"B", @"End the loop here");
    _clear.hidden = player.loopStart < 0 && player.loopEnd < 0;
    _status.textAlignment = _clear.hidden ? NSTextAlignmentCenter : NSTextAlignmentNatural;

    NSString *who = player.creatorHandle;
    BOOL showKeep = who && [SovereignManager on:@"sov_player_keep"];
    if (_keepRow.hidden == showKeep) {
        _keepRow.hidden = !showKeep;
        [self.sheetPresentationController invalidateDetents];
    }
    _keepLabel.text = [NSString stringWithFormat:@"Always use this speed for @%@", who ?: @""];
    _keep.on = player.keepsRateForCreator;
    _keep.accessibilityLabel = _keepLabel.text;
    _keepLabel.isAccessibilityElement = NO;

    if (_sleepShown != player.sleep || _menuHadVideo != video) {
        _menuHadVideo = video;
        [self p_installSleepMenu];
    }
    [self p_tick];
}

- (void)p_installSleepMenu {
    SovereignPlayer *player = [SovereignPlayer shared];
    _sleepShown = player.sleep;
    NSMutableArray *items = [NSMutableArray array];
    for (NSNumber *m in @[@5, @15, @30, @45, @60]) {
        [items addObject:[UIAction actionWithTitle:[NSString stringWithFormat:@"%@ minutes", m] image:nil identifier:nil
                                           handler:^(UIAction *x) { [player sleepAfterMinutes:m.doubleValue]; }]];
    }
    UIAction *end = [UIAction actionWithTitle:@"End of this video" image:nil identifier:nil
                                      handler:^(UIAction *x) { [player sleepAtEndOfVideo]; }];
    end.attributes = player.player ? 0 : UIMenuElementAttributesDisabled;
    end.state = player.sleep == SovSleepEndOfVideo ? UIMenuElementStateOn : UIMenuElementStateOff;
    [items addObject:end];
    if (player.sleep != SovSleepOff) {
        UIAction *off = [UIAction actionWithTitle:@"Turn off" image:[UIImage systemImageNamed:@"xmark"] identifier:nil
                                          handler:^(UIAction *x) { [player cancelSleep]; }];
        [items addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[off]]];
    }
    _sleepButton.menu = [UIMenu menuWithTitle:@"Pause the video after" children:items];

    BOOL on = player.sleep != SovSleepOff;
    UIButtonConfiguration *c = on ? [UIButtonConfiguration tintedButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.image = [UIImage systemImageNamed:@"moon.zzz"];
    c.imagePadding = 6;
    c.titleLineBreakMode = NSLineBreakByClipping;
    c.title = player.sleep == SovSleepEndOfVideo ? @"At the end of this video" : @"Sleep";
    if (on) c.baseBackgroundColor = c.baseForegroundColor = UIColor.systemIndigoColor;
    c.titleTextAttributesTransformer = ^(NSDictionary *a) {
        NSMutableDictionary *d = [a mutableCopy];
        d[NSFontAttributeName] = sovDigits(UIFontTextStyleBody, UIFontWeightRegular);
        return d;
    };
    _sleepButton.configuration = c;
    _sleepButton.accessibilityValue = on ? c.title : @"Off";
}

#pragma mark Doing

static void sovTap(void) { [[UISelectionFeedbackGenerator new] selectionChanged]; }

// From below, so that Pictures goes with it.
- (void)p_close { [self.presentingViewController dismissViewControllerAnimated:YES completion:nil]; }
- (void)p_showPictures { [SovSheetController presentFrom:self]; }
- (void)p_playPause { [[SovereignPlayer shared] togglePlay]; [self p_tick]; }
- (void)p_scrubBegan { [[SovereignPlayer shared] beginScrub]; }
- (void)p_scrubbed { [[SovereignPlayer shared] scrubTo:_bar.value]; [self p_tick]; }
- (void)p_scrubEnded { [[SovereignPlayer shared] endScrub]; }
- (void)p_frameBack { [self p_step:-1]; }
- (void)p_frameNext { [self p_step:1]; }
- (void)p_step:(NSInteger)n { sovTap(); [[SovereignPlayer shared] step:n]; [self p_tick]; }
- (void)p_markA { [self p_marked:[[SovereignPlayer shared] markStart]]; }
- (void)p_markB { [self p_marked:[[SovereignPlayer shared] markEnd]]; }
- (void)p_marked:(BOOL)ok {
    sovTap();
    if (!ok) [self p_note:@"A and B are too close together"];
}
- (void)p_clear { [[SovereignPlayer shared] clearLoop]; }
- (void)p_slowerTap { [self p_speedBy:-0.05]; }
- (void)p_fasterTap { [self p_speedBy:0.05]; }
- (void)p_speedBy:(double)step { sovTap(); [SovereignPlayer shared].rate += step; }
- (void)p_keepChanged { [SovereignPlayer shared].keepsRateForCreator = _keep.on; }

- (void)p_save {
    _save.enabled = NO;
    [[SovereignPlayer shared] saveFrame:^(BOOL saved, NSString *message) {
        self->_save.enabled = YES;
        [[UINotificationFeedbackGenerator new] notificationOccurred:saved ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        [self p_note:message];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }];
}

// Hold a step button to keep stepping.
- (void)p_hold:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) {
        UIButton *b = (UIButton *)g.view;
        SEL step = NSSelectorFromString([b actionsForTarget:self forControlEvent:UIControlEventTouchUpInside].firstObject);
        [self p_stopRepeat];
        __weak SovPlayerPanel *weakSelf = self;
        _repeat = [NSTimer scheduledTimerWithTimeInterval:0.13 repeats:YES block:^(NSTimer *t) {
            SovPlayerPanel *me = weakSelf;
            if (me && step) ((void (*)(id, SEL))objc_msgSend)(me, step); else [t invalidate];
        }];
        [_repeat fire];
    } else if (g.state != UIGestureRecognizerStateChanged) {
        [self p_stopRepeat];
    }
}
- (void)p_stopRepeat { [_repeat invalidate]; _repeat = nil; }
@end

#pragma mark - Saved speeds

@implementation SovCreatorSpeedsController {
    NSArray<NSString *> *_users;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Saved speeds";
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(p_done)];
    }
    [self p_reload];
}

- (void)p_done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)p_reload {
    NSDictionary *rates = [SovereignPlayer creatorRates];
    _users = [rates keysSortedByValueUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];
    UIBarButtonItem *edit = _users.count ? self.editButtonItem : nil;
    if (self.navigationController.viewControllers.firstObject == self) self.navigationItem.leftBarButtonItem = edit;
    else self.navigationItem.rightBarButtonItem = edit;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _users.count; }

- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return _users.count ? @"Swipe to delete a speed. That creator\u2019s videos go back to normal speed."
                        : @"You haven\u2019t saved any speeds yet. Open Playback on a video, pick a speed and turn on \"Always use this speed\".";
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [t dequeueReusableCellWithIdentifier:@"c"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"c"];
    NSDictionary *kept = [SovereignPlayer creatorRates][_users[path.row]];
    UIListContentConfiguration *c = [UIListContentConfiguration valueCellConfiguration];
    c.text = [@"@" stringByAppendingString:kept[@"name"] ?: @""];
    c.secondaryText = SovRateText([kept[@"rate"] doubleValue]);
    cell.contentConfiguration = c;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete) return;
    [SovereignPlayer forgetCreator:_users[path.row]];
    [self p_reload];
}
@end
