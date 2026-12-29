// Face ID, or the passcode, before TikTok shows anything.
#import <UIKit/UIKit.h>

@interface SovereignLock : NSObject
+ (instancetype)shared;
+ (void)install;
@property (nonatomic, readonly) BOOL isLocked;
@property (nonatomic, copy) void (^ask)(void (^answer)(BOOL ok));  // LocalAuthentication. Replaced in tests
- (void)cover;                                                    // black out: also the picture in the app switcher
- (void)unlock;                                                   // asks, and takes the cover away
@end
