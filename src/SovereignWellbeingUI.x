#import <objc/runtime.h>
#import <objc/message.h>
// Sovereign — Pillar 5: Wellbeing & Declutter (UI surface).
// Turns TikTok's own teen-mode / declutter machinery against the app, for the user.
// Grayscale / session-timer / scroll-friction engine lives in SovereignWellbeing.m —
// NOT duplicated here. This file is the UI-hiding + wellbeing-flag surface only.
//
// Conventions: every feature gated by [SovereignManager on:@"sov_<camelKey>"],
// all DEFAULT OFF (keys are unregistered → boolForKey returns NO). View classes use
// the layoutSubviews-hidden idiom; behavioural gates use BOOL/void-noop with %orig
// on the default path (a wrong owner simply fails to install → inert & harmless).

#import "TikTok.h"
#import "SovereignManager.h"
#import "SovereignCore.h"

#pragma mark - True Immersive (always-on Clear Mode)

// Force the landscape clear-mode auto-enter gate on. (confirmed impl:
// -[TTKFeedInteractionLandScapeClearModeManager autoEnterClearMode])
%hook TTKFeedInteractionLandScapeClearModeManager
- (BOOL)autoEnterClearMode {
    if ([SovereignManager on:@"sov_clearMode"]) return YES;
    return %orig;
}
%end

// REMOVED for 48.3.0 - sov_forceBreakReminder. TTKSessionDurationReminderManager is
// gone and break reminders moved into a Swift module with no Objective-C surface
// (PNSDigitalWellbeingSDKCore). The other half, the mission model's
// showScreenTimeLimitMissionReminder, sets a flag that no code found reads.
// Sovereign's own time limit and checkpoints do not depend on either.

#pragma mark - Kill red dots / badges

// Hide every badge view (tab-bar red dots, avatar badges, notification counts).
// FIXED 2026-08-23: there is no AWEBadgeView in 45.9.0. The notice badge and
// red dot are Swift classes in TikTokNoticeImpl; Logos hooks them by their
// mangled runtime names. Both are UIView subclasses.
%hook _TtC16TikTokNoticeImpl9BadgeView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killRedDots"]) ((UIView *)self).hidden = YES;
}
%end

%hook _TtC16TikTokNoticeImpl10RedDotView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killRedDots"]) ((UIView *)self).hidden = YES;
}
%end

// The badges on the tab bar and the top tabs are drawn by TUX, not by the two
// classes above. Each tab decides for itself; this is where it says yes.
//   TTKTabBarInboxItem    -p_tryShowBadge:               v24@0:8q16
//   TTKTabBarFriendsItem  -p_tryShowBadge:totalInfo:     v32@0:8q16@24
//   TTKTabBarMallItem     -p_tryShowBadgeWithType:data:  v32@0:8Q16@24
//   TikTokFeedTabItemFriendsControl  -showRedDot  v16@0:8   -showRedDotWithCount:  v24@0:8q16
// The Inbox badge on the phone still came up with only the hooks below: the number is
// set again from the unread count. Every way of showing it ends at the button.
//   TTKTabBarButton  -setShowsUnreadDot:withCount:                                    v28@0:8B16@20
//                    -setShowsUnreadDot:withCount:appearAnimationBlock:               v36@0:8B16@20@?28
//                    -setShowsUnreadDot:withCount:maxShowCount:                       v36@0:8B16@20@28
//                    -setShowsUnreadDot:withCount:maxShowCount:appearAnimationBlock:  v44@0:8B16@20@28@?36
static BOOL sovDot(BOOL show) { return show && ![SovereignManager on:@"sov_killRedDots"]; }

