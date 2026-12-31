#import "SovHomeAsk.h"
#import "../SovereignBreath.h"
#import "../SovereignGlass.h"
#import "../SovereignJournal.h"
#import "../SovereignSession.h"

static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static NSInteger number(NSString *key) { id v = [ud() objectForKey:key]; return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0; }

static NSDictionary *answer(NSString *title, id detail, NSString *art, NSDictionary *set, NSDictionary *more) {
    NSMutableDictionary *a = [@{@"title": title, @"set": set} mutableCopy];
    a[@"detail"] = detail; a[@"art"] = art;
    [a addEntriesFromDictionary:more ?: @{}];
    return a;
}
static NSDictionary *all(NSArray *keys, BOOL on) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in keys) d[k] = @(on);
    return d;
}
static NSDictionary *with(NSDictionary *a, NSDictionary *b) { NSMutableDictionary *d = [a mutableCopy]; [d addEntriesFromDictionary:b]; return d; }
static NSDictionary *tile(NSString *title, NSString *symbol, NSArray *keys) {
    NSMutableDictionary *t = [@{@"title": title, @"symbol": symbol, @"set": all(keys, YES), @"unset": all(keys, NO)} mutableCopy];
    if (keys.count == 1) t[@"key"] = keys[0];
    return t;
}
static NSDictionary *question(NSString *ask, NSString *kind, NSArray *list, NSDictionary *more) {
    NSMutableDictionary *q = [@{@"ask": ask, @"kind": kind} mutableCopy];
    q[[kind isEqual:@"hide"] || [kind isEqual:@"keep"] ? @"tiles" : [kind isEqual:@"rows"] ? @"rows" : @"answers"] = list;
    [q addEntriesFromDictionary:more ?: @{}];
    return q;
}
// A row that is there already, in other words.
static id said(NSString *row, NSString *title, NSString *detail) { return @{@"row": row, @"title": title, @"detail": detail}; }

static NSString *bedtime(void) {
    NSInteger m = [SovereignSession cutoff];
    NSDate *d = [NSCalendar.currentCalendar dateBySettingHour:m / 60 minute:m % 60 second:0 ofDate:NSDate.date options:0];
    return d ? [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle] : @"";
}
static NSString *listed(NSArray<NSString *> *names, NSString *last) {
    if (names.count < 2) return names.firstObject ?: @"";
    return [NSString stringWithFormat:@"%@ %@ %@", [[names subarrayWithRange:NSMakeRange(0, names.count - 1)] componentsJoinedByString:@", "], last, names.lastObject];
}
// The names of the tiles that are on, for a sentence.
static NSArray<NSString *> *names(NSArray *tiles) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *t in tiles) if (t[@"name"] && [SovHomeAsk isChosen:t]) [out addObject:t[@"name"]];
    return out;
}
// What stops working while a tile is on is said once, below all of them.
static NSString *notes(NSArray *tiles) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *t in tiles) if (t[@"note"] && [SovHomeAsk isChosen:t]) [out addObject:t[@"note"]];
    return out.count ? [out componentsJoinedByString:@" "] : nil;
}

static NSString *const kStart = @"This changes the next time you open TikTok.";

#pragma mark - The pages

