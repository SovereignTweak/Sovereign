#import "SovereignPack.h"
#import "SovereignCore.h"
#import "SovereignFeed.h"
#import "SovereignGood.h"
#import "SovereignInspector.h"
#import "SovereignJournal.h"
#import "SovereignKeep.h"
#import "SovereignManager.h"
#import "SovereignPeople.h"
#import "SovereignPosts.h"
#import "SovereignSpoken.h"
#import "SovereignPackScreen.h"
#import "SovereignCalm.h"
#import "SovereignSession.h"
#import <Network/Network.h>
#import <objc/message.h>
#import <os/lock.h>
#import <stdatomic.h>

NSNotificationName const SovPackChangedNotification = @"SovPackChanged";

static const double kMore = 1.1;                             // nobody watches exactly as before
static const double kMinute = 3.0e6;                         // bytes for a minute of video in 720p, 65 of them measured
static const double kRoom = 5e9;                             // stays free on the phone, whatever happens
static const double kLongest = 600, kShortest = 4;           // seconds
static const NSInteger kAtOnce = 10;                         // on their way at the same time
static const NSTimeInterval kPause = 6;                      // between two questions to TikTok
static const NSTimeInterval kPatience = 40;                  // for one video
static const NSTimeInterval kGently = 45;                    // the same, when nobody waits for it
static const double kFresh = 6 * 86400;                      // then a new one is better
static const NSInteger kDry = 4;                             // questions in a row that brought nothing new

#pragma mark - The sum

@implementation SovPackPace { double _shares[6]; }

static int sovKind(double length) { return length < 15 ? 0 : length < 30 ? 1 : length < 60 ? 2 : length < 120 ? 3 : length < 300 ? 4 : 5; }

+ (instancetype)paceFrom:(NSArray<NSArray *> *)rows {
    // 236 videos of one person on 2026-12-27 and 28, tests left out.
    static const double theirs[6] = { 1, 1.05, 0.48, 0.39, 0.45, 0.22 };
    SovPackPace *p = [self new];
    double length[6] = { 0 }, stay[6] = { 0 }, all = 0; NSInteger n[6] = { 0 }, count = 0;
    for (NSArray *r in rows) {
        double l = [r[0] isKindOfClass:[NSNumber class]] ? [r[0] doubleValue] : 0, s = [r[1] isKindOfClass:[NSNumber class]] ? [r[1] doubleValue] : 0;
        if (s <= 0) continue;
        s = MIN(s, 600);                                     // it played on by itself
        all += s; count++;
        if (l <= 0) continue;                                // a photo post
        int k = sovKind(l);
        length[k] += l; stay[k] += MIN(s, l * 1.5); n[k]++;
    }
    BOOL known = count >= 60;
    for (int k = 0; k < 6; k++) p->_shares[k] = known && n[k] >= 8 ? MIN(MAX(stay[k] / length[k], 0.08), 1.2) : theirs[k];
    p->_perVideo = known ? MAX(all / count, 5) : 32;
    return p;
}
- (double)stayFor:(double)length { return length > 0 ? length * _shares[sovKind(length)] : 0; }
// What TikTok offers to take along is longer than what is in For You: 65 of them on 2026-12-28.
static const double sovTypical[] = { 14, 16, 17, 19, 20, 20, 23, 26, 34, 37, 46, 48, 54, 55, 60, 60, 61, 64, 64, 64, 67, 80, 82, 85, 87, 92, 92, 95, 104, 104, 105, 107, 110, 112, 112, 118, 132, 132, 138,
    139, 146, 149, 153, 155, 156, 164, 168, 176, 178, 186, 204, 214, 221, 238, 260, 296, 304, 316, 326, 361, 366, 423, 433, 514, 541 };
- (NSInteger)videosFor:(double)hours {
    double stay = 0; int n = sizeof sovTypical / sizeof *sovTypical;
    for (int i = 0; i < n; i++) stay += [self stayFor:sovTypical[i]];
    return (NSInteger)ceil(hours * 3600 * kMore / (stay / n));
}
- (double)bytesFor:(double)hours {
    double length = 0; int n = sizeof sovTypical / sizeof *sovTypical;
    for (int i = 0; i < n; i++) length += sovTypical[i];
    return [self videosFor:hours] * length / n / 60 * kMinute;
}
@end

#pragma mark - A trip

@implementation SovPacked
- (NSDictionary *)plain {
    NSMutableDictionary *d = [@{@"item": _item ?: @"", @"length": @(_length), @"stay": @(_stay), @"bytes": @(_bytes), @"state": @(_state), @"watched": @(_watched)} mutableCopy];
    d[@"who"] = _who; d[@"words"] = _words; d[@"from"] = _from; d[@"said"] = _said; d[@"at"] = @(_at);
    return d;
}
+ (instancetype)from:(NSDictionary *)d {
    NSString *item = [d isKindOfClass:[NSDictionary class]] ? sovString(d, @"item") : nil;
    if (!item) return nil;
    SovPacked *v = [self new];
    v.item = item; v.who = sovString(d, @"who"); v.words = sovString(d, @"words"); v.from = sovString(d, @"from"); v.said = sovString(d, @"said"); v.at = [d[@"at"] doubleValue];
    v.length = [d[@"length"] doubleValue]; v.stay = [d[@"stay"] doubleValue]; v.bytes = [d[@"bytes"] doubleValue];
    v.state = [d[@"state"] integerValue]; v.watched = [d[@"watched"] boolValue];
    return v;
}
@end

