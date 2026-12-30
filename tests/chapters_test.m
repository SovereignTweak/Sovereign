// Chapters: what a video is about, how a page is put in groups, where a title page comes, and
// what every way off it does. tests/run.sh chapters
#import "../src/SovereignChapters.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignGood.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignTopics.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEVideoMetaModel, @property NSDictionary *json;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property NSArray *interestSelectionTags; @property AWEVideoMetaModel *meta;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEVideoModel *video; @property AWEUserModel *author; @property BOOL isAds, userDigged, userFavorited; @property id cellRoom, photoAlbum; @property NSInteger awemeType;)
MODEL(AWEHotListDataController, @property NSMutableArray *dataSource;)

@interface AWENewFeedTableViewController : UIViewController
@property (nonatomic, strong) AWEAwemeModel *currentAweme;
@property (nonatomic, strong) AWEHotListDataController *dataController;
@property (nonatomic) BOOL isPlaying;
@property (nonatomic) int plays, pauses, backs;
@end
@implementation AWENewFeedTableViewController
- (void)play { self.plays++; self.isPlaying = YES; }
- (void)pause { self.pauses++; self.isPlaying = NO; }
- (void)scrollToPreviousVideo { self.backs++; }
@end
@interface FakePlayer : NSObject
@property BOOL isPlaying;
@property double currentPlaybackTime, duration, playbackRate, volume;
@property AWEAwemeModel *model;
@property UIViewController *container;
@property NSMutableArray *seeks;
@end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { [self.seeks addObject:@(t)]; self.currentPlaybackTime = t; done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v { self.volume = v; }
- (UIImage *)currentFrameAsImage { return nil; }
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(NSString *got, NSString *want) { check([got isEqual:want] || got == want, [NSString stringWithFormat:@"\"%@\"%@", want, [got isEqual:want] || got == want ? @"" : [NSString stringWithFormat:@"  but got \"%@\"", got]]); }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void set(NSString *key, id v) { [NSUserDefaults.standardUserDefaults setObject:v forKey:key]; }

// C comedy, N news, F food, A animals, D daily life, . nothing, L a LIVE, $ an ad
static AWEAwemeModel *video(char c) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(n++).stringValue;
    m.descriptionString = [NSString stringWithFormat:@"%c", c];
    m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    m.video = [AWEVideoModel new]; m.video.duration = @30000;
    m.video.meta = [AWEVideoMetaModel new]; m.video.meta.json = @{@"rec_staytime": @"30"};
    m.video.interestSelectionTags = c == 'C' ? @[@"Comedy", @"Funny", @"Memes"] : c == 'N' ? @[@"Current Affairs"] : c == 'F' ? @[@"Food & Drink"] : c == 'A' ? @[@"Animals"] : c == 'D' ? @[@"Daily Life", @"vlogs"] : @[];
    if (c == 'L') { m.itemID = [@"card_" stringByAppendingString:m.itemID]; m.video.interestSelectionTags = @[@"Comedy"]; }
    if (c == '$') { m.isAds = YES; m.video.interestSelectionTags = @[@"Comedy"]; }
    return m;
}
static NSArray *page(NSString *letters) { NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < letters.length; i++) [a addObject:video((char)[letters characterAtIndex:i])]; return a; }
static NSString *letters(NSArray *p) { return [[p valueForKey:@"descriptionString"] componentsJoinedByString:@""]; }

static SovereignChapters *H;
static SovereignSession *S;
static AWENewFeedTableViewController *feed;
static FakePlayer *player;
static NSMutableArray *list(void) { return feed.dataController.dataSource; }
static SovChapterCard *card(void) { return [S.cover isKindOfClass:[SovChapterCard class]] ? (SovChapterCard *)S.cover : nil; }