%hook TTKTabBarButton
- (void)setShowsUnreadDot:(BOOL)show withCount:(id)count {
    BOOL v = sovDot(show);
    %orig(v, count);
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(id)count appearAnimationBlock:(id)block {
    BOOL v = sovDot(show);
    %orig(v, count, block);
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(id)count maxShowCount:(id)most {
    BOOL v = sovDot(show);
    %orig(v, count, most);
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(id)count maxShowCount:(id)most appearAnimationBlock:(id)block {
    BOOL v = sovDot(show);
    %orig(v, count, most, block);
}
%end

// A dot that was there before the switch was turned on stays until its number changes. So
// every button is told once more, the moment the switch goes on.
@interface SovDotSweep : NSObject @end
@implementation SovDotSweep
+ (void)observeValueForKeyPath:(NSString *)key ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![SovereignManager on:@"sov_killRedDots"]) return;
        Class button = NSClassFromString(@"TTKTabBarButton");
        SEL show = NSSelectorFromString(@"setShowsUnreadDot:withCount:");
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)s).windows) {
            NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:w];
            for (NSUInteger i = 0; i < queue.count && i < 6000; i++) {
                if ([queue[i] isKindOfClass:button] && [queue[i] respondsToSelector:show]) ((void (*)(id, SEL, BOOL, int))objc_msgSend)(queue[i], show, NO, 0);
                else [queue addObjectsFromArray:queue[i].subviews];
            }
        }
    });
}
@end

%hook TTKTabBarInboxItem
- (void)p_tryShowBadge:(NSInteger)type {
    if ([SovereignManager on:@"sov_killRedDots"]) return;
    %orig;
}
%end

%hook TTKTabBarFriendsItem
- (void)p_tryShowBadge:(NSInteger)type totalInfo:(id)info {
    if ([SovereignManager on:@"sov_killRedDots"]) return;
    %orig;
}
%end

%hook TTKTabBarMallItem
- (void)p_tryShowBadgeWithType:(NSUInteger)type data:(id)data {
    if ([SovereignManager on:@"sov_killRedDots"]) return;
    %orig;
}
%end

%hook TikTokFeedTabItemFriendsControl
- (void)showRedDot {
    if ([SovereignManager on:@"sov_killRedDots"]) return;
    %orig;
}
- (void)showRedDotWithCount:(NSInteger)count {
    if ([SovereignManager on:@"sov_killRedDots"]) return;
    %orig;
}
%end

#pragma mark - Kill coach-mark bubbles / tooltips

%hook AWEBubbleView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killBubbles"]) ((UIView *)self).hidden = YES;
}
%end

#pragma mark - Kill guides / onboarding / swipe-up nags

// AWEBaseGuideView is the base class the concrete guide/onboarding views subclass.
%hook AWEBaseGuideView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killGuides"]) ((UIView *)self).hidden = YES;
}
%end

#pragma mark - Hide LIVE / Shop / Friends tabs
// LIVE-tab entrance (AWELiveFeedEntranceView) is hooked in SovereignScreen.x.

// Friends tab (home-tab gate). Owner best-effort: tab-bar biz service.
// FIXED 2026-08-23: the gate is on AWEFeedModuleService, not TTKTabBarBizService.
%hook AWEFeedModuleService
- (BOOL)canShowFriendsTabInHomeTab {
    if ([SovereignManager on:@"sov_hideFriendsTab"]) return NO;
    return %orig;
}
%end

// REMOVED 2026-08-23 - sov_hideShopTab was a duplicate of sov_killShopTab and
// named a selector TTKECTabBarRefresher does not have. The working shop-tab kill
// is in SovereignAdsX.x (AWETTUserShopTab -shouldShowShopTab +
// TTKECTabBarRefresher -shopTabIsShowing), under "Kill Shop tab".

#pragma mark - Declutter tab bar / hide "+" create

