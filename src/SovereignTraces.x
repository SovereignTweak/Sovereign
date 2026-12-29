#import "TikTok.h"
#import "SovereignTraces.h"

// ============================================================================
// Sovereign - keeps its own names, and how it was installed, out of TikTok's records.
//
// TikTok notes the class of every screen that appears, in two places, and sends both.
// Leaving a screen out is an ordinary thing for either: one of them has no path for most
// pages, the other ignores what it does not know. There is no switch for this. What gets
// through anyway is stopped in SovereignPrivacy.x.
// ============================================================================

// Its performance reports: the last screen is written into every network record.
//   HMDUITracker -didAppearViewController:  v24@0:8@16
//                -didLeaveViewController:   v24@0:8@16
//                -switchToNewVCFrom:to:     v32@0:8@16@24
%hook HMDUITracker

- (void)didAppearViewController:(id)screen {
	if (SovIsOurs(screen) || SovNamesUs(screen)) return;
	%orig;
}

- (void)didLeaveViewController:(id)screen {
	if (SovIsOurs(screen) || SovNamesUs(screen)) return;
	%orig;
}

- (void)switchToNewVCFrom:(id)from to:(id)to {
	if (SovIsOurs(from) || SovIsOurs(to) || SovNamesUs(from) || SovNamesUs(to)) return;
	%orig;
}

%end

// Its event tracing: the classes of what is on screen, joined with dots. In the map it said
// "TTKTabBarController.SovHomeGroupScreen.UIView...". Most pages have none.
//   TTKEventTracingVTreeNode -undefinedXpath  @16@0:8
%hook TTKEventTracingVTreeNode

- (id)undefinedXpath {
	id path = %orig;
	return SovNamesUs(path) ? nil : path;
}

%end

// Installed by itself, not inside LiveContainer, the app carries the profile it was signed with.
// An app from the store has none, and that is what TikTok gets to hear.
//   NSBundle -pathForResource:ofType:  @32@0:8@16@24
%hook NSBundle

- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)type {
	return SovIsSigning(name, type) && self == NSBundle.mainBundle ? nil : %orig;
}

%end