static NSArray *ads(void) {
    NSArray *labeled = @[@"sov_ads", @"sov_killSearchAds", @"sov_commentAdExcision", @"sov_skipTopViewAds"], *sneaky = @[@"sov_dropDisguised", @"sov_dropPromoText"];
    NSArray *shop = @[@"sov_skipShopVideos", @"sov_killShopCard", @"sov_dropLiveShop", @"sov_killProductAnchors", @"sov_killLiveShopping"];
    NSDictionary *normal = @{@"sov_onlyAds": @NO};
    return @[
        question(@"What should happen to ads?", @"phones", @[
            answer(@"Block them all", @"You won\u2019t see ads, paid videos without a label, or captions that are clearly selling something.", @"noads",
                with(with(normal, all(labeled, YES)), all(sneaky, YES)), @{@"if": @{@"sov_onlyAds": @NO, @"sov_ads": @YES, @"sov_dropDisguised": @YES, @"sov_dropPromoText": @YES}, @"now": @"All ads are blocked"}),
            answer(@"Block labeled ads", @"TikTok\u2019s own ads are gone. Paid videos without a label still show up.", @"labeled",
                with(with(normal, all(labeled, YES)), all(sneaky, NO)), @{@"if": @{@"sov_onlyAds": @NO, @"sov_ads": @YES, @"sov_dropDisguised": @NO, @"sov_dropPromoText": @NO}, @"now": @"Labeled ads are blocked"}),
            answer(@"Leave them in", @"You see the same ads as everybody else.", @"ads",
                with(with(normal, all(labeled, NO)), all(sneaky, NO)), @{@"if": @{@"sov_onlyAds": @NO, @"sov_ads": @NO, @"sov_dropDisguised": @NO, @"sov_dropPromoText": @NO}, @"now": @"Ads aren\u2019t blocked"}),
            answer(@"Show only ads", @"This is for finding deals. For You shows ads, Shop videos and sales pitches, and hides everything else.", @"onlyads",
                @{@"sov_onlyAds": @YES}, @{@"now": @"For You shows only ads"}),
        ], nil),
        question(@"Do you use TikTok Shop?", @"phones", @[
            answer(@"No", @"The Shop tab, Shop videos and product cards are gone.", @"shopnone", with(all(shop, YES), @{@"sov_killShopTab": @YES, @"sov_killEcomStickers": @YES}),
                @{@"if": @{@"sov_skipShopVideos": @YES, @"sov_killShopCard": @YES, @"sov_killShopTab": @YES}, @"now": @"The Shop is hidden"}),
            answer(@"Sometimes", @"You still have the Shop tab, but no Shop videos or product cards in your feed.", @"shopsome", with(all(shop, YES), @{@"sov_killShopTab": @NO, @"sov_killEcomStickers": @NO}),
                @{@"if": @{@"sov_skipShopVideos": @YES, @"sov_killShopCard": @YES, @"sov_killShopTab": @NO}, @"now": @"The Shop is only in its own tab"}),
            answer(@"Yes", @"Sovereign doesn\u2019t hide anything from the Shop.", @"shopall", with(all(shop, NO), @{@"sov_killShopTab": @NO, @"sov_killEcomStickers": @NO, @"sov_killAddToCart": @NO}),
                @{@"if": @{@"sov_skipShopVideos": @NO, @"sov_killShopCard": @NO, @"sov_killShopTab": @NO}, @"now": @"The Shop isn\u2019t hidden"}),
        ], nil),
        question(@"What else should be hidden?", @"hide", @[
            tile(@"Product links", @"link", @[@"sov_killAnchors"]),
            tile(@"Links to places and sounds", @"mappin.and.ellipse", @[@"sov_killPlaces"]),
            tile(@"Suggested searches", @"magnifyingglass", @[@"sov_killFeedSearchBar", @"sov_noCommentSearch"]),
            tile(@"Coins and rewards", @"dollarsign.circle", @[@"sov_noRewards"]),
        ], nil),
    ];
}

static NSArray *feed(void) {
    NSDictionary *(^named)(NSDictionary *, NSString *) = ^(NSDictionary *t, NSString *name) { return with(t, @{@"name": name}); };
    NSArray *tiles = @[
        named(tile(@"LIVEs", @"dot.radiowaves.left.and.right", @[@"sov_noLive"]), @"LIVEs"),
        named(tile(@"Videos you\u2019ve seen", @"arrow.triangle.2.circlepath", @[@"sov_dedupe"]), @"repeats"),
        named(tile(@"AI videos", @"sparkles", @[@"sov_drop_ai"]), @"AI videos"),
        // The photo switch only counts while the filter is on. Off, it leaves the filter alone: a length may be set.
        @{@"title": @"Photo posts", @"symbol": @"photo.on.rectangle", @"name": @"photo posts", @"set": @{@"sov_feed_filter": @YES, @"sov_drop_photos": @YES}, @"unset": @{@"sov_drop_photos": @NO}},
        named(tile(@"Suggested accounts", @"person.2", @[@"sov_noStrangerInjection", @"sov_noAccountPages"]), @"suggested accounts"),
        tile(@"Re-uploads", @"doc.on.doc", @[@"sov_copies"]),
    ];
    BOOL (^any)(void) = ^BOOL { return !number(@"sov_feed_filter") || (!number(@"sov_min_dur") && !number(@"sov_max_dur")); };
    return @[
        question(@"What don\u2019t you want to see?", @"hide", tiles, @{@"footer": @"LIVEs from people you follow still show up. Re-uploads are videos you\u2019ve already seen, posted by somebody else.",
            @"now": ^NSString * { NSArray *n = names(tiles); return n.count ? [@"No " stringByAppendingString:listed(n, @"or")] : nil; }}),
        question(@"How long should videos be?", @"list", @[
            answer(@"Any length", nil, nil, @{@"sov_min_dur": @0, @"sov_max_dur": @0}, @{@"is": any}),
            answer(@"Under a minute", nil, nil, @{@"sov_feed_filter": @YES, @"sov_min_dur": @0, @"sov_max_dur": @60}, @{@"now": @"Only videos under a minute"}),
            answer(@"Over a minute", nil, nil, @{@"sov_feed_filter": @YES, @"sov_min_dur": @60, @"sov_max_dur": @0}, @{@"now": @"Only videos over a minute"}),
        ], nil),
        question(@"Want to narrow it down?", @"rows", @[
            said(@"Rules", @"Mute a word, creator, sound or topic", @"For a day, a week or for good."),
            said(@"My people", @"Watch only people you pick", @"You see their new videos and nothing else."),
        ], nil),
    ];
}

