// Rising water: every video lets a little more in, until the feed is under. It moves with the
// phone, every swipe makes a wave, and while you are away it runs out again.
//
// What decides how high it stands is SovereignCalm, with the count of "Drain the color".
// Studies of short video apps found that people put up with a slow change of the picture about
// ten times longer than with a message, and that a message is waved away within seconds.
#import <UIKit/UIKit.h>

@interface SovTideView : UIView
@property (nonatomic) double level;                        // 0 to 1, where it is going
@property (nonatomic, readonly) double now;                // where it is
@property (nonatomic) double hurry;                        // seconds it takes to get most of the way
@property (nonatomic) double tilt;                         // slope of the surface: 0.2 is a phone held a little askew
@property (nonatomic) CGFloat floor;                       // what lies under it: TikTok's bar with the tabs
- (void)push:(double)sideways;                             // the phone was moved: g
- (void)splashAt:(double)x strength:(double)strength;      // x 0 to 1; points per second, up is positive
- (void)step:(double)seconds;                              // what the screen's clock calls
- (double)heightAt:(double)x;                              // of the surface, over the flat level, in points
@end

@interface SovereignTide : NSObject                        // main thread
// 0: it runs out, and nothing is left behind. host: the page of For You.
+ (void)set:(double)amount on:(UIView *)host over:(NSTimeInterval)seconds;
+ (double)amount;                                          // the last one asked for
+ (void)splash;                                            // another video came
+ (void)showOn:(UIView *)host;                             // "Try the water": up, and down again
@property (class, nonatomic, readonly) SovTideView *view;
@end