@implementation SovPackTrip
- (instancetype)init { if ((self = [super init])) _videos = [NSMutableArray array]; return self; }
- (double)p_sum:(double (^)(SovPacked *))of { double s = 0; for (SovPacked *v in _videos) if (v.state == SovPackedThere) s += of(v); return s; }
- (double)ready { return [self p_sum:^(SovPacked *v) { return v.stay; }]; }
- (double)share { return _hours > 0 ? MIN(self.ready / (_hours * 3600), 1) : 0; }
- (NSInteger)there { return (NSInteger)[self p_sum:^(SovPacked *v) { return 1.0; }]; }
- (NSInteger)watched { return (NSInteger)[self p_sum:^(SovPacked *v) { return v.watched ? 1.0 : 0; }]; }
- (double)bytes { return [self p_sum:^(SovPacked *v) { return v.bytes; }]; }
- (double)secondsLeft { return [self p_sum:^(SovPacked *v) { return v.watched ? 0 : v.stay; }]; }
- (SovPacked *)video:(NSString *)item { for (SovPacked *v in _videos) if ([v.item isEqual:item]) return v; return nil; }
- (NSDictionary *)plain {
    NSMutableDictionary *d = [@{@"hours": @(_hours), @"later": @(_later), @"people": @(_people), @"always": @(_always), @"done": @(_done), @"videos": [_videos valueForKey:@"plain"]} mutableCopy];
    if (_made) d[@"made"] = @(_made.timeIntervalSince1970);
    if (_left) d[@"left"] = @(_left.timeIntervalSince1970);
    if (_landed) d[@"landed"] = @(_landed.timeIntervalSince1970);
    return d;
}
+ (instancetype)from:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]] || ![d[@"videos"] isKindOfClass:[NSArray class]]) return nil;
    SovPackTrip *t = [self new];
    NSDate *(^date)(NSString *) = ^NSDate *(NSString *k) { return [d[k] isKindOfClass:[NSNumber class]] ? [NSDate dateWithTimeIntervalSince1970:[d[k] doubleValue]] : nil; };
    t.hours = [d[@"hours"] doubleValue]; t.later = [d[@"later"] boolValue]; t.people = [d[@"people"] boolValue]; t.always = [d[@"always"] boolValue]; t.done = [d[@"done"] boolValue];
    t.made = date(@"made"); t.left = date(@"left"); t.landed = date(@"landed");
    for (id v in d[@"videos"]) { SovPacked *p = [SovPacked from:v]; if (!p) continue; if (p.at <= 0) p.at = t.made.timeIntervalSince1970; [t.videos addObject:p]; }
    return t;
}
@end

#pragma mark - TikTok's store

// 48.3.0, read in the binary and tried on the phone:
//   -[AWEOfflineVideoDataManager storeAwemeModelData:complete:]       v32@0:8@16@?24   a list of AWEAwemeModel
//   -[AWEOfflineVideoDataManager hasAwemeModelWithAid:]               B24@0:8@16
//   -[AWEOfflineVideoDataManager isVideoDownloadCompletion:]          B24@0:8@16
//   -[AWEOfflineVideoDataManager isVideoCountedAsWatched:]            B24@0:8@16
//   -[AWEOfflineVideoDataManager getDicModelWithAid:]                 @24@0:8@16       its line in the list, with sizeInB
//   -[AWEOfflineVideoDataManager deleteDataWithAids:completion:]      v32@0:8@16@?24
//   -[TTKFeedOfflineVideoDownloadManager addDownloadTaskForModel:]    v24@0:8@16
//   -[TTKFeedPreloadBasePipeline resume]                              v16@0:8          its innerPipeline
//   +[TTKOfflineAwemeManager fetchAwemeWithCount:initialFetch:bizParams:earlyCompletion:completion:responseFilterBlock:bindTaskBlock:]
//                                                                     v68@0:8@16B24@28@?36@?44@?52@?60   GET /tiktok/feed/offline/v2
//   +[AWEOfflineVideoConfigUtils getCurrentNetworkStatus]             q16@0:8          0 none, 1 Wi-Fi, 2 cellular
// TikTok downloads the last of a video's bitrateModels, the smallest. A copy with only one of
// them left is downloaded and played in that one.
@implementation SovTikTokShelf