static NSArray *calm(void) {
    NSString *(^limit)(void) = ^NSString * { return [NSString stringWithFormat:@"%ld videos or %ld minutes", (long)MAX(number(@"sov_session_videos"), 1), (long)MAX(number(@"sov_session_minutes"), 1)]; };
    NSString *(^time)(void) = ^NSString * { return bedtime(); };
    // The picture fades the way it will.
    NSInteger how = number(@"sov_calm_drainHow");
    NSString *fade = ![SovHomeCatalog isOn:@"sov_calm_color"] ? @"fadesound" : how == 3 ? @"fadeshrink" : how ? @"fadewater" : @"fade";
    return @[
        question(@"How should your feed end?", @"phones", @[
            answer(@"It slowly fades", ^NSString * {
                long n = number(@"sov_calm_drainAfter");
                return [NSString stringWithFormat:@"Your first %ld videos look normal. Then TikTok slowly fades, and after about %ld videos, your feed stops.", n, 2 * n];
            }, fade, @{@"sov_calm_drain": @YES, @"sov_session": @NO}, @{@"if": @{@"sov_calm_drain": @YES}, @"then": @[said(@"sov_calm_drainAfter", @"Start fading after", @""), said(@"sov_calm_color", @"Fade the picture", @""), said(@"sov_calm_drainHow", @"How the picture fades", @""), said(@"sov_calm_soft", @"Fade the sound", @"")],
                @"now": ^NSString * { return [NSString stringWithFormat:@"TikTok fades after %ld videos", (long)number(@"sov_calm_drainAfter")]; }}),
            answer(@"I pick a limit", ^NSString * { return [NSString stringWithFormat:@"When you open For You, you pick %@. After that, your feed stops.", limit()]; }, @"limit",
                @{@"sov_session": @YES, @"sov_calm_drain": @NO}, @{@"if": @{@"sov_session": @YES}, @"then": @[said(@"Session settings", @"Your limits", @"Change the number of videos and minutes."), said(@"sov_weather", @"Follow the weather", @"Your limit is shorter when it\u2019s nice out and longer when it rains.")], @"now": @"You pick a limit when it opens"}),
            answer(@"It doesn\u2019t end", @"You can still stop your feed from the crown.", @"endless", @{@"sov_calm_drain": @NO, @"sov_session": @NO}, @{@"now": @"Your feed doesn\u2019t end"}),
        ], @{@"both": @"Both are on. You pick a limit, TikTok also fades, and your feed stops at whichever comes first. Tap one to keep only that."}),
        question(@"What should happen at night?", @"phones", @[
            answer(@"TikTok gets dark", ^NSString * { return [NSString stringWithFormat:@"At %@, the screen and sound slowly fade, and then your feed stops.", bedtime()]; }, @"dusk",
                @{@"sov_calm_fade": @YES, @"sov_session_night": @NO}, @{@"if": @{@"sov_calm_fade": @YES}, @"then": @[with(said(@"Bedtime", @"Bedtime", @""), @{@"value": time}), @"sov_calm_fadeOver"], @"now": ^NSString * { return [@"Gets dark at " stringByAppendingString:bedtime()]; }}),
            answer(@"My feed stops", ^NSString * { return [NSString stringWithFormat:@"For You turns off at %@ and comes back at 5 in the morning. Messages, search and profiles still work.", bedtime()]; }, @"cutoff",
                @{@"sov_session_night": @YES, @"sov_calm_fade": @NO}, @{@"if": @{@"sov_session_night": @YES}, @"then": @[with(said(@"Bedtime", @"Bedtime", @""), @{@"value": time})], @"now": ^NSString * { return [@"Stops at " stringByAppendingString:bedtime()]; }}),
            answer(@"Nothing", @"TikTok works the same at night.", @"night", @{@"sov_calm_fade": @NO, @"sov_session_night": @NO}, nil),
        ], @{@"both": @"Both are on. TikTok gets dark first, and your feed stops once it is."}),
        question(@"What if you fall asleep?", @"phones", @[
            answer(@"Pause the video", ^NSString * { return [NSString stringWithFormat:@"If you don\u2019t touch your phone for %ld minutes in the evening or at night, the video stops. Later, Sovereign shows you where you fell asleep.", (long)number(@"sov_calm_asleepAfter")]; }, @"asleep",
                @{@"sov_calm_asleep": @YES}, @{@"then": @[@"sov_calm_asleepAfter"]}),
            answer(@"Keep playing", @"TikTok keeps playing videos while you sleep.", @"awake", @{@"sov_calm_asleep": @NO}, nil),
        ], nil),
        question(@"When should Sovereign speak up?", @"keep", @[
            tile(@"When I skip a lot", @"forward.end", @[@"sov_calm_dull"]),
            tile(@"After a good video", @"hand.thumbsup", @[@"sov_calm_good"]),
            @{@"title": @"When I keep coming back", @"symbol": @"wind", @"set": @{@"sov_calm_breath": @(SovBreathReflex)}, @"unset": @{@"sov_calm_breath": @(SovBreathOff)}, @"is": ^BOOL { return number(@"sov_calm_breath") != SovBreathOff; }},
            tile(@"Between topics", @"square.stack", @[@"sov_calm_chapters"]),
            tile(@"With an idea when my feed stops", @"cup.and.saucer", @[@"sov_after"]),
        ], @{@"footer": @"It asks if you want to stop scrolling, or suggests something else to do."}),
        question(@"What else should be quiet?", @"hide", @[
            tile(@"Red dots", @"circlebadge.fill", @[@"sov_killRedDots"]),
            tile(@"Streaks", @"flame", @[@"sov_killNudge"]),
            tile(@"LIVE alerts", @"bell", @[@"sov_silenceLivePush"]),
            tile(@"Counts in comments", @"number", @[@"sov_vanityCountBlackout"]),
            tile(@"Tips and tutorials", @"lightbulb", @[@"sov_killBubbles", @"sov_killGuides"]),
            tile(@"Questions about videos", @"questionmark.bubble", @[@"sov_noSurveys"]),
        ], nil),
    ];
}

