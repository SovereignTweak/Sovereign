// What the hooks need to know of TikTok's classes to compile. Everything else asks for values by
// name (sovValue and its sisters), which a class that has changed answers with nil.
#import <UIKit/UIKit.h>
#import "SovereignManager.h"

@interface AWEAwemeModel : NSObject
@end
@interface AWEAwemeBaseViewController : UIViewController                  // one video, or one photo post, full screen
@property (nonatomic, strong) id model;
@end
@interface TTKMediaVideoPlayerController : NSObject
@property (nonatomic, weak) UIViewController *container;                  // the AWEAwemeBaseViewController it plays in
@end
@interface AWENewFeedTableViewController : UIViewController               // For You, Following, Friends, and a tag's videos
@end
