#import "TikTok.h"
#import "SovereignChapters.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignRecorder.h"

// ============================================================================
// Sovereign - ad shield, at the feed list instead of the video model.
//
// Dropping a video inside -[AWEAwemeModel initWithDictionary:error:] removes it
// from the whole app: a Shop video a friend sent you would come up blank. These
// hooks sit where the For You controller hands a page of videos to its data
// source, so only the feed is filtered.
//
// Checked against 45.9.0 and 48.3.0 (identical type encodings).
// ============================================================================

// TikTok ships a complete ad remover for For You and leaves it switched off:
// this method returns a constant NO, and the feed asks it on every fetch.
//   -shouldRemoveFeedAds  B16@0:8
%hook AWECommerceModuleService

- (BOOL)shouldRemoveFeedAds {
	if ([SovereignFeedFilter onlyAds]) return NO;
	if ([SovereignManager on:@"sov_ads"]) {
		return YES;
	}
	return %orig;
}

%end

// For You. Both methods run after every upstream filter, whichever pipeline the
// server's experiment picked, and right before the data source is changed.
//   -_refreshDataSourceWithArray:cleanRefresh:requestId:  @36@0:8@16B24@28
//   -_loadmoreDataSourceWithArray:requestId:              @32@0:8@16@24
%hook AWEHotListDataController

- (id)_refreshDataSourceWithArray:(id)list cleanRefresh:(BOOL)clean requestId:(id)requestId {
	[[SovereignRecorder shared] noteList:list where:@"For You refresh"];
	id kept = [SovereignFeedFilter filter:list where:@"For You refresh"];
	kept = [[SovereignChapters shared] arrange:kept fresh:YES];
	return %orig(kept, clean, requestId);
}

- (id)_loadmoreDataSourceWithArray:(id)list requestId:(id)requestId {
	[[SovereignRecorder shared] noteList:list where:@"For You load more"];
	id kept = [SovereignFeedFilter filter:list where:@"For You load more"];
	kept = [[SovereignChapters shared] arrange:kept fresh:NO];
	return %orig(kept, requestId);
}

// What TikTok's own remover takes out never reaches the filter above, so it is
// reported from here. Both copies of the remover are in 48.3.0; which one runs
// depends on an experiment.
//   -_removeAdInAwemeModelList:pullType:  @32@0:8@16q24
- (id)_removeAdInAwemeModelList:(id)list pullType:(NSInteger)type {
	NSArray *before = [list isKindOfClass:[NSArray class]] ? [list copy] : nil;
	id kept = %orig;
	[SovereignFeedFilter adsRemoved:before kept:kept];
	return kept;
}

%end

//   -removeAdInAwemeModelList:pullType:   @32@0:8@16q24
%hook TTKHotListDataAdFilter

- (id)removeAdInAwemeModelList:(id)list pullType:(NSInteger)type {
	NSArray *before = [list isKindOfClass:[NSArray class]] ? [list copy] : nil;
	id kept = %orig;
	[SovereignFeedFilter adsRemoved:before kept:kept];
	return kept;
}

%end

%ctor {
	%init;
}