static NSArray *screen(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSDictionary *more = @{@"rows": @[@"sov_pureBlack", @"sov_grayscale"]};
    if ([SovereignGlass offered]) [out addObject:question(@"How should TikTok look?", @"phones", @[
            answer(@"The usual look", nil, @"plain", @{@"sov_glassBar": @NO, @"sov_glassMenus": @NO}, nil),
            answer(@"The glass look", [@"The tab bar floats over your video, and menus and pop-ups are see-through. " stringByAppendingString:kStart], @"glass", @{@"sov_glassBar": @YES, @"sov_glassMenus": @YES}, @{@"now": @"The glass look is on"}),
        ], more)];
    else [out addObject:question(@"How should TikTok look?", @"rows", more[@"rows"], nil)];
    [out addObject:question(@"What do you want on a video?", @"buttons", @[], @{@"footer": @"Tap something to hide it or bring it back. You see it on the next video you scroll to. The AI button and Not interested change the next time you open TikTok."})];
    [out addObject:question(@"What should the crown do?", @"rows", @[
        said(@"sov_hub", @"Show up on For You", @"You can drag it to either side of the screen."),
        said(@"sov_tips", @"Ask me questions while I scroll", @"Up to five on your first day, then two a day."),
        said(@"sov_hubBadge", @"Mark videos that sell something", @"The crown gets a small badge."),
        said(@"sov_hubGuess", @"Show how long TikTok expects me to stay", @"You see the seconds under the crown."),
        @"Put the crown back"], nil)];
    return out;
}

