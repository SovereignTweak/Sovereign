#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - extended ad kill (Pillar 1) + media unlock (Pillar 4)
//
// REWRITTEN 2026-08-23 against TikTok 45.9.0's real ObjC metadata. Three of the
// original class guesses were wrong: the UDP splash gate lives on
// BDASplashManager, comment-ad insertion moved to TTKCommentADComponent, and
// GBLBackgroundPlaybackInterface does not exist at all (background playback is in
// SovereignSwitches.x).
// ============================================================================


// --- Splash / TopView launch ad (the first thing you see on open) -----------
%hook AWEAwesomeSplashManager

- (BOOL)shouldShowAwesomeSplash {
	if ([SovereignManager killAds]) {
		return NO;
	}
	return %orig;
}

%end

//   BDASplashManager -shouldShowSplashAccordingToUDP               B16@0:8
//                    -shouldShowSplashAccordingToUDPAndPreloadData: B24@0:8@16
%hook BDASplashManager

- (BOOL)shouldShowSplashAccordingToUDP {
	if ([SovereignManager killAds]) {
		return NO;
	}
	return %orig;
}

- (BOOL)shouldShowSplashAccordingToUDPAndPreloadData:(id)data {
	if ([SovereignManager killAds]) {
		return NO;
	}
	return %orig;
}

%end


// --- Ads injected into the comment section ----------------------------------
//   TTKCommentADComponent -insertADCommentIfNeeded    B16@0:8  (returns BOOL)
//                         -insertADCommentWhileShowing v16@0:8
%hook TTKCommentADComponent

- (BOOL)insertADCommentIfNeeded {
	if ([SovereignManager killAds]) {
		return NO;
	}
	return %orig;
}

- (void)insertADCommentWhileShowing {
	if ([SovereignManager killAds]) {
		return;
	}
	%orig;
}

%end


// --- Pillar 4: force no-watermark / HD source availability ------------------
%hook AWEAwemeModel

- (BOOL)allowDownloadWithoutWatermark {
	if ([SovereignManager forceHDDownload]) {
		return YES;
	}
	return %orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"AWEAwesomeSplashManager",
		@"BDASplashManager",
		@"TTKCommentADComponent",
		@"TTKMediaVideoPlayerController",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
