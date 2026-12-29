// The gray screen, and how many videos it has been today.
#import <UIKit/UIKit.h>

@interface SovereignWellbeing : NSObject
+ (instancetype)shared;
- (void)beginSession;             // TikTok came to the front. Half an hour away starts a new sitting
- (void)refresh;                  // the gray screen follows its switch
- (void)noteVideoAdvanced;        // another video
@end
