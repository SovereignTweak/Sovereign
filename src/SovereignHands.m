#import "SovereignHands.h"
#import "SovereignAdvance.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

// What TikTok does with a press (48.3.0, read in the binary):
//   -[TTKAudioPanelService setupCommandWithEnableCommand:] gives all eight commands of
//   MPRemoteCommandCenter a target, for a video in a feed (0xff), when it starts to play. It
//   needs backgroundAudioMode above 0 and isEnabledForLongPressPanel, which is what
//   sov_bg_audio answers. Next and previous end in -handleSkipForward and -handleSkipBackward,
//   ten seconds each, except in a collection, which has a list to go through.
//   Its _provider is the page: every feed and every opened video registers when it appears.
//
// With the phone locked the page can still scroll, but only half of it happens:
//   -[TTKFeedTableViewService scrollToNextBackgroundVideo] moves the table without animation.
//   iOS reports the end of an animation, not of a jump, and that report is where TikTok makes
//   the next video the current one and plays it (_onScrollDidEnd). TikTok has a method that
//   makes the same report by hand, for turning the phone: legacy_triggerScrollViewDidEndMannually.
//   Whether iOS lets the next video start with the screen off is for the phone to say, so it
//   is checked each time. After a failure the presses go to TikTok until it is opened again,
//   and after a second one until the next start.

static NSString *const kSqueeze = @"sov_player_squeeze";
static const NSInteger kLooks = 8;              // one second apart
static const NSInteger kHops = 6;               // photo posts and LIVEs in a row that are passed over

static id sovAsk(id obj, NSString *name) {
    SEL s = NSSelectorFromString(name);
    return [obj respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(obj, s) : nil;
}
static BOOL sovDo(id obj, NSString *name) {     // for void and for BOOL methods without arguments
    SEL s = NSSelectorFromString(name);
    if (![obj respondsToSelector:s]) return NO;
    char type[8] = {0};
    Method m = class_getInstanceMethod(object_getClass(obj), s);
    if (m) method_getReturnType(m, type, sizeof type);
    if (type[0] == 'v') { ((void (*)(id, SEL))objc_msgSend)(obj, s); return YES; }
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, s);
}

@protocol SovCommand <NSObject>                 // MPRemoteCommand
@property (nonatomic, getter=isEnabled) BOOL enabled;
@end

@interface SovereignHands ()
@property (nonatomic) NSUInteger turn;          // which move the checks belong to
@property (nonatomic) NSInteger failed;         // how often nothing played with the screen off
@property (nonatomic) BOOL blocked;             // so it is left alone for now
@property (nonatomic) NSInteger ended;          // the row TikTok was last told about
@property (nonatomic) UIBackgroundTaskIdentifier task;
@property (nonatomic, copy) NSString *rested;   // where the last swipe ended
@property (nonatomic) NSInteger restedRow;
@end

static BOOL sovClear(UIViewController *page);

@implementation SovereignHands

+ (instancetype)shared {
    static SovereignHands *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        _task = UIBackgroundTaskInvalid;
        _away = ^BOOL { UIApplication *app = UIApplication.sharedApplication; return app && app.applicationState == UIApplicationStateBackground; };
        _clear = ^BOOL(UIViewController *page) { return sovClear(page); };
        _later = ^(NSTimeInterval s, dispatch_block_t go) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), go); };
        _center = ^id { return sovAsk(NSClassFromString(@"MPRemoteCommandCenter"), @"sharedCommandCenter"); };
    }
    return self;
}
+ (BOOL)on { return [SovereignManager on:kSqueeze]; }
+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kSqueeze: @YES}];
    [NSNotificationCenter.defaultCenter addObserver:[self shared] selector:@selector(p_opened) name:UIApplicationDidBecomeActiveNotification object:nil];
    [SovereignRegistry addSection:@"Playback with headphones" rows:@[
        @{@"key": kSqueeze, @"title": @"Change videos with my headphones", @"needs": @"sov_bg_audio", @"keep": @YES, @"was": @"airpods squeeze lock screen skip previous",
          @"detail": @"Squeeze your AirPods twice for the next video, or three times to go back. The arrows on your lock screen do the same."},
    ]];
}

- (void)p_opened { if (self.failed < 2) self.blocked = NO; }

#pragma mark - Which page

// Like the rest of Sovereign, it leaves a page alone that you cannot see. But this was asked
// for, so it also moves with VoiceOver on and while part of a video repeats.
static BOOL sovClear(UIViewController *page) {
    UIWindow *w = page.viewIfLoaded.window;
    if (!w || page.presentedViewController || w.rootViewController.presentedViewController) return NO;
    if (!CGRectContainsPoint([page.view convertRect:page.view.bounds toView:w], CGPointMake(CGRectGetMidX(w.bounds), CGRectGetMidY(w.bounds)))) return NO;
    if (sovDo(page, @"isCommentPanelShowing")) return NO;              // B16@0:8, feeds only
    // An opened video cannot say so: look at what lies over the lower half of the screen.
    Class comments = NSClassFromString(@"TTKCommentPanelViewController");
    for (UIResponder *r = comments ? [w hitTest:CGPointMake(CGRectGetMidX(w.bounds), w.bounds.size.height * 0.75) withEvent:nil] : nil; r; r = r.nextResponder) {
        if ([r isKindOfClass:comments]) return NO;
    }
    return YES;
}
- (BOOL)inFront:(UIViewController *)page { return page && self.clear(page); }

