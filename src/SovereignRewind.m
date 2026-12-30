#import "SovereignMoments.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import <AVFoundation/AVFoundation.h>

static NSString *const kRewind = @"sov_player_rewind";
static const double kBack = 5;                   // seconds of video
static const NSTimeInterval kAway = 3;           // gone for less than this, you still know where you were
static const NSTimeInterval kTaken = 1;          // the same for a call that rings while you watch
static const NSTimeInterval kJust = 1;           // it stopped this shortly before: the same event

@implementation SovereignRewind {
    // The video on screen, as it was when it last started or stopped.
    NSString *_item;
    BOOL _playing, _byYou;                       // byYou: a tap on the video paused it
    NSTimeInterval _stoppedAt;                   // 0: not since it came up
    double _place;                               // where in the video that was

    // The interruption. nil: there is none.
    NSString *_cut;
    double _cutAt;
    BOOL _sound;                                 // something else took the sound
    BOOL _stopped, _whileWatching;               // a sound was taken while TikTok was in front
    BOOL _looking;
}

+ (instancetype)shared {
    static SovereignRewind *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
    return self;
}

+ (NSDictionary *)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kRewind: @YES}];
    SovereignRewind *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_left) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(interruptionOver) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_sound:) name:AVAudioSessionInterruptionNotification object:nil];
    return @{@"key": kRewind, @"title": @"Rewind 5 seconds after a break", @"keep": @YES, @"was": @"rewind resume interruption call siri 5 seconds",
             @"detail": @"When you come back from a call, Siri or another app, your video goes back 5 seconds. It doesn\u2019t if you paused the video yourself."};
}

- (void)p_left { [self interrupted:NO]; }

// Any thread.
- (void)p_sound:(NSNotification *)n {
    NSDictionary *u = n.userInfo;
    // iOS also says this on the way back, about the time TikTok was asleep. That is no news.
    if ([u[AVAudioSessionInterruptionReasonKey] integerValue] == AVAudioSessionInterruptionReasonAppWasSuspended) return;
    BOOL began = [u[AVAudioSessionInterruptionTypeKey] integerValue] == AVAudioSessionInterruptionTypeBegan;
    dispatch_async(dispatch_get_main_queue(), ^{ if (began) [self interrupted:YES]; else [self interruptionOver]; });
}

#pragma mark - The video

static NSString *sovItem(void) { return sovString([[SovereignPlayer shared].player model], @"itemID"); }

- (void)playbackChanged {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self playbackChanged]; }); return; }
    [self p_look];
    if (_looking) return;
    _looking = YES;                              // TikTok can say so before its player has done it
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_looking = NO;
        [self p_look];
    });
}

- (void)p_look {
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    NSString *item = sovItem();
    if (!item) {                                 // another screen, or put away while TikTok sleeps
        if (!_playing) return;
        _playing = NO;
        _stoppedAt = self.clock();
        _byYou = !_cut;
        _stopped = _cut != nil;
        return;
    }
    if (![item isEqual:_item]) {                 // another video: whatever was, is over
        _item = item;
        _cut = nil;
        _playing = NO;
        _stoppedAt = _place = 0;
    }
    BOOL playing = [player isPlaying];
    if (playing == _playing) return;
    _playing = playing;
    if (!playing) {
        _stoppedAt = self.clock();
        _byYou = sovBool(player, @"pauseBySingleClick");
        [self p_note:player];
        // It went on with the screen off, and stopped later: from the lock screen, by you.
        if (_cut && !_sound && _stoppedAt - _cutAt > 1) _cut = nil;
        if (_cut) _stopped = YES;
        return;
    }
    if (!_cut || !_stopped) return;
    NSTimeInterval gone = self.clock() - _stoppedAt;
    _cut = nil;
    if (gone >= (_whileWatching ? kTaken : kAway) && [SovereignManager on:kRewind]) [self p_goBack:player];
}

// TTKMediaPlayControlService.playbackTimeWhenStop, an object: a player that is put away,
// not just paused, keeps its place there and says 0 itself.
- (void)p_note:(id<SovFeedPlayer>)player {
    double place = [player currentPlaybackTime];
    id kept = place > 0 ? nil : sovValue(sovValue(player, @"playControlService"), @"playbackTimeWhenStop");
    if ([kept isKindOfClass:[NSNumber class]]) place = [kept doubleValue];
    if (place > 0) _place = place;
}

- (void)p_goBack:(id<SovFeedPlayer>)player {
    SovereignPlayer *controls = [SovereignPlayer shared];
    double place = MAX(0, _place - kBack);
    if (controls.looping) place = MAX(place, controls.loopStart);
    if (_place - place < 0.5) return;            // it had only just begun
    [SovereignInspector log:[NSString stringWithFormat:@"rewind: from %.1f to %.1f", _place, place]];
    [controls scrubTo:place];
    // A player that was put away looks for its old place once it has loaded again.
    NSString *item = _item;
    __weak id<SovFeedPlayer> weak = player;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id<SovFeedPlayer> p = weak;
        if (p && p == controls.player && [item isEqual:sovItem()] && [p isPlaying] && controls.time > place + 3.5) [controls scrubTo:place];
    });
}

#pragma mark - The interruption

- (void)interrupted:(BOOL)soundTaken {
    [self p_look];
    if (!sovItem()) return;
    BOOL inFront = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (_cut) { _whileWatching |= soundTaken && inFront; _sound |= soundTaken; return; }
    // TikTok hears about it as well, and may have paused before this. Paused for longer, or
    // by you, and there is nothing to go back for. Face down on the table is not that kind of
    // pause: when a call comes on top of it, you will want the 5 seconds.
    BOOL just = !_playing && _stoppedAt > 0 && !_byYou && (self.clock() - _stoppedAt < kJust || [SovereignFlip shared].paused);
    if (!_playing && !just) return;
    _cut = _item;
    _cutAt = self.clock();
    _sound = soundTaken;
    if (_playing) [self p_note:[SovereignPlayer shared].player];
    _stopped = just;
    _whileWatching = soundTaken && inFront;
}

// Some things do not stop the video: playing with the screen off, or a ringing phone that
// was silenced. If it never stopped, there is nothing to go back for either.
- (void)interruptionOver {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_settle) object:nil];
    [self performSelector:@selector(p_settle) withObject:nil afterDelay:1];
}
- (void)p_settle {
    [self p_look];
    if (!_stopped) _cut = nil;
}
@end
