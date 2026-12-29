// What is loaded behind the video on screen, and what it would cost.
#import <UIKit/UIKit.h>

@interface SovereignAhead : NSObject
// "Next 8 videos: about 4 min": the sum of the time TikTok expects you to stay with the
// videos For You has loaded already. nil when switched off, or when fewer than three of
// them came with a time. LIVEs, videos without a time and videos Sovereign would skip are
// left out. current: YES counts the one on screen too. Main thread.
+ (NSString *)costIn:(UIViewController *)feed withCurrent:(BOOL)current;
+ (NSString *)textFor:(NSInteger)videos seconds:(double)seconds;
@end
