#import "SovereignMoments.h"
#import "SovereignCore.h"
#import "SovereignGuard.h"
#import "SovereignInspector.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import <CoreMotion/CoreMotion.h>
#import <objc/runtime.h>

// Which sensor.
//   UIDevice's own "face down" stops coming when the phone's portrait lock is on, and it
//   cannot tell a phone on a table from one held over your face in bed: both look down.
//   So: the accelerometer, four times a second, and only while a video plays. When the
//   phone lies on its face and is still, the proximity sensor is asked for a moment. On a
//   table something is against the screen. In bed there is not, and the video goes on.
//   Neither needs a permission.

static NSString *const kFlip = @"sov_player_flip";
static const NSTimeInterval kEvery = 0.25;
static const double kDown = 0.9;                 // g along the screen: within 26 degrees of flat
static const double kStill = 0.06;               // g between the last three readings
static const NSTimeInterval kAsk = 1.5;          // how long the proximity sensor gets to answer
static const NSTimeInterval kAskAgain = 4;       // counted from when it was asked last

// CoreMotion's and UIKit's own code, before anybody put something in front of it. +load runs
// before every constructor, so before Sovereign's hooks and TikTok's. That way this works
// while "Hide how the phone moves" keeps the same sensor from TikTok (SovereignPrivacy.x),
// and TikTok's list of who used which sensor (TSPKMotionOf...) does not get an entry.
static IMP sovStart, sovProximity;
#define SOV_START @selector(startAccelerometerUpdatesToQueue:withHandler:)
#define SOV_PROXIMITY @selector(setProximityMonitoringEnabled:)
void sovFeelMotion(CMMotionManager *motion, CMAccelerometerHandler felt) {
    if (sovStart) ((void (*)(id, SEL, NSOperationQueue *, CMAccelerometerHandler))sovStart)(motion, SOV_START, NSOperationQueue.mainQueue, felt);
    else [motion startAccelerometerUpdatesToQueue:NSOperationQueue.mainQueue withHandler:felt];
}

@implementation SovereignFlip {
    CMMotionManager *_motion;
    BOOL _active;                                // TikTok is in front
    NSString *_item;                             // the video this paused
    NSTimeInterval _pausedAt, _askedAt;
    BOOL _asking, _moved;                        // moved: since it was asked last
    double _x[3], _y[3], _z[3];                  // the last three readings
    NSInteger _readings;
}

+ (void)load {
    Class motion = NSClassFromString(@"CMMotionManager");
    if (motion) sovStart = class_getMethodImplementation(motion, SOV_START);
    sovProximity = class_getMethodImplementation(UIDevice.class, SOV_PROXIMITY);
}

+ (instancetype)shared {
    static SovereignFlip *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _active = YES;
    _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
    __weak SovereignFlip *me = self;
    _sense = ^(BOOL on) { [me p_sensor:on]; };
    _ask = ^BOOL(BOOL on) { return [me p_proximity:on]; };
    return self;
}

+ (NSDictionary *)install {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud registerDefaults:@{kFlip: @NO}];
    SovereignFlip *me = [self shared];
    [ud addObserver:me forKeyPath:kFlip options:0 context:NULL];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_left) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_back) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_close) name:UIDeviceProximityStateDidChangeNotification object:nil];
    [nc addObserver:me selector:@selector(playbackChanged) name:SovGuardChangedNotification object:nil];    // Sovereign off as a whole
    return @{@"key": kFlip, @"title": @"Flip your phone over to pause", @"keep": @YES, @"was": @"flip face down table",
             @"detail": @"Put your phone face down and the video pauses. Pick it up and it keeps playing."};
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx { [self playbackChanged]; }

#pragma mark - When to feel

- (void)p_left { _active = NO; [self p_update]; }
- (void)p_back { _active = YES; [self p_update]; }

- (void)playbackChanged {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self playbackChanged]; }); return; }
    [self p_update];
    // TikTok can say so before its player has done it.
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_update) object:nil];
    [self performSelector:@selector(p_update) withObject:nil afterDelay:0.6];
}

