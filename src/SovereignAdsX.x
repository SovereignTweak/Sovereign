#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - Ad & commerce annihilation, extended (Pillar 1)
//
// REWRITTEN 2026-08-23. The first version of this file inferred owning classes
// from naming conventions, and the audit showed most of it never bound. Every
// class and selector below is now checked against TikTok 45.9.0's real ObjC
// metadata (re/objcdump.py + re/verify.py), with the binary's own type
// encodings quoted so the signatures match exactly.
//
// Features that turned out to have no real gate anywhere in the binary were
// deleted rather than left inert. See re/HOOK_AUDIT.md for what went and why.
// ============================================================================


// --- Shop tab (bottom tab bar + profile entrance) ---------------------------
//   AWETTUserShopTab      -shouldShowShopTab   B16@0:8   (the server-sent flag)
//   TTKECTabBarRefresher  -shopTabIsShowing    B16@0:8   (the tab-bar refresher)
// The self test on a phone showed Shop still sitting in the top tabs: the two hooks
// below cover a creator's profile and a refresher, not the feed. The feed's tab, top
// or bottom, is built only if these agree, and the first is TikTok's own off switch.
//   TTKECMallUtil  +forceDisableMallEntranceCalledSource:  B24@0:8@16
//                  +isHitTopTabMallExperiment              B16@0:8
//   TikTokECommerceModuleService  -enableTopTabMallEntrance  B16@0:8
%hook TTKECMallUtil

+ (BOOL)forceDisableMallEntranceCalledSource:(id)source {
	if ([SovereignManager on:@"sov_killShopTab"]) {
		return YES;
	}
	return %orig;
}

+ (BOOL)isHitTopTabMallExperiment {
	if ([SovereignManager on:@"sov_killShopTab"]) {
		return NO;
	}
	return %orig;
}

%end

%hook TikTokECommerceModuleService

- (BOOL)enableTopTabMallEntrance {
	if ([SovereignManager on:@"sov_killShopTab"]) {
		return NO;
	}
	return %orig;
}

%end

%hook AWETTUserShopTab

- (BOOL)shouldShowShopTab {
	if ([SovereignManager on:@"sov_killShopTab"]) {
		return NO;
	}
	return %orig;
}

%end

%hook TTKECTabBarRefresher

