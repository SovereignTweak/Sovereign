#import "TikTok.h"
#import "SovereignAsk.h"
#import "SovereignCore.h"

// ============================================================================
// Sovereign - a question before a like or a follow. Which question, and when there is
// none, is in SovereignAsk.m. Each is asked at the last step before TikTok does anything,
// so that a no leaves no trace. Read in 48.3.0.
// ============================================================================

// Every like on a video ends in one of these two, whichever heart was tapped.
//   -onLikeButtonClickedWithEnterMethod:  v24@0:8@16               all the hearts, a second tap takes it back
//   -didTriggerLikeWithPosition:inView:   v40@0:8{CGPoint=dd}16@32  a double tap, which never takes one back
%hook TTKFeedInteractionLikeManager

- (void)onLikeButtonClickedWithEnterMethod:(id)method {
	[SovereignAsk like:sovValue(self, @"model") go:^{
		%orig;
	}];
}

- (void)didTriggerLikeWithPosition:(CGPoint)at inView:(UIView *)view {
	[SovereignAsk like:sovValue(self, @"model") go:^{
		%orig;
	}];
}

%end

// The plus under the picture of whoever made the video.
//   -onFollowViewClicked:  v24@0:8@16
%hook AWEPlayInteractionUserAvatarElement

- (void)onFollowViewClicked:(id)sender {
	[SovereignAsk follow:sovValue(sovValue(self, @"model"), @"author") go:^{
		%orig;
	}];
}

%end

// Follow on a profile. The button in the page and the small one at the top both come through here,
// and so does unfollowing. Where it would only say "unblock first" there is nothing to ask.
//   -relationBtnClicked:source:  v32@0:8@16q24
%hook TIKTOKProfileCTARelationItem

- (void)relationBtnClicked:(id)sender source:(NSInteger)source {
	id who = sovValue(self, @"user");
	if (sovInteger(who, @"blockStatus") != 0) {
		%orig;
		return;
	}
	[SovereignAsk follow:who go:^{
		%orig;
	}];
}

%end

// The heart and the thumb down on a comment, and their numbers. AWECommentPanelCell is a child of this.
//   -onLikeAction:     v24@0:8@16
//   -onDislikeAction:  v24@0:8@16
%hook AWECommentPanelBaseCell

- (void)onLikeAction:(id)sender {
	[SovereignAsk comment:sovValue(self, @"mainComment") dislike:NO go:^{
		%orig;
	}];
}

- (void)onDislikeAction:(id)sender {
	[SovereignAsk comment:sovValue(self, @"mainComment") dislike:YES go:^{
		%orig;
	}];
}

%end