// The page that plays, from TTKAudioPanelService. Search results and collections have players
// of their own, with their own idea of what comes next.
static UIViewController *sovPage(id service) {
    Ivar v = service ? class_getInstanceVariable(object_getClass(service), "_provider") : NULL;
    id page = v ? object_getIvar(service, v) : nil;
    for (NSString *name in @[@"AWENewFeedTableViewController", @"AWENewAwemeDetailTableViewController"]) {
        Class c = NSClassFromString(name);
        if (c && [page isKindOfClass:c]) return page;
    }
    return nil;
}

- (BOOL)pressed:(NSInteger)step from:(id)service {
    if (![SovereignHands on] || sovDo(service, @"isDetailSessionEnabled")) return NO;
    UIViewController *page = sovPage(service);
    AVAudioSession *s = AVAudioSession.sharedInstance;
    [SovereignInspector logOnce:[NSString stringWithFormat:@"hands: pressed. page %@, session %@ %lu", page.class, s.category, (unsigned long)s.categoryOptions]];
    return page && [self move:step on:page];
}

// With both on, the lock screen draws the ten second buttons. TikTok gave those a target as
// well, so switching them back on is all it takes to undo this.
- (void)dressLockScreen:(id)service {
    id center = self.center();
    id<SovCommand> next = sovAsk(center, @"nextTrackCommand"), forward = sovAsk(center, @"skipForwardCommand"), back = sovAsk(center, @"skipBackwardCommand");
    if (!next.enabled || !sovDo(service, @"isCommandCenterSetup") || sovDo(service, @"isDetailSessionEnabled")) return;
    BOOL ours = [SovereignHands on] && sovPage(service);
    if (forward.enabled == ours) forward.enabled = !ours;
    if (back.enabled == ours) back.enabled = !ours;
}

#pragma mark - Moving

// TTKFeedTableViewService and TTKFeedDetailTableViewService:
//   -scrollToNextVideo -scrollToPreviousVideo                        v16@0:8   (void)
//   -scrollToNextBackgroundVideo -scrollToPreviousBackgroundVideo    B16@0:8   NO at either end
//   -legacy_triggerScrollViewDidEndMannually                         v16@0:8
//   -tableView                                                       @16@0:8
// TTKFeedPlayControlService: -isActive B16@0:8, playState == 0      -setPlayState: v24@0:8q16
//   (the one of an opened video asks other things in -isActive, the state of the app among
//   them, and needs no waking. For the same reason it stays put with the screen off)
// The pages: -currentItem @16@0:8 (TTKAudioPanelItem: model), -isPlaying B16@0:8, -play -pause v16@0:8
- (BOOL)move:(NSInteger)step on:(UIViewController *)page {
    BOOL away = self.away();
    if (!page || (away ? self.blocked || !sovIsFeed(page) : ![self inFront:page]) || [[SovereignSession shared] isHolding:page]) return NO;
    id table = sovValue(page, @"tableViewService");
    NSString *go = [NSString stringWithFormat:@"scrollTo%@%@Video", step > 0 ? @"Next" : @"Previous", away ? @"Background" : @""];
    if (![table respondsToSelector:NSSelectorFromString(go)]) return NO;

    // After a pause from the lock screen the page counts as stopped, and the next video would
    // come up silent. A swipe starts it again; so does this.
    BOOL woke = !sovActive(page);
    if (woke) sovSetState(page, 0);
    NSString *before = sovString(sovModel(page), @"itemID");
    if (!sovDo(table, go)) {
        if (woke) sovSetState(page, 2);
        return NO;
    }
    [[SovereignAdvance shared] touched];         // somebody is there
    self.turn++;
    if (!away) {
        if (woke) [self p_look:1 turn:self.turn page:page before:before away:NO];
        return YES;
    }
    [self p_beginTask];
    [self p_tell:table];
    for (NSInteger i = 0; i < kHops && sovSilent(sovModel(page)) && sovDo(table, go); i++) [self p_tell:table];
    [self p_look:kLooks turn:self.turn page:page before:before away:YES];
    return YES;
}

