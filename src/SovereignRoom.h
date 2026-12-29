// The room comes back: late in a sitting the video slowly gets smaller, like a picture on a
// wall, and around it is the sky of this hour, with the time in it. A tap on the sky leaves.
//
// What decides how small it gets is SovereignCalm, with the count of "Drain the color". A slow
// change of the picture is put up with about ten times longer than a message (arXiv 2607.15818),
// and what helped most in the app "one sec" was a way out that can be seen (PNAS 2023).
//
// Nothing of TikTok's is resized. Its list of videos lies in a view of its own that fills the
// page (TTKFeedRootComponent, seen on the phone), and only how that one draws what is in it is
// changed: every frame, every bound and the player stay as they were, and touches follow by
// themselves. Where that view is not found, the video keeps its size and the room is its frame.
#import <UIKit/UIKit.h>

// How high the sun stands, in degrees; below 0 it is gone. From the clock, the day of the year
// and the time zone alone, so it can be half an hour off. Nobody is asked where they are.
double SovRoomSun(NSDate *when, NSTimeZone *zone, BOOL *rising);
double SovRoomMoon(NSDate *when);                          // 0 new, 0.5 full, 1 new again
NSArray<UIColor *> *SovRoomSky(double sun, BOOL rising);   // four, from the top down to the horizon

@interface SovRoomView : UIView
@property (nonatomic) double level;                        // 0 to 1, where it is going
@property (nonatomic, readonly) double now;                // where it is
@property (nonatomic) double hurry;                        // seconds it takes to get most of the way
@property (nonatomic, readonly) CGRect seen;               // where the video is seen
@property (nonatomic, readonly) UIView *videos;            // what is drawn smaller, or nil
@property (nonatomic, readonly) UIControl *door;           // the time, and the way out
@property (nonatomic, readonly) BOOL isOpen;               // there is room for the time, so a tap leaves
- (void)step:(double)seconds;                              // what the screen's clock calls
- (void)look;                                              // at the clock on the wall
@end

@interface SovereignRoom : NSObject                        // main thread
// 0: the video is as it was, and nothing is left behind. host: the page of For You.
+ (void)set:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds;
+ (double)amount;                                          // the last one asked for
+ (void)showOn:(UIView *)host;                             // "Try the room": there, and gone again
+ (void)commentsShowing:(BOOL)showing;                     // they need the space
// Without a network TikTok puts its own buttons on the page ("Watch offline videos"), and the
// sky would lie over them. Until it is back the video has its full size.
@property (class, nonatomic) BOOL offline;                 // follows the phone by itself from the first room on
@property (class, nonatomic, readonly) SovRoomView *view;
@property (class, nonatomic, copy) dispatch_block_t onLeave;
@property (class, nonatomic, copy) NSDate *(^clock)(void);           // these two are replaced
@property (class, nonatomic, strong) NSTimeZone *zone;               // in tests
@end
