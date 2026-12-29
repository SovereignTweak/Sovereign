// The next video from headphones and the lock screen: what is scrolled, what is reported
// to TikTok with the screen off, and when it is left alone. tests/run.sh hands
#import "../src/SovereignHands.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSession.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

@interface AWEAwemeModel : NSObject @property NSString *itemID; @property id photoAlbum, cellRoom; @property NSInteger awemeType; @end
@implementation AWEAwemeModel @end
static AWEAwemeModel *video(NSString *item) { AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = item; return m; }

// A page of TikTok's: For You, or a video opened from somewhere.
@interface FakePage : UIViewController
@property (strong) NSMutableArray<NSString *> *did;
@property (strong) NSArray<AWEAwemeModel *> *list;
@property NSInteger row, current;        // what the table shows, and what TikTok thinks is playing
@property NSInteger state;               // 0 plays, 2 paused as a page
@property BOOL sound, broken, comments, skipOnce;
@end
@interface FakeTable : UITableView @property (weak) FakePage *page; @end
@implementation FakeTable
- (NSIndexPath *)indexPathForRowAtPoint:(CGPoint)p { return [NSIndexPath indexPathForRow:self.page.row inSection:0]; }
- (void)layoutIfNeeded { [super layoutIfNeeded]; [self.page.did addObject:@"layout"]; }
@end
@interface FakeService : NSObject @property (weak) FakePage *page; @property (strong) FakeTable *tableView; @end
@implementation FakeService
- (BOOL)go:(NSInteger)n name:(NSString *)name jump:(BOOL)jump {
    FakePage *p = self.page;
    if (p.row + n < 0 || p.row + n >= (NSInteger)p.list.count) return NO;
    [p.did addObject:name];
    p.row += n;
    if (!jump) [self end];
    return YES;
}
- (void)end {                            // _onScrollDidEnd: nothing for a page that is paused
    FakePage *p = self.page;
    if (p.state != 0) return;
    p.current = p.row;
    p.sound = !p.broken;
    if (p.skipOnce) { p.skipOnce = NO; [self scrollToNextBackgroundVideo]; }      // a rule, from inside
}
- (void)scrollToNextVideo { [self go:1 name:@"next" jump:NO]; }
- (void)scrollToPreviousVideo { [self go:-1 name:@"back" jump:NO]; }
- (BOOL)scrollToNextBackgroundVideo { return [self go:1 name:@"jump" jump:YES]; }
- (BOOL)scrollToPreviousBackgroundVideo { return [self go:-1 name:@"jump back" jump:YES]; }
- (void)legacy_triggerScrollViewDidEndMannually { [self.page.did addObject:@"report"]; [self end]; }
@end
@interface FakeControl : NSObject @property (weak) FakePage *page; @end
@implementation FakeControl
- (BOOL)isActive { return self.page.state == 0; }
- (void)setPlayState:(NSInteger)s { self.page.state = s; }
@end
@interface FakeItem : NSObject @property (strong) AWEAwemeModel *model; @end
@implementation FakeItem @end
@implementation FakePage { FakeService *_table; FakeControl *_control; }
- (FakeService *)tableViewService {
    if (!_table) { _table = [FakeService new]; _table.page = self; _table.tableView = [[FakeTable alloc] initWithFrame:CGRectMake(0, 0, 10, 10)]; _table.tableView.page = self; [self.did removeAllObjects]; }
    return _table;
}
- (FakeControl *)playControlService { if (!_control) { _control = [FakeControl new]; _control.page = self; } return _control; }
- (FakeItem *)currentItem { FakeItem *i = [FakeItem new]; i.model = self.list[self.current]; return i; }
- (BOOL)isPlaying { return self.sound && self.state == 0; }
- (BOOL)isCommentPanelShowing { return self.comments; }
- (void)play { [self.did addObject:@"play"]; self.state = 0; self.current = self.row; self.sound = !self.broken; }
- (void)pause { [self.did addObject:@"pause"]; self.state = 2; self.sound = NO; }
@end
@interface AWENewFeedTableViewController : FakePage @end
@implementation AWENewFeedTableViewController @end
@interface AWENewAwemeDetailTableViewController : FakePage @end
@implementation AWENewAwemeDetailTableViewController @end

