#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign · Pillar 4 — Stealth & Presence  (TikTok 45.9.0)
//
// Read, watch, and browse without broadcasting anything. Every selector hooked
// here was grep-verified present in the 45.9.0 binary (mc.txt). Owning classes
// are CONFIRMED where mc.txt symbolized a `-[Class selector]` line or the
// roadmap cited them; the rest are BEST-GUESS from naming/ivar context and are
// tagged [guess]. A wrong class or a getter that the class doesn't actually own
// simply fails to install (Logos no-op) — never a crash — and the %ctor at the
// bottom NSLogs which hooked classes are missing on-device so a FLEX pass can
// confirm the survivors.
//
// All toggles DEFAULT OFF (SovereignManager +on: is boolForKey:, NO when unset;
// registerDefaults is intentionally untouched).
//
// Asymmetric Ghost is the DEFAULT here: Appear Offline nulls only your OUTBOUND
// activity-status report — `isActivityStatusShownWithUserID:` is left un-hooked,
// so you still see everyone else's status while broadcasting none (one-way mirror).
// ============================================================================


#pragma mark - Ghost Read  (sov_ghostRead)  [confirmed owner]
// TIMMessageMarkAsReadOperator confirmed via -[...] line in mc.txt.
// Force the sendToServer flag to NO: the unread badge still clears locally, but
// the read-receipt never leaves the device.
%hook TIMMessageMarkAsReadOperator
- (void)clientMarkConversationAsRead:(id)conversation sendToServer:(BOOL)sendToServer {
    %orig(conversation, [SovereignManager on:@"sov_ghostRead"] ? NO : sendToServer);
}
%end


#pragma mark - Silent Typing  (sov_silentTyping)  [guess owner]
// enableReportTypingIndicator + sendTypingIndicatorSignalFeatureModel (0-arg)
// confirmed selectors; owner inferred as AWEIMTypingIndicatorTracking (exists).
// FIXED 2026-08-23: AWEIMTypingIndicatorTracking does not exist in 45.9.0. The
// report gate is on AWEIMConfigManager, and the per-conversation feature model
// is a GETTER returning an object (@16@0:8), not a void send.
%hook AWEIMConfigManager
- (BOOL)enableReportTypingIndicator {
    return [SovereignManager on:@"sov_silentTyping"] ? NO : %orig;
}
%end

%hook AWEIMBaseSingleConversationFeatureConfig
- (id)sendTypingIndicatorSignalFeatureModel {
    if ([SovereignManager on:@"sov_silentTyping"]) return nil;
    return %orig;
}
%end


#pragma mark - Appear Offline  (sov_appearOffline)  [confirmed owner]
// AWEIMActivityStatusReportManager + its p_report* methods confirmed via -[...]
// lines. Null the outbound report (payload-null, not SDK-kill) and stop the
// polling loop so status is never re-pushed. isActivityStatusShownWithUserID:
// is deliberately NOT hooked (see Asymmetric Ghost note above).
%hook AWEIMActivityStatusReportManager
- (void)p_reportActivityStatusWithParams:(id)params {
    if ([SovereignManager on:@"sov_appearOffline"]) return;
    %orig;
}
- (void)p_reportActivityStatusIfNeededWithParams:(id)params {
    if ([SovereignManager on:@"sov_appearOffline"]) return;
    %orig;
}
// FIXED 2026-08-23: p_startPollingReportActivityStatus / isActivityStatusOn do
// not exist. The real polling entry point and the real gate are these two.
- (void)startRegularReportTimerIfNeeded {
    if ([SovereignManager on:@"sov_appearOffline"]) return;
    %orig;
}
- (BOOL)p_enableReportOnlineStatus {
    return [SovereignManager on:@"sov_appearOffline"] ? NO : %orig;
}
%end


#pragma mark - Invisible Follower/Following Lists  (sov_invisibleLists)  [guess owner]
// enableFollowerListInvisible / hideFollowingFollowerList (0-arg, has-pair
// hasHideFollowingFollowerList confirms it's a property) → force hidden.
// Owner inferred: AWEUserPrivacySettingModel (exists).
// FIXED 2026-08-23: AWEUserPrivacySettingModel carries none of these. The only
// real one is an A/B flag that UNLOCKS TikTok's own "hide my follower list"
// setting; it does not flip the setting for you, so turn it on in TikTok's
// privacy settings afterwards.
// REMOVED: hideFollowingFollowerList and allowFindByContacts have no owner
// anywhere in the binary.
// In 48.3.0 too (B16@0:8). An old dump may say otherwise; see SovereignCreator.x.
%hook TTKABTest
+ (BOOL)enableFollowerListInvisible {
    return [SovereignManager on:@"sov_invisibleLists"] ? YES : %orig;
}
%end


// REMOVED 2026-08-23 - De-Discover Me (sov_deDiscover). shouldShowMafFollowButton
// belongs to an unrelated repost-list cell in this build, and no
// find-by-contacts / discoverability gate exists anywhere in the binary. The
// equivalent controls are real settings inside TikTok: Privacy > Suggest your
// account to others.


#pragma mark - Silence LIVE Push  (sov_silenceLivePush)  [guess owner]
// setDisableLiveNotice: (BOOL-arg → force disable) + isLiveAllFollowedPushEnable
// (→NO). Owner inferred: AWEInAppPushSettingModel (exists).
// FIXED 2026-08-23: the LIVE push gate is on the LIVE push service, not on the
// in-app push settings model. setDisableLiveNotice: removed (its only owner is
// a sub-only-LIVE management view model for creators).
%hook IESLiveMTPushServiceImpl
- (BOOL)isLiveAllFollowedPushEnable {
    return [SovereignManager on:@"sov_silenceLivePush"] ? NO : %orig;
}
%end


%ctor {
    %init;
    // Log any hooked class absent on this build so a FLEX pass can confirm the
    // best-guess owners. Confirmed-owner classes should always be present.
    NSArray<NSString *> *targets = @[
        @"TIMMessageMarkAsReadOperator",        // confirmed  — Ghost Read
        @"AWEIMActivityStatusReportManager",    // confirmed  — Appear Offline
        @"AWEIMConfigManager",         // guess      — Silent Typing
        @"TTKABTest",           // guess      — Invisible Lists / De-Discover
        @"IESLiveMTPushServiceImpl",             // guess      — Silence LIVE Push
    ];
    for (NSString *cls in targets) {
        if (!NSClassFromString(cls)) {
            NSLog(@"[Sovereign][Stealth] hook target class missing on this build: %@ (hook inert)", cls);
        }
    }
}
