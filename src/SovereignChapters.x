#import "TikTok.h"
#import "SovereignChapters.h"

// Everything is in SovereignChapters.m. The order of a page is made in SovereignAdShield.x, where
// pages are filtered. Here the title page scrolls in with the video it stands in front of.
//
// TTKMediaVideoPlayerController, seen running in 48.3.0; SovereignCalm.x uses the same two.
//   -containerWillDisplay        v16@0:8
//   -containerDidEndDisplaying   v16@0:8
%hook TTKMediaVideoPlayerController

- (void)containerWillDisplay {
	%orig;
	[[SovereignChapters shared] willShow:(id)self];
}

- (void)containerDidEndDisplaying {
	%orig;
	[[SovereignChapters shared] gone:(id)self];
}

%end

%ctor {
	%init;
	[SovereignChapters install];
}
