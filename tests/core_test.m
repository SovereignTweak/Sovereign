// Runs the shared core on a Mac against stand-ins for TikTok's model classes.
//   tests/run.sh
// The stand-ins copy the real property names and types (see re/), so a filter
// that asks for a property TikTok does not have fails here instead of silently
// matching nothing on the phone.
#import "../src/SovereignCore.h"
#import "../src/SovereignRecorder.h"
#import "../src/SovereignManager.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEI18nAnchorModel, @property NSInteger type; @property NSString *schema, *url, *deepLink, *keyword, *extra;)
MODEL(TTKECPanelTopDisclosureLabel, @property NSString *displayText;)
MODEL(AWEI18nAnchorsExtrasModel, @property BOOL isEcVideo; @property NSInteger productCount;
      @property TTKECPanelTopDisclosureLabel *panelTopDisclosureLabel;)
MODEL(AWEAwemeCommerceModel, @property BOOL isPseudoAd; @property NSString *bcLabelTestText; @property NSInteger brandedContentType;)
MODEL(AWEOriginalAdModel, @property BOOL isEmpty; @property NSString *adID;)
MODEL(TTKBoostInfo, @property NSString *targetVV, *endTime, *region;)
MODEL(AWEBoostTagModel, @property NSInteger boostType; @property NSString *label;)
MODEL(AWEVideoModel, @property NSNumber *duration;)
MODEL(AWEAwemeTextExtraModel, @property NSString *hashtagName;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *socialName;)
MODEL(AWELiveFollowFeedCellModel, @property id liveRoomRawData;)
MODEL(HTSLiveRoom, @property BOOL hasCommerceGoods;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property BOOL isAds, isSoftAds, isLiveHasProducts;
      @property NSInteger awemeType; @property AWELiveFollowFeedCellModel *cellRoom; @property HTSLiveRoom *liveRoomModel; @property NSString *liveRoomRawData;
      @property AWEAwemeCommerceModel *commerceModel; @property AWEOriginalAdModel *originAdInfo;
      @property NSArray *i18nAnchors, *boostInfo; @property AWEI18nAnchorsExtrasModel *i18nAnchorsExtras;
      @property AWEUserModel *author; @property AWEBoostTagModel *boostTagInfo; @property AWEVideoModel *video;
      @property NSString *title; @property id photoAlbum; @property NSArray *textExtras;)