static void fresh(void) {
    if ([S.cover isKindOfClass:[SovCalmCard class]]) ((SovCalmCard *)S.cover).onBack(); else if (S.cover) [S lift:S.cover];
    if (feed) [S feedLeft:feed];
    H = [SovereignChapters shared];                   // nothing from before
    [H setValue:[NSMutableArray array] forKey:@"_chapters"]; [H setValue:[NSMutableDictionary dictionary] forKey:@"_of"]; [H setValue:@0 forKey:@"_in"];
    for (NSString *k in @[@"_open", @"_item", @"_now"]) [H setValue:nil forKey:k];
    feed = [AWENewFeedTableViewController new];
    feed.dataController = [AWEHotListDataController new];
    feed.dataController.dataSource = [NSMutableArray array];
    feed.view.frame = CGRectMake(0, 0, 393, 760);
    [S feedAppeared:feed];
    player = nil;
}
static void load(NSString *l) { [list() addObjectsFromArray:[H arrange:page(l) fresh:!list().count]]; }
static FakePlayer *cellFor(AWEAwemeModel *m) {
    FakePlayer *p = [FakePlayer new];
    p.model = m; p.duration = 30; p.volume = 1; p.isPlaying = YES; p.seeks = [NSMutableArray array];
    p.container = [UIViewController new]; p.container.view.frame = feed.view.bounds;
    [feed addChildViewController:p.container];
    return p;
}
static void show(AWEAwemeModel *m) { feed.currentAweme = m; feed.isPlaying = YES; [NSNotificationCenter.defaultCenter postNotificationName:SovVideoShownNotification object:nil userInfo:@{@"model": m, @"forYou": @YES}]; }
// A swipe, as the hooks tell it.
static void to(NSUInteger i) {
    FakePlayer *old = player;
    player = cellFor(list()[i]);
    [H willShow:(id)player];
    player.currentPlaybackTime = 0.3;
    if (old) [H gone:(id)old];
    [[SovereignPlayer shared] playerDidShow:(id)player];
    show(player.model);
    spin(0.02);
}

static void words(void) {
    printf("\n-- what they are called\n");
    // Seen on the phone, and in what it sent.
    NSDictionary *real = @{@"Comedy": @"comedy", @"Funny": @"comedy", @"Memes": @"comedy", @"Current Affairs": @"the news", @"Daily Life": @"daily life", @"Travel": @"travel and the outdoors", @"vlogs": @"daily life",
        @"Science & Education": @"science and learning", @"Learning": @"science and learning", @"Food & Drink": @"food", @"Food and Drink": @"food", @"Beauty & Style": @"beauty and style", @"Animals": @"animals", @"Outdoors": @"travel and the outdoors",
        @"DIY & Handicrafts": @"arts and crafts", @"Fitness & Health": @"fitness and health", @"Music": @"music and dance", @"Performance": @"music and dance", @"Home & Garden": @"home and garden", @"Sports": @"sports", @"Oddly Satisfying": @"oddly satisfying things"};
    for (NSString *t in [real.allKeys sortedArrayUsingSelector:@selector(compare:)]) { NSString *s = SovChapterSubject(@[t]); NSString *n = s ? SovChapterName(@[s]) : nil; check([n isEqual:real[t]], [NSString stringWithFormat:@"%@: \"That was %@.\"", t, n]); }
    check(!SovChapterSubject(@[@"Others"]) && !SovChapterSubject(@[]) && !SovChapterSubject(@[@"\U0001F525"]), @"a word that is not known makes no chapter");
    same(SovChapterSubject(@[@"Current Affairs", @"Comedy", @"Funny", @"Memes"]), @"comedy");
    same(SovChapterSubject(@[@"Daily Life", @"Travel"]), @"travel");
    same(SovChapterSubject(@[@"Current Affairs", @"Comedy"]), @"news");
    same(SovChapterName(@[@"food", @"animals"]), @"food and animals");
    same(SovChapterName(@[@"learning", @"travel"]), @"science and travel");
    same(SovChapterLength(6, 180), @"6 videos, about 3 min"); same(SovChapterLength(4, 30), @"4 videos, under a minute"); same(SovChapterLength(5, 0), @"5 videos");
}

static BOOL sameOnes(NSArray *a, NSArray *b) { return a.count == b.count && [[NSSet setWithArray:a] isEqual:[NSSet setWithArray:b]]; }

