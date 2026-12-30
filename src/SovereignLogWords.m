// What the entries mean. Every sentence here was written from the names and values that
// went with the entry in the map of 48.3.0 (370 kinds, re/atlas.py event <name>), and
// the unit of a time from comparing it with the length of the video or with another
// clock in the same map. Where only the name says what something is for, so does the line.
#import "SovereignLog.h"
#import "SovereignCore.h"

NSString *SovLogCount(NSInteger n) {
    return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle];
}

#pragma mark - Kinds

@implementation SovLogKind

// name, group, title, line. A small letter: how the app runs, not what you do.
//   W watching  P pages  C comments  O people  S search  A ads  N notifications  F your phone  f the app itself
static NSArray<NSArray<NSString *> *> *sovWords(void) {
    return @[
    // Watching
    @[@"play_time", @"W", @"How long you stayed on a video", @"When you leave a video, TikTok writes down how long it played, how loud it was, how often it looped, and how long TikTok expected you to watch."],
    @[@"video_play", @"W", @"A video started", @"TikTok writes down which video it was, how many you\u2019ve played since you opened TikTok and in total, and how many likes and views it had."],
    @[@"video_play_finish", @"W", @"A video played to the end", @"TikTok writes down which video it was, who made it and which hashtags it had."],
    @[@"video_auto_replay", @"W", @"A video started over", @"The video reached the end while you were still watching."],
    @[@"video_skip", @"W", @"Counting your skips", @"TikTok writes down how many videos you skipped, now and before."],
    @[@"video_show", @"W", @"A video came on screen", @"TikTok writes down which video it was, and its place in your feed."],
    @[@"video_pause", @"W", @"You paused", @"TikTok writes down which video you paused."],
    @[@"post_stay_time", @"W", @"How long you stayed on a photo post", @"TikTok writes down how long the caption was, too, and how much of it you could see."],
    @[@"image_play_end", @"W", @"You left a photo post", @"TikTok writes down how long you looked at the first picture, and how fast the pictures loaded."],
    @[@"video_receive", @"w", @"A video was sent to you", @"TikTok\u2019s server sent your phone a video. You may never scroll to it."],
    @[@"perf_feed_response", @"W", @"TikTok asked for more videos", @"TikTok writes down how long that took, how many videos are left, your connection, and how you watched the last eight videos."],
    @[@"play_session_events", @"W", @"The diary of one video", @"TikTok takes hundreds of measurements while a video plays, like pauses to load, picture quality, volume, and whether the sound went to Bluetooth."],
    @[@"video_play_cla_related", @"w", @"Captions on a video", @"TikTok writes down the language of the captions, if you could see them, and if there was a translation."],
    @[@"debug_mandatory_login_decision_for_video_play", @"w", @"Should you be asked to log in?", @"TikTok checks this on every video, along with nearly everything it knows about the video."],
    @[@"first_video_play_volume", @"W", @"Your volume at the first video", @"TikTok writes down how loud your phone was, how loud it was when you last left TikTok, and if you had earphones in."],
    @[@"first_video_play_finish_volume", @"W", @"Your volume after the first video", @"This shows TikTok if you turned the volume up or down."],
    @[@"enter_music_detail", @"W", @"You opened a sound", @"TikTok writes down which sound it was, and which video you came from."],

    // Pages
    @[@"stay_time", @"P", @"How long you stayed on a page", @"TikTok writes down which page it was, how long you stayed, and which video you came from."],
    @[@"nxet_page_stay", @"P", @"How long a screen was open", @"This is a second timer for the same thing. It writes down the screen\u2019s name in the code, so it could include Sovereign\u2019s own screens."],
    @[@"btm_page_show_bd", @"P", @"You left a page", @"This is a third timer. It writes down when you got there, how long you stayed, and if you had come back to the page."],
    @[@"nxet_element_stay", @"P", @"How long something was in view", @"TikTok times single parts of a page, like a search result."],
    @[@"ttinfra_tab_exit", @"P", @"You left a tab", @"TikTok writes down how long you were on the tab, and where you went next."],
    @[@"enter_homepage_tab", @"P", @"You opened a tab", @"TikTok writes down which tab it was, and where you came from."],

    // Comments
    @[@"click_comment_button", @"C", @"You opened the comments", @"TikTok writes down which video it was, and how many seconds you had watched."],
    @[@"comment_stay_time", @"C", @"How long the comments were open", @"TikTok writes down which video you paused."],
    @[@"close_comment", @"C", @"You closed the comments", @"TikTok writes down how long the comments were open, and how far into the video you opened them."],
    @[@"view_comment", @"C", @"A comment came on screen", @"TikTok writes down which comment it was, who wrote it, and its place in the list."],
    @[@"comment_duration", @"C", @"How long a comment was on screen", @"TikTok writes one entry for each comment, with who wrote it, its likes, its length and its emoji."],
    @[@"single_comment_view_duration", @"C", @"How long you read a comment", @"This is a second count of the same thing, with one entry for each comment."],
    @[@"keyboard_open", @"C", @"The keyboard opened or closed", @"This happened while you were in the comments."],

    // People
    @[@"enter_other_profile", @"O", @"You opened a profile", @"TikTok writes down whose profile it was, and where you came from."],
    @[@"enter_personal_detail_backup", @"O", @"You opened a profile", @"This is a second entry for the same profile, with how many followers they have."],
    @[@"profile_exit", @"O", @"You left a profile", @"TikTok writes down whose profile it was, and how you left."],
    @[@"profile_tab_client_show", @"O", @"A video was in view on a profile", @"TikTok writes one entry for every video you scrolled past on the profile."],
    @[@"follow_recommend", @"O", @"An account was suggested to you", @"TikTok writes down who it was, their place in the list, and a code for how you\u2019re connected."],
    @[@"show_recommend_user_cell", @"O", @"A suggested account came on screen", @"TikTok writes down who it was, and their place in the list."],
    @[@"show_follow_back_button", @"O", @"You could follow someone back", @"TikTok writes down who it was, and where the button was."],
    @[@"click_more_button", @"O", @"You opened the share sheet", @"TikTok writes down which video you wanted to share."],
    @[@"share_head_show", @"O", @"A friend was in your share sheet", @"TikTok writes down who it was, their place in the list, if they\u2019re online, and why they were there: you follow them, or you send them a lot of videos."],
    @[@"internal_share_panel_available_user", @"O", @"How many people you could send to", @"TikTok writes down how many people you\u2019ve shared or chatted with lately, too."],
    @[@"activity_status_accuracy", @"O", @"Is a friend online?", @"TikTok writes down who it was, where TikTok showed it, and if they were online."],
    @[@"chat_show", @"O", @"A chat was in your inbox", @"TikTok writes down who the chat is with, if they\u2019re online, and how many messages you haven\u2019t read."],
    @[@"ttsocial_chat_cell_show", @"O", @"A chat was in view", @"TikTok writes down who the chat is with, its place in the list, and what kind of message came last."],
    @[@"story_show", @"O", @"A story was offered to you", @"TikTok writes down whose story it was, and if you had already seen it."],
    @[@"inbox_skylight_show", @"O", @"A story circle was in your inbox", @"TikTok writes down whose story it was, its place in the list, and if you had already seen it."],
    @[@"im_psp_action_result", @"O", @"Adding up who you interact with", @"From its name, this is a count of how you and your friends interact, kept on your phone."],

    // Search
    @[@"search", @"S", @"You searched", @"TikTok writes down your words, if you pasted them, how long TikTok had been open, and which video you were watching."],
    @[@"search_result_stay_time", @"S", @"How long you looked at results", @"TikTok writes down the words you searched for, too."],
    @[@"search_first_page_stay_time", @"S", @"How long you looked at the first results", @"TikTok writes down your words, too, and how you left the results."],
    @[@"search_result_show_video", @"S", @"A result came on screen", @"TikTok writes down which video it was, the words you searched for, and its place in the results."],
    @[@"trending_words_show", @"S", @"A search was suggested to you", @"TikTok writes down the suggested words, the video you were watching, and where the suggestion came from."],

    // Ads and what TikTok makes of you
    @[@"tt_ad_feature_upload", @"A", @"A summary of you, for ads", @"TikTok counts what you did, like how often you opened the comments in 7 days. It writes this down when it asks for more videos."],
    @[@"tt_ad_feature_center", @"a", @"When did you last see an ad?", @"TikTok looks up times it keeps on your phone, like when the last ad came up and went away."],
    @[@"tt_ad_pitaya_rerank_trace", @"a", @"Where should the next ad go?", @"From its name, this is code on your phone that changes the order of the next videos and ads while you swipe."],

    // Notifications and settings
    @[@"enter_homepage_message", @"N", @"You opened your inbox", @"TikTok writes down what kind of red dot your inbox had, and which video you were watching."],
    @[@"ttinfra_reddot_click", @"N", @"You tapped a tab with a dot", @"TikTok writes down which tab it was, and how long the red dot had been there."],
    @[@"inbox_stay_time", @"N", @"How long you stayed in your inbox", @"TikTok times this from when you open your inbox to when you leave it."],
    @[@"inbox_message_cell", @"N", @"A notification was in your inbox", @"TikTok writes down what kind of notification it was, who it was from, and if it was pinned or muted."],
    @[@"notification_message_inner_message", @"N", @"An activity was in view", @"TikTok writes down what kind of activity it was, who it was from, which video it was about, and if you had read it."],
    @[@"privacy_center_enter", @"N", @"You opened the privacy settings", @"TikTok writes down what each privacy setting is set to, too."],
    @[@"privacy_center_exit", @"N", @"You left the privacy settings", @"TikTok writes down every setting again, so it can see what you changed."],
    @[@"show_personalize_data", @"N", @"You opened the personalization settings", @"TikTok writes down if personalization was on when you got there."],
    @[@"exit_personalize_data", @"N", @"You left the personalization settings", @"TikTok writes down if personalization was still on when you left."],
    @[@"enter_storage_management", @"N", @"You opened the storage page", @"TikTok writes down if your phone is nearly full, too."],

    // The phone
    @[@"pythia_feature", @"F", @"How your phone\u2019s doing", @"TikTok turns your phone\u2019s battery, memory and how busy it is into a score for how smoothly it\u2019s running."],
    @[@"tool_performance_base_info", @"F", @"Your battery and heat", @"TikTok writes down how full your battery is, if it\u2019s charging or saving power, and if your phone is hot."],
    @[@"livesdk_fluency", @"F", @"How smoothly LIVE runs", @"TikTok writes down your screen brightness, volume and battery, too."],
    @[@"measure_download_image_speed", @"F", @"How fast your connection is", @"TikTok measures your connection with a small picture and compares it with its own guess."],
    @[@"location_upload_info", @"F", @"Can TikTok see where you are?", @"If it can\u2019t, TikTok writes down why."],
    @[@"pns_location_get_start", @"F", @"TikTok asked where you are", @"TikTok writes down which part of the app asked, like search."],
    @[@"pns_location_get_result", @"F", @"The answer about where you are", @"TikTok writes down the answer, for example that it has no permission."],
    @[@"siri_donation", @"F", @"Telling iOS you were here", @"TikTok does this so Siri can suggest For You or your inbox."],
    @[@"device_activate_status", @"F", @"Reporting your phone to TikTok", @"From its name, this tells TikTok that this phone is in use. If that fails, TikTok writes that down, too."],
    @[@"psp_metrics_info", @"f", @"A small program ran on your phone", @"TikTok sends some small programs separately from the app. The program\u2019s name says what it\u2019s for."],
    @[@"ml_scene_run", @"f", @"A model ran on your phone", @"TikTok writes down which AI model it was, and how long it took."],
    @[@"algo_api", @"f", @"Loading camera effects", @"These include a face finder and an age guesser. The entry says TikTok loaded them, not that they looked at anyone."],
    @[@"show_core_fdmt_component", @"f", @"A button or banner was on a video", @"TikTok writes down which button or banner it was, on which video, and where on the screen."],
    @[@"feed_video_container", @"f", @"The size of a video on screen", @"TikTok writes down the space above and below the video, too."],
    @[@"avatar_show", @"f", @"The creator's picture", @"This is one of five entries that say TikTok drew a video\u2019s page."],
    @[@"nickname_show", @"f", @"The creator's name", @"This is one of five entries that say TikTok drew a video\u2019s page."],
    @[@"video_title_show", @"f", @"The caption", @"TikTok writes down how long the caption is, and if it got cut off."],
    @[@"music_title_show", @"f", @"The name of the sound", @"TikTok writes down if the name of the sound was on screen."],
    @[@"music_turntable_show", @"f", @"The cover of the sound", @"TikTok writes down if the name of the sound was on screen."],
    @[@"tikbot_entrance_show", @"f", @"The Tako button was on screen", @"Tako is TikTok\u2019s AI assistant. TikTok writes down where the button was, and on which video."],
    @[@"pns_privacy_control", @"f", @"What may you do with this video?", @"TikTok writes one entry each for saving, sharing, duets and so on."],
    @[@"geckosdk_resource_access", @"f", @"Opening one of its own files", @"TikTok can change these files without an update. This is the most common entry."],
    @[@"geckosdk_ng_event_match", @"f", @"Checking for newer files", @"Another entry can start this check. This entry names which one."],
    @[@"prf_prewarm_task_result", @"f", @"Getting a screen ready ahead of time", @"TikTok does this so the screen opens faster, even if you never go there."],
    @[@"tt_ticket_guard_create_signature", @"f", @"Signing a request", @"This proves to TikTok\u2019s servers that a request came from this phone."],
    ];
}