// TikTok's side of the lock screen, and iOS's.
@interface FakePanel : NSObject { @public __weak id _provider; } @property BOOL isDetailSessionEnabled, isCommandCenterSetup; @end
@implementation FakePanel @end
@interface FakeCommand : NSObject @property (getter=isEnabled) BOOL enabled; @end
@implementation FakeCommand @end
@interface FakeCenter : NSObject @property (strong) FakeCommand *nextTrackCommand, *skipForwardCommand, *skipBackwardCommand; @end
@implementation FakeCenter @end

@interface FakePlayer : NSObject @property BOOL isPlaying; @property (strong) AWEAwemeModel *model; @property double currentPlaybackTime, duration, playbackRate; @end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v {}
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

static FakePage *page(Class cls, NSInteger n) {
    FakePage *p = [cls new];
    p.did = [NSMutableArray array];
    NSMutableArray *list = [NSMutableArray array];
    for (NSInteger i = 0; i < n; i++) [list addObject:video(@(7514830000000000000 + i).stringValue)];
    p.list = list;
    p.sound = YES;
    [p tableViewService];
    return p;
}
static NSString *did(FakePage *p) { NSString *s = [p.did componentsJoinedByString:@", "]; [p.did removeAllObjects]; return s; }
static void same(NSString *got, NSString *want, NSString *what) { check([got isEqual:want], [got isEqual:want] ? what : [NSString stringWithFormat:@"%@: wanted \"%@\", got \"%@\"", what, want, got]); }