static NSArray *playing(void) {
    return @[
        question(@"What happens when a video ends?", @"phones", @[
            answer(@"It plays again", @"The video repeats until you swipe.", @"loop", @{@"sov_nextByItself": @NO, @"sov_loopKiller": @NO, @"sov_moveOn": @0}, nil),
            answer(@"It repeats a few times", ^NSString * { return [NSString stringWithFormat:@"After %ld plays without a touch, TikTok goes to the next video.", (long)number(@"sov_moveOn")]; }, @"repeats",
                @{@"sov_nextByItself": @NO, @"sov_loopKiller": @NO, @"sov_moveOn": @3}, @{@"is": ^BOOL { return !number(@"sov_nextByItself") && !number(@"sov_loopKiller") && number(@"sov_moveOn") > 0; }, @"then": @[@"sov_moveOn"]}),
            answer(@"The next one plays", @"TikTok goes to the next video by itself.", @"next", @{@"sov_nextByItself": @YES, @"sov_loopKiller": @NO, @"sov_autoplayOff": @NO}, @{@"if": @{@"sov_nextByItself": @YES}, @"now": @"Videos play one after another"}),
            answer(@"It stops", @"The video stops at the end, until you swipe or play it again.", @"stops", @{@"sov_loopKiller": @YES, @"sov_nextByItself": @NO}, @{@"if": @{@"sov_loopKiller": @YES}, @"now": @"Each video plays once"}),
        ], @{@"both": @"These two don\u2019t go together: a video that only plays once never goes on to the next one. Tap one to keep only that."}),
        question(@"What happens when you lock your phone?", @"phones", @[
            answer(@"The sound stops", nil, @"lockstop", @{@"sov_bg_audio": @NO}, @{@"now": @"Stops when locked"}),
            answer(@"It plays in my headphones", @"With headphones or in the car, your video keeps playing. On your phone\u2019s own speaker, it stops.", @"lockheadphones", @{@"sov_bg_audio": @YES, @"sov_bg_speaker": @NO}, @{@"now": @"Plays in headphones when locked"}),
            answer(@"It always plays", @"Your video keeps playing, out loud, too.", @"lockspeaker", @{@"sov_bg_audio": @YES, @"sov_bg_speaker": @YES}, @{@"now": @"Keeps playing when locked"}),
        ], @{@"footer": kStart}),
        question(@"What if you lose your connection?", @"phones", @[
            answer(@"Saved videos play", @"Sovereign keeps two hours of good videos on your phone and updates them on Wi-Fi while you watch.", @"offline", @{@"sov_packAlways": @YES}, nil),
            answer(@"My feed stops", @"Sovereign doesn\u2019t save videos ahead of time. That saves space on your phone.", @"offlinestop", @{@"sov_packAlways": @NO}, nil),
        ], @{@"rows": @[@"Pack for a flight"]}),
        question(@"Where should downloads go?", @"list", @[
            answer(@"To Photos", nil, nil, @{@"sov_saveButton": @YES, @"sov_saveToShare": @NO}, nil),
            answer(@"Ask me every time", nil, nil, @{@"sov_saveButton": @YES, @"sov_saveToShare": @YES}, nil),
            answer(@"I don\u2019t need a download button", nil, nil, @{@"sov_saveButton": @NO}, nil),
        ], nil),
        question(@"How sharp should videos be?", @"list", @[
            answer(@"TikTok decides", nil, nil, @{@"sov_forceMaxQuality": @NO, @"sov_prefetchKill": @NO}, nil),
            answer(@"As sharp as possible", @"Uses more data. Videos may pause to load if your connection is slow.", nil, @{@"sov_forceMaxQuality": @YES, @"sov_prefetchKill": @NO}, nil),
            answer(@"Save my data", @"TikTok doesn\u2019t load videos early, so the next one takes a moment to start.", nil, @{@"sov_forceMaxQuality": @NO, @"sov_prefetchKill": @YES}, nil),
        ], nil),
        question(@"What else should Sovereign do?", @"keep", @[
            tile(@"Sum up long videos", @"scope", @[@"sov_point"]),
            tile(@"Turn down loud videos", @"speaker.wave.1", @[@"sov_player_even"]),
            tile(@"Speed up quiet parts", @"hare", @[@"sov_player_gaps"]),
            tile(@"Remember speeds I pick", @"gauge.with.dots.needle.67percent", @[@"sov_player_keep"]),
            tile(@"Go back 5 seconds after a break", @"gobackward.5", @[@"sov_player_rewind"]),
            tile(@"Pause when I flip my phone", @"iphone.gen3", @[@"sov_player_flip"]),
        ], nil),
    ];
}

