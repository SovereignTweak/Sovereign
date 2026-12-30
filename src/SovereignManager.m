#import "SovereignManager.h"

static NSUserDefaults *ud(void) { return [NSUserDefaults standardUserDefaults]; }

static NSArray<NSString *> *lowerList(NSString *csv) {
    if (![csv isKindOfClass:[NSString class]] || csv.length == 0) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *raw in [csv componentsSeparatedByString:@","]) {
        NSString *t = [[raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        if (t.length) [out addObject:t];
    }
    return out;
}

@implementation SovereignManager

+ (BOOL)on:(NSString *)key {
    static NSSet *selling;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ selling = [NSSet setWithObjects:@"sov_killAnchors", @"sov_killProductAnchors", @"sov_killAddToCart", @"sov_killShopCard", nil]; });
    // "Only ads" is for finding something: then the products, their links and their buttons are what somebody came for.
    if ([selling containsObject:key] && [ud() boolForKey:@"sov_onlyAds"]) return NO;
    return [ud() boolForKey:key];
}

#pragma mark - Pillar 1
// Driven by the single, familiar "Hide Ads" toggle so one switch kills every
// ad surface (in-feed + splash + comment + trackers). Unified, not parallel.
+ (BOOL)killAds { return [ud() boolForKey:@"sov_ads"]; }
+ (BOOL)killAdTracking { return [ud() boolForKey:@"sov_ads"]; }

#pragma mark - Pillar 2
+ (BOOL)feedFilterEnabled { return [ud() boolForKey:@"sov_feed_filter"]; }
+ (NSArray<NSString *> *)keywordBlocklist { return lowerList([ud() stringForKey:@"sov_kw_block"]); }
+ (NSArray<NSString *> *)creatorBlocklist { return lowerList([ud() stringForKey:@"sov_creator_block"]); }
+ (NSArray<NSString *> *)hashtagBlocklist { return lowerList([ud() stringForKey:@"sov_hashtag_block"]); }
+ (NSInteger)minDurationSec { return [ud() integerForKey:@"sov_min_dur"]; }
+ (NSInteger)maxDurationSec { return [ud() integerForKey:@"sov_max_dur"]; }
+ (BOOL)dropPhotoPosts { return [ud() boolForKey:@"sov_drop_photos"]; }
+ (BOOL)dedupeSeen { return [ud() boolForKey:@"sov_dedupe"]; }
+ (BOOL)forceFollowingFeed { return [ud() boolForKey:@"sov_following_feed"]; }
+ (BOOL)ghostMode { return [ud() boolForKey:@"sov_ghost"]; }

+ (void)setKeywordBlocklistFromString:(NSString *)csv { [ud() setObject:(csv ?: @"") forKey:@"sov_kw_block"]; }
+ (void)setCreatorBlocklistFromString:(NSString *)csv { [ud() setObject:(csv ?: @"") forKey:@"sov_creator_block"]; }
+ (void)setHashtagBlocklistFromString:(NSString *)csv { [ud() setObject:(csv ?: @"") forKey:@"sov_hashtag_block"]; }
+ (NSString *)keywordBlocklistString { return [ud() stringForKey:@"sov_kw_block"] ?: @""; }
+ (NSString *)creatorBlocklistString { return [ud() stringForKey:@"sov_creator_block"] ?: @""; }
+ (NSString *)hashtagBlocklistString { return [ud() stringForKey:@"sov_hashtag_block"] ?: @""; }

// Seen set: the most recent 4000 ids, in memory and saved a moment later. Pages are
// filtered on TikTok's threads while the video on screen is marked on the main one.
+ (NSMutableOrderedSet *)seenSet {   // inside @synchronized only
    static NSMutableOrderedSet *set;
    if (!set) set = [NSMutableOrderedSet orderedSetWithArray:[ud() arrayForKey:@"sov_seen_ids"] ?: @[]];
    return set;
}
+ (BOOL)hasSeenAwemeId:(NSString *)awemeId {
    if (awemeId.length == 0) return NO;
    @synchronized (self) { return [[self seenSet] containsObject:awemeId]; }
}
// Skipped a moment after it came up: that one has not been seen.
+ (void)forgetSeenAwemeId:(NSString *)awemeId {
    if (awemeId.length) @synchronized (self) { [[self seenSet] removeObject:awemeId]; }
}
+ (void)markSeenAwemeId:(NSString *)awemeId {
    if (awemeId.length == 0) return;
    static BOOL saving;
    @synchronized (self) {
        NSMutableOrderedSet *set = [self seenSet];
        [set addObject:awemeId];
        while (set.count > 4000) [set removeObjectAtIndex:0];
        if (saving) return;
        saving = YES;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *ids;
        @synchronized (self) { ids = [NSArray arrayWithArray:[self seenSet].array]; saving = NO; }
        [ud() setObject:ids forKey:@"sov_seen_ids"];
    });
}

#pragma mark - Pillar 3
+ (BOOL)grayscale { return [ud() boolForKey:@"sov_grayscale"]; }
+ (BOOL)hideVanityCounts { return [ud() boolForKey:@"sov_hide_counts"]; }

