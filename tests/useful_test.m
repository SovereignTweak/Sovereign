// Useful comments first, against stand-ins with TikTok's real names (48.3.0): the comment
// model, TTKCommentListDataController with its dataList, the table's delegate and the header.
//   tests/run.sh useful
#import "../src/SovereignManager.h"
#import "../src/SovereignUseful.h"
#import <QuartzCore/QuartzCore.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID; @property NSInteger followStatus;)
MODEL(AWEAwemeTextExtraModel, @property NSNumber *start, *end; @property NSString *userID, *hashtagName;)
MODEL(AWEAwemeModel, @property AWEUserModel *author; @property NSNumber *createTime;)
@interface AWECommentModel : NSObject
@property NSString *commentID, *content;
@property AWEUserModel *author;
@property NSArray *textExtras, *imageList, *replyComments;
@property NSNumber *createTime, *diggCount, *subCommentCount;
@property BOOL isPin, likedByCreator, hasSticker, isCaption, isVideoTitle, isPoll, isAdComment, isFakeComment, isSubComment, ttk_isFoldEntry, ttk_isFromFoldRegion, commentFolded;
@property id stickerData, audioModel, replyVideoModel, gift, originAdInfo;
@end
@implementation AWECommentModel
// TikTok's compares every field, so nothing may lean on it.
- (BOOL)isEqual:(id)o { fprintf(stderr, "a comment was compared with isEqual:\n"); abort(); }
- (NSUInteger)hash { return 1; }
@end
@interface TTKCommentListDataController : NSObject
@property NSMutableArray *dataList;
@property AWEAwemeModel *awemeModel;
@property NSInteger sortStrategy;
@property id insertedIDs, lastRequestInsertIDs, exposedComment;
@end
@implementation TTKCommentListDataController @end
MODEL(AWECommentListManager, @property TTKCommentListDataController *dataController;)
MODEL(DYAUserService, + (NSString *)userID;)
@implementation DYAUserService (Me) + (NSString *)userID { return @"900"; } @end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void is(id got, id want, NSString *what) {
    BOOL ok = got == want || [got isEqual:want];
    check(ok, ok ? what : [NSString stringWithFormat:@"%@: got %@, wanted %@", what, got, want]);
}
static void set(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; }
static void choose(BOOL useful, BOOL fold, BOOL theirs) { set(@"sov_usefulComments", useful); set(@"sov_foldComments", fold); set(@"sov_commentsTheirs", theirs); }
// There is no application here to pass a tap on.
static void tap(UIControl *c) {
    for (id t in c.allTargets) for (NSString *a in [c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside]) ((void (*)(id, SEL, id))[t methodForSelector:NSSelectorFromString(a)])(t, NSSelectorFromString(a), c);
}
static void settle(void) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]]; }

#pragma mark - A list like TikTok's

static const double kPosted = 1798300000;
static AWEUserModel *user(NSString *uid) { AWEUserModel *u = [AWEUserModel new]; u.userID = uid; return u; }
static AWECommentModel *say(NSString *text) {
    static long long n = 7400000000000000000;
    AWECommentModel *c = [AWECommentModel new];
    c.commentID = @(++n).stringValue;
    c.content = text;
    c.author = user(@"1000");
    c.createTime = @(kPosted + 600);
    c.diggCount = c.subCommentCount = @0;
    return c;
}
static AWECommentModel *answered(NSString *text, NSInteger n) { AWECommentModel *c = say(text); c.subCommentCount = @(n); return c; }
static AWECommentModel *with(AWECommentModel *c, NSString *key, id v) { [c setValue:v forKey:key]; return c; }
static AWECommentModel *naming(NSString *text, NSArray<NSArray *> *people) {   // @[@"@Tim Lee", @"55"]
    AWECommentModel *c = say(text);
    NSMutableArray *x = [NSMutableArray array];
    for (NSArray *p in people) {
        NSRange r = [text rangeOfString:p[0]];
        AWEAwemeTextExtraModel *e = [AWEAwemeTextExtraModel new];
        e.start = @(r.location); e.end = @(NSMaxRange(r)); e.userID = p[1];
        [x addObject:e];
    }
    c.textExtras = x;
    return c;
}

