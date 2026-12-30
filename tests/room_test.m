// The room comes back: TikTok's own views stay as they were, touches follow, and it all goes away again. tests/run.sh room
#import "../src/SovereignCalm.h"
#import "../src/SovereignGray.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignRoom.h"
#import "../src/SovereignTide.h"
#import <objc/message.h>
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void run(SovRoomView *v, double s) { for (int i = 0; i < s * 60; i++) [v step:1.0 / 60]; }
static void set(NSString *key, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSDate *at(NSString *iso) { return [[NSISO8601DateFormatter new] dateFromString:iso]; }

// TikTok's page, as the probe saw it on the phone: the list lies in TTKFeedRootComponent, that fills the page.
@interface AWENewFeedTableViewController : UIViewController
@property (nonatomic, strong) id currentAweme;
@property (nonatomic) BOOL isPlaying, isCommentPanelShowing;
@property (nonatomic, strong) UIView *root; @property (nonatomic, strong) UITableView *list; @property (nonatomic, strong) UIButton *like; @property (nonatomic, strong) UIView *hub;
@property (nonatomic) int nexts, befores;
@end
@implementation AWENewFeedTableViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.frame = CGRectMake(0, 0, 440, 956);
    self.root = [[UIView alloc] initWithFrame:self.view.bounds];
    self.list = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 440, 873)];
    self.list.contentSize = CGSizeMake(440, 8730);
    self.like = [[UIButton alloc] initWithFrame:CGRectMake(383, 873 + 552, 49, 48)];
    [self.view addSubview:self.root]; [self.root addSubview:self.list]; [self.list addSubview:self.like];
    self.list.contentOffset = CGPointMake(0, 873);
    [self.view addSubview:self.hub = [[UIView alloc] initWithFrame:CGRectMake(12, 214, 44, 44)]];
}
- (void)play { self.isPlaying = YES; }
- (void)pause { self.isPlaying = NO; }
- (void)scrollToNextVideo { self.nexts++; }
- (void)scrollToPreviousVideo { self.befores++; }
@end
@interface Tabs : UITabBarController @property (nonatomic, strong) UITabBar *own; @end
@implementation Tabs
- (UITabBar *)tabBar { return self.own ?: super.tabBar; }
@end
@interface SovRoomView (Test) - (void)p_leave; - (void)p_twinkle; - (void)p_start:(double)level; - (void)p_swiped:(UISwipeGestureRecognizer *)s; @end
static BOOL same(CGRect a, CGRect b) { return fabs(a.origin.x - b.origin.x) + fabs(a.origin.y - b.origin.y) + fabs(a.size.width - b.size.width) + fabs(a.size.height - b.size.height) < 0.1; }

