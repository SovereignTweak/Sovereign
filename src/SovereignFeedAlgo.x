#import "TikTok.h"
#import "SovereignManager.h"
#import "SovereignListen.h"
#import <objc/runtime.h>
#import <objc/message.h>

// ============================================================================
// Sovereign - Feed sovereignty & algorithm control (Pillar 2)
//
// REWRITTEN 2026-08-23 against TikTok 45.9.0's real ObjC metadata. The original
// version named four classes that do not exist in this build
// (TTKFeedAutoPlayService, AWEPlayVideoPlayerController, TTKFeedDataController,
// plus selectors invented on AWEFeedRootViewController), so almost none of it
// bound. Every hook below is verified, with the binary's type encodings quoted.
//
// REMOVED, no gate exists anywhere in the binary:
//   sov_followingFirst    - nothing on the feed root controls which tab it lands
//                           on; the old selectors were invented.
//   sov_libraAutoplayPin  - the only owner is a playlist manager unrelated to
//                           the For You feed.
// ============================================================================


// --- Tap-to-play (no autoplay) ---------------------------------------------
// There is no autoplay gate in this build, so this is done honestly: arm on each
// new cell display, then pause the first automatic play. A tap still plays. The
// pause is deferred a runloop turn so it does not re-enter the player's state
// machine mid-play.
//   TTKMediaVideoPlayerController -play B16@0:8  -containerWillDisplay v16@0:8
static char kSovAutoPauseArmed;
static BOOL sovFirstPlayHandled = NO;

%hook TTKMediaVideoPlayerController

- (void)containerWillDisplay {
	%orig;
	if ([SovereignListen on]) return;   // it has to play, and be heard
	if ([SovereignManager on:@"sov_autoplayOff"]) {
		objc_setAssociatedObject(self, &kSovAutoPauseArmed, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	// sov_persistentMute lives here rather than in SovereignMediaX.x so this
	// selector is only hooked from one file. Muting on display (instead of
	// forcing -setMuted: to YES) leaves the user free to unmute a video.
	if ([SovereignManager on:@"sov_persistentMute"]) {
		SEL muteSel = NSSelectorFromString(@"setMuted:");
		if ([self respondsToSelector:muteSel]) {
			void (*setMuted)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))objc_msgSend;
			setMuted(self, muteSel, YES);
		}
	}
}

