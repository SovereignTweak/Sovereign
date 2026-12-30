#import "SovHomeCatalog.h"
#import "../SovereignRegion.h"
#import "SovHomeHealth.h"
#import "../SovereignCore.h"
#import "../SovereignGlass.h"
#import "../SovereignMeet.h"
#import "../SovereignManager.h"
#import "../SovereignRules.h"
#import "../SovereignWellbeing.h"
#import <objc/message.h>

NSString *const SovHomeRulesKey = @"rules";
static NSString *const kUndo = @"sov_home_undo";

static NSUserDefaults *ud(void) { return [NSUserDefaults standardUserDefaults]; }

// objectForKey:, never boolForKey:. While Sovereign is switched off as a whole
// (SovereignGuard) boolForKey: answers for the hooks, not for this screen.
static BOOL sovStored(NSString *key) {
    id v = [ud() objectForKey:key];
    return [v respondsToSelector:@selector(boolValue)] && [v boolValue];
}

static SovHomeRow *row(NSString *key, NSString *title, NSString *detail, NSDictionary *more) {
    NSMutableDictionary *r = [@{@"key": key, @"title": title, @"detail": detail} mutableCopy];
    [r addEntriesFromDictionary:more ?: @{}];
    return r;
}
static SovHomeRow *button(NSString *title, NSString *detail, void (^action)(UIViewController *)) {
    return @{@"title": title, @"detail": detail, @"action": [action copy]};
}
static NSDictionary *part(NSString *title, NSArray *rows, NSString *footer) {
    NSMutableDictionary *p = [@{@"title": title, @"rows": rows} mutableCopy];
    p[@"footer"] = footer;
    return p;
}

