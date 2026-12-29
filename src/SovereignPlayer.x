#import "SovereignPlayer.h"

// Playback. The work is in SovereignPlayer.m; this only tells it which player is
// on screen and lets it scale the volume. Each switch is read where it is used.
//
// Same class, other files: SovereignScreen.x hooks containerDidFullyDisplayWithReason: too.
// Both call the original, so either order works. Nothing here hooks -play, -loop,
// playerWillLoopPlaying: or setPlaybackRate:, which other files already own.

// TTKMediaVideoPlayerController
//   -containerDidFullyDisplayWithReason:  v24@0:8q16
//   -containerDidEndDisplaying            v16@0:8
%hook TTKMediaVideoPlayerController

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	[[SovereignPlayer shared] playerDidShow:(id)self];
}

- (void)containerDidEndDisplaying {
	[[SovereignPlayer shared] playerDidHide:(id)self];
	%orig;
}

%end


// TTKMediaVolumeControlService -setVolumn:  v24@0:8d16
// Ends in the engine's own gain, not the phone's volume.
%hook TTKMediaVolumeControlService

- (void)setVolumn:(double)volume {
	double v = [SovereignPlayer volume:volume forService:self];
	%orig(v);
}

%end


%ctor {
	%init;
	[SovereignPlayer install];
}
