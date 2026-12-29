#import <objc/message.h>
#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - Power media (Pillar 4)
//
// REWRITTEN 2026-08-23 against TikTok 45.9.0's real ObjC metadata. The original
// version hung most of this off TTVideoEngine and AWEPlayVideoPlayerController
// as "umbrella owners"; the ABR/SR/HDR getters actually live on the player
// wrappers (TTKMainOwnPlayer / IESOwnPlayerWrapper), and
// AWEPlayVideoPlayerController does not exist in this build at all.
//
// 48.3.0 removed TTVideoEngineOwnPlayer. TTKMainOwnPlayer is now the only player
// that asks: its -prepareToPlaySetPlayer reads both -enableAllResolutionVideoSR
// and -enableHDR10 before every video.
//
// MOVED: sov_persistentMute is implemented in SovereignFeedAlgo.x, inside the
// TTKMediaVideoPlayerController -containerWillDisplay hook that already exists
// there, so the same selector is not hooked twice from two files.
// ============================================================================


#pragma mark - Force max quality / ABR bypass  (sov_forceMaxQuality)
// Disabling ABR stops the engine down-shifting off the top rung on network dips.
//   IESOwnPlayerWrapper +setPlayerABREnabled: / +setPlayerVideoModelABREnabled:
//                                                            v20@0:8B16
%hook IESOwnPlayerWrapper

+ (void)setPlayerABREnabled:(BOOL)enabled {
	BOOL v = [SovereignManager on:@"sov_forceMaxQuality"] ? NO : enabled;
	%orig(v);
}

+ (void)setPlayerVideoModelABREnabled:(BOOL)enabled {
	BOOL v = [SovereignManager on:@"sov_forceMaxQuality"] ? NO : enabled;
	%orig(v);
}

%end


#pragma mark - Always-on super-resolution  (sov_superResolution)
//   TTKMainOwnPlayer / TTVideoEngine -enableAllResolutionVideoSR   B16@0:8
//   AWEPlayerSuperResolutionManager -enableSuperResolution  B16@0:8
%hook TTKMainOwnPlayer

- (BOOL)enableAllResolutionVideoSR {
	if ([SovereignManager on:@"sov_superResolution"]) {
		return YES;
	}
	return %orig;
}

%end

%hook TTVideoEngine

- (BOOL)enableAllResolutionVideoSR {
	if ([SovereignManager on:@"sov_superResolution"]) {
		return YES;
	}
	return %orig;
}

%end

%hook AWEPlayerSuperResolutionManager

- (BOOL)enableSuperResolution {
	if ([SovereignManager on:@"sov_superResolution"]) {
		return YES;
	}
	return %orig;
}

%end


#pragma mark - Force HDR / 10-bit  (sov_forceHDR)
//   TTKMainOwnPlayer -enableHDR10                           B16@0:8
//   VELensOnekeyEnhanceAlgorithm -mDisableHdr               B16@0:8
%hook TTKMainOwnPlayer

- (BOOL)enableHDR10 {
	if ([SovereignManager on:@"sov_forceHDR"]) {
		return YES;
	}
	return %orig;
}

%end

%hook VELensOnekeyEnhanceAlgorithm

- (BOOL)mDisableHdr {
	if ([SovereignManager on:@"sov_forceHDR"]) {
		return NO;
	}
	return %orig;
}

%end


#pragma mark - Keep the speed control visible  (sov_unlockedSpeed)
// Capture/edit side. The speed in the feed is in SovereignPlaying.x.
//   AWESegmentedClipFooterView -setSpeedControlHidden:  v20@0:8B16
%hook AWESegmentedClipFooterView

- (void)setSpeedControlHidden:(BOOL)hidden {
	BOOL v = [SovereignManager on:@"sov_unlockedSpeed"] ? NO : hidden;
	%orig(v);
}

%end


#pragma mark - Original-audio ripping  (sov_ripAudio)
//   AWEMusicModel -allowMusicDownloadByPlayer  B16@0:8
%hook AWEMusicModel

- (BOOL)allowMusicDownloadByPlayer {
	if ([SovereignManager on:@"sov_ripAudio"]) {
		return YES;
	}
	return %orig;
}

%end


#pragma mark - Danmaku (bullet comments) unlock  (sov_danmaku)
//   TikTokLongVideoModuleService +enableDanmakuWithModel:  (class method)
//   MTRDanmakuBaseTrack          -canAddDanmaku:  B24@0:8@16
%hook TikTokLongVideoModuleService

+ (BOOL)enableDanmakuWithModel:(id)model {
	if ([SovereignManager on:@"sov_danmaku"]) {
		return YES;
	}
	return %orig;
}

%end

%hook MTRDanmakuBaseTrack

- (BOOL)canAddDanmaku:(id)danmaku {
	if ([SovereignManager on:@"sov_danmaku"]) {
		return YES;
	}
	return %orig;
}

%end


#pragma mark - Picture in picture  (sov_pip)
%hook TTKPictureInPictureModuleService

- (BOOL)isBanPictureInPictureWithVideo:(id)video {
	if ([SovereignManager on:@"sov_pip"]) {
		return NO;
	}
	return %orig;
}

%end

// Private AVKit selector on a system class; not in the SDK headers, so the
// audit cannot confirm it. Harmless if absent.
%hook AVPlayerViewController

- (void)setAllowsPictureInPictureFromInlineWhenEnteringBackground:(BOOL)allows {
	BOOL v = [SovereignManager on:@"sov_pip"] ? YES : allows;
	%orig(v);
}

%end


#pragma mark - Progress bar on every video  (sov_progressBar)
// The model says "visible" and "draggable" (SovereignPlaying.x), and TikTok still leaves the bar away
// on videos of less than half a minute: that is decided here, by length.
//   AWEPlayInteractionProgressManager -isShowStableProgressSlider  B16@0:8
%hook AWEPlayInteractionProgressManager

- (BOOL)isShowStableProgressSlider {
	BOOL theirs = %orig;
	if (theirs || ![SovereignManager on:@"sov_progressBar"]) return theirs;
	id me = self;
	return !((BOOL (*)(id, SEL))objc_msgSend)(me, @selector(isForceHideProgressSlider));
}

%end


#pragma mark - Always-visible scrubber  (sov_seekAnywhere)
// NOTE: this is a CLASS method returning BOOL, not the instance setter the
// original version assumed.
//   TTKFeedDescMaskABHelper +hideVideoProgressBar:  B24@0:8@16
%hook TTKFeedDescMaskABHelper

+ (BOOL)hideVideoProgressBar:(id)arg {
	if ([SovereignManager on:@"sov_seekAnywhere"]) {
		return NO;
	}
	return %orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"IESOwnPlayerWrapper",
		@"TTKMainOwnPlayer",
		@"TTVideoEngine",
		@"AWEPlayerSuperResolutionManager",
		@"VELensOnekeyEnhanceAlgorithm",
		@"AWESegmentedClipFooterView",
		@"AWEMusicModel",
		@"AWERepoAuthorityModel",
		@"AWESearchModuleService",
		@"TikTokLongVideoModuleService",
		@"MTRDanmakuBaseTrack",
		@"TTKPictureInPictureModuleService",
		@"TTKFeedDescMaskABHelper",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