// TikTok's own sheet for who can see your follower and following lists.
//   +sharedInstance  @16@0:8
//   -showFollowingFollowerListVisibilitySettingHalfSheet:  v24@0:8@16   (a string for their log)
static void sovOpenListVisibility(UIViewController *from) {
    Class cls = NSClassFromString(@"TTKFollowingFollowerVisibilityManager");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    SEL show = NSSelectorFromString(@"showFollowingFollowerListVisibilitySettingHalfSheet:");
    id manager = [cls respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(cls, shared) : nil;
    if ([manager respondsToSelector:show]) {
        ((void (*)(id, SEL, id))objc_msgSend)(manager, show, @"settings");
        return;
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Not in this TikTok"
        message:@"Check TikTok's own settings, under Privacy." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

static NSArray *seconds(NSString *none) {
    return @[@[none, @0], @[@"5 seconds", @5], @[@"10 seconds", @10], @[@"15 seconds", @15], @[@"30 seconds", @30],
             @[@"1 minute", @60], @[@"3 minutes", @180], @[@"5 minutes", @300], @[@"10 minutes", @600]];
}

static NSString *const kNoticed = @"TikTok could notice this. It could log you out or limit your account.";
static NSString *const kTaste = @"This depends on what you like";
static NSString *const kYours = @"Up to you";
static NSString *const kUnsure = @"Not confirmed in this version";
static NSString *const kNextStart = @"Changes the next time you open TikTok.";
static NSString *const kButtons = @"This would remove buttons you use";

#pragma mark - The rows

@implementation SovHomeGroup
- (NSArray<SovHomeRow *> *)rows {
    NSMutableArray *all = [NSMutableArray array];
    for (NSDictionary *s in self.sections) [all addObjectsFromArray:s[@"rows"]];
    return all;
}
@end

static SovHomeGroup *group(NSString *title, NSString *symbol, UIColor *color, NSString *summary, NSArray *sections) {
    SovHomeGroup *g = [SovHomeGroup new];
    g.title = title; g.symbol = symbol; g.color = color; g.summary = summary; g.sections = sections;
    return g;
}

static NSArray<SovHomeGroup *> *builtIn(void) {
    return @[
    group(@"Ads and shopping", @"nosign", UIColor.systemRedColor, @"Ads, Shop videos and product cards", @[
        part(@"Disguised ads", @[
            row(@"sov_dropDisguised", @"Block disguised ads", @"Hides paid videos that TikTok doesn\u2019t label as ads.", nil),
            row(@"sov_dropLiveShop", @"Block LIVE shopping", @"Hides LIVEs that are selling something from For You. Other LIVEs aren\u2019t affected.", @{@"was": @"qvc live shop"}),
            row(@"sov_dropPromoText", @"Block sales pitches", @"Hides videos with no ad label when the caption is clearly selling something.", nil),
        ], nil),
        part(@"Ads", @[
            row(@"sov_ads", @"Block ads", @"Blocks ads in your feed, in comments and when TikTok opens.", @{@"was": @"hide ads"}),
            row(@"sov_killSearchAds", @"Block ads in search", @"Hides the sponsored summary and the paid suggestion when you search.", nil),
            row(@"sov_commentAdExcision", @"Hide leftover comment ads", @"Catches the comment ads that get past Block ads.", @{@"was": @"comment-ad excision"}),
            row(@"sov_skipTopViewAds", @"Scroll past ad games", @"Lets you scroll past ads you can play. TikTok sometimes locks scrolling while one is running.", @{@"was": @"auto-skip launch ads playable"}),
            row(@"sov_noPersonalizedAds", @"Refuse personalized ads", @"Tells TikTok you don\u2019t want ads based on what you do.", nil),
        ], nil),
        part(@"TikTok Shop", @[
            row(@"sov_skipShopVideos", @"Block Shop videos", @"Hides videos that sell a TikTok Shop product.", @{@"was": @"skip videos with a shop link"}),
            row(@"sov_killShopCard", @"Block Shop cards", @"Hides the full-screen product cards between videos.", nil),
            row(@"sov_killShopTab", @"Hide the Shop tab", @"Removes the Shop tab from the tab bar and from profiles.", nil),
            row(@"sov_killProductAnchors", @"Hide products in ads", @"Removes the list of products from ads.", @{@"was": @"hide product cards"}),
            row(@"sov_killAddToCart", @"Turn off Add to cart", @"Turns off the Add to cart button on products in your feed.", @{@"was": @"neutralize cart cta coupons"}),
            row(@"sov_killEcomStickers", @"Hide other ways into the Shop", @"Turns off TikTok\u2019s other shortcuts to the Shop.", @{@"was": @"kill e-commerce entrances mall stickers"}),
            row(@"sov_killLiveShopping", @"Hide the shopping bag in LIVE", @"Hides the list of products a LIVE host is selling.", @{@"was": @"kill live shopping"}),
        ], nil),
        part(@"Links and searches around the video", @[
            row(@"sov_killAnchors", @"Hide product links", @"Hides the product links above captions.", @{@"was": @"hide pills anchors links above captions"}),
            row(@"sov_killPlaces", @"Hide all links above captions", @"Hides links to places, sounds, effects and Add Yours, too.", @{@"was": @"hide pills anchors location capcut template", @"skip": kTaste}),
            row(@"sov_killFeedSearchBar", @"Hide suggested searches", @"Hides the search bar between the caption and the tabs.", @{@"was": @"hide in-feed search bar"}),
            row(@"sov_noCommentSearch", @"Hide searches above comments", @"Hides the blue \u201CSearch\u201D line at the top of the comments.", @{@"was": @"comment suggested search"}),
            row(@"sov_killFeedCards", @"Block every card in the feed", @"Hides app promos, mini games, dramas and friend suggestions between videos.",
                @{@"was": @"block all injected feed cards", @"note": @"This also blocks Amber Alerts.", @"skip": @"Would also block Amber Alerts"}),
        ], nil),
        part(@"Only ads", @[
            row(@"sov_onlyAds", @"Show only ads", @"For You shows ads, Shop videos and sales pitches, and hides everything else.",
                @{@"was": @"ads only mode deals shopping reverse inverse", @"note": @"Your ad blocking in For You is paused while this is on.", @"yours": @YES, @"skip": @"You\u2019d only see ads"}),
        ], nil),
    ]),

    group(@"Your feed", @"rectangle.stack.fill", UIColor.systemBlueColor, @"Which videos show up in For You", @[
        part(@"Filter", @[
            row(@"sov_dedupe", @"Skip videos you've seen", @"Sovereign remembers the last 4,000 videos you\u2019ve seen and keeps them out of For You.", @{@"was": @"dedupe skip already-seen"}),
            row(@"sov_drop_ai", @"Skip AI videos", @"Skips videos that TikTok labels as AI, or that the creator tagged as AI.", @{@"was": @"aigc ai generated slop sora veo midjourney fake", @"skip": kTaste}),
            row(@"sov_feed_filter", @"Filter by length and type", @"Skips videos that are too short or too long for you, or photo posts.", @{@"was": @"enable feed filter for you", @"skip": kTaste}),
            row(@"sov_min_dur", @"Shortest video", @"", @{@"choices": seconds(@"Any length"), @"default": @0, @"was": @"minimum duration", @"needs": @"sov_feed_filter"}),
            row(@"sov_max_dur", @"Longest video", @"", @{@"choices": seconds(@"Any length"), @"default": @0, @"was": @"maximum duration", @"needs": @"sov_feed_filter"}),
            row(@"sov_drop_photos", @"Skip photo posts", @"Skips posts that are a slideshow of photos.", @{@"was": @"drop photo carousels", @"skip": kTaste, @"needs": @"sov_feed_filter"}),
        ], nil),
        part(@"Older lists", @[   // from before there were rules; each row goes once it is empty
            row(@"sov_kw_block", @"Words", @"Skips videos with these words in the caption.", @{@"text": @"spoiler, gym", @"was": @"keywords", @"filled": @YES}),
            row(@"sov_creator_block", @"Creators", @"Skips videos from these creators. Use their handle or their name.", @{@"text": @"someone, someone.else", @"filled": @YES}),
            row(@"sov_hashtag_block", @"Hashtags", @"Skips videos with these hashtags. Leave out the #.", @{@"text": @"ad, sponsored", @"filled": @YES}),
            @{@"title": @"Move to rules", @"detail": @"Moves everything you mute into one place. You can undo this in Rules.", @"style": @"plain", @"was": @"keywords", @"oldLists": @YES,
              @"action": ^(UIViewController *from) {
                  [[SovereignRules shared] moveOldLists];
                  [SovereignRulesUI showRulesFrom:from];
              }},
        ], @"These only work while Filter by length and type is on."),
        part(@"Things TikTok adds to your feed", @[
            row(@"sov_noStrangerInjection", @"No suggested accounts", @"Hides the cards with people you might know.", @{@"was": @"no stranger injection"}),
            row(@"sov_noAccountPages", @"Skip suggested account pages", @"Skips the full-screen pages that suggest accounts to follow.", @{@"was": @"skip recommendations"}),
            row(@"sov_noLive", @"No LIVE in the feed", @"Keeps LIVEs out of For You, except from people you follow.", @{@"was": @"disable live streaming"}),
            row(@"sov_locationBlackout", @"Don\u2019t ask for my location", @"Stops TikTok from asking for your location while you scroll.", @{@"was": @"location blackout in feed gps"}),
        ], nil),
        part(@"Refreshing and repeats", @[
            row(@"sov_ghost", @"Hide how long I watch", @"TikTok learns less about which videos keep your attention.",
                @{@"was": @"ghost mode watch-time", @"skip": @"You may see repeats again"}),
            row(@"sov_refreshLock", @"Stop my feed from refreshing", @"When you reach the last video, TikTok doesn\u2019t load more.", @{@"was": @"refresh-lock finite session", @"skip": @"Your feed would run out of videos"}),
            row(@"sov_noPullRefresh", @"No pull to refresh", @"Pulling down on your feed doesn\u2019t refresh it.", @{@"skip": kTaste}),
        ], nil),
    ]),

    group(@"History", @"clock.arrow.circlepath", UIColor.systemBrownColor, @"Find a video again, or see what's in your feed", @[]),

    group(@"Calm", @"leaf.fill", UIColor.systemGreenColor, @"Limits on scrolling, and fewer notifications and numbers", @[
        part(@"Playing", @[
            row(@"sov_loopKiller", @"Play each video once", @"Videos stop at the end instead of starting over.", @{@"was": @"loop killer stop playback", @"skip": @"Stops Go to the next video from working"}),
            row(@"sov_autoplayOff", @"Tap to play", @"Videos don\u2019t start until you tap them.", @{@"was": @"autoplay off", @"skip": kTaste}),
            row(@"sov_pauseOnLaunch", @"Start with the video paused", @"The first video is paused when you open TikTok.", @{@"was": @"pause-on-launch", @"skip": kTaste}),
        ], nil),
        part(@"Fewer distractions", @[
            row(@"sov_killRedDots", @"Hide red dots", @"Hides the red dots and numbers on tabs and profile pictures.", @{@"was": @"kill badges"}),
            row(@"sov_killNudge", @"Hide streaks", @"Hides streak notices in your messages.", @{@"was": @"kill streak nudge pressure"}),
            row(@"sov_vanityCountBlackout", @"Hide counts in comments", @"Hides the number of likes, replies and comments.", @{@"was": @"vanity-count blackout"}),
            row(@"sov_silenceLivePush", @"No LIVE alerts", @"TikTok doesn\u2019t notify you when someone you follow goes LIVE.", @{@"was": @"silence live push"}),
            row(@"sov_killBubbles", @"Hide TikTok\u2019s tips", @"Hides the pop-up bubbles that point at buttons.", @{@"was": @"kill coach-mark bubbles tooltip"}),
            row(@"sov_killGuides", @"Hide TikTok\u2019s tutorials", @"Hides the swipe-up hints and feature tours.", @{@"was": @"kill guides onboarding"}),
            row(@"sov_noSurveys", @"No questions about videos", @"Hides questions like \u201CInterested in this video?\u201D", @{@"was": @"survey feedback"}),
            row(@"sov_noPushNag", @"Don\u2019t ask me to turn on notifications", @"TikTok stops asking you to turn on notifications.", @{@"was": @"push guide nag"}),
            row(@"sov_grayscale", @"Gray screen", @"Shows all of TikTok in black and white.", @{@"was": @"grayscale desaturate", @"skip": kTaste}),
        ], nil),
    ]),

    group(@"Screen and buttons", @"iphone", UIColor.systemIndigoColor, @"Which buttons you see on a video", @[
        part(@"Glass look", [SovereignGlass offered] ? @[
            row(@"sov_glassBar", @"Glass tab bar", @"Makes the tab bar clear glass that floats over your video.", @{@"was": @"liquid glass ios 26 transparent floating tabs", @"note": kNextStart, @"skip": kTaste}),
            row(@"sov_glassMenus", @"Glass menus and pop-ups", @"Makes TikTok\u2019s buttons, menus and pop-ups glass, too.", @{@"was": @"liquid glass ios 26 transparent dialogs toasts", @"note": kNextStart, @"skip": kTaste}),
        ] : @[], @"TikTok built this for iOS 26 but hasn't turned it on for most people."),
        part(@"Hide", @[
            row(@"sov_clearMode", @"Clear screen", @"Hides the buttons next to your video. If you turn your phone sideways, everything but the video goes away.", @{@"was": @"true immersive clear mode", @"skip": kButtons}),
            row(@"sov_hideCommentElement", @"Hide the comment button", @"Removes the comment button from every video.", @{@"was": @"hide comment sidebar", @"skip": kButtons}),
            row(@"sov_hideShareElement", @"Hide the share button", @"Removes the share button from every video.", @{@"was": @"hide share sidebar", @"skip": kButtons}),
            row(@"sov_noTako", @"Hide the AI button", @"Hides the button for TikTok\u2019s AI chat on videos and in comments.", @{@"was": @"tako tikbot ai chat", @"note": kNextStart}),
            row(@"sov_hideMusicElement", @"Hide the sound name", @"Hides the name of the sound and the spinning disc.", @{@"was": @"hide music sidebar", @"skip": kButtons}),
            row(@"sov_hidePlusButton", @"Hide the + button", @"Removes the + button from the tab bar.", @{@"was": @"hide create button", @"skip": kButtons}),
            row(@"sov_hideFriendsTab", @"Hide Friends above the feed", @"Removes the Friends tab next to For You.", @{@"was": @"hide friends tab", @"skip": kButtons}),
        ], @"Side buttons change on the next video you scroll to."),
        part(@"Show", @[
            row(@"sov_eyeButton", @"Eye button", @"Adds a button to every video that hides everything but the video.", @{@"was": @"show hide ui button"}),
            row(@"sov_notInterested", @"Not interested button", @"Adds a Not interested button to every video. If you tap it by mistake, tap it again.", @{@"was": @"dislike button", @"note": kNextStart}),
            row(@"sov_progressBar", @"Progress bar on every video", @"Lets you drag to any part of a video, even the ones where TikTok doesn\u2019t show a bar.", @{@"was": @"show progress bar"}),
            row(@"sov_seekAnywhere", @"Keep the progress bar in view", @"Always shows the progress bar. TikTok hides it on some videos.", @{@"was": @"always-visible scrubber seek"}),
            row(@"sov_handles", @"Show handles", @"Shows a creator\u2019s @handle instead of their display name.", @{@"was": @"show usernames"}),
            row(@"sov_postedFlag", @"Show where it was posted", @"Adds the flag of the country where a video was posted.", @{@"was": @"upload region flag country"}),
        ], nil),
    ]),

    group(@"Playing and saving", @"play.rectangle.fill", UIColor.systemOrangeColor, @"Video quality, speed and downloads", @[
        part(@"Saving", @[
            row(@"sov_saveButton", @"Download button", @"Saves the video, its photos, its sound or its link. Also saves photos and videos from comments and messages.",
                @{@"was": @"save comment photo picture image sticker gif dm chat message received"}),
            row(@"sov_saveToShare", @"Share downloads instead of saving them", @"Opens the share sheet when you download something, instead of saving it to Photos.", @{@"was": @"share sheet", @"needs": @"sov_saveButton", @"skip": kTaste}),
            row(@"sov_noWatermark", @"Remove the watermark", @"Removes TikTok\u2019s watermark when you use TikTok\u2019s own Save video button.", @{@"was": @"remove watermark"}),
            row(@"sov_hd_download", @"Allow saving any video", @"Lets you save any video without a watermark, even when TikTok doesn\u2019t offer it.", @{@"was": @"force hd downloads"}),
            row(@"sov_ripAudio", @"Always allow saving sounds", @"Lets you save a video\u2019s sound, even when TikTok doesn\u2019t let you.", @{@"was": @"original-audio ripping"}),
        ], nil),
        part(@"Playing", @[
            row(@"sov_bg_audio", @"Play with the screen off", @"Your video keeps playing when you lock your phone, if you\u2019re using headphones or you\u2019re in the car.", @{@"was": @"background audio keep playing", @"note": kNextStart}),
            row(@"sov_bg_speaker", @"Keep playing on the speaker, too", @"Your video keeps playing out loud when you lock your phone, even without headphones.", @{@"was": @"background audio lock loud", @"needs": @"sov_bg_audio"}),
            row(@"sov_bg_away", @"Keep playing in other apps", @"The sound keeps playing when you switch to another app.", @{@"was": @"background audio leave app home", @"needs": @"sov_bg_audio"}),
            row(@"sov_comeBack", @"Pick up where you left off", @"If you come back within three hours, TikTok opens on the video you were watching.", @{@"was": @"recover last video reopen", @"note": kNextStart}),
            row(@"sov_resumeMore", @"Remember your place in videos", @"When you go back to a video, it starts where you stopped watching. Works for videos over 20 seconds.", @{@"was": @"resume progress continue", @"note": kNextStart}),
            row(@"sov_nextByItself", @"Go to the next video by itself", @"When a video ends, TikTok goes to the next one.", @{@"was": @"auto play next video advance"}),
            row(@"sov_moveOn", @"Go to the next video after repeats", @"If a video keeps looping and you don\u2019t touch the screen, TikTok goes to the next one. Photo posts and LIVEs wait a minute.",
                @{@"choices": @[@[@"Never", @0], @[@"2 plays", @2], @[@"3 plays", @3], @[@"5 plays", @5], @[@"10 plays", @10]], @"default": @3, @"was": @"auto advance loop stuck repeat"}),
            row(@"sov_oneSpeed", @"Always play at one speed", @"Plays every video at the speed you pick. TikTok forgets your speed after each video.", @{@"was": @"playback speed", @"yours": @YES}),
            row(@"sov_oneSpeedRate", @"Speed", @"", @{@"choices": @[@[@"0.5x", @0.5], @[@"0.75x", @0.75], @[@"Normal", @1.0], @[@"1.25x", @1.25], @[@"1.5x", @1.5], @[@"2x", @2.0]],
                @"default": @1.0, @"needs": @"sov_oneSpeed", @"was": @"speeds"}),
            row(@"sov_pip", @"Picture in picture", @"Lets you use picture in picture with every video. TikTok only allows it for some.", @{@"was": @"persistent background pip"}),
            row(@"sov_persistentMute", @"Start every video muted", @"Every video starts without sound. You can still turn the sound on.", @{@"was": @"persistent mute", @"skip": kTaste}),
        ], nil),
        part(@"Picture", @[
            row(@"sov_forceMaxQuality", @"Always play the best quality", @"Videos never switch to a blurry version.", @{@"was": @"force max quality abr bypass", @"note": @"Uses more data. Videos may pause to load if your connection is slow."}),
            row(@"sov_superResolution", @"Sharpen videos", @"Uses TikTok\u2019s own sharpening on every video.", @{@"was": @"super-resolution", @"note": @"Uses more battery."}),
            row(@"sov_forceHDR", @"Always use HDR", @"Plays videos in HDR whenever they have it.", @{@"was": @"force hdr 10-bit"}),
            row(@"sov_prefetchKill", @"Don't load videos early", @"Saves data by waiting to load the next video until you scroll to it.", @{@"was": @"prefetch preload kill", @"note": @"The next video takes a moment to start.", @"skip": @"Videos would start slower"}),
        ], nil),
        part(@"Text", @[
            row(@"sov_danmaku", @"Comments over the video", @"Shows comments floating across long videos.", @{@"was": @"danmaku bullet comments"}),
        ], nil),
    ]),

    group(@"Privacy", @"hand.raised.fill", UIColor.systemTealColor, @"Trackers, contacts and who can see you", @[
        part(@"Trackers", @[
            row(@"sov_idfaZero", @"Hide your advertising ID", @"Hides the number that companies use to follow you from app to app.", @{@"was": @"idfa zeroing"}),
            row(@"sov_adBeaconBlock", @"Block outside ad trackers", @"Stops other companies from finding out which ads you saw.", @{@"was": @"3rd-party ad-beacon block"}),
            row(@"sov_silenceOMSDK", @"Stop ad measurement", @"Stops advertisers from finding out how long you looked at an ad.", @{@"was": @"silence ad telemetry omsdk"}),
            row(@"sov_appsflyerFirewall", @"Keep your email from AppsFlyer", @"Keeps TikTok from giving your email to AppsFlyer, a company that matches ads to people.", @{@"was": @"appsflyer pii firewall"}),
        ], nil),
        part(@"Your phone", @[
            row(@"sov_contactsBlock", @"Keep your contacts private", @"TikTok sees an empty address book, so it can\u2019t find your contacts for you either.", @{@"was": @"contacts block"}),
            row(@"sov_pasteboardBlock", @"Hide what you copied", @"Stops TikTok from reading what you copied in other apps.", @{@"was": @"pasteboard firewall", @"note": @"You can't paste into TikTok while this is on.", @"skip": @"You couldn't paste into TikTok"}),
            row(@"sov_locationStarve", @"Hide your location", @"Stops TikTok from finding out where you are.", @{@"was": @"location starvation", @"note": @"Nearby stops working.", @"skip": @"Nearby would stop working"}),
            row(@"sov_motionFreeze", @"Hide how your phone moves", @"Stops TikTok from reading your phone\u2019s motion sensors.", @{@"was": @"motion sensor freeze gyro", @"note": @"Effects that follow your movement stop working.", @"skip": @"Some effects would stop working"}),
            row(@"sov_lock", @"Lock TikTok", @"Asks for Face ID or your passcode when you open TikTok.", @{@"was": @"app lock", @"yours": @YES}),
        ], nil),
        part(@"Who can see you", @[
            row(@"sov_ghostRead", @"Read messages quietly", @"People don\u2019t see that you read their message.", @{@"was": @"ghost read"}),
            row(@"sov_storyQuiet", @"Watch stories quietly", @"People don\u2019t see that you watched their story.", @{@"was": @"unseen anonymous ghost story views viewer list", @"note": @"Likes and replies still show your name."}),
            row(@"sov_profileQuiet", @"Visit profiles quietly", @"People don\u2019t see that you looked at their profile.", @{@"was": @"profile views unseen anonymous visitor ghost"}),
            row(@"sov_silentTyping", @"Type quietly", @"People don\u2019t see when you\u2019re typing a message to them.", @{@"was": @"silent typing"}),
            row(@"sov_appearOffline", @"Appear offline", @"People don\u2019t see when you\u2019re online. You can still see when they are.", @{@"was": @"appear offline"}),
            row(@"sov_invisibleLists", @"Allow hiding follower lists", @"Adds TikTok\u2019s setting for who can see your follower lists, if you don\u2019t have it yet.", @{@"was": @"invisible follower following"}),
            button(@"Who can see your follower lists", @"Opens TikTok's own setting.", ^(UIViewController *from) { sovOpenListVisibility(from); }),
        ], nil),
        part(@"TikTok could notice you using these", @[
            row(@"sov_eventPipeDrop", @"Only tell TikTok when I open and close the app", @"Keeps everything else you do out of TikTok\u2019s log.", @{@"was": @"event-pipe selective drop", @"risk": kNoticed}),
            row(@"sov_heimdallrStub", @"Turn off performance reports", @"Turns off the tool TikTok uses to report crashes and slowdowns.", @{@"was": @"heimdallr apm stub", @"risk": kNoticed}),
        ], nil),
    ]),

    group(@"Comments and profiles", @"bubble.left.and.bubble.right.fill", UIColor.systemPinkColor, @"Fewer accidental likes, longer comments, more details", @[
        part(@"Ask me before I tap", @[
            row(@"sov_askLike", @"Ask before I like a video", @"Asks if you\u2019re sure, so you don\u2019t like a video by accident.", @{@"was": @"like confirmation", @"skip": @"Sovereign would ask you every time you tap"}),
            row(@"sov_askFollow", @"Ask before I follow someone", @"Asks if you\u2019re sure when you tap Follow on a video or a profile.", @{@"was": @"follow confirmation", @"skip": @"Sovereign would ask you every time you tap"}),
            row(@"sov_askSend", @"Ask before I send something with one tap", @"Asks if you\u2019re sure when a single tap would send a video, repost it or post an emoji.", @{@"was": @"accident accidental share quick share send friend hold share comment emoji", @"keep": @YES}),
            row(@"sov_noHoldRepost", @"Don\u2019t repost when I hold Like", @"Holding the heart does nothing. You can still repost from Share.", @{@"was": @"accidental repost long press hold like button", @"keep": @YES}),
            row(@"sov_askCommentLike", @"Ask before I like a comment", @"Asks if you\u2019re sure, so you don\u2019t like a comment by accident.", @{@"was": @"like comment confirmation", @"skip": @"Sovereign would ask you every time you tap"}),
            row(@"sov_askCommentDislike", @"Ask before I dislike a comment", @"Asks if you\u2019re sure, so you don\u2019t dislike a comment by accident.", @{@"was": @"dislike comment confirmation", @"skip": @"Sovereign would ask you every time you tap"}),
        ], nil),
        part(@"Comments", @[
            row(@"sov_longComments", @"Write longer comments", @"Lets you write comments up to 500 characters.", @{@"was": @"extended comments"}),
            row(@"sov_rethinkNagRemoval", @"Don\u2019t ask me to rethink comments", @"Skips TikTok\u2019s \u201CAre you sure?\u201D before you post a comment.", @{@"was": @"rethink nag removal"}),
            row(@"sov_commentKeywordMute", @"Always filter comments", @"Always hides comments with the words you listed in TikTok\u2019s own privacy settings.", @{@"was": @"keyword comment muting"}),
        ], nil),
        part(@"Profiles", @[
            row(@"sov_followCheck", @"Tell me when a follow gets undone", @"TikTok sometimes undoes a follow without telling you. Sovereign tells you when that happens.", @{@"was": @"follow did not stick unfollow", @"note": @"Checks the person you followed once, a few seconds after you follow them."}),
            row(@"sov_savePictures", @"Save profile pictures", @"Touch and hold a profile picture to save it.", @{@"was": @"profile save"}),
            row(@"sov_copyBios", @"Copy bios", @"Touch and hold a bio to copy the text.", @{@"was": @"profile copy"}),
            row(@"sov_thumbLikes", @"Show likes on profile videos", @"Shows how many likes each video on a profile has.", @{@"was": @"video like count"}),
            row(@"sov_thumbDates", @"Show dates on profile videos", @"Shows when each video on a profile was posted.", @{@"was": @"video upload date"}),
            row(@"sov_howManyVideos", @"Show how many videos someone posted", @"Shows the number of videos at the top of a profile, next to the likes.", @{@"was": @"video count"}),
            row(@"sov_longBio", @"Write a longer bio", @"Lets you write a bio up to 222 characters.", @{@"was": @"extended bio"}),
        ], nil),
        part(@"Warnings on videos", @[
            row(@"sov_showCovered", @"Show blurred videos", @"Shows sensitive videos without TikTok\u2019s blur.", @{@"was": @"disable sensitive content"}),
            row(@"sov_noWarnings", @"Hide warning labels", @"Hides the warning banners TikTok puts on videos.", @{@"was": @"disable warnings"}),
        ], nil),
    ]),

    group(@"Camera and posting", @"camera.fill", UIColor.systemPurpleColor, @"Recording, effects and uploads", @[
        part(@"Uploads", @[
            row(@"sov_postHD", @"Post in HD", @"Turns on TikTok\u2019s HD option every time you post.", @{@"was": @"upload hd"}),
            row(@"sov_forceHDUpload", @"Always offer HD posting", @"Shows TikTok\u2019s HD option even when TikTok hides it.", @{@"was": @"force hd 1080p upload"}),
            row(@"sov_killRecompression", @"Don\u2019t compress my videos twice", @"Skips the extra compression TikTok does before you post.", @{@"was": @"kill upload re-compression bitrate"}),
            row(@"sov_unlockDuetStitch", @"Duet and Stitch anything", @"Lets you Duet and Stitch videos that TikTok normally doesn\u2019t allow.", @{@"was": @"unlock duet stitch"}),
        ], nil),
        part(@"Recording", @[
            row(@"sov_extendedRecording", @"Record up to 10 minutes", @"Lets you record for up to 10 minutes and use a whole song.", @{@"was": @"extended recording"}),
            row(@"sov_unlockEffects", @"Allow every effect", @"Lets you use every effect in modes where TikTok normally limits them.", @{@"was": @"unlock all effects allowlist"}),
            row(@"sov_greenScreenAnywhere", @"Use any effect as a green screen", @"Shows the background picker for every effect.", nil),
            row(@"sov_voiceEffects", @"Voice effects everywhere", @"Shows voice effects every time you edit a video.", @{@"was": @"full voice-effect suite"}),
            row(@"sov_editorPro", @"Turn on Editor Pro", @"Gives you TikTok\u2019s editor with more than one track.", @{@"was": @"unlock editor pro timeline"}),
            row(@"sov_teleprompter", @"Teleprompter", @"Scrolls your script on the screen while you record.", @{@"was": @"ai teleprompter unlock"}),
            row(@"sov_unlockedSpeed", @"Always show the speed option", @"Shows the speed option every time you edit a clip.", @{@"was": @"unlocked speed control"}),
        ], nil),
    ]),

    group(@"Region and extras", @"globe", UIColor.systemGrayColor, @"Region, LIVE button, tools for finding ads", @[
        part(@"Region", @[
            row(@"sov_regionOn", @"Change region", @"Makes TikTok think you\u2019re in another country.", @{@"was": @"enable region changing", @"yours": @YES}),
            @{@"title": @"Region", @"detail": @"", @"was": @"regions country", @"needs": @"sov_regionOn", @"region": @YES,
              @"action": ^(UIViewController *from) { [from.navigationController pushViewController:[SovRegionPicker new] animated:YES]; }},
        ], nil),
        part(@"LIVE button", @[
            row(@"sov_liveButton", @"Change the LIVE button", @"Lets the LIVE button at the top left of your feed open something else.", @{@"was": @"live button action", @"yours": @YES}),
            row(@"sov_liveButtonOpens", @"What the LIVE button opens", @"", @{@"choices": @[@[@"LIVE, as usual", @0], @[@"Sovereign", @1]], @"default": @0, @"needs": @"sov_liveButton", @"was": @"live button actions"}),
        ], nil),
        part(@"Links", @[
            row(@"sov_ownBrowser", @"Open links in your browser", @"Opens links in your browser instead of inside TikTok.", @{@"was": @"always open safari", @"yours": @YES}),
        ], nil),
        part(@"Tools", @[
            row(@"sov_inspector", @"Screen inspector", @"Hold two fingers anywhere on the screen to copy what\u2019s under them.", @{@"was": @"surface inspector diagnostics", @"yours": @YES}),
        ], nil),
    ]),
    ];
}

// What the home screen knows about rows that modules register: the registry only
// carries a title and a detail.
static NSDictionary *extraFor(NSString *key) {
    return @{
        @"sov_recorder": @{@"skip": @"This is a tool for finding ads", @"yours": @YES},
        // "Just the ads" keeps these: they are what you chose yourself, or only explain and remember.
        @"sov_hub": @{@"keep": @YES}, @"sov_hubBadge": @{@"keep": @YES}, @"sov_hubGuess": @{@"keep": @YES}, @"sov_news": @{@"keep": @YES}, @"sov_journal": @{@"keep": @YES},
        @"sov_rules": @{@"keep": @YES}, @"sov_player": @{@"keep": @YES}, @"sov_player_keep": @{@"keep": @YES},
        @"sov_player_listen": @{@"keep": @YES}, @"sov_session_ahead": @{@"keep": @YES},
        @"sov_player_sheet": @{@"keep": @YES},
        @"sov_journal_back": @{@"keep": @YES}, @"sov_journal_later": @{@"keep": @YES}, @"sov_journal_remind": @{@"keep": @YES},
        @"sov_privacy_links": @{@"keep": @YES}, @"sov_player_send": @{@"keep": @YES}, @"sov_player_shot": @{@"keep": @YES}, @"sov_player_maps": @{@"keep": @YES}, @"sov_player_music": @{@"keep": @YES},
        @"sov_player_even": @{@"skip": @"Could make some videos too quiet"},
        @"sov_session": @{@"skip": @"Part of Calm"},
        @"sov_session_night": @{@"skip": @"Part of Calm"},
        @"sov_session_noLine": @{@"skip": kTaste, @"needs": @"sov_session"},
    }[key];
}

#pragma mark - Where a module's section goes

// First match wins. Words are looked for in the section's title, then its keys.
static NSString *placeFor(NSDictionary *section) {
    static NSArray *places;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ places = @[
        @[@"Region and extras", @[@"recorder", @"inspector", @"diagnos", @"debug", @"experiment"]],
        @[@"Ads and shopping", @[@"ads", @"advert", @"shop", @"sponsor"]],
        @[@"History", @[@"remember", @"history", @"journal"]],
        @[@"Calm", @[@"session", @"time", @"calm", @"break", @"limit", @"bedtime"]],
        @[@"Playing and saving", @[@"player", @"playing", @"playback", @"speed", @"download", @"caption", @"sound", @"to the point"]],
        @[@"Privacy", @[@"privacy", @"track", @"stealth"]],
        @[@"Screen and buttons", @[@"button", @"screen", @"hub"]],
        @[@"Your feed", @[@"rule", @"mute", @"feed", @"filter", @"quiet", @"good ones"]],
        @[@"Comments and profiles", @[@"comment", @"profile"]],
        @[@"Camera and posting", @[@"camera", @"creator", @"upload"]],
    ]; });
    NSString *title = [section[@"title"] lowercaseString];
    NSString *keys = [[[section[@"rows"] valueForKey:@"key"] componentsJoinedByString:@" "] lowercaseString];
    for (NSString *text in @[title, keys]) {
        for (NSArray *p in places) for (NSString *w in p[1]) {
            NSString *pattern = [@"(^|[^a-z])" stringByAppendingString:w];
            if ([text rangeOfString:pattern options:NSRegularExpressionSearch].length) return p[0];
        }
    }
    return nil;
}

// Modules write their own words; only the full stop is made to match.
static NSString *tidy(NSString *detail) {
    unichar last = detail.length ? [detail characterAtIndex:detail.length - 1] : '.';
    return [NSCharacterSet.alphanumericCharacterSet characterIsMember:last] ? [detail stringByAppendingString:@"."] : detail;
}

@implementation SovHomeChange
@end

#pragma mark - Catalog

static NSArray *cachedGroups;
static NSDictionary *cachedRows;
static NSUInteger cachedFor = NSNotFound;

static NSArray *adKeys(void);
NSDictionary<NSString *, NSString *> *SovOldNames(void);          // SovereignMove.m

@implementation SovHomeCatalog

+ (void)p_build {
    @synchronized (self) { [self p_buildLocked]; }
}
+ (void)p_buildLocked {
    NSArray *modules = [SovereignRegistry sections];
    if (cachedGroups && cachedFor == modules.count) return;
    NSMutableSet *taken = [NSMutableSet set];
    for (NSDictionary *s in modules) for (NSDictionary *r in s[@"rows"]) if (r[@"key"]) [taken addObject:r[@"key"]];

    NSArray<SovHomeGroup *> *groups = builtIn();
    // A module that brings its own row for a switch owns it.
    for (SovHomeGroup *g in groups) {
        NSMutableArray *sections = [NSMutableArray array];
        for (NSDictionary *s in g.sections) {
            NSArray *rows = [s[@"rows"] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *r, id _) {
                return !r[@"key"] || ![taken containsObject:r[@"key"]];
            }]];
            if (rows.count) [sections addObject:part(s[@"title"], rows, s[@"footer"])];
        }
        g.sections = sections;
    }
    NSMutableArray *rest = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray *> *placed = [NSMutableDictionary dictionary];
    for (NSDictionary *s in modules) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *r in s[@"rows"]) {
            NSMutableDictionary *full = [r mutableCopy];
            full[@"detail"] = tidy(r[@"detail"]);
            if (r[@"key"]) [full addEntriesFromDictionary:extraFor(r[@"key"]) ?: @{}];
            [rows addObject:full];
        }
        NSString *at = placeFor(s);
        NSMutableArray *list = !at ? rest : (placed[at] ?: (placed[at] = [NSMutableArray array]));
        [list addObject:part(s[@"title"], rows, nil)];
    }
    // New things first, except next to the developer tools.
    for (SovHomeGroup *g in groups) {
        NSArray *list = placed[g.title] ?: @[];
        g.sections = [g.title isEqual:@"Region and extras"] ? [g.sections arrayByAddingObjectsFromArray:list] : [list arrayByAddingObjectsFromArray:g.sections];
    }
    groups = [groups filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"sections.@count > 0"]];
    if (rest.count) {
        SovHomeGroup *extra = group(@"Testing", @"hammer.fill", UIColor.systemGrayColor, [[rest valueForKey:@"title"] componentsJoinedByString:@", "], rest);
        groups = [groups arrayByAddingObject:extra];              // only in a tester build. A module nobody placed shows up here too
    }
    NSMutableDictionary *byKey = [NSMutableDictionary dictionary];
    for (SovHomeGroup *g in groups) for (NSDictionary *r in g.rows) if (r[@"key"]) byKey[r[@"key"]] = r;
    cachedGroups = groups;
    cachedRows = byKey;
    cachedFor = modules.count;
}