// The table's delegate, doing what the hooks do.
@interface TTKCommentListControllerComponent : NSObject <UITableViewDelegate, UITableViewDataSource>
@property AWECommentListManager *listManager;
@property UITableView *tableView;
@end
@implementation TTKCommentListControllerComponent
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.listManager.dataController.dataList.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return 1; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p { return [SovereignUseful height:79 at:p of:self]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:p];
    c.textLabel.text = [self.listManager.dataController.dataList[p.section] content];
    return c;
}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p { [SovereignUseful shows:c at:p of:self]; }
@end

@interface AWECommentListHeaderView : UIView
@property UILabel *countLabel;
@property BOOL isMultiTabMode;
@property NSInteger sortStrategyType;
@end
@implementation AWECommentListHeaderView
- (void)layoutSubviews { [super layoutSubviews]; [SovereignUseful laidOut:self]; }
@end

@interface Panel : UIViewController
@property AWECommentListHeaderView *header;
@property TTKCommentListControllerComponent *list;
@end
@implementation Panel
+ (Panel *)withData:(TTKCommentListDataController *)data {
    Panel *p = [Panel new];
    p.view.frame = CGRectMake(0, 0, 440, 700);
    p.header = [[AWECommentListHeaderView alloc] initWithFrame:CGRectMake(0, 0, 440, 77)];
    p.header.countLabel = [[UILabel alloc] initWithFrame:CGRectMake(179, 48, 82, 17)];
    p.header.countLabel.text = @"17 comments";
    [p.header addSubview:p.header.countLabel];
    p.list = [TTKCommentListControllerComponent new];
    p.list.listManager = [AWECommentListManager new];
    p.list.listManager.dataController = data;
    UITableView *t = p.list.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 77, 440, 600)];
    [t registerClass:[UITableViewCell class] forCellReuseIdentifier:@"c"];
    t.estimatedRowHeight = t.estimatedSectionHeaderHeight = t.estimatedSectionFooterHeight = t.sectionHeaderHeight = t.sectionFooterHeight = 0;
    t.dataSource = p.list; t.delegate = p.list;
    [p.view addSubview:p.header]; [p.view addSubview:t];
    [p show];
    return p;
}
- (void)show { [self.list.tableView reloadData]; [self.list.tableView layoutIfNeeded]; [self.header layoutIfNeeded]; settle(); [self.list.tableView layoutIfNeeded]; }
- (UIButton *)button { for (UIView *v in self.header.subviews) if ([v isKindOfClass:[UIButton class]] && !v.hidden) return (UIButton *)v; return nil; }
- (UIControl *)lineIn:(NSInteger)s {
    UITableViewCell *c = [self.list.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:s]];
    for (UIView *v in c.subviews) if ([v isKindOfClass:NSClassFromString(@"SovCommentLine")]) return (UIControl *)v;
    return nil;
}
- (NSArray *)heights {
    NSMutableArray *a = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.list.listManager.dataController.dataList.count; i++) [a addObject:@([SovereignUseful height:79 at:[NSIndexPath indexPathForRow:0 inSection:i] of:self.list])];
    return a;
}
@end

static TTKCommentListDataController *list(void) {
    TTKCommentListDataController *d = [TTKCommentListDataController new];
    d.awemeModel = [AWEAwemeModel new];
    d.awemeModel.author = user(@"500");
    d.awemeModel.createTime = @(kPosted);
    return d;
}
// The first page, and the next: as in the hooks.
static NSString *texts(NSArray *a) { return [[a valueForKey:@"content"] componentsJoinedByString:@"|"]; }
static void first(TTKCommentListDataController *d, NSArray *page) { d.dataList = [SovereignUseful firstPage:[page mutableCopy] of:d]; }
static void more(TTKCommentListDataController *d, NSArray *page) {
    [SovereignUseful loadsMore:d hidden:NO];
    __block NSArray *in;
    dispatch_sync(dispatch_get_global_queue(0, 0), ^{ in = [SovereignUseful nextPage:page of:d]; });   // TikTok does this on its own queue
    [d.dataList addObjectsFromArray:in];
}

#pragma mark -

