// What TikTok logs, with a made-up quarter of an hour: the kinds, names and shapes of
// real entries, other values.
#import "../src/SovereignLog.h"
#import "../src/SovereignCore.h"
#import "../src/Settings/SovHomeUI.h"

static UIViewController *sovInNav(NSArray<UIViewController *> *stack) {
    UINavigationController *nav = sovNav(stack[0]);
    stack[0].navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nil action:nil];
    for (NSUInteger i = 1; i < stack.count; i++) [nav pushViewController:stack[i] animated:NO];
    return nav;
}
static NSDictionary *sovPlayed(int ms, int length, double guess) {
    return @{@"duration": @(ms).stringValue, @"video_duration": @(length), @"percentage": @((double)ms / length), @"loop": @(ms / length), @"author_id": @"7139000000000000005", @"aweme_id": @"7714000000000000010",
             @"group_id": @"7714000000000000010", @"music_id": @"7714000000000000011", @"enter_from": @"homepage_hot", @"previous_page": @"homepage_hot", @"country_name": @"US", @"earphone_status": @1, @"start_volumn_value": @"0.65",
             @"end_volumn_value": @"0.65", @"volume_status": @"off", @"hashtag_name": @"pasta,cooking,dinner", @"hashtag_id": @"1667427454767109,22484469,77232822", @"is_ad": @0, @"is_ecom": @0, @"is_follow": @NO, @"follow_status": @0,
             @"caption_length": @391, @"description_length": @392, @"request_id": @"2026122719000000000000000000000003", @"session_position": @3, @"is_paid_partnership": @0, @"is_background": @0, @"is_casting": @NO, @"casting_session_id": @"",
             @"camera_use_function": @"high_quality_upload,select_music,text", @"a11y_setting_params": @"{\"common_dark_display\":true,\"ios_video_autoplay\":true}", @"repost_uid_str": @"6774000000000000002",
             @"publish_consume_interval": @9269580.7, @"search_keyword": @"", @"nearby_video": @"", @"story_collection_id": @"", @"log_pb": @{@"impr_id": @"2026122719000000000000000000000003"},
             @"preload": [NSString stringWithFormat:@"{\"staytime_ds\":%.3f,\"finish\":0.218,\"skip\":0.466,\"click_comment\":0.163,\"share_in\":0.026,\"head\":0.0019,\"follow\":0.00016,\"comment\":0.00002,\"dislike\":0.0001}", guess]};
}
static SovereignLog *sovLogSample(BOOL held) {
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:@"sample-log.plist"];
    NSMutableArray *days = [NSMutableArray array];
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyy-MM-dd";
    int counts[] = {5210, 9120, 0, 12873, 7466, 3015, 8234, 10411};
    for (int i = 8; i > 0; i--) if (counts[i - 1]) [days addObject:@{@"day": [f stringFromDate:[NSDate dateWithTimeIntervalSinceNow:-86400.0 * i]], @"entries": @(counts[i - 1]), @"typical": @(52 + i), @"batches": @(counts[i - 1] / 190), @"held": @(held && i < 3 ? counts[i - 1] - 41 : 0)}];
    [@{@"days": days} writeToFile:file atomically:YES];
    SovereignLog *log = [[SovereignLog alloc] initWithFile:file];
    double now = CFAbsoluteTimeGetCurrent();
    SovLogFate fate = held ? SovLogHeld : SovLogPassedOn;
    void (^add)(NSString *, NSDictionary *, double) = ^(NSString *name, NSDictionary *said, double ago) { [log note:name said:said fate:[name containsString:@"session"] ? SovLogPassedOn : fate when:now - ago]; };
    NSArray *who = @[@"@slowwoodshop", @"@noodle.nook", @"@trainspotter_eli", @"@catnamedgerald", @"@bakewithjo", @"@nightskydaily"];
    for (int v = 0; v < 14; v++) {
        double ago = (14 - v) * 23 - 14;
        [log video:@(v).stringValue who:who[v % 6] when:now - ago];
        add(@"video_show", @{@"order": @(v + 1), @"author_id": @"7139000000000000005"}, ago);
        add(@"video_play", @{@"play_num_current_session": @(v + 1), @"play_num_all": @(19786 + v)}, ago);
        for (int i = 0; i < 18; i++) add(@"geckosdk_resource_access", @{@"access_key": @"9f2c", @"channel": @"search_lynx"}, ago - i * 0.1);
        for (NSString *k in @[@"tt_ad_feature_center", @"tt_ad_pitaya_rerank_trace", @"feed_video_container", @"avatar_show", @"nickname_show", @"video_title_show", @"music_title_show", @"nxet_app_perf", @"ci_sorted_list_consume_latency", @"prf_prewarm_task_result"])
            add(k, @{@"feature_key": @"last_ad_show_time_stamp", @"duration": @0.5}, ago - 2);
        add(@"trending_words_show", @{@"words_content": @[@"hand cut dovetails", @"carbonara without cream", @"night trains europe"][v % 3]}, ago - 3);
        if (v % 5 == 1) add(@"perf_feed_response", @{@"recent_video_playtime": @"12212222", @"recent_video_type": @"11111121", @"internet_speed": @5208}, ago - 4);
        if (v % 7 == 5) add(@"tt_ad_feature_upload", @{@"content": @"{\"cl_is_wifi\": 1, \"cnt_video_click_comment_button_7d\": 258, \"cnt_ad_show_1m\": 5, \"x\": 1}"}, ago - 5);
        if (v == 12) add(@"nxet_page_stay", @{@"nxet_duration": @6007, @"nxet_undefined_xpath": @"TTKTabBarController.SovHomeGroupScreen.UIView.UITableView"}, ago - 9);
        if (v < 13) {
            add(@"play_session_events", @{@"audio_route": @"BluetoothA2DPOutput", @"access": @"wifi"}, ago - 21);
            add(@"play_time", sovPlayed(4200 + 3700 * (v * 5 % 7), 65113, 8.8 + v * 2.3), ago - 22);
        }
    }
    [log note:@"tt_ad_feature_center" said:@{@"feature_key": @"last_ad_show_time_stamp"} fate:SovLogDropped when:now - 3];
    NSDictionary *hosts = @{@"https://log-va.tiktokv.com/service/2/app_log/": @21, @"https://log-dr.tiktokv.com/service/2/app_log_forward/": @9, @"https://mon.tiktokv.com/monitor/collect/batch/": @26, @"https://api-va.tiktokv.com/aweme/v2/feed/": @64,
                            @"https://p16-common-sign.tiktokcdn-us.com/a": @112, @"https://p19-common-sign.tiktokcdn-us.com/a": @87, @"https://gecko-va.tiktokv.com/src/server/v5/package": @11, @"https://search.tiktokv.com/aweme/v1/search/": @3,
                            @"https://webcast-va.tiktokv.com/webcast/feed/push/": @2, @"https://im-va.tiktokv.com/v1/x": @1, @"https://lf16-effectcdn-us.tiktokcdn-us.com/obj/x": @2};
    for (NSString *h in hosts) for (int i = 0; i < [hosts[h] intValue]; i++) [log request:h when:now];
    return log;
}
static void sovOn(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; }
static void sovUsual(void) { sovOn(SovLogOn, YES); sovOn(@"sov_eventPipeDrop", NO); }

