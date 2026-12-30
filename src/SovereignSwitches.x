#import "TikTok.h"
#import "SovereignManager.h"
#import "SovereignGlass.h"

// ============================================================================
// Sovereign - features TikTok finished and left switched off, or on but narrow.
//
// Found on 2026-12-27 in the 12,761 experiment values TikTok's server sent this
// phone, each traced to what it decides. TikTok reads most of them once, when it
// opens, so these switches count from the next start.
// ============================================================================

#pragma mark - One place that every flag goes through

// Swift code reads its flags without going through +[TTKABTest name], so hooking
// those changes nothing there. Both kinds end in the same function, which asks here
// first and uses any answer that is not nil. It ran 9,189 times in the map.
//   AWEABTestManager -getStableValueWithKey:  @24@0:8@16
// Asked from any thread, thousands of times while TikTok opens: one lookup, no more.
static NSDictionary *sovAnswers(void) {
	static NSDictionary *all;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		NSMutableDictionary *d = [NSMutableDictionary dictionary];
		if ([SovereignManager on:@"sov_noTako"]) d[@"tako_entrance_hide_feed"] = d[@"tako_entrance_hide_inbox"] = @YES;
		// The list of side buttons is made from a cached copy that never asks TTKABTest.
		if ([SovereignManager on:@"sov_notInterested"]) d[@"dislike_to_main_area"] = @2;
		// Merged into TikTok's own answer: from 20 s long (60) and watched for 5 s (30).
		if ([SovereignManager on:@"sov_resumeMore"]) d[@"feed_play_progress_continue_config"] = @{@"enable": @YES, @"duration": @20000, @"playback": @5000, @"maxcount": @200};
		// The glass look. What each of these decides is in SovereignGlass.h.
		[d addEntriesFromDictionary:[SovereignGlass answersForBar:[SovereignManager on:@"sov_glassBar"] menus:[SovereignManager on:@"sov_glassMenus"]]];
		all = [d copy];
	});
	return all;
}

%hook AWEABTestManager

- (id)getStableValueWithKey:(id)key {
	id theirs = %orig;
	id ours = [key isKindOfClass:[NSString class]] ? sovAnswers()[key] : nil;
	if (!ours) return theirs;
	if (![ours isKindOfClass:[NSDictionary class]]) return ours;
	// The first time theirs is nil, and TikTok goes on to ask what its server said. That has the list of
	// places a video can continue in, so that one waits for it. Glass is asked only once, and ours is whole.
	if (![theirs isKindOfClass:[NSDictionary class]]) return [SovereignGlass owns:key] ? ours : theirs;
	NSMutableDictionary *both = [theirs mutableCopy];
	[both addEntriesFromDictionary:ours];
	return both;
}

%end


#pragma mark - Playing

// 2: TikTok's whole feature, lock screen controls included, and it remembers the
// choice made in the share sheet. isEnabledForLongPressPanel is that choice.
// -[AWEFeedContainerViewController _appWillResignActive:] asks both, and leaves out
// ads and stories by itself.
//   TTKABTest +backgroundPlayEnable  q16@0:8
//             +dislikeToMainArea     q16@0:8   2: under the comment button
%hook TTKABTest

+ (NSInteger)backgroundPlayEnable {
	if ([SovereignManager on:@"sov_bg_audio"]) return 2;
	return %orig;
}

+ (NSInteger)dislikeToMainArea {
	if ([SovereignManager on:@"sov_notInterested"]) return 2;
	return %orig;
}

%end

//   TTKFeedInteractionUniversalConfig +shouldAddNodeWithNodeType:context:toList:  B40@0:8@16@24@32
// The flag alone is not enough: the server also sends a list of the buttons this page may
// have, and leaves this one out. (Asked on the phone: NO for this one, YES for Share.)
%hook TTKFeedInteractionUniversalConfig

+ (BOOL)shouldAddNodeWithNodeType:(id)type context:(id)context toList:(id)list {
	if ([type isKindOfClass:[NSString class]] && [type isEqualToString:@"right_container_dislike"] && [SovereignManager on:@"sov_notInterested"]) return YES;
	return %orig;
}

%end

//   ABTestCodeGen -dislikeToMainArea  q16@0:8   where the cached copy is not used
%hook ABTestCodeGen

