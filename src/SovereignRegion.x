#import "TikTok.h"
#import "SovereignRegion.h"

// ============================================================================
// Sovereign - which country TikTok thinks it is in. Everything is in SovereignRegion.m.
//
// TikTok asks three places: the SIM, a class of its own that everything else asks, and
// the phone's settings, which go into every request. Only answers are changed. What TikTok
// keeps about the region is left as it is (TTKStoreRegionModel would write ours down).
// ============================================================================

@interface SovereignRegion (Answers)
+ (SovRegion *)here;                      // the country picked before this start; nil: none, or switched off
+ (NSString *)code:(NSString *)theirs;    // "JP", or theirs
+ (id)params:(id)theirs;                  // what goes with a request
@end

// Small letters, as iOS gives them. TikTok makes them capitals itself.
//   -isoCountryCode, -mobileCountryCode, -mobileNetworkCode:  @16@0:8
%hook CTCarrier

- (NSString *)isoCountryCode {
	NSString *theirs = %orig;
	return [SovereignRegion here].code.lowercaseString ?: theirs;
}
- (NSString *)mobileCountryCode {
	NSString *theirs = %orig;
	return [SovereignRegion here].mcc ?: theirs;
}
- (NSString *)mobileNetworkCode {
	NSString *theirs = %orig;
	return [SovereignRegion here].mnc ?: theirs;
}

%end

// All in capitals. +region and +currentRegionV2 prefer what the server said last time to the
// SIM, +storeRegion is what the server says now, +systemRegion is the phone's settings.
//   all four:  @16@0:8
%hook TIKTOKRegionManager

+ (NSString *)region {
	NSString *theirs = %orig;
	return [SovereignRegion code:theirs];
}
+ (NSString *)currentRegionV2 {
	NSString *theirs = %orig;
	return [SovereignRegion code:theirs];
}
+ (NSString *)storeRegion {
	NSString *theirs = %orig;
	return [SovereignRegion code:theirs];
}
+ (NSString *)systemRegion {
	NSString *theirs = %orig;
	return [SovereignRegion code:theirs];
}

%end

// The parameters of every request, in two halves: those that stay the same, and those that change.
//   -buildConsistentCommonParams:              @16@0:8
//   -buildDynamicCommonParamsWithAuthStatus:   @24@0:8q16
%hook AWENetworkCommonParamUtilites

- (id)buildConsistentCommonParams {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}
- (id)buildDynamicCommonParamsWithAuthStatus:(NSInteger)status {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}

%end

%hook AWENetworkCommonParamNonSensitive

- (id)buildConsistentCommonParams {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}
- (id)buildDynamicCommonParamsWithAuthStatus:(NSInteger)status {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}

%end

// What the phone is registered with, and what goes with TikTok's own statistics.
//   +onTheFlyParameter:  @16@0:8
%hook TTInstallUtil

+ (id)onTheFlyParameter {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}

%end

%hook BDInstallNetworkUtility

+ (id)onTheFlyParameter {
	id theirs = %orig;
	return [SovereignRegion params:theirs];
}

%end

%ctor {
	%init;
	[SovereignRegion install];
}
