// One speed, the buttons in the corner, no LIVE and links that leave: stand-ins for TikTok's classes. tests/run.sh playing
#import "../src/SovereignPlaying.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSave.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(Author, @property NSString *userID; @property NSInteger followStatus;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property Author *author; @property NSInteger awemeType; @property id cellRoom, photoAlbum;)
MODEL(Source, @property AWEAwemeModel *awemeModel;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void set(NSString *k, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:k]; }
static BOOL near(double a, double b) { return fabs(a - b) < 0.02; }

// The hooks of SovereignPlaying.x, written out: Logos does not run here.
@interface TTKMediaSpeedControlService : NSObject
@property Source *sharedSourceInfoService; @property double playbackRate, found;
@end
@implementation TTKMediaSpeedControlService { double _rate; }
- (double)playbackRate { return _rate; }
- (void)setPlaybackRate:(double)r { _rate = [SovereignPlaying rate:r for:self]; }
- (void)setPlaybackRate:(double)r coefficientConfig:(id)c { _rate = r; }
- (void)changeSpeed:(double)r logExtraDict:(id)d { [SovereignPlaying picking:r in:self]; self.playbackRate = r; }
- (void)fingerDown { self.found = _rate; self.playbackRate = 2; }
- (void)fingerUp { [self changeSpeed:self.found logExtraDict:nil]; }
@end
@interface TTKMediaVideoPlayerController : NSObject
@property AWEAwemeModel *model; @property TTKMediaSpeedControlService *speedControlService; @property BOOL isPlaying;
@end
@implementation TTKMediaVideoPlayerController
- (double)playbackRate { return self.speedControlService.playbackRate; }
- (void)changeSpeed:(double)r logExtraDict:(id)d ignoreTrack:(BOOL)i { self.speedControlService.playbackRate = r; }
- (double)currentPlaybackTime { return 0; }
- (void)play { self.isPlaying = YES; }
- (void)pause { self.isPlaying = NO; }
- (void)seekToTime:(double)t completion:(id)c {}
- (void)setVolumn:(double)v {}
@end

static AWEAwemeModel *video(NSString *item, NSString *who) {
    AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = item; m.author = [Author new]; m.author.userID = who; return m;
}
static TTKMediaVideoPlayerController *ready(NSString *item, NSString *who) {      // the way TikTok prepares one: at 1
    TTKMediaVideoPlayerController *p = [TTKMediaVideoPlayerController new];
    p.model = video(item, who); p.speedControlService = [TTKMediaSpeedControlService new];
    p.speedControlService.sharedSourceInfoService = [Source new]; p.speedControlService.sharedSourceInfoService.awemeModel = p.model;
    p.speedControlService.playbackRate = 1;
    return p;
}
static void show(id p) { [SovereignPlayer.shared playerDidShow:p]; }

@interface Controls : NSObject @property BOOL hidden; @property int calls; @end
@implementation Controls
- (void)hideAllElements:(BOOL)h exceptArray:(NSArray *)a { self.hidden = h; self.calls++; }
@end
@interface Page : UIViewController @property id model; @property Controls *interactionController; @end
@implementation Page @end
@interface Cell : UITableViewCell @property Page *viewController; @end
@implementation Cell @end
static void give(Cell *c, AWEAwemeModel *m) { c.viewController.model = m; [SovereignPlaying dress:c model:m]; }
static NSUInteger count(UIView *v, NSInteger tag) { NSUInteger n = 0; for (UIView *s in v.subviews) n += s.tag == tag; return n; }