static NSArray *privacy(void) {
    NSArray *people = @[
        tile(@"That I read a message", @"envelope.open", @[@"sov_ghostRead"]),
        tile(@"That I watched a story", @"circle.dashed", @[@"sov_storyQuiet"]),
        tile(@"That I visited a profile", @"person.crop.circle", @[@"sov_profileQuiet"]),
        tile(@"That I\u2019m typing", @"ellipsis.bubble", @[@"sov_silentTyping"]),
        tile(@"That I\u2019m online", @"circlebadge.fill", @[@"sov_appearOffline"]),
        tile(@"That I shared a link", @"link", @[@"sov_privacy_links"]),
    ];
    NSArray *phone = @[
        tile(@"My contacts", @"person.crop.rectangle.stack", @[@"sov_contactsBlock"]),
        tile(@"My advertising ID", @"number", @[@"sov_idfaZero", @"sov_adBeaconBlock", @"sov_silenceOMSDK", @"sov_appsflyerFirewall"]),
        with(tile(@"My location", @"location", @[@"sov_locationStarve"]), @{@"note": @"Nearby doesn\u2019t work without your location."}),
        with(tile(@"What I copied", @"doc.on.clipboard", @[@"sov_pasteboardBlock"]), @{@"note": @"You can\u2019t paste into TikTok while it can\u2019t see what you copied."}),
        with(tile(@"How my phone moves", @"gyroscope", @[@"sov_motionFreeze"]), @{@"note": @"Effects that follow your movement don\u2019t work without your phone\u2019s motion."}),
    ];
    NSUInteger (^on)(NSArray *) = ^NSUInteger(NSArray *tiles) { NSUInteger n = 0; for (NSDictionary *t in tiles) n += [SovHomeAsk isChosen:t]; return n; };
    return @[
        question(@"What shouldn\u2019t other people see?", @"hide", people, @{@"rows": @[said(@"Who can see your follower lists", @"Who can see your follower lists?", @"Opens TikTok\u2019s own setting.")], @"now": ^NSString * { NSUInteger n = on(people); return n ? [NSString stringWithFormat:@"%lu thing%@ hidden from other people", (unsigned long)n, n == 1 ? @"" : @"s"] : nil; }}),
        question(@"What shouldn\u2019t TikTok get?", @"hide", phone, @{@"footer": ^NSString * { return notes(phone); }, @"now": ^NSString * { NSUInteger n = on(phone); return n ? [NSString stringWithFormat:@"%lu hidden from TikTok", (unsigned long)n] : nil; }}),
        question(@"Who can open TikTok?", @"list", @[
            answer(@"Anyone with my phone", nil, nil, @{@"sov_lock": @NO}, nil),
            answer(@"Only me", @"TikTok asks for Face ID or your passcode when it opens.", nil, @{@"sov_lock": @YES}, @{@"now": @"Locked"}),
        ], nil),
        question(@"What does TikTok know about you?", @"rows", @[said(@"See what TikTok logs", @"What it writes down", @"See what TikTok logs while you watch, like for how long and what it expected."), said(@"What TikTok thinks of you", @"What it thinks of you", @"See which topics TikTok thinks you like.")], nil),
    ];
}

static NSArray *comments(void) {
    return @[
        question(@"Which comments come first?", @"phones", @[
            answer(@"The useful ones", @"Questions with answers, links and the creator are at the top. \u201CFirst\u201D and plain emoji are folded away.", @"useful", @{@"sov_commentsTheirs": @NO, @"sov_usefulComments": @YES, @"sov_foldComments": @YES},
                @{@"if": @{@"sov_commentsTheirs": @NO, @"sov_usefulComments": @YES}, @"now": @"Useful comments first"}),
            answer(@"TikTok\u2019s pick", @"You see comments in TikTok\u2019s own order.", @"theirs", @{@"sov_commentsTheirs": @YES}, @{@"is": ^BOOL { return number(@"sov_commentsTheirs") || !number(@"sov_usefulComments"); }, @"now": @"Comments in TikTok\u2019s order"}),
        ], nil),
        question(@"When should Sovereign ask if you\u2019re sure?", @"keep", @[
            tile(@"Before I send or repost", @"paperplane", @[@"sov_askSend"]),
            tile(@"Before I like a video", @"heart", @[@"sov_askLike"]),
            tile(@"Before I follow someone", @"person.badge.plus", @[@"sov_askFollow"]),
            tile(@"Before I like or dislike a comment", @"hand.thumbsup", @[@"sov_askCommentLike", @"sov_askCommentDislike"]),
        ], @{@"footer": @"This keeps you from tapping something by accident."}),
        question(@"What do you want on profiles?", @"keep", @[
            tile(@"Likes on each video", @"heart", @[@"sov_thumbLikes"]),
            tile(@"Dates on each video", @"calendar", @[@"sov_thumbDates"]),
            tile(@"How many videos they have", @"number", @[@"sov_howManyVideos"]),
            tile(@"Save pictures and copy bios", @"square.and.arrow.down", @[@"sov_savePictures", @"sov_copyBios"]),
        ], @{@"footer": @"Touch and hold a profile picture to save it, or a bio to copy it."}),
        question(@"What should Sovereign tell you?", @"rows", @[
            said(@"sov_crowd", @"When comments call a video AI, staged or stolen", @"A small line on the video says so."),
            said(@"sov_followCheck", @"When a follow gets undone", @"TikTok sometimes undoes a follow without telling you."),
            said(@"sov_translate", @"What comments in other languages say", @"There\u2019s a Translate button under them. Your iPhone does the translating."),
        ], nil),
    ];
}

