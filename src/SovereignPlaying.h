// How videos play and what is on them: one speed for all, the progress bar, no LIVE among
// them, what covers them, what is saved and posted, and the button that clears the screen.
//
// SovereignPlaying.x holds the hooks and what was read in TikTok for each. The answers that
// need no thought are given there; everything else is here.
#import <UIKit/UIKit.h>

@interface SovereignPlaying : NSObject

+ (void)install;                                       // the rule for LIVE, and the speed as a video comes up

// Always play at one speed. service: the TTKMediaSpeedControlService of one player.
+ (double)rate:(double)asked for:(id)service;          // TikTok is about to set this one: what it gets
+ (void)picking:(double)rate in:(id)service;           // TikTok's menu is about to, or a finger lets go

// The buttons in the corner of a video. model: what the cell was just given; nil: whatever it shows.
+ (void)dress:(UIView *)cell model:(id)model;
+ (UIButton *)eyeIn:(UIView *)cell;
+ (BOOL)clear:(UIView *)cell;                          // is everything hidden on it

// Links in your browser.
+ (NSURL *)outside:(id)origin;                         // the web page a TikTok page was opened for; nil if it has to stay
+ (void)pageCameUp:(UIViewController *)page;
@property (class, nonatomic, copy) void (^openLink)(NSURL *link, void (^done)(BOOL opened));   // for the tests
@end