static NSDictionary<NSString *, SovLogKind *> *sovKinds(void) {
    static NSDictionary *kinds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *symbols = @{@"W": @"play.circle", @"P": @"rectangle.portrait.on.rectangle.portrait", @"C": @"text.bubble", @"O": @"person.2", @"S": @"magnifyingglass",
                                  @"A": @"megaphone", @"N": @"bell", @"F": @"iphone", @"f": @"gearshape"};
        NSMutableDictionary *all = [NSMutableDictionary dictionary];
        for (NSArray<NSString *> *w in sovWords()) {
            SovLogKind *k = [SovLogKind new];
            k->_name = w[0]; k->_title = w[2]; k->_line = w[3]; k->_symbol = symbols[w[1]] ?: symbols[w[1].uppercaseString];
            k->_known = YES;
            k->_aboutYou = [w[1] isEqual:w[1].uppercaseString];
            all[w[0]] = k;
        }
        kinds = all;
    });
    return kinds;
}
+ (instancetype)named:(NSString *)name {
    SovLogKind *k = sovKinds()[name ?: @""];
    if (k) return k;
    k = [SovLogKind new];
    k->_name = k->_title = [name copy] ?: @"";
    k->_symbol = @"circle.dotted";
    return k;
}
+ (NSArray<SovLogKind *> *)all {
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray *w in sovWords()) [out addObject:sovKinds()[w[0]]];
    return out;
}
@end