+ (NSInteger)videosThisSession { return [ud() integerForKey:@"sov_vids_session"]; }
+ (void)incrementVideosThisSession { [ud() setInteger:[self videosThisSession] + 1 forKey:@"sov_vids_session"]; }
+ (void)resetSession { [ud() setInteger:0 forKey:@"sov_vids_session"]; }
+ (NSInteger)videosToday {
    NSString *today = [self todayKey];
    if (![[ud() stringForKey:@"sov_today_stamp"] isEqualToString:today]) {
        [ud() setObject:today forKey:@"sov_today_stamp"];
        [ud() setInteger:0 forKey:@"sov_vids_today"];
    }
    return [ud() integerForKey:@"sov_vids_today"];
}
+ (void)incrementVideosToday {
    NSInteger v = [self videosToday]; // rolls the day if needed
    [ud() setInteger:v + 1 forKey:@"sov_vids_today"];
}
+ (NSString *)todayKey {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyy-MM-dd";
    return [f stringFromDate:[NSDate date]];
}

#pragma mark - Pillar 4
+ (BOOL)forceHDDownload { return [ud() boolForKey:@"sov_hd_download"]; }

#pragma mark - defaults
+ (void)registerDefaults {
    // Defaults, chosen deliberately (2026-08-23):
    //   ON  = fixes a real bug, or removes advertising / third-party telemetry
    //         at no functional cost.
    //   OFF = changes how the app behaves for you (wellbeing, capture, social
    //         visibility), costs battery/data, or carries detection risk.
    [ud() registerDefaults:@{
        // --- ads & commerce (all pure ad surfaces) ------------------------
        @"sov_ads": @YES,
        @"sov_saveButton": @YES, @"sov_progressBar": @YES, @"sov_savePictures": @YES, @"sov_copyBios": @YES, @"sov_longBio": @YES, @"sov_longComments": @YES,
        @"sov_onlyAds": @NO,
        @"sov_killShopCard": @YES,
        // Diagnostics gesture: off until you want it.
        @"sov_inspector": @NO,
        // On by default only in a diagnostic build (make DIAG=1).
#ifdef SOV_DIAG
        @"sov_recorder": @YES,
#else
        @"sov_recorder": @NO,
#endif
        @"sov_killAnchors": @YES,
        @"sov_killPlaces": @YES,
        @"sov_skipShopVideos": @YES,
        @"sov_dropDisguised": @YES,
        @"sov_dropPromoText": @YES,
        @"sov_dropLiveShop": @YES,
        @"sov_killFeedSearchBar": @YES,
        @"sov_killShopTab": @YES,
        @"sov_killProductAnchors": @YES,
        @"sov_killSearchAds": @YES,
        @"sov_skipTopViewAds": @YES,
        @"sov_noPersonalizedAds": @YES,
        @"sov_silenceOMSDK": @YES,
        @"sov_killLiveShopping": @YES,
        // OFF: whoever got as far as the button wants it to work.
        @"sov_killAddToCart": @NO,
        @"sov_killEcomStickers": @YES,
        @"sov_commentAdExcision": @YES,
        // OFF: also blocks Amber Alert cards.
        @"sov_killFeedCards": @NO,

        // --- third-party telemetry (no functional loss) -------------------
        @"sov_idfaZero": @YES,
        @"sov_adBeaconBlock": @YES,
        @"sov_appsflyerFirewall": @YES,
        @"sov_contactsBlock": @YES,
        // OFF: these break real features (paste, Nearby, gyro effects) or trip
        // anti-tamper / the watch-history fix.
        @"sov_pasteboardBlock": @NO,
        @"sov_locationStarve": @NO,
        @"sov_motionFreeze": @NO,
        @"sov_heimdallrStub": @NO,
        @"sov_eventPipeDrop": @NO,
        @"sov_ghost": @NO,

        // --- media --------------------------------------------------------
        @"sov_bg_audio": @YES,
        // --- finished by TikTok, switched off by its server (SovereignSwitches.x)
        @"sov_comeBack": @YES,
        @"sov_resumeMore": @YES,
        @"sov_notInterested": @YES,
        @"sov_noTako": @YES,
        @"sov_noCommentSearch": @YES,
        @"sov_noSurveys": @YES,
        @"sov_noPushNag": @YES,
        // OFF: another look, and TikTok itself gives it to few people (SovereignGlass.h).
        @"sov_glassBar": @NO, @"sov_glassMenus": @NO,
        @"sov_hd_download": @YES,
        // OFF: cost data or battery rather than being a straight win.
        @"sov_forceMaxQuality": @NO,
        @"sov_superResolution": @NO,
        @"sov_forceHDR": @NO,

        // --- feed filters: yours to configure -----------------------------
        @"sov_feed_filter": @NO,
        @"sov_drop_photos": @NO,
        @"sov_drop_ai": @NO,
        @"sov_noHoldRepost": @YES,
        @"sov_dedupe": @YES,
        @"sov_noLive": @YES,
        @"sov_noStrangerInjection": @YES,
        @"sov_noAccountPages": @YES,
        @"sov_noWatermark": @YES,
        // --- one-time bubbles and tours, on by default since 2.0 ----------
        @"sov_killBubbles": @YES,
        @"sov_killGuides": @YES,
        @"sov_following_feed": @NO,

        // --- wellbeing: a personal choice, never forced -------------------
        @"sov_grayscale": @NO,
        @"sov_hide_counts": @NO,
    }];
}

@end
