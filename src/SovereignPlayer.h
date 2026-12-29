// Playback: precise control of the video TikTok is already playing. No second
// player anywhere; everything goes through the feed player's own methods.
#import <UIKit/UIKit.h>

// The part of TTKMediaVideoPlayerController (48.3.0) this module calls. Types are
// from re/sig.py; where each one ends up was read in the disassembly.
@protocol SovFeedPlayer <NSObject>
- (BOOL)play;                                                   // B16@0:8
- (BOOL)pause;                                                  // B16@0:8
- (BOOL)isPlaying;                                              // B16@0:8, playState == 0
- (double)duration;                                             // d16@0:8, engine duration
- (double)currentPlaybackTime;                                  // d16@0:8, engine currentPlaybackTime
- (double)playbackRate;                                         // d16@0:8
- (void)seekToTime:(double)time completion:(void (^)(BOOL))done; // v32@0:8d16@?24, engine setCurrentPlaybackTime:complete:
- (void)changeSpeed:(double)rate logExtraDict:(NSDictionary *)extra
        ignoreTrack:(BOOL)quiet;                                // v36@0:8d16@24B32, what TikTok's speed menu calls
- (void)setVolumn:(double)volume;                               // v24@0:8d16, 0 to 1, this player only. TikTok's spelling.
- (UIImage *)currentFrameAsImage;                               // @16@0:8, made from the decoder's pixel buffer
- (id)model;                                                    // @16@0:8, AWEAwemeModel
- (id)bsModel;                                                  // @16@0:8, AWEVideoBSModel (fps)
- (id)speedControlService;                                      // @16@0:8, TTKMediaSpeedControlService
@optional
- (UIViewController *)container;                                // @16@0:8, the cell's controller; its parent is the page
@end

typedef NS_ENUM(NSInteger, SovSleep) {
    SovSleepOff,
    SovSleepTimer,        // after some minutes, across videos
    SovSleepEndOfVideo,   // when this video ends; dropped when you move on
};

#pragma mark - Plain arithmetic

// What the video shows now, without anything on top. nil when there is nothing to see. Main thread.
UIImage *SovFrameOf(id<SovFeedPlayer> player);
double SovSnapRate(double rate);                  // 0.5 to 3 (TikTok's own range) in steps of 0.05
NSString *SovRateText(double rate);               // "1.25x"
NSString *SovTimeText(double seconds);            // "1:04.25"
double SovScrubScale(double pointsAway);          // slide off the bar to scrub finer: 1, 0.5, 0.25, 0.1
// 0.25 to 1: what to multiply the volume by, from the loudness TikTok's servers
// measured (AWEVideoMetaModel). 1 when it is not loud, or was not measured.
double SovLoudnessGain(id videoMeta);

// A sleep timer has just stopped a video. Main thread.
extern NSNotificationName const SovPlayerSleptNotification;

#pragma mark - The player

extern NSNotificationName const SovPlayerShownNotification;   // another video has the player, or this one again. Main thread

@interface SovereignPlayer : NSObject
+ (instancetype)shared;
+ (void)install;                            // defaults, settings rows, the menu action; from %ctor

// From the hooks. Main thread.
- (void)playerDidShow:(id<SovFeedPlayer>)player;
- (void)playerDidHide:(id<SovFeedPlayer>)player;
// What TikTok's volume should become for this TTKMediaVolumeControlService.
+ (double)volume:(double)volume forService:(id)service;
// 0 to 1, on top of every other reason to be quieter, for this video and the ones after
// it. 1 again gives each player its own volume back. Main thread.
+ (void)setHush:(double)hush;
+ (void)mute:(id<SovFeedPlayer>)player on:(BOOL)on;  // this one, until it is told otherwise
+ (void)keepMuted;                                         // after somebody else set every volume again
- (void)playerWillShow:(id<SovFeedPlayer>)player;    // about to scroll in: it starts quiet, not a moment later

@property (nonatomic, weak, readonly) id<SovFeedPlayer> player;
@property (nonatomic, readonly) double time, duration, fps;   // time follows a seek at once
- (void)togglePlay;
- (void)beginScrub;                         // pauses until endScrub
- (void)scrubTo:(double)time;
- (void)endScrub;
- (void)step:(NSInteger)frames;             // pauses first
@property (nonatomic, readonly) NSInteger steppedFrame;   // -1 unless you are stepping

@property (nonatomic, readonly) double loopStart, loopEnd;   // -1 when not set
@property (nonatomic, readonly) BOOL looping;
- (BOOL)markStart;                          // at the current time; NO if too close to the other mark
- (BOOL)markEnd;
- (void)clearLoop;

@property (nonatomic) double rate;
// A speed Sovereign picks for now (SovereignPace). One you picked always wins: for this
// video, its creator or all videos, in Playback or in TikTok's own menu, or with a finger held down.
@property (nonatomic, readonly) BOOL rateIsYours;
- (void)paceAt:(double)rate;                // does nothing if rateIsYours. 1: normal again
- (void)menuSet:(double)rate from:(double)before in:(id)service;   // from the hook: a speed was picked in TikTok
@property (nonatomic, readonly, copy) NSString *creatorHandle;   // nil if unknown
@property (nonatomic) BOOL keepsRateForCreator;
+ (NSDictionary<NSString *, NSDictionary *> *)creatorRates;      // user ID: {rate, name}
+ (void)forgetCreator:(NSString *)userID;                        // nil: all of them

@property (nonatomic, readonly) SovSleep sleep;
@property (nonatomic, readonly) double sleepLeft;                // seconds, timer only
- (void)sleepAfterMinutes:(double)minutes;
- (void)sleepAtEndOfVideo;
- (void)stopAtEndOfVideo;                                        // the same, but you hear all of it
- (void)cancelSleep;

- (NSString *)report;                                            // one line for the inspector log
- (void)saveFrame:(void (^)(BOOL saved, NSString *message))done;
+ (void)saveImage:(UIImage *)image then:(void (^)(BOOL saved, NSString *message))done;   // adds to Photos, reads nothing

@property (nonatomic, copy) void (^onTick)(void);       // while the panel is up
@property (nonatomic, copy) void (^onChange)(void);     // the video, a mark or the sleep timer changed
- (void)tick;                                           // the display link's body
@property (nonatomic, copy) double (^clock)(void);      // wall clock, replaced in tests
@end

#pragma mark - Screens

// The compact panel. Leaves the video visible and touchable above it.
@interface SovPlayerPanel : UIViewController
+ (void)presentFrom:(UIViewController *)from model:(id)model;
@end

// Creators you keep a speed for, with a way to forget them.
@interface SovCreatorSpeedsController : UITableViewController
@end