// One switch here can stand for many: turning it off or on takes all of them along.
+ (NSArray<SovHomeRow *> *)basics {
    [self p_build];
    NSArray *ads = adKeys();
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@{@"key": ads[0], @"also": [ads subarrayWithRange:NSMakeRange(1, ads.count - 1)], @"title": @"Block ads and Shop", @"detail": @"Blocks ads in your feed, search, comments and LIVE, even when TikTok doesn\u2019t label them."}];
    void (^add)(NSString *, NSString *, NSString *) = ^(NSString *key, NSString *title, NSString *detail) {
        NSMutableDictionary *r = [cachedRows[key] mutableCopy];
        if (!r) return;
        r[@"title"] = title; r[@"detail"] = detail;
        [rows addObject:r];
    };
    add(@"sov_noLive", @"No LIVEs in your feed", @"Hides LIVEs, except from people you follow. The LIVE tab is still there.");
    add(@"sov_dedupe", @"No repeat videos", @"Videos you've already seen don't show up again.");
    add(@"sov_drop_ai", @"No AI videos", @"Hides videos that are labeled or tagged as AI.");
    add(@"sov_calm_drain", @"Help me stop scrolling", @"The longer you scroll, the more TikTok fades. Then your feed stops.");
    if ([self isOn:@"sov_calm_drain"]) {
        add(@"sov_calm_color", @"Fade the picture", @"");
        if ([self isOn:@"sov_calm_color"]) add(@"sov_calm_drainHow", @"How your videos fade", @"");
        add(@"sov_calm_soft", @"Fade the sound", @"");
    }
    add(@"sov_nextByItself", @"Go to the next video by itself", @"When a video ends, TikTok goes to the next one.");
    add(@"sov_bg_audio", @"Play with the screen off", @"Your video keeps playing when you lock your phone, with headphones or in the car.");
    add(@"sov_lock", @"Lock TikTok", @"Asks for Face ID or your passcode when you open TikTok.");
    return rows;
}