static id sovOne(NSString *cls, NSString *sel) {
    Class c = NSClassFromString(cls); SEL s = NSSelectorFromString(sel);
    return [c respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(c, s) : nil;
}
static id sovStore(void) { return sovOne(@"AWEOfflineVideoDataManager", @"shareInstance"); }
static id sovLoads(void) { return sovOne(@"TTKFeedOfflineVideoDownloadManager", @"sharedManager"); }
static BOOL sovAsk(id thing, NSString *sel, NSString *item) {
    SEL s = NSSelectorFromString(sel);
    return item && [thing respondsToSelector:s] && ((BOOL (*)(id, SEL, id))objc_msgSend)(thing, s, item);
}

- (NSString *)problem {
    id store = sovStore(), loads = sovLoads();
    if (![store respondsToSelector:NSSelectorFromString(@"storeAwemeModelData:complete:")] || ![loads respondsToSelector:NSSelectorFromString(@"addDownloadTaskForModel:")]) return @"This version of TikTok handles offline videos differently.";
    Class c = NSClassFromString(@"AWEOfflineVideoConfigUtils"); SEL in = NSSelectorFromString(@"isUserLogin"), on = NSSelectorFromString(@"isOfflineModeEnable");
    if ([c respondsToSelector:in] && !((BOOL (*)(id, SEL))objc_msgSend)(c, in)) return @"Log in to TikTok first. It saves offline videos to your account.";
    if ([c respondsToSelector:on] && !((BOOL (*)(id, SEL))objc_msgSend)(c, on)) return @"Offline videos are turned off. In TikTok, go to Settings and privacy, then Offline videos, and turn them on.";
    return nil;
}
- (NSInteger)network {
    Class c = NSClassFromString(@"AWEOfflineVideoConfigUtils"); SEL s = NSSelectorFromString(@"getCurrentNetworkStatus");
    return [c respondsToSelector:s] ? ((NSInteger (*)(id, SEL))objc_msgSend)(c, s) : 1;
}
- (double)room {
    NSNumber *n = nil;
    [[NSURL fileURLWithPath:NSHomeDirectory()] getResourceValue:&n forKey:NSURLVolumeAvailableCapacityForImportantUsageKey error:nil];
    return n.doubleValue;
}

+ (NSArray *)gears:(NSArray *)all {
    // The largest that is still at most 720 points on its short side, and of those the smallest file.
    NSInteger most = 720, best = 0; id pick = nil; double rate = 0;
    for (id b in all) {
        NSInteger w = sovInteger(b, @"width"), h = sovInteger(b, @"height"), side = MIN(w, h); double r = [sovValue(b, @"bitrate") doubleValue];
        if (side <= 0 || side > most || r <= 0) continue;
        if (side > best + 40 || (side >= best - 40 && r < rate) || !pick) { best = side; rate = r; pick = b; }
    }
    return pick ? @[pick] : all.count ? @[all.lastObject] : @[];
}

// What TikTok packs comes in 540p only, seen on the phone. Asked for by number, a video brings all it has.
- (void)full:(NSArray *)models then:(void (^)(NSArray *))done {
    NSMutableDictionary *all = [NSMutableDictionary dictionary]; NSMutableArray *items = [NSMutableArray array];
    for (id m in models) if ([sovValue(sovValue(m, @"video"), @"bitrateModels") count] < 2) { NSString *i = sovString(m, @"itemID"); if (i) [items addObject:i]; }
    if (!items.count) { done(models); return; }
    [SovereignPosts.shared videos:[items subarrayWithRange:NSMakeRange(0, MIN(items.count, 20))] then:^(NSArray *posts, id next, NSString *problem) {
        for (id m in posts) { NSString *i = sovString(m, @"itemID"); if (i) all[i] = m; }
        NSMutableArray *out = [NSMutableArray array];
        for (id m in models) [out addObject:all[sovString(m, @"itemID") ?: @""] ?: m];
        done(out);
    }];
}

- (double)put:(id)model {
    id copy = [model copy], video = [sovValue(copy, @"video") copy];
    NSArray *all = sovValue(video, @"bitrateModels"), *one = [all isKindOfClass:[NSArray class]] ? [SovTikTokShelf gears:all] : nil;
    if (!copy || !video || !one.count) return 0;
    static NSInteger told; if (told++ < 3) [SovereignInspector log:[NSString stringWithFormat:@"pack: %@ of %@", [sovValue(one, @"gearName") firstObject], [[all valueForKey:@"gearName"] componentsJoinedByString:@" "]]];
    @try {
        [video setValue:one forKey:@"bitrateModels"]; [copy setValue:video forKey:@"video"];
        // TikTok keeps the first comments of a packed video when its server allows that.
        id info = sovValue(copy, @"offlineVideoInfo") ?: [NSClassFromString(@"TTKOfflineVideoInfoModel") new];
        [info setValue:@YES forKey:@"downloadCommentEnable"]; [copy setValue:info forKey:@"offlineVideoInfo"];
    }
    @catch (NSException *e) { return 0; }
    id store = sovStore(), loads = sovLoads();
    void (^stored)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            ((void (*)(id, SEL, id))objc_msgSend)(loads, NSSelectorFromString(@"addDownloadTaskForModel:"), copy);
            [self push:1];
        });
    };
    ((void (*)(id, SEL, id, id))objc_msgSend)(store, NSSelectorFromString(@"storeAwemeModelData:complete:"), @[copy], stored);
    return [sovValue(one.firstObject, @"bitrate") doubleValue] / 8 * sovInteger(video, @"duration") / 1000.0;
}
- (BOOL)easy {
    static nw_path_monitor_t eye; static _Atomic BOOL costs; static dispatch_once_t once;
    dispatch_once(&once, ^{
        eye = nw_path_monitor_create(); nw_path_monitor_set_queue(eye, dispatch_get_main_queue());
        nw_path_monitor_set_update_handler(eye, ^(nw_path_t p) { costs = nw_path_is_expensive(p) || nw_path_is_constrained(p); });      // a hotspot, or Low Data Mode
        nw_path_monitor_start(eye);
    });
    return !costs && !NSProcessInfo.processInfo.lowPowerModeEnabled;
}
- (void)push:(NSInteger)atOnce {
    id pipe = sovValue(sovLoads(), @"innerPipeline"); SEL s = NSSelectorFromString(@"resume");
    if (sovInteger(pipe, @"parallelCount") != atOnce) [self p_atOnce:atOnce in:pipe];
    if ([pipe respondsToSelector:s]) ((void (*)(id, SEL))objc_msgSend)(pipe, s);
}
- (void)rest { [self p_atOnce:1 in:sovValue(sovLoads(), @"innerPipeline")]; }
- (void)p_atOnce:(NSInteger)n in:(id)pipe {                  // -setParallelCount:  v24@0:8q16
    SEL s = NSSelectorFromString(@"setParallelCount:");
    if ([pipe respondsToSelector:s]) ((void (*)(id, SEL, NSInteger))objc_msgSend)(pipe, s, n);
}
- (void)order {
    id store = sovStore();
    for (NSString *n in @[@"p_onContentScoreChangeNew", @"onContentScoreChange"]) {      // v16@0:8; the second waits for a quiet moment
        SEL s = NSSelectorFromString(n);
        if ([store respondsToSelector:s]) { ((void (*)(id, SEL))objc_msgSend)(store, s); return; }
    }
}
- (BOOL)has:(NSString *)item { return sovAsk(sovStore(), @"hasAwemeModelWithAid:", item); }
- (double)there:(NSString *)item {
    id store = sovStore(); SEL line = NSSelectorFromString(@"getDicModelWithAid:");
    if (!sovAsk(store, @"isVideoDownloadCompletion:", item)) return 0;
    id d = [store respondsToSelector:line] ? ((id (*)(id, SEL, id))objc_msgSend)(store, line, item) : nil;
    return MAX([sovValue(d, @"sizeInB") doubleValue], 1);
}
- (BOOL)watched:(NSString *)item { return sovAsk(sovStore(), @"isVideoCountedAsWatched:", item); }
- (NSString *)packed:(id)model { return [SovereignSpoken.shared takeAlong:model]; }
- (void)cleared:(NSArray<NSString *> *)words { [SovereignSpoken leaveBehind:words]; }
- (void)take:(NSArray<NSString *> *)items {
    if (!items.count) return;
    id store = sovStore(); SEL s = NSSelectorFromString(@"deleteDataWithAids:completion:"); void (^gone)(void) = ^{};
    if ([store respondsToSelector:s]) ((void (*)(id, SEL, id, id))objc_msgSend)(store, s, items, gone);
}
- (void)ask:(void (^)(NSArray *, NSString *))done {
    Class c = NSClassFromString(@"TTKOfflineAwemeManager");
    SEL s = NSSelectorFromString(@"fetchAwemeWithCount:initialFetch:bizParams:earlyCompletion:completion:responseFilterBlock:bindTaskBlock:");
    if (![c respondsToSelector:s]) { done(@[], @"This version of TikTok gets offline videos differently."); return; }
    __block BOOL answered = NO;
    void (^answer)(NSArray *, NSString *) = ^(NSArray *l, NSString *p) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (answered) return; answered = YES; done(l, p); });
    };
    void (^came)(id, NSError *) = ^(id response, NSError *error) {
        NSArray *l = sovValue(response, @"awemeList") ?: sovValue(response, @"itemList");
        answer([l isKindOfClass:[NSArray class]] ? l : @[], error ? @"TikTok didn\u2019t answer." : nil);
    };
    ((void (*)(id, SEL, id, BOOL, id, id, id, id, id))objc_msgSend)(c, s, @30, NO, @{}, nil, came, nil, nil);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ answer(@[], @"TikTok didn\u2019t answer."); });
}
@end

