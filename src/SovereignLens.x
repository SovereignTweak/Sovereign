#import "SovereignNews.h"
#import "TikTok.h"
#import "SovereignLens.h"

// ============================================================================
// Sovereign - the button on For You. Everything it does is in SovereignLens.m;
// these hooks only tell it when to come and go. Checked against 48.3.0.
// ============================================================================

// The button sits in the feed controller's own view, so a profile, the camera,
// the inbox or another tab takes it away without any help.
//   -viewDidAppear:  v20@0:8B16
%hook AWENewFeedTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[[SovereignLens shared] feedAppeared:(UIViewController *)self];
}

%end

// "Following | For You" at the top. TikTok fades or hides it for clear mode,
// full screen, long press and pull to refresh, often inside its own animation
// block, so copying the value here makes the button move in step with it.
//   -setAlpha:   v24@0:8d16
//   -setHidden:  v20@0:8B16
%hook TikTokFeedTabControl

- (void)setAlpha:(CGFloat)alpha {
	%orig;
	[[SovereignLens shared] topTabsChanged:(UIView *)self];
}

- (void)setHidden:(BOOL)hidden {
	%orig;
	[[SovereignLens shared] topTabsChanged:(UIView *)self];
}

%end

// Every way of opening or closing a comment panel ends here.
//   -setIsShowing:  v20@0:8B16
%hook TTKCommentPopControlComponent

- (void)setIsShowing:(BOOL)showing {
	%orig;
	[[SovereignLens shared] commentsShowing:showing];
}

%end

//   -player:didChangePlaybackStateWithAction:  v32@0:8@16q24
%hook TTKMediaVideoPlayerController

- (void)player:(id)player didChangePlaybackStateWithAction:(NSInteger)action {
	%orig;
	[[SovereignLens shared] playbackChanged];
}

%end

%ctor {
	%init;
	[SovereignNews install];
	[[SovereignLens shared] install];
}
