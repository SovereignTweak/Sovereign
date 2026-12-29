// How much of the colour is gone, over everything in TikTok. Main thread.
#import <UIKit/UIKit.h>

@interface SovereignGray : NSObject
// 0 to 1. Several can ask at once, each under a name of its own; the grayest wins.
+ (void)set:(double)amount for:(NSString *)who over:(NSTimeInterval)seconds;
+ (double)amount;
@end