- (BOOL)shopTabIsShowing {
	if ([SovereignManager on:@"sov_killShopTab"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Playable-ad scroll gate ------------------------------------------------
// TikTok can lock the scroll while a playable ad runs. This unlocks it.
//   TTKFeedCommerceHelper -shouldBlockScrollByPlayableAdWithAweme:  B24@0:8@16
%hook TTKFeedCommerceHelper

- (BOOL)shouldBlockScrollByPlayableAdWithAweme:(id)aweme {
	if ([SovereignManager on:@"sov_skipTopViewAds"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Ad e-commerce payload: report the ad as carrying no products -----------
//   AWEAdEcommerceModel -isEcom B16@0:8  -productCount q16@0:8  -spuList @16@0:8
%hook AWEAdEcommerceModel

- (BOOL)isEcom {
	if ([SovereignManager on:@"sov_killProductAnchors"]) {
		return NO;
	}
	return %orig;
}

- (NSInteger)productCount {
	if ([SovereignManager on:@"sov_killProductAnchors"]) {
		return 0;
	}
	return %orig;
}

- (id)spuList {
	if ([SovereignManager on:@"sov_killProductAnchors"]) {
		return nil;
	}
	return %orig;
}

%end


// --- Search-results ads -----------------------------------------------------
// The AI-summary ad card is a data model; emptying its lists collapses it.
//   TTKSearchAdAISummaryCardModel -awemeList/-sectionList  @16@0:8
//   AWECommerceSettingsModel      -setHotSearchAd:         v24@0:8@16
%hook TTKSearchAdAISummaryCardModel

- (id)awemeList {
	if ([SovereignManager on:@"sov_killSearchAds"]) {
		return @[];
	}
	return %orig;
}

- (id)sectionList {
	if ([SovereignManager on:@"sov_killSearchAds"]) {
		return @[];
	}
	return %orig;
}

%end

%hook AWECommerceSettingsModel

- (void)setHotSearchAd:(id)ad {
	if ([SovereignManager on:@"sov_killSearchAds"]) {
		return;
	}
	%orig;
}

%end


// --- Personalized-ads consent ----------------------------------------------
//   TikTokDataConsentStatus -hasConsentPersonalizedAds / -hasConsentATT  B16@0:8
%hook TikTokDataConsentStatus

- (BOOL)hasConsentPersonalizedAds {
	if ([SovereignManager on:@"sov_noPersonalizedAds"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)hasConsentATT {
	if ([SovereignManager on:@"sov_noPersonalizedAds"]) {
		return NO;
	}
	return %orig;
}

%end


// --- OMSDK viewability telemetry -------------------------------------------
// Nulls the measurement path rather than killing the SDK outright (an SDK that
// never starts is itself a fingerprint).
//   AWEAdUtility +shouldUsingOMSDKWithAdModel:/+shouldUsingOMSDKWithModel: B24@0:8@16
//   TTKMediaVideoPlayerController -shouldDisableOMSDKTrack                 B16@0:8
%hook AWEAdUtility

+ (BOOL)shouldUsingOMSDKWithAdModel:(id)adModel {
	if ([SovereignManager on:@"sov_silenceOMSDK"]) {
		return NO;
	}
	return %orig;
}

+ (BOOL)shouldUsingOMSDKWithModel:(id)model {
	if ([SovereignManager on:@"sov_silenceOMSDK"]) {
		return NO;
	}
	return %orig;
}

%end

%hook TTKMediaVideoPlayerController

- (BOOL)shouldDisableOMSDKTrack {
	if ([SovereignManager on:@"sov_silenceOMSDK"]) {
		return YES;
	}
	return %orig;
}

%end


// --- LIVE shopping bag / cart ----------------------------------------------
//   ECLiveShoppingBagViewModel        -shouldShowShoppingBag        B16@0:8
//   TTKECLiveRoomPopViewManager       -shouldShowShopBagIcon        B16@0:8
//   TTKECommerceProductCardActionsImpl -hideECommerceShoppingBagList v16@0:8
%hook ECLiveShoppingBagViewModel

- (BOOL)shouldShowShoppingBag {
	if ([SovereignManager on:@"sov_killLiveShopping"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Global e-commerce entrances + add-to-cart ------------------------------
//   TTKECGlobalFeatureDiffServiceImpl -enableEcommerceEntrance  B16@0:8
//   TTKECSearchFYPSeptupleViewModel   -disableAddToCartButton   B16@0:8
%hook TTKECGlobalFeatureDiffServiceImpl

- (BOOL)enableEcommerceEntrance {
	if ([SovereignManager on:@"sov_killEcomStickers"]) {
		return NO;
	}
	return %orig;
}

%end

%hook TTKECSearchFYPSeptupleViewModel

- (BOOL)disableAddToCartButton {
	if ([SovereignManager on:@"sov_killAddToCart"]) {
		return YES;
	}
	return %orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"AWETTUserShopTab",
		@"TTKECTabBarRefresher",
		@"TTKFeedCommerceHelper",
		@"AWEAdEcommerceModel",
		@"TTKSearchAdAISummaryCardModel",
		@"AWECommerceSettingsModel",
		@"TikTokDataConsentStatus",
		@"AWEAdUtility",
		@"TTKMediaVideoPlayerController",
		@"ECLiveShoppingBagViewModel",
		@"TTKECLiveRoomPopViewManager",
		@"AWEAwemeModel",
		@"TTKECGlobalFeatureDiffServiceImpl",
		@"TTKECSearchFYPSeptupleViewModel",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
