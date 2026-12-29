// The pack in TikTok's own store: it plays first, and TikTok's housekeeping leaves it alone
// until the trip is over. SovereignPack.m has the rest.
#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignPack.h"

// TikTok plays what has the highest score first, among those not watched. Its own have 30 to 80.
//   -scoresForContents:  @24@0:8@16   numbers of videos in, a dictionary of scores out
%hook TTKContentScoreService

- (id)scoresForContents:(id)items {
	id theirs = %orig;
	return [SovereignPack ranked:theirs items:items];
}

%end

// So many it wants to have. More than that are deleted at the next start, so ours come on top.
//   +shouldDownloadCount  q16@0:8
%hook AWEOfflineVideoConfigUtils

+ (NSInteger)shouldDownloadCount {
	NSInteger theirs = %orig;
	return theirs + [SovereignPack held];
}

%end

// What is older than a week, and what has been watched, makes room for new ones.
//   -deleteExpiredDataBeforeTime:dirModels:completion:  @40@0:8d16@24@?32
//   -updateOfflineDataIfNeed:                           v24@0:8@16
%hook AWEOfflineVideoDataService

- (id)deleteExpiredDataBeforeTime:(double)time dirModels:(id)entries completion:(id)done {
	id theirs = [SovereignPack without:entries];
	return %orig(time, theirs, done);
}

- (void)updateOfflineDataIfNeed:(id)entries {
	id theirs = [SovereignPack without:entries];
	%orig(theirs);
}

%end

// Each time one has arrived it counts, finds that it has as many as it wants, and calls off
// everything that is still on its way (seen on 2026-12-28). Not while we pack.
//   -updateDownloadStatusToCompletion  v16@0:8
%hook AWEOfflineModeDownloadManager

- (void)updateDownloadStatusToCompletion {
	if ([SovereignPack packing]) return;
	%orig;
}

%end

%ctor {
	%init;
	[SovereignPack install];
}
