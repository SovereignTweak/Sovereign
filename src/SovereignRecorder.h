// Sovereign feed recorder: a black box for the For You feed.
//
// While on, it writes one JSON line per video the feed was handed, shown or
// blocked, with every commercial field TikTok attached to it. "Report a missed ad"
// in the Sovereign menu marks the video on screen as an ad that got through.
// Everything stays in Documents/Sovereign on the phone until you export it yourself.
#import <UIKit/UIKit.h>

@interface SovereignRecorder : NSObject
+ (instancetype)shared;
+ (BOOL)isOn;
+ (void)install;                                     // settings rows and the menu action; from %ctor
- (void)start;                                       // idempotent, main thread
- (void)noteList:(NSArray *)list where:(NSString *)where;
- (void)report:(id)model;                            // everything about a video the filter missed
- (void)exportFrom:(UIViewController *)presenter;
- (void)erase;
@end