+ (NSArray<SovHomeGroup *> *)groups { [self p_build]; return cachedGroups; }
+ (NSDictionary *)rowForKey:(NSString *)key { [self p_build]; return key ? cachedRows[key] : nil; }
+ (NSString *)titleForKey:(NSString *)key {
    NSString *title = [self rowForKey:key][@"title"];
    if (title) return title;
    for (NSDictionary *r in cachedRows.allValues) if ([r[@"also"] containsObject:key]) return r[@"title"];
    return nil;
}

+ (NSArray<NSDictionary *> *)search:(NSString *)text {
    NSMutableArray *words = [[text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet] mutableCopy];
    [words removeObject:@""];
    if (!words.count) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (SovHomeGroup *g in self.groups) {
        NSMutableArray *hits = [NSMutableArray array];
        for (NSDictionary *s in g.sections) for (NSDictionary *r in s[@"rows"]) {
            NSString *hay = [NSString stringWithFormat:@"%@ %@ %@ %@ %@", r[@"title"], r[@"detail"] ?: @"", r[@"was"] ?: @"", s[@"title"], g.title];
            BOOL all = YES;
            for (NSString *w in words) {
                all &= [hay rangeOfString:w options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].length > 0;
            }
            if (all) [hits addObject:r];
        }
        if (hits.count) [out addObject:@{@"title": g.title, @"rows": hits}];
    }
    return out;
}

