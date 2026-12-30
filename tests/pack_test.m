// Pack for a flight, against a shelf of cardboard. tests/run.sh pack
#import "../src/SovereignCore.h"
#import "../src/SovereignGood.h"
#import "../src/SovereignPack.h"
#import "../src/SovereignPackScreen.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID, *customID, *nickname;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property NSArray *bitrateModels;)
MODEL(AWEAwemeStatisticsModel, @property NSNumber *playCount, *diggCount, *favoriteCount, *shareCount, *commentCount;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *title; @property AWEUserModel *author; @property AWEVideoModel *video; @property AWEAwemeStatisticsModel *statistics;
    @property id photoAlbum, live, music, textExtras, commerceModel; @property BOOL isAds;)
MODEL(Gear, @property NSInteger width, height; @property NSNumber *bitrate;)
MODEL(Entry, @property NSString *aid;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static double now = 1798500000;
static void pump(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]]; }

static AWEAwemeModel *video(double seconds, double likes) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = @(n++).stringValue; m.descriptionString = @"soup";
    m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook"; m.author.userID = @"1";
    m.video = [AWEVideoModel new]; m.video.duration = @(seconds * 1000);
    m.statistics = [AWEAwemeStatisticsModel new]; m.statistics.playCount = @1e6; m.statistics.diggCount = @(likes); m.statistics.favoriteCount = @(likes / 8); m.statistics.shareCount = @(likes / 30);
    return m;
}

@interface Shelf : NSObject <SovShelf>
@property NSMutableArray<NSString *> *list, *here, *seen, *taken; @property NSInteger network, asks, pushes, orders, fulls, alongs, atOnce; @property double room, speed; @property BOOL dry, stuck, costs; @property NSString *problem;
@property NSArray *(^page)(void);
@end
@implementation Shelf
- (instancetype)init { self = [super init]; _list = [NSMutableArray array]; _here = [NSMutableArray array]; _seen = [NSMutableArray array]; _taken = [NSMutableArray array]; _network = 1; _room = 60e9; _speed = 3; return self; }
- (double)put:(id)model { [_list addObject:[model itemID]]; return 4e6; }
- (void)push:(NSInteger)n { _pushes++; _atOnce = n; }
- (BOOL)easy { return !_costs; }
- (void)rest {}
- (NSString *)packed:(id)model { _alongs++; return @"5"; }
- (void)cleared:(NSArray *)w { _alongs -= w.count; }
- (void)order { _orders++; }
- (void)arrive { int n = 0; for (NSString *i in _list) if (![_here containsObject:i] && n < _speed && !_stuck) { [_here addObject:i]; n++; } }
- (BOOL)has:(NSString *)item { return [_list containsObject:item]; }
- (double)there:(NSString *)item { return [_here containsObject:item] ? 3e6 : 0; }
- (BOOL)watched:(NSString *)item { return [_seen containsObject:item]; }
- (void)take:(NSArray *)items { [_taken addObjectsFromArray:items]; [_list removeObjectsInArray:items]; [_here removeObjectsInArray:items]; }
- (void)full:(NSArray *)models then:(void (^)(NSArray *))done { _fulls++; done(models); }
- (void)ask:(void (^)(NSArray *, NSString *))done {
    _asks++;
    NSMutableArray *l = [NSMutableArray array];
    if (!_dry && _page) [l addObjectsFromArray:_page()]; else if (!_dry) for (int i = 0; i < 20; i++) [l addObject:video(20 + i * 6, 2e4 + 5e3 * i)];
    done(l, nil);
}
@end