static void words(void) {
    NSString *(^w)(NSString *) = ^(NSString *s) { return sovCommentWords(s, nil); };
    is(w(@"I'm  SOOOO done 😭😭"), @"im so done", @"small letters, no emoji, no stretching");
    is(w(@"so done!!!"), @"so done", @"no marks");
    is(w(@"100 vs 1000"), @"100 vs 1000", @"numbers are left alone");
    is(w(@"Crème brûlée"), @"creme brule", @"no accents");
    is(w(@"❤️‍🔥👍🏽1️⃣"), @"1", @"nothing is left of an emoji with its dress");
    is(w(@"[laughwithtears][cry]"), @"", @"TikTok's own emoji are not words");
    is(w(@"@tim.lee_2 look"), @"lok", @"names are not words");
    AWECommentModel *c = naming(@"@Tim Lee 🎸 @Ana look", @[@[@"@Tim Lee 🎸", @"55"], @[@"@Ana", @"56"]]);
    is(sovCommentWords(c.content, c.textExtras), @"lok", @"a name with a space in it, if TikTok says where it ends");
    c.textExtras = @[@"junk", [NSNull null], ({ AWEAwemeTextExtraModel *e = [AWEAwemeTextExtraModel new]; e.start = @2; e.end = @900; e.userID = @"1"; e; })];
    is(sovCommentWords(c.content, c.textExtras), @"le lok", @"extras that make no sense change nothing");
    is(w(@"कौन सा गाना है"), @"कौन सा गाना है", @"Hindi keeps its vowels");
    is(w(@"哈哈哈哈"), @"哈", @"Chinese laughter");
    is(w(nil), @"", @"no text");
    is(sovCommentWords((id)@5, (id)@6), @"", @"something else than text");
}

static void kinds(void) {
    SovCommentKind (^k)(NSString *) = ^(NSString *s) { return sovCommentKind(say(s), sovCommentWords(s, nil), kPosted); };
    for (NSString *s in @[@"first", @"FIRST!!!", @"First 🥇", @"1st", @"im first lol", @"omg finally first", @"I’m so early", @"never been this early", @"Primero", @"primeira!", @"première 😎",
                          @"Erster", @"первый", @"أول تعليق", @"पहला कमेंट", @"第一", @"첫 댓글", @"ilk yorum", @"İLK", @"đầu tiên", @"1コメ", @"firsttttt"])
        check(k(s) == SovCommentFirst, [@"says first: " stringByAppendingString:s]);
    for (NSString *s in @[@"first time I agree with him", @"the first one is better", @"he died too early", @"first of all, no", @"W", @"real", @"10/10", @"nobody:", @"3 minutes in and I'm crying"])
        check(k(s) == SovCommentSays, [@"says something: " stringByAppendingString:s]);
    AWECommentModel *late = with(say(@"First"), @"createTime", @(kPosted + 7200));
    check(sovCommentKind(late, @"first", kPosted) == SovCommentSays, @"\"first\" two hours later is an answer, not a claim");
    check(sovCommentKind(late, @"first", 0) == SovCommentFirst, @"without the time of the video it is taken as a claim");
    for (NSString *s in @[@"😂😂😂", @"[laughwithtears]", @"...", @"❤️", @"???", @"[sticker]"]) check(k(s) == SovCommentEmoji, [@"only emoji: " stringByAppendingString:s]);
    for (NSString *s in @[@"@tim", @"@tim @ana 😂", @"＠tim"]) check(k(s) == SovCommentNames, [@"only names: " stringByAppendingString:s]);
    AWECommentModel *none = say(nil);
    check(sovCommentKind(none, @"", 0) == SovCommentSays, @"an empty one of an unknown kind is left alone");
    none.stickerData = @{};
    check(sovCommentKind(none, @"", 0) == SovCommentEmoji, @"a sticker without words");
    none.imageList = @[@1];
    check(sovCommentKind(none, @"", 0) == SovCommentPicture, @"only a picture");
    check(sovCommentKind(with(say(@"@tim"), @"imageList", @[@1]), @"", 0) == SovCommentPicture, @"a picture and a name is still only a picture");
    check(sovCommentKind(with(say(@"mine looks like this"), @"imageList", @[@1]), @"mine looks like this", 0) == SovCommentSays, @"a picture with words says something");
    check(sovCommentKind(with(say(@"@tim"), @"audioModel", @1), @"", 0) == SovCommentSays, @"a voice is something");

    BOOL (^asks)(NSString *) = ^(NSString *s) { return sovCommentAsks(s, sovCommentWords(s, nil)); };
    for (NSString *s in @[@"where is this?", @"これはどこ？", @"أين هذا؟", @"song name pls", @"does anyone know the brand", @"alguien sabe la cancion", @"alguém sabe o nome", @"weiß jemand wo das ist", @"кто знает что это", @"노래 제목 알려줘"])
        check(asks(s), [@"asks: " stringByAppendingString:s]);
    for (NSString *s in @[@"what a goal", @"???", @"see example.com/a?b=c", @"no idea"]) check(!asks(s), [@"does not ask: " stringByAppendingString:s]);
    for (NSString *s in @[@"it's on https://x.y/z", @"www.nps.gov", @"en.wikipedia.org/wiki/Tea", @"try libgen.org.", @"github.com/a/b here", @"youtu.be/abc"]) check(sovCommentLinks(s), [@"has a link: " stringByAppendingString:s]);
    for (NSString *s in @[@"ok.it was fine", @"wow.in my opinion", @"@some.guy.com", @"me@mail.com", @"3.5 stars", @"no...way", @"etc.he/she", @"the.end"]) check(!sovCommentLinks(s), [@"has no link: " stringByAppendingString:s]);
}