#pragma mark - Reading and writing

+ (NSString *)waitsFor:(SovHomeRow *)row {
    NSString *first = nil, *key = row[@"needs"];
    for (int i = 0; key && i < 5; i++, key = [self rowForKey:key][@"needs"]) if (![self isOn:key]) first = key;
    return first;
}

+ (BOOL)isOn:(NSString *)key {
    if (sovStored(key)) return YES;
    for (NSString *other in [self rowForKey:key][@"also"]) if (sovStored(other)) return YES;
    return NO;
}

static void store(NSString *key, id value) {
    [SovereignMeet settled:key];
    if (value && value != (id)[NSNull null]) [ud() setObject:value forKey:key]; else [ud() removeObjectForKey:key];
}

static void settle(void) {
    // Gray and the time limit are applied by a timer; don't make people wait for it.
    if (UIApplication.sharedApplication) [[SovereignWellbeing shared] refresh];
}

+ (void)set:(BOOL)on row:(SovHomeRow *)row {
    store(row[@"key"], @(on));
    for (NSString *other in row[@"also"]) store(other, @(on));
    settle();
}

#pragma mark - Conflicts

+ (NSArray<NSDictionary *> *)p_rivals {
    NSString *repeats = @"TikTok doesn't know what you've seen, so it sends it again. Sovereign skips those, but your feed gets shorter.";
    return @[
        @{@"a": @"sov_ghost", @"b": @"sov_dedupe", @"text": repeats},
        @{@"a": @"sov_eventPipeDrop", @"b": @"sov_dedupe", @"text": repeats},
        // -[TTKMediaPlaybackCore videoEngineDidFinish:error:] only reports a loop, which is
        // what moves the feed on, when looping is allowed.
        @{@"a": @"sov_loopKiller", @"b": @"sov_nextByItself", @"text": @"A video that only plays once never moves on to the next one."},
        @{@"a": @"sov_autoplayOff", @"b": @"sov_nextByItself", @"text": @"The next video starts paused."},
    ];
}
+ (NSArray<NSDictionary *> *)conflicts {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *c in [self p_rivals]) if ([self isOn:c[@"a"]] && [self isOn:c[@"b"]]) [out addObject:c];
    return out;
}
+ (NSString *)rival:(NSString *)key {
    for (NSDictionary *c in [self p_rivals]) {
        if ([c[@"a"] isEqual:key] && [self isOn:c[@"b"]]) return c[@"b"];
        if ([c[@"b"] isEqual:key] && [self isOn:c[@"a"]]) return c[@"a"];
    }
    return nil;
}
+ (NSString *)conflictFor:(NSString *)key {
    NSString *rival = [self rival:key];
    if (!rival) return nil;
    for (NSDictionary *c in [self p_rivals]) {
        if (([c[@"a"] isEqual:key] && [c[@"b"] isEqual:rival]) || ([c[@"b"] isEqual:key] && [c[@"a"] isEqual:rival])) {
            return [NSString stringWithFormat:@"Works against \"%@\". %@", [self titleForKey:rival], c[@"text"]];
        }
    }
    return nil;
}