#pragma mark - What is hidden

static BOOL sovHas(NSRegularExpression *re, NSString *s) { return [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] != nil; }
static NSRegularExpression *sovPattern(NSString *p, BOOL anyCase) {
    return [NSRegularExpression regularExpressionWithPattern:p options:anyCase ? NSRegularExpressionCaseInsensitive : 0 error:nil];
}

NSString *SovLogHides(NSString *key) {
    static NSArray *rules;
    static NSRegularExpression *fine;
    static NSCache<NSString *, NSString *> *known;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        known = [NSCache new];
        fine = sovPattern(@"ear_?phone", YES);
        rules = @[
            @[@"a contact", sovPattern(@"contact|e-?mail|phone|mobile_?n|birth|^age$|real_?name", YES)],
            @[@"a key", sovPattern(@"token|cookie|secret|passw|ticket|csrf|signature|access_?key|api_?key|private_?key|session_?(id|key)|sess_?id|sidrefer|^sid(_|$)|^odin|verify", YES)],
            @[@"a place", sovPattern(@"latitude|longitude|^(lat|lng|lon)$|address|post_?code|zip_?code|ip_?addr|(^|_)ip$|ssid|(^|_)city", YES)],
            @[@"this phone", sovPattern(@"device_?id|install_?id|(^|_)(did|iid|cdid)$|udid|vendor_?id|idf[av]", YES)],
            @[@"an account", sovPattern(@"(^|_)(sec_?)?uids?(_|$)|user_?ids?(_|$)|unique_?ids?(_|$)|(author|owner|creator|anchor|artist|candidate|sender|receiver|friend|member|chat|conversation|room_owner|trace)_?(ids?|list)$"
                                         @"|(nick|user|author|display)_?name$|(^|_)handle$|custom_?id", YES)],
        ];
    });
    if (!key.length) return nil;
    NSString *why = [known objectForKey:key];
    if (!why) {
        why = @"";
        if (!sovHas(fine, key)) for (NSArray *r in rules) if (sovHas(r[1], key)) { why = r[0]; break; }
        [known setObject:why forKey:key];
    }
    return why.length ? why : nil;
}

