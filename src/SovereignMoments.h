// Sovereign moments: when life interrupts.
//
//   SovereignRewind   a video that goes on after a call, Siri or time away starts 5 seconds earlier
//   SovereignFlip     phone face down pauses the video, face up plays it again
//   SovereignHush     TikTok opens quiet or muted on the phone's own speaker, until a tap
//
// Each has its own switch. SovereignPlayer says which video is on screen, and
// SovereignMoments.x says when it starts or stops.
#import <UIKit/UIKit.h>

@interface SovereignMoments : NSObject
+ (void)install;                       // all of them, and their settings; from %ctor
@end

@interface SovereignRewind : NSObject
+ (instancetype)shared;
+ (NSDictionary *)install;             // its default and what it listens to. Returns its settings row
- (void)playbackChanged;               // the video on screen started or stopped. Any thread

// Something came between you and the video. soundTaken: a call, an alarm or Siri took the
// sound. Otherwise TikTok stopped being in front. Both can happen for one interruption.
- (void)interrupted:(BOOL)soundTaken;
- (void)interruptionOver;

@property (nonatomic, copy) NSTimeInterval (^clock)(void);     // replaced in tests
@end

// "Remember your place in videos": a long one you left goes on where it was. Main thread.
@protocol SovFeedPlayer;
@interface SovereignPlace : NSObject
+ (instancetype)shared;
- (void)note:(id<SovFeedPlayer>)player;    // where it is now, before it is put away
- (void)shown:(id<SovFeedPlayer>)player;
@end

@interface SovereignFlip : NSObject
+ (instancetype)shared;
+ (NSDictionary *)install;
- (void)playbackChanged;               // any thread
@property (nonatomic, readonly) BOOL paused;       // the video stands still because the phone is face down
@property (nonatomic, readonly) BOOL feeling;      // the sensor runs: while a video plays, or this paused it

// Main thread. One reading of the accelerometer, in g. Lying on its back the phone says
// z = -1, lying on its face z = +1.
- (void)feltX:(double)x y:(double)y z:(double)z;
- (void)somethingIsClose:(BOOL)close;              // the sensor next to the camera, while it is asked

@property (nonatomic, copy) NSTimeInterval (^clock)(void);     // these are
@property (nonatomic, copy) void (^sense)(BOOL on);            // replaced
@property (nonatomic, copy) BOOL (^ask)(BOOL on);              // in tests
@end

typedef NS_ENUM(NSInteger, SovHush) { SovHushOff, SovHushQuiet, SovHushMuted };   // as stored

@interface SovereignHush : NSObject
+ (instancetype)shared;
+ (NSDictionary *)install;
@property (nonatomic, readonly) SovHush level;     // right now, not the setting

// From the hook on every player TikTok makes: what its volume should become. Any thread.
+ (double)volume:(double)volume for:(id)player;

// Main thread.
- (void)openedFresh:(BOOL)fresh;                   // fresh: it was not running. Otherwise back after a while
- (BOOL)tapped;                                    // on the video. YES: that was for the sound, TikTok should not see it
- (void)pageAppeared:(UIViewController *)page;     // a page of videos: this is where the sign goes
- (void)playbackChanged;                           // any thread

@property (nonatomic, copy) NSTimeInterval (^clock)(void);     // these are replaced
@property (nonatomic, copy) BOOL (^outLoud)(void);             // in tests
@end

// "Muted, tap for sound". After a moment only the symbol stays.
@interface SovHushSign : UIButton
- (instancetype)initWithLevel:(SovHush)level;
- (void)shrink;
@end
