#import "TikTok.h"
#import "SovereignMoments.h"

// Everything is in SovereignRewind.m, SovereignFlip.m and SovereignHush.m; this only passes
// on what happens.
// Checked against 48.3.0, types from re/sig.py.

// Every start and every stop of a video, by you, by TikTok or by us. It ran once for a
// pause and once for a play in the map of the phone.
//   TTKMediaVideoPlayerController -player:didChangePlaybackStateWithAction:  v32@0:8@16q24
%hook TTKMediaVideoPlayerController

- (void)player:(id)player didChangePlaybackStateWithAction:(NSInteger)action {
	%orig;
	[[SovereignRewind shared] playbackChanged];
	[[SovereignFlip shared] playbackChanged];
	[[SovereignHush shared] playbackChanged];
}

%end

// The player under every video, sound and LIVE. TikTok sets the volume of each one it makes,
// once, before it plays anything.
//   TTKMainOwnPlayer -setVolume:  v24@0:8d16
%hook TTKMainOwnPlayer

- (void)setVolume:(double)volume {
	double v = [SovereignHush volume:volume for:self];
	%orig(v);
}

%end

// A tap on the video, before TikTok waits whether it becomes a double tap. It also takes a
// lock here, so a tap that is not for TikTok has to stop here and not later.
//   TTKFeedInteractionPlayerContainerElement  -_playerAreaTapped:        v24@0:8@16
//   AWEPhotoAlbumViewControllerGestureHandler -_didRecognizeTapGesture:  v24@0:8@16
%hook TTKFeedInteractionPlayerContainerElement

- (void)_playerAreaTapped:(id)gesture {
	if ([[SovereignHush shared] tapped]) return;
	%orig;
}

%end

%hook AWEPhotoAlbumViewControllerGestureHandler

- (void)_didRecognizeTapGesture:(id)gesture {
	if ([[SovereignHush shared] tapped]) return;
	%orig;
}

%end

// Where the sign goes. The first thing in the feed can be a photo post or a LIVE, which
// have no video player to ask for its page.
//   AWENewFeedTableViewController -viewDidAppear:  v20@0:8B16
%hook AWENewFeedTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[[SovereignHush shared] pageAppeared:(UIViewController *)self];
}

%end

%ctor {
	%init;
	[SovereignMoments install];
}
