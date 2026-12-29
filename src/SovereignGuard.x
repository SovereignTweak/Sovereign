#import "SovereignGuard.h"

// UIApplicationMain creates the app delegate, so this is the first moment that a
// start is known to be a real one (see +load in SovereignGuard.m).
//   -init  @16@0:8
%hook AppDelegate

- (id)init {
	[SovereignGuard startBegan];
	return %orig;
}

%end

%ctor {
	%init;
}
