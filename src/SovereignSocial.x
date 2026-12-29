#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignSocial.h"

// ============================================================================
// Sovereign - nothing sent by accident. The question is in SovereignSocial.m, and so
// is everything about follows, which needs no hook.
//
// Every way in 48.3.0 that one touch sends a video to a person or reposts it, and the one
// that posts a comment when you only held a button, each asked
// at the last step before anything has happened. Where you pick somebody and then press
// Send (the ordinary share sheet) there is no question: that was no accident.
// ============================================================================

static BOOL sovAsks(void) { return [SovereignManager on:@"sov_askSend"]; }

// 1. A friend's face over the caption, after you like, save or repost a video. A touch sends it.
//      TTKCIShareQuickShareElement -quickButtonClicked -> this -> -shareToUsers:
//   -buttonClicked  v16@0:8
%hook TTKCIShareQuickShareElementViewModel
- (void)buttonClicked {
	if (!sovAsks()) {
		%orig;
		return;
	}
	id who = sovValue(self, @"shareModel");
	[SovereignSocial beforeSendingTo:who go:^{
		%orig;
	}];
}
%end

// 2. Holding Share opens a row of faces; lifting the finger on one sends, and so does lifting it on Repost.
//      AWEPlayInteractionShareElement -> AWEIMQuickShareManager -handleLongPress:.. -> the panel
//      -> -didReleaseGesture or -didTapItemAtIndex: -> -p_handleItemSelectionAtIndex: -> the panel closes -> these
//   -p_handleShareToContactAction:atIndex:  v32@0:8@16q24    an AWEIMShareModel
//   -p_handleRepostAction                   v16@0:8           takes a repost back too, which needs no question
// The closed panel may be gone by the time you answer, and TikTok still asks for it, so it is kept until then.
%hook AWEIMQuickSharePanelPresenter
- (void)p_handleShareToContactAction:(id)who atIndex:(NSInteger)index {
	if (!sovAsks()) {
		%orig;
		return;
	}
	id panel = sovValue(self, @"view");
	[SovereignSocial beforeSendingTo:who go:^{
		(void)[panel self];
		%orig;
	}];
}
- (void)p_handleRepostAction {
	if (!sovAsks() || [SovereignSocial reposted:sovValue(sovValue(self, @"context"), @"aweme") by:sovValue(self, @"repostActionHandler")]) {
		%orig;
		return;
	}
	id panel = sovValue(self, @"view");
	[SovereignSocial beforeRepost:^{
		(void)[panel self];
		%orig;
	}];
}
%end

// 3. The sheet for holding a video: there a touch on a face sends at once.
//      TTKCIShareItemSelectionPresenter -p_handleSendOnlyOneStepIfNeededWithShareModel:atIndexPath: -> this
//   -updateSendStatusWithShareModel:shareContext:completion:  v40@0:8@16@24@?32
// sendStatus 1 sends. 2 takes it back and 4 opens the chat, and neither needs a question.
%hook TTKFeedInteractionSharePanelManager
- (void)updateSendStatusWithShareModel:(id)who shareContext:(id)context completion:(id)done {
	if (!sovAsks() || sovInteger(who, @"sendStatus") != 1) {
		%orig;
		return;
	}
	id kept = [done copy];
	dispatch_block_t go = ^{
		%orig(who, context, kept);
	};
	[SovereignSocial beforeSendingTo:who go:go];
}
%end

// 4. The faces that come up after a screenshot.
//      -didClickCellWithIndexPath:element: -> this
//   -p_handleUserElement:tapAt:  v32@0:8@16@24
%hook AWEIMShareAvatarScreenshotPresenter
- (void)p_handleUserElement:(id)element tapAt:(id)path {
	if (!sovAsks()) {
		%orig;
		return;
	}
	id who = sovValue(sovValue(element, @"viewModel"), @"shareModel");
	if (sovInteger(who, @"sendStatus") == 4) {
		%orig;
		return;
	}
	[SovereignSocial beforeSendingTo:who go:^{
		%orig;
	}];
}
%end

// 5. The faces under "Share your video", after you posted one.
//      AWEPublishShareToastController -didPressChatShareChannelWithShareModel: -> this
//   -didPressChatWithShareModel:  v24@0:8@16
%hook AWEShareVideoPanelViewViewModel
- (void)didPressChatWithShareModel:(id)who {
	if (!sovAsks()) {
		%orig;
		return;
	}
	[SovereignSocial beforeSendingTo:who go:^{
		%orig;
	}];
}
%end

// 6. Holding Comment opens four emojis; lifting the finger on one posts it as a comment, for everyone.
//      AWEPlayInteractionCommentElement -p_dispatchLongPressQuickComment: -> TTKCommentLongPressQuickCommentManager
//      -> the panel -> -didReleaseGesture or -didTapItemAtIndex: -> this -> -sendCommentWith3EmojiText:emojiId:inputSource:
//   -p_handleItemSelectionAtIndex:  v24@0:8q16    0 to 3, anything else is no emoji and does nothing
// The panel stays open until this closes it, so a no has to close it: -didTapMaskView is a touch beside the emojis.
%hook TTKCommentQuickCommentPanelPresenter
- (void)p_handleItemSelectionAtIndex:(NSInteger)index {
	if (!sovAsks() || index < 0 || index > 3) {
		%orig;
		return;
	}
	NSArray *emojis = sovValue(sovValue(self, @"dataSource"), @"emojiShortcuts");
	NSString *emoji = [emojis isKindOfClass:[NSArray class]] && index < (NSInteger)emojis.count ? emojis[index] : nil;
	id me = self;
	dispatch_block_t no = ^{
		if ([me respondsToSelector:@selector(didTapMaskView)]) [me performSelector:@selector(didTapMaskView)];
	};
	dispatch_block_t go = ^{
		%orig(index);
	};
	[SovereignSocial beforePosting:emoji go:go no:no];
}
%end

// 7. The long list of everybody, where it has a Send button beside each name (config.showSendStatus).
//    This is how somebody asleep sends a video to half of their followers. The first Send asks.
//      -p_didSelectCellFromViewModel:atIndexPath:fromViewController:isCreateGroup: -> this -> -p_sendMessageWithViewModel:
//   -p_updateSendStatusWithViewModel:  v24@0:8@16    the row's shareModel.sendStatus: 1 sends, 4 opens the chat
// Both presenters are in use, and they are written alike.
static void sovFromList(id list, id row, dispatch_block_t go) {
	id who = sovValue(row, @"shareModel");
	if (sovInteger(who, @"sendStatus") != 1) go();
	else [SovereignSocial beforeSendingTo:who from:list go:go];
}
%hook TTKCIShareMorePresenter
- (void)p_updateSendStatusWithViewModel:(id)row {
	if (!sovAsks()) {
		%orig;
		return;
	}
	sovFromList(self, row, ^{
		%orig(row);
	});
}
%end
%hook AWEIMDirectTranspondPresenter
- (void)p_updateSendStatusWithViewModel:(id)row {
	if (!sovAsks()) {
		%orig;
		return;
	}
	sovFromList(self, row, ^{
		%orig(row);
	});
}
%end

%ctor {
	%init;
	[SovereignSocial install];
}
