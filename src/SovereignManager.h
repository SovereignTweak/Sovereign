// What is switched on, and the few numbers and lists that everything shares. Every key starts
// with "sov_"; SovereignMove.m brings settings along that used to have other names.
#import <Foundation/Foundation.h>

@interface SovereignManager : NSObject

// --- Pillar 1: ad + telemetry kill ---
+ (BOOL)killAds;          // master ad kill (splash, comment, playable, in-feed)
+ (BOOL)killAdTracking;   // no-op OMSDK / ad trackers

// --- Pillar 2: feed sovereignty ---
+ (BOOL)feedFilterEnabled;
+ (NSArray<NSString *> *)keywordBlocklist;   // lowercased substrings matched against desc
+ (NSArray<NSString *> *)creatorBlocklist;   // lowercased uniqueIds / nicknames
+ (NSArray<NSString *> *)hashtagBlocklist;   // lowercased hashtag names
+ (NSInteger)minDurationSec;                 // 0 = no minimum
+ (NSInteger)maxDurationSec;                 // 0 = no maximum
+ (BOOL)dropPhotoPosts;
+ (BOOL)dedupeSeen;
+ (BOOL)forceFollowingFeed;   // experimental
+ (BOOL)ghostMode;            // experimental: starve watch-time telemetry

// blocklist mutation (used by settings UI)
+ (void)setKeywordBlocklistFromString:(NSString *)csv;
+ (void)setCreatorBlocklistFromString:(NSString *)csv;
+ (void)setHashtagBlocklistFromString:(NSString *)csv;
+ (NSString *)keywordBlocklistString;
+ (NSString *)creatorBlocklistString;
+ (NSString *)hashtagBlocklistString;

// seen-video set
+ (BOOL)hasSeenAwemeId:(NSString *)awemeId;
+ (void)markSeenAwemeId:(NSString *)awemeId;
+ (void)forgetSeenAwemeId:(NSString *)awemeId;

// --- Pillar 3: wellbeing ---
+ (BOOL)grayscale;
+ (BOOL)hideVanityCounts;

// usage counters (honest local stats)
+ (NSInteger)videosThisSession;
+ (void)incrementVideosThisSession;
+ (void)resetSession;
+ (NSInteger)videosToday;
+ (void)incrementVideosToday;

// --- Pillar 4: power media ---
+ (BOOL)forceHDDownload;

// generic toggle accessor for the expanded feature set (all sov_* keys)
+ (BOOL)on:(NSString *)key;


// registers sane defaults (called from %ctor)
+ (void)registerDefaults;

@end
