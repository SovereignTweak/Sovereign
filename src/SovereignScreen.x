#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignScreen.h"

// Everything is in SovereignScreen.m.

//   -containerDidFullyDisplayWithReason:  v24@0:8q16
//   -playerWillLoopPlaying:               v24@0:8@16    each time a video ends and is about to start over
%hook TTKMediaVideoPlayerController

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	UIViewController *page = self.container.parentViewController;
	[SovereignScreen shown:sovValue(page, @"currentAweme") on:page];
}

- (void)playerWillLoopPlaying:(id)player {
	%orig;
	[SovereignScreen startsOver:self];
}

%end

// A photo post has no video player. Its page is asked, and only the one in a feed, so that
// nothing is told twice and nothing of a profile or a message at all.
%hook AWEAwemeBaseViewController

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	if ([self isKindOfClass:%c(TTKPhotoAlbumFeedCellController)]) [SovereignScreen shown:self.model on:self.parentViewController];
}

%end

//   -setModelsArray:  v24@0:8@16
%hook AWESettingsNormalSectionViewModel

- (void)setModelsArray:(NSArray *)rows {
	NSArray *all = [SovereignScreen rowsWithOurs:rows of:self];
	%orig(all);
}

%end

// The LIVE button at the top left, if somebody wants it to open Sovereign.
//   -switchStateWithTapped:  v20@0:8B16
%hook AWELiveFeedEntranceView

- (void)switchStateWithTapped:(BOOL)tapped {
	if (tapped && [SovereignManager on:@"sov_liveButton"] && [NSUserDefaults.standardUserDefaults integerForKey:@"sov_liveButtonOpens"] == 1) {
		[SovereignScreen openSettings];
		return;
	}
	%orig;
}

%end

%ctor {
	%init;
	[SovereignScreen install];
}