@interface SparkViewController : UIViewController @property id originURL; @end
@implementation SparkViewController @end
@interface PIPOSparkViewController : SparkViewController @end
@implementation PIPOSparkViewController @end
@interface Nav : UINavigationController @end        // no window here, so it says itself what is on it
@implementation Nav { NSMutableArray *_list; }
- (instancetype)initWith:(NSArray *)l { if ((self = [super init])) { [super setViewControllers:l animated:NO]; } return self; }
@end

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults]; [SovereignPlaying install];

    printf("-- one speed\n");
    TTKMediaVideoPlayerController *p = ready(@"1", @"a");
    show(p);
    check(near(p.playbackRate, 1), @"off: TikTok's own");
    set(@"sov_oneSpeedRate", @1.5);
    p = ready(@"2", @"a");
    check(near(p.playbackRate, 1), @"a speed alone does nothing, the switch is off");
    set(@"sov_oneSpeed", @YES);
    show(p);
    check(near(p.playbackRate, 1.5), @"a video that was ready before the switch comes up at it");
    p = ready(@"3", @"a");
    check(near(p.playbackRate, 1.5), @"every one after that is made at it");
    show(p);
    TTKMediaSpeedControlService *s = p.speedControlService;
    [s fingerDown]; check(near(s.playbackRate, 2), @"a finger held down plays at 2x");
    [s fingerUp]; check(near(s.playbackRate, 1.5), @"and lets go to the one speed");
    [s fingerDown]; s.found = 1; [s fingerUp]; check(near(s.playbackRate, 1.5), @"also when TikTok goes back to 1");
    [s changeSpeed:0.5 logExtraDict:nil]; check(near(s.playbackRate, 0.5), @"a pick from TikTok's menu holds");
    [s changeSpeed:1 logExtraDict:nil]; check(near(s.playbackRate, 1), @"and so does Normal");
    [s fingerDown]; [s fingerUp]; check(near(s.playbackRate, 1), @"after a finger as well");
    s.sharedSourceInfoService.awemeModel = p.model = video(@"4", @"a"); s.playbackRate = 1;
    check(near(s.playbackRate, 1.5), @"the same player with the next video is at the one speed again");
    p = ready(@"5", @"a"); show(p); SovereignPlayer.shared.rate = 1;
    check(near(p.playbackRate, 1), @"Normal from Playback holds");
    set(@"sov_player_keep", @YES);
    SovereignPlayer.shared.rate = 0.8; SovereignPlayer.shared.keepsRateForCreator = YES;
    p = ready(@"6", @"a"); check(near(p.playbackRate, 1), @"a creator with a speed of their own is left to that");
    show(p); check(near(p.playbackRate, 0.8), @"and gets it");
    [SovereignPlayer forgetCreator:nil];
    p = ready(@"7", @"a"); set(@"sov_oneSpeed", @NO); show(p);
    check(near(p.playbackRate, 1), @"off: one that was ready at it comes up at 1");
    set(@"sov_oneSpeed", @YES); set(@"sov_oneSpeedRate", @1);
    p = ready(@"8", @"a"); show(p); check(near(p.playbackRate, 1), @"1 changes nothing");
    set(@"sov_oneSpeedRate", @"fast"); check([SovereignPlaying rate:1 for:s] == 1, @"neither does nonsense");
    set(@"sov_oneSpeed", @NO);

    printf("-- no LIVE\n");
    AWEAwemeModel *live = video(@"9", @"a"), *plain = video(@"10", @"b"); live.awemeType = 101;
    set(@"sov_noLive", @NO); check([SovereignFeedFilter filter:@[live, plain] where:@"t"].count == 2, @"off: it stays");
    set(@"sov_noLive", @YES); check([[SovereignFeedFilter filter:@[live, plain] where:@"t"] isEqual:@[plain]], @"on: it is left out of For You");
    check([[SovereignFeedFilter ruleBlocking:live].source isEqual:@"feed.live"] && ![SovereignFeedFilter ruleBlocking:plain], @"with a reason to show");
    AWEAwemeModel *friend = video(@"11", @"c"); friend.awemeType = 101; friend.author.followStatus = 1;
    check(![SovereignFeedFilter ruleBlocking:friend], @"but one from somebody you follow stays");

    printf("-- the corner\n");
    Cell *c = [Cell new]; c.frame = CGRectMake(0, 0, 400, 800); c.viewController = [Page new]; c.viewController.interactionController = [Controls new];
    set(@"sov_eyeButton", @NO); set(@"sov_saveButton", @NO); give(c, plain);
    check(![SovereignPlaying eyeIn:c] && ![SovereignSave buttonIn:c], @"both off: nothing is added");
    set(@"sov_eyeButton", @YES); set(@"sov_saveButton", @YES); give(c, plain); give(c, plain); [SovereignPlaying dress:c model:nil];
    UIButton *eye = [SovereignPlaying eyeIn:c]; [c layoutIfNeeded];
    check(count(c, 999) == 1 && count(c, 998) == 1, @"both on: one of each, however often it is asked");
    check(CGRectEqualToRect(eye.frame, CGRectMake(360, 50, 30, 30)), [@"the eye is in its corner: " stringByAppendingString:NSStringFromCGRect(eye.frame)]);
    Controls *ctl = c.viewController.interactionController;
    [eye sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
    check(ctl.hidden && [SovereignPlaying clear:c] && [SovereignSave buttonIn:c].hidden && !eye.hidden && [eye.accessibilityLabel hasPrefix:@"Show"], @"a tap clears the screen, all but the eye");
    [SovereignPlaying dress:c model:nil]; check(ctl.hidden && [SovereignSave buttonIn:c].hidden, @"the same video again stays clear");
    [eye sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
    check(!ctl.hidden && ![SovereignPlaying clear:c] && ![SovereignSave buttonIn:c].hidden, @"another brings it back");
    [eye sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
    c.viewController = [Page new]; c.viewController.interactionController = [Controls new];
    give(c, video(@"11", @"c"));
    check(!ctl.hidden && ![SovereignPlaying clear:c] && [eye.accessibilityLabel hasPrefix:@"Clear"], @"a new video starts with everything, and the old page got its own back");
    [eye sendActionsForControlEvents:UIControlEventPrimaryActionTriggered]; set(@"sov_eyeButton", @NO); [SovereignPlaying dress:c model:nil];
    check(![SovereignPlaying eyeIn:c] && !c.viewController.interactionController.hidden && ![SovereignSave buttonIn:c].hidden, @"off while it was clear: the button goes and everything is back");
    set(@"sov_eyeButton", @YES);
    AWEAwemeModel *photo = video(@"12", @"c"); photo.photoAlbum = @{}; give(c, photo);
    check([SovereignPlaying eyeIn:c].transform.ty == 36 && [SovereignSave buttonIn:c].transform.ty == 36, @"both lower on a photo post");
    give(c, plain); check([SovereignPlaying eyeIn:c].transform.ty == 0 && [SovereignSave buttonIn:c].transform.ty == 0, @"and back up on a video");
    give(c, live); check(![SovereignPlaying eyeIn:c] && ![SovereignSave buttonIn:c], @"none on a LIVE");
    give(c, video(@"card_1_2", nil)); check(![SovereignPlaying eyeIn:c], @"none on a card");

    printf("-- links\n");
    NSString *(^out)(NSString *) = ^(NSString *web) {
        NSURLComponents *u = [NSURLComponents componentsWithString:@"aweme://webview/"]; u.queryItems = @[[NSURLQueryItem queryItemWithName:@"url" value:web], [NSURLQueryItem queryItemWithName:@"title" value:@"x"]];
        NSString *a = [SovereignPlaying outside:u.URL].absoluteString, *b = [SovereignPlaying outside:u.URL.absoluteString].absoluteString;
        return a == b || [a isEqual:b] ? a : @"not the same as text";
    };
    check([out(@"https://noodles.example/menu?a=1&b=2") isEqual:@"https://noodles.example/menu?a=1&b=2"], @"a page outside of TikTok goes out");
    check([out(@"https://www.tiktok.com/link/v2?aid=1&target=https%3A%2F%2Fnoodles.example%2F") isEqual:@"https://noodles.example/"], @"a link in a bio, without the page in between");
    for (NSString *in in @[@"https://www.tiktok.com/legal/privacy", @"https://inapp.tiktokv.com/x", @"https://www.tiktok.com/link/v2?target=https%3A%2F%2Fwww.tiktok.com%2F", @"https://twitter.com/account/login_challenge", @"https://api.twitter.com/oauth/authenticate",
                             @"https://accounts.google.com/signin", @"https://shop.example/passport/web", @"https://bank.example/3ds/check", @"aweme://user/profile/1", @"javascript:alert(1)", @"not a link"])
        check(!out(in), [@"stays: " stringByAppendingString:in]);
    check(![SovereignPlaying outside:nil] && ![SovereignPlaying outside:@7] && ![SovereignPlaying outside:@"aweme://lynxview/?surl=x"], @"nothing to open");
    __block NSURL *opened; __block BOOL works = YES;
    SovereignPlaying.openLink = ^(NSURL *u, void (^done)(BOOL)) { opened = u; done(works); };
    NSString *origin = @"aweme://webview/?url=https%3A%2F%2Fnoodles.example%2F";
    UIViewController *root = [UIViewController new]; SparkViewController *web = [SparkViewController new]; web.originURL = origin;
    UINavigationController *nav = [Nav new]; [nav setViewControllers:@[root, web] animated:NO];
    set(@"sov_ownBrowser", @NO); [SovereignPlaying pageCameUp:web]; check(!opened && nav.viewControllers.count == 2, @"off: TikTok's page stays");
    set(@"sov_ownBrowser", @YES); works = NO; [SovereignPlaying pageCameUp:web];
    check(opened && nav.viewControllers.count == 2, @"it could not be opened: the page stays");
    web = [SparkViewController new]; web.originURL = origin; [nav setViewControllers:@[root, web] animated:NO]; works = YES; [SovereignPlaying pageCameUp:web];
    check([opened.host isEqual:@"noodles.example"] && nav.topViewController == root, @"on: it opens outside, and TikTok's page is gone");
    opened = nil; SparkViewController *pay = [PIPOSparkViewController new]; pay.originURL = origin; [nav setViewControllers:@[root, pay] animated:NO]; [SovereignPlaying pageCameUp:pay];
    check(!opened, @"paying stays inside");
    web = [SparkViewController new]; web.originURL = origin; [root addChildViewController:web]; [SovereignPlaying pageCameUp:web];
    check(!opened, @"a page inside another one is left alone");

    printf("%s\n", failed ? "FAILED" : "all good");
    return failed != 0;
}}
