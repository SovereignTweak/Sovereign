// "Experiments on you" with believable values. Each class here is a name for tests/shot.sh.
//   ExpFront  ExpFirst  ExpSame  ExpChanged  ExpDays  ExpArea  ExpSearch  ExpKnown  ExpInside  ExpStopped  ExpUpdate  ExpNothing  ExpLarge
#import "../src/SovereignExperiments.h"
#import "../src/Settings/SovHomeScreen.h"

static NSDictionary *monday(void) {
    NSMutableDictionary *d = [@{
        @"comment_suggested_search": @0, @"tako_entrance_hide_feed": @NO, @"dislike_to_main_area": @0, @"expose_repost_button": @0, @"background_play_enable": @0,
        @"hidden_engagement_count_status": @0, @"search_should_hide_engagement_data": @YES, @"offline_mode_expire_interval_hour_settings": @168, @"friend_tab_red_dot_with_polling": @YES, @"fyp_auto_scroll": @1,
        @"low_active_survey": @{@"ab_group": @3, @"is_enable": @YES, @"max_skip_count": @5, @"min_vv_interval": @8, @"ratio": @0.25},
        @"refresh_recovery_config": @{@"background_expire_time_insecond": @10800, @"enable_background_exit_recovery": @1, @"enable_refresh_scrolltocancel": @1},
        @"feed_play_progress_continue_config": @{@"enable": @YES, @"duration": @59999, @"playback": @30000, @"maxcount": @16, @"event_type_list": @[@"homepage_hot", @"others_homepage", @"landscape_mode"]},
        @"location_popup_config": @{@"business": @"ttshop", @"region_source": @"uid", @"scenes": @[@{@"scene": @"ship_address", @"show_open_settings": @1, @"open_settings_text": @"Open your device settings and go to Location"}, @{@"scene": @"query", @"show_open_settings": @0}], @"interval_ms": @86400000},
        @"comment_time_sort": @{@"entrance_style": @2, @"feature_enable": @YES}, @"comment_ai_chat_enable": @NO, @"tt_friends_red_dot_reverse_strategy": @2, @"search_ad_gap_outflow_min_gap": @4, @"live_preview_hang_v2": @1,
        @"im_expand_read_receipt_to_group_chat": @2, @"pip_mode": @5, @"poi_enable_using_feed": @YES, @"favorite_tab_reorder": @YES, @"inbox_skylight_story_total_cache_load_delay": @0.5,
        @"studio_max_size_zst_compressed_package": @5000000, @"prf_opt_volume": @1, @"roma_global_dynamic_params": @"base", @"common_log_id": @"2026122719000000000000000000000001",
    } mutableCopy];
    NSArray *first = @[@"feed", @"comment", @"search", @"live", @"ec", @"brand_ad", @"tako", @"im", @"pns", @"profile", @"ttplayer", @"effect_config_ve", @"perf", @"roma"], *last = @[@"preload_v2", @"layout_fix_enabled", @"cache_size", @"guide_style", @"panel_config", @"retry_delay_ms"];
    for (int i = 0; i < 9000; i++) d[[NSString stringWithFormat:@"%@_%@_%d", first[i % 14 < 4 ? i % 14 : i % 3 ? 11 : i % 14], last[i % 6], i]] = i % 6 == 4 ? (id)@{@"enable": @YES, @"count": @(i)} : i % 6 == 1 ? (id)@(i % 4 > 0) : @(i);
    return d;
}
static NSDictionary *change(NSDictionary *d, NSDictionary *more) { NSMutableDictionary *m = [d mutableCopy]; for (NSString *k in more) { if (more[k] == NSNull.null) [m removeObjectForKey:k]; else m[k] = more[k]; } return m; }

