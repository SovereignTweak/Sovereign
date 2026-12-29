// What is on screen: tells every part of Sovereign that a video came up, and is the last one to
// stop it. Also our row in TikTok's settings, and the LIVE button if it should open these instead.
#import <UIKit/UIKit.h>

@interface SovereignScreen : NSObject
+ (void)install;
+ (void)shown:(id)model on:(UIViewController *)page;     // full screen, in one of the feeds. Main thread
+ (void)startsOver:(id)player;                           // TTKMediaVideoPlayerController: the end was reached
+ (void)openSettings;
+ (NSArray *)rowsWithOurs:(NSArray *)rows of:(id)section;    // AWESettingsNormalSectionViewModel, before it keeps them
@end