static void order(void) {
    printf("\n-- in groups\n");
    fresh();
    NSArray *p = page(@"CNCFCNCA");
    set(@"sov_calm_chapters", @NO);
    check([H arrange:p fresh:NO] == p, @"off: TikTok's own order");
    set(@"sov_calm_chapters", @YES);
    NSArray *q = [H arrange:p fresh:NO];
    same(letters(q), @"FACCCCNN");
    check(sameOnes(p, q), @"none is lost, none comes twice");
    check([p indexOfObject:q[2]] < [p indexOfObject:q[3]] && [p indexOfObject:q[3]] < [p indexOfObject:q[4]], @"alike keep their order");
    same(letters([H arrange:page(@"NFNAC.N.") fresh:NO]), @"NNNFAC..");
    check([H chapterOf:[q[7] itemID]].items.count == 5, @"two at the end of a page and three in the next make one chapter");

    fresh(); same(letters([H arrange:page(@"CNCNAFD.") fresh:NO]), @"AFD.CNCN");
    fresh(); same(letters([H arrange:page(@"CLCNC$CN") fresh:NO]), @"CLCCC$NN");
    fresh(); q = [H arrange:page(@"NCCACC") fresh:YES]; same(letters(q), @"NACCCC");
    fresh(); p = page(@"CNFAD..."); check([[H arrange:p fresh:NO] isEqual:p], @"too mixed: left as it came");
    fresh(); same(letters([H arrange:page(@"CCCCCCCCCC") fresh:NO]), @"CCCCCCCCCC");
    // The one that is playing and the next one stay where they are.
    fresh(); p = page(@"CNCNCNCN"); show(p[1]);
    q = [H arrange:p fresh:YES]; same([letters(q) substringToIndex:3], @"CNC"); check(sameOnes(p, q), @"with what is on screen in the page, only what comes later moves");
    check([H arrange:(id)@"odd" fresh:NO] != nil && ![H arrange:nil fresh:NO] && [[H arrange:@[@"x", @7] fresh:NO] count] == 2, @"and nothing odd breaks it");

    // Many pages, any mix.
    srandom(7);
    fresh();
    NSMutableArray *all = [NSMutableArray array], *came = [NSMutableArray array];
    const char *mix = "CCCCNNFADC..C.L$";
    BOOL fine = YES;
    for (int k = 0; k < 300; k++) {
        NSMutableString *l = [NSMutableString string];
        for (long n = 5 + random() % 8; n > 0; n--) [l appendFormat:@"%c", mix[random() % 16]];
        NSArray *a = page(l), *b = [H arrange:a fresh:NO];
        [all addObjectsFromArray:a]; [came addObjectsFromArray:b];
        for (NSUInteger i = 0; i < a.count; i++) { char c = [[a[i] descriptionString] characterAtIndex:0]; if (c == 'L' || c == '$') fine &= a[i] == b[i]; }
        fine &= sameOnes(a, b);
    }
    check(fine && sameOnes(all, came), @"three hundred pages: every video once, every LIVE and ad in its place");
    check([[H valueForKey:@"_chapters"] count] <= 60, @"and only the last chapters are remembered");
}

// How often a page comes for somebody who sees what the journals so far say: one in four without
// a topic, a third comedy, the rest spread out. Pages of eight.
static void often(void) {
    fresh();
    srandom(11);
    NSArray *kinds = @[@[@"", @268], @[@"Comedy", @308], @[@"Current Affairs", @84], @[@"Science & Education", @61], @[@"Food & Drink", @58], @[@"Animals", @47], @[@"Music", @40], @[@"Beauty & Style", @22], @[@"Travel", @9]];
    NSMutableArray *feedList = [NSMutableArray array];
    for (int k = 0; k < 200; k++) {
        NSMutableArray *p = [NSMutableArray array];
        for (int i = 0; i < 8; i++) {
            long at = random() % 897; NSUInteger j = 0; while ((at -= [kinds[j][1] integerValue]) >= 0) j++;
            AWEAwemeModel *m = video('.'); if ([kinds[j][0] length]) m.video.interestSelectionTags = @[kinds[j][0]];
            [p addObject:m];
        }
        [feedList addObjectsFromArray:[H arrange:p fresh:NO]];
        if (k > 1) for (id m in [feedList subarrayWithRange:NSMakeRange(feedList.count - 24, 8)]) [H chapterOf:[m itemID]].begun = YES;       // you are two pages behind
    }
    NSInteger good = 0, inside = 0, most = 0;
    for (SovChapter *c in [H valueForKey:@"_chapters"]) if (c.items.count >= 4) { good++; inside += c.items.count; most = MAX(most, (NSInteger)c.items.count); }
    NSString *first = [[H valueForKey:@"_chapters"][0] items][0];
    double every = (double)(feedList.count - [[feedList valueForKey:@"itemID"] indexOfObject:first]) / good;
    check(good >= 25 && most <= 8 && every > 6 && every < 16, [NSString stringWithFormat:@"%ld of 60 groups are chapters, %.1f videos each, none above %ld: a page every %.0f videos", (long)good, (double)inside / good, (long)most, every]);
}