// A long number is an account unless its name says it is a video, a sound, a comment or
// another thing that is public.
static BOOL sovPublicNumber(NSString *key) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = sovPattern(@"(^|_)(aweme|item|group|gid|video|photo|post|playlist|mix|music|song|sound|comment|hashtag|tag|sticker|effect|prop|template|card|poi|doc|pin|play)_?((id|gid|list)s?|id_(list|str)(_\\w)?)$"
                        @"|^g?ids?$|^aid$|(^|_)(req|request|log|logid|impr|search|prefetch|creation|launch|rule|object|entity|result|content|notice|task|vid|topic|reco|package|resource)_?(ids?)?$"
                        @"|^btm|_btm|err|_ts$|_t$|time|timestamp|duration|interval|size|bytes|(^|_)hash|md5", YES);
    });
    return sovHas(re, key);
}
static NSString *sovHidesText(NSString *key, NSString *s) {
    static NSRegularExpression *mail, *phone, *address, *secret, *number, *page;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mail = sovPattern(@"[\\w.+-]+@[\\w-]+\\.[a-z]{2,}", YES);
        phone = sovPattern(@"(^|[^\\w.])\\+\\d[\\d ()-]{7,16}\\d", NO);
        address = sovPattern(@"(^|[^\\d.])(\\d{1,3}\\.){3}\\d{1,3}($|[^\\d.])", NO);
        secret = sovPattern(@"(?=[A-Za-z0-9+/_=-]*\\d)(?=[A-Za-z0-9+/_=-]*[A-Za-z])[A-Za-z0-9+/_=-]{40,}", NO);
        number = sovPattern(@"(^|[^\\d.])\\d{15,20}($|[^\\d.])", NO);
        page = sovPattern(@"(user|profile|chat|conversation)/+\\w*\\d{4}|/@\\w", NO);     // the address of someone's page
    });
    if (s.length < 7) return nil;
    if (sovHas(mail, s) || sovHas(phone, s)) return @"a contact";
    if (sovHas(address, s) && ![key.lowercaseString containsString:@"version"]) return @"a place";
    if (sovHas(page, s) || (sovHas(number, s) && !sovPublicNumber(key))) return @"an account";
    if (sovHas(secret, s)) return @"a key";
    return nil;
}

#pragma mark - Everything it said

@implementation SovLogFact
+ (instancetype)path:(NSString *)path value:(NSString *)value hidden:(BOOL)hidden {
    SovLogFact *f = [self new];
    f->_path = [path copy]; f->_value = [value copy]; f->_hidden = hidden;
    NSString *v = value.lowercaseString;
    f->_empty = !hidden && (!v.length || [@[@"0", @"0.0", @"0.00", @"false", @"no", @"null", @"{}", @"[]", @"none", @"nil"] containsObject:v]);
    return f;
}
- (NSString *)meaning {
    static NSDictionary *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ words = @{
        @"author_id": @"Who made the video", @"aweme_id": @"Which video", @"group_id": @"Which video", @"item_id": @"Which video", @"last_from_group_id": @"The video before it",
        @"last_feed_group_id": @"The last video in For You", @"from_group_id": @"The video you came from", @"enter_group_id": @"The video you were on",
        @"aweme_type": @"0 is a video, 150 a photo post", @"music_id": @"Which sound", @"comment_id": @"Which comment", @"hashtag_name": @"Its hashtags", @"hashtag_id": @"The same hashtags, as numbers",
        @"enter_from": @"The page you were on", @"enter_method": @"How you got there", @"previous_page": @"The page before", @"to_tab_name": @"The tab you went to",
        @"request_id": @"The TikTok server response it came in", @"impr_id": @"The TikTok server response it came in", @"log_id": @"The TikTok server response it came in",
        @"country_name": @"Where the video is from", @"is_ad": @"Whether it\u2019s an ad", @"is_ecom": @"Whether it sells something", @"is_paid_partnership": @"Whether someone paid for it",
        @"is_ecom_intent": @"A code for whether it\u2019s about shopping", @"earphone_status": @"Whether earphones were in", @"volume_value": @"How loud it was", @"start_volumn_value": @"How loud when it started",
        @"end_volumn_value": @"How loud when you left", @"last_quit_volume": @"How loud when you last closed TikTok", @"launch_volume_value": @"How loud when you opened TikTok",
        @"video_duration": @"The length of the video, in thousandths of a second", @"percentage": @"How much of it played. 1 means all of it", @"loop": @"How often it started over",
        @"play_num_current_session": @"Videos since you opened TikTok", @"play_num_all": @"Videos in total", @"batch_num_all": @"Pages of videos in total",
        @"current_like": @"Its likes at that moment", @"current_vv": @"Its views at that moment", @"current_comment": @"Its comments at that moment", @"current_fav": @"Its saves at that moment",
        @"follow_status": @"Whether you follow them", @"is_follow": @"Whether you follow them", @"publish_consume_interval": @"How old the video was, in thousandths of a second",
        @"search_keyword": @"What you searched for", @"words_content": @"The words it suggested", @"is_paste_content": @"Whether you pasted it", @"camera_use_function": @"What it was made with",
        @"a11y_setting_params": @"Your accessibility settings", @"app_ui_mode": @"Whether TikTok is light or dark", @"access": @"Your connection", @"access_type": @"Your connection",
        @"internet_speed": @"How fast your connection is", @"audio_route": @"Where the sound went", @"s_class_name": @"The screen, by its name in the code", @"nxet_undefined_xpath": @"The path to what was on screen, by names in the code",
        @"thermal": @"How hot the phone was", @"thermal_state": @"How hot the phone was", @"battery_level": @"How full your battery was", @"screen_brightness": @"How bright your screen was",
        @"recent_video_playtime": @"The last eight videos, oldest first. 1: you left within 2 seconds. 2: you stayed longer. 0: none yet",
        @"recent_video_type": @"What those eight were. 1: a video. 2: photos. 3: a LIVE. 4: an ad. 0: none yet", @"remaining_video_num": @"Videos still waiting", @"repost_uid_str": @"Who reposted it",
        @"to_user_fans_count": @"Their followers", @"vPct": @"How much of the video had played", @"vDurationMS": @"How far into the video, in thousandths of a second",
        @"bcm_chain": @"The trail of taps that led here", @"btm_pre": @"The page before, as a code", @"btm": @"The page, as a code",
        @"location_missing_reason": @"Why TikTok doesn\u2019t know", @"pa_toggle_initial_status": @"Whether personalization was on", @"pa_toggle_final_status": @"Whether personalization was on",
    }; });
    NSString *m = words[self.path];
    if (!m && [self.path hasPrefix:@"preload."]) return @"TikTok's guess about you and this video";
    return m;
}
@end

