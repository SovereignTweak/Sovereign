// Sovereign pace: the captions as a clock.
//
//   SovPace         when nobody speaks in a video, and how fast they talk
//   SovereignPace   sets the speed of the video on screen from that
//
// Two switches, both off until you turn them on. "Skip the dead air" goes faster while
// nobody speaks. "Same talking speed" plays slow talkers a little faster. Neither ever
// goes slower than normal, and neither touches a video you chose a speed for: see
// -[SovereignPlayer rateIsYours].
#import <UIKit/UIKit.h>
#import "SovereignSpoken.h"

// What TikTok measured in the sound of a video, each from 0 to 1, -1 if it did not say.
// They overlap: talking over music has both.
typedef struct { double speech, music, singing; } SovSound;
SovSound sovSoundOf(id model);

extern const double SovQuietRate;                         // while nobody speaks
double SovTalkRate(double words, double wanted);          // both a minute. 1 to 1.5; 1 if words is 0

@interface SovPace : NSObject
// length: seconds. topics: TikTok's words for what the video is about.
+ (instancetype)paceOf:(NSArray<SovSaidLine *> *)lines length:(double)length sound:(SovSound)sound topics:(NSArray<NSString *> *)topics;
@property (nonatomic, readonly, copy) NSArray<NSArray<NSNumber *> *> *quiet;   // @[from, to], seconds, room left around the words
@property (nonatomic, readonly) double saved;             // seconds that all of `quiet` is worth
@property (nonatomic, readonly) double words;             // a minute, while they talk. 0: cannot be told, or not to be touched
@property (nonatomic, readonly, copy) NSString *why;      // what was found, for the inspector log
@end

@interface SovereignPace : NSObject
+ (instancetype)shared;
+ (void)install;                                          // defaults and settings rows; from %ctor
// Where the video is now decides the speed. Sets it, and says in how many seconds to
// look again; 0: this video is done with. Main thread.
- (NSTimeInterval)look;
// "About 140 words a minute." nil if it cannot be told.
+ (NSString *)noteFor:(NSArray<SovSaidLine *> *)lines;
@property (nonatomic, readonly) SovPace *pace;            // of the video on screen, once it is known
@end
