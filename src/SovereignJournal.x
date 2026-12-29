#import "TikTok.h"
#import "SovereignFar.h"
#import "SovereignJournal.h"

// ============================================================================
// Sovereign - journal hooks. They only listen: nothing here changes what TikTok
// does, and with "Remember videos" off each one is a single switch check.
//
// Every full-screen video and photo page is a subclass of
// AWEAwemeBaseViewController. The four that matter (AWEFeedCellViewController,
// TTKPhotoAlbumFeedCellController, AWEAwemeDetailCellViewController,
// TTKPhotoAlbumDetailCellController) inherit these two methods or call super
// first. So this also catches photo posts and videos opened from a profile,
// neither of which goes through the shared "shown" event.
//   -containerDidFullyDisplayWithReason:  v24@0:8q16
//   -containerDidEndDisplaying            v16@0:8
//   -model                                @16@0:8
// Checked in 48.3.0.
// ============================================================================

@interface AWENewAwemeDetailTableViewController : UIViewController
@end

// Following, Friends and the rest use the same page class as For You. This is how
// TikTok itself tells them apart, in -[AWENewFeedTableViewController viewDidAppear:].
//   -referString  @16@0:8
static BOOL sovNotForYou(UIViewController *page) {
	if (![page isKindOfClass:%c(AWENewFeedTableViewController)]) return NO;
	NSString *refer = sovString(page, @"referString");
	return refer && ![refer isEqualToString:@"homepage_hot"];
}

%hook AWEAwemeBaseViewController

// Before %orig: the shared code decides inside it whether to skip the video, and
// a skipped one must not start the clock again.
- (void)containerDidFullyDisplayWithReason:(NSInteger)reason {
	// Never media from your messages. An entry starts here, or with the shared
	// "shown" event, which only the feeds send.
	if ([SovereignJournal isOn] && ![self isKindOfClass:%c(AWEIMChatRoomDMMediaDetailCellController)]) {
		BOOL elsewhere = [self isKindOfClass:%c(AWEAwemeDetailBaseViewController)] || [self isKindOfClass:%c(TTKPhotoAlbumDetailCellController)] || sovNotForYou(self.parentViewController);
		[[SovereignJournal shared] shown:self.model elsewhere:elsewhere];
	}
	%orig;
}

- (void)containerDidEndDisplaying {
	if ([SovereignJournal isOn]) {
		[[SovereignJournal shared] ended:self.model];
	}
	%orig;
}

%end

// The clock stops when you leave the page for another tab, a profile or your
// inbox, and goes on when you come back. A detail page can be showing media from a
// message, so coming back only ever resumes the video that was already recorded.
//   -viewDidAppear: / -viewDidDisappear:  v20@0:8B16
//   AWENewFeedTableViewController -currentAweme  @16@0:8
//   AWENewAwemeDetailTableViewController -currentDisplayingAweme  @16@0:8
%hook AWENewFeedTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	if ([SovereignJournal isOn]) {
		[[SovereignJournal shared] resumed:sovValue(self, @"currentAweme")];
	}
}

- (void)viewDidDisappear:(BOOL)animated {
	%orig;
	if ([SovereignJournal isOn]) {
		[[SovereignJournal shared] covered:sovValue(self, @"currentAweme")];
	}
}

%end

%hook AWENewAwemeDetailTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	if ([SovereignJournal isOn]) {
		[[SovereignJournal shared] resumed:sovValue(self, @"currentDisplayingAweme")];
	}
}

- (void)viewDidDisappear:(BOOL)animated {
	%orig;
	if ([SovereignJournal isOn]) {
		[[SovereignJournal shared] covered:sovValue(self, @"currentDisplayingAweme")];
	}
}

%end

%ctor {
	%init;
	[SovereignJournal install];
	[SovereignFar install];
}
