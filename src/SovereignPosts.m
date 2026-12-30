#import "SovereignPosts.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignJournal.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>

static const NSTimeInterval kPause = 1;            // between two questions
static const NSTimeInterval kKeep = 10 * 60;       // an answer is good for this long
static const NSTimeInterval kGiveUp = 20;
static const NSInteger kPerHour = 60, kPage = 20;
static const NSUInteger kPages = 6;                // answers kept
static NSString *const kPost = @"/aweme/v1/aweme/post/", *const kLocate = @"/aweme/v1/post/locate/",
                *const kPlaylist = @"/tiktok/v1/mix/videos/", *const kNumbers = @"ids";

void sovSeenAmong(NSArray<NSString *> *items, void (^then)(NSSet<NSString *> *)) {
    if (!items.count || ![SovereignJournal isOn]) { then([NSSet set]); return; }
    static const NSUInteger kAtOnce = 40;              // always the same question, so it is prepared once
    static NSString *sql;
    if (!sql) sql = [NSString stringWithFormat:@"SELECT item FROM video WHERE seen IS NOT NULL AND item IN (%@)", [@"" stringByPaddingToLength:kAtOnce * 2 - 1 withString:@"?," startingAtIndex:0]];
    NSMutableSet *seen = [NSMutableSet set];
    __block NSUInteger left = (items.count + kAtOnce - 1) / kAtOnce;
    for (NSUInteger at = 0; at < items.count; at += kAtOnce) {
        NSMutableArray *some = [[items subarrayWithRange:NSMakeRange(at, MIN(kAtOnce, items.count - at))] mutableCopy];
        while (some.count < kAtOnce) [some addObject:@""];
        [SovereignJournal.shared ask:sql with:some then:^(NSArray<NSArray *> *rows) {
            for (NSArray *r in rows) if ([r.firstObject isKindOfClass:[NSString class]]) [seen addObject:r.firstObject];
            if (--left == 0) then(seen);
        }];
    }
}

@implementation SovereignPosts {
    NSMutableArray<NSDictionary *> *_waiting;      // @{@"key", @"path", @"uid", @"params", @"done"}
    NSMutableDictionary<NSString *, NSDictionary *> *_kept;    // @{@"at", @"posts", @"next"}
    NSMutableArray<NSNumber *> *_asked;            // when, in the last hour
    NSUInteger _turn, _stops;                      // the question that is out; how often everything was dropped
    BOOL _out, _soon;
    NSTimeInterval _last;
}

+ (instancetype)shared {
    static SovereignPosts *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

static void sovSend(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *));

- (instancetype)init {
    if ((self = [super init])) {
        _waiting = [NSMutableArray array];
        NSMutableDictionary *kept = _kept = [NSMutableDictionary dictionary];
        _asked = [NSMutableArray array];
        _pause = kPause;
        _last = -1000;
        _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(NSNotification *n) { [kept removeAllObjects]; }];
        _send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) { sovSend(path, uid, params, answer); };
    }
    return self;
}

- (BOOL)busy { return _out || _waiting.count > 0; }

#pragma mark - The questions

- (void)pageOf:(NSString *)uid before:(id)cursor then:(SovPostsDone)done {
    [self p_ask:kPost of:uid params:@{@"max_cursor": cursor ?: @0, @"min_cursor": @0, @"count": @(kPage), @"sort_type": @0, @"reverse": @"false"} then:done];
}
// TikTok fills the gap above a post like this: oldest first, from min_cursor on.
- (void)of:(NSString *)uid after:(double)seconds then:(SovPostsDone)done {
    [self p_ask:kPost of:uid params:@{@"min_cursor": @((long long)(seconds * 1000)), @"max_cursor": @((long long)(NSDate.date.timeIntervalSince1970 / 600) * 600000 + 600000),
                                      @"count": @(kPage), @"sort_type": @0, @"reverse": @"true"} then:done];
}
- (void)around:(NSString *)item of:(NSString *)uid then:(SovPostsDone)done {
    if (!item.length) { done(@[], nil, @"This isn\u2019t a video."); return; }
    [self p_ask:kLocate of:uid params:@{@"locate_item_id": item, @"max_cursor": @0, @"before_count": @10, @"after_count": @10, @"sort_type": @0, @"locate_new_style": @NO} then:done];
}
- (void)playlist:(NSString *)playlist of:(NSString *)uid from:(NSInteger)place then:(SovPostsDone)done {
    if (!playlist.length) { done(@[], nil, @"This isn\u2019t a playlist."); return; }
    [self p_ask:kPlaylist of:uid params:@{@"mix_id": playlist, @"cursor": @(MAX(place, 0)), @"count": @(kPage), @"pull_type": place > 0 ? @3 : @1} then:done];
}
- (void)videos:(NSArray<NSString *> *)items then:(SovPostsDone)done {
    if (!items.count) { done(@[], nil, nil); return; }
    if (items.count > kPage) items = [items subarrayWithRange:NSMakeRange(0, kPage)];
    // Whatever order they come back in, they are handed on in the order they were asked for.
    [self p_ask:kNumbers of:nil params:@{@"ids": items} then:^(NSArray *posts, id next, NSString *problem) {
        NSMutableDictionary *by = [NSMutableDictionary dictionary];
        for (id m in posts) { NSString *i = sovString(m, @"itemID"); if (i) by[i] = m; }
        NSMutableArray *out = [NSMutableArray array];
        for (NSString *i in items) if (by[i]) [out addObject:by[i]];
        done(out, nil, problem);
    }];
}