static NSDictionary *server;
static NSString *version = @"48.3.0";
static NSDate *now;
static SovereignExperiments *source(void) {
    SovereignExperiments *x = [[SovereignExperiments alloc] initWithFolder:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] read:^{ return server; }];
    x.clock = ^{ return now; };
    x.version = ^{ return version; };
    return x;
}
// Looked at on Tuesday, a few quiet days, and now it is Sunday.
static SovereignExperiments *week(BOOL updated) {
    now = [NSDate dateWithTimeIntervalSince1970:1797950460];
    server = monday();
    SovereignExperiments *x = source();
    void (^visit)(void) = ^{ [x look:^(SovExperimentLook *_) {}]; [x wait]; };
    visit();
    now = [now dateByAddingTimeInterval:2 * 86400];
    server = change(server, @{@"comment_suggested_search": @3, @"comment_ai_chat_enable": @YES, @"feed_new_seek_bar_style": @2, @"favorite_tab_reorder": NSNull.null, @"live_top_gifter_cold_start_strategy": @1});
    [x compareIfDue]; [x wait];
    now = [now dateByAddingTimeInterval:2 * 86400];
    server = change(server, @{@"low_active_survey": @{@"ab_group": @3, @"is_enable": @YES, @"max_skip_count": @5, @"min_vv_interval": @5, @"ratio": @0.5}, @"search_ad_gap_outflow_min_gap": @3, @"tt_friends_red_dot_reverse_strategy": @0,
        @"poi_enable_using_feed": NSNull.null, @"show_password_on_login": @YES, @"studio_max_size_zst_compressed_package": @8000000, @"tako_quick_mention_threshold": @4, @"im_group_shot_feature_enabled": @YES,
        @"location_popup_config": @{@"business": @"ttshop", @"region_source": @"uid", @"scenes": @[@{@"scene": @"ship_address", @"show_open_settings": @1, @"open_settings_text": @"Allow location to see what is near you"}, @{@"scene": @"query", @"show_open_settings": @1}], @"interval_ms": @172800000}});
    if (updated) version = @"48.4.0";
    [x compareIfDue]; [x wait];
    now = [now dateByAddingTimeInterval:86400 + 3600 * 3];
    return x;
}
static UINavigationController *shown(SovereignExperiments *x) {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[SovHomeScreen new]];
    nav.navigationBar.prefersLargeTitles = YES;
    [nav pushViewController:[[SovExperimentsScreen alloc] initWithSource:x] animated:NO];
    return nav;
}
static void after(double s, dispatch_block_t b) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), b); }
// Opens the first row with this title on the screen in front, and so on down.
static void walk(UINavigationController *nav, NSArray<NSString *> *titles, NSUInteger at) {
    if (at >= titles.count) return;
    after(at ? 0.3 : 2.2, ^{
        SovHomeList *top = (SovHomeList *)nav.topViewController;
        [top loadViewIfNeeded];
        for (NSDictionary *s in top.sections) for (NSDictionary *r in s[@"rows"]) {
            UIViewController *(^push)(void) = r[@"push"];
            if (!push || !([titles[at] isEqual:@"card"] ? r[@"cell"] != nil : [r[@"title"] isEqual:titles[at]])) continue;
            [nav pushViewController:push() animated:NO];
            walk(nav, titles, at + 1);
            return;
        }
        NSLog(@"no row called %@", titles[at]);
    });
}
#define SHOW(name, make, ...) @interface name : NSObject @end @implementation name \
+ (NSNumber *)sovTakes { return @4.5; } \
+ (UIViewController *)sovPreview { UINavigationController *nav = shown(make); walk(nav, @[__VA_ARGS__], 0); return nav; } @end
static SovereignExperiments *first(void) { now = [NSDate date]; server = monday(); return source(); }
static SovereignExperiments *same(void) { SovereignExperiments *x = first(); [x look:^(SovExperimentLook *_) {}]; [x wait]; now = [now dateByAddingTimeInterval:86400]; return x; }
static SovereignExperiments *nothing(void) { server = nil; return source(); }
SHOW(ExpFront, week(NO))
SHOW(ExpFirst, first())
SHOW(ExpSame, same())
SHOW(ExpNothing, nothing())
SHOW(ExpUpdate, week(YES))
SHOW(ExpChanged, week(NO), @"card")
SHOW(ExpDays, week(NO), @"Day by day")
SHOW(ExpArea, week(NO), @"Feed")
SHOW(ExpKnown, week(NO), @"Questions about videos")
SHOW(ExpInside, week(NO), @"card", @"Location popup config")
SHOW(ExpStopped, week(NO), @"card", @"Favorite tab reorder")

static UINavigationController *at(UINavigationController *nav, CGFloat part) {
    after(3, ^{ UITableView *t = [(SovHomeList *)nav.topViewController tableView]; [t setContentOffset:CGPointMake(0, (t.contentSize.height - t.bounds.size.height + t.adjustedContentInset.bottom) * part)]; });
    return nav;
}
@interface ExpFrontEnd : NSObject @end
@implementation ExpFrontEnd
+ (NSNumber *)sovTakes { return @4.5; }
+ (UIViewController *)sovPreview { return at(shown(week(NO)), 1); }
@end
@interface ExpFrontMiddle : NSObject @end
@implementation ExpFrontMiddle
+ (NSNumber *)sovTakes { return @4.5; }
+ (UIViewController *)sovPreview { return at(shown(week(NO)), 0.5); }
@end
@interface ExpSearch : NSObject @end
@implementation ExpSearch
+ (NSNumber *)sovTakes { return @4.5; }
+ (UIViewController *)sovPreview {
    UINavigationController *nav = shown(week(NO));
    after(2.4, ^{ UISearchController *s = nav.topViewController.navigationItem.searchController; s.searchBar.text = @"red dot"; [s.searchResultsUpdater updateSearchResultsForSearchController:s]; });
    return nav;
}
@end
@interface ExpLarge : NSObject @end
@implementation ExpLarge
+ (NSNumber *)sovTakes { return @4.5; }
+ (UIViewController *)sovPreview {
    UINavigationController *nav = shown(week(NO));
    if (@available(iOS 17, *)) nav.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return nav;
}
@end
