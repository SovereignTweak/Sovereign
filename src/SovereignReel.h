// Sovereign reel: a list of videos with an end.
//
// TikTok opens a profile's videos on AWENewAwemeDetailTableViewController, fed by an
// AWEListDataController. This opens the same page with a list that is already complete, so
// there is nothing to load after the last one. Each video plays once and the next follows;
// after the last comes a screen that says so.
#import <UIKit/UIKit.h>
#import "SovereignSession.h"

@interface SovReelEnd : SovSessionCover
- (instancetype)initWithTitle:(NSString *)title line:(NSString *)line;
@property (nonatomic, copy) dispatch_block_t onDone, onBack;
@end

@interface SovereignReel : NSObject
@property (nonatomic, readonly, copy) NSArray *videos;
@property (nonatomic, readonly) NSInteger at;                      // the one on screen, -1 before the first
@property (nonatomic, readonly) BOOL over;                         // the end screen is up
@property (nonatomic, copy) void (^onShown)(id model);             // a video of the list came up
@property (nonatomic, copy) SovReelEnd *(^onEnd)(void);            // the screen for the end

// nil: this TikTok has no such page, and nothing happened. from: a screen of Sovereign's, which
// is closed first, or nil. on: where to open it, or nil for wherever TikTok is.
+ (SovereignReel *)play:(NSArray *)videos title:(NSString *)title enterFrom:(NSString *)place from:(UIViewController *)from on:(UINavigationController *)nav;
+ (SovereignReel *)reelOn:(UIViewController *)page;                // page: the list's own page, or a video in it

// From the hooks. Main thread.
+ (void)shown:(UIViewController *)video;                           // a video fills the screen
+ (void)looped:(UIViewController *)page;                           // the one on this page ended and starts again
+ (void)commentsShowing:(BOOL)showing;                             // nothing moves while they are open

// The page, without opening it. For the self test and the tests.
+ (UIViewController *)pageFor:(NSArray *)videos title:(NSString *)title enterFrom:(NSString *)place;
- (instancetype)initWithVideos:(NSArray *)videos page:(UIViewController *)page;
@end