- (void)p_ask:(NSString *)path of:(NSString *)uid params:(NSDictionary *)params then:(SovPostsDone)done {
    if (!uid.length && path != kNumbers) { done(@[], nil, @"TikTok didn\u2019t say who made this video."); return; }
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:path, uid, nil];
    for (NSString *k in [params.allKeys sortedArrayUsingSelector:@selector(compare:)]) [parts addObject:[NSString stringWithFormat:@"%@=%@", k, params[k]]];
    [_waiting addObject:@{@"key": [parts componentsJoinedByString:@"&"], @"path": path, @"uid": uid ?: @"", @"params": params, @"done": [done copy]}];
    [self p_next];
}

- (void)stop {
    [_waiting removeAllObjects];
    _turn++;                                        // the one that is out answers to nobody
    _stops++;
    _out = NO;
}

#pragma mark - One at a time

- (void)p_next {
    if (_out || _soon || !_waiting.count) return;
    NSDictionary *q = _waiting.firstObject;
    NSTimeInterval now = self.clock();
    NSDictionary *old = _kept[q[@"key"]];
    if (old && now - [old[@"at"] doubleValue] < kKeep) {
        [_waiting removeObjectAtIndex:0];
        NSUInteger stops = _stops;
        dispatch_async(dispatch_get_main_queue(), ^{      // never before the asker has returned
            if (stops == self->_stops) ((SovPostsDone)q[@"done"])(old[@"posts"], old[@"next"], nil);
            [self p_next];
        });
        return;
    }
    double wait = self.pause - (now - _last);
    if (wait > 0) {
        _soon = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ self->_soon = NO; [self p_next]; });
        return;
    }
    [_waiting removeObjectAtIndex:0];
    while (_asked.count && now - _asked.firstObject.doubleValue > 3600) [_asked removeObjectAtIndex:0];
    if ((NSInteger)_asked.count >= kPerHour) {
        NSInteger minutes = MAX(1, (NSInteger)ceil((3600 - (now - _asked.firstObject.doubleValue)) / 60));
        dispatch_async(dispatch_get_main_queue(), ^{
            ((SovPostsDone)q[@"done"])(@[], nil, [NSString stringWithFormat:@"Sovereign only checks with TikTok %ld times an hour. Try again in %ld min.", (long)kPerHour, (long)minutes]);
            [self p_next];
        });
        return;
    }
    [_asked addObject:@(now)];
    _last = now;
    _out = YES;
    NSUInteger turn = ++_turn;
    void (^answer)(NSArray *, id, NSString *) = ^(NSArray *posts, id next, NSString *problem) {
        dispatch_block_t take = ^{
            if (turn != self->_turn || !self->_out) return;     // stopped, answered twice, or too late
            self->_out = NO;
            self->_last = self.clock();
            NSArray *clean = [SovereignPosts p_clean:posts];
            if (!problem) [self p_keep:q[@"key"] posts:clean next:next];
            ((SovPostsDone)q[@"done"])(clean, next, problem);
            [self p_next];
        };
        if (NSThread.isMainThread) take(); else dispatch_async(dispatch_get_main_queue(), take);
    };
    self.send(q[@"path"], q[@"uid"], q[@"params"], answer);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kGiveUp * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ answer(@[], nil, @"TikTok didn\u2019t answer."); });
}

- (void)p_keep:(NSString *)key posts:(NSArray *)posts next:(id)next {
    NSTimeInterval now = self.clock();
    for (NSString *k in _kept.allKeys) if (now - [_kept[k][@"at"] doubleValue] >= kKeep) [_kept removeObjectForKey:k];
    while (_kept.count >= kPages) {                 // a page is twenty of TikTok's large objects
        NSString *oldest = _kept.allKeys.firstObject;
        for (NSString *k in _kept) if ([_kept[k][@"at"] doubleValue] < [_kept[oldest][@"at"] doubleValue]) oldest = k;
        [_kept removeObjectForKey:oldest];
    }
    NSMutableDictionary *entry = [@{@"at": @(now), @"posts": posts} mutableCopy];
    entry[@"next"] = next;
    _kept[key] = entry;
}

// Videos and photo posts only. A profile's list also holds a story, a draft, a LIVE.
+ (NSArray *)p_clean:(NSArray *)posts {
    NSMutableArray *out = [NSMutableArray array];
    if (![posts isKindOfClass:[NSArray class]]) return out;
    for (id m in posts) if (sovIsVideo(m) && !sovIsLive(m) && !sovBool(sovValue(m, @"status"), @"deleted")) [out addObject:m];
    return out;
}

#pragma mark - TikTok