#pragma mark - Presets

static NSArray *adKeys(void) {
    return @[@"sov_ads", @"sov_dropDisguised", @"sov_dropLiveShop", @"sov_dropPromoText", @"sov_killSearchAds", @"sov_commentAdExcision",
             @"sov_skipTopViewAds", @"sov_noPersonalizedAds", @"sov_skipShopVideos", @"sov_killShopCard", @"sov_killShopTab",
             @"sov_killProductAnchors", @"sov_killEcomStickers", @"sov_killLiveShopping",
             @"sov_idfaZero", @"sov_adBeaconBlock", @"sov_silenceOMSDK", @"sov_appsflyerFirewall"];
}

+ (NSArray<SovHomeRow *> *)p_switches {
    NSMutableArray *out = [NSMutableArray array];
    for (SovHomeGroup *g in self.groups) for (NSDictionary *r in g.rows) {
        if (r[@"key"] && !r[@"choices"] && !r[@"text"]) [out addObject:r];
    }
    return out;
}

static NSString *whyLeftAlone(NSDictionary *r) {
    if (r[@"skip"]) return r[@"skip"];
    if (r[@"risk"]) return @"TikTok could notice it";
    return [r[@"yours"] boolValue] ? kYours : nil;
}

+ (NSArray<NSDictionary *> *)presets {
    NSMutableDictionary *justAds = [NSMutableDictionary dictionary];
    for (NSDictionary *r in [self p_switches]) if (![r[@"yours"] boolValue] && ![r[@"keep"] boolValue]) justAds[r[@"key"]] = @NO;
    for (NSString *k in adKeys()) justAds[k] = @YES;

    NSMutableDictionary *calm = [NSMutableDictionary dictionary];
    // The session module's question does the work of the older limit and checkpoints.
    for (NSString *k in @[@"sov_session"]) calm[k] = @YES;
    for (NSString *k in [adKeys() arrayByAddingObjectsFromArray:@[@"sov_loopKiller",
             @"sov_killRedDots", @"sov_killNudge", @"sov_vanityCountBlackout", @"sov_silenceLivePush", @"sov_killBubbles",
             @"sov_killGuides", @"sov_noStrangerInjection", @"sov_noAccountPages", @"sov_killFeedSearchBar"]]) calm[k] = @YES;
    calm[@"sov_nextByItself"] = @NO;
    calm[@"sov_dedupe"] = @YES;
    for (NSString *k in @[@"sov_calm_last", @"sov_calm_asleep", @"sov_calm_good", @"sov_calm_dull", @"sov_calm_drain", @"sov_calm_recap", @"sov_calm_breath"]) if ([self rowForKey:k]) calm[k] = @YES;

    // What others and other companies get to know. The switches that would break something
    // (pasting, Nearby, effects) and those TikTok could notice are left to you.
    NSMutableDictionary *private = [NSMutableDictionary dictionary];
    for (NSString *k in [adKeys() arrayByAddingObjectsFromArray:@[@"sov_contactsBlock", @"sov_ghostRead", @"sov_storyQuiet", @"sov_profileQuiet",
             @"sov_silentTyping", @"sov_appearOffline", @"sov_invisibleLists", @"sov_privacy_links"]]) if ([self rowForKey:k]) private[k] = @YES;

    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (NSDictionary *r in [self p_switches]) if (!whyLeftAlone(r)) all[r[@"key"]] = @YES;

    // A preset that turns one switch on turns the one it fights off.
    for (NSMutableDictionary *values in @[justAds, calm, private, all]) {
        for (NSDictionary *c in [self p_rivals]) if ([values[c[@"b"]] boolValue] && !values[c[@"a"]]) values[c[@"a"]] = @NO;
    }

    // What somebody has who never chose anything. What you wrote yourself, rules and lists, is not in it.
    NSMutableDictionary *start = [NSMutableDictionary dictionary];
    NSDictionary *first = [self defaultValues];
    for (NSDictionary *r in [self p_switches]) if (![r[@"yours"] boolValue]) start[r[@"key"]] = @([first[r[@"key"]] isKindOfClass:[NSNumber class]] && [first[r[@"key"]] boolValue]);

    return @[
        @{@"title": @"Recommended", @"symbol": @"crown.fill", @"values": start,
          @"detail": @"The settings Sovereign starts with. You won\u2019t see ads, Shop videos, LIVEs from strangers or repeat videos."},
        @{@"title": @"Just the ads", @"symbol": @"nosign", @"values": justAds,
          @"detail": @"Normal TikTok without ads, the Shop and ad trackers. You keep your rules, history and playback settings. Most other settings turn off."},
        @{@"title": @"Calm", @"symbol": @"leaf.fill", @"values": calm,
          @"detail": @"You won\u2019t see ads, red dots or streaks, and Sovereign helps you stop scrolling."},
        @{@"title": @"Private", @"symbol": @"hand.raised.fill", @"values": private,
          @"detail": @"You won\u2019t get ads or ad trackers. People don\u2019t see that you read their message, watched their story, visited their profile or that you\u2019re online."},
        @{@"title": @"Everything on", @"symbol": @"square.stack.3d.up.fill", @"values": all, @"all": @YES,
          @"detail": @"Turns on every setting that isn\u2019t risky, doesn\u2019t break anything and doesn\u2019t remove buttons."},
    ];
}

