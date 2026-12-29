// Sovereign advance: the feed never gets stuck on one thing.
//
// Put the phone down to brush your teeth and TikTok plays the same video until you
// come back. This moves on after it has played a few times, and after a minute on a
// photo post or a LIVE, which never end by themselves. Any touch means someone is
// there, and starts the count again.
#import <UIKit/UIKit.h>

@interface SovereignAdvance : NSObject
+ (instancetype)shared;
+ (NSInteger)plays;                          // sov_moveOn: how often a video may play. 0 is off
- (void)onPage:(UIViewController *)page;     // a feed page has something on screen
- (void)looped:(UIViewController *)page;     // the video there ended and is about to start again
- (void)touched;
@property (nonatomic, readonly) NSUInteger touches;   // since TikTok opened
@property (nonatomic, readonly) NSTimeInterval touchedAt;   // the last one, in system uptime; 0 if there was none
@property (nonatomic, copy) void (^onTouch)(void);    // SovereignCalm, while the screen is dark

// The decisions, without the app around them.
- (BOOL)played:(NSString *)item atMost:(NSInteger)plays;    // call once per time it ended. YES: move on
- (BOOL)stillOn:(NSString *)item;                           // YES: a minute has gone by, move on
@property (nonatomic, copy) NSTimeInterval (^clock)(void);            // these two are
@property (nonatomic, copy) BOOL (^free)(UIViewController *page);     // replaced in tests
@end
