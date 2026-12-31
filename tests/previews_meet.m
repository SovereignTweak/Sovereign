// What Sovereign says on the feed, over a real picture (SOV_BACK: its path).
//   SovMeetLive SovMeetFade SovMeetRecipe SovMeetGlass SovMeetDone SovMeetHello SovMeetSmall SovMeetLarge
#import "../src/SovereignCalm.h"
#import "../src/SovereignMeet.h"
@interface NSObject (MeetAsk)
- (instancetype)initWithVideos:(NSInteger)v minutes:(NSInteger)m last:(NSInteger)l;
@end
@interface SovereignSession (MeetPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end
static UIViewController *root(void) { for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) return ((UIWindowScene *)s).windows.firstObject.rootViewController; return nil; }
static void front(void) {
    for (NSString *k in @[@"sov_session", @"sov_session_night", @"sov_calm_drain"]) [NSUserDefaults.standardUserDefaults setBool:NO forKey:k];
    UIImage *back = [UIImage imageWithContentsOfFile:NSProcessInfo.processInfo.environment[@"SOV_BACK"] ?: @""];
    if (back) { UIImageView *v = [[UIImageView alloc] initWithFrame:root().view.bounds]; v.image = back; v.contentMode = UIViewContentModeScaleAspectFill; [root().view addSubview:v]; }
    [SovereignSession install]; [SovereignCalm install]; [SovereignSession shared].feed = root(); [SovereignSession shared].onScreen = YES;
}
static void ask(NSString *ident, NSString *with) { front(); SovQuestion *q = [SovQuestion named:ident]; [[SovereignCalm shared] say:[q.text stringByReplacingOccurrencesOfString:@"%@" withString:with ?: @""] symbol:q.symbol color:q.color buttons:@[q.yes, q.no] for:60 picked:nil]; }
#define SCREEN(name) @interface name : NSObject @end @implementation name + (NSNumber *)sovTakes { return @1.8; } + (UIViewController *)sovPreview
SCREEN(SovMeetLive) { ask(@"live", nil); return nil; } @end
SCREEN(SovMeetFade) { ask(@"fade", @"45"); return nil; } @end
SCREEN(SovMeetRecipe) { ask(@"recipe", @"9"); return nil; } @end
SCREEN(SovMeetGlass) { ask(@"glass", nil); return nil; } @end
SCREEN(SovMeetDone) { ask(@"live", nil); dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{ [[SovereignCalm shared] tell:[SovQuestion named:@"live"].after undo:^{}]; }); return nil; } @end
SCREEN(SovMeetHello) { front(); [[SovereignCalm shared] say:@"Ads, TikTok Shop and repeat videos are already hidden. To change anything else, tap the crown." symbol:@"crown.fill" color:[UIColor colorWithRed:0.96 green:0.70 blue:0.20 alpha:1] buttons:@[@"Got it", @"Show me"] for:60 picked:nil]; return nil; } @end
SCREEN(SovMeetSmall) { front(); [[SovereignCalm shared] say:@"Your thumb has scrolled farther than a giraffe is tall." buttons:@[] for:60 picked:nil]; return nil; } @end
SCREEN(SovMeetSession) { front(); [[SovereignSession shared] rest:[[NSClassFromString(@"SovSessionAskCard") alloc] initWithVideos:30 minutes:15 last:0]]; return nil; } @end
SCREEN(SovMeetIntro) { front(); SovQuestion *q = [SovQuestion named:@"fade"]; [[SovereignCalm shared] say:@"Want help putting TikTok down? The longer you scroll, the more the color and sound fade, like this." symbol:q.symbol color:q.color buttons:@[q.yes, q.no] for:60 picked:nil]; return nil; } @end
SCREEN(SovMeetTurnedOn) { front(); SovQuestion *q = [SovQuestion named:@"fade"]; [[SovereignCalm shared] say:q.text symbol:q.symbol color:q.color buttons:@[q.yes, q.no] for:60 picked:nil]; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{ [[SovereignCalm shared] tell:q.after undo:^{}]; }); return nil; } @end
SCREEN(SovMeetSessionFade) { NSUserDefaults *d = NSUserDefaults.standardUserDefaults; [d setBool:YES forKey:@"sov_calm_drain"]; [d setInteger:50 forKey:@"sov_calm_drainAfter"]; front(); [[SovereignSession shared] rest:[[NSClassFromString(@"SovSessionAskCard") alloc] initWithVideos:30 minutes:15 last:0]]; [d removeObjectForKey:@"sov_calm_drain"]; [d removeObjectForKey:@"sov_calm_drainAfter"]; return nil; } @end
