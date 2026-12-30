// "What TikTok thinks of you": what is remembered, the sums, and what may leave the phone.
//   tests/run.sh portrait        SOV_PICTURES=/abs/dir also draws the screen there, without a simulator
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPortrait.h"
#import "../src/SovereignRules.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(TTKRecReasonEntryModel, @property NSInteger recType; @property NSString *desc;)
MODEL(TTKRecReason, @property NSArray *recReasons;)
MODEL(AWEVideoMetaModel, @property NSDictionary *json;)
MODEL(AWEVideoModel, @property AWEVideoMetaModel *meta; @property NSNumber *duration; @property NSArray *interestSelectionTags;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID; @property NSInteger followStatus;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property BOOL isAds, isSoftAds; @property AWEUserModel *author;
      @property id video, recReason, commerceModel;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void pump(NSTimeInterval s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static id ask(void (^question)(void (^)(id))) {
    __block id answer = nil;
    __block BOOL back = NO;
    question(^(id a) { answer = a; back = YES; });
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:60];
    while (!back && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    if (!back) check(NO, @"an answer arrived in time");
    return answer;
}
static BOOL near(double a, double b) { return fabs(a - b) < 0.0005; }

// --- rows as the journal gives them ---
static long long next;
static NSMutableArray *rows(void) { return [NSMutableArray array]; }
static NSArray *row(NSInteger day, NSString *who, NSString *topics, double guess, double seconds, NSString *why) {
    id none = NSNull.null;
    //       day     video     seconds     times  handle  uid   name   length photo guess topics why finish comments like followed
    return @[@(day), @(++next), @(seconds), @1, who ?: none, who ?: none, who ? [who stringByAppendingString:@" Name"] : none, @30, @0, guess > 0 ? @(guess) : none, topics ?: none, why ?: none, @0.2, @0.3, @0.004, @0];
}
static NSArray *with(NSArray *row, NSDictionary *changes) {
    NSMutableArray *m = [row mutableCopy];
    for (NSNumber *at in changes) m[at.intValue] = changes[at];
    return m;
}
static void add(NSMutableArray *to, int n, NSArray *(^make)(int)) { for (int i = 0; i < n; i++) [to addObject:make(i)]; }
static NSString *who(int i) { return [NSString stringWithFormat:@"creator%d", i]; }
static SovPortraitTopic *topic(SovPortrait *p, NSString *name) { for (SovPortraitTopic *t in p.topics) if ([t.name isEqual:name]) return t; return nil; }
static NSArray *waits(SovPortrait *p, NSString *what) { for (NSArray *w in p.waiting) if ([w[0] isEqual:what]) return w; return nil; }

static NSString *const kRecent4 = @"4\tYou may engage with this post based on your recent activity";
static NSString *const kLonger = @"3\tThis video is longer, and you seem to like longer videos";

static void logic(void) {
    const NSInteger today = 20260103;   // the days before are in another year
    SovPortrait *p = [SovPortrait portraitOf:@[] today:today];
    check(!p.ready && !p.headline && p.videos == 0 && p.expected == -1, @"no videos, nothing to say");
    check([waits(p, @"What TikTok fills your feed with") isEqual:(@[@"What TikTok fills your feed with", @0, @30])], @"and it says how many it takes");
    check([SovPortraitPoster pictureOf:p] == nil, @"nor a picture");

    NSMutableArray *r = rows();
    add(r, 29, ^(int i) { return row(today, who(i), @"Comedy", 20, 20, kRecent4); });
    p = [SovPortrait portraitOf:r today:today];
    check(!p.ready && [waits(p, @"What TikTok expects you to do")[1] isEqual:@29], @"29 videos are not enough");
    [r addObject:row(today, @"one.more", @"Comedy", 20, 20, kRecent4)];
    p = [SovPortrait portraitOf:r today:today];
    check(p.ready && p.topics.count == 1 && near(p.topics[0].share, 1) && [p.headline isEqual:@"Mostly Comedy"] && p.rest == 0 && p.large == 1, @"30 are");
    check(near(p.expected, 20) && near(p.stayed, 20) && near(p.finish, 0.2) && near(p.comments, 0.3) && near(p.like, 0.004), @"its guesses are averaged");
    check(!p.movedSince && [waits(p, @"How your topics change over time") isEqual:(@[@"How your topics change over time", @20260106])], @"on the first day it says when it can tell what moved");
    NSMutableArray *late = [r mutableCopy];
    [late insertObject:row(20251230, @"untagged", nil, 0, 5, nil) atIndex:0];
    check([waits([SovPortrait portraitOf:late today:today], @"How your topics change over time")[1] isEqual:@20260106], @"counted from the first day with topics");
    check(p.days.count == 0, @"one day is no row of days");
    check(!p.miss && p.comparable, @"a guess that is right is not a miss");
    check(!p.pushed.count && [waits(p, @"Creators TikTok keeps sending you")[2] isEqual:@100], @"\"nobody\" takes a hundred videos");
    [r addObject:@[@1]]; [r addObject:with(r[0], @{@0: NSNull.null, @1: NSNull.null, @2: NSNull.null, @3: NSNull.null, @10: @7, @11: @[], @12: @"x"})];
    check([SovPortrait portraitOf:r today:today] != nil, @"odd rows do no harm");

    // --- topics: near-synonyms, halves, the rest ---
    r = rows();
    add(r, 40, ^(int i) { return row(today, who(i), i < 30 ? @"Comedy\nFunny\nMemes" : i < 36 ? @"Comedy\nFunny" : @"Comedy", 20, 20, nil); });
    add(r, 20, ^(int i) { return row(today, who(i), @"News", 20, 20, nil); });
    add(r, 10, ^(int i) { return row(today, who(i), @"News\nComedy", 20, 20, nil); });
    add(r, 5, ^(int i) { return row(today, who(i), nil, 20, 20, nil); });
    p = [SovPortrait portraitOf:r today:today];
    check(p.tagged == 70 && p.untagged == 5 && p.topics.count == 2, @"Comedy, Funny and Memes are one topic");
    check([topic(p, @"Comedy").with isEqual:(@[@"Funny", @"Memes"])], @"and it says so");
    check(topic(p, @"Comedy").count == 50 && near(topic(p, @"Comedy").share, 45.0 / 70) && near(topic(p, @"News").share, 25.0 / 70), @"a video with two topics counts half for each, so the shares add up");
    check([[SovPortrait portraitOf:[r subarrayWithRange:NSMakeRange(0, 45)] today:today].headline isEqual:@"Mostly Comedy"], @"mostly: half or more");
    r = rows();
    add(r, 34, ^(int i) { return row(today, who(i), i < 14 ? @"Pets" : i < 24 ? @"News" : [NSString stringWithFormat:@"Rare %d", i], 20, 20, nil); });
    p = [SovPortrait portraitOf:r today:today];
    check([p.headline isEqual:@"Pets and News"] && p.large == 2 && near(p.rest, 10.0 / 34), @"two close topics share the headline, small ones go together");
    add(r, 10, ^(int i) { return row(today, who(i), @"Pets", 20, 20, nil); });
    check([[SovPortrait portraitOf:r today:today].headline isEqual:@"Mostly Pets"], @"one that pulls away takes it");

    // --- how it moved ---
    r = rows();
    add(r, 60, ^(int i) { return row(20251226 + i % 5, who(i), i % 10 < 8 ? @"Comedy" : @"Pets", 20, 20, nil); });
    add(r, 40, ^(int i) { return row(i < 20 ? 20260101 : 20260103, who(i), i % 10 < 4 ? @"Comedy" : @"Pets", 20, 20, nil); });
    p = [SovPortrait portraitOf:r today:today];
    check(p.first == 20251226 && p.movedSince == 20260101 && p.before == 60 && p.after == 40, @"the last three days are held against the ones before, across the year");
    check(topic(p, @"Pets").moved && near(topic(p, @"Pets").was, 0.2) && near(topic(p, @"Pets").now, 0.6), @"what rose is found");
    check(p.days.count == 9 && p.days[0].count == 12 && !p.days[5].shares && near([p.days[0].shares[0] doubleValue] + [p.days[0].shares[1] doubleValue], 1), @"one entry a day, the days without videos too");
    r = rows();
    add(r, 100, ^(int i) { return row(i < 60 ? 20251226 : 20260102, who(i), i % 10 < (i < 60 ? 5 : 6) ? @"Comedy" : @"Pets", 20, 20, nil); });
    p = [SovPortrait portraitOf:r today:today];
    check(p.movedSince && !topic(p, @"Pets").moved, @"50% to 40% on so few videos is chance");

    // --- reasons ---
    r = rows();
    add(r, 40, ^(int i) { return row(today, who(i), nil, 0, 5, i < 30 ? kRecent4 : [NSString stringWithFormat:@"6\tYou are following creator%d Name\n%@", i, kRecent4]); });
    p = [SovPortrait portraitOf:r today:today];
    check(p.explained == 40 && p.reasons.count == 2 && p.reasons[0].count == 40 && [p.reasons[1].text isEqual:@"You are following \u2026"] && p.reasons[1].count == 10 && p.reasons[1].nameless, @"a creator's name is taken out of the reason, and the reason counted once");
    r = rows();
    add(r, 40, ^(int i) { return row(today, who(i), nil, 0, 5, i < 25 ? @"5\tThis post is popular in your country" : i < 35 ? @"5\tThis video is popular in your country" : [NSString stringWithFormat:@"8\tLiked by your friend %@", i % 2 ? @"Anna" : @"Bob Smith"]); });
    p = [SovPortrait portraitOf:r today:today];
    check([p.reasons[0].text isEqual:@"This post is popular in your country"] && p.reasons[0].count == 35, @"\"video\" and \"post\" are the same reason");
    check([p.reasons[1].text isEqual:@"Liked by your friend \u2026"] && !p.reasons[1].nameless, @"a friend's name is left out, and that reason stays out of the picture");
    r = rows();
    add(r, 40, ^(int i) { return row(today, who(i), nil, 0, 5, i < 35 ? @"8\tLiked by Anna" : kLonger); });
    p = [SovPortrait portraitOf:r today:today];
    check(!p.reasons[0].nameless && p.reasons[1].nameless, @"even if one friend is the only one it ever names");
    r = rows();
    add(r, 40, ^(int i) { return row(today, @"the.only", nil, 0, 5, @"6\tYou are following Somebody Else"); });
    check(![SovPortrait portraitOf:r today:today].reasons[0].nameless, @"nor a name that only one creator's videos bring");

    // --- expectations and misses ---
    r = rows();
    add(r, 30, ^(int i) { return row(today, who(i), @"Comedy", 20, 19 + i % 3, kRecent4); });
    add(r, 12, ^(int i) { return with(row(today, who(i), @"Pets", 20, 45 + i % 5, kRecent4), @{@12: @0.5, @14: @0.02}); });
    add(r, 12, ^(int i) { return with(row(today, who(i), @"News", 40, 8 + i % 3, kLonger), @{@7: @120, @13: @0.6}); });
    add(r, 6, ^(int i) { return row(today, who(i), @"Rare", 1, 300, nil); });
    add(r, 12, ^(int i) { return row(today, who(i), @"Asleep", 20, i ? 20 : 2000, nil); });
    p = [SovPortrait portraitOf:r today:today];
    check([p.miss.text isEqual:@"This video is longer, and you seem to like longer videos"] || [p.miss.text isEqual:@"News"], [@"the furthest guess is found: " stringByAppendingString:p.miss.text ?: @"none"]);
    check(p.miss.count == 12 && near(p.miss.expected, 40) && near(p.miss.stayed, 9), @"with both numbers, not from six odd videos nor from one long one");
    NSString *hopes = [[p.hopes valueForKey:@"what"] componentsJoinedByString:@", "], *topics = [[p.hopes valueForKey:@"topic"] componentsJoinedByString:@", "], *values = [[p.hopes valueForKey:@"value"] componentsJoinedByString:@", "];
    check([hopes isEqual:@"What you watch the longest, You\u2019ll watch to the end, You\u2019ll open the comments, You\u2019ll like it"] && [topics isEqual:@"News, Pets, News, Pets"] && [values isEqual:@"40s, 50%, 60%, 2.0%"] && p.hopes[0].count == 12, [NSString stringWithFormat:@"where it expects the most: %@ | %@", topics, values]);
    NSInteger ends = 0;   // 30 s long, on screen for 29 or more
    for (NSArray *x in r) ends += [x[2] doubleValue] >= [x[7] doubleValue] - 1;
    check(p.timed == 72 && near(p.finished, ends / 72.0), [NSString stringWithFormat:@"watched to the end is counted (%ld of 72)", (long)ends]);
    r = rows();
    add(r, 40, ^(int i) { return with(row(today, who(i), @"Pets", 20, 60, nil), @{@3: @3, @8: @(i < 5)}); });
    p = [SovPortrait portraitOf:r today:today];
    check(near(p.expected, 60) && !p.miss && p.timed == 35 && near(p.finished, 0), @"seen three times is expected three times; photos have no end");
    r = rows();
    add(r, 40, ^(int i) { return with(row(today, who(i), nil, 20, 20, nil), @{@12: NSNull.null, @13: NSNull.null, @14: NSNull.null}); });
    p = [SovPortrait portraitOf:r today:today];
    check(p.expected > 0 && p.finish == -1 && p.comments == -1 && p.like == -1 && waits(p, @"How likely you are to like or comment"), @"a history from before the chances were kept says what is missing");

    // --- who it keeps sending ---
    r = rows();
    add(r, 100, ^(int i) { return row(today, who(i), nil, 0, 20, nil); });
    check([SovPortrait portraitOf:r today:today].nobody && !waits([SovPortrait portraitOf:r today:today], @"Creators TikTok keeps sending you"), @"nobody, and enough videos to say so");
    NSMutableArray *old = [r mutableCopy];
    add(old, 4, ^(int i) { return with(row(today, @"from.before", nil, 0, 1, nil), @{@15: NSNull.null}); });
    p = [SovPortrait portraitOf:old today:today];
    check(!p.nobody && !p.pushed.count, @"a creator from before it was known who you follow is not accused, and nor is it said to be nobody");
    add(r, 4, ^(int i) { return row(today, @"pest", nil, 0, 2, nil); });
    add(r, 2, ^(int i) { return row(today, @"twice", nil, 0, 1, nil); });
    add(r, 5, ^(int i) { return row(today, @"once.held", nil, 0, i ? 1 : 30, nil); });
    add(r, 5, ^(int i) { return with(row(today, @"followed", nil, 0, 1, nil), @{@15: @1}); });
    add(r, 5, ^(int i) { return with(row(today, @"short.and.seen", nil, 0, 4, nil), @{@7: @4}); });
    NSArray *same = row(today, @"same.video", nil, 0, 1, nil);
    add(r, 4, ^(int i) { return with(same, @{@0: @(today - i % 2)}); });
    p = [SovPortrait portraitOf:r today:today];
    check(!p.nobody && p.pushed.count == 1 && [p.pushed[0].handle isEqual:@"pest"] && p.pushed[0].count == 4 && near(p.pushed[0].seconds, 2), [@"only the one that was left every time: " stringByAppendingString:[[p.pushed valueForKey:@"handle"] componentsJoinedByString:@" "]]);
}

// --- from TikTok's model to the answer ---
static AWEAwemeModel *video(int i) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"77%06d", i];
    m.descriptionString = @"A video";
    m.author = [AWEUserModel new];
    m.author.customID = [NSString stringWithFormat:@"maker%d", i]; m.author.nickname = [NSString stringWithFormat:@"Maker No. %d", i]; m.author.userID = m.author.customID;
    m.author.followStatus = i % 2 ? 2 : 0;
    AWEVideoModel *v = [AWEVideoModel new];
    v.duration = @30400; v.interestSelectionTags = @[@"Comedy", @"Funny"]; v.meta = [AWEVideoMetaModel new];
    v.meta.json = @{@"rec_staytime": @"23.2", @"rec_finish": @"0.1470", @"rec_like_model_score": @"0.0050", @"rec_click_comment_model_score": @"0.2200"};
    m.video = v;
    TTKRecReasonEntryModel *a = [TTKRecReasonEntryModel new], *b = [TTKRecReasonEntryModel new];
    a.recType = 4; a.desc = @"You may engage with this post\n based on your <b>recent</b> activity ";
    b.recType = 6; b.desc = [@"You are following " stringByAppendingString:m.author.nickname];
    TTKRecReason *why = [TTKRecReason new];
    why.recReasons = i % 2 ? @[a, b] : @[a];
    m.recReason = why;
    return m;
}