- (NSInteger)dislikeToMainArea {
	if ([SovereignManager on:@"sov_notInterested"]) return 2;
	return %orig;
}

%end

//   AWEBackgroundAudioSettingsManager -isEnabledForLongPressPanel  B16@0:8
%hook AWEBackgroundAudioSettingsManager

- (BOOL)isEnabledForLongPressPanel {
	if ([SovereignManager on:@"sov_bg_audio"]) return YES;
	return %orig;
}

%end

// TikTok stores the video on screen every time you leave, but puts it back only if
// iOS closed the app, and only for three hours. For every other ending it asks here,
// and the answer is always NO. The three hours stay TikTok's: a day of it meant that TikTok
// opened in the morning with the last video of the night.
//   TTKFeedAbnormalRecoveryComponent -canRecoverWhenLastExitReasonIs:       B24@0:8q16
// If that video is what crashes TikTok, SovereignGuard turns this off at the third start.
%hook TTKFeedAbnormalRecoveryComponent

- (BOOL)canRecoverWhenLastExitReasonIs:(NSInteger)reason {
	if ([SovereignManager on:@"sov_comeBack"]) return YES;
	return %orig;
}

%end


#pragma mark - Less in the way

// The AI button above the creator's picture. The feed and the inbox ask the flags
// above; comments, search and the share sheet ask these.
//   TikTokTakoService +shouldShowTakoEntranceWithAwemeModel:referString:playlistPreviousPage:         B40@0:8@16@24@32
//                     +shouldShowCommentTakoEntranceWithAwemeModel:referString:playlistPreviousPage:  B40@0:8@16@24@32
//                     +shouldShowTakoEntranceForGeneralCondition                                      B16@0:8
%hook TikTokTakoService

+ (BOOL)shouldShowTakoEntranceWithAwemeModel:(id)model referString:(id)refer playlistPreviousPage:(id)page {
	if ([SovereignManager on:@"sov_noTako"]) return NO;
	return %orig;
}

+ (BOOL)shouldShowCommentTakoEntranceWithAwemeModel:(id)model referString:(id)refer playlistPreviousPage:(id)page {
	if ([SovereignManager on:@"sov_noTako"]) return NO;
	return %orig;
}

+ (BOOL)shouldShowTakoEntranceForGeneralCondition {
	if ([SovereignManager on:@"sov_noTako"]) return NO;
	return %orig;
}

%end

// "Search: ..." above the comments.
//   AWEAppDarkForestSettingManager +commentSuggestedSearchStyle  q16@0:8
%hook AWEAppDarkForestSettingManager

+ (NSInteger)commentSuggestedSearchStyle {
	if ([SovereignManager on:@"sov_noCommentSearch"]) return 0;
	return %orig;
}

%end

// "Interested in this video?" One gate for all seven kinds. "Is this video
// appropriate for TikTok?" is another survey and stays: it helps moderation.
//   TTKNewUserRetentionSurveyManager -canShowFeedbackLeftButtonElement:  B24@0:8@16
%hook TTKNewUserRetentionSurveyManager

- (BOOL)canShowFeedbackLeftButtonElement:(id)element {
	if ([SovereignManager on:@"sov_noSurveys"]) return NO;
	return %orig;
}

%end

//   AWEOpenPushGuideManager +canShowOpenPushGuideWithTitle:category:  B32@0:8@16@24
%hook AWEOpenPushGuideManager

+ (BOOL)canShowOpenPushGuideWithTitle:(id)title category:(id)category {
	if ([SovereignManager on:@"sov_noPushNag"]) return NO;
	return %orig;
}

%end


#pragma mark - Ads

// A long video can be swapped for an ad halfway. That ad has its own request and
// never passes the feed's list, so the ad filter does not see it.
//   TTKCommerceInteractionMidRollLongVideoManager -requestMidRollAd  v16@0:8
%hook TTKCommerceInteractionMidRollLongVideoManager

- (void)requestMidRollAd {
	if ([SovereignManager killAds]) return;
	%orig;
}

%end


%ctor {
	// Flags can be asked for before the app delegate exists, and an answer is kept.
	[SovereignManager registerDefaults];
	%init;
}