- (BOOL)play {
	BOOL result = %orig;
	// sov_pauseOnLaunch is the same mechanism limited to the very first video of
	// the launch; it lives here so -play is only hooked from one file.
	BOOL launchPause = NO;
	if (!sovFirstPlayHandled && [SovereignManager on:@"sov_pauseOnLaunch"]) {
		sovFirstPlayHandled = YES;
		launchPause = YES;
	}
	if (launchPause || [SovereignManager on:@"sov_autoplayOff"]) {
		NSNumber *armed = objc_getAssociatedObject(self, &kSovAutoPauseArmed);
		if (launchPause || [armed boolValue]) {
			objc_setAssociatedObject(self, &kSovAutoPauseArmed, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
			__weak id weakSelf = self;
			dispatch_async(dispatch_get_main_queue(), ^{
				id strongSelf = weakSelf;
				SEL pauseSel = NSSelectorFromString(@"pause");
				if ([strongSelf respondsToSelector:pauseSel]) {
					#pragma clang diagnostic push
					#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
					[strongSelf performSelector:pauseSel];
					#pragma clang diagnostic pop
				}
			});
		}
	}
	return result;
}

%end


// --- Prefetch / preload kill (saves data, kills scroll momentum) ------------
//   AWEFeedPreloadManager
//     -video_preloadVideoWithModels:fromIndex:                        v32@0:8@16q24
//     -offerModelsToStrategyPreloading:withEventType:                 v32@0:8@16Q24
//     -offerModelsToStrategyPreloading:withEventType:isInitialFetch:  v36@0:8@16Q24B32
%hook AWEFeedPreloadManager

- (void)video_preloadVideoWithModels:(id)models fromIndex:(NSInteger)index {
	if ([SovereignManager on:@"sov_prefetchKill"]) {
		return;
	}
	%orig;
}

- (void)offerModelsToStrategyPreloading:(id)models withEventType:(NSUInteger)type {
	if ([SovereignManager on:@"sov_prefetchKill"]) {
		return;
	}
	%orig;
}

- (void)offerModelsToStrategyPreloading:(id)models withEventType:(NSUInteger)type isInitialFetch:(BOOL)initial {
	if ([SovereignManager on:@"sov_prefetchKill"]) {
		return;
	}
	%orig;
}

%end


// --- Location blackout in the feed ------------------------------------------
//   TikTokUserLocationManager
//     -allowRequestLocationPermissionInFeed                  B16@0:8
//     -allowRequestLocationPermissionInFeedInteractionScene  B16@0:8
//     -canShowLocationPermissionInFeed                       B16@0:8
//     -canShowLocationPermissionInFeedInteractionScene       B16@0:8
%hook TikTokUserLocationManager

- (BOOL)allowRequestLocationPermissionInFeed {
	if ([SovereignManager on:@"sov_locationBlackout"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)allowRequestLocationPermissionInFeedInteractionScene {
	if ([SovereignManager on:@"sov_locationBlackout"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)canShowLocationPermissionInFeed {
	if ([SovereignManager on:@"sov_locationBlackout"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)canShowLocationPermissionInFeedInteractionScene {
	if ([SovereignManager on:@"sov_locationBlackout"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Refresh lock (the feed is allowed to end) ------------------------------
//   AWENewFeedTableViewController -canRefresh  B16@0:8
%hook AWENewFeedTableViewController

- (BOOL)canRefresh {
	if ([SovereignManager on:@"sov_refreshLock"]) {
		return NO;
	}
	return %orig;
}

%end


// --- No "people you may know" strangers spliced into the feed ---------------
//   TTKFeedUserRecommendManager
//     -canFetchRecommendedUsersForFYPWithLoadMoreTimes:  B24@0:8q16
//     -canInsertRecommendedUsersInFCPWithLoadMoreTimes:  B24@0:8q16
//     -canInsertRecommendedUsersInFYPAwemeList:loadMoreTimes:pullType:offset:
//                                                        B48@0:8@16q24q32q40
%hook TTKFeedUserRecommendManager

- (BOOL)canFetchRecommendedUsersForFYPWithLoadMoreTimes:(NSInteger)times {
	if ([SovereignManager on:@"sov_noStrangerInjection"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)canInsertRecommendedUsersInFCPWithLoadMoreTimes:(NSInteger)times {
	if ([SovereignManager on:@"sov_noStrangerInjection"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)canInsertRecommendedUsersInFYPAwemeList:(id)list loadMoreTimes:(NSInteger)times pullType:(NSInteger)pullType offset:(NSInteger)offset {
	if ([SovereignManager on:@"sov_noStrangerInjection"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Ghost Mode (stay-time telemetry) ---------------------------------------
// CONFLICTS WITH "Restore watch-history reporting": that fix exists to make
// TikTok record what you watched, and this starves the same reporting. Turning
// both on brings back the repeated-videos loop.
//   TTKFeedInteractionUnifyTrackManager
//     -trackStayTimeIfBackToFeed:              v24@0:8@16
//     -trackAllComponentsStayTimeByQuitMethod: v24@0:8@16
%hook TTKFeedInteractionUnifyTrackManager

- (void)trackStayTimeIfBackToFeed:(id)arg {
	if ([SovereignManager on:@"sov_ghost"]) {
		return;
	}
	%orig;
}

- (void)trackAllComponentsStayTimeByQuitMethod:(id)arg {
	if ([SovereignManager on:@"sov_ghost"]) {
		return;
	}
	%orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"TTKMediaVideoPlayerController",
		@"AWEFeedPreloadManager",
		@"TikTokUserLocationManager",
		@"AWENewFeedTableViewController",
		@"TTKFeedUserRecommendManager",
		@"TTKFeedInteractionUnifyTrackManager",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