static NSString *sovShown(id v) {
    if (![v isKindOfClass:[NSNumber class]]) return [v description];
    if (CFGetTypeID((__bridge CFTypeRef)v) == CFBooleanGetTypeID()) return [v boolValue] ? @"true" : @"false";
    double d = [v doubleValue];
    return !CFNumberIsFloatType((__bridge CFNumberRef)v) || !isfinite(d) ? [v stringValue] : [NSString stringWithFormat:d != 0 && fabs(d) < 0.001 ? @"%.7f" : @"%.6g", d];
}
static id sovJSON(NSString *s) {
    unichar c = s.length > 1 ? [s characterAtIndex:0] : 0;
    return c == '{' || c == '[' ? [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
}
static BOOL sovSmall(id v) {     // yes or no, or a small count: tells nothing about who
    NSString *s = [v isKindOfClass:[NSNumber class]] ? [v stringValue] : v;
    return [s isKindOfClass:[NSString class]] && (s.length <= 1 || [@[@"-1", @"true", @"false", @"NULL"] containsObject:s]);
}

// key: the last name in the path. why: set when a name further up already hides it.
static void sovWalk(id v, NSString *path, NSString *key, NSString *why, int depth, NSMutableDictionary<NSString *, NSString *> *secrets, NSMutableArray<SovLogFact *> *out) {
    if (out.count >= 1500) return;
    why = why ?: SovLogHides(key);
    if ([v isKindOfClass:[NSString class]] && depth > 0) v = sovJSON(v) ?: v;
    if ([v isKindOfClass:[NSDictionary class]] && [v count] && depth > 0) {
        for (NSString *k in [[v allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]) {
            BOOL number = sovHidesText(@"", k) != nil;     // an account's number can be the name itself
            NSString *name = number ? @"(hidden)" : k;
            // "author": {"id": ...} is as good as author_id.
            NSString *both = [k isEqualToString:@"id"] || [k isEqualToString:@"name"] ? [NSString stringWithFormat:@"%@_%@", key, k] : k;
            sovWalk(v[k], path.length ? [NSString stringWithFormat:@"%@.%@", path, name] : name, both, why, depth - 1, secrets, out);
        }
        return;
    }
    if ([v isKindOfClass:[NSArray class]] && [v count] && depth > 0) {
        BOOL plain = YES;
        for (id x in v) plain &= ![x isKindOfClass:[NSArray class]] && ![x isKindOfClass:[NSDictionary class]];
        if (plain) {
            NSMutableArray *words = [NSMutableArray array];
            for (id x in v) [words addObject:sovShown(x)];
            v = [words componentsJoinedByString:@", "];
        } else {
            [(NSArray *)v enumerateObjectsUsingBlock:^(id x, NSUInteger i, BOOL *stop) {
                sovWalk(x, [NSString stringWithFormat:@"%@.%lu", path, (unsigned long)i + 1], key, why, depth - 1, secrets, out);
                *stop = i >= 40;
            }];
            return;
        }
    }
    // Too deep to look at name by name, so not shown at all.
    if ([v isKindOfClass:[NSString class]]) v = sovJSON(v) ?: v;
    BOOL deep = depth <= 0 && ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) && [v count];
    NSString *text = deep ? [NSString stringWithFormat:@"(%lu values)", (unsigned long)[v count]] : sovShown(v);
    if (why && sovSmall(v)) why = nil;
    why = why ?: sovHidesText(key, text);
    if (why) {
        for (NSString *part in [text componentsSeparatedByString:@","]) {
            NSString *t = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (t.length >= 5) secrets[t] = why;
        }
        [out addObject:[SovLogFact path:path value:why hidden:YES]];
        return;
    }
    // Addresses are signed, and carry who asks for them.
    NSRange query = [text rangeOfString:@"?"];
    if (query.length && [text rangeOfString:@"://"].length) text = [[text substringToIndex:query.location] stringByAppendingString:@"?\u2026"];
    if (text.length > 1200) text = [[text substringWithRange:[text rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 1200)]] stringByAppendingFormat:@"\u2026 and %@ more letters", SovLogCount(text.length - 1200)];
    [out addObject:[SovLogFact path:path value:text hidden:NO]];
}