static NSArray *history(void) {
    NSDictionary *(^keep)(NSString *, NSInteger) = ^(NSString *title, NSInteger days) {
        return answer(title, nil, nil, @{@"sov_journal": @YES, @"sov_journalDays": @(days)}, @{@"now": days ? [@"Remembers what you watch for " stringByAppendingString:[title isEqual:@"A year"] ? @"a year" : title] : @"Remembers everything you watch", @"days": @(days)});
    };
    return @[
        question(@"How long should Sovereign remember what you watch?", @"list", @[
            keep(@"30 days", 30), keep(@"90 days", 90), keep(@"A year", 365), keep(@"Forever", 0),
            answer(@"Don\u2019t remember anything", @"You can\u2019t search for videos you\u2019ve seen, and Stats stays empty.", nil, @{@"sov_journal": @NO}, @{@"now": @"Doesn\u2019t remember what you watch"}),
        ], @{@"footer": @"The list stays on your phone."}),
        question(@"Looking for something?", @"rows", @[@"Find a video", @"Your lists", @"Stats", @"Blocked videos", @"What TikTok thinks of you"], nil),
        question(@"What should be in the crown\u2019s menu?", @"keep", @[
            tile(@"Watch later", @"clock", @[@"sov_journal_later"]),
            tile(@"Remind me", @"bell", @[@"sov_journal_remind"]),
            tile(@"Go back after a refresh", @"arrow.uturn.backward", @[@"sov_journal_back"]),
        ], nil),
        question(@"Want to clean up?", @"rows", @[@"Forget the last hour", @"Erase history"], nil),
    ];
}

static NSArray *camera(void) {
    NSArray *sharp = @[@"sov_postHD", @"sov_forceHDUpload", @"sov_killRecompression"];
    return @[
        question(@"How should your posts look?", @"phones", @[
            answer(@"As sharp as possible", @"Your posts go up in HD, and TikTok doesn\u2019t compress them twice.", @"sharp", all(sharp, YES), @{@"now": @"Posts go up in HD"}),
            answer(@"TikTok decides", @"TikTok picks the quality, and may compress your video more.", @"soft", all(sharp, NO), nil),
        ], nil),
        question(@"What do you want in the camera?", @"keep", @[
            tile(@"10-minute videos", @"timer", @[@"sov_extendedRecording"]),
            tile(@"Every effect", @"wand.and.stars", @[@"sov_unlockEffects"]),
            tile(@"Green screen with any effect", @"person.and.background.dotted", @[@"sov_greenScreenAnywhere"]),
            tile(@"Voice effects", @"waveform", @[@"sov_voiceEffects"]),
            tile(@"Editor Pro", @"timeline.selection", @[@"sov_editorPro"]),
            tile(@"A teleprompter", @"text.alignleft", @[@"sov_teleprompter"]),
            tile(@"The speed option", @"speedometer", @[@"sov_unlockedSpeed"]),
            tile(@"Duet and Stitch with anything", @"rectangle.split.2x1", @[@"sov_unlockDuetStitch"]),
        ], @{@"footer": @"TikTok has all of these, but only shows them to some people or for some videos."}),
    ];
}

static NSArray *extras(void) {
    return @[
        question(@"Which country does TikTok think you\u2019re in?", @"rows", @[@"sov_regionOn", @"Region"], nil),
        question(@"What should the LIVE button open?", @"list", @[
            answer(@"LIVE", nil, nil, @{@"sov_liveButton": @NO}, @{@"is": ^BOOL { return !number(@"sov_liveButton") || !number(@"sov_liveButtonOpens"); }}),
            answer(@"Sovereign", nil, nil, @{@"sov_liveButton": @YES, @"sov_liveButtonOpens": @1}, @{@"now": @"The LIVE button opens Sovereign"}),
        ], nil),
        question(@"Where should links open?", @"list", @[
            answer(@"Inside TikTok", nil, nil, @{@"sov_ownBrowser": @NO}, nil),
            answer(@"In my browser", nil, nil, @{@"sov_ownBrowser": @YES}, @{@"now": @"Links open in your browser"}),
        ], nil),
        question(@"What is TikTok testing on you?", @"rows", @[@"Experiments on you"], nil),
    ];
}

#pragma mark - Reading and writing

@implementation SovHomeAsk