static void order(void) {
    choose(YES, NO, NO);
    TTKCommentListDataController *d = list();
    AWECommentModel *pin = with(say(@"pinned"), @"isPin", @YES), *creator = with(say(@"by the creator"), @"author", user(@"500")),
        *replied = answered(@"creator answered", 3), *heart = with(say(@"creator liked"), @"likedByCreator", @YES),
        *question = answered(@"which mic?", 2), *link = say(@"it's at shure.com/mv7"), *talk = answered(@"talked about", 9);
    replied.replyComments = @[with(say(@"thanks"), @"author", user(@"500"))];
    NSArray *page = @[pin, say(@"plain one"), say(@"first"), talk, say(@"😂"), link, naming(@"@Tim Lee", @[@[@"@Tim Lee", @"55"]]), question, say(@"plain two"), heart, answered(@"🔥", 4), replied, say(@"which one?"), creator];
    first(d, page);
    is(texts(d.dataList), @"pinned|creator answered|by the creator|creator liked|it's at shure.com/mv7|which mic?|talked about|plain one|plain two|which one?|🔥|first|😂|@Tim Lee",
       @"pinned, creator, liked, helpful, answered, the rest, empty");
    check(d.dataList.count == page.count && [d.dataList isKindOfClass:[NSMutableArray class]], @"nothing is lost, and TikTok can still add to its list");

    NSArray *before = [d.dataList copy];
    more(d, @[say(@"later plain"), say(@"first!!"), with(say(@"later liked"), @"likedByCreator", @YES)]);
    is(texts([d.dataList subarrayWithRange:NSMakeRange(0, before.count)]), texts(before), @"the next page moves nothing that was there");
    is(texts([d.dataList subarrayWithRange:NSMakeRange(before.count, 3)]), @"later liked|later plain|first!!", @"and is in order itself");

    choose(YES, NO, YES);
    TTKCommentListDataController *e = list();
    first(e, page);
    is(texts(e.dataList), texts(page), @"with TikTok's order chosen a page comes as TikTok sent it");

    choose(YES, NO, NO);
    TTKCommentListDataController *newest = list();
    newest.sortStrategy = 1;
    first(newest, page);
    is(texts(newest.dataList), texts(page), @"newest, media and creator stay as they are");
    more(newest, @[say(@"😂"), say(@"words")]);
    is(texts([newest.dataList subarrayWithRange:NSMakeRange(page.count, 2)]), @"😂|words", @"their next pages too");

    choose(NO, YES, NO);
    TTKCommentListDataController *f = list();
    first(f, page);
    is(texts(f.dataList), @"pinned|plain one|talked about|it's at shure.com/mv7|which mic?|plain two|creator liked|🔥|creator answered|which one?|by the creator|first|😂|@Tim Lee", @"folding alone only moves what it folds");
}