static void pages(void) {
    printf("\n-- the title page\n");
    fresh(); load(@"NCNCNCNCF");
    same(letters(list()), @"NFCCCCNNN");
    to(0); check(!S.cover, @"TikTok does not open with one"); to(1); check(!S.cover, @"nor between two that are in no chapter");
    int pauses = feed.pauses;
    FakePlayer *next = cellFor(list()[2]);
    [H willShow:(id)next];
    SovChapterCard *twin = next.container.view.subviews.lastObject;
    check([twin isKindOfClass:[SovChapterCard class]] && next.volume == 0 && !twin.userInteractionEnabled && twin.accessibilityElementsHidden, @"it scrolls in with the video, which is silent");
    [H gone:(id)next];
    check(!twin.superview && next.volume == 1 && !S.cover, @"let go halfway: it is gone, and the video has its sound");
    to(2);
    check(card() && [S isHolding:feed] && feed.pauses > pauses && !feed.isPlaying, @"there it lies over the feed, and nothing plays");
    same(card().title, @"Next up: comedy"); same(card().text, @"4 videos, about 2 min"); same(card().before, nil);
    spin(0.6);
    check(player.volume == 1 && [player.seeks isEqual:@[@0]] && ![player.container.view.subviews.lastObject isKindOfClass:[SovChapterCard class]], @"behind it the video waits at its start");
    int plays = feed.plays;
    [card() moved:-30 speed:-100 ended:NO]; [card() moved:-30 speed:-100 ended:YES];
    check(card() != nil && feed.plays == plays, @"a small move is not a swipe");
    [card() moved:-60 speed:-900 ended:NO]; [card() moved:-140 speed:-900 ended:YES];
    check(!S.cover && feed.plays == plays + 1, @"a swipe up: it is gone and the video plays");
    to(3); to(4); to(5); check(!S.cover, @"no page inside a chapter");
    to(4); to(5); check(!S.cover, @"nor for going back");
    to(6); check(!S.cover, @"three are no chapter");

    fresh(); load(@"DCCCCNNNN");
    to(0); to(1); [card() go]; to(2); to(3); to(4); to(5);
    same(card().before, @"Those videos were about comedy."); same(card().title, @"Next up: the news");
    int backs = feed.backs;
    [card() moved:140 speed:200 ended:YES];
    check(!S.cover && feed.backs == backs + 1, @"down: back to the one before");
    to(4); to(5); check(!S.cover, @"and it is not shown again");

    fresh(); load(@"DCCCCCCCCCCNNNN");
    to(0); to(1); [card() go]; for (int i = 2; i < 6; i++) to(i);
    to(6); same(card().title, @"Next up: more comedy"); same(card().text, @"5 videos, about 3 min"); [card() go];

    // The next page grows what has not begun, and leaves alone what has.
    fresh(); load(@"DACC"); load(@"CCF"); same(letters(list()), @"DACCCCF");
    to(0); to(1); to(2); same(card().text, @"4 videos, about 2 min"); [card() go];

    printf("\n-- stopping\n");
    fresh(); load(@"DCCCC"); to(0); to(1); SovChapterCard *c = card();
    c.onStop();
    check([S.cover isKindOfClass:[SovCalmCard class]] && ((SovCalmCard *)S.cover).why == SovCalmChapter && !feed.isPlaying, @"Stop here rests the feed");
    same(((SovCalmCard *)S.cover).text, @"This is a good place to stop scrolling.");
    ((SovCalmCard *)S.cover).onBack();
    check(!S.cover && feed.isPlaying && player.volume == 1, @"and Back goes on with the chapter");

    printf("\n-- when there is none\n");
    fresh(); load(@"DCCCC"); to(0); [[SovereignCalm shared] lastOne:list()[0]]; to(1);
    check([S.cover isKindOfClass:[SovCalmCard class]] && ((SovCalmCard *)S.cover).why == SovCalmLast, @"\"my last one\" has the last word");
    fresh(); load(@"DCCCC"); to(0); [list() removeObjectsInRange:NSMakeRange(3, 2)]; to(1);
    check(!S.cover, @"TikTok took two of them away again: no page for the rest");
    fresh(); load(@"DCCCCC"); to(0);
    player = cellFor(list()[1]); [H willShow:(id)player]; show(player.model); [SovereignBus postBlocked:player.model reason:nil where:@"on screen"]; spin(0.05);
    check(!S.cover && player.volume == 1, @"not on one that Sovereign skips"); to(2);
    check(card() != nil, @"the next of them opens it"); same(card().text, @"4 videos, about 2 min"); [card() go];
    fresh(); load(@"DCCCC"); to(0); set(@"sov_calm_chapters", @NO); to(1); check(!S.cover, @"switched off: none, at once"); set(@"sov_calm_chapters", @YES);
    fresh(); load(@"DCCCC"); [[SovereignGood shared] start:3]; NSArray *p = page(@"CNCNCNCN"); check([H arrange:p fresh:NO] == p, @"\"Just the good ones\" has its own order"); to(0); to(1); check(!S.cover, @"and no pages"); [[SovereignGood shared] stop];
    fresh(); load(@"DCCCC"); to(0); [S feedLeft:feed]; player = cellFor(list()[1]); show(player.model); spin(0.02); check(!S.cover, @"nor while something else is in front"); [S feedAppeared:feed];

    // Reading it is not watching.
    __block NSDate *now = [NSDate dateWithTimeIntervalSince1970:1798383758];
    SovereignCalm *C = [SovereignCalm shared]; C.clock = ^{ return now; };
    fresh(); load(@"DCCCC"); to(0); now = [now dateByAddingTimeInterval:5]; to(1); now = [now dateByAddingTimeInterval:50]; [card() go];
    check([now timeIntervalSinceDate:[C valueForKey:@"shownAt"]] < 0.1, @"the time on the page does not count for the video");
}