NSArray<SovLogFact *> *SovLogFacts(NSDictionary *said) {
    NSMutableArray<SovLogFact *> *out = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *secrets = [NSMutableDictionary dictionary];
    sovWalk(said, @"", @"", nil, 6, secrets, out);
    // An account is sometimes written under a second, innocent name: a story's
    // group_id is its owner's number. Whatever was hidden once is hidden everywhere.
    for (NSUInteger i = 0; i < out.count; i++) {
        if (out[i].hidden) continue;
        for (NSString *s in secrets) {
            if (![out[i].value containsString:s]) continue;
            out[i] = [SovLogFact path:out[i].path value:secrets[s] hidden:YES];
            break;
        }
    }
    return out;
}

NSString *SovLogText(SovLogEntry *e) {
    NSMutableString *s = [NSMutableString stringWithFormat:@"%@\n", e.name];
    for (SovLogFact *f in SovLogFacts(e.said)) [s appendFormat:@"%@: %@\n", f.path, f.hidden ? [NSString stringWithFormat:@"(hidden: %@)", f.value] : f.value];
    return s;
}

#pragma mark - One sentence

static NSString *sovWord(NSDictionary *d, NSString *key) {
    id v = d[key];
    if ([v isKindOfClass:[NSNumber class]]) v = [v stringValue];
    return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}
static double sovNumber(NSDictionary *d, NSString *key) {     // -1 if it is not there
    id v = d[key];
    if ([v isKindOfClass:[NSString class]] && ![v length]) return -1;
    return [v respondsToSelector:@selector(doubleValue)] && isfinite([v doubleValue]) ? [v doubleValue] : -1;
}
static NSString *sovSeconds(double s) {
    return s < 9.95 ? [NSString stringWithFormat:@"%.1fs", MAX(0, s)] : sovDuration(s);
}
static NSString *sovPart(double p) { return [NSString stringWithFormat:@"%ld%%", lround(p * 100)]; }
static NSString *sovPage(NSString *name) {
    if (!name) return nil;
    return @{@"homepage_hot": @"For You", @"homepage_follow": @"Following", @"homepage_friends": @"Friends", @"others_homepage": @"someone's profile", @"personal_homepage": @"your profile",
             @"single_song": @"a sound", @"notification_page": @"your inbox", @"Search": @"Search", @"general_search": @"Search", @"search_result": @"Search"}[name] ?: name;
}
static NSDictionary *sovScores(NSDictionary *said) {
    id p = said[@"preload"];
    if ([p isKindOfClass:[NSString class]]) p = sovJSON(p);
    return [p isKindOfClass:[NSDictionary class]] ? p : nil;
}
static NSString *sovSovereign(NSDictionary *said) {    // the name of one of our screens, if the entry has one
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ re = sovPattern(@"\\bSov[A-Z]\\w+|\\bSovereign\\w*", NO); });
    for (NSString *k in @[@"s_class_name", @"nxet_undefined_xpath", @"page", @"page_name", @"host"]) {
        NSString *v = sovWord(said, k);
        NSTextCheckingResult *m = v ? [re firstMatchInString:v options:0 range:NSMakeRange(0, v.length)] : nil;
        if (m) return [v substringWithRange:m.range];
    }
    return nil;
}

NSArray<NSArray<NSString *> *> *SovLogGuesses(NSDictionary *said) {
    NSDictionary *s = sovScores(said);
    NSMutableArray *out = [NSMutableArray array];
    double stay = sovNumber(s, @"staytime_ds");      // seconds, in spite of the name
    if (stay > 0) [out addObject:@[@"You\u2019ll watch for", sovSeconds(stay)]];
    for (NSArray *g in @[@[@"finish", @"You\u2019ll watch to the end"], @[@"skip", @"You\u2019ll skip it"], @[@"click_comment", @"You\u2019ll open the comments"], @[@"share_in", @"You\u2019ll send it to someone"],
                         @[@"head", @"You\u2019ll open the profile"], @[@"follow", @"You\u2019ll follow the creator"], @[@"comment", @"You\u2019ll write a comment"], @[@"dislike", @"You\u2019ll say you\u2019re not interested"]]) {
        double p = sovNumber(s, g[0]);
        if (p < 0 || p > 1) continue;
        [out addObject:@[g[1], p < 0.001 ? @"Under 0.1%" : [NSString stringWithFormat:p < 0.0995 ? @"%.1f%%" : @"%.0f%%", p * 100]]];
    }
    return out;
}

static NSString *sovRecent(NSString *digits) {
    NSInteger left = 0, stayed = 0;
    for (NSUInteger i = 0; i < digits.length; i++) {
        unichar c = [digits characterAtIndex:i];
        if (c == '1') left++; else if (c == '2') stayed++; else if (c != '0') return nil;    // not the code we know
    }
    if (!left && !stayed) return nil;
    NSInteger n = left + stayed;
    if (!left) return n == 1 ? @"You watched the last video for more than 2 seconds." : [NSString stringWithFormat:@"You watched all of the last %ld videos for more than 2 seconds.", (long)n];
    return [NSString stringWithFormat:@"Of the last %ld videos, you left %ld within 2 seconds.", (long)n, (long)left];
}

