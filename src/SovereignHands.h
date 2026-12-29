// Sovereign hands: the next video, or the one before, without touching the glass.
//
// Two squeezes on AirPods, three for the one before, the arrows on the lock screen, and
// what SovereignVoice hears. TikTok's own player for the lock screen (on with "Play with the
// screen off") already gets those presses and skips ten seconds. This answers first.
#import <UIKit/UIKit.h>

@interface SovereignHands : NSObject
+ (instancetype)shared;
+ (void)install;                                 // default and settings row; from %ctor
+ (BOOL)on;                                      // the switch for headphones and the lock screen

// From the hooks: TTKAudioPanelService. Main thread.
- (BOOL)pressed:(NSInteger)step from:(id)service;   // 1 next, -1 back. NO: leave it to TikTok
- (void)dressLockScreen:(id)service;                // arrows instead of the ten second buttons
// Play and pause from headphones, while you look at TikTok. TikTok pauses the whole page then,
// and no swipe starts anything again: headphones that hop to a watch left a dead feed behind.
- (BOOL)wants:(NSInteger)play from:(id)service;     // 1 play, 0 pause, -1 the other one. NO: leave it to TikTok
- (void)scrollEnded:(id)table;                      // TTKFeedTableViewService, before TikTok looks: a new video wakes the page

// Main thread. `page` is For You, another feed or a video opened from somewhere.
- (BOOL)inFront:(UIViewController *)page;           // it is what you are looking at, with nothing over it
- (BOOL)move:(NSInteger)step on:(UIViewController *)page;   // NO: nothing happened
- (BOOL)play:(BOOL)play on:(UIViewController *)page;        // or pause

// Replaced in tests.
@property (nonatomic, copy) BOOL (^away)(void);                            // TikTok is in the background
@property (nonatomic, copy) BOOL (^clear)(UIViewController *page);         // what -inFront: asks
@property (nonatomic, copy) void (^later)(NSTimeInterval, dispatch_block_t);
@property (nonatomic, copy) id (^center)(void);                            // MPRemoteCommandCenter
@end
