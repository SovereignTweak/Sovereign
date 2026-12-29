// Sovereign surface inspector: on-device ground truth about what is actually on
// screen, so a mystery surface can be identified instead of guessed at.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface SovereignInspector : NSObject

// Append a line to the rolling log (also mirrored to NSLog).
+ (void)log:(NSString *)line;
// Append once per process for this exact line (for hook-bound / hook-fired notes).
+ (void)logOnce:(NSString *)line;

+ (NSString *)dump;
+ (void)clear;

// Two-finger long press anywhere: snapshot the view hierarchy under the touch,
// copy it to the clipboard, and confirm with an alert.
+ (void)installGestureOnWindow:(UIWindow *)window;

@end
