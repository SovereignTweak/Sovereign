#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - Creator tools (Pillar 7)
//
// REWRITTEN 2026-08-23 against TikTok 45.9.0's real ObjC metadata. Almost every
// hook in the original version named a config class that does not own the
// selector (ACCRecordConfigServiceImpl, IESMMEffectConfig,
// ACCImageAlbumPreviewModeConfig, ACCVoiceChangerViewModel, ...). Most of these
// flags actually live on the A/B test objects (ACCABTestTiktok, TTKABTest) or on
// the concrete component that reads them.
//
// REMOVED, no owner anywhere in the binary: sov_capture1080p
// (_capturePreviewUpTo1080P, _canGoLive1080p), canRecordWithoutMusic's real
// owner is an unrelated music-detail feed view model, canApplyEffect belongs to
// an icon-crop input model, enableOfflineEffect and enableAudioEffect do not
// exist at all.
// ============================================================================


// --- Force HD upload / publish  (sov_forceHDUpload) -------------------------
//   ACCVideoQualityStateManager +isHighQualityPublishSettingOn  B16@0:8
//                               +enableHighQualityPublish       B16@0:8
//   AWEVideoPublishViewModel / TTKPublishPageContext -enableHDPublish B16@0:8
%hook ACCVideoQualityStateManager

+ (BOOL)isHighQualityPublishSettingOn {
	if ([SovereignManager on:@"sov_forceHDUpload"]) {
		return YES;
	}
	return %orig;
}

+ (BOOL)enableHighQualityPublish {
	if ([SovereignManager on:@"sov_forceHDUpload"]) {
		return YES;
	}
	return %orig;
}

%end

%hook AWEVideoPublishViewModel

- (BOOL)enableHDPublish {
	if ([SovereignManager on:@"sov_forceHDUpload"]) {
		return YES;
	}
	return %orig;
}

%end

%hook TTKPublishPageContext

- (BOOL)enableHDPublish {
	if ([SovereignManager on:@"sov_forceHDUpload"]) {
		return YES;
	}
	return %orig;
}

%end


// --- Skip the pre-publish re-encode  (sov_killRecompression) ----------------
//   TTKStudioPrePublishManager -enableReencodePrePublish     B16@0:8
//   IESMMTranscoderParam       -enableBYTEVC1EncodeInEditor  B16@0:8
%hook TTKStudioPrePublishManager

- (BOOL)enableReencodePrePublish {
	if ([SovereignManager on:@"sov_killRecompression"]) {
		return NO;
	}
	return %orig;
}

%end

%hook IESMMTranscoderParam

- (BOOL)enableBYTEVC1EncodeInEditor {
	if ([SovereignManager on:@"sov_killRecompression"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Duet / Stitch on anything  (sov_unlockDuetStitch) ----------------------
//   AWEAppDarkForestSettingManager +canDuet       B16@0:8
//   AWEMusicModel                  -canBeStitched B16@0:8
%hook AWEAppDarkForestSettingManager

+ (BOOL)canDuet {
	if ([SovereignManager on:@"sov_unlockDuetStitch"]) {
		return YES;
	}
	return %orig;
}

%end

%hook AWEMusicModel

- (BOOL)canBeStitched {
	if ([SovereignManager on:@"sov_unlockDuetStitch"]) {
		return YES;
	}
	return %orig;
}

%end


// --- Longer recording + full-song direct-to-camera  (sov_extendedRecording) -
//   ACCABTestTiktok -enableRecordVideoUpTo10Min        B16@0:8
//                   -enableDirectToCameraAllowFullSong B16@0:8
%hook ACCABTestTiktok

- (BOOL)enableRecordVideoUpTo10Min {
	if ([SovereignManager on:@"sov_extendedRecording"]) {
		return YES;
	}
	return %orig;
}

- (BOOL)enableDirectToCameraAllowFullSong {
	if ([SovereignManager on:@"sov_extendedRecording"]) {
		return YES;
	}
	return %orig;
}

// --- Editor Pro  (sov_editorPro) -------------------------------------------
- (BOOL)enableEditorPro {
	if ([SovereignManager on:@"sov_editorPro"]) {
		return YES;
	}
	return %orig;
}

%end

%hook TTKSelectAlbumAssetsImplBaseViewModel

- (BOOL)enableEditorProButton {
	if ([SovereignManager on:@"sov_editorPro"]) {
		return YES;
	}
	return %orig;
}

%end


// --- Region/allowlist-gated effects  (sov_unlockEffects) --------------------
//   TTKABTest +enableEffectAllowlist  B16@0:8
// The class has 21,929 class methods in 48.3.0. A dump made before re/objcdump.py
// could read lists that long shows none of them, and re/verify.py then calls this
// one missing. It is there.
%hook TTKABTest

+ (BOOL)enableEffectAllowlist {
	if ([SovereignManager on:@"sov_unlockEffects"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Green screen picker everywhere  (sov_greenScreenAnywhere) --------------
//   ACCEffectPickerComponent -enableGreenScreenPicker  B16@0:8
%hook ACCEffectPickerComponent

- (BOOL)enableGreenScreenPicker {
	if ([SovereignManager on:@"sov_greenScreenAnywhere"]) {
		return YES;
	}
	return %orig;
}

%end


// --- Teleprompter  (sov_teleprompter) --------------------------------------
//   AWERecorderViewController -isAITeleprompterEnabledInABTest  B16@0:8
%hook AWERecorderViewController

- (BOOL)isAITeleprompterEnabledInABTest {
	if ([SovereignManager on:@"sov_teleprompter"]) {
		return YES;
	}
	return %orig;
}

%end


// --- Voice effects  (sov_voiceEffects) --------------------------------------
//   ACCAdvanceEditComponentActionHandler -canChooseVoiceEffect  B16@0:8
%hook ACCAdvanceEditComponentActionHandler

- (BOOL)canChooseVoiceEffect {
	if ([SovereignManager on:@"sov_voiceEffects"]) {
		return YES;
	}
	return %orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"ACCVideoQualityStateManager",
		@"AWEVideoPublishViewModel",
		@"TTKPublishPageContext",
		@"TTKStudioPrePublishManager",
		@"IESMMTranscoderParam",
		@"AWEAppDarkForestSettingManager",
		@"AWEMusicModel",
		@"ACCABTestTiktok",
		@"TTKSelectAlbumAssetsImplBaseViewModel",
		@"TTKABTest",
		@"ACCEffectPickerComponent",
		@"AWERecorderViewController",
		@"ACCAdvanceEditComponentActionHandler",
		@"TTKAIGCFingerprintTools",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
