// Settings that used to have other names: Sovereign's own from before 2.0, and those of
// BHTikTok++ and BHTikTok. Whoever comes from there keeps what they had set. The old ones stay
// as they are, so that nobody loses anything by going back.
#import <Foundation/Foundation.h>

NSDictionary<NSString *, NSString *> *SovOldNames(void) {         // old: new. Also for old backups
    return @{
        @"hide_ads": @"sov_ads", @"download_button": @"sov_saveButton", @"share_sheet": @"sov_saveToShare", @"remove_watermark": @"sov_noWatermark",
        @"remove_elements_button": @"sov_eyeButton", @"upload_region": @"sov_postedFlag", @"auto_play": @"sov_nextByItself", @"stop_play": @"sov_loopKiller",
        @"show_porgress_bar": @"sov_progressBar", @"show_username": @"sov_handles", @"pull_to_refresh": @"sov_noPullRefresh",
        @"disable_unsensitive": @"sov_showCovered", @"disable_warnings": @"sov_noWarnings", @"disable_live": @"sov_noLive",
        @"skip_recommnedations": @"sov_noAccountPages", @"like_confirm": @"sov_askLike", @"like_comment_confirm": @"sov_askCommentLike",
        @"dislike_comment_confirm": @"sov_askCommentDislike", @"follow_confirm": @"sov_askFollow", @"save_profile": @"sov_savePictures",
        @"copy_profile_information": @"sov_copyBios", @"uploaded_videos": @"sov_howManyVideos", @"openInBrowser": @"sov_ownBrowser",
        @"en_region": @"sov_regionOn", @"region": @"sov_region", @"playback_en": @"sov_oneSpeed", @"playback_speed": @"sov_oneSpeedRate",
        @"en_livefunc": @"sov_liveButton", @"live_action": @"sov_liveButtonOpens", @"video_like_count": @"sov_thumbLikes",
        @"video_upload_date": @"sov_thumbDates", @"extended_bio": @"sov_longBio", @"extendedComment": @"sov_longComments", @"upload_hd": @"sov_postHD", @"padlock": @"sov_lock",
    };
}

// Before every other constructor: nothing has read a setting yet, and nothing is registered, so
// what is there is what somebody chose.
__attribute__((constructor(101))) void SovMoveSettings(void) {
    @autoreleasepool {
        NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
        if ([ud integerForKey:@"sov_moved"] >= 1) return;
        [SovOldNames() enumerateKeysAndObjectsUsingBlock:^(NSString *old, NSString *new, BOOL *stop) {
            id had = [ud objectForKey:old];
            if (!had) return;
            // "Play once" had two names. Either of them on is on.
            if (![ud objectForKey:new] || ([had isEqual:@YES] && [new isEqual:@"sov_loopKiller"])) [ud setObject:had forKey:new];
            [ud setBool:YES forKey:@"sov_hadBefore"];
        }];
        if ([ud objectForKey:@"SovereignFirstRun"]) [ud setBool:YES forKey:@"sov_hadBefore"];
        [ud setInteger:1 forKey:@"sov_moved"];
    }
}
