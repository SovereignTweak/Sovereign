#import "TikTok.h"
#import "SovereignCalm.h"
#import "SovereignBreath.h"
#import "SovereignGood.h"
#import "SovereignRecap.h"
#import "SovereignPlayer.h"

// Everything is in SovereignCalm.m. This file only tells it what the player does, and
// every hook calls the original.
//
// TTKMediaVideoPlayerController, seen running in 48.3.0
//   -containerWillDisplay        v16@0:8       starts to scroll in; its player is back in place after this
//   -playerWillLoopPlaying:      v24@0:8@16    a video ended and is about to repeat
//   -containerDidEndDisplaying   v16@0:8
%hook TTKMediaVideoPlayerController

- (void)containerWillDisplay {
	%orig;
	[[SovereignPlayer shared] playerWillShow:(id)self];
	[[SovereignCalm shared] willShow:(id)self];
}

- (void)playerWillLoopPlaying:(id)player {
	%orig;
	[[SovereignCalm shared] looped:(id)self];
}

- (void)containerDidEndDisplaying {
	%orig;
	[[SovereignCalm shared] gone:(id)self];
}

%end

%ctor {
	%init;
	[SovereignCalm install];
	[SovereignRecap install];
	[SovereignBreath install];
	[SovereignGood install];
}
