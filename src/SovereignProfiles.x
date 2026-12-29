#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignProfiles.h"

// Everything is in SovereignProfiles.m.

// Both ways to give a thumbnail its video end here.
//   -configWithModel:isMine:repostModel:repostNoteBubbleModel:repostNoteGuide:repostStyle:cellWidth:
//                                                               v64@0:8@16B24@28@36B44Q48d56
%hook AWEUserWorkCollectionViewCell

- (void)configWithModel:(id)model isMine:(BOOL)mine repostModel:(id)repost repostNoteBubbleModel:(id)bubble repostNoteGuide:(BOOL)guide repostStyle:(NSUInteger)style cellWidth:(double)width {
	%orig;
	[SovereignProfiles thumb:(UICollectionViewCell *)self model:model];
}

%end

//   -updateUI  v16@0:8     when the page opens, and again when the server has answered
%hook TTKProfileRootComponent

- (void)updateUI {
	%orig;
	[SovereignProfiles header:self];
}

%end

// TikTok's own touch and hold on the picture of a profile, and on nothing else. It opens the
// large one, which a tap does too.
//   -p_handleLongPress:  v24@0:8@16
%hook TTKProfileAvatarNormalComponent

- (void)p_handleLongPress:(UIGestureRecognizer *)hold {
	if (![SovereignProfiles heldPictureOf:sovValue(self, @"user") by:hold]) %orig;
}

%end

//   -viewDidLoad  v16@0:8
%hook TTKEnlargeAvatarViewController

- (void)viewDidLoad {
	%orig;
	[SovereignProfiles largePicture:(UIViewController *)self];
}

%end

// TikTok has a touch and hold here as well. With translations it translates, as a tap does.
//   -loadComponentView   v16@0:8
//   -p_handleLongPress:  v24@0:8@16
%hook TTKProfileBIOSignatureComponent

- (void)loadComponentView {
	%orig;
	[SovereignProfiles bioOf:self];
}

%end

%hook TTKBioSignatureContainerView

- (void)p_handleLongPress:(UIGestureRecognizer *)hold {
	if (![SovereignProfiles heldBio:(UIView *)self by:hold]) %orig;
}

%end

//   -maxTextLength  q16@0:8
%hook AWEProfileEditTextViewController

- (NSInteger)maxTextLength {
	NSInteger theirs = %orig;
	return [SovereignProfiles bioLength:theirs on:self];
}

%end

// The one place comments get their limit from: the field, the counter and the button to post.
// The field's class (AWETextInputController) serves reposts too, so it is left alone.
//   +postCommentCharacterLimit  Q16@0:8
%hook TTKCommentABCharacterLimit

+ (NSUInteger)postCommentCharacterLimit {
	NSUInteger theirs = %orig;
	return [SovereignProfiles commentLength:theirs];
}

%end

//   -authorName                                          @16@0:8
//   -updateAllLabelsIfNeeded:needGenreAttravaition:      v28@0:8@16B24     every new video, name or not
%hook AWEPlayInteractionAuthorElement

- (NSString *)authorName {
	NSString *theirs = %orig;
	return [SovereignProfiles name:theirs on:self];
}

- (void)updateAllLabelsIfNeeded:(id)model needGenreAttravaition:(BOOL)genre {
	%orig;
	[SovereignProfiles flagOn:self];
}

%end

%ctor {
	%init;
	[SovereignProfiles install];
}