+ (NSArray<NSDictionary *> *)questionsFor:(NSString *)page {
    NSArray *(*make)(void) = [page isEqual:@"Ads and shopping"] ? ads : [page isEqual:@"Your feed"] ? feed : [page isEqual:@"Calm"] ? calm : [page isEqual:@"Screen and buttons"] ? screen
        : [page isEqual:@"Playing and saving"] ? playing : [page isEqual:@"Privacy"] ? privacy : [page isEqual:@"Comments and profiles"] ? comments : [page isEqual:@"History"] ? history
        : [page isEqual:@"Camera and posting"] ? camera : [page isEqual:@"Region and extras"] ? extras : NULL;
    return make ? make() : @[];
}
+ (NSString *)words:(id)w { return !w || [w isKindOfClass:NSString.class] ? w : ((NSString *(^)(void))w)(); }

+ (BOOL)isChosen:(NSDictionary *)a {
    BOOL (^is)(void) = a[@"is"];
    if (is) return is();
    NSDictionary *need = a[@"if"] ?: a[@"set"];
    for (NSString *k in need) {
        // Old names count for a switch, as they do everywhere else.
        BOOL one = CFGetTypeID((__bridge CFTypeRef)need[k]) == CFBooleanGetTypeID();
        if (one ? [SovHomeCatalog isOn:k] != [need[k] boolValue] : number(k) != [need[k] integerValue]) return NO;
    }
    return need.count > 0;
}
+ (NSArray<NSDictionary *> *)chosen:(NSDictionary *)q {
    return [q[@"answers"] ?: @[] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *a, id _) { return [self isChosen:a]; }]];
}
+ (void)choose:(NSDictionary *)a {
    [SovHomeCatalog write:a[@"set"]];
    if (a[@"days"]) [SovereignJournal.shared dropOlderThan:[a[@"days"] integerValue] then:nil];
}
+ (void)put:(NSDictionary *)t on:(BOOL)on { [SovHomeCatalog write:t[on ? @"set" : @"unset"]]; }

+ (NSArray<SovHomeRow *> *)rows:(NSArray *)list {
    NSMutableArray *out = [NSMutableArray array];
    for (id x in list) {
        NSDictionary *own = [x isKindOfClass:NSDictionary.class] ? x : nil;
        NSString *name = own ? own[@"row"] : x;
        NSDictionary *r = [name hasPrefix:@"sov_"] ? [SovHomeCatalog rowForKey:name] : [SovHomeCatalog rowTitled:name];
        if (!r || [SovHomeCatalog waitsFor:r]) continue;
        // The fine print is under "Every setting". What can go wrong is said here as well.
        NSMutableDictionary *m = [r mutableCopy]; [m removeObjectsForKeys:@[@"note", @"noteOff"]]; [m addEntriesFromDictionary:own ?: @{}]; r = m;
        [out addObject:r];
    }
    return out;
}

+ (NSString *)nowFor:(NSDictionary *)q {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *a in [self chosen:q]) { NSString *w = [self words:a[@"now"]]; if (w) [out addObject:w]; }
    NSString *w = [self words:q[@"now"]];
    if (w) [out addObject:w];
    return out.count ? [out componentsJoinedByString:@" \u00B7 "] : nil;
}
+ (NSString *)summaryFor:(NSString *)page {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *q in [self questionsFor:page]) { NSString *w = [self nowFor:q]; if (w) [out addObject:w]; }
    return out.count ? [out componentsJoinedByString:@" \u00B7 "] : nil;
}

+ (NSArray<NSDictionary *> *)search:(NSString *)text {
    NSMutableArray *words = [[text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet] mutableCopy];
    [words removeObject:@""];
    NSMutableArray *out = [NSMutableArray array];
    if (words.count) for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *q in [self questionsFor:g.title]) {
        if ([q[@"kind"] isEqual:@"rows"]) continue;             // those rows are found by themselves
        NSMutableString *hay = [NSMutableString stringWithFormat:@"%@ ", q[@"ask"]];
        for (NSDictionary *a in [q[@"answers"] ?: @[] arrayByAddingObjectsFromArray:q[@"tiles"] ?: @[]]) [hay appendFormat:@"%@ %@ ", a[@"title"], [self words:a[@"detail"]] ?: @""];
        BOOL hit = YES;
        for (NSString *w in words) hit &= [hay rangeOfString:w options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].length > 0;
        if (!hit) continue;
        NSMutableArray *now = [NSMutableArray array];
        for (NSDictionary *a in [q[@"answers"] ?: @[] arrayByAddingObjectsFromArray:q[@"tiles"] ?: @[]]) if ([self isChosen:a]) [now addObject:a[@"title"]];
        [out addObject:@{@"page": g.title, @"ask": q[@"ask"], @"now": [now componentsJoinedByString:@", "]}];
    }
    return out;
}
@end