static void remembered(NSString *dir) {
    SovereignJournal *j = [[SovereignJournal alloc] initWithFolder:dir fullText:YES];
    for (int i = 0; i < 40; i++) { AWEAwemeModel *m = video(i); [j shown:m elsewhere:NO]; [j ended:m]; }
    AWEAwemeModel *elsewhere = video(50);
    [j shown:elsewhere elsewhere:YES]; [j ended:elsewhere];
    NSArray *stored = ask(^(void (^r)(id)) { [j ask:@"SELECT tt_why, tt_finish, tt_comments, tt_like, tt_followed FROM video WHERE item='77000001'" with:nil then:r]; });
    check([stored isEqual:(@[@[@"4\tYou may engage with this post based on your recent activity\n6\tYou are following Maker No. 1", @0.147, @0.22, @0.005, @1]])], [@"what is kept of a video: " stringByAppendingString:[stored.description stringByReplacingOccurrencesOfString:@"\n" withString:@""] ?: @"nothing"]);
    SovPortrait *p = ask(^(void (^r)(id)) { [SovPortrait readFrom:j then:r]; });
    check(p.videos == 40 && p.explained == 40 && p.reasons.count == 2 && [p.reasons[1].text isEqual:@"You are following \u2026"] && near(p.finish, 0.147) && near(p.expected, 23.2) && [p.headline isEqual:@"Mostly Comedy"], @"and read back from the journal, For You only");

    // Wrong types, and nothing at all.
    AWEAwemeModel *odd = video(60);
    ((AWEVideoModel *)odd.video).meta = (id)@"x"; odd.recReason = (id)@[@"x"]; odd.author = nil;
    AWEAwemeModel *range = video(61);
    ((AWEVideoModel *)range.video).meta.json = @{@"rec_finish": @"7", @"rec_like_model_score": @"-1", @"rec_click_comment_model_score": @[]};
    ((TTKRecReason *)range.recReason).recReasons = (id)@{@"a": @1};
    for (AWEAwemeModel *m in @[odd, range]) { [j shown:m elsewhere:NO]; [j ended:m]; }
    stored = ask(^(void (^r)(id)) { [j ask:@"SELECT tt_why, tt_finish, tt_comments, tt_like FROM video WHERE item IN ('77000060','77000061')" with:nil then:r]; });
    NSArray *none = @[NSNull.null, NSNull.null, NSNull.null, NSNull.null];
    check([stored isEqual:(@[none, none])], @"values of another kind are not kept");

    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_journalPortrait"];
    AWEAwemeModel *off = video(70);
    [j shown:off elsewhere:NO]; [j ended:off];
    stored = ask(^(void (^r)(id)) { [j ask:@"SELECT tt_why, tt_finish, tt_comments, tt_like, tt_followed, guess FROM video WHERE item='77000070'" with:nil then:r]; });
    check([[stored.firstObject subarrayWithRange:NSMakeRange(0, 5)] isEqual:[none arrayByAddingObject:NSNull.null]] && ![SovereignPortrait isOn], @"off: nothing is kept for it, the rest of the history goes on");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_journalPortrait"];
    check([SovereignPortrait isOn], @"on by default");
    ask(^(void (^r)(id)) { [j close:^{ r(nil); }]; });
}