#pragma mark - Packing

@implementation SovereignPack {
    NSString *_path;
    NSTimer *_timer;
    NSMutableArray *_later, *_people;                        // models that wait for their turn
    BOOL _asking;
    NSTimeInterval _lastAsk, _began;                         // since when it packs, without the waiting
    BOOL _awake;
    double _had;                                             // what was there then
    NSInteger _dry, _asks;
    NSUInteger _turn;
}

static os_unfair_lock sovHeldLock = OS_UNFAIR_LOCK_INIT;
static _Atomic BOOL sovPacking;
static NSDictionary<NSString *, NSNumber *> *sovHeld;       // item: its place. Read by TikTok's own threads

+ (instancetype)shared {
    static SovereignPack *me; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        me = [[self alloc] initWithFile:[docs stringByAppendingPathComponent:@"Sovereign/pack.json"] shelf:[SovTikTokShelf new]];
    });
    return me;
}

- (instancetype)initWithFile:(NSString *)path shelf:(id<SovShelf>)shelf {
    if (!(self = [super init])) return nil;
    _path = path; _shelf = shelf;
    _clock = ^{ return NSDate.date.timeIntervalSince1970; };
    _pace = [SovPackPace paceFrom:@[]];
    _secondsToGo = -1;
    NSData *d = path ? [NSData dataWithContentsOfFile:path] : nil;
    _trip = d ? [SovPackTrip from:[NSJSONSerialization JSONObjectWithData:d options:0 error:nil]] : nil;
    [self p_tellThreads];
    return self;
}