NSString *SovLogReading(SovLogEntry *e) {
    NSDictionary *d = e.said;
    NSString *n = e.name;
    NSString *ours = sovSovereign(d);
    if (ours) return [NSString stringWithFormat:@"This entry names one of Sovereign\u2019s screens: %@.", ours];

    double ms = sovNumber(d, @"duration");
    if ([n isEqual:@"play_time"]) {
        if (ms < 0) return nil;
        double length = sovNumber(d, @"video_duration") / 1000, stay = sovNumber(sovScores(d), @"staytime_ds");
        NSString *s = length >= 1 ? [NSString stringWithFormat:@"You watched %@ of %@.", sovSeconds(ms / 1000), sovSeconds(length)] : [NSString stringWithFormat:@"You stayed for %@.", sovSeconds(ms / 1000)];
        return stay > 0 ? [s stringByAppendingFormat:@" TikTok expected %@.", sovSeconds(stay)] : s;
    }
    if ([n isEqual:@"post_stay_time"]) return ms < 0 ? nil : [NSString stringWithFormat:@"You stayed for %@.", sovSeconds(ms / 1000)];
    if ([n isEqual:@"video_play"]) {
        NSInteger now = sovNumber(d, @"play_num_current_session"), all = sovNumber(d, @"play_num_all");
        if (now < 1 || all < 1) return nil;
        return [NSString stringWithFormat:@"This was video number %@ since you opened TikTok, and number %@ in total.", SovLogCount(now), SovLogCount(all)];
    }
    if ([n isEqual:@"video_skip"]) {
        double now = sovNumber(d, @"current_skip_cnt"), before = sovNumber(d, @"history_skip_cnt");
        return now < 0 || before < 0 ? nil : [NSString stringWithFormat:@"The count is at %.0f now. Before, it was at %.0f.", now, before];
    }
    if ([n isEqual:@"perf_feed_response"]) return sovRecent(sovWord(d, @"recent_video_playtime"));
    if ([n isEqual:@"play_session_events"]) {
        NSString *to = sovWord(d, @"audio_route"), *net = [sovWord(d, @"access") lowercaseString];
        to = to ? @{@"BluetoothA2DPOutput": @"Bluetooth", @"BluetoothLE": @"Bluetooth", @"BluetoothHFP": @"Bluetooth", @"Speaker": @"the speaker", @"Headphones": @"headphones", @"CarAudio": @"the car", @"AirPlay": @"AirPlay"}[to] : nil;
        if (!to) return nil;
        return [net isEqual:@"wifi"] ? [NSString stringWithFormat:@"The sound went to %@, the video came over Wi-Fi.", to] : [NSString stringWithFormat:@"The sound went to %@.", to];
    }
    if ([n isEqual:@"first_video_play_volume"]) {
        double now = sovNumber(d, @"launch_volume_value"), last = sovNumber(d, @"last_quit_volume");
        return now < 0 ? nil : last < 0 ? [NSString stringWithFormat:@"Your volume was at %@.", sovPart(now)] : [NSString stringWithFormat:@"Your volume was at %@, and at %@ when you last left TikTok.", sovPart(now), sovPart(last)];
    }
    if ([n isEqual:@"stay_time"] || [n isEqual:@"core_fdmt_landing_page_stay_time"]) {
        NSString *page = sovPage(sovWord(d, @"enter_from"));
        return ms < 0 || !page ? nil : [NSString stringWithFormat:@"%@ on %@.", sovSeconds(ms / 1000), page];
    }
    if ([n isEqual:@"nxet_page_stay"]) {
        double t = sovNumber(d, @"nxet_duration");
        NSString *c = sovWord(d, @"s_class_name");
        return t < 0 ? nil : c ? [NSString stringWithFormat:@"%@ on %@.", sovSeconds(t / 1000), c] : [NSString stringWithFormat:@"%@.", sovSeconds(t / 1000)];
    }
    if ([n isEqual:@"btm_page_show_bd"]) return ms < 0 ? nil : [NSString stringWithFormat:@"After %@.", sovSeconds(ms / 1000)];
    if ([n isEqual:@"ttinfra_tab_exit"]) {
        NSString *a = sovPage(sovWord(d, @"tab_name")), *b = sovPage(sovWord(d, @"to_tab_name"));
        return ms < 0 || !a || !b ? nil : [NSString stringWithFormat:@"%@ on %@, then to %@.", sovSeconds(ms / 1000), a, b];
    }
    if ([n isEqual:@"ttinfra_reddot_click"]) {
        double t = sovNumber(d, @"notice_show_duration");
        return t < 0 ? nil : [NSString stringWithFormat:@"The red dot had been there for %@.", sovSeconds(t / 1000)];
    }
    if ([n isEqual:@"inbox_stay_time"] || [n isEqual:@"search_result_stay_time"] || [n isEqual:@"search_first_page_stay_time"] || [n isEqual:@"close_comment"] || [n isEqual:@"comment_stay_time"]) {
        double t = [n isEqual:@"comment_stay_time"] ? sovNumber(d, @"stay_time") : ms;
        NSString *w = sovWord(d, @"search_keyword");
        return t < 0 ? nil : w ? [NSString stringWithFormat:@"%@, for \u201c%@\u201d.", sovSeconds(t / 1000), w] : [NSString stringWithFormat:@"%@.", sovSeconds(t / 1000)];
    }
    if ([n isEqual:@"comment_duration"] || [n isEqual:@"single_comment_view_duration"]) {
        double place = sovNumber(d, @"parent_position");
        return ms < 0 ? nil : place > 0 ? [NSString stringWithFormat:@"%@ on comment %.0f.", sovSeconds(ms / 1000), place] : [NSString stringWithFormat:@"%@.", sovSeconds(ms / 1000)];
    }
    if ([n isEqual:@"search"]) return sovWord(d, @"search_keyword") ? [NSString stringWithFormat:@"For \u201c%@\u201d.", sovWord(d, @"search_keyword")] : nil;
    if ([n isEqual:@"trending_words_show"]) return sovWord(d, @"words_content") ? [NSString stringWithFormat:@"\u201c%@\u201d", sovWord(d, @"words_content")] : nil;
    if ([n isEqual:@"enter_personal_detail_backup"]) {
        double f = sovNumber(d, @"to_user_fans_count");
        return f < 0 ? nil : [NSString stringWithFormat:@"They have %@ followers.", SovLogCount(f)];
    }
    if ([n isEqual:@"share_head_show"]) {
        double place = sovNumber(d, @"rank_num");
        NSString *why = sovWord(d, @"share_relation_type");
        why = why ? @{@"following": @"you follow them", @"recent share": @"you sent them something lately", @"most_frequent_share": @"you send them the most"}[why] : nil;
        return place < 1 ? nil : why ? [NSString stringWithFormat:@"In place %.0f, because %@.", place, why] : [NSString stringWithFormat:@"In place %.0f.", place];
    }
    if ([n isEqual:@"internal_share_panel_available_user"]) return sovNumber(d, @"count") < 0 ? nil : [NSString stringWithFormat:@"%.0f people.", sovNumber(d, @"count")];
    if ([n isEqual:@"tt_ad_feature_upload"]) {
        id c = d[@"content"];
        if ([c isKindOfClass:[NSString class]]) c = sovJSON(c);
        if (![c isKindOfClass:[NSDictionary class]] || ![c count]) return nil;
        double opened = sovNumber(c, @"cnt_video_click_comment_button_7d");
        return opened >= 0 ? [NSString stringWithFormat:@"%lu numbers. You opened the comments %@ times in 7 days.", (unsigned long)[c count], SovLogCount(opened)]
                           : [NSString stringWithFormat:@"%lu numbers about you.", (unsigned long)[c count]];
    }
    if ([n isEqual:@"tt_ad_feature_center"]) {
        NSString *k = sovWord(d, @"feature_key");
        return k ? @{@"last_ad_show_time_stamp": @"When the last ad came up.", @"last_ad_end_show_time_stamp": @"When the last ad went away."}[k] : nil;
    }
    if ([n isEqual:@"pythia_feature"]) {
        id f = d[@"input_features"];
        if ([f isKindOfClass:[NSString class]]) f = sovJSON(f);
        double b = [f isKindOfClass:[NSDictionary class]] ? sovNumber(f, @"battery_pct") : -1;
        return b < 0 || b > 1 ? nil : [NSString stringWithFormat:@"Your battery was at %@.", sovPart(b)];
    }
    if ([n isEqual:@"tool_performance_base_info"]) return sovNumber(d, @"battery_level") < 0 ? nil : [NSString stringWithFormat:@"Your battery was at %.0f%%.", sovNumber(d, @"battery_level")];
    if ([n isEqual:@"livesdk_fluency"]) {
        double b = sovNumber(d, @"screen_brightness");
        return b < 0 ? nil : [NSString stringWithFormat:@"Your screen was at %@ brightness.", sovPart(b)];
    }
    if ([n isEqual:@"location_upload_info"] || [n isEqual:@"pns_location_get_result"]) {
        NSString *why = sovWord(d, @"location_missing_reason") ?: sovWord(d, @"error_msg");
        return [why isEqual:@"no_permission"] ? @"No. You didn\u2019t give permission." : nil;
    }
    if ([n isEqual:@"siri_donation"]) {
        NSString *s = sovWord(d, @"scene");
        return s ? @{@"siri_suggest_hot_homepage": @"For You.", @"siri_suggest_message_homepage": @"Your inbox."}[s] : nil;
    }
    if ([n isEqual:@"keyboard_open"]) return sovWord(d, @"keyboard_open") ? ([d[@"keyboard_open"] boolValue] ? @"The keyboard opened." : @"The keyboard closed.") : nil;
    if ([n isEqual:@"show_core_fdmt_component"]) return sovWord(d, @"component_key");
    if ([n isEqual:@"psp_metrics_info"]) return sovWord(d, @"strategy_key");
    if ([n isEqual:@"geckosdk_ng_event_match"]) {
        NSString *of = sovWord(d, @"event_name");
        return of ? [NSString stringWithFormat:@"Because of \u201c%@\u201d.", [SovLogKind named:of].title] : nil;
    }
    return nil;
}

