#import "SovereignStory.h"
#import "SovereignManager.h"

// Two reports put you on the list of who watched a story, and either alone is enough: the
// story's own, and the play report every video sends. On Android a build that stopped only the
// first still showed up there, and with both stopped it did not (HushFeed issue 39).
//
//   /tiktok/story/view/report/v1     TTKStoryManager, for the viewer, the feed and the inbox
//   /aweme/v1/aweme/stats/           every play; it carries story_consumption_type for a story

@interface TTKStoryController : NSObject
@end
@interface TTKStory2FeedViewController : UIViewController
@end

%hook TTKStoryNetworkService
// The other one without "unlocked" ends up here.
+ (void)reportStoryViewedWithStoryID:(id)story uid:(id)uid unlocked:(id)unlocked completion:(id)completion {
	if ([SovereignManager on:SovQuietStories]) {
		[SovereignStory sawQuietly:story];
		[SovereignStory answer:completion];
		return;
	}
	%orig;
}
+ (void)reportViewHighlightCollectionWithCollectionID:(id)collection completion:(id)completion {
	if ([SovereignManager on:SovQuietStories]) {
		[SovereignStory answer:completion];
		return;
	}
	%orig;
}
%end

%hook AWEAwemeManager
// Without this report TikTok shows a video again, so only a story's is kept back.
+ (void)statisticsNewPlayWithAweme:(id)aweme referString:(id)refer extraLog:(id)log {
	if ([SovereignStory keepsPlay:aweme]) return;
	%orig;
}
%end

%hook AWENetworkService
// Tapping a story that has a front and a back sends your number along, from Swift.
+ (id)postWithURLString:(id)url params:(id)params modelClass:(Class)model completion:(id)completion {
	if (![SovereignStory keepsPost:url]) return %orig;
	[SovereignStory answer:completion];
	return nil;
}
%end

%hook TTKStoryManager
- (BOOL)hasLocalMarkReaded:(id)story {
	return %orig || [SovereignStory didSeeQuietly:story];
}
%end

%hook TTKProfileViewsVisitor
// All it does is send /tiktok/user/profile/view_record/add/v1, and nobody waits for it.
- (void)reportProfileView {
	if ([SovereignManager on:SovQuietProfiles]) return;
	%orig;
}
%end

%hook TTKStory2FeedViewController
- (void)viewDidLayoutSubviews {
	%orig;
	[SovereignStory placeButtonIn:self raise:NO];
}
- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[SovereignStory placeButtonIn:self raise:YES];
	[SovereignStory storyChanged];
}
%end

%hook TTKStoryController
- (void)changeCurrentStoryToIndex:(NSInteger)index {
	%orig;
	[SovereignStory storyChanged];
}
%end

%ctor {
	%init;
}
