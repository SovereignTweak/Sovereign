// Clean screenshots: take one of a video, and a card offers the same moment without the
// buttons, in every pixel the video has, and the link.
//
// iOS tells an app that a screenshot was taken and nothing more. This never opens Photos:
// your screenshot stays where it is, and the clean one is only added when you tap Save.
#import <UIKit/UIKit.h>

@interface SovShotCard : UIView
+ (instancetype)cardWith:(UIImage *)frame link:(NSString *)link;    // link may be nil
- (void)showIn:(UIWindow *)window;      // at the top, in place of an earlier one
- (void)tick;                           // twice a second; iOS can cover TikTok with its own screen, and that time does not count
- (void)leave;
@property (nonatomic, readonly) double left;                        // seconds until it goes by itself
@property (nonatomic, copy) BOOL (^inFront)(void);                  // replaced in tests
@property (nonatomic, readonly) UIButton *saveButton, *linkButton;
@end

@interface SovereignShot : NSObject
+ (NSArray<NSDictionary *> *)settingsRows;                          // for the Send and open section; also sets the default
+ (void)install;                                                    // listens for screenshots
+ (SovShotCard *)cardNow;                                           // nil unless a video is on screen and gave its frame
@end
