// My people: who, what is new, and a list that ends. TikTok's page is a stand-in with the
// names and shapes read in the binary; nothing goes out.
//   tests/run.sh people
#import "glass.h"
#import "../src/SovereignPeople.h"
#import "../src/SovereignPosts.h"
#import "../src/SovereignReel.h"
#import "../src/SovereignAdvance.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID, *secUserID, *customID, *nickname;)
MODEL(AWEVideoModel, @property NSNumber *duration;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property NSNumber *createTime; @property AWEUserModel *author; @property AWEVideoModel *video;
      @property NSInteger awemeType; @property id cellRoom, photoAlbum, status; @property BOOL isAds, isPinnedByArtist;)

// TikTok's list, its page and its settings.
MODEL(AWEListDataController, @property NSMutableArray *dataSource; @property BOOL loadmoreHasMore, refreshHasMore, refreshHasPrevious, loadPreviousHasPrevious;)
@interface NSObject (Asked) - (void)refreshWithCompletion:(id)b; - (void)loadMoreWithCompletion:(id)b; @end
MODEL(TTKFeedContext, @property NSString *referString;)
MODEL(TTKFeedContainerConfigration, @property TTKFeedContext *context;)
@interface TTKFeedContainerConfigrationGenerator : NSObject @end
@implementation TTKFeedContainerConfigrationGenerator
+ (id)detailFeedConfigration { TTKFeedContainerConfigration *c = [TTKFeedContainerConfigration new]; c.context = [TTKFeedContext new]; return c; }
@end
@interface AWENewAwemeDetailTableViewController : UIViewController
@property AWEListDataController *dataController;
@property TTKFeedContainerConfigration *configuration;
@property NSString *enterFrom, *titleInAllFeeds;
@property UITableView *tableView;
@property int moved, paused;
@end
@implementation AWENewAwemeDetailTableViewController
- (instancetype)initWithDataController:(id)d initialIndex:(NSInteger)i referString:(NSString *)r enterFrom:(NSString *)e logExtraDict:(NSDictionary *)x disableInteraction:(BOOL)o configuration:(id)c {
    if ((self = [super init])) { self.dataController = d; self.enterFrom = e; self.configuration = c; }
    return self;
}
- (void)loadView { self.view = [[Glass alloc] initWithFrame:CGRectMake(0, 0, 390, 844)]; }
- (void)viewDidLoad { [super viewDidLoad]; self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds]; [self.view addSubview:self.tableView]; }
- (void)scrollToNextVideo { self.moved++; }
- (void)pause { self.paused++; }
- (void)play {}
@end
@interface VideoPage : UIViewController @property AWEAwemeModel *model; @end
@implementation VideoPage @end
static UIViewController *top;
@interface BTDResponder : NSObject @end
@implementation BTDResponder
+ (UIViewController *)topViewController { return top; }
@end
@interface Pull : UIPanGestureRecognizer @property CGFloat y; @end
@implementation Pull
- (UIGestureRecognizerState)state { return UIGestureRecognizerStateEnded; }
- (CGPoint)translationInView:(UIView *)v { return CGPointMake(0, self.y); }
@end
@interface SovereignReel (Test) - (void)pulled:(id)pan; @end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static BOOL wait_(BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!done() && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    return done();
}
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

