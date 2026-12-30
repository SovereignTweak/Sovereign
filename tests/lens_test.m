// "About this video" and the button's place on the screen, against stand-ins for
// TikTok's model classes (real property names and types, see re/).
//   tests/run.sh lens
#import "../src/SovereignCrowd.h"
#import "../src/SovereignPoint.h"
#import "../src/SovereignGood.h"
#import "../src/SovereignLinks.h"
#import "../src/SovereignPeople.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignCopies.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignKeep.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignShare.h"
#import "../src/SovereignSpoken.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignRecorder.h"
#import "../src/SovereignRules.h"
#import "../src/SovereignSession.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(TTKBoostInfo, @property NSNumber *targetVV, *endTime; @property NSString *region;)
MODEL(AWEBoostTagModel, @property NSInteger boostType; @property NSString *label;)
MODEL(TTKRecReasonEntryModel, @property NSInteger recType; @property NSString *desc;)
MODEL(TTKRecReason, @property NSString *recTitle, *recBody, *recSubBody; @property NSArray *recReasons;)
MODEL(TTKNewUserRecommendedReasonModel, @property NSString *recommendReason, *detail, *text;)
MODEL(TTKNewUserRecommendReasonStruct, @property NSArray *recommendedReasonEntryList;)
MODEL(AWEVideoMetaModel, @property NSDictionary *json;)
MODEL(AWEVideoModel, @property AWEVideoMetaModel *meta; @property NSNumber *duration; @property NSArray *interestSelectionTags;)
MODEL(TTKAwemePreloadModel, @property NSString *predictConfigStr;)
MODEL(AWEAwemeStatisticsModel, @property NSNumber *playCount;)
MODEL(AWEUserModel, @property NSString *customID, *nickname;)
MODEL(AWEAwemeCommerceModel, @property BOOL isPseudoAd; @property NSString *bcLabelTestText; @property NSInteger brandedContentType;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *region; @property BOOL isAds, isSoftAds;
      @property NSNumber *createTime, *hasEverAdvertised; @property id commerceModel, originAdInfo, i18nAnchorsExtras, i18nAnchors;
      @property NSArray *boostInfo; @property AWEBoostTagModel *boostTagInfo; @property AWEUserModel *author;
      @property AWEAwemeStatisticsModel *statistics; @property TTKRecReason *recReason; @property TTKRecReasonEntryModel *recReasonTag;
      @property TTKNewUserRecommendReasonStruct *recommendReasonStruct; @property id video, preloadModel; @property NSString *groupID;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static NSDate *now;
static SovereignReceipts *judge(id m) { return [SovereignReceipts receiptsForModel:m now:now]; }
static TTKBoostInfo *boost(NSString *region, NSNumber *target, NSNumber *end) {
    TTKBoostInfo *b = [TTKBoostInfo new];
    b.region = region; b.targetVV = target; b.endTime = end;
    return b;
}
static TTKRecReasonEntryModel *entry(NSString *s) {
    TTKRecReasonEntryModel *e = [TTKRecReasonEntryModel new];
    e.desc = s;
    return e;
}
static NSString *fact(SovereignReceipts *r, NSString *name) {
    for (NSArray *f in r.facts) if ([f[0] isEqual:name]) return f[1];
    return nil;
}
static CGRect at(CGSize size, UIEdgeInsets safe, BOOL right, CGFloat y, NSArray *taken) { return SovLensFrame(size, safe, right, y, taken); }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignCopies install];
    now = [NSDate dateWithTimeIntervalSince1970:1798300800];   // 27 Dec 2026
    double t = now.timeIntervalSince1970;

    check(judge(nil) == nil, @"no video, no receipts");

    AWEAwemeModel *m = [AWEAwemeModel new];
    SovereignReceipts *r = judge(m);
    check(r && !r.evidence.count && !r.boosts.count && !r.tiktokSays.count, @"a bare model has nothing to show and does not crash");
    check(r.views == -1 && !fact(r, @"Views"), @"a missing view count is not shown as 0");
    check(!r.byline && !r.link, @"no name, no byline");
    check(!r.facts.count, @"what TikTok did not say is not listed");
    check([r.headline isEqual:@"This video doesn\u2019t seem to be selling anything"] && [r.text containsString:@"TikTok doesn\u2019t call this an ad"], @"a clean video says what it was checked for");

    m = [AWEAwemeModel new];
    m.itemID = @"123"; m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    m.createTime = @(t - 14 * 86400); m.hasEverAdvertised = @NO; m.region = @"us";
    m.statistics = [AWEAwemeStatisticsModel new]; m.statistics.playCount = @1431208;
    m.boostInfo = @[boost(@"US", @2000000, @(t + 3 * 86400)), boost(@"GB", @500000, @(t - 86400)), boost(nil, nil, nil)];
    r = judge(m);
    check(r.signals == SovSignalHeated && !r.evidence.count, @"a boost is not listed as evidence of an ad");
    check(r.boosts.count == 3, @"every region is kept");
    check([r.text containsString:@"United States: target 2,000,000 views, runs until"], @"an end time ahead of now is running");
    check([r.text containsString:@"United Kingdom: target 500,000 views, ended"], @"one behind now has ended");
    check(r.boosts[2].target == 0 && !r.boosts[2].ends && [r.text containsString:@"TikTok doesn\u2019t say: no target given"], @"an empty record stays empty");
    check([r.byline isEqual:@"@noodle.nook, posted 2 weeks ago"], r.byline ?: @"(no byline)");
    check([fact(r, @"Posted from") isEqual:@"United States"], @"a lower-case region still gets a name");
    check([fact(r, @"Has been used as an ad") isEqual:@"No"], @"never advertised says No");
    m.hasEverAdvertised = @YES;
    check([fact(judge(m), @"Has been used as an ad") isEqual:@"Yes"], @"advertised says Yes");
    check([r.link isEqual:@"https://www.tiktok.com/@noodle.nook/video/123"], r.link);
    printf("\n%s\n\n", r.text.UTF8String);

    // Wrong types must read as "not given".
    m = [AWEAwemeModel new];
    m.boostInfo = (id)@{@"region": @"US"}; m.createTime = (id)@[]; m.hasEverAdvertised = (id)@"yes"; m.statistics = (id)@"x";
    m.recReason = (id)@"because";
    r = judge(m);
    check(r && !r.boosts.count && r.views == -1 && !r.tiktokSays.count, @"values of another class are ignored");

    m = [AWEAwemeModel new];
    m.boostTagInfo = [AWEBoostTagModel new]; m.boostTagInfo.label = @"Promoted"; m.boostTagInfo.boostType = 1;
    check([judge(m).evidence.firstObject containsString:@"Promoted"] && [judge(m).headline isEqual:@"Paid content"], @"a promotion tag is evidence, and the headline agrees");

    m = [AWEAwemeModel new];
    m.recReason = [TTKRecReason new];
    m.recReason.recBody = @"We think you will like this.";
    check([judge(m).tiktokSays isEqual:@[@"We think you will like this."]], @"with no list, TikTok's own sentence is used");
    m.recReason.recReasons = @[entry(@"You watched <b>noodle</b> videos "), entry(@""), entry(nil), entry(@"Popular in your area")];
    m.recReasonTag = entry(@"Popular in your area");
    check([judge(m).tiktokSays isEqual:(@[@"You watched noodle videos", @"Popular in your area"])], @"reasons are cleaned and not repeated");
    TTKNewUserRecommendedReasonModel *n = [TTKNewUserRecommendedReasonModel new];
    n.recommendReason = @"interest_code"; n.text = @"You picked Food";
    m.recommendReasonStruct = [TTKNewUserRecommendReasonStruct new]; m.recommendReasonStruct.recommendedReasonEntryList = @[n];
    check([judge(m).tiktokSays.lastObject isEqual:@"You picked Food"], @"a new account's reason is read too");

    m = [AWEAwemeModel new];
    AWEAwemeCommerceModel *c = [AWEAwemeCommerceModel new];
    c.isPseudoAd = YES; m.commerceModel = c; m.boostInfo = @[boost(@"US", @10, nil)];
    r = judge(m);
    check(r.evidence.count == 1 && r.boosts.count == 1, @"paid and boosted shows both, once each");

    // TikTok's guess. The numbers are those of a real video.
    m = [AWEAwemeModel new];
    check(!judge(m).guess.count && ![SovereignReceipts shortGuessForModel:m], @"no numbers, no guess");
    AWEVideoModel *v1 = [AWEVideoModel new];
    v1.duration = @145404; v1.interestSelectionTags = @[@"Science & Education", @"Learning"]; v1.meta = [AWEVideoMetaModel new];
    v1.meta.json = @{@"rec_staytime": @"31.3625640869", @"rec_finish": @"0.0585843846", @"rec_skip": @"0.3611162007", @"rec_like_model_score": @"0.0035185092",
                     @"rec_click_comment_model_score": @"0.3349417448", @"rec_follow": @"0.0000060485"};
    m.video = v1; m.preloadModel = [TTKAwemePreloadModel new];
    ((TTKAwemePreloadModel *)m.preloadModel).predictConfigStr = @"{\"share_in\":0.013992,\"staytime_ds\":30.7,\"finish\":0.9}";
    m.itemID = @"7714000000000000012"; m.groupID = m.itemID;
    r = judge(m);
    check([r.guess isEqual:(@[@[@"You\u2019ll watch for", @"31 s of 2 min 25 s"], @[@"You\u2019ll watch to the end", @"5.9%"], @[@"You\u2019ll skip it", @"36%"], @[@"You\u2019ll open the comments", @"33%"],
                              @[@"You\u2019ll like it", @"0.4%"], @[@"You\u2019ll send it to someone", @"1.4%"], @[@"You\u2019ll follow the creator", @"Under 0.1%"]])], [r.guess.description stringByReplacingOccurrencesOfString:@"\n" withString:@""]);
    check([[SovereignReceipts shortGuessForModel:m] isEqual:@"31 s"], @"the short one is the time");
    check([fact(r, @"Topics") isEqual:@"Science & Education, Learning"], @"topics are listed");
    check(!r.copies.count, @"a video in its own group has no copies");
    m.groupID = @"7172900000000000000";
    check([judge(m).copies.firstObject[1] containsString:@"2022"], judge(m).copies.firstObject[1] ?: @"(none)");
    m.groupID = @"12"; check(!judge(m).copies.count, @"a number without a date in it is ignored");
    v1.meta.json = (id)@"x"; r = judge(m);
    check([r.guess.firstObject isEqual:(@[@"You\u2019ll watch for", @"31 s of 2 min 25 s"])] && r.guess.count == 3, @"without the first copy the second is used");
    ((TTKAwemePreloadModel *)m.preloadModel).predictConfigStr = @"{broken"; v1.meta = (id)@[];
    check(!judge(m).guess.count, @"broken numbers are no numbers");

    // The button. 402 x 874 is an iPhone 17, 375 x 667 an SE.
    CGSize big = {402, 874}, small = {375, 667};
    UIEdgeInsets notch = {62, 0, 34, 0}, flat = {20, 0, 0, 0};
    CGRect other = CGRectMake(12, 62 + 96, 44, 44), f;   // any other button in the way
    f = at(big, notch, NO, 152, @[]);
    check(CGRectEqualToRect(f, CGRectMake(12, 214, 44, 44)), @"starts at the left edge");
    f = at(big, notch, NO, 90, @[@(other)]);
    check(!CGRectIntersectsRect(f, other) && f.origin.y > other.origin.y, @"dropped on another button, it steps below");
    for (NSValue *v in @[@(big), @(small)]) {
        CGSize s = v.CGSizeValue;
        UIEdgeInsets safe = s.height > 700 ? notch : flat;
        for (int right = 0; right < 2; right++) for (int y = -500; y < 2000; y += 25) {
            f = at(s, safe, right, y, @[@(CGRectMake(12, safe.top + 96, 44, 44)), @(CGRectMake(s.width - 40, safe.top + 50, 30, 30)), @(CGRectMake(s.width - 40, safe.top + 90, 30, 30))]);
            BOOL ok = f.origin.y >= safe.top + 52 && CGRectGetMaxX(f) <= s.width && f.origin.x >= 0 && CGRectGetMaxY(f) <= s.height - safe.bottom - 49 - (right ? 420 : 240);
            if (!ok) check(NO, [NSString stringWithFormat:@"stays on a clear part: %@ right %d y %d gives %@", NSStringFromCGSize(s), right, y, NSStringFromCGRect(f)]);
        }
    }
    check(YES, @"every drop lands between the tabs and the caption or the rail");

    // The menu, with everything the modules put in it.
    [SovereignJournal install]; [SovereignRules install]; [SovereignPlayer install]; [SovereignSession install]; [SovereignRecorder install];
    [[SovereignLens shared] install];
    NSString *(^menu)(void) = ^{
        NSMutableArray *groups = [NSMutableArray array];
        for (UIMenu *g in ((UIMenu *)[[SovereignLens shared] performSelector:@selector(menu)]).children) [groups addObject:[[g.children valueForKey:@"title"] componentsJoinedByString:@", "]];
        return [groups componentsJoinedByString:@" | "];
    };
    NSString *want = @"Less like this, This video | Session, More, Settings";
    check([menu() isEqual:want], menu());
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    for (NSString *k in @[@"sov_rules", @"sov_player", @"sov_journal"]) [ud setBool:NO forKey:k];
    [ud setBool:YES forKey:@"sov_recorder"];
    check([menu() isEqual:@"This video | Session, Settings"], @"a feature that is off is not in the menu, and the recorder has its action there");

    // With everything there is, it still fits on a screen.
    for (NSString *k in @[@"sov_rules", @"sov_player", @"sov_journal"]) [ud setBool:YES forKey:k];
    [SovereignCalm install]; [SovereignKeep install]; [SovereignListen install]; [SovereignSpoken install]; [SovereignShare install]; [SovereignCrowd install]; [SovereignPoint install]; [SovereignGood install]; [SovereignLinks install]; [SovereignPeople install];
    check([[menu() componentsSeparatedByString:@", "] count] <= 9, menu());

    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