#pragma mark - Servers

NSArray<NSString *> *SovLogServer(NSString *host) {
    static NSArray *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ rules = @[
        @[@"^log[.-]", @"The log itself", @"TikTok sends these entries here in batches. Each batch identifies your phone."],
        @[@"^mon[.-]", @"Performance reports", @"This is about how fast and smoothly TikTok runs, and what went wrong."],
        @[@"^search[.-]", @"Search", @"These are search results and suggested words."],
        @[@"^webcast[.-]", @"LIVE", @"This is for LIVE streams and coins."],
        @[@"^im[.-]", @"Messages", @"This is for your chats."],
        @[@"^(oec|shop|ec)[.-]", @"Shop", @"This is for Shop products and orders."],
        @[@"geckocdn|^gecko[.-]|^jsb[.-]", @"Parts of the app", @"These files change TikTok without an update."],
        @[@"effect", @"Effects", @"This is for the camera and the editor."],
        @[@"^p\\d+[.-]|^sf\\d+[.-].*cdn", @"Pictures", @"This is for video covers, profile pictures and photo posts."],
        @[@"^v\\d+[.-]", @"Videos", @"The videos come from here."],
        @[@"^api", @"TikTok's main server", @"This is for your feed, profiles, comments and settings."],
    ]; });
    for (NSArray *r in rules) if ([host rangeOfString:r[0] options:NSRegularExpressionSearch].length) return @[r[1], r[2]];
    return @[@"Other", @"Sovereign doesn\u2019t know what this server is for."];
}