@interface SovLogScreen (SovPreview) @end
@implementation SovLogScreen (SovPreview)
+ (void)sovPrepare { sovUsual(); }
+ (NSNumber *)sovTakes { return @2; }
+ (UIViewController *)sovPreview { return sovInNav(@[[[self alloc] initWithLog:sovLogSample(NO)]]); }
@end

#define LOGSCREEN(name, setup, vc) @interface name : NSObject @end @implementation name \
    + (void)sovPrepare { sovUsual(); setup; } + (NSNumber *)sovTakes { return @2; } \
    + (UIViewController *)sovPreview { return vc; } @end

static SovLogScreen *sovAll(SovLogScreen *s) {
    [s loadViewIfNeeded];
    UISegmentedControl *which = [s valueForKey:@"which"];
    which.selectedSegmentIndex = 1;
    return s;
}
static SovLogScreen *sovDown(SovLogScreen *s, SovereignLog *log) {      // scrolled, while more comes in
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [s.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:3] atScrollPosition:UITableViewScrollPositionTop animated:NO];
        for (int i = 0; i < 12; i++) [log note:@"video_pause" said:nil fate:SovLogPassedOn when:CFAbsoluteTimeGetCurrent()];
    });
    return s;
}
static SovLogEntry *sovFind(NSString *name, BOOL held) {
    for (SovLogEntry *e in [sovLogSample(held) nowAtOnce].entries) if ([e.name isEqual:name]) return e;
    return nil;
}
LOGSCREEN(SovLogEverything, , sovInNav(@[sovAll([[SovLogScreen alloc] initWithLog:sovLogSample(NO)])]))
LOGSCREEN(SovLogHeldBack, sovOn(@"sov_eventPipeDrop", YES), sovInNav(@[[[SovLogScreen alloc] initWithLog:sovLogSample(YES)]]))
LOGSCREEN(SovLogOffAndEmpty, sovOn(SovLogOn, NO), sovInNav(@[[[SovLogScreen alloc] initWithLog:[[SovereignLog alloc] initWithFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"none.plist"]]]]))
@interface SovLogScrolled : NSObject @end
@implementation SovLogScrolled
+ (void)sovPrepare { sovUsual(); }
+ (NSNumber *)sovTakes { return @3; }
+ (UIViewController *)sovPreview { SovereignLog *log = sovLogSample(NO); return sovInNav(@[sovDown([[SovLogScreen alloc] initWithLog:log], log)]); }
@end
LOGSCREEN(SovLogPlayTime, , sovInNav(@[[UIViewController new], [[SovLogEntryScreen alloc] initWithEntry:sovFind(@"play_time", NO)]]))
LOGSCREEN(SovLogNoWords, , sovInNav(@[[UIViewController new], [[SovLogEntryScreen alloc] initWithEntry:sovFind(@"geckosdk_resource_access", YES)]]))
LOGSCREEN(SovLogKinds, , sovInNav(@[[UIViewController new], [[SovLogKindsScreen alloc] initWithDay:[sovLogSample(NO) nowAtOnce].today]]))
LOGSCREEN(SovLogServers, , sovInNav(@[[UIViewController new], [[SovLogServersScreen alloc] initWithDay:[sovLogSample(NO) nowAtOnce].today]]))
LOGSCREEN(SovLogDays, , sovInNav(@[[UIViewController new], [[SovLogDaysScreen alloc] initWithNow:[sovLogSample(YES) nowAtOnce]]]))
LOGSCREEN(SovLogInSettings, [SovereignLog install], sovInNav(@[[UIViewController new], [[SovHomeGroupScreen alloc] initWithGroup:@"Privacy"]]))
