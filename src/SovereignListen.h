// Sovereign listen: For You for when your hands are busy.
//
// Only videos that are mostly talking, each played once and then the next, until you
// stop it or the time is up. Started from the Sovereign menu, stopped with one tap on
// the pill at the top of the feed. SovereignAdvance does the moving on.
#import <UIKit/UIKit.h>
#import "SovereignCore.h"

@interface SovereignListen : NSObject
+ (instancetype)shared;
+ (void)install;                              // defaults, settings row, menu actions; from %ctor
+ (BOOL)on;                                   // any thread
+ (BOOL)playsOnce;                            // on, and For You is the feed that plays
- (void)feedAppeared:(UIViewController *)feed;    // ignored unless it is For You

// Main thread.
- (void)startFor:(NSInteger)minutes;          // 0: until you stop it
- (void)stop;
@property (nonatomic, readonly) BOOL ending;  // the time is up and the last video is playing

// Which videos. How much of the sound is talking, from 0 to 1; -1 if TikTok did not say.
+ (double)speechIn:(id)model;
// Moves what is not mostly talking from one page of the feed to `dropped`. A page with
// little talking keeps its best, so the feed never runs dry. Any thread.
+ (void)chooseFrom:(NSMutableArray *)page dropped:(NSMutableArray *)dropped;
// The same for one video that is on screen already: loaded before this was switched on.
+ (SovereignReason *)reasonToSkip:(id)model;

@property (nonatomic, copy) NSDate *(^clock)(void);   // replaced in tests
@end

// "Listening, 12 min" with a cross. The whole of it is the button.
@interface SovListenPill : UIButton
- (void)showText:(NSString *)text spoken:(NSString *)spoken symbol:(NSString *)symbol;
@property (nonatomic) BOOL opens;               // a tap shows more, it does not end anything
@end

// "Listen": for how long. A tap starts it.
@interface SovListenChoices : UITableViewController
+ (UIViewController *)sheet;      // ready to present
@end