static const double kNow = 1798000000;
static AWEAwemeModel *post(NSString *item, NSString *uid, double days, double seconds) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = item; m.descriptionString = @"hi"; m.createTime = @(kNow + days * 86400);
    m.author = [AWEUserModel new]; m.author.userID = uid; m.author.secUserID = [@"sec" stringByAppendingString:uid];
    m.author.customID = [@"h" stringByAppendingString:uid]; m.author.nickname = [@"Name " stringByAppendingString:uid];
    m.video = [AWEVideoModel new]; m.video.duration = @(seconds * 1000);
    return m;
}
static NSArray *ids(NSArray *posts) { return [posts valueForKey:@"itemID"]; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignJournal install]; [SovereignPeople install];
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:@"people.json"];
    [NSFileManager.defaultManager removeItemAtPath:file error:nil];
    SovereignPeople *all = SovereignPeople.shared;
    __block double now = kNow;
    all.clock = ^{ return [NSDate dateWithTimeIntervalSince1970:now]; };

    // --- who ---
    BOOL (^inMenu)(void) = ^{ return [[[SovereignHub actions] valueForKey:@"title"] containsObject:@"My people"]; };
    check(!inMenu(), @"not in the menu while nobody was chosen");
    check([all add:[SovPerson personFrom:post(@"1", @"7", 0, 10)]] && all.people.count == 1 && [all.people[0].title isEqual:@"Name 7"], @"somebody is added from a video");
    check(![all add:[SovPerson personFrom:post(@"2", @"7", 0, 10)]], @"only once");
    check(![SovPerson personFrom:@{@"itemID": @"5"}], @"nobody from a video that does not say whose it is");
    check(inMenu(), @"now it is in the menu");
    [all add:[SovPerson personFrom:post(@"3", @"3", 0, 10)]];
    check([[all.people valueForKey:@"uid"] isEqual:(@[@"3", @"7"])], @"by name");
    NSInteger extra = 0;
    for (int i = 100; i < 140; i++) extra += [all add:[SovPerson personFrom:post(@"9", @(i).stringValue, 0, 1)]];
    check(extra == SovPeopleMost - 2 && (NSInteger)all.people.count == SovPeopleMost, @"twenty at most");
    for (SovPerson *p in all.people) if (p.uid.integerValue >= 100) [all remove:p];
    check(all.people.count == 2, @"and they can be removed");

    SovereignPeople *kept = [[SovereignPeople alloc] initWithFile:file];
    kept.clock = all.clock;
    [kept add:[SovPerson personFrom:post(@"1", @"7", 0, 10)]];
    wait_(^{ return [NSFileManager.defaultManager fileExistsAtPath:file]; });
    SovereignPeople *again = [[SovereignPeople alloc] initWithFile:file];
    check(again.people.count == 1 && [again.people[0].secUid isEqual:@"sec7"] && again.people[0].until == kNow - 7 * 86400, @"kept in a file, starting a week back");
    [@"nonsense" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    check([[SovereignPeople alloc] initWithFile:file].people.count == 0, @"a broken file is an empty list");

    // --- what is new ---
    SovereignPosts *P = SovereignPosts.shared;
    P.pause = 0;
    __block double tick = 0;
    P.clock = ^{ return tick; };
    __block NSDictionary *profiles = nil;
    __block NSInteger asked = 0;
    P.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) {
        asked++;
        id a = profiles[uid];
        answer([a isKindOfClass:[NSArray class]] ? a : @[], @1, [a isKindOfClass:[NSString class]] ? a : nil);
    };
    void (^look)(void) = ^{
        tick += 3000;
        __block BOOL done = NO;
        [all look:nil then:^{ done = YES; }];
        wait_(^{ return done; });
    };
    AWEAwemeModel *pinned = post(@"30", @"3", -200, 9), *old = post(@"31", @"3", -30, 9);
    pinned.isPinnedByArtist = YES;
    AWEAwemeModel *a = post(@"32", @"3", -1, 20), *b = post(@"72", @"7", -2, 30), *c = post(@"73", @"7", -0.5, 40), *seen = post(@"74", @"7", -0.2, 50);
    // One of them came up in For You already.
    [SovereignJournal.shared shown:seen elsewhere:NO];
    [SovereignJournal.shared ended:seen];
    [SovereignJournal.shared checkpoint];
    profiles = @{@"3": @[pinned, a, old], @"7": @[seen, c, b]};
    look();
    check(asked == 2, @"one question for each person");
    check([ids(all.videos) isEqual:(@[@"72", @"32", @"73"])], [NSString stringWithFormat:@"only new ones, oldest first, without the pinned, the old and the one seen in For You: %@", [ids(all.videos) componentsJoinedByString:@" "]]);
    check(all.seconds == 90, @"and how long they are");
    check(!all.people[0].more, @"a page that reaches back far enough is all there is");
    profiles = @{@"3": @[a], @"7": @[]};
    look();
    check(all.people[0].more, @"a page that does not is marked");
    profiles = @{@"3": @"No connection to TikTok.", @"7": @[c]};
    asked = 0;
    look();
    check(asked == 1 && [all.people[1].problem isEqual:@"No connection to TikTok."] && !all.videos.count, @"without a connection it stops asking");

    // --- playing them ---
    profiles = @{@"3": @[a], @"7": @[c, b]};
    look();
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[UIViewController new]];
    top = nav.viewControllers[0];
    check([all play:top], @"it plays");
    AWENewAwemeDetailTableViewController *page = (id)nav.topViewController;
    check([page isKindOfClass:[AWENewAwemeDetailTableViewController class]], @"on TikTok's own page");
    check([ids(page.dataController.dataSource) isEqual:(@[@"72", @"32", @"73"])] && !page.dataController.loadmoreHasMore && !page.dataController.refreshHasMore, @"with these three and nothing to load after them");
    check([page.configuration.context.referString isEqual:@"others_homepage"] && [page.titleInAllFeeds isEqual:@"My people"], @"told where they come from");
    __block NSArray *answer = nil;
    [(id)page.dataController refreshWithCompletion:^(NSArray *list, NSError *e) { answer = list; }];
    check([ids(answer) isEqual:(@[@"72", @"32", @"73"])], @"asked to load, the list has them already");
    [(id)page.dataController loadMoreWithCompletion:^(NSArray *list, NSError *e) { answer = list; }];
    check(answer && !answer.count, @"asked for more, it has none");
    [page loadViewIfNeeded];
    VideoPage *cell = [VideoPage new];
    [page addChildViewController:cell];
    SovereignReel *reel = [SovereignReel reelOn:cell];
    check(reel && reel.at == -1, @"the list knows its page");
    SovereignAdvance.shared.free = ^BOOL(UIViewController *p) { return YES; };
    cell.model = b; [SovereignReel shown:cell];
    check(reel.at == 0 && all.people[1].until == b.createTime.doubleValue && [ids(all.videos) isEqual:(@[@"32", @"73"])], @"a video that came up is not new any more");
    [SovereignReel commentsShowing:YES];
    [SovereignReel looped:cell]; settle(0.05);
    check(page.moved == 0, @"nothing moves while the comments are open");
    [SovereignReel commentsShowing:NO];
    [SovereignReel looped:cell]; settle(0.05);
    check(page.moved == 1 && !reel.over, @"when it has played, the next one follows");
    cell.model = a; [SovereignReel shown:cell];
    cell.model = c; [SovereignReel shown:cell];
    check(!all.videos.count, @"at the last one nothing is left");
    Pull *pan = [Pull new];
    pan.y = -20; [reel pulled:pan];
    check(!reel.over, @"a small pull is nothing");
    pan.y = -120; [reel pulled:pan];
    check(reel.over, @"a pull at the last one: the end");
    SovReelEnd *(^end)(void) = ^SovReelEnd * { for (UIView *v in page.view.subviews) if ([v isKindOfClass:[SovReelEnd class]]) return (id)v; return nil; };
    check(end() && page.paused > 0, @"the end screen is up, and it is quiet");
    end().onBack(); settle(0.4);
    check(!reel.over && !end(), @"back to the last video");
    int moved = page.moved;
    [SovereignReel looped:cell]; settle(0.05);
    check(reel.over && page.moved == moved, @"after the last one has played: the end, and no next video");
    end().onDone(); settle(0.6);
    check(nav.viewControllers.count == 1, @"done goes back to where you were");
    check(![all play:top], @"with nothing new there is nothing to play");

    // Left half way: the rest is still there next time.
    profiles = @{@"3": @[post(@"35", @"3", 0.5, 5)], @"7": @[post(@"76", @"7", 0.7, 5), post(@"75", @"7", 0.4, 5)]};
    look();
    [all watched:all.videos[0]];
    look();
    check([ids(all.videos) isEqual:(@[@"35", @"76"])], @"what you did not get to is kept for next time");
    now = kNow + 86400;
    [all watchedAll];
    look();
    check(!all.videos.count, @"or you start again from now");

    check(![SovereignReel pageFor:@[] title:nil enterFrom:@"x"], @"no page for an empty list");
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed ? 1 : 0;
} }