static void looks(void) {
    printf("\n-- how it is laid out\n");
    SovChapterCard *c = [[SovChapterCard alloc] initWithSubjects:@[@"news"] after:@[@"food", @"animals"] videos:6 seconds:190];
    for (NSValue *v in @[@(CGSizeMake(393, 760)), @(CGSizeMake(375, 600)), @(CGSizeMake(440, 860))]) {
        c.frame = (CGRect){CGPointZero, v.CGSizeValue};
        [c setNeedsLayout]; [c layoutIfNeeded];
        UIView *words = c.subviews[c.subviews.count - 2], *buttons = c.subviews.lastObject;
        check(CGRectGetMaxY(words.frame) + 20 < CGRectGetMinY(buttons.frame) && CGRectGetMinY(words.frame) >= 109 && CGRectGetMaxY(buttons.frame) <= CGRectGetMaxY(c.bounds) - 90, [NSString stringWithFormat:@"room for all of it on %@", NSStringFromCGSize(v.CGSizeValue)]);
    }
    same(c.before, @"Those videos were about food and animals."); same(c.title, @"Next up: the news");
    same([[SovChapterCard alloc] initWithSubjects:@[@"news"] after:@[@"news"] videos:6 seconds:190].title, @"Next up: more news");
    for (NSString *s in @[@"comedy", @"news", @"learning", @"food", @"animals", @"music", @"style", @"travel", @"sports", @"fitness", @"crafts", @"home", @"games", @"cars", @"family", @"love", @"tech", @"money", @"books", @"satisfying", @"shows", @"life"])
        if (![UIImage systemImageNamed:SovChapterSymbol(@[s])]) check(NO, [@"no symbol for " stringByAppendingString:s]);
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignSession install]; [SovereignPlayer install]; [SovereignCalm install]; [SovereignGood install]; [SovereignListen install]; [SovereignChapters install];
    check(![SovereignChapters on], @"off from the start");
    S = [SovereignSession shared]; H = [SovereignChapters shared];
    check(!H.mayShow(), @"no page while TikTok is not in front");
    H.mayShow = ^BOOL { return S.feedInFront && !S.cover && ![SovereignCalm shared].isLast; };       // here no app is ever in front
    words();
    order();
    often();
    pages();
    looks();
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
