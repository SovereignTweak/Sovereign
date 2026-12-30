#import "SovereignAdvance.h"
#import "SovereignCore.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignMeet.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"
#import <objc/message.h>

static const NSTimeInterval kStill = 60;     // a photo post or a LIVE, untouched
static const NSTimeInterval kLook = 5;

@implementation SovereignAdvance {
    __weak UIViewController *_page;
    NSTimer *_timer;
    NSString *_playing, *_resting;           // what each count is about
    NSInteger _ended;
    NSTimeInterval _since;
}

static BOOL sovFree(UIViewController *page);

+ (instancetype)shared {
    static SovereignAdvance *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
        _free = ^(UIViewController *page) { return sovFree(page); };
    }
    return self;
}
+ (NSInteger)plays { return [SovereignListen playsOnce] ? 1 : [[NSUserDefaults standardUserDefaults] integerForKey:@"sov_moveOn"]; }

#pragma mark - Decisions

- (BOOL)played:(NSString *)item atMost:(NSInteger)plays {
    if (!item.length || plays <= 0) return NO;
    if (![item isEqualToString:_playing]) { _playing = [item copy]; _ended = 0; }
    if (++_ended < plays) return NO;
    _ended = 0;                               // if the feed cannot move, wait for as many again
    return YES;
}
- (BOOL)stillOn:(NSString *)item {
    NSTimeInterval now = self.clock();
    if (!item.length || ![item isEqualToString:_resting]) { _resting = [item copy]; _since = now; return NO; }
    if (now - _since < kStill) return NO;
    _since = now;
    return YES;
}
- (void)touched {
    _touches++;
    _touchedAt = NSProcessInfo.processInfo.systemUptime;
    _ended = 0;
    _since = self.clock();
    void (^tell)(void) = self.onTouch;        // it may take itself away
    if (tell) tell();
}

#pragma mark - The feed

// Only when the feed is what you are looking at and nothing on it wants to stay.
static BOOL sovFree(UIViewController *page) {
    UIWindow *w = page.viewIfLoaded.window;
    if (!w || ![page respondsToSelector:NSSelectorFromString(@"scrollToNextVideo")]) return NO;
    UIApplication *app = UIApplication.sharedApplication;
    if (app && app.applicationState != UIApplicationStateActive) return NO;
    if (UIAccessibilityIsVoiceOverRunning() && ![SovereignListen on]) return NO;
    if (!CGRectContainsPoint([page.view convertRect:page.view.bounds toView:w], CGPointMake(CGRectGetMidX(w.bounds), CGRectGetMidY(w.bounds)))) return NO;
    if (page.presentedViewController || w.rootViewController.presentedViewController) return NO;
    SEL comments = NSSelectorFromString(@"isCommentPanelShowing");    // B16@0:8
    if ([page respondsToSelector:comments] && ((BOOL (*)(id, SEL))objc_msgSend)(page, comments)) return NO;
    return ![[SovereignSession shared] isHolding:page] && ![SovereignPlayer shared].looping;
}
- (void)p_next:(UIViewController *)page {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.free(page)) ((void (*)(id, SEL))objc_msgSend)(page, NSSelectorFromString(@"scrollToNextVideo"));
    });
}

- (void)looped:(UIViewController *)page {
    if (![page isKindOfClass:NSClassFromString(@"AWENewFeedTableViewController")]) return;
    NSString *item = sovString(sovValue(page, @"currentAweme"), @"itemID");
    BOOL one = [SovereignManager on:@"sov_nextByItself"];
    if (![self played:item atMost:one ? 1 : [SovereignAdvance plays]]) return;
    [self p_next:page];
    if (!one && ![SovereignListen on] && self.free(page)) [[SovereignMeet shared] looped];
}

- (void)onPage:(UIViewController *)page {
    _page = page;
    if (!_timer && [SovereignAdvance plays] > 0) {
        _timer = [NSTimer timerWithTimeInterval:kLook target:self selector:@selector(p_look) userInfo:nil repeats:YES];
        _timer.tolerance = 1;
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSDefaultRunLoopMode];
    }
}

// Photo posts and LIVEs have no end to wait for, and a LIVE does not even say that
// it is on screen, so look now and then.
- (void)p_look {
    UIViewController *page = _page;
    if (!page || [SovereignAdvance plays] <= 0) {
        [_timer invalidate];
        _timer = nil;
        return;
    }
    id model = self.free(page) ? sovValue(page, @"currentAweme") : nil;
    BOOL endless = model && (sovIsLive(model) || sovValue(model, @"photoAlbum"));
    BOOL listening = endless && [SovereignListen playsOnce] && [SovereignListen reasonToSkip:model];   // no need to wait
    if ([self stillOn:endless ? sovString(model, @"itemID") : nil] || listening) [self p_next:page];
}
@end