- (void)p_save {
    [self p_tellThreads];
    if (!_path) return;
    if (!_trip) { [NSFileManager.defaultManager removeItemAtPath:_path error:nil]; return; }
    [NSFileManager.defaultManager createDirectoryAtPath:_path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSJSONSerialization dataWithJSONObject:_trip.plain options:0 error:nil] writeToFile:_path atomically:YES];
}

- (void)p_tellThreads {
    NSMutableDictionary *held = [NSMutableDictionary dictionary]; NSInteger at = 0;
    for (SovPacked *v in _trip.videos) { if (v.state != SovPackedFailed) held[v.item] = @(at); at++; }
    os_unfair_lock_lock(&sovHeldLock); sovHeld = held; os_unfair_lock_unlock(&sovHeldLock);
}
static NSDictionary *sovHolding(void) { os_unfair_lock_lock(&sovHeldLock); NSDictionary *d = sovHeld; os_unfair_lock_unlock(&sovHeldLock); return d; }
+ (BOOL)holds:(NSString *)item { return item && sovHolding()[item]; }
+ (BOOL)packing { return sovPacking; }
+ (NSInteger)held { return sovHolding().count; }
+ (double)rankOf:(NSString *)item { NSNumber *at = item ? sovHolding()[item] : nil; return at ? 100000 - at.doubleValue : -1; }
+ (NSDictionary *)ranked:(NSDictionary *)scores items:(NSArray *)items {
    NSDictionary *held = sovHolding();
    if (!held.count || ![items isKindOfClass:[NSArray class]] || (scores && ![scores isKindOfClass:[NSDictionary class]])) return scores;
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithDictionary:scores ?: @{}];
    for (id i in items) if ([i isKindOfClass:[NSString class]] && held[i]) out[i] = @([self rankOf:i]);
    return out;
}
+ (NSArray *)without:(NSArray *)entries {
    NSDictionary *held = sovHolding();
    if (!held.count || ![entries isKindOfClass:[NSArray class]]) return entries;
    NSMutableArray *out = [entries isKindOfClass:[NSMutableArray class]] ? [NSMutableArray array] : [NSMutableArray arrayWithCapacity:entries.count];
    for (id e in entries) { NSString *aid = sovString(e, @"aid"); if (!aid || !held[aid]) [out addObject:e]; }
    return out;
}

- (SovPackState)state { return !_trip || _trip.always ? SovPackIdle : _trip.done ? SovPackDone : SovPackBusy; }

- (void)learn:(void (^)(void))done {
    [SovereignJournal.shared ask:@"SELECT length, seconds FROM video WHERE seen IS NOT NULL AND seconds > 0 ORDER BY seen DESC LIMIT 1500" with:@[] then:^(NSArray<NSArray *> *rows) {
        self->_pace = [SovPackPace paceFrom:rows];
        if (done) done();
    }];
}

- (void)start:(double)hours later:(BOOL)later people:(BOOL)people {
    // What is there already and still fresh is the beginning of it.
    NSMutableArray<SovPacked *> *here = [NSMutableArray array]; NSMutableArray *rest = [NSMutableArray array];
    for (SovPacked *v in _trip.videos) if (v.state == SovPackedThere && ![self p_old:v]) [here addObject:v]; else [rest addObject:v];
    _trip = [SovPackTrip new];
    [_trip.videos addObjectsFromArray:here];
    _trip.hours = MIN(MAX(hours, 0.25), 24); _trip.made = [NSDate dateWithTimeIntervalSince1970:_clock()];
    _trip.later = later; _trip.people = people;
    _dry = _asks = 0; _asking = NO; _lastAsk = 0; _turn++;
    [self p_rest];
    [self p_save];
    [self p_give:rest];
    [self p_gather];
    [self p_run];
    [self tick];
}
- (BOOL)p_old:(SovPacked *)v { return v.watched || _clock() - v.at > kFresh; }
- (void)p_give:(NSArray<SovPacked *> *)videos {              // back to TikTok, out of the store
    if (!videos.count) return;
    [_shelf take:[videos valueForKey:@"item"]];
    NSMutableArray *words = [NSMutableArray array]; for (SovPacked *v in videos) if (v.said) [words addObject:v.said];
    [_shelf cleared:words];
}

// What was chosen by hand. Again after TikTok was closed in the middle; what is packed already does not fit twice.
- (void)p_gather {
    NSUInteger turn = _turn;
    _later = [NSMutableArray array]; _people = [NSMutableArray array];
    if (_trip.people) for (id m in [SovereignPeople.shared videos]) [_people addObject:m];
    NSArray *kept = _trip.later ? SovereignKeep.shared.store.later : nil;
    for (NSUInteger at = 0; at < MIN(kept.count, 100); at += 20) {
        NSArray *items = [[kept subarrayWithRange:NSMakeRange(at, MIN(20, kept.count - at))] valueForKey:@"item"];
        [SovereignPosts.shared videos:items then:^(NSArray *posts, id next, NSString *problem) { if (turn == self->_turn) [self->_later addObjectsFromArray:posts]; }];
    }
}