- (void)p_update {
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    BOOL playing = [player isPlaying];
    // Somebody else started it, or you are on another video: no longer ours to start again.
    if (_paused && self.clock() - _pausedAt > 0.5 && (playing || ![sovString([player model], @"itemID") isEqual:_item])) {
        _paused = NO;
        [self p_stopAsking];
    }
    // Listening is what you do with the phone on its face.
    BOOL want = _active && (playing || _paused) && [SovereignManager on:kFlip] && ![SovereignListen on];
    if (!want && _active) _paused = NO;          // while TikTok is away it stays known, for SovereignRewind
    if (want == _feeling) return;
    _feeling = want;
    _readings = 0;
    _moved = YES;
    _askedAt = -kAskAgain;
    if (!want) [self p_stopAsking];
    self.sense(want);
}

#pragma mark - What it feels like

static double sovSpread(const double *v) { return MAX(v[0], MAX(v[1], v[2])) - MIN(v[0], MIN(v[1], v[2])); }

- (void)feltX:(double)x y:(double)y z:(double)z {
    if (!_feeling) return;                       // one that was still on its way
    if (_paused) {
        if (z < 0) [self p_faceUp];              // the screen looks up again, or you hold it upright
        return;
    }
    NSInteger i = _readings++ % 3;
    _x[i] = x; _y[i] = y; _z[i] = z;
    BOOL lying = _readings >= 3 && MIN(_z[0], MIN(_z[1], _z[2])) > kDown && sovSpread(_x) < kStill && sovSpread(_y) < kStill && sovSpread(_z) < kStill;
    _moved |= !lying;
    if (_asking && (z < kDown || self.clock() - _askedAt > kAsk)) [self p_stopAsking];
    if (!lying || !_moved || _asking || self.clock() - _askedAt < kAskAgain) return;
    _asking = YES;
    _moved = NO;
    _askedAt = self.clock();
    if (self.ask(YES)) [self somethingIsClose:YES];
}

- (void)somethingIsClose:(BOOL)close {
    if (!close || !_asking || _paused) return;
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    if (![player isPlaying]) { [self p_stopAsking]; return; }
    _asking = NO;                                // left on until it is picked up: iOS keeps the screen dark
    _paused = YES;
    _pausedAt = self.clock();
    _item = sovString([player model], @"itemID");
    [SovereignInspector log:@"flip: face down, paused"];
    [[SovereignPlayer shared] togglePlay];
}

- (void)p_faceUp {
    _paused = NO;
    [self p_stopAsking];
    SovereignPlayer *player = [SovereignPlayer shared];
    if ([sovString([player.player model], @"itemID") isEqual:_item] && ![player.player isPlaying]) [player togglePlay];
    _readings = 0;
    [self p_update];
}

- (void)p_stopAsking { _asking = NO; self.ask(NO); }

#pragma mark - The sensors

- (void)p_sensor:(BOOL)on {
    if (!on) { [_motion stopAccelerometerUpdates]; return; }
    if (!_motion) _motion = [NSClassFromString(@"CMMotionManager") new];
    if (!_motion.accelerometerAvailable) return;
    _motion.accelerometerUpdateInterval = kEvery;
    __weak SovereignFlip *weak = self;
    CMAccelerometerHandler felt = ^(CMAccelerometerData *d, NSError *e) {
        if (d) [weak feltX:d.acceleration.x y:d.acceleration.y z:d.acceleration.z];
    };
    sovFeelMotion(_motion, felt);
}

// TikTok uses it for voice messages. What it turned on is not ours to turn off.
static BOOL sovWeTurnedItOn;
- (BOOL)p_proximity:(BOOL)on {
    UIDevice *device = UIDevice.currentDevice;
    if (on == sovWeTurnedItOn) return on && device.proximityState;
    if (on && device.proximityMonitoringEnabled) return device.proximityState;
    ((void (*)(id, SEL, BOOL))sovProximity)(device, SOV_PROXIMITY, on);
    sovWeTurnedItOn = on;
    return on && device.proximityState;
}
- (void)p_close { [self somethingIsClose:UIDevice.currentDevice.proximityState]; }
@end