static void stays(void) {
    choose(YES, NO, NO);
    TTKCommentListDataController *d = list();
    AWECommentModel *caption = with(say(@"caption"), @"isCaption", @YES), *poll = with(say(@"poll"), @"isPoll", @YES), *mine = with(say(@"😂 mine"), @"author", user(@"900")),
        *ad = with(say(@"ad"), @"originAdInfo", @{}), *tip = with(say(@"tip"), @"commentID", @"tips"), *notice = say(@"❤️ from a notice"), *hidden = with(answered(@"TikTok folded this", 8), @"ttk_isFromFoldRegion", @YES);
    notice.content = @"❤️";
    d.insertedIDs = @[notice.commentID];
    NSArray *page = @[notice, caption, say(@"plain"), poll, answered(@"up", 2), mine, ad, tip, answered(@"up too", 2), hidden];
    first(d, page);
    is(texts(d.dataList), @"❤️|caption|up|poll|up too|😂 mine|ad|tip|plain|TikTok folded this", @"what TikTok placed for a reason keeps its place, the others move around it");
    d.insertedIDs = nil;
    d.lastRequestInsertIDs = [@"1," stringByAppendingString:notice.commentID];
    first(d, page);
    is(texts(d.dataList), @"❤️|caption|up|poll|up too|😂 mine|ad|tip|plain|TikTok folded this", @"the same with the numbers in one text");

    // Names you, or from someone you follow.
    TTKCommentListDataController *e = list();
    AWECommentModel *friend = say(@"😂");
    friend.author.followStatus = 2;
    first(e, @[friend, naming(@"@Me @Tim Lee", @[@[@"@Me", @"900"], @[@"@Tim Lee", @"55"]]), with(say(@"😍"), @"likedByCreator", @YES), say(@"🙃"), say(@"words")]);
    is(texts(e.dataList), @"😂|@Me @Tim Lee|😍|words|🙃", @"a friend, your own name and a heart from the creator are left alone");

    // Deleting asks the same method, with the comment and its replies.
    TTKCommentListDataController *g = list();
    first(g, @[say(@"a"), say(@"b"), say(@"c")]);
    [SovereignUseful loadsMore:g hidden:NO];
    NSArray *gone = @[g.dataList[1], with(say(@"😂"), @"isSubComment", @YES), with(say(@"reply"), @"isSubComment", @YES)];
    is(texts([SovereignUseful nextPage:gone of:g]), @"b|😂|reply", @"a comment that is deleted with its replies is not a page");
    [SovereignUseful loadsMore:g hidden:YES];
    is(texts([SovereignUseful nextPage:@[say(@"😂"), say(@"x")] of:g]), @"😂|x", @"nor are the ones TikTok hid itself");
    is([SovereignUseful nextPage:nil of:g], nil, @"no page at all");
    is([SovereignUseful firstPage:nil of:g], nil, @"no first page");
}

static void copies(void) {
    choose(YES, NO, NO);
    TTKCommentListDataController *d = list();
    AWECommentModel *best = with(say(@"Bro thought he was him 💀"), @"diggCount", @900);
    first(d, @[say(@"bro thought he was him"), say(@"nice"), best, say(@"BRO thought he was HIMMM!!"), say(@"bro thought he was right")]);
    is(texts(d.dataList), @"nice|Bro thought he was him 💀|bro thought he was right|bro thought he was him|BRO thought he was HIMMM!!", @"of one joke the most liked stays");
    more(d, @[with(say(@"bro thought he was him 😂"), @"diggCount", @5000), say(@"new"), answered(@"bro thought he was him.", 3)]);
    is(texts([d.dataList subarrayWithRange:NSMakeRange(5, 3)]), @"bro thought he was him.|new|bro thought he was him 😂", @"on the next page it is a copy too, unless people answered it");
    first(d, @[say(@"bro thought he was him"), say(@"nice")]);
    is(texts(d.dataList), @"bro thought he was him|nice", @"a fresh list has seen nothing");
    TTKCommentListDataController *e = list();
    first(e, @[say(@"same"), with(say(@"same!"), @"likedByCreator", @YES), say(@"other")]);
    is(texts(e.dataList), @"same!|other|same", @"the one the creator liked stays");
}