+ (NSArray<NSDictionary *> *)leftAlone {
    NSDictionary *everything = self.presets.lastObject[@"values"];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *r in [self p_switches]) {
        NSString *why = whyLeftAlone(r);
        if (why && !everything[r[@"key"]]) [out addObject:@{@"title": r[@"title"], @"why": why}];
    }
    return out;
}

// What Sovereign remembers rather than what you chose.
static BOOL isMemory(NSString *key) {
    return [@[@"sov_seen_ids", @"sov_vids_session", @"sov_vids_today", @"sov_today_stamp", @"sov_calm_breathLog", @"sov_newsState", @"sov_storyQuietSeen", @"sov_crashes", @"sov_setup", @"sov_meet", @"sov_meetLog", @"sov_calm_fadeTold", @"sov_newDefaults", @"sov_welcomed", @"sov_moved", @"sov_hadBefore", @"sov_tipsLog", @"sov_calm_onlyUntil", kUndo] containsObject:key];
}
// Choices that belong to today. They stay out of a backup, but starting over ends them.
static BOOL isPassing(NSString *key) {
    return [@[@"sov_session_last", @"sov_session_tonight", @"sov_session_manual", @"sov_rulesPausedUntil"] containsObject:key];
}

+ (NSDictionary *)defaultValues {
    NSDictionary *registered = [ud() volatileDomainForName:NSRegistrationDomain];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    [self p_build];
    // Numbers, lists and times that other screens keep. They have no first-day value
    // here, so they go back to never having been set.
    for (NSString *key in [ud() dictionaryRepresentation]) {
        if ([key hasPrefix:@"sov_"] && !isMemory(key)) out[key] = [NSNull null];
    }
    for (NSString *key in cachedRows) {
        NSDictionary *r = cachedRows[key];
        if (r[@"text"]) out[key] = @"";
        else if (r[@"choices"]) out[key] = registered[key] ?: r[@"default"];
        else out[key] = @([registered[key] boolValue]);
        for (NSString *other in r[@"also"]) [out removeObjectForKey:other];
    }
    return out;
}

#pragma mark - Changes