int main(void) { @autoreleasepool {
    // Settings outlive a run: they are in ~/Library/Preferences, whatever HOME says.
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    NSTimeZone *york = [NSTimeZone timeZoneWithName:@"America/New_York"];
    BOOL rising = NO;
    double seven = SovRoomSun(at(@"2027-04-05T07:00:00-04:00"), york, &rising); check(seven > 0 && seven < 10 && rising, [NSString stringWithFormat:@"seven on an April morning: the sun is just up (%.1f)", seven]);
    check(SovRoomSun(at(@"2027-04-05T13:00:00-04:00"), york, NULL) > 50, @"at one it stands high");
    double half = SovRoomSun(at(@"2027-04-05T19:30:00-04:00"), york, &rising); check(half < 0 && half > -6 && !rising, [NSString stringWithFormat:@"half past seven: just gone (%.1f)", half]);
    check(SovRoomSun(at(@"2027-04-05T23:30:00-04:00"), york, NULL) < -30, @"and at half past eleven it is night");
    check(SovRoomSun(at(@"2026-12-21T17:30:00-05:00"), york, NULL) < -8 && SovRoomSun(at(@"2027-06-21T19:30:00-04:00"), york, NULL) > 5, @"half past five in December is dark, half past seven in June is not");
    check(SovRoomSun(at(@"2026-12-21T18:00:00+11:00"), [NSTimeZone timeZoneWithName:@"Australia/Sydney"], NULL) > 10, @"summer in Sydney");
    check(SovRoomMoon(at(@"2027-01-22T12:17:00Z")) > 0.47 && SovRoomMoon(at(@"2027-01-22T12:17:00Z")) < 0.53, @"the moon is full when it is full");
    BOOL readable = YES;
    for (double sun = -40; sun <= 80; sun += 0.5) for (int up = 0; up < 2; up++) {
        // The time stands between the top and a third of the way down. Large text needs 3 to 1.
        NSArray<UIColor *> *sky = SovRoomSky(sun, up);
        CGFloat a[4], b[4]; [sky[0] getRed:a green:a + 1 blue:a + 2 alpha:a + 3]; [sky[1] getRed:b green:b + 1 blue:b + 2 alpha:b + 3];
        double light = 0; for (int i = 0; i < 3; i++) { double c = a[i] + (b[i] - a[i]) * 0.5; c = c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); light += c * (double[]){0.2126, 0.7152, 0.0722}[i]; }
        if (1.05 / (light + 0.05) < 3) { readable = NO; printf("      too light at %.1f: %.2f\n", sun, 1.05 / (light + 0.05)); break; }
    }
    check(readable, @"white numbers can be read at every hour");

    SovereignRoom.zone = york;
    SovereignRoom.clock = ^{ return at(@"2027-04-05T19:30:00-04:00"); };
    AWENewFeedTableViewController *feed = [AWENewFeedTableViewController new];
    UIView *page = feed.view;
    [SovereignRoom set:1 on:page over:1]; SovRoomView *v = [SovereignRoom view];
    v.level = 1; [v step:0];
    check(v.superview == page && v.videos == feed.root, @"it finds the view the videos lie in");
    check(CGRectEqualToRect(feed.list.frame, CGRectMake(0, 0, 440, 873)) && CGRectEqualToRect(feed.list.bounds, CGRectMake(0, 873, 440, 873)) && CGRectEqualToRect(feed.root.frame, page.bounds)
          && CGAffineTransformIsIdentity(feed.root.transform) && CGAffineTransformIsIdentity(feed.list.transform), @"every frame of TikTok's is as it was");
    CGRect seen = [feed.list convertRect:feed.list.bounds toView:page];
    check(same(seen, v.seen) && fabs(seen.size.width - 264) < 0.1 && fabs(seen.size.height / seen.size.width - 873.0 / 440) < 0.001, [NSString stringWithFormat:@"the video is seen whole, where the room leaves it free (%.0f x %.0f)", seen.size.width, seen.size.height]);
    CGPoint like = [page convertPoint:CGPointMake(24, 24) fromView:feed.like];
    check(CGRectContainsPoint(v.seen, like) && [page hitTest:like withEvent:nil] == feed.like, @"a tap on the small heart is TikTok's");
    check([[page hitTest:CGPointMake(220, 180) withEvent:nil] isDescendantOfView:v] && [[page hitTest:CGPointMake(30, 600) withEvent:nil] isDescendantOfView:v], @"and one on the sky is not");
    check([page hitTest:CGPointMake(30, 230) withEvent:nil] == feed.hub, @"our button stays in front of the sky");
    check(![[page hitTest:CGPointMake(220, 900) withEvent:nil] isDescendantOfView:v], @"under the videos it takes nothing");
    printf("      it says %s, %s\n", v.door.accessibilityLabel.UTF8String, v.door.accessibilityValue.UTF8String);
    check([v.accessibilityElements isEqual:@[v.door]] && [v.door.accessibilityLabel isEqual:@"Leave my feed"] && ([v.door.accessibilityValue containsString:@"7:30"] || [v.door.accessibilityValue containsString:@"19:30"]) && v.door.frame.size.height > 44, @"VoiceOver finds the way out and the time");
    __block int left = 0; SovereignRoom.onLeave = ^{ left++; };
    [v p_leave]; check(left == 1, @"a tap on the sky leaves");
    UISwipeGestureRecognizer *up = [UISwipeGestureRecognizer new], *down = [UISwipeGestureRecognizer new]; up.direction = UISwipeGestureRecognizerDirectionUp; down.direction = UISwipeGestureRecognizerDirectionDown;
    [v p_swiped:up]; [v p_swiped:down]; [v p_swiped:up]; check(feed.nexts == 2 && feed.befores == 1, @"a swipe that begins on it turns the page");

    [SovereignRoom set:0.2 on:page over:1]; [v step:0]; [v p_leave];
    check(!v.isOpen && left == 1 && v.accessibilityElements.count == 0, @"a thin edge is not a door");
    double wide = 0; BOOL grows = YES; for (int i = 0; i <= 20; i++) { double a = i / 20.0; [SovereignRoom set:a on:page over:1]; double w = a > 0 ? 440 - [SovereignRoom view].seen.size.width : 0; grows &= w >= wide - 0.01; wide = w; }
    check(grows && wide > 170, @"the room only grows");
    [SovereignRoom set:1 on:page over:1];
    [SovereignRoom commentsShowing:YES]; check(CATransform3DIsIdentity(feed.root.layer.sublayerTransform) && [SovereignRoom amount] == 1, @"comments get the space");
    [SovereignRoom commentsShowing:NO]; check(!CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"and it comes back when they close");
    [SovereignRoom commentsShowing:YES]; [SovereignRoom set:1 on:page over:1]; check(!CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"also when nobody said that they did");
    SovereignRoom.offline = YES; check(CATransform3DIsIdentity(feed.root.layer.sublayerTransform) && [page hitTest:CGPointMake(30, 600) withEvent:nil] != [SovereignRoom view] && [SovereignRoom amount] == 1, @"without a network TikTok's own buttons get the space");
    [SovereignRoom set:1 on:page over:1]; check(CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"also after the next video");
    SovereignRoom.offline = NO; check(!CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"and it comes back with the network");
    [SovereignRoom set:NAN on:page over:1]; check(CATransform3DIsIdentity(feed.root.layer.sublayerTransform) && ![SovereignRoom view].superview, @"nonsense is nothing, and nothing is left behind");

    // A page that is built another way, or that somebody else already draws differently.
    UIView *other = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 440, 956)]; UIView *video = [[UIView alloc] initWithFrame:other.bounds]; [other addSubview:video];
    [SovereignRoom set:1 on:other over:1]; check([SovereignRoom view].superview == other && ![SovereignRoom view].videos && CATransform3DIsIdentity(video.layer.sublayerTransform) && [other hitTest:CGPointMake(220, 500) withEvent:nil] == video, @"on another page it is only a frame");
    [SovereignRoom set:0 on:nil over:1];
    feed.root.layer.sublayerTransform = CATransform3DMakeScale(0.9, 0.9, 1);
    [SovereignRoom set:1 on:page over:1]; [SovereignRoom set:0 on:page over:1]; check(feed.root.layer.sublayerTransform.m11 == 0.9, @"what somebody else did to it is left alone");
    feed.root.layer.sublayerTransform = CATransform3DIdentity;

    [SovereignRoom set:1 on:page over:1]; v = [SovereignRoom view]; v.frame = CGRectMake(0, 0, 956, 440); [v step:0];
    check(CATransform3DIsIdentity(feed.root.layer.sublayerTransform) && ![v hitTest:CGPointMake(10, 200) withEvent:nil], @"on its side the video has the whole screen");
    v.frame = page.bounds; [v step:0]; check(!CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"and not when the phone is upright again");
    NSArray<CALayer *> *stars = [v valueForKey:@"_twinkling"]; [v p_twinkle]; check(stars.firstObject.animationKeys.count == 1, @"the stars twinkle");
    for (CALayer *l in stars) [l removeAllAnimations]; [v setValue:@YES forKey:@"_calm"]; [v p_twinkle]; [v p_start:0]; v.level = 0.7;
    check(!stars.firstObject.animationKeys && v.now == 0.7, @"with Reduce Motion they are still, and the room is there at once");
    [SovereignRoom set:0 on:page over:1];

    // There is no screen here, so its clock is this loop.
    [SovereignRoom set:0.5 on:page over:1.5]; v = [SovereignRoom view]; [v p_start:0];
    run(v, 0.2); double early = v.now; run(v, 5); check(early > 0.05 && early < 0.3 && v.now == 0.5, [NSString stringWithFormat:@"it goes there slowly (%.2f after a moment)", early]);
    [v step:-3]; [v step:NAN]; [v step:INFINITY]; check(v.now == 0.5, @"whatever the clock says");
    [v look]; spin(1.5); check([[v valueForKey:@"_picture"] contents] != nil, @"with a picture of the sky");
    [SovereignRoom set:0 on:page over:0.3]; check(!v.superview && CATransform3DIsIdentity(feed.root.layer.sublayerTransform), @"and takes itself away");

    // Glass tabs (SovereignGlass.h): the list goes on behind them, down to the edge of the screen.
    @autoreleasepool {
        AWENewFeedTableViewController *deep = [AWENewFeedTableViewController new];
        Tabs *tabs = [Tabs new];
        tabs.view.frame = CGRectMake(0, 0, 440, 956);
        [tabs addChildViewController:deep]; [tabs.view addSubview:deep.view]; deep.view.frame = tabs.view.bounds;
        tabs.own = [[UITabBar alloc] initWithFrame:CGRectMake(0, 873, 440, 83)]; [tabs.view addSubview:tabs.own];
        [SovereignRoom set:1 on:deep.view over:1]; SovRoomView *r = [SovereignRoom view]; r.level = 1; [r step:0]; CGRect before = r.seen;
        deep.list.frame = CGRectMake(0, 0, 440, 956); [r step:0];
        check(r.videos == deep.root && CGRectGetMaxY(before) < 873 && CGRectGetMaxY(r.seen) <= 863.1 && r.seen.origin.y > 200 && fabs(r.seen.size.width - 264) < 0.1,
              [NSString stringWithFormat:@"with glass tabs the picture still hangs clear of them (to %.0f, before %.0f)", CGRectGetMaxY(r.seen), CGRectGetMaxY(before)]);
        double low = 0; BOOL calm = YES; for (int i = 0; i <= 20; i++) { [r p_start:i / 20.0]; r.level = i / 20.0; double y = CGRectGetMaxY(r.seen); if (i) calm &= y <= low + 0.01; low = y; }
        check(calm, @"and gets there without a jump");
        [SovereignRoom set:0 on:deep.view over:1];
    }

    // From the count, in place of the other two.
    [SovereignManager registerDefaults]; [SovereignSession install]; [SovereignCalm install];
    set(@"sov_calm_drain", @YES); set(@"sov_calm_drainAfter", @10); set(@"sov_calm_drainHow", @3);
    [[SovereignSession shared] feedAppeared:feed]; spin(0.2);
    SovereignCalm *C = [SovereignCalm shared];
    void (^count)(int) = ^(int n) { [C setValue:@(n) forKey:@"drained"]; [C tick]; };
    count(10); check([SovereignRoom amount] == 0, @"the first ten videos are as always");
    count(15); check(fabs([SovereignRoom amount] - 0.5) < 0.01 && [SovereignGray amount] == 0 && [SovereignTide amount] == 0, @"half way, and it keeps its color and stays dry");
    set(@"sov_calm_drainHow", @2); [C tick]; check([SovereignRoom amount] == 0 && [SovereignGray amount] > 0.4 && [SovereignTide amount] > 0.5, @"\"Both\" is still the other two");
    set(@"sov_calm_drainHow", @3); [C tick];
    SovereignRoom.onLeave(); check(C.card.why == SovCalmLeft && [SovereignSession shared].cover == C.card && [C.card.text containsString:@"on your own"], @"the way out ends at a card");
    C.card.onBack(); check(![SovereignSession shared].cover, @"with a way back in");
    count(25); [[SovereignSession shared] feedLeft:feed]; spin(0.8); check([SovereignRoom amount] == 0, @"away from the feed the room is gone");
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
