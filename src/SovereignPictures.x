#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignPictures.h"

// Everything is in SovereignPictures.m.

#pragma mark - Comments

// Lets a comment, and a photo in the viewer, be held for its menu. Only the menu's own
// "Save photo" asks it as well.
//   +enablePhotoCommentDownload  B16@0:8
%hook TTKCommentABRegister

+ (BOOL)enablePhotoCommentDownload {
	if ([SovereignManager on:@"sov_saveButton"]) return YES;
	return %orig;
}

%end

// "Save photo" itself. It asks the server's switch and allowDownloadPhoto of the comment, and
// leaves out live photos, of which it can save the still.
//   -isBasicRequirementEnabled  B16@0:8
%hook _TtC17TikTokCommentImpl36CommentListRowActionSavePhotoHandler

- (BOOL)isBasicRequirementEnabled {
	if ([SovereignManager on:@"sov_saveButton"] && [SovereignPictures savesPhotoOf:sovValue(self, @"context")]) return YES;
	return %orig;
}

%end

// TikTok draws its name on every photo it saves from a comment.
//   -needClientWaterMark  B16@0:8
%hook AWEMediaDownloadConfigCommentImage

- (BOOL)needClientWaterMark {
	if ([SovereignManager on:@"sov_noWatermark"]) return NO;
	return %orig;
}

%end

#pragma mark - Messages

// The server's switch for saving what others sent you. It also lets you forward it, so it is
// only answered while SovereignPictures asks about one message.
//   -imEnableDownloadForwardReceivedMedia  B16@0:8
%hook ABTestCodeGen

- (BOOL)imEnableDownloadForwardReceivedMedia {
	if ([SovereignPictures asking]) return YES;
	return %orig;
}

%end

// Top right on a photo or video from a chat: download, share, report. For every one that comes
// on screen, TikTok decides here which of them show. The button does its own saving:
//   -p_handleDownloadButtonClicked -> the cell's -didTapDownloadButton -> AWEIMMediaDownloader
//   -p_updateUIWithModel:  v24@0:8@16
%hook TTKFeedDetailDMMediaTopRightControlsViewComponent

- (void)p_updateUIWithModel:(id)model {
	%orig;
	if ([SovereignManager on:@"sov_saveButton"]) [SovereignPictures controls:self model:model];
}

%end

#pragma mark - Stickers

// The panel of a sticker: comments, chats, and the older one that both still use.
//   -viewDidLayoutSubviews  v16@0:8    all three have their own
%hook TTKCommentStickerPreviewPanelController

- (void)viewDidLayoutSubviews {
	%orig;
	[SovereignPictures stickerPanel:(UIViewController *)self];
}

%end

%hook _TtC17TikTokIMImplSwift34IMStickerDetailPanelViewController

- (void)viewDidLayoutSubviews {
	%orig;
	[SovereignPictures stickerPanel:(UIViewController *)self];
}

%end

%hook AWEIMStickerPreviewPanelViewController

- (void)viewDidLayoutSubviews {
	%orig;
	[SovereignPictures stickerPanel:(UIViewController *)self];
}

%end

%ctor {
	%init;
}