static NSString *readable(NSDictionary *r, id value) {
    for (NSArray *c in r[@"choices"]) if ([c[1] isEqual:value]) return c[0];
    if ([value isKindOfClass:[NSDictionary class]]) return value[@"name"] ?: value[@"area"] ?: @"changed";
    if ([value isKindOfClass:[NSString class]]) return [value length] ? value : @"nothing";
    if ([value isKindOfClass:[NSNumber class]]) return [value stringValue];
    return value ? @"changed" : @"nothing";
}

+ (id)p_current:(NSString *)key row:(NSDictionary *)r {
    if (r[@"choices"]) return [ud() objectForKey:key] ?: r[@"default"];
    if (r[@"text"]) return [ud() stringForKey:key] ?: @"";
    return r ? @([self isOn:key]) : [ud() objectForKey:key];
}

+ (NSArray<SovHomeChange *> *)changesTo:(NSDictionary *)values {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *done = [NSMutableSet set];
    NSDictionary *registered = [ud() volatileDomainForName:NSRegistrationDomain];
    void (^consider)(NSString *, NSDictionary *) = ^(NSString *key, NSDictionary *r) {
        id want = values[key];
        if (!want || [done containsObject:key]) return;
        [done addObject:key];
        SovHomeChange *c = [SovHomeChange new];
        c.key = key;
        c.value = want;
        if ([key isEqual:SovHomeRulesKey]) {
            NSUInteger n = [[SovereignRules shared] readImport:want error:nil].fresh.count;
            c.title = n == 1 ? @"Adds 1 rule" : [NSString stringWithFormat:@"Adds %lu rules", (unsigned long)n];
            c.detail = @"Adds the rules you don\u2019t have yet. You keep everything you\u2019ve muted since then.";
            if (n) [out addObject:c];
            return;
        }
        id have = want == [NSNull null] ? [ud() objectForKey:key] : [self p_current:key row:r];
        if (want == [NSNull null] ? !have || [have isEqual:registered[key]] : [have isEqual:want]) return;
        BOOL isSwitch = r && !r[@"choices"] && !r[@"text"];
        c.title = r[@"title"] ?: [key isEqual:@"sov_region"] ? @"Region" : nil;
        if (isSwitch) {
            c.turnsOn = [want boolValue];
            c.turnsOff = !c.turnsOn;
            c.detail = r[@"detail"];
        } else {
            c.detail = [NSString stringWithFormat:@"From %@ to %@", readable(r, have), readable(r, want)];
        }
        [out addObject:c];
    };
    // In the order of the screens, then whatever has no row.
    for (SovHomeGroup *g in self.groups) for (NSDictionary *r in g.rows) if (r[@"key"]) consider(r[@"key"], r);
    for (NSString *key in [values.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        BOOL alias = NO;
        for (NSDictionary *r in cachedRows.allValues) alias |= [r[@"also"] containsObject:key];
        if (!alias) consider(key, [self rowForKey:key]);
    }
    return out;
}

+ (void)apply:(NSArray<SovHomeChange *> *)changes named:(NSString *)name {
    NSMutableDictionary *before = [NSMutableDictionary dictionary];
    NSMutableArray *absent = [NSMutableArray array], *rules = [NSMutableArray array];
    for (SovHomeChange *c in changes) {
        if (c.skipped) continue;
        if ([c.key isEqual:SovHomeRulesKey]) {
            NSArray<SovRule *> *fresh = [[SovereignRules shared] readImport:c.value error:nil].fresh;
            [[SovereignRules shared] add:fresh saying:nil];
            [rules addObjectsFromArray:[fresh valueForKey:@"ruleID"]];
            continue;
        }
        NSDictionary *r = [self rowForKey:c.key];
        for (NSString *key in [@[c.key] arrayByAddingObjectsFromArray:r[@"also"] ?: @[]]) {
            id old = [ud() objectForKey:key];
            if (old) before[key] = old; else [absent addObject:key];
            store(key, c.value);
        }
    }
    if (!before.count && !absent.count && !rules.count) return;
    [SovereignMeet settled:nil];
    [ud() setObject:@{@"name": name ?: @"", @"before": before, @"absent": absent, @"rules": rules} forKey:kUndo];
    settle();
}
+ (NSString *)undoName {
    NSDictionary *u = [ud() dictionaryForKey:kUndo];
    return [u[@"name"] isKindOfClass:[NSString class]] ? u[@"name"] : nil;
}
+ (void)undo {
    NSDictionary *u = [ud() dictionaryForKey:kUndo];
    [u[@"before"] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) { store(key, value); }];
    for (NSString *key in u[@"absent"]) store(key, nil);
    NSArray *added = u[@"rules"];
    if (added.count) {
        [[SovereignRules shared] remove:[[SovereignRules shared].rules filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovRule *r, id _) {
            return [added containsObject:r.ruleID];
        }]] saying:nil];
    }
    [ud() removeObjectForKey:kUndo];
    settle();
}

#pragma mark - Backup

+ (NSDictionary *)snapshot {
    [self p_build];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    // Modules keep more than switches under sov_ (lists, times). Take those too.
    [[ud() dictionaryRepresentation] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) {
        if (([key hasPrefix:@"sov_"] && !isMemory(key) && !isPassing(key))) out[key] = value;
    }];
    for (NSString *key in cachedRows) {
        out[key] = [self p_current:key row:cachedRows[key]];
        for (NSString *other in cachedRows[key][@"also"]) out[other] = out[key];
    }
    return out;
}

+ (NSData *)backup {
    NSDictionary *file = @{@"Sovereign": @2, @"saved": [NSDate date], @"settings": [self snapshot], SovHomeRulesKey: [[SovereignRules shared] exportData] ?: [NSData data],
                           @"TikTok": [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @""};
    return [NSPropertyListSerialization dataWithPropertyList:file format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
}

+ (NSDictionary *)readBackup:(NSData *)data error:(NSString **)problem {
    id file = data.length ? [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil] : nil;
    if (![file isKindOfClass:[NSDictionary class]] || ![file[@"Sovereign"] isKindOfClass:[NSNumber class]] || ![file[@"settings"] isKindOfClass:[NSDictionary class]]) {
        if (problem) *problem = @"This isn't a Sovereign backup.";
        return nil;
    }
    [self p_build];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    [file[@"settings"] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) {
        if ([key isKindOfClass:[NSString class]] && SovOldNames()[key]) key = SovOldNames()[key];        // from before the names changed
        if (![key isKindOfClass:[NSString class]] || isMemory(key) || isPassing(key)) return;
        NSDictionary *r = cachedRows[key];
        BOOL fits;
        if (r[@"text"]) fits = [value isKindOfClass:[NSString class]];
        else if (r) fits = [value isKindOfClass:[NSNumber class]];
        else if ([key isEqual:@"sov_region"]) {
            fits = [value isKindOfClass:[NSDictionary class]];
            fits = fits && [value[@"code"] isKindOfClass:[NSString class]] && [SovRegion code:value[@"code"]];
        } else {
            id now = [ud() objectForKey:key];
            BOOL alias = NO;
            for (NSDictionary *other in cachedRows.allValues) alias |= [other[@"also"] containsObject:key];
            fits = [key hasPrefix:@"sov_"] || alias;
            for (Class kind in @[[NSString class], [NSNumber class], [NSArray class], [NSDictionary class], [NSData class], [NSDate class]]) {
                if ([now isKindOfClass:kind]) fits = fits && [value isKindOfClass:kind];
            }
        }
        if (fits) out[key] = value;
    }];
    NSData *rules = file[SovHomeRulesKey];
    if ([rules isKindOfClass:[NSData class]] && [[SovereignRules shared] readImport:rules error:nil]) out[SovHomeRulesKey] = rules;
    if (!out.count) {
        if (problem) *problem = @"This backup is empty.";
        return nil;
    }
    return out;
}
@end
