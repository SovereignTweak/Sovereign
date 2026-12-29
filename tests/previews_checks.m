// What modules do to each other, in a real window: the button, the session card, the
// playback panel, turning Sovereign off, and rows that come and go. The result is what
// the screenshot shows, and in the log.
//   tests/shot.sh out SovChecks SovRulesPress
#import "../src/SovereignGuard.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSession.h"
#import "../src/Settings/SovHomeUI.h"
#import <objc/runtime.h>

NSString *sovSampleDay(void);          // previews_home.m
void sovInstallModules(void);

@interface SovCheckVideo : NSObject
@property (nonatomic, copy) NSString *itemID;
@end
@implementation SovCheckVideo
- (id)valueForUndefinedKey:(NSString *)k { return nil; }
@end

@interface SovCheckPlayer : NSObject <SovFeedPlayer>
@property (nonatomic, strong) SovCheckVideo *model;
@property (nonatomic, strong) UIViewController *container;
@property (nonatomic) BOOL isPlaying;
@property (nonatomic) double playbackRate;
@end
@implementation SovCheckPlayer
- (double)duration { return 30; }
- (double)currentPlaybackTime { return 4; }
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q { self.playbackRate = r; }
- (void)setVolumn:(double)v {}
- (UIImage *)currentFrameAsImage { return nil; }
- (id)bsModel { return nil; }
- (id)speedControlService { return nil; }
@end

@interface SovHomeList (Checks)
- (void)turn:(NSDictionary *)row on:(BOOL)on;
@end

@interface SovChecks : NSObject @end
@implementation SovChecks
static NSMutableString *said;
static void ok(BOOL yes, NSString *what) { [said appendFormat:@"%@  %@\n", yes ? @"ok" : @"FAIL", what]; }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); }
+ (NSNumber *)sovTakes { return @8.5; }
// From a timer: inside a block on the main queue, spin() would hold up that queue.
+ (UIViewController *)sovPreview {
    [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:NO block:^(NSTimer *t) { [self run]; }];
    return nil;
}
+ (void)run {
    said = [NSMutableString string];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    UIWindow *w = nil;
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) w = s.windows.firstObject;
    UIViewController *feed = w.rootViewController, *cell = [UIViewController new];
    [feed addChildViewController:cell];
    SovereignLens *lens = [SovereignLens shared];
    SovereignSession *session = [SovereignSession shared];
    [session setValue:[SovSessionState new] forKey:@"state"];
    static SovCheckVideo *video;
    video = [SovCheckVideo new]; video.itemID = @"7412";

    [lens attachTo:feed];
    UIView *(^hub)(void) = ^{ return (UIView *)[lens valueForKey:@"hub"]; };
    ok(hub().superview == feed.view && hub().alpha == 1, @"the button is on the feed");
    [d setBool:YES forKey:@"sov_session"];
    [session feedAppeared:feed];
    spin(0.3);
    ok([session isHolding:feed] && hub().alpha == 0 && !hub().userInteractionEnabled, @"it goes when a session card comes up");
    [SovereignBus postShown:video];
    ok(hub().alpha == 0, @"and stays away when the next video comes up");
    [d setBool:NO forKey:@"sov_session"];
    spin(0.8);
    ok(![session isHolding:feed] && hub().alpha == 1, @"and is back when the card is gone");

    SovCheckPlayer *p = [SovCheckPlayer new];
    p.model = video; p.container = cell; p.playbackRate = 1; p.isPlaying = YES;
    SovereignPlayer *player = [SovereignPlayer shared];
    [player playerDidShow:p];
    [SovPlayerPanel presentFrom:feed model:video];
    spin(0.8);
    UIViewController *panel = feed.presentedViewController;
    ok([panel isKindOfClass:[SovPlayerPanel class]] && player.onTick, @"Playback opens");
    [SovPlayerPanel presentFrom:panel model:video];
    spin(0.8);
    ok(!panel.presentedViewController && player.onTick, @"a second tap on Playback does not stack another one");
    [session startNow];
    spin(1.2);
    ok([session isHolding:feed] && !feed.presentedViewController && !player.onTick, @"a session card closes the panel");
    [player togglePlay]; [player togglePlay];
    ok(!p.isPlaying, @"and nothing plays under the card");

    [SovereignGuard useFolder:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    [SovereignGuard turnOff];
    spin(0.4);
    ok(!hub().superview && ![session isHolding:feed], @"turning Sovereign off takes the button and the card at once");
    [SovereignGuard turnOn];
    ok(hub().superview == feed.view, @"turning it on brings the button back at once");
    [d removeObjectForKey:@"sov_session_manual"];
    [session performSelector:@selector(open)];

    SovHomeGroupScreen *group = [[SovHomeGroupScreen alloc] initWithGroup:@"Your feed"];
    [feed presentViewController:[[UINavigationController alloc] initWithRootViewController:group] animated:NO completion:nil];
    spin(0.5);
    NSInteger (^rows)(void) = ^{ NSInteger n = 0; for (NSInteger s = 0; s < group.tableView.numberOfSections; s++) n += [group.tableView numberOfRowsInSection:s]; return n; };
    NSInteger before = rows();
    [group turn:[SovHomeCatalog rowForKey:@"sov_feed_filter"] on:YES];
    spin(0.5);
    ok(rows() == before + 3, @"three rows come in under Filter by length and type");
    [group turn:[SovHomeCatalog rowForKey:@"sov_feed_filter"] on:NO];
    spin(0.5);
    ok(rows() == before, @"and go again");
    [feed dismissViewControllerAnimated:NO completion:nil];
    spin(0.3);

    NSLog(@"[Sovereign] checks: %@", [said containsString:@"FAIL"] ? said : @"all good");
    UIViewController *show = [UIViewController new];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 90, 360, 640)];
    l.numberOfLines = 0;
    l.text = said;
    show.view.backgroundColor = UIColor.systemBackgroundColor;
    [show.view addSubview:l];
    [feed presentViewController:show animated:NO completion:nil];
}
@end