static AWECommentModel *picture(void) { return with(say(nil), @"imageList", @[@1]); }
static void pictures(void) {
    choose(YES, YES, NO);
    AWECommentModel *plain = picture(), *plain2 = picture(), *many = with(picture(), @"diggCount", @50), *few = with(picture(), @"diggCount", @49),
                    *creators = picture(), *hearted = with(picture(), @"likedByCreator", @YES), *words = with(say(@"mine turned out like this"), @"imageList", @[@1]);
    TTKCommentListDataController *d = list();
    creators.author = [AWEUserModel new]; creators.author.userID = d.awemeModel.author.userID;
    first(d, @[plain, many, plain2, hearted, words, few, creators, say(@"one")]);
    NSArray *folded = @[plain, plain2, few];
    BOOL right = YES;
    for (NSUInteger i = 0; i < d.dataList.count; i++) right &= [SovCommentOrder foldedAt:i in:d.dataList line:NULL] == ([folded indexOfObjectIdenticalTo:d.dataList[i]] != NSNotFound);
    check(right && d.dataList.count == 8, @"pictures without words are folded, not the creator's, one they liked, one many liked, or one with words");
    NSString *spoken;
    is([SovCommentOrder lineAt:5 in:d.dataList spoken:&spoken], @"3 folded: 3 pictures", @"and the line says so");
    is(spoken, @"3 comments folded: 3 only a picture", @"in words for VoiceOver");
    choose(YES, NO, NO);
    check(![SovCommentOrder foldedAt:5 in:d.dataList line:NULL], @"not with the switch off");
}