%hook AWETabBarPlusButton
- (void)layoutSubviews {
    %orig;
    static char ours;                                 // hidden by us, so it can come back
    if ([SovereignManager on:@"sov_hidePlusButton"]) {
        ((UIView *)self).hidden = YES;
        objc_setAssociatedObject(self, &ours, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (objc_getAssociatedObject(self, &ours)) {
        ((UIView *)self).hidden = NO;
        objc_setAssociatedObject(self, &ours, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
%end

#pragma mark - Selective sidebar declutter (per-element)
// Each element also hides under True Immersive (sov_clearMode) as a superset.

// FIXED 2026-08-23: the sidebar items are ELEMENTS (TTKCViewComponent
// subclasses), not views, so the "...ElementView" classes never existed and
// -layoutSubviews was the wrong lever. Each element owns a -view (@16@0:8) that
// is ready by -componentViewDidLoad (v16@0:8), so hide that.
// When the button is built, when it is reused, and when its video comes up: TikTok
// prepares the next video in advance, so a switch changed meanwhile needs the last.
//   -componentViewDidLoad  v16@0:8     -updateWithModel:  v24@0:8@16
//   -containerWillDisplay  v16@0:8
static void sovHideElementView(id element, NSString *key) {
    sovHideElement(element, [SovereignManager on:key] || [SovereignManager on:@"sov_clearMode"]);
}

%hook AWEPlayInteractionShareElement
- (void)componentViewDidLoad {
    %orig;
    sovHideElementView(self, @"sov_hideShareElement");
}
- (void)updateWithModel:(id)model {
    %orig;
    sovHideElementView(self, @"sov_hideShareElement");
}
- (void)containerWillDisplay {
    %orig;
    sovHideElementView(self, @"sov_hideShareElement");
}
%end

%hook AWEPlayInteractionMusicElement
- (void)componentViewDidLoad {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
- (void)updateWithModel:(id)model {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
- (void)containerWillDisplay {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
%end

%hook AWEPlayInteractionMusicInfoElement
- (void)componentViewDidLoad {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
- (void)updateWithModel:(id)model {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
- (void)containerWillDisplay {
    %orig;
    sovHideElementView(self, @"sov_hideMusicElement");
}
%end

%hook AWEPlayInteractionCommentElement
- (void)componentViewDidLoad {
    %orig;
    sovHideElementView(self, @"sov_hideCommentElement");
}
- (void)updateWithModel:(id)model {
    %orig;
    sovHideElementView(self, @"sov_hideCommentElement");
}
- (void)containerWillDisplay {
    %orig;
    sovHideElementView(self, @"sov_hideCommentElement");
}
%end

// MOVED 2026-08-23 - sov_pauseOnLaunch. AWEPlayVideoPlayerController does not
// exist in 45.9.0; the player is TTKMediaVideoPlayerController, whose -play is
// already hooked in SovereignFeedAlgo.x. Both pause behaviours live there so the
// same selector is not hooked from two files.


// REMOVED 2026-08-23 - sov_chokeRefill. enableFeedAutoLoadMore belongs to a
// friends-feed config in this build and setMaxPreloadCount: has no owner at all.
// "Refresh lock" in the Feed section is the working version of this idea
// (AWENewFeedTableViewController -canRefresh).


#pragma mark - Wildcard: kill the streak / nudge pressure

// Suppress the streak badge scenes (notice / floating widget / animation views).
%hook AWEIMStreaksNoticeView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killNudge"]) ((UIView *)self).hidden = YES;
}
%end

%hook AWEIMStreakFloatingWidgetView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killNudge"]) ((UIView *)self).hidden = YES;
}
%end

%hook AWEIMStreakAnimationView
- (void)layoutSubviews {
    %orig;
    if ([SovereignManager on:@"sov_killNudge"]) ((UIView *)self).hidden = YES;
}
%end

#pragma mark - ctor

%ctor {
    %init;
    // Warn (log only) about any hooked class that isn't present in this TikTok build,
    // so a silently-inert hook is visible during debugging.
    [NSUserDefaults.standardUserDefaults addObserver:(id)[SovDotSweep class] forKeyPath:@"sov_killRedDots" options:0 context:NULL];
    NSArray<NSString *> *hooked = @[
        @"TTKFeedInteractionLandScapeClearModeManager",
        @"_TtC16TikTokNoticeImpl9BadgeView",
        @"AWEBubbleView",
        @"AWEBaseGuideView",
        @"AWEFeedModuleService",
        @"AWEPlayInteractionShareElement",
        @"AWEPlayInteractionMusicElement",
        @"AWEPlayInteractionMusicInfoElement",
        @"AWETabBarPlusButton",
        @"AWEPlayInteractionCommentElement",
        @"AWEIMStreaksNoticeView",
        @"AWEIMStreakFloatingWidgetView",
        @"AWEIMStreakAnimationView",
    ];
    for (NSString *name in hooked) {
        if (!NSClassFromString(name))
            NSLog(@"[Sovereign][WellbeingUI] MISSING class (hook inert): %@", name);
    }
}
