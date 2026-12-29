#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignNextPart.h"
#import "SovereignPeople.h"
#import "SovereignReel.h"
#import "SovereignSent.h"

// ============================================================================
// Sovereign: videos of one creator. Everything is in SovereignNextPart.m, SovereignPeople.m,
// SovereignSent.m and SovereignReel.m; these hooks only say what is on screen. Checked against 48.3.0.
//
// Every full-screen video and photo page is a subclass of AWEAwemeBaseViewController,
// see SovereignJournal.x. -model is what it shows.
//   -containerDidFullyDisplayWithReason:  v24@0:8q16
//   -containerDidEndDisplaying            v16@0:8
// ============================================================================

%hook AWEAwemeBaseViewController

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	// Never on media from your messages.
	if (![self isKindOfClass:%c(AWEIMChatRoomDMMediaDetailCellController)]) {
		[[SovereignNextPart shared] shown:(UIViewController *)self];
		[SovereignReel shown:(UIViewController *)self];
	}
}

- (void)containerDidEndDisplaying {
	[[SovereignNextPart shared] gone:(UIViewController *)self];
	%orig;
}

%end

// A list with an end moves on by itself. SovereignScreen.x listens here too, for the feed.
//   -playerWillLoopPlaying:  v24@0:8@16   a video ended and is about to start again
//   -container               @16@0:8      its page
%hook TTKMediaVideoPlayerController

- (void)playerWillLoopPlaying:(id)player {
	%orig;
	[SovereignReel looped:(UIViewController *)self.container];
}

%end

// Every way of opening or closing a comment panel ends here.
//   -setIsShowing:  v20@0:8B16
%hook TTKCommentPopControlComponent

- (void)setIsShowing:(BOOL)showing {
	%orig;
	[SovereignReel commentsShowing:showing];
}

%end

// A chat came on screen. This is the part of it that plays the videos in it.
//   -chatRoomDidAppear:  v20@0:8B16
%hook AWEIMChatRoomFeedPlayerComponent

- (void)chatRoomDidAppear:(BOOL)animated {
	%orig;
	[[SovereignSent shared] chatAppeared:self];
}

%end

%ctor {
	%init;
	[SovereignNextPart install];
	[SovereignPeople install];
	[SovereignSent install];
	[SovereignRegistry addSection:@"Beyond the feed" rows:[[@[[SovereignNextPart row]] arrayByAddingObjectsFromArray:[SovereignPeople rows]] arrayByAddingObject:[SovereignSent row]]];
}