static BOOL sovCan(Class c, NSString *sel) { return c && [c respondsToSelector:NSSelectorFromString(sel)]; }

+ (void)knows:(NSString *)uid asLongName:(NSString *)sec {
    //   +[AWEUidTransform recordSecUidWithUid:withSecUid:]   ran 261 times on the phone
    Class c = NSClassFromString(@"AWEUidTransform");
    SEL sel = NSSelectorFromString(@"recordSecUidWithUid:withSecUid:");
    if (uid.length && sec.length && [c respondsToSelector:sel]) ((void (*)(id, SEL, id, id))objc_msgSend)(c, sel, uid, sec);
}

static NSString *sovProblem(NSError *error) {
    if (!error) return nil;
    [SovereignInspector logOnce:[NSString stringWithFormat:@"posts: %@ %ld", error.domain, (long)error.code]];
    return [error.domain isEqual:NSURLErrorDomain] ? @"No connection to TikTok." : @"TikTok didn\u2019t answer.";
}

// 48.3.0, read in the binary:
//   +[AWEUserPostsDataManager requestPostWorkURL]          @16@0:8     https:// + API_HOST + requestAPIString
//   +[AWEUserPostsDataManager requestAPIString]            @16@0:8     /aweme/v1/aweme/post/
//   +[AWEUserPostsDataManager commonParamsWithUserID:]     @24@0:8@16  user_id, sec_user_id and the switches TikTok sends
//   +[AWEUserPostsDataManager getExpectedSizeInfo]         @16@0:8     how large the covers should be
//   +[AWENetworkService getWithURLString:params:modelClass:completion:]  @48@0:8@16@24#32@?40   block: (id model, NSError *)
//   +[AWEAwemeManager requestAwemeItemsWithIDs:completion:]  v32@0:8@16@?24   the numbers as one string, with commas;
//                                                              block: (AWEAwemeMultiResponseModel *, NSError *)
static void sovSend(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) {
    NSString *const changed = @"This doesn\u2019t work in this version of TikTok.";
    if (path == kNumbers) {
        Class manager = NSClassFromString(@"AWEAwemeManager");
        SEL sel = NSSelectorFromString(@"requestAwemeItemsWithIDs:completion:");
        if (![manager respondsToSelector:sel]) { answer(@[], nil, changed); return; }
        void (^got)(id, NSError *) = ^(id model, NSError *error) {
            NSArray *list = sovValue(model, @"awemeList");
            answer(list, nil, [list isKindOfClass:[NSArray class]] && list.count ? nil : sovProblem(error));
        };
        ((void (*)(id, SEL, id, id))objc_msgSend)(manager, sel, [params[@"ids"] componentsJoinedByString:@","], got);
        return;
    }
    Class posts = NSClassFromString(@"AWEUserPostsDataManager"), net = NSClassFromString(@"AWENetworkService");
    Class model = NSClassFromString(path == kPost ? @"AWEUserPostsResponseModel" : path == kLocate ? @"TTKUserQuickLocatePostsResponseModel" : @"TikTokPlayListVideosListResponseModel");
    SEL get = NSSelectorFromString(@"getWithURLString:params:modelClass:completion:");
    if (!model || ![net respondsToSelector:get] || !sovCan(posts, @"requestPostWorkURL") || !sovCan(posts, @"requestAPIString") || !sovCan(posts, @"commonParamsWithUserID:")) { answer(@[], nil, changed); return; }
    id (*ask)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
    NSString *url = ask(posts, NSSelectorFromString(@"requestPostWorkURL")), *tail = ask(posts, NSSelectorFromString(@"requestAPIString"));
    if (![url isKindOfClass:[NSString class]] || ![tail isKindOfClass:[NSString class]] || ![url hasPrefix:@"https://"] || ![url hasSuffix:tail]) { answer(@[], nil, changed); return; }
    url = [[url substringToIndex:url.length - tail.length] stringByAppendingString:path];

    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    if (path == kPlaylist) all[@"uid"] = uid;
    else {
        id common = ((id (*)(id, SEL, id))objc_msgSend)(posts, NSSelectorFromString(@"commonParamsWithUserID:"), uid);
        if ([common isKindOfClass:[NSDictionary class]]) [all addEntriesFromDictionary:common];
        id size = sovCan(posts, @"getExpectedSizeInfo") ? ask(posts, NSSelectorFromString(@"getExpectedSizeInfo")) : nil;
        if ([size isKindOfClass:[NSDictionary class]]) [all addEntriesFromDictionary:size];
    }
    [all addEntriesFromDictionary:params];
    void (^got)(id, NSError *) = ^(id page, NSError *error) {
        if (error || !page) { answer(@[], nil, sovProblem(error) ?: @"TikTok didn\u2019t answer."); return; }
        BOOL more = sovBool(page, @"hasMore");
        answer(sovValue(page, @"awemes") ?: @[], more ? sovValue(page, @"maxCursor") : nil, nil);
    };
    ((id (*)(id, SEL, id, id, Class, id))objc_msgSend)(net, get, url, all, model, got);
}
@end