static void seconds(SovereignPack *p, Shelf *s, int n) { for (int i = 0; i < n && p.state == SovPackBusy; i++) { now += 1; [s arrive]; [p tick]; pump(); } }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_ads": @YES}];
    printf("-- the sum\n");
    SovPackPace *known = [SovPackPace paceFrom:@[]];
    check([known videosFor:5] > 250 && [known videosFor:5] < 400 && known.perVideo == 32, [NSString stringWithFormat:@"an empty history: %ld videos for five hours, %.2f GB", (long)[known videosFor:5], [known bytesFor:5] / 1e9]);
    check(fabs([known bytesFor:10] / [known bytesFor:5] - 2) < 0.02, @"twice as long, twice as much");
    NSMutableArray *rows = [NSMutableArray array];
    for (int i = 0; i < 80; i++) [rows addObject:@[@40, @40]];
    for (int i = 0; i < 20; i++) [rows addObject:@[[NSNull null], @5]];
    SovPackPace *mine = [SovPackPace paceFrom:rows];
    check([mine stayFor:50] == 50 && [mine stayFor:100] == 39 && mine.perVideo == 33, @"somebody who stays to the end needs fewer; lengths nobody has seen go by the others");
    check([SovPackPace paceFrom:@[@[@60, @9000]]].perVideo == 32, @"one video that played all night says nothing");

    printf("-- one quality\n");
    Gear *(^gear)(NSInteger, NSInteger, double) = ^(NSInteger w, NSInteger h, double r) { Gear *g = [Gear new]; g.width = w; g.height = h; g.bitrate = @(r); return g; };
    NSArray *all = @[gear(1080, 1920, 1.2e6), gear(720, 1280, 9e5), gear(720, 1280, 6e5), gear(576, 1024, 4e5), gear(576, 1024, 3e5)];
    check([SovTikTokShelf gears:all].firstObject == all[2] && [SovTikTokShelf gears:@[all[3], all[4]]].firstObject == all[4], @"the smallest file of 720p, or of the best below it");
    NSArray *wide = @[gear(1920, 1080, 2e6), gear(1280, 720, 8e5)];
    check([SovTikTokShelf gears:wide].firstObject == wide[1] && [SovTikTokShelf gears:@[all[0]]].firstObject == all[0] && ![SovTikTokShelf gears:@[]].count, @"wide ones too, the only one there is, and none at all");

    printf("-- packing\n");
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:@"pack-test/pack.json"]; [NSFileManager.defaultManager removeItemAtPath:file error:nil];
    Shelf *s = [Shelf new]; SovereignPack *p = [[SovereignPack alloc] initWithFile:file shelf:s]; p.clock = ^{ return now; };
    check(p.state == SovPackIdle && ![SovereignPack held], @"nothing yet");
    [p start:0.5 later:NO people:NO]; pump(); now += 1; [p tick];
    check(p.state == SovPackBusy && s.asks == 1 && s.list.count == 15, [NSString stringWithFormat:@"asked once, the best three quarters are on their way (%lu of 20)", (unsigned long)s.list.count]);
    AWEAwemeModel *any = video(20, 1); any.itemID = s.list.firstObject;
    check([SovereignPack rankOf:s.list[0]] > [SovereignPack rankOf:s.list[1]] && [SovereignPack rankOf:s.list[1]] > 1000 && [SovereignPack rankOf:@"1"] < 0, @"they play in this order, before TikTok's own");
    seconds(p, s, 3); check(s.asks == 1, @"no second question right after the first");
    seconds(p, s, 200);
    check(p.state == SovPackDone && p.trip.ready >= 1800 && p.trip.ready < 1800 * 1.6 && p.trip.share == 1, [NSString stringWithFormat:@"half an hour: %ld videos, %.0f minutes of watching, %ld questions", (long)p.trip.there, p.trip.ready / 60, (long)s.asks]);
    check(s.pushes > 5 && s.alongs == (NSInteger)s.list.count && s.fulls == s.asks, @"TikTok's queue is kept awake, and every quality is asked for");

    check(s.orders > 2 && [[SovereignPack ranked:@{@"7": @66} items:@[@"7", s.list[0]]] isEqual:(@{@"7": @66, s.list[0]: @([SovereignPack rankOf:s.list[0]])})] && [[SovereignPack ranked:nil items:@[@"7"]] count] == 0, @"and TikTok is told the order");
    Entry *ours = [Entry new], *theirs = [Entry new]; ours.aid = s.list[0]; theirs.aid = @"7";
    check([[SovereignPack without:@[ours, theirs]] isEqual:@[theirs]] && [SovereignPack held] == (NSInteger)s.list.count, @"TikTok's housekeeping does not get to see them");
    SovereignPack *again = [[SovereignPack alloc] initWithFile:file shelf:s];
    check(again.state == SovPackDone && again.trip.there == p.trip.there && again.trip.hours == 0.5, @"it is still there after TikTok was closed");

    printf("-- the flight\n");
    again.clock = ^{ return now; }; double before = again.trip.secondsLeft;
    s.network = 0; [again look]; NSArray *plane = [s.here subarrayWithRange:NSMakeRange(0, 5)]; [s.seen addObjectsFromArray:plane]; now += 3600; [again look];
    check(again.trip.left && again.trip.watched == 5 && again.trip.secondsLeft < before, @"what is watched counts down");
    NSString *gone = s.list.lastObject; [s.list removeObject:gone]; [again look]; check([again.trip video:gone].state == SovPackedFailed, @"one that was taken down is not counted any more");
    s.network = 1; [again look]; check(again.trip.landed != nil, @"with a network again after an hour: landed");
    [again drop]; check(again.state == SovPackIdle && !s.alongs && !s.list.count && ![SovereignPack held] && ![NSFileManager.defaultManager fileExistsAtPath:file], @"and everything is given back");
    [again start:1 later:NO people:NO]; seconds(again, s, 300); s.network = 0; [again look]; now += 200; s.network = 1; [again look];
    check(!again.trip.left && !again.trip.landed, @"a tunnel is not a flight"); [again drop];

    printf("-- always ready\n");
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults; [ud setBool:YES forKey:@"sov_packAlways"];
    Shelf *q = [Shelf new]; p = [[SovereignPack alloc] initWithFile:file shelf:q]; p.clock = ^{ return now; };
    void (^watch)(int) = ^(int videos) { for (int i = 0; i < videos; i++) { [p shown:@"online"]; [p tend]; for (int k = 0; k < 10; k++) { now += 3; [q arrive]; [p tick]; } pump(); } };      // half a minute each
    q.network = 2; watch(3); check(!q.asks && !p.trip, @"nothing over cellular");
    q.network = 1; q.costs = YES; watch(3); check(!q.asks, @"nor over a hotspot, or with Low Power Mode"); q.costs = NO;
    watch(1); check(q.asks == 1 && p.state == SovPackIdle && p.trip.always && ![SovereignPack packing], @"one question, quietly: no flight is being packed");
    watch(80); NSInteger asks = q.asks;
    check(p.trip.secondsLeft >= 7200 && p.trip.secondsLeft < 9500 && q.atOnce == 1, [NSString stringWithFormat:@"after forty minutes of watching there are %.0f minutes, after %ld questions", p.trip.secondsLeft / 60, (long)asks]);
    watch(20); check(q.asks == asks, @"and then it is enough");
    q.network = 0; [p shown:q.here[0]]; [p tend]; check(p.trip.left && [p.left hasSuffix:@"left"], [@"in a tunnel: " stringByAppendingString:p.left ?: @""]);
    NSArray *seen = [q.here subarrayWithRange:NSMakeRange(0, 30)]; for (NSString *i in seen) { now += 60; [p shown:i]; [p tend]; }
    check([q.list containsObject:seen[0]] && !p.trip.landed, @"nothing is thrown away or fetched meanwhile");
    q.network = 1; watch(1); check(![q.list containsObject:seen[0]] && !p.trip.left && [q.list containsObject:p.trip.videos[0].item], @"with a network again what was watched makes room");
    watch(40); check(p.trip.secondsLeft >= 7200, @"and is made up for");
    NSString *first = p.trip.videos[0].item; now += 7 * 86400; watch(1); check(![q.list containsObject:first], @"after a week they are replaced");
    watch(60); double had = p.trip.secondsLeft; [p start:4 later:NO people:NO];
    check(p.state == SovPackBusy && p.trip.ready > had * 0.95 && !p.trip.always, @"a flight begins with what is there"); seconds(p, q, 400);
    check(p.state == SovPackDone && p.trip.secondsLeft >= 4 * 3600, @"four hours"); [p drop];
    check(p.trip.always && p.trip.secondsLeft >= 7200 && p.trip.secondsLeft < 8000 && (NSInteger)q.list.count == p.trip.there && q.alongs == p.trip.there, @"the pack is deleted, two hours stay");
    [p start:3 later:NO people:NO]; seconds(p, q, 400); q.network = 0; [p shown:nil]; now += 7200; q.network = 1; [p shown:nil]; check(p.trip.landed != nil, @"landed"); [p tend];
    check(p.trip.always && !p.trip.landed && p.trip.there > 0, @"nobody is asked: the rest is simply there");
    [ud setBool:NO forKey:@"sov_packAlways"]; [p tend]; check(!p.trip && !q.list.count && !q.alongs, @"switched off, everything is given back");

    printf("-- when it does not go well\n");
    Shelf *t = [Shelf new]; p = [[SovereignPack alloc] initWithFile:nil shelf:t]; p.clock = ^{ return now; };
    t.network = 2; [p start:1 later:NO people:NO]; seconds(p, t, 5);
    check([p.waiting isEqual:@"Waiting for Wi-Fi"] && !t.asks, @"not over cellular unless told so");
    p.cellular = YES; seconds(p, t, 2); check(!p.waiting && t.asks == 1, @"told so");
    t.network = 0; seconds(p, t, 120); NSInteger failedOnes = 0; for (SovPacked *v in p.trip.videos) failedOnes += v.state == SovPackedFailed;
    check([p.waiting isEqual:@"Waiting for internet"] && !failedOnes, @"two minutes without a network lose nothing");
    t.network = 1; t.room = 1e9; seconds(p, t, 1); check([p.waiting isEqual:@"Your phone is almost full"], p.waiting);
    t.room = 60e9; t.stuck = YES; seconds(p, t, 45); failedOnes = 0; for (SovPacked *v in p.trip.videos) failedOnes += v.state == SovPackedFailed;
    check(failedOnes > 0 && t.taken.count >= (NSUInteger)failedOnes, @"one that does not come is given up, and leaves nothing behind");
    t.stuck = NO; seconds(p, t, 20); [p enough]; NSInteger open = 0; for (SovPacked *v in p.trip.videos) open += v.state == SovPackedAsked;
    check(p.state == SovPackDone && !open && p.trip.there == (NSInteger)t.here.count, @"stopped early: what is there stays, the rest is called off");
    [p drop];
    Shelf *u = [Shelf new]; u.dry = YES; p = [[SovereignPack alloc] initWithFile:nil shelf:u]; p.clock = ^{ return now; };
    [p start:1 later:NO people:NO]; seconds(p, u, 60); check(p.state == SovPackDone && u.asks == 4 && !p.trip.there, @"TikTok has nothing new: it stops asking"); [p drop];

    printf("-- what goes in\n");
    Shelf *w = [Shelf new]; p = [[SovereignPack alloc] initWithFile:nil shelf:w]; p.clock = ^{ return now; };
    AWEAwemeModel *ad = video(30, 2e5), *photo = video(30, 2e5), *film = video(900, 2e5), *blink = video(2, 2e5), *fine = video(30, 2e5); ad.isAds = YES; photo.photoAlbum = @1;
    w.page = ^{ return @[ad, photo, film, blink, fine, fine]; };
    [p start:1 later:NO people:NO]; seconds(p, w, 4);
    check([w.list isEqual:@[fine.itemID]], [NSString stringWithFormat:@"no ad, no photos, nothing of a quarter of an hour or two seconds, nothing twice (%lu)", (unsigned long)w.list.count]);
    [p drop];
    printf("-- the sheet\n");
    check([SovPackTime(11400) isEqual:@"3 h 10"] && [SovPackTime(3600) isEqual:@"1 h"] && [SovPackTime(2700) isEqual:@"45 min"] && [SovPackBytes(2.12e9) isEqual:@"2.1 GB"] && [SovPackBytes(3.4e8) isEqual:@"340 MB"], @"times and sizes");
    Shelf *x = [Shelf new]; p = [[SovereignPack alloc] initWithFile:nil shelf:x]; p.clock = ^{ return now; };
    SovPackScreen *screen = [SovPackScreen new]; screen.pack = p; screen.hours = 5; (void)screen.view; pump(); [screen show];
    NSString *(^says)(void) = ^{ return [screen.words componentsJoinedByString:@" | "]; };
    check([says() containsString:@"5 h | About "] && [says() containsString:@"32 min"] && [says() containsString:@"Pack"], says());
    x.room = 4e9; [screen show]; check([says() containsString:@"You only have 4.0 GB of space left"], @"too little room is said before, not after"); x.room = 60e9;
    [p start:0.5 later:NO people:NO]; seconds(p, x, 3); [screen show]; check([says() containsString:@"ready"] && [says() containsString:@"Stop downloading"] && ![says() containsString:@"cellular"], says());
    x.network = 2; seconds(p, x, 1); check([says() containsString:@"Waiting for Wi-Fi"] && [says() containsString:@"Download over cellular, too"], @"it says what it waits for, and offers the way on"); x.network = 1;
    seconds(p, x, 200); [screen show]; check([says() containsString:@"Ready for takeoff"] && [says() containsString:@"on your phone"] && [says() containsString:@"Delete these videos"], says());
    x.network = 0; [p shown:x.here[0]]; now += 4000; [p shown:x.here[1]]; [screen show]; check([says() containsString:@"left | 2 of"] && [says() containsString:@"in the air"] && [p.left hasSuffix:@"left"], says());
    x.network = 1; [p shown:nil]; [screen show]; check([says() containsString:@"Welcome back | 2 of"] && [says() containsString:@"Delete watched videos"] && !p.left, says());
    [p keep]; [screen show]; check([says() containsString:@"Ready for takeoff"], @"kept for the way home"); [p drop];

    NSDate *today = [NSDate dateWithTimeIntervalSince1970:now]; SovPackTrip *trip = [SovPackTrip new]; trip.hours = 5;
    NSArray<SovPackCheck *> *bad = [SovPackCheck checksFor:trip battery:0.3 charging:NO ends:[today dateByAddingTimeInterval:86400] now:today];
    check(bad.count == 3 && !bad[0].good && !bad[1].good && !bad[2].good, @"few videos, an empty battery and a signature that runs out tomorrow are all said");
    check([SovPackCheck checksFor:trip battery:-1 charging:NO ends:nil now:today].count == 1 && [SovPackCheck checksFor:trip battery:0.3 charging:YES ends:[today dateByAddingTimeInterval:9e5] now:today][1].good, @"what cannot be known is not mentioned");
    NSMutableData *profile = [[@"\x30\x82junk" dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [profile appendData:[NSPropertyListSerialization dataWithPropertyList:@{@"ExpirationDate": today, @"Name": @"x"} format:NSPropertyListXMLFormat_v1_0 options:0 error:nil]]; [profile appendData:[@"more junk" dataUsingEncoding:NSUTF8StringEncoding]];
    check(fabs([[SovPackCheck endIn:profile] timeIntervalSinceDate:today]) < 1 && ![SovPackCheck endIn:[NSData data]] && ![SovPackCheck endIn:[@"nothing" dataUsingEncoding:NSUTF8StringEncoding]], @"when the signature ends is read out of the profile");
    SovPackSky *sky = [[SovPackSky alloc] initWithFrame:CGRectMake(0, 0, 354, 176)]; [sky layoutIfNeeded]; CGPoint start = sky.plane; sky.share = 0.5; CGPoint top = sky.plane; sky.share = 1;
    check(top.x > start.x && top.y < start.y && sky.plane.x > top.x && CGRectContainsPoint(sky.bounds, top), @"the plane flies over, inside the picture");
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed;
} }
