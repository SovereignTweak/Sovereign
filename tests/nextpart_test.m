// Asking for a creator's posts, and finding the next part among them. TikTok is a block that
// answers from lists made here; nothing goes out.
//   tests/run.sh nextpart
#import "glass.h"
#import "../src/SovereignPosts.h"
#import "../src/SovereignNextPart.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID, *secUserID, *customID, *nickname;)
MODEL(AWEAwemeStatusModel, @property BOOL deleted;)
MODEL(TikTokPlayListInfoModel, @property NSString *playListId; @property NSNumber *index;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property NSNumber *createTime; @property AWEUserModel *author; @property TikTokPlayListInfoModel *playListInfo;
      @property NSInteger awemeType; @property id cellRoom, photoAlbum; @property BOOL isAds; @property AWEAwemeStatusModel *status;)

@interface SovereignNextPart (Test) - (void)tapped; @end
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static BOOL wait_(BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!done() && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    return done();
}
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

static const double kNow = 1798000000;
static AWEAwemeModel *post(NSString *item, NSString *caption, double days) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = item; m.descriptionString = caption; m.createTime = @(kNow + days * 86400);
    m.author = [AWEUserModel new]; m.author.userID = @"9"; m.author.customID = @"fence.guy";
    return m;
}

@interface VideoPage : UIViewController @property (nonatomic, strong) AWEAwemeModel *model; @end
@implementation VideoPage - (void)loadView { self.view = [[Glass alloc] initWithFrame:CGRectMake(0, 0, 390, 844)]; } @end
static SovPartPill *pillOn(UIViewController *vc) { for (UIView *v in vc.view.subviews) if ([v isKindOfClass:[SovPartPill class]]) return (SovPartPill *)v; return nil; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignNextPart install];
    SovereignPosts *P = SovereignPosts.shared;
    __block double now = 5000;
    P.clock = ^{ return now; };
    P.pause = 0.01;
    NSMutableArray<NSArray *> *asked = [NSMutableArray array];                // @[path, uid, params]
    NSMutableDictionary<NSString *, id> *answers = [NSMutableDictionary dictionary];     // path: posts, or a problem
    __block BOOL hold = NO;
    __block void (^held)(NSArray *, id, NSString *) = nil;
    __block NSInteger out = 0, most = 0;
    P.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) {
        [asked addObject:@[path, uid, params]];
        out++; most = MAX(most, out);
        if (hold) { held = answer; return; }
        id a = answers[path];
        dispatch_async(dispatch_get_global_queue(0, 0), ^{                    // TikTok may answer on any thread
            dispatch_async(dispatch_get_main_queue(), ^{ out--; });
            answer([a isKindOfClass:[NSArray class]] ? a : @[], [a isKindOfClass:[NSArray class]] ? @123 : nil, [a isKindOfClass:[NSString class]] ? a : nil);
        });
    };
    NSString *kPost = @"/aweme/v1/aweme/post/", *kLocate = @"/aweme/v1/post/locate/", *kPlaylist = @"/tiktok/v1/mix/videos/";

    // --- asking ---
    __block NSArray *got = nil; __block id next = nil; __block NSString *problem = nil; __block NSInteger replies = 0;
    SovPostsDone take = ^(NSArray *p, id n, NSString *x) { got = p; next = n; problem = x; replies++; };
    AWEAwemeModel *live = post(@"50", @"live", 0), *gone = post(@"51", @"gone", 0), *card = post(@"card_1_2", @"", 0);
    live.awemeType = 101; gone.status = [AWEAwemeStatusModel new]; gone.status.deleted = YES;
    answers[kPost] = @[post(@"52", @"hi", 0), live, gone, card];
    [P pageOf:@"9" before:nil then:take];
    check(replies == 0, @"never answers before it has returned");
    wait_(^{ return (BOOL)(replies == 1); });
    check(got.count == 1 && [[got[0] itemID] isEqual:@"52"] && [next isEqual:@123] && !problem, @"a page of posts, without LIVEs, cards and deleted ones");
    check([asked.lastObject[1] isEqual:@"9"] && [asked.lastObject[2][@"max_cursor"] isEqual:@0] && [asked.lastObject[2][@"count"] intValue] == 20, @"asked like TikTok asks for the top of a profile");
    [P pageOf:@"9" before:nil then:take];
    wait_(^{ return (BOOL)(replies == 2); });
    check(asked.count == 1 && got.count == 1 && [next isEqual:@123], @"the same question is not asked twice in ten minutes");
    now += 601;
    [P pageOf:@"9" before:nil then:take];
    wait_(^{ return (BOOL)(replies == 3); });
    check(asked.count == 2, @"and is after that");
    [P pageOf:@"9" before:@77 then:take];
    now += 1;
    wait_(^{ return (BOOL)(replies == 4); });
    check([asked.lastObject[2][@"max_cursor"] isEqual:@77], @"the next page starts where TikTok said");
    [P pageOf:@"" before:nil then:take];
    check(replies == 5 && problem && asked.count == 3, @"nobody's posts are not asked for");

    // no more than a few pages are held on to
    for (int i = 0; i < 7; i++) { now += 1; [P pageOf:@(400 + i).stringValue before:nil then:take]; wait_(^{ return (BOOL)(replies == 6 + i); }); }
    NSUInteger sofar = asked.count;
    now += 1; [P pageOf:@"406" before:nil then:take]; wait_(^{ return (BOOL)(replies == 13); });
    check(asked.count == sofar, @"the last pages are still there");
    now += 1; [P pageOf:@"400" before:nil then:take]; wait_(^{ return (BOOL)(replies == 14); });
    check(asked.count == sofar + 1, @"and the oldest had to go");
    replies = 5;

    // one at a time
    most = 0;
    for (int i = 0; i < 5; i++) [P pageOf:@(100 + i).stringValue before:nil then:take];
    NSTimer *tick = [NSTimer scheduledTimerWithTimeInterval:0.005 repeats:YES block:^(NSTimer *t) { now += 0.02; }];
    wait_(^{ return (BOOL)(replies == 10); });
    check(most == 1, @"five questions, one after the other");
    [tick invalidate];

    // stopping
    hold = YES; now += 1;
    NSInteger before = replies;
    [P pageOf:@"200" before:nil then:take];
    [P pageOf:@"201" before:nil then:take];
    wait_(^{ return (BOOL)(held != nil); });
    check(P.busy, @"busy while it waits");
    [P stop];
    held(@[post(@"1", @"late", 0)], nil, nil);
    settle(0.05);
    check(replies == before && !P.busy, @"after a stop, nothing comes any more");
    hold = NO; held = nil; out = 0;

    // a problem is not remembered
    answers[kPost] = @"No connection to TikTok.";
    now += 1;
    [P pageOf:@"300" before:nil then:take];
    wait_(^{ return (BOOL)(replies == before + 1); });
    check([problem isEqual:@"No connection to TikTok."] && !got.count, @"a problem is handed on");
    answers[kPost] = @[post(@"52", @"hi", 0)];
    now += 1;
    [P pageOf:@"300" before:nil then:take];
    wait_(^{ return (BOOL)(replies == before + 2); });
    check(!problem && got.count == 1, @"and the next try asks again");

    // videos by number, in the order asked for
    answers[@"ids"] = @[post(@"3", @"", 0), post(@"1", @"", 0)];
    now += 1;
    [P videos:@[@"1", @"2", @"3"] then:take];
    wait_(^{ return (BOOL)(replies == before + 3); });
    check([[got valueForKey:@"itemID"] isEqual:(@[@"1", @"3"])], @"videos come in the order they were asked for, without the missing one");

    // the limit
    NSUInteger sent = asked.count;
    for (int i = 0; i < 70; i++) [P pageOf:@(1000 + i).stringValue before:nil then:take];
    tick = [NSTimer scheduledTimerWithTimeInterval:0.001 repeats:YES block:^(NSTimer *t) { now += 0.05; }];
    wait_(^{ return (BOOL)(replies == before + 73); });
    [tick invalidate];
    check(asked.count - sent < 70 && [problem containsString:@"60 times an hour"], [NSString stringWithFormat:@"after 60 in an hour it says so: %@", problem]);

    // --- the next part ---
    tick = [NSTimer scheduledTimerWithTimeInterval:0.001 repeats:YES block:^(NSTimer *t) { now += 0.05; }];
    __block id found = nil; __block NSArray<SovPartMatch *> *maybe = nil; __block NSInteger looked = 0; __block BOOL done = NO;
    void (^search)(NSInteger, id) = ^(NSInteger wanted, id model) {
        now += 7200; done = NO; [asked removeAllObjects];
        [SovPartSearch find:wanted of:model then:^(id f, NSArray *m, NSInteger l, NSString *p) { found = f; maybe = m; looked = l; problem = p; done = YES; }];
        wait_(^{ return done; });
    };
    NSArray *(^paths)(void) = ^{ NSMutableArray *a = [NSMutableArray array]; for (NSArray *q in asked) [a addObject:q[0]]; return a; };
    AWEAwemeModel *one = post(@"100", @"The neighbour and the fence, part 1", 0), *two = post(@"102", @"The neighbour and the fence, part 2", 1);

    answers[kLocate] = @[post(@"101", @"Lunch", 0.5), two, one]; answers[kPost] = @[];
    search(2, one);
    check(found == two && [paths() isEqual:@[kLocate]], @"found right next to it, with one question");
    check([asked[0][2][@"locate_item_id"] isEqual:@"100"], @"which is about this video");

    answers[kLocate] = @[post(@"101", @"Lunch", 0.5), one]; answers[kPost] = @[two];
    search(2, one);
    check(found == two && [paths() isEqual:(@[kLocate, kPost])] && [asked[1][2][@"reverse"] isEqual:@"true"], @"else in what came after");
    check([asked[1][2][@"min_cursor"] longLongValue] == (long long)(kNow * 1000), @"counted from this one, in milliseconds");

    answers[kLocate] = @[two, post(@"103", @"The neighbour and the fence, part 3", 2)]; answers[kPost] = @[one];
    search(1, answers[kLocate][1]);
    check(found == one && [asked[1][2][@"reverse"] isEqual:@"false"], @"the first part is looked for further back");

    answers[kLocate] = @[one, post(@"101", @"Lunch", 0.5)]; answers[kPost] = @[post(@"105", @"Dinner", 1)];
    search(2, one);
    check(!found && !maybe.count && looked == 3 && !problem && asked.count == 2, @"nothing: says how many it looked at, after two questions");

    answers[kPost] = @[post(@"106", @"The neighbour and the fence, how it ended", 1)];
    search(2, one);
    check(!found && maybe.count == 1 && !maybe[0].sure, @"something likely is offered, not opened");

    answers[kLocate] = answers[kPost] = @"No connection to TikTok.";
    search(2, one);
    check(!found && [problem isEqual:@"No connection to TikTok."], @"no answer is not the same as no part 2");

    // in a playlist
    AWEAwemeModel *listed = post(@"100", @"The neighbour and the fence, part 1", 0);
    listed.playListInfo = [TikTokPlayListInfoModel new]; listed.playListInfo.playListId = @"777"; listed.playListInfo.index = @4;
    answers[kPlaylist] = @[post(@"99", @"Intro", -1), listed, post(@"108", @"He is back", 3)];
    search(2, listed);
    check([[found itemID] isEqual:@"108"] && [paths() isEqual:@[kPlaylist]] && [asked[0][2][@"mix_id"] isEqual:@"777"], @"the next one in its playlist, number or not");
    answers[kPlaylist] = @[post(@"102", @"The neighbour and the fence, part 2", 1), listed, post(@"97", @"The gate, part 3", -9)];
    search(2, listed);
    check([[found itemID] isEqual:@"102"], @"a playlist that runs backwards does not fool it");
    answers[kPlaylist] = @"TikTok didn\u2019t answer."; answers[kLocate] = @[two];
    search(2, listed);
    check(found == two, @"without the playlist it goes on looking");
    [tick invalidate];

    // --- the menu ---
    [SovereignBus postShown:one forYou:YES];
    check([[[SovereignHub actions] valueForKey:@"title"] containsObject:@"Next part"], @"in the menu for a video that is a part");
    [SovereignBus postShown:post(@"1", @"Lunch", 0) forYou:YES];
    check(![[[SovereignHub actions] valueForKey:@"title"] containsObject:@"Next part"], @"and not for one that is not");
    [SovereignBus postShown:post(@"1", @"The end, part 3 of 3", 0) forYou:YES];
    check(![[[SovereignHub actions] valueForKey:@"title"] containsObject:@"Next part"], @"or that is the last");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_parts"];
    [SovereignBus postShown:one forYou:YES];
    check(![[[SovereignHub actions] valueForKey:@"title"] containsObject:@"Next part"], @"or when it is switched off");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sov_parts"];

    // --- in settings ---
    [SovereignRegistry addSection:@"Beyond the feed" rows:@[[SovereignNextPart row]]];
    BOOL there = NO;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:@"Your feed"]) there = [[g.rows valueForKey:@"key"] containsObject:@"sov_parts"];
    check(there, @"its switch is with the others about the feed");

    // --- the pill ---
    VideoPage *page = [VideoPage new];
    [page loadViewIfNeeded];
    SovereignNextPart *N = SovereignNextPart.shared;
    page.model = one;
    [N shown:page];
    wait_(^{ return (BOOL)(pillOn(page) != nil); });
    check([pillOn(page).accessibilityLabel isEqual:@"Find part 2"], @"a pill on a video that is part 1");
    CGSize size = [pillOn(page) systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    check(size.height >= 44 && size.width > 60 && size.width < 200, [NSString stringWithFormat:@"large enough for a finger, and no larger than its words: %.0f x %.0f", size.width, size.height]);
    SovPartPill *same = pillOn(page);
    [N shown:page];
    check(pillOn(page) == same, @"coming back from another screen changes nothing");
    answers[kPlaylist] = answers[kLocate] = @[post(@"101", @"Lunch", 0.5)]; answers[kPost] = @[];
    now += 7200;
    tick = [NSTimer scheduledTimerWithTimeInterval:0.001 repeats:YES block:^(NSTimer *t) { now += 0.05; }];
    [N tapped];
    check([pillOn(page).accessibilityLabel isEqual:@"Looking for part 2"], @"says that it is looking");
    wait_(^{ return (BOOL)([pillOn(page).accessibilityLabel hasPrefix:@"No"]); });
    check([pillOn(page).accessibilityLabel isEqual:@"No part 2 found"], @"and when there is none");
    [tick invalidate];
    [N gone:page];
    check(!pillOn(page), @"gone with the video");
    page.model = post(@"1", @"Lunch", 0);
    [N shown:page];
    settle(0.1);
    check(!pillOn(page), @"nothing on a video that is not a part");
    page.model = two; page.model.isAds = YES;
    [N shown:page];
    settle(0.1);
    check(!pillOn(page), @"nothing on an ad");
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed ? 1 : 0;
} }