@interface SovTestButton : NSObject
@property NSMutableSet *reasons; @property int calls;
@end
@implementation SovTestButton
- (void)setHidden:(BOOL)hidden forReason:(NSString *)reason animation:(id)animation {
    self.calls++;
    if (!self.reasons) self.reasons = [NSMutableSet set];
    if (hidden) [self.reasons addObject:reason]; else [self.reasons removeObject:reason];
}
@end

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static AWEAwemeModel *video(NSString *caption) {
    static int n;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"%d", ++n];
    m.descriptionString = caption;
    m.commerceModel = [AWEAwemeCommerceModel new];
    m.author = [AWEUserModel new];
    m.author.customID = @"someone";
    return m;
}
static BOOL dropped(AWEAwemeModel *m) { return [SovereignVerdict verdictForModel:m].shouldDrop; }
static void set(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    set(@"sov_ads", YES);

    check(!dropped(video(@"my cat fell off the couch")), @"an ordinary video stays");
    check(!dropped(video(nil)), @"a video with no caption stays");
    check(!dropped(video(@"concert tickets sold out in a minute lol")), @"one weak phrase is not enough");
    check(!dropped(video(@"I got an ad job in advertising #adventure")), @"#adventure is not #ad");
    check(dropped(video(@"Buldak PRICING MISTAKE on TikTok Shop, run don\u2019t walk")), @"an unlabelled price-mistake pitch goes");
    check(dropped(video(@"so good #TikTokShopBlackFriday")), @"a Shop hashtag goes");

    AWEAwemeModel *m = video(@"noodles");
    m.commerceModel.isPseudoAd = YES;
    check(dropped(m), @"a pseudo-ad goes even though isAds is NO");
    check([[SovereignVerdict verdictForModel:m].headline isEqual:@"Disguised ad"], @"and is called a disguised ad");
    set(@"sov_dropDisguised", NO);
    check(!dropped(m), @"its switch works without a restart");
    set(@"sov_dropDisguised", YES);

    m = video(@"noodles");
    m.commerceModel.bcLabelTestText = @"Creator earns commission";
    check(dropped(m), @"a disclosure label goes");

    for (NSNumber *type in @[@6, @33, @35, @89]) {
        m = video(@"noodles");
        AWEI18nAnchorModel *a = [AWEI18nAnchorModel new];
        a.type = type.integerValue;
        m.i18nAnchors = @[a];
        check(dropped(m), [NSString stringWithFormat:@"shop anchor type %@ goes", type]);
    }
    m = video(@"nice beach");
    AWEI18nAnchorModel *place = [AWEI18nAnchorModel new];
    place.type = 45; place.schema = @"aweme://poi/detail?id=1";
    m.i18nAnchors = @[place];
    check(!dropped(m), @"a location anchor stays");
    m = video(@"noodles");
    m.i18nAnchorsExtras = [AWEI18nAnchorsExtrasModel new];
    check(!dropped(m), @"empty anchor extras stay");
    m = video(@"noodles");
    m.i18nAnchorsExtras = [AWEI18nAnchorsExtrasModel new];
    m.i18nAnchorsExtras.isEcVideo = YES;
    check(dropped(m), @"isEcVideo goes");

    // The shape of a real one recorded on 48.3.0 (2026-12-27): isAds is NO, the
    // caption gives nothing away, and the commission line is on the Shop panel.
    m = video(@"LETS GOOO");
    m.commerceModel.isPseudoAd = YES; m.commerceModel.brandedContentType = 7;
    m.i18nAnchorsExtras = [AWEI18nAnchorsExtrasModel new];
    m.i18nAnchorsExtras.isEcVideo = YES; m.i18nAnchorsExtras.productCount = 1;
    m.i18nAnchorsExtras.panelTopDisclosureLabel = [TTKECPanelTopDisclosureLabel new];
    m.i18nAnchorsExtras.panelTopDisclosureLabel.displayText = @"movewjack earns commission";
    AWEI18nAnchorModel *cart = [AWEI18nAnchorModel new];
    cart.type = 35;
    cart.extra = @"[{\"keyword\":\"Low Stock\",\"type\":33,\"extra\":\"{\\\"title\\\":\\\"Natural Sport Beverage\\\"}\"}]";
    m.i18nAnchors = @[cart];
    NSString *why = [[SovereignVerdict verdictForModel:m].reasons componentsJoinedByString:@"; "];
    check(dropped(m) && [[SovereignVerdict verdictForModel:m].headline isEqual:@"Disguised ad"], @"the recorded kind of disguised ad goes");
    check([why containsString:@"Natural Sport Beverage"] && ![why containsString:@"Low Stock"], @"and names the real product");
    check([why containsString:@"movewjack earns commission"], @"and quotes the buried commission line");
    cart.extra = @"{broken";
    m = video(@"noodles"); m.i18nAnchors = @[cart];
    check(dropped(m), @"a product field that is not JSON does no harm");

    m = video(@"a dance");
    m.originAdInfo = [AWEOriginalAdModel new]; m.originAdInfo.isEmpty = YES;
    check(!dropped(m), @"a blank ad payload is not an ad");

    m = video(@"a dance");
    TTKBoostInfo *b = [TTKBoostInfo new];
    b.region = @"US"; b.targetVV = @"2000000";
    m.boostInfo = @[b];
    SovereignVerdict *v = [SovereignVerdict verdictForModel:m];
    check(!v.shouldDrop && !v.isCommercial, @"a boosted video is reported, not dropped");
    check(!v.reasons.count && v.boosts.count == 1 && v.boosts[0].target == 2000000 && [v.boosts[0].region isEqual:@"US"], @"as data, not as evidence of selling");
    b.endTime = @"1798300800"; b.targetVV = nil;
    m = video(@"a dance"); m.boostInfo = @[b, @"odd"];
    v = [SovereignVerdict verdictForModel:m];
    check(v.boosts.count == 2 && v.boosts[0].target == 0 && v.boosts[0].ends.timeIntervalSince1970 == 1798300800 && !v.boosts[1].region, @"with what is missing left out");
    m = video(@"a dance");
    m.boostTagInfo = [AWEBoostTagModel new]; m.boostTagInfo.label = @"Promoted";
    check(!dropped(m), @"a promotion tag TikTok does not draw is not evidence");
    m = video(@"a dance");
    m.boostTagInfo = [AWEBoostTagModel new]; m.boostTagInfo.label = @"Promoted"; m.boostTagInfo.boostType = 1;
    check(dropped(m) && [[SovereignVerdict verdictForModel:m].reasons.firstObject containsString:@"Promoted"], @"one it draws is, and the video goes");
    check([[SovereignVerdict verdictForModel:video(@"back in stock, link below")].reasons.firstObject isEqual:@"Caption says \"link below\" and \"back in stock\""], @"two weak phrases read as a sentence");

    check(sovIsVideo(video(nil)), @"a number is a video");
    for (NSString *odd in @[@"card_4990237444_1798383758", @"", @"12a"]) { m = video(nil); m.itemID = odd; if (sovIsVideo(m)) check(NO, odd); }
    check(!sovIsVideo(nil) && !sovIsVideo(@"x"), @"a card is not, nor is nothing");
    NSString *times = [@[sovDuration(-1), sovDuration(34), sovDuration(59.6), sovDuration(252), sovDuration(734), sovDuration(3600), sovDuration(10680), sovDuration(NAN)] componentsJoinedByString:@" "];
    check([times isEqual:@"0s 34s 1m 4m 12s 12m 1h 2h 58m 0s"], times);

    AWEAwemeModel *(^live)(id) = ^(id room) {
        AWEAwemeModel *l = video(nil);
        l.commerceModel = nil; l.awemeType = 101;
        l.cellRoom = [AWELiveFollowFeedCellModel new]; l.cellRoom.liveRoomRawData = room;
        return l;
    };
    m = live(@"{\"title\":\"toy sale\",\"has_commerce_goods\":true}");
    check(dropped(m) && [[SovereignVerdict verdictForModel:m].headline isEqual:@"LIVE shopping"], @"a LIVE that sells goes");
    check(dropped(live(@"{\"has_commerce_goods\" : 1}")) && dropped(live(@{@"has_commerce_goods": @YES})), @"however the room is written");
    m = live(@"{\"title\":\"chess\",\"has_commerce_goods\":false}");
    check(!dropped(m) && ![SovereignVerdict verdictForModel:m].isCommercial, @"a LIVE that sells nothing stays");
    check(!dropped(live(nil)), @"a LIVE with no room data stays");
    m = live(nil); m.liveRoomModel = [HTSLiveRoom new]; m.liveRoomModel.hasCommerceGoods = YES;
    check(dropped(m), @"the decoded room counts too");
    m = live(@"{\"has_commerce_goods\":true}");
    set(@"sov_dropLiveShop", NO);
    check(!dropped(m), @"its switch works");
    set(@"sov_dropLiveShop", YES);

    // A button that TikTok hides and shows for its own reasons as well.
    SovTestButton *button = [SovTestButton new];
    sovHideElement(button, NO);
    check(!button.calls, @"a button we never hid is left alone");
    sovHideElement(button, YES); sovHideElement(button, YES);
    check([button.reasons isEqual:[NSSet setWithObject:@"sovereign"]], @"hidden for our reason");
    sovHideElement(button, NO);
    check(!button.reasons.count, @"and given back");
    sovHideElement(nil, YES);

    AWEAwemeModel *good = video(@"dog"), *bad = video(@"#tiktokshop");
    __block int blocked = 0;
    [NSNotificationCenter.defaultCenter addObserverForName:SovVideoBlockedNotification object:nil queue:nil
                                                usingBlock:^(NSNotification *n) { blocked++; }];
    check([[SovereignFeedFilter filter:@[good, bad, @"not a video"] where:@"t"] isEqual:(@[good, @"not a video"])], @"the filter keeps order and unknown items");
    check(blocked == 1, @"and reports what it blocked");
    check([SovereignFeedFilter filter:@[bad, video(@"#tiktokshop")] where:@"t"].count == 1, @"an all-ad page keeps one item");
    check([SovereignFeedFilter filter:@[] where:@"t"].count == 0, @"an empty page stays empty");
    check([SovereignFeedFilter filter:nil where:@"t"] == nil, @"nil stays nil");

    // --- the other way around ---
    set(@"sov_onlyAds", YES); blocked = 0;
    AWEAwemeModel *deal = video(@"#tiktokshop so good"), *paid = video(@"x"); paid.isAds = YES;
    check([[SovereignFeedFilter filter:@[good, deal, video(@"cat"), paid, @"not a video"] where:@"t"] isEqual:(@[deal, paid, @"not a video"])], @"only ads: they stay, and nothing else does");
    check(!dropped(deal) && !dropped(paid) && [[SovereignFeedFilter ruleBlocking:good].text isEqual:@"Not an ad"] && ![SovereignFeedFilter ruleBlocking:deal], @"also for what is on screen already");
    check(!blocked, @"what is left out is not counted as blocked");
    check([SovereignFeedFilter filter:@[good, video(@"dog")] where:@"t"].count == 1, @"a page without any keeps one, so the feed goes on");
    set(@"sov_killAnchors", YES); check(![SovereignManager on:@"sov_killAnchors"], @"and the product links are there to tap");
    set(@"sov_onlyAds", NO);
    check(dropped(deal) && ![SovereignFeedFilter ruleBlocking:good] && [SovereignManager on:@"sov_killAnchors"], @"off, and everything is as before");

    // --- length, type and the older lists: each says why ---
    __block NSDictionary *last = nil;
    [NSNotificationCenter.defaultCenter addObserverForName:SovVideoBlockedNotification object:nil queue:nil usingBlock:^(NSNotification *n) { last = n.userInfo; }];
    NSString *(^says)(AWEAwemeModel *) = ^(AWEAwemeModel *x) { return [SovereignFeedFilter ruleBlocking:x].text; };
    AWEAwemeModel *made = video(nil); AWEAwemeTextExtraModel *sora = [AWEAwemeTextExtraModel new]; sora.hashtagName = @"Sora2"; made.textExtras = @[sora];
    check(!says(made), @"AI videos stay");
    set(@"sov_drop_ai", YES);
    check([says(made) isEqual:@"Tagged #sora2"] && !says(video(nil)), @"until you say no to them");
    sora.hashtagName = @"ai"; check(!says(made), @"a video about AI is not one");
    set(@"sov_drop_ai", NO);
    set(@"sov_feed_filter", YES);
    [NSUserDefaults.standardUserDefaults setInteger:10 forKey:@"sov_min_dur"];
    [NSUserDefaults.standardUserDefaults setInteger:180 forKey:@"sov_max_dur"];
    m = video(nil); m.video = [AWEVideoModel new]; m.video.duration = @4000;
    check([says(m) isEqual:@"Shorter than 10 seconds"], @"too short");
    m.video.duration = @200000;
    check([says(m) isEqual:@"Longer than 3 minutes"], @"too long");
    m.video.duration = @60000;
    check(!says(m) && !says(video(nil)), @"in between, or no length given: stays");
    set(@"sov_drop_photos", YES);
    m.photoAlbum = @"photos";
    check([says(m) isEqual:@"Photo post"], @"a photo post");
    set(@"sov_drop_photos", NO);
    [SovereignManager setKeywordBlocklistFromString:@"gym"];
    [SovereignManager setCreatorBlocklistFromString:@"Someone, @other.one"];
    [SovereignManager setHashtagBlocklistFromString:@"#Haul"];
    check([says(video(@"leg day at the GYM")) isEqual:@"Caption has \"gym\""], @"a word");
    m = video(nil); m.author.customID = @"someone";
    check([says(m) isEqual:@"You blocked @someone"], @"a creator by handle");
    m = video(nil); m.author.customID = @"Other.One";
    check([says(m) isEqual:@"You blocked @other.one"], @"typed with an @");
    good.author.customID = @"somebody.else";
    m = video(nil); m.author.customID = @"somebody.else"; AWEAwemeTextExtraModel *tag = [AWEAwemeTextExtraModel new]; tag.hashtagName = @"haul"; m.textExtras = @[tag];
    check([says(m) isEqual:@"You blocked #haul"], @"a hashtag");
    [SovereignFeedFilter filter:@[good, m] where:@"t"];
    check([last[@"rule"] isEqual:@"You blocked #haul"] && [last[@"source"] isEqual:@"feed.hashtag"], @"and the event carries the reason and where it came from");
    set(@"sov_feed_filter", NO);
    check(!says(m), @"off means off");

    // --- videos you have seen ---
    // TikTok sets up a cell, then shows it. What is on screen has always been seen, so
    // asking about it then must not say so: that skipped every video, one after the other.
    set(@"sov_dedupe", YES);
    AWEAwemeModel *fresh = video(@"new"), *next = video(@"newer");
    check([SovereignFeedFilter filter:@[fresh, next] where:@"t"].count == 2, @"new videos come through");
    [SovereignManager markSeenAwemeId:fresh.itemID];   // it is on screen now
    check(![SovereignFeedFilter ruleBlocking:fresh], @"the one you are watching is not skipped");
    check([[SovereignFeedFilter filter:@[fresh, next] where:@"t"] isEqual:@[next]], @"but it does not come back in a later page");
    check([last[@"rule"] isEqual:@"You\u2019ve already seen this video"] && [last[@"source"] isEqual:@"feed.seen"], @"and says why");
    dispatch_apply(4000, dispatch_get_global_queue(0, 0), ^(size_t i) {
        [SovereignManager markSeenAwemeId:@(i + 1000000).stringValue];
        [SovereignManager hasSeenAwemeId:@(i).stringValue];
    });
    check(![SovereignManager hasSeenAwemeId:fresh.itemID] && [SovereignManager hasSeenAwemeId:@"1000001"], @"4,000 are remembered, from any thread");
    set(@"sov_dedupe", NO);

    // --- what TikTok's own remover took ---
    AWEAwemeModel *native = video(@"ad"); native.isAds = YES;
    blocked = 0;
    [SovereignFeedFilter adsRemoved:@[good, native] kept:@[good]];
    [SovereignFeedFilter adsRemoved:@[good, native] kept:@[native]];   // not an ad: not our doing
    [SovereignFeedFilter adsRemoved:(id)@"odd" kept:nil];
    check(blocked == 1 && !last[@"rule"], @"ads TikTok removes for us are counted");

    // --- the menu ---
    __block BOOL shown = NO;
    [SovereignHub addAction:@"Later" symbol:@"a" order:50 visible:nil handler:^(id x, UIViewController *f) {}];
    [SovereignHub addAction:@"Sometimes" symbol:@"a" order:10 visible:^{ return shown; } handler:^(id x, UIViewController *f) {}];
    check([[[SovereignHub actions] valueForKey:@"title"] isEqual:@[@"Later"]], @"an action can keep itself out of the menu");
    shown = YES;
    check([[[SovereignHub actions] valueForKey:@"title"] isEqual:(@[@"Sometimes", @"Later"])], @"and come back in its place");
    m = video(@"flag me"); m.author.customID = @"someone";

    set(@"sov_recorder", YES);
    m = video(@"flag me");
    m.commerceModel.isPseudoAd = YES; m.i18nAnchors = @[place]; m.boostInfo = @[b];
    [[SovereignRecorder shared] noteList:@[m, m, @"odd"] where:@"test page"];
    dispatch_sync([[SovereignRecorder shared] valueForKey:@"queue"], ^{});
    dispatch_sync([[SovereignRecorder shared] valueForKey:@"queue"], ^{});
    NSString *log = [NSString stringWithContentsOfFile:[[SovereignRecorder shared] valueForKey:@"path"] encoding:NSUTF8StringEncoding error:nil];
    check([log containsString:@"\"isPseudoAd\":1"] || [log containsString:@"\"isPseudoAd\":true"], @"the recorder writes the pseudo-ad flag");
    check([log containsString:@"test page"], @"the recorder writes the page");
    for (NSString *line in [log componentsSeparatedByString:@"\n"]) {
        if (line.length && ![NSJSONSerialization JSONObjectWithData:[line dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]) check(NO, @"every line is JSON");
    }
    [[SovereignRecorder shared] erase];
    dispatch_sync([[SovereignRecorder shared] valueForKey:@"queue"], ^{});
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
