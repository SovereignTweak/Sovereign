#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignPlaying.h"
#import <objc/message.h>

// ============================================================================
// Sovereign - how videos play, and what is on them. Everything that needs more than an
// answer is in SovereignPlaying.m, and "No LIVE in the feed" has no hook at all: it is one
// more reason for the filter in SovereignCore.m, so a LIVE opens everywhere else.
//
// All of it was read in 48.3.0.
// ============================================================================

#pragma mark - One speed  (sov_oneSpeed)
// Whatever plays goes through the first; SovereignPlayer goes around it when a speed was
// chosen for this video or this creator. The second is TikTok's menu, and a finger that lets go.
//   -setPlaybackRate:           v24@0:8d16
//   -changeSpeed:logExtraDict:  v32@0:8d16@24
%hook TTKMediaSpeedControlService

- (void)setPlaybackRate:(double)rate {
	double r = [SovereignPlaying rate:rate for:self];
	%orig(r);
}

- (void)changeSpeed:(double)rate logExtraDict:(id)extra {
	[SovereignPlaying picking:rate in:self];
	%orig;
}

%end

%hook AWEAwemeModel

#pragma mark - Progress bar on every video  (sov_progressBar)
// The other half is in SovereignMediaX.x. TikTok says no for photo posts, which have their own.
//   -progressBarDraggable  B16@0:8
//   -progressBarVisible    B16@0:8
- (BOOL)progressBarDraggable {
	return ([SovereignManager on:@"sov_progressBar"] && !sovValue(self, @"photoAlbum") && !sovIsLive(self)) || %orig;
}

- (BOOL)progressBarVisible {
	return ([SovereignManager on:@"sov_progressBar"] && !sovValue(self, @"photoAlbum") && !sovIsLive(self)) || %orig;
}

%end

#pragma mark - No pull to refresh  (sov_noPullRefresh)
// The page around the feed asks this before its pull begins (-[AWEFeedRootViewController
// gestureRecognizerShouldBegin:]). Tapping Home still refreshes.
//   -disablePullToRefreshGestureRecognizer  B16@0:8
%hook AWENewFeedTableViewController

- (BOOL)disablePullToRefreshGestureRecognizer {
	if ([SovereignManager on:@"sov_noPullRefresh"]) return YES;
	return %orig;
}

%end

#pragma mark - No watermark  (sov_noWatermark)
// Read from -[AWEMediaDownloadConfigCommon downloadURL], -needClientWaterMark and
// -[AWEMediaDownloadAwemeStage needAddPhotoAlbumWatermarkByMobile]:
//   1  the clean file
//   2  the clean file, and the phone draws the watermark on it
//   anything else: the file TikTok's server has put it into
// Whether a video may be saved at all is another number, and stays TikTok's.
//   -watermarkType  Q16@0:8
%hook AWEAwemeACLItem

- (NSUInteger)watermarkType {
	if ([SovereignManager on:@"sov_noWatermark"]) return 1;
	return %orig;
}

%end

#pragma mark - Post in HD  (sov_postHD)
// What the camera, the editor and the HD row on the posting page all ask. ACCCreationPublishAction
// is_open_hd is only filled from it, and nothing reads that. Where TikTok offers no HD at all,
// +enableHighQualityPublish says so and it stays off.
//   +isHighQualityPublishSettingOn  B16@0:8
//   +enableHighQualityPublish       B16@0:8
%hook ACCVideoQualityStateManager

+ (BOOL)isHighQualityPublishSettingOn {
	id me = self;
	SEL offered = @selector(enableHighQualityPublish);
	if ([SovereignManager on:@"sov_postHD"] && [me respondsToSelector:offered] && ((BOOL (*)(id, SEL))objc_msgSend)(me, offered)) return YES;
	return %orig;
}

%end

#pragma mark - Show covered videos  (sov_showCovered)
// -[AWEAwemeModel findMaskViewType:] goes through these, and everything that blurs asks that.
//   -showMask  B16@0:8
%hook AWEMaskInfoModel

- (BOOL)showMask {
	if ([SovereignManager on:@"sov_showCovered"]) return NO;
	return %orig;
}

%end

#pragma mark - Hide warning labels  (sov_noWarnings)
// 1 is TikTok's own warning, 2 what the creator declared, 0 neither. With 0 the label is not
// made and takes no room. The bar at the top has its own class, and TikTok has switched it off:
// -[TTKFeedWarningMessageManager shouldShowTopWarningWithModel:] is a plain NO.
//   -_warningLabelType  Q16@0:8
%hook AWEPlayInteractionWarningElement

- (NSUInteger)_warningLabelType {
	NSUInteger type = %orig;
	return type == 1 && [SovereignManager on:@"sov_noWarnings"] ? 0 : type;
}

%end

#pragma mark - Eye button and save button  (sov_eyeButton, sov_saveButton)
// The first cell is the feeds', the second the one for videos opened from a profile, a sound or
// a search. Photo posts use children of both. The last of the three is for a switch that was
// changed while the video was already waiting, or in our settings on top of it.
//   -configWithModel:                      v24@0:8@16
//   -configureWithModel:                   v24@0:8@16
//   -containerDidFullyDisplayWithReason:   v24@0:8q16
%hook AWEFeedViewTemplateCell

- (void)configWithModel:(id)model {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:model];
}

- (void)configureWithModel:(id)model {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:model];
}

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:nil];
}

%end

%hook AWEAwemeDetailTableViewCell

- (void)configWithModel:(id)model {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:model];
}

- (void)configureWithModel:(id)model {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:model];
}

- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	%orig;
	[SovereignPlaying dress:(UIView *)self model:nil];
}

%end

#pragma mark - Links in your browser  (sov_ownBrowser)
//   -viewDidAppear:  v20@0:8B16
%hook SparkViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[SovereignPlaying pageCameUp:(UIViewController *)self];
}

%end

%ctor {
	%init;
	[SovereignPlaying install];
}
