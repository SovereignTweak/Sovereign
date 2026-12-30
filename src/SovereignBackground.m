#import "SovereignBackground.h"
#import "SovereignAdvance.h"
#import "SovereignInspector.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignMeet.h"
#import "SovereignPlayer.h"
#import <AVFAudio/AVFAudio.h>
#import <UIKit/UIKit.h>
#import <notify.h>

static NSString *const kLocked = @"sov_bg_audio", *const kAway = @"sov_bg_away", *const kSpeaker = @"sov_bg_speaker";
static const char *const kLockState = "com.apple.springboard.lockstate";     // 1 while the phone is locked
static const char *const kDark = "com.apple.springboard.hasBlankedScreen";   // 1 while the screen is off

static const NSTimeInterval kByHand = 1.5;      // a swipe home begins with a finger on the glass, the side button does not
static const NSTimeInterval kNoHand = 2;        // iOS says "locked" 1.4 s after the button (iPhone 17 Pro Max, iOS 27.4)

@protocol SovPicture <NSObject>
- (BOOL)isPictureInPictureActive;
@end

static BOOL sovSays(const char *name, int *token) {
    uint64_t state = 0;
    if (*token == NOTIFY_TOKEN_INVALID) notify_register_check(name, token);
    return *token != NOTIFY_TOKEN_INVALID && notify_get_state(*token, &state) == NOTIFY_STATUS_OK && state;
}

@implementation SovereignBackground {
    NSHashTable *_pictures;
    NSUInteger _turn;                               // counts the times you came back
    CFAbsoluteTime _leftAt;
    BOOL _ours;                                     // stopped by this, so this starts it again
    CFAbsoluteTime _stoppedAt;
}

+ (instancetype)shared {
    static SovereignBackground *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _pictures = [NSHashTable weakObjectsHashTable];
    _pause = 0.15;
    _sinceTouch = ^{ return NSProcessInfo.processInfo.systemUptime - [SovereignAdvance shared].touchedAt; };
    _away = ^{ return (BOOL)(UIApplication.sharedApplication.applicationState != UIApplicationStateActive); };
    _outLoud = ^BOOL {
        for (AVAudioSessionPortDescription *port in AVAudioSession.sharedInstance.currentRoute.outputs)
            if (![@[AVAudioSessionPortBuiltInSpeaker, AVAudioSessionPortBuiltInReceiver] containsObject:port.portType]) return NO;
        return YES;
    };
    _locked = ^BOOL {
        static int lock = NOTIFY_TOKEN_INVALID, dark = NOTIFY_TOKEN_INVALID;
        return sovSays(kLockState, &lock) || sovSays(kDark, &dark) || !UIApplication.sharedApplication.protectedDataAvailable;   // the last one some seconds later
    };
    return self;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kAway: @NO, kSpeaker: @NO}];
    SovereignBackground *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    // TikTok pauses at the first of these when it is not allowed to play in the background.
    // The second one comes when the way home is over, a second or more later.
    [nc addObserver:me selector:@selector(left) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(gone) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:me selector:@selector(back) name:UIApplicationDidBecomeActiveNotification object:nil];
    int token;
    notify_register_dispatch(kLockState, &token, dispatch_get_main_queue(), ^(int t) {
        uint64_t state = 0;
        if (notify_get_state(t, &state) != NOTIFY_STATUS_OK) return;
        [me p_say:state ? @"iOS says locked" : @"iOS says unlocked"];
        [me lockChanged:state != 0];
    });
    notify_register_dispatch(kDark, &token, dispatch_get_main_queue(), ^(int t) {
        uint64_t state = 0;
        if (notify_get_state(t, &state) != NOTIFY_STATUS_OK) return;
        [me p_say:state ? @"screen off" : @"screen on"];
        if (state) [me lockChanged:YES];            // on again says nothing: it may only show the lock screen
    });
}

- (void)madePictureInPicture:(id)controller { if (controller) @synchronized (_pictures) { [_pictures addObject:controller]; } }
- (BOOL)p_inPicture {
    @synchronized (_pictures) {
        for (id<SovPicture> p in _pictures) if ([p respondsToSelector:@selector(isPictureInPictureActive)] && [p isPictureInPictureActive]) return YES;
    }
    return NO;
}

- (void)p_say:(NSString *)what {
    if (self.away()) [SovereignInspector log:[NSString stringWithFormat:@"background: %@, %.2f s after leaving", what, CFAbsoluteTimeGetCurrent() - _leftAt]];
}

- (BOOL)p_playsLocked {
    return [SovereignManager on:kSpeaker] || [SovereignListen on] || [SovereignPlayer shared].sleep != SovSleepOff || !self.outLoud();
}
- (void)p_stop:(id<SovFeedPlayer>)player {
    [player pause];
    _ours = YES;
    _stoppedAt = CFAbsoluteTimeGetCurrent();
}

// Leaving and locking look the same to TikTok here, and iOS says which it was more than a
// second later. The finger tells them apart at once.
- (void)left {
    _leftAt = CFAbsoluteTimeGetCurrent();
    NSTimeInterval touch = self.sinceTouch();
    [SovereignInspector log:[NSString stringWithFormat:@"background: leaving, last touch %.2f s ago", touch]];
    [self p_decideIn:touch < kByHand ? self.pause : kNoHand];
}
- (void)gone {
    [self p_say:@"in the background"];
    [self p_decideIn:self.pause];                   // a second look, for whatever began to play on the way
}

// Every look stands on its own, and only coming back calls them off: a later one must
// not push an earlier one further away.
- (void)p_decideIn:(NSTimeInterval)seconds {
    NSUInteger turn = _turn;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (turn != self->_turn || !self.away() || ![SovereignManager on:kLocked] || [SovereignManager on:kAway]) return;
        id<SovFeedPlayer> player = [SovereignPlayer shared].player;
        BOOL locked = self.locked(), picture = [self p_inPicture];
        [self p_say:[NSString stringWithFormat:@"locked %d, picture in picture %d, playing %d", locked, picture, [player isPlaying]]];
        if (picture || ![player isPlaying] || (locked && [self p_playsLocked])) return;
        [self p_stop:player];
        if (locked) [[SovereignMeet shared] stoppedByLock];
    });
}

- (void)lockChanged:(BOOL)locked {
    if (!self.away()) return;
    if (locked && ![self p_playsLocked]) {
        // At once: the two seconds above are long when it is loud. Play on the lock screen still starts it again.
        id<SovFeedPlayer> player = [SovereignPlayer shared].player;
        if (!_ours && ![self p_inPicture] && [player isPlaying] && [SovereignManager on:kLocked] && ![SovereignManager on:kAway]) { [self p_stop:player]; [[SovereignMeet shared] stoppedByLock]; }
        return;
    }
    // Locked, and iOS was slow to say so: it was wrong to stop.
    if (locked && _ours && CFAbsoluteTimeGetCurrent() - _stoppedAt < 2) {
        _ours = NO;
        [[SovereignPlayer shared].player play];
        [self p_say:@"it was the lock, playing again"];
    }
    if (!locked) [self p_decideIn:1.5];             // unlocked: back to TikTok, or to something else
}

- (void)back {
    _turn++;
    if (!_ours) return;
    _ours = NO;
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    if (![player isPlaying]) [player play];
}
@end