static BOOL held;
static BOOL sovHeldNow(id self, SEL _cmd, id feed) { return held; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignHands install];
    method_setImplementation(class_getInstanceMethod([SovereignSession class], @selector(isHolding:)), (IMP)sovHeldNow);
    SovereignHands *H = [SovereignHands shared];
    __block BOOL away = NO, clear = YES;
    __block NSMutableArray<dispatch_block_t> *waiting = [NSMutableArray array];
    H.away = ^{ return away; };
    H.clear = ^(UIViewController *p) { return (BOOL)(clear && ![(FakePage *)p comments]); };
    H.later = ^(NSTimeInterval s, dispatch_block_t go) { [waiting addObject:[go copy]]; };
    void (^second)(void) = ^{ NSArray *now = [waiting copy]; [waiting removeAllObjects]; for (dispatch_block_t go in now) go(); };
    Class feedClass = AWENewFeedTableViewController.class;

    // --- in front ---------------------------------------------------------------------
    FakePage *p = page(feedClass, 5);
    FakePanel *panel = [FakePanel new];
    panel->_provider = p;
    check([H pressed:1 from:panel] && p.current == 1, @"two squeezes: the next video");
    same(did(p), @"next", @"with TikTok's own scroll and nothing else");
    check([H pressed:-1 from:panel] && p.current == 0, @"three: the one before");
    same(did(p), @"back", @"the same way");
    check(!waiting.count, @"nothing to look after");
    p.comments = YES;
    check(![H pressed:1 from:panel] && !p.did.count, @"not under open comments: TikTok gets the press");
    p.comments = NO; clear = NO;
    check(![H pressed:1 from:panel] && !p.did.count, @"nor on a page you cannot see");
    clear = YES; held = YES;
    check(![H pressed:1 from:panel] && !p.did.count, @"nor past the end of a session");
    held = NO; panel.isDetailSessionEnabled = YES;
    check(![H pressed:1 from:panel], @"a collection has its own next");
    panel.isDetailSessionEnabled = NO;
    NSObject *search = [NSObject new];
    panel->_provider = search;
    check(![H pressed:1 from:panel], @"so have search results");
    panel->_provider = nil;
    check(![H pressed:1 from:panel] && ![H pressed:1 from:nil] && ![H move:1 on:nil], @"and no page is no page");
    panel->_provider = p;
    [ud setBool:NO forKey:@"sov_player_squeeze"];
    check(![H pressed:1 from:panel] && !p.did.count, @"off, the press is TikTok's");
    [ud setBool:YES forKey:@"sov_player_squeeze"];

    // --- paused from the lock screen, then next -----------------------------------------
    [p pause]; [p.did removeAllObjects];
    check([H pressed:1 from:panel] && p.state == 0 && p.current == 1 && p.sound, @"after a pause the next video plays, like after a swipe");
    same(did(p), @"next", @"without starting the old one first");
    second();
    same(did(p), @"", @"it plays, so nothing more to do");
    p.row = p.current = 4; [p pause]; [p.did removeAllObjects];
    [H pressed:1 from:panel]; second();
    check(p.state == 2 && !p.sound && p.current == 4, @"at the end of the list a paused video stays paused");

    // --- screen off -----------------------------------------------------------------------
    away = YES;
    p = page(feedClass, 6); panel->_provider = p;
    check([H pressed:1 from:panel] && p.current == 1 && p.sound, @"screen off: the next video is made the current one");
    same(did(p), @"jump, layout, report", @"jump, put it in place, tell TikTok it is there");
    second();
    check(!p.did.count && !waiting.count, @"it plays: no more looks");
    [H pressed:-1 from:panel]; second();
    same(did(p), @"jump back, layout, report", @"back works the same way");
    check(p.current == 0, @"and arrives");
    check(![H pressed:-1 from:panel] && !p.did.count, @"nothing before the first: TikTok gets the press");
    [p pause]; [p.did removeAllObjects];
    check(![H pressed:-1 from:panel] && p.state == 2, @"and a paused page stays paused then");
    check([H pressed:1 from:panel] && p.current == 1 && p.sound, @"a video that had ended or was paused: next still plays");
    second(); [p.did removeAllObjects];
    p.list[2].photoAlbum = @1; p.list[3].awemeType = 101;
    [H pressed:1 from:panel]; second();
    check(p.current == 4, @"photo posts and LIVEs are passed over");
    [p.did removeAllObjects];

    p = page(feedClass, 6); panel->_provider = p;
    p.skipOnce = YES;                    // one of your rules skips what came up
    [H pressed:1 from:panel];
    check(p.row == 2 && p.current == 1, @"a rule scrolls on, and TikTok does not notice with the screen off");
    second();
    check(p.current == 2 && p.sound, @"a second later that is put right");
    second();
    check(!waiting.count, @"and done");

    [H pressed:1 from:panel]; [p pause]; [p.did removeAllObjects];
    second();
    check(!p.did.count && p.state == 2 && !waiting.count, @"paused right after: it is not started again");

    FakePage *opened = page(AWENewAwemeDetailTableViewController.class, 3);
    panel->_provider = opened;
    check(![H pressed:1 from:panel] && !opened.did.count, @"an opened video is left to TikTok with the screen off");
    away = NO;
    check([H pressed:1 from:panel] && opened.current == 1, @"in front it goes on to the next one in that list");
    away = YES;

    // --- and when it does not work --------------------------------------------------------
    p = page(feedClass, 6); panel->_provider = p; p.broken = YES;
    [H pressed:1 from:panel];
    int looks = 0; while (waiting.count && looks < 50) { second(); looks++; }
    check(looks == 8, [NSString stringWithFormat:@"eight looks, a second apart (%d)", looks]);
    check([[did(p) componentsSeparatedByString:@"play"] count] == 3, @"asked to play twice, not eight times: it may only be loading");
    check(![H pressed:1 from:panel] && !p.did.count, @"then the presses are TikTok's again");
    away = NO;
    check([H pressed:1 from:panel], @"with TikTok open they never stopped working");
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    away = YES;
    check([H pressed:1 from:panel], @"once it was open, another try: it may have been the connection");
    while (waiting.count) second();
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(![H pressed:1 from:panel], @"after a second failure, not again");
    away = NO;

    // --- what the lock screen shows ----------------------------------------------------------
    FakeCenter *c = [FakeCenter new];
    c.nextTrackCommand = [FakeCommand new]; c.skipForwardCommand = [FakeCommand new]; c.skipBackwardCommand = [FakeCommand new];
    c.nextTrackCommand.enabled = c.skipForwardCommand.enabled = c.skipBackwardCommand.enabled = YES;
    H.center = ^id { return c; };
    [H dressLockScreen:panel];
    check(c.skipForwardCommand.enabled, @"nothing is touched before TikTok set it up");
    panel.isCommandCenterSetup = YES;
    [H dressLockScreen:panel];
    check(!c.skipForwardCommand.enabled && !c.skipBackwardCommand.enabled && c.nextTrackCommand.enabled, @"arrows instead of ten seconds");
    [ud setBool:NO forKey:@"sov_player_squeeze"];
    [H dressLockScreen:panel];
    check(c.skipForwardCommand.enabled && c.skipBackwardCommand.enabled, @"off, and TikTok's buttons are back");
    [ud setBool:YES forKey:@"sov_player_squeeze"];
    c.nextTrackCommand.enabled = c.skipForwardCommand.enabled = c.skipBackwardCommand.enabled = NO;
    [ud setBool:NO forKey:@"sov_player_squeeze"];
    [H dressLockScreen:panel];
    check(!c.skipForwardCommand.enabled, @"what TikTok cleared stays cleared");
    [ud setBool:YES forKey:@"sov_player_squeeze"];

    // --- play and pause, for the voice ----------------------------------------------------------
    p = page(feedClass, 3);
    FakePlayer *player = [FakePlayer new];
    player.isPlaying = YES; player.duration = 30; player.model = p.list[0];
    [[SovereignPlayer shared] playerDidShow:(id)player];
    check([H play:NO on:p] && !player.isPlaying && p.state == 0, @"pause pauses the video, not the page");
    check([H play:YES on:p] && player.isPlaying, @"play plays it");
    [p pause]; [p.did removeAllObjects]; player.isPlaying = NO;
    check([H play:YES on:p], @"after a pause from the lock screen");
    same(did(p), @"play", @"the page is started, or the next swipe would be silent");
    held = YES; check(![H play:YES on:p] && [H play:NO on:p], @"nothing plays under the end of a session"); held = NO;
    clear = NO; check(![H play:NO on:p], @"and nothing happens to a page you cannot see"); clear = YES;

    // --- headphones that say pause while you look -----------------------------------------------
    p = page(feedClass, 6); panel->_provider = p; away = NO;
    player.isPlaying = YES; player.model = p.list[0]; [[SovereignPlayer shared] playerDidShow:(id)player]; p.sound = YES;
    check([H wants:0 from:panel] && !player.isPlaying && p.state == 0, @"it is the video that pauses, not the page");
    [p.tableViewService scrollToNextVideo];
    check(p.isPlaying && p.current == 1, @"and the next swipe plays");
    player.isPlaying = NO; p.sound = NO; check([H wants:-1 from:panel] && player.isPlaying, @"the button that is both starts it again");
    away = YES; check(![H wants:0 from:panel], @"with the screen off it is TikTok's, which keeps its lock screen right"); away = NO;

    SovHomeRow *row = [SovHomeCatalog rowForKey:@"sov_player_squeeze"];
    check([row[@"needs"] isEqual:@"sov_bg_audio"] && [SovHomeCatalog isOn:@"sov_player_squeeze"], @"the row is there, on, and says what it needs");
    printf(failed ? "\n%d failed\n" : "\nall ok\n", failed);
    return failed != 0;
} }