- (void)p_run {
    if (_timer) return;
    sovPacking = YES;
    _began = _clock(); _had = _trip.ready;
    if (!_later) [self p_gather];
    __weak SovereignPack *me = self;
    _timer = [NSTimer timerWithTimeInterval:_trip.always ? 3 : 1 repeats:YES block:^(NSTimer *t) { if (me) [me tick]; else [t invalidate]; }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    if (!_trip.always) { _awake = YES; UIApplication.sharedApplication.idleTimerDisabled = YES; }      // downloads stop with the screen
}
- (void)p_rest {
    if (!_timer) return;
    [_timer invalidate]; _timer = nil;
    sovPacking = NO;
    [_shelf rest];
    if (_awake) UIApplication.sharedApplication.idleTimerDisabled = NO;
    _awake = NO;
}

- (void)p_end { _trip.done = YES; _waiting = nil; _secondsToGo = 0; _turn++; [self p_rest]; [self p_save]; [self p_tell]; }
- (void)p_tell { [NSNotificationCenter.defaultCenter postNotificationName:SovPackChangedNotification object:self]; }

- (void)enough {
    if (self.state != SovPackBusy) return;
    // What is still on its way is taken back: TikTok would go on with it.
    NSMutableArray *rest = [NSMutableArray array];
    for (SovPacked *v in _trip.videos) if (v.state == SovPackedAsked) { v.state = SovPackedFailed; [rest addObject:v]; }
    [self p_give:rest];
    [self p_end];
}

- (void)drop {
    // With "always ready" on, the first two hours of it stay.
    double wanted = [SovereignPack always] ? [self p_stock] * 3600 : 0, has = 0;
    NSMutableArray<SovPacked *> *here = [NSMutableArray array]; NSMutableArray *rest = [NSMutableArray array];
    for (SovPacked *v in _trip.videos) if (has < wanted && v.state == SovPackedThere && ![self p_old:v]) { [here addObject:v]; has += v.stay; } else [rest addObject:v];
    _trip = here.count ? [self p_new] : nil; [_trip.videos addObjectsFromArray:here];
    _waiting = nil; _secondsToGo = -1; _turn++; _asking = NO;
    [self p_rest]; [self p_save];                            // first, so that TikTok's store may let go of them
    [self p_give:rest];
    [self p_tell];
}
- (void)keep { _trip.left = _trip.landed = nil; [self p_save]; [self p_tell]; }

#pragma mark Always ready

static NSString *const kAlways = @"sov_packAlways";
+ (BOOL)always { return [SovereignManager on:kAlways]; }
- (double)p_stock { double room = [_shelf room] + _trip.bytes; return room > 30e9 ? 2 : room > 12e9 ? 1 : 0; }       // hours
- (SovPackTrip *)p_new { SovPackTrip *t = [SovPackTrip new]; t.always = t.done = YES; t.hours = 2; t.made = [NSDate dateWithTimeIntervalSince1970:_clock()]; return t; }

// Each time a video comes up. Nobody is asked and nothing is said: what was watched or got old
// goes, and on Wi-Fi a few new ones come, one question to TikTok at a time.
- (void)tend {
    BOOL on = [SovereignPack always];
    if (_trip && !_trip.always) {
        if (!on || !_trip.landed) return;                    // a flight that is packed, or in the air
        _trip.always = YES; _trip.left = _trip.landed = nil;
    }
    if (!on) { if (_trip) [self drop]; return; }
    NSInteger network = [_shelf network];
    if (network == 0 || [_shelf problem]) return;
    NSTimeInterval now = _clock();
    double wanted = [self p_stock] * 3600, has = 0; NSInteger out = 0;
    NSMutableArray<SovPacked *> *old = [NSMutableArray array];
    for (SovPacked *v in _trip.videos) if (v.state == SovPackedFailed || [self p_old:v]) [old addObject:v]; else { has += v.stay; out += v.state == SovPackedAsked; }
    if (old.count) { [_trip.videos removeObjectsInArray:old]; [self p_save]; [self p_give:old]; }
    if (network != 1 || ![_shelf easy]) return;
    if (now - _lastAsk > 1800) _dry = 0;
    if (has < wanted && !_asking && _dry < kDry && now - _lastAsk >= kGently) {
        if (!_trip) { _trip = [self p_new]; }
        [self p_ask];
    }
    if (out || _asking) [self p_run];
}
- (void)p_quietly {
    double asked = 0; BOOL news = NO; NSInteger network = [_shelf network];
    NSInteger out = [self p_arrivals:network == 1 ? nil : @"" asked:&asked news:&news];
    if (news) { [_shelf order]; [self p_save]; [self p_tell]; }
    if (!out && !_asking) [self p_rest]; else if (network == 1 && out) [_shelf push:1];
}

#pragma mark Once a second

// What has arrived since the last look. Gives back how many are still on their way.
- (NSInteger)p_arrivals:(NSString *)problem asked:(double *)asked news:(BOOL *)news {
    NSTimeInterval now = _clock(); NSInteger out = 0; NSMutableArray *late = [NSMutableArray array];
    for (SovPacked *v in _trip.videos) {
        if (v.state != SovPackedAsked) continue;
        double bytes = [_shelf there:v.item];
        if (bytes > 0) { v.state = SovPackedThere; v.bytes = bytes; *news = YES; continue; }
        if (problem) v.asked = now;                          // nothing can arrive now, so nobody is late
        else if (now - v.asked > kPatience) { v.state = SovPackedFailed; [late addObject:v]; *news = YES; continue; }
        *asked += v.stay; out++;
    }
    [self p_give:late];
    return out;
}

- (void)tick {
    if (_trip.always) { [self p_quietly]; return; }
    if (self.state != SovPackBusy) { [self p_rest]; return; }
    NSTimeInterval now = _clock();
    double asked = 0; BOOL news = NO;
    NSInteger network = [_shelf network];
    NSString *problem = [_shelf problem] ?: network == 0 ? @"Waiting for internet" : network == 2 && !_cellular ? @"Waiting for Wi-Fi" : [_shelf room] < kRoom ? @"Your phone is almost full" : nil;
    NSInteger out = [self p_arrivals:problem asked:&asked news:&news];
    double wanted = _trip.hours * 3600 * kMore, ready = _trip.ready;
    if (news) [_shelf order];
    if (!out && (ready >= wanted || (_dry >= kDry && !_asking))) { [self p_end]; if (_trip.there) [self p_say:[NSString stringWithFormat:@"You\u2019re ready to fly with %@ of videos.", SovPackTime(ready)]]; return; }
    BOOL changed = ![problem ?: @"" isEqual:_waiting ?: @""];
    _waiting = problem;
    if (!problem) {
        if (out) [_shelf push:3];
        if (!_asking && ready + asked < wanted && out < kAtOnce && now - _lastAsk >= kPause && _dry < kDry) [self p_ask];
    } else _began += 1;
    // From what has come so far, once there is something to go by.
    double took = now - _began, had = ready - _had;
    _secondsToGo = problem || took < 12 || had <= 0 ? -1 : MAX(wanted - ready, 0) * took / had;
    if (news) [self p_save];
    if (news || changed || out) [self p_tell];
}

- (void)p_ask {
    _asking = YES; _asks++;
    NSUInteger turn = _turn;
    [_shelf ask:^(NSArray *models, NSString *problem) {
        if (turn != self->_turn) return;
        self->_lastAsk = self->_clock();
        NSMutableArray *items = [NSMutableArray array];
        for (id m in models) { NSString *i = sovString(m, @"itemID"); if (i) [items addObject:i]; }
        if (!items.count) { self->_asking = NO; self->_dry++; [self p_putAll:@[]]; return; }
        sovSeenAmong(items, ^(NSSet<NSString *> *seen) {
            if (turn != self->_turn) return;
            void (^put)(NSArray *) = ^(NSArray *chosen) {
                if (turn != self->_turn) return;
                self->_asking = NO;
                self->_dry = [self p_putAll:chosen] ? 0 : self->_dry + 1;
            };
            NSArray *good = [self p_good:models seen:seen];
            if (self->_asks < 6) [SovereignInspector log:[NSString stringWithFormat:@"pack: %lu came, %lu seen before, %lu good", (unsigned long)models.count, (unsigned long)seen.count, (unsigned long)good.count]];
            if (good.count) [self->_shelf full:good then:put]; else put(good);
        });
    }];
}

// The best first, without the last quarter.
- (NSArray *)p_good:(NSArray *)models seen:(NSSet *)seen {
    NSMutableArray<NSArray *> *good = [NSMutableArray array];
    for (id m in models) {
        if ([seen containsObject:sovString(m, @"itemID") ?: @""] || ![self p_fits:m] || [SovereignFeedFilter ruleBlocking:m]) continue;
        double worth = [SovereignGood worthOf:m taste:SovereignGood.shared.taste why:nil], length = sovInteger(sovValue(m, @"video"), @"duration") / 1000.0;
        if (worth < 0) continue;                             // it sells something
        // What will be watched of it counts, and what has to be carried for that.
        [good addObject:@[m, @(worth + 0.25 * MIN([_pace stayFor:length] / MAX(length, 1), 1))]];
    }
    [good sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    if (good.count >= 8) [good removeObjectsInRange:NSMakeRange(good.count - good.count / 4, good.count / 4)];
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray *g in good) [out addObject:g[0]];
    return out;
}

// Two of them, then one that was kept, two more, then one of your people.
- (NSInteger)p_putAll:(NSArray *)models {
    NSMutableArray *good = [models mutableCopy];
    NSInteger put = 0, turn = 0;
    while (good.count || (!models.count && (_later.count || _people.count))) {
        NSMutableArray *side = turn % 6 == 2 ? _later : turn % 6 == 5 ? _people : nil;
        turn++;
        id m = nil; NSString *from = !side ? @"foryou" : side == _later ? @"later" : @"people";
        if (side) { m = side.firstObject; if (m) [side removeObjectAtIndex:0]; if (m && ![self p_fits:m]) m = nil; }
        else if (good.count) { m = good.firstObject; [good removeObjectAtIndex:0]; if (![self p_fits:m]) m = nil; }      // twice in one answer
        if (m && [self p_put:m from:from]) put++;
        if (turn > 400) break;
    }
    if (put) [self p_save];
    return put;
}

- (BOOL)p_fits:(id)model {
    NSString *item = sovString(model, @"itemID");
    double length = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0;
    return item && sovIsVideo(model) && !sovIsLive(model) && !sovValue(model, @"photoAlbum") && length >= kShortest && length <= kLongest && ![_trip video:item] && ![_shelf has:item];
}

- (BOOL)p_put:(id)model from:(NSString *)from {
    SovPacked *v = [SovPacked new];
    v.item = sovString(model, @"itemID"); v.from = from;
    v.who = sovString(sovValue(model, @"author"), @"customID"); v.words = sovString(model, @"descriptionString");
    v.length = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0;
    v.stay = [from isEqual:@"foryou"] ? [_pace stayFor:v.length] : MAX([_pace stayFor:v.length], v.length * 0.7);     // chosen by hand
    v.asked = v.at = _clock();
    [_trip.videos addObject:v];
    [self p_tellThreads];                                    // TikTok asks for its rank while it stores it
    v.bytes = [_shelf put:model];
    if (v.bytes > 0) { v.said = [_shelf packed:model]; return YES; }
    [_trip.videos removeObject:v]; [self p_tellThreads];
    return NO;
}

#pragma mark Later

- (void)look {
    if (!_trip) return;
    BOOL news = NO;
    for (SovPacked *v in _trip.videos) {
        if (v.state == SovPackedFailed) continue;
        if (v.state == SovPackedAsked) {                     // it was still on its way when there were enough
            double bytes = _trip.done ? [_shelf there:v.item] : 0;
            if (bytes > 0) { v.state = SovPackedThere; v.bytes = bytes; news = YES; }
            else if (_trip.done && ![_shelf has:v.item]) { v.state = SovPackedFailed; news = YES; }
            continue;
        }
        if (!v.watched && [_shelf watched:v.item]) v.watched = news = YES;
        if (!v.watched && ![_shelf has:v.item]) { v.state = SovPackedFailed; news = YES; }         // its maker took it down
    }
    if (news) { [self p_save]; [self p_tell]; }
    [self shown:nil];
}

- (void)shown:(NSString *)item {
    if (!_trip) return;
    SovPacked *v = item ? [_trip video:item] : nil;
    BOOL news = v && !v.watched; if (v) v.watched = YES;
    NSInteger network = [_shelf network];
    NSDate *now = [NSDate dateWithTimeIntervalSince1970:_clock()];
    if (_trip.always) {                                      // no takeoff and no landing, only how much is left
        if ((network == 0) != (_trip.left != nil)) { _trip.left = network == 0 ? now : nil; news = YES; }
        if (news) { [self p_save]; [self p_tell]; }
        return;
    }
    if (_trip.done && network == 0 && !_trip.left) { _trip.left = now; news = YES; }
    if (_trip.left && !_trip.landed && network > 0 && [now timeIntervalSinceDate:_trip.left] > 1800) { _trip.landed = now; news = YES; }
    else if (_trip.left && !_trip.landed && network > 0) { _trip.left = nil; news = YES; }          // a tunnel, not a flight
    if (news) { [self p_save]; [self p_tell]; }
}

- (NSString *)left { return _trip.left && !_trip.landed && _trip.there ? [SovPackTime(_trip.secondsLeft) stringByAppendingString:@" left"] : nil; }

// One line over the feed: it is packed, or welcome back.
- (void)p_say:(NSString *)words {
    UIViewController *feed = SovereignSession.shared.feedInFront;
    if (!feed || feed.view.window.rootViewController.presentedViewController || SovereignCalm.shared.line) return;
    __weak UIViewController *page = feed;
    [SovereignCalm.shared say:words buttons:@[@"Show me", @"Later"] for:10 picked:^(NSInteger i) { if (i == 0 && page) [SovPackScreen presentFrom:page]; }];
}
- (void)p_cameBack:(NSString *)item {
    if (!_trip) { [self tend]; return; }
    BOOL wasLanded = _trip.landed != nil;
    if (item) [self shown:item]; else [self look];
    [self tend];
    if (!wasLanded && _trip.landed) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (self->_trip.landed) [self p_say:[NSString stringWithFormat:@"Welcome back. You still have %@ of videos from your flight.", SovPackBytes(self->_trip.bytes)]];
    });
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kAlways: @YES}];
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
    void (^look)(NSNotification *) = ^(NSNotification *n) { [SovereignPack.shared p_cameBack:sovString(n.userInfo[@"model"], @"itemID")]; };
    [c addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:look];
    [c addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:look];
    [SovereignHub addAction:@"Pack for a flight" symbol:@"airplane" order:47 visible:^BOOL { return YES; } handler:^(id model, UIViewController *from) { [SovPackScreen presentFrom:from]; }];
    [SovereignRegistry addSection:@"Come back to this video" rows:@[
        @{@"key": kAlways, @"title": @"Keep playing offline", @"detail": @"Keeps two hours of good videos on your phone and updates them on Wi-Fi while you watch. If you lose your connection, you can keep watching.", @"was": @"offline always ready subway tunnel"},
        @{@"title": @"Pack for a flight", @"detail": @"Saves hours of good videos that you can watch without a connection.", @"was": @"offline download airplane mode plane travel", @"action": ^(UIViewController *from) { [SovPackScreen presentFrom:from]; }},
    ]];
    if (SovereignPack.shared.state == SovPackBusy) dispatch_async(dispatch_get_main_queue(), ^{ [SovereignPack.shared p_run]; });    // TikTok was closed in the middle of it
}
@end