static void folds(void) {
    choose(YES, YES, NO);
    TTKCommentListDataController *d = list();
    first(d, @[say(@"😂"), say(@"one"), say(@"first"), say(@"two"), say(@"🔥🔥"), say(@"one!"), naming(@"@Tim Lee", @[@[@"@Tim Lee", @"55"]]), answered(@"❤️", 1)]);
    Panel *p = [Panel withData:d];
    is(texts(d.dataList), @"one|two|❤️|😂|first|🔥🔥|one!|@Tim Lee", @"empty ones at the end of the page");
    is([p heights], (@[@79, @79, @79, @44, @0, @0, @0, @0]), @"one line, the rest without height");
    NSString *spoken;
    is([SovCommentOrder lineAt:3 in:d.dataList spoken:&spoken], @"5 folded: 2 emoji, 1 “first”, 1 tag, 1 copy", @"what is under it");
    is(spoken, @"5 comments folded: 2 only emoji or stickers, 1 only say first, 1 only name someone, 1 the same words as another", @"in words for VoiceOver");
    UIControl *line = [p lineIn:3];
    UITableViewCell *cell = [p.list.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:3]];
    check(line && cell.contentView.hidden && cell.clipsToBounds && cell.accessibilityElements.firstObject == line, @"the line covers the first of them");
    check(![p lineIn:0] && ![p.list.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]].contentView.hidden, @"and no other");
    check(CGRectGetHeight([p.list.tableView rectForSection:4]) == 0, @"UIKit takes a row without height");

    more(d, @[say(@"three"), say(@"💀"), say(@"two"), say(@"four")]);
    [p show];
    is(texts([d.dataList subarrayWithRange:NSMakeRange(8, 4)]), @"three|four|💀|two", @"the second page folds its own");
    is([p heights], (@[@79, @79, @79, @44, @0, @0, @0, @0, @79, @79, @44, @0]), @"under a line of its own");

    CGFloat y = [p.list.tableView rectForSection:3].origin.y;
    tap(line);
    settle();
    is([p heights], (@[@79, @79, @79, @79, @79, @79, @79, @79, @79, @79, @44, @0]), @"a tap opens the one, not the other");
    check([p.list.tableView rectForSection:3].origin.y == y && p.list.tableView.contentOffset.y == 0, @"nothing above it moves");
    cell = [p.list.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:3]];
    check(![p lineIn:3] && !cell.contentView.hidden && !cell.clipsToBounds && !cell.accessibilityElementsHidden && [cell.textLabel.text isEqual:@"😂"], @"and the comment itself is back in its cell");

    [d.dataList removeObjectAtIndex:10];     // the one with the line is deleted
    [p show];
    is([p heights].lastObject, @44, @"the line moves to the next one, so none is lost");
    is([SovCommentOrder lineAt:10 in:d.dataList spoken:NULL], @"1 folded: 1 copy", @"and counts again");

    // Scrolled far, TikTok's cells are used again.
    for (int i = 0; i < 6; i++) { NSMutableArray *a = [NSMutableArray array]; for (int k = 0; k < 12; k++) [a addObject:say([NSString stringWithFormat:@"words %d %d", i, k])]; [a addObject:say(@"🙃")]; [a addObject:say(@"🙃🙃")]; more(d, a); }
    [p show];
    BOOL clean = YES;
    for (CGFloat at = 0; at < p.list.tableView.contentSize.height - 600; at += 300) {
        p.list.tableView.contentOffset = CGPointMake(0, at);
        [p.list.tableView layoutIfNeeded];
        for (UITableViewCell *c in p.list.tableView.visibleCells) {
            NSInteger s = [p.list.tableView indexPathForCell:c].section;
            BOOL has; BOOL folded = [SovCommentOrder foldedAt:s in:d.dataList line:&has];
            int lines = 0;
            for (UIView *v in c.subviews) lines += [v isKindOfClass:NSClassFromString(@"SovCommentLine")];
            clean &= c.contentView.hidden == folded && lines == has && c.clipsToBounds == folded;
        }
    }
    check(clean, @"no cell keeps a line that is not its own while scrolling");

    TTKCommentListDataController *all = list();
    first(all, @[say(@"😂"), say(@"🔥"), say(@"first")]);
    is([[Panel withData:all] heights], (@[@79, @79, @79]), @"a list of nothing else is not folded to a line");
    TTKCommentListDataController *lone = list();
    first(lone, @[say(@"😂"), say(@"a"), say(@"b")]);
    is(texts(lone.dataList), @"a|b|😂", @"a single one goes last");
    is([[Panel withData:lone] heights], (@[@79, @79, @79]), @"but gets no line");

    choose(YES, NO, NO);
    is([p heights].firstObject, @79, @"with folding off");
    check(![[p heights] containsObject:@0] && ![[p heights] containsObject:@44], @"nothing is folded");
}