static id sovModel(UIViewController *page) { return sovValue(sovAsk(page, @"currentItem"), @"model") ?: sovValue(page, @"currentAweme"); }
// Nothing to hear with the screen off, or nothing TikTok would play then.
static BOOL sovSilent(id model) { return model && (!sovIsVideo(model) || sovIsLive(model) || sovValue(model, @"photoAlbum")); }
static BOOL sovIsFeed(UIViewController *page) { return [page isKindOfClass:NSClassFromString(@"AWENewFeedTableViewController")]; }
static BOOL sovActive(UIViewController *page) {
    id control = sovIsFeed(page) ? sovValue(page, @"playControlService") : nil;
    return ![control respondsToSelector:NSSelectorFromString(@"isActive")] || sovDo(control, @"isActive");
}
static void sovSetState(UIViewController *page, NSInteger state) {
    id control = sovValue(page, @"playControlService");
    SEL s = NSSelectorFromString(@"setPlayState:");
    if ([control respondsToSelector:s]) ((void (*)(id, SEL, NSInteger))objc_msgSend)(control, s, state);
}

static NSInteger sovRow(id table) {
    UITableView *t = sovAsk(table, @"tableView");
    if (![t isKindOfClass:[UITableView class]]) return -1;
    NSIndexPath *p = [t indexPathForRowAtPoint:CGPointMake(CGRectGetMidX(t.bounds), CGRectGetMidY(t.bounds))];
    return p ? p.row : -1;
}
// The jump is over: put the cell in place, then make the report iOS leaves out.
- (void)p_tell:(id)table {
    UITableView *t = sovAsk(table, @"tableView");
    if ([t isKindOfClass:[UITableView class]]) [t layoutIfNeeded];
    self.ended = sovRow(table);
    sovDo(table, @"legacy_triggerScrollViewDidEndMannually");
}

// Did it come up and play? Looks once a second.
- (void)p_look:(NSInteger)looks turn:(NSUInteger)turn page:(UIViewController *)page before:(NSString *)before away:(BOOL)away {
    __weak UIViewController *weakPage = page;
    self.later(1, ^{
        UIViewController *page = weakPage;
        if (turn != self.turn) return;           // a newer press has its own checks
        id table = sovValue(page, @"tableViewService");
        BOOL moved = ![sovString(sovModel(page), @"itemID") ?: @"" isEqualToString:before ?: @""];
        if (!page || self.away() != away || !sovActive(page)) { [self p_endTask]; return; }   // TikTok is opened, or you paused
        if (away && sovRow(table) != self.ended) {
            // One of your rules scrolled on from what came up, and stopped half way as well.
            [self p_tell:table];
        } else if (moved && sovDo(page, @"isPlaying")) {
            if (away) [SovereignInspector logOnce:@"hands: the next video plays with the screen off"];
            [self p_endTask];
            return;
        } else if (moved) {
            if (!away || looks % 4 == 0) sovDo(page, @"play");     // it may only be loading
        } else if (!away) {
            sovSetState(page, 2);                // the end of the list: still paused, as it was
        }
        if (looks > 1) { [self p_look:looks - 1 turn:turn page:page before:before away:away]; return; }
        if (away) {
            self.failed++;
            self.blocked = YES;
            [SovereignInspector log:[NSString stringWithFormat:@"hands: nothing played with the screen off (%@). Presses go to TikTok for now", moved ? @"the next video came up" : @"no video came up"]];
        }
        [self p_endTask];
    });
}

// Between two videos nothing plays, and iOS stops a silent app in the background.
- (void)p_beginTask {
    if (self.task != UIBackgroundTaskInvalid) return;
    self.task = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"Next video" expirationHandler:^{ [self p_endTask]; }];
}
- (void)p_endTask {
    if (self.task == UIBackgroundTaskInvalid) return;
    [UIApplication.sharedApplication endBackgroundTask:self.task];
    self.task = UIBackgroundTaskInvalid;
}

#pragma mark - Playing

- (BOOL)wants:(NSInteger)play from:(id)service {
    UIViewController *page = self.away() ? nil : sovPage(service);
    if (!page || ![self inFront:page]) return NO;
    if (play < 0) play = !sovDo(page, @"isPlaying");
    return [self play:play on:page];
}

// Paused as a page, with the screen locked or by something this did not see, and then somebody
// moved on. The same video again stays paused.
- (void)scrollEnded:(id)table {
    UIViewController *page = [SovereignSession shared].feedInFront;
    if (self.away() || !page || sovValue(page, @"tableViewService") != table) return;
    NSString *item = sovString(sovModel(page), @"itemID");
    NSInteger row = sovRow(table);
    BOOL moved = self.rested && item && (![item isEqual:self.rested] || row != self.restedRow);
    if (sovActive(page)) { self.rested = item; self.restedRow = row; return; }
    if (!moved || [[SovereignSession shared] isHolding:page]) return;
    self.rested = item; self.restedRow = row;
    sovSetState(page, 0);
}

- (BOOL)play:(BOOL)play on:(UIViewController *)page {
    if (![self inFront:page] || (play && [[SovereignSession shared] isHolding:page])) return NO;
    [[SovereignAdvance shared] touched];
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    // A page that was paused from the lock screen has to be started as a page.
    if (player && sovActive(page)) {
        if ([player isPlaying] != play) play ? [player play] : [player pause];
        return YES;
    }
    return sovDo(page, play ? @"play" : @"pause");
}
@end