// --- the screen and the picture ---
static NSMutableString *words(UIView *v, NSMutableString *into) {
    if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text) [into appendFormat:@"%@\n", ((UILabel *)v).text];
    for (UIView *s in v.subviews) words(s, into);
    return into;
}
static void draw(UIView *v, NSString *name) {
    NSString *dir = NSProcessInfo.processInfo.environment[@"SOV_PICTURES"];
    if (!dir) return;
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new];
    f.scale = 2;
    UIImage *i = [[[UIGraphicsImageRenderer alloc] initWithSize:v.bounds.size format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) { [v.layer renderInContext:c.CGContext]; }];
    [UIImagePNGRepresentation(i) writeToFile:[dir stringByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
}
@interface SovPortraitScreen (Test)
- (void)show:(SovPortrait *)p;
@property (nonatomic, strong) UIStackView *page;
@end
// The whole page in one picture. Without a window it is always light and in the normal text
// size: `big` shows what is laid out for the largest sizes, not how large that is.
static NSString *screen(SovPortrait *p, NSString *name, BOOL big) {
    __block NSString *said = nil;
    UITraitCollection *t = [UITraitCollection traitCollectionWithTraitsFromCollections:@[[UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight],
        [UITraitCollection traitCollectionWithDisplayScale:2],
        [UITraitCollection traitCollectionWithPreferredContentSizeCategory:big ? UIContentSizeCategoryAccessibilityLarge : UIContentSizeCategoryLarge]]];
    [t performAsCurrentTraitCollection:^{
        UIViewController *parent = [UIViewController new];
        SovPortraitScreen *s = [SovPortraitScreen new];
        [parent addChildViewController:s];
        [parent setOverrideTraitCollection:t forChildViewController:s];
        s.view.frame = CGRectMake(0, 0, 402, 900);
        [parent.view addSubview:s.view];
        [s show:p];
        [s.view layoutIfNeeded];
        s.view.frame = CGRectMake(0, 0, 402, s.page.frame.size.height + 40);
        [s.view setNeedsLayout];
        [s.view layoutIfNeeded];
        said = words(s.page, [NSMutableString string]);
        s.view.backgroundColor = [UIColor colorWithWhite:0.95 alpha:1];
        draw(s.view, name);
    }];
    return said;
}

static void looks(void) {
    NSInteger today = 20260103;
    NSMutableArray *r = rows();
    srandom(3);
    NSArray *kinds = @[@[@"Comedy\nFunny\nMemes", @17, @16, @0.27], @[@"Comedy\nFunny", @18, @17, @0.25], @[@"Comedy\nFunny\nMemes", @16, @18, @0.29], @[@"Animals", @19, @36, @0.26], @[@"Current Affairs", @31, @22, @0.06], @[@"Science & Education\nLearning", @33, @30, @0.05], @[@"Food & Drink", @22, @19, @0.14], @[@"Travel", @24, @18, @0.11], @[@"DIY\nSports", @26, @21, @0.09]];
    for (int i = 0; i < 320; i++) {
        NSArray *k = kinds[i % 3 ? random() % 5 : random() % kinds.count];
        NSString *w = i % 40 == 0 ? @"secret.creator" : [NSString stringWithFormat:@"hidden%d", i];
        BOOL pest = i % 40 == 0;
        [r addObject:with(row(i < 230 ? 20251221 + i % 11 : 20260101 + i % 3, w, k[0], [k[1] doubleValue], pest ? 2 : [k[2] doubleValue] * (50 + random() % 100) / 100, i % 4 ? kRecent4 : i % 8 ? [NSString stringWithFormat:@"6\tYou are following %@ Name", w] : @"8\tLiked by Friendname"), @{@12: k[3]})];
    }
    [r sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
    SovPortrait *p = [SovPortrait portraitOf:r today:today];
    NSString *said = screen(p, @"page", NO);
    check([said hasPrefix:p.headline] && [said containsString:@"320 videos"] && [said containsString:@"@secret.creator"], @"the screen says what it knows, with the number of videos");
    check([said rangeOfString:@"\u2014"].length == 0, @"without a long dash");
    check([said containsString:@"Funny and Memes with Comedy"], @"and how topics were put together");
    said = screen(p, @"page-for-large-text", YES);
    check([said containsString:@"Science & Education"], @"at the largest sizes every topic is a row");
    screen([SovPortrait portraitOf:[r subarrayWithRange:NSMakeRange(0, 12)] today:today], @"early", NO);

    // Two weeks of heavy use, with many topics on each.
    NSMutableArray *many = rows();
    for (int i = 0; i < 9000; i++) {
        NSMutableArray *t = [NSMutableArray array];
        for (int k = 0; k < 4; k++) [t addObject:[NSString stringWithFormat:@"Topic %ld", random() % 60]];
        [many addObject:row(20251221 + i / 900, who(random() % 3000), [t componentsJoinedByString:@"\n"], 20, random() % 60, kRecent4)];
    }
    CFTimeInterval began = CACurrentMediaTime();
    SovPortrait *heavy = [SovPortrait portraitOf:many today:today];
    double ms = (CACurrentMediaTime() - began) * 1000;
    check(heavy.videos == 9000 && ms < 1500, [NSString stringWithFormat:@"9,000 videos take %.0f ms, off the main thread", ms]);

    // What the picture says, read from the views it is drawn from.
    UIView *poster = [SovPortraitPoster performSelector:@selector(viewOf:) withObject:p];
    said = words(poster, [NSMutableString string]);
    check([said containsString:@"thinks of me"] && [said containsString:@"Comedy"] && [said containsString:@"it expects"], @"the picture has the main things");
    BOOL clean = YES;
    for (NSString *n in @[@"secret", @"hidden", @"Friendname", @"@", @"\u2014"]) if ([said rangeOfString:n].length) clean = NO;
    check(clean, @"and nobody's name");
    UIImage *i = [SovPortraitPoster pictureOf:p];
    check(i.size.width * i.scale == 1080 && i.size.height * i.scale == 1920, @"1080 by 1920");
    NSString *dir = NSProcessInfo.processInfo.environment[@"SOV_PICTURES"];
    if (dir) [UIImagePNGRepresentation(i) writeToFile:[dir stringByAppendingPathComponent:@"picture.png"] atomically:YES];
    // A friend's reason may be the most common one of all.
    NSMutableArray *f = rows();
    add(f, 60, ^(int n) { return row(today, who(n), @"Comedy", 20, n % 2 ? 60 : 70, n % 5 ? @"8\tLiked by Friendname" : kLonger); });
    said = words([SovPortraitPoster performSelector:@selector(viewOf:) withObject:[SovPortrait portraitOf:f today:today]], [NSMutableString string]);
    check(![said containsString:@"Friendname"] && ![said containsString:@"Liked by"], @"not even when a friend is the reason for most of it");
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_journal": @YES}];
    [SovereignPortrait install];
    logic();
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    remembered(tmp);
    [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];

    NSString *home = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:@"sov_journalPortrait"]) home = g.title;
    check([home isEqual:@"History"], [@"its switch is in settings, under " stringByAppendingString:home ?: @"nothing"]);
    looks();
    pump(0.1);
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
