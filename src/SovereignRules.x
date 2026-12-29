#import "SovereignRules.h"

// ============================================================================
// Sovereign rules: wiring only. There is nothing to hook: the core's feed filter
// asks every rule about every For You video, in the list and again on screen.
//
// Read from TikTok, all checked in 48.3.0 (property type in brackets):
//   AWEAwemeModel  itemID descriptionString descriptionLanguage [NSString]
//                  createTime [NSNumber, seconds]  author  music  textExtras
//   AWEUserModel   customID nickname userID [NSString]  followStatus [q]
//                  -following is followStatus == 1 || followStatus == 2. The JSON
//                  values are -1 unknown, 0 none, 1 following, 2 friends, 4 requested
//   AWEMusicModel  musicID musicName authorName [NSString]
//   AWEAwemeTextExtraModel  hashtagName [NSString]
//   AWEVideoModel  interestSelectionTags [a list of NSString]: the topics. On 10 of the
//                  first 13 videos looked at, so a video may well have none
//   AWENewFeedTableViewController  -currentAweme -dataController -scrollToNextVideo
// ============================================================================

%ctor {
	[SovereignRules install];
}
