#import "TikTok.h"
#import "SovereignAdvance.h"
#import "SovereignKeep.h"

// ============================================================================
// Sovereign - come back to a video. The work is in SovereignKeep.m; these hooks
// only listen, except for the last one. Checked against 48.3.0.
// ============================================================================

//   -viewDidAppear:  v20@0:8B16
%hook AWENewFeedTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[[SovereignKeep shared] feedAppeared:(UIViewController *)self];
}

%end

// Pulling the feed down ends here (AWEFeedRootViewController -handlePanGesture:), and so
// does a tap on Home (its -refreshWithType:completion:). TikTok can call it too, so it
// only counts as yours right after a touch.
//   -animatedRefreshWithType:completion:  v32@0:8q16@?24
%hook AWEFeedContainerViewController

- (void)animatedRefreshWithType:(NSInteger)type completion:(id)done {
	if (NSProcessInfo.processInfo.systemUptime - [SovereignAdvance shared].touchedAt < 4) {
		[[SovereignKeep shared] refreshAsked];
	}
	%orig;
}

%end

// Every full-screen video and photo page, wherever it was opened; see SovereignJournal.x.
//   -containerDidFullyDisplayWithReason:  v24@0:8q16
//   -containerDidEndDisplaying            v16@0:8
%hook AWEAwemeBaseViewController

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	[[SovereignKeep shared] full:self.model page:self.parentViewController];
}

- (void)containerDidEndDisplaying {
	[[SovereignKeep shared] gone:self.model];
	%orig;
}

%end

// The video ended and is about to start again.  v24@0:8@16
%hook TTKMediaVideoPlayerController

- (void)playerWillLoopPlaying:(id)player {
	%orig;
	[[SovereignKeep shared] looped:[self container].parentViewController];
}

%end

// The page behind aweme://aweme/detaillist asks for all its videos at once and shows
// them as they come back. This puts our own list in the order that was asked for; any
// other list is left as it is.
//   AWEAwemeDetailRouterListDataController -idList  @16@0:8
//   AWEListDataController -setDataSource:  v24@0:8@16
%hook AWEAwemeDetailRouterListDataController

- (void)setDataSource:(NSArray *)list {
	NSArray *mine = [[SovereignKeep shared] inOrder:list for:sovValue(self, @"idList")];
	%orig(mine);
}

%end

%ctor {
	%init;
	[SovereignKeep install];
}