static void choice(void) {
    choose(YES, YES, NO);
    TTKCommentListDataController *d = list();
    NSArray *one = @[say(@"😂"), say(@"a"), answered(@"b", 1), say(@"🔥"), say(@"c")], *two = @[say(@"first"), say(@"d"), say(@"💀"), answered(@"e", 2)];
    first(d, one); more(d, two);
    Panel *p = [Panel withData:d];
    NSString *useful = @"b|a|c|😂|🔥|e|d|first|💀";
    is(texts(d.dataList), useful, @"two pages in order");
    UIButton *b = p.button;
    is(b.accessibilityValue, @"On", @"the button says that it is on");
    check(b && CGRectGetMaxX(b.frame) < 179 && b.frame.size.width > 80 && fabs(CGRectGetMidY(b.frame) - 56.5) <= 1, [@"left of the title: " stringByAppendingString:NSStringFromCGRect(b.frame)]);
    check([b pointInside:CGPointMake(40, -8) withEvent:nil] && [b pointInside:CGPointMake(40, 34) withEvent:nil], @"44 points to touch");
    p.list.tableView.contentOffset = CGPointMake(0, 50);

    tap(b);
    settle();
    is(texts(d.dataList), texts([one arrayByAddingObjectsFromArray:two]), @"one tap brings back TikTok's order exactly");
    check(![[p heights] containsObject:@0], @"with nothing folded");
    is(p.button.accessibilityValue, @"Off", @"and says so");
    check(p.list.tableView.contentOffset.y == 0, @"from the top");
    more(d, @[say(@"🙃"), answered(@"f", 1)]);
    is(texts([d.dataList subarrayWithRange:NSMakeRange(9, 2)]), @"🙃|f", @"the next page comes as TikTok sent it");

    tap(p.button);
    settle();
    is(texts(d.dataList), [useful stringByAppendingString:@"|f|🙃"], @"another tap puts all three pages in order");
    is(p.button.accessibilityValue, @"On", @"and says so");

    // Another list that was loaded before the choice changed.
    TTKCommentListDataController *old = list();
    first(old, one = @[say(@"😂"), say(@"x"), answered(@"y", 1)]);
    set(@"sov_commentsTheirs", YES);
    Panel *q = [Panel withData:old];
    is(texts(old.dataList), @"😂|x|y", @"a list from before the choice catches up when it is shown");
    choose(NO, NO, NO);
    [p show];
    is(texts(d.dataList), @"😂|a|b|🔥|c|first|d|💀|e|🙃|f", @"both switches off: TikTok's order, also for a list that is open again");
    check(!p.button && !q.button, @"and no button");
    is(texts([SovereignUseful firstPage:one of:list()]), @"😂|x|y", @"(nothing to choose)");

    choose(YES, YES, NO);
    TTKCommentListDataController *same = list();
    first(same, @[answered(@"y", 1), say(@"x"), say(@"😂")]);
    check(![Panel withData:same].button, @"no button when TikTok's order is the same");
    p.header.sortStrategyType = 1; [p.header setNeedsLayout]; [p show];
    check(!p.button, @"no button while TikTok sorts by newest");
    p.header.sortStrategyType = 0; p.header.isMultiTabMode = YES; [p.header setNeedsLayout]; [p show];
    check(!p.button, @"nor where the title is a row of tabs");
    p.header.isMultiTabMode = NO; p.header.countLabel.hidden = YES; [p.header setNeedsLayout]; [p show];
    check(!p.button, @"nor while the title is hidden");
    p.header.countLabel.hidden = NO;
    UIImageView *theirs = [[UIImageView alloc] initWithFrame:CGRectMake(70, 45, 24, 24)];
    [p.header addSubview:theirs]; [p.header setNeedsLayout]; [p show];
    check(p.button && p.button.frame.size.width < 50, @"smaller when something of TikTok's is next to it");
    theirs.frame = CGRectMake(14, 45, 24, 24); [p.header setNeedsLayout]; [p show];
    check(!p.button, @"and gone when that is in its place");
    [theirs removeFromSuperview];

    CGRect header = CGRectMake(0, 0, 375, 77);
    check(CGRectIsNull([SovereignUseful frameFor:120 beside:CGRectMake(130, 48, 115, 17) in:header taken:@[]]), @"not over the title on a narrow phone");
    check(CGRectIsNull([SovereignUseful frameFor:120 beside:CGRectZero in:header taken:@[]]), @"not before the title is laid out");
}

static void quick(void) {
    choose(YES, YES, NO);
    TTKCommentListDataController *d = list();
    first(d, @[say(@"start")]);
    double worst = 0;
    for (int i = 0; i < 50; i++) {
        NSMutableArray *a = [NSMutableArray array];
        for (int k = 0; k < 20; k++) [a addObject:k % 4 ? say([NSString stringWithFormat:@"this is what an ordinary comment %d %d looks like, with some words in it", i, k]) : say(@"😂😂")];
        double t = CACurrentMediaTime();
        more(d, a);
        worst = MAX(worst, CACurrentMediaTime() - t);
    }
    Panel *p = [Panel withData:d];
    double t = CACurrentMediaTime();
    [p heights];
    printf("      a page of 20: %.2f ms at worst. 1,001 heights: %.2f ms\n", worst * 1000, (CACurrentMediaTime() - t) * 1000);
    check(worst < 0.05, @"a page takes no time to speak of");
}

int main(void) {
    @autoreleasepool {
        [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
        [SovereignUseful install];
        check([SovereignManager on:@"sov_usefulComments"] && [SovereignManager on:@"sov_foldComments"] && ![SovereignManager on:@"sov_commentsTheirs"], @"on to begin with");
        words(); kinds(); order(); stays(); copies(); folds(); pictures(); choice(); quick();
        printf("%s\n", failed ? "FAILED" : "all ok");
    }
    return failed != 0;
}
