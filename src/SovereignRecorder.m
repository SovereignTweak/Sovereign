#import "SovereignRecorder.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignJournal.h"
#import "SovereignManager.h"
#import "Settings/SovHomeHealth.h"
#import <objc/runtime.h>

static const unsigned long long kMaxBytes = 25 * 1024 * 1024;

@interface SovereignRecorder ()
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) NSMutableSet<NSString *> *listed;   // queue only
@property (nonatomic, assign) BOOL started;
@end

@implementation SovereignRecorder

+ (instancetype)shared {
    static SovereignRecorder *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        r = [SovereignRecorder new];
        r.queue = dispatch_queue_create("tweak.sovereign.recorder", DISPATCH_QUEUE_SERIAL);
        r.listed = [NSMutableSet set];
    });
    return r;
}

+ (BOOL)isOn { return [SovereignManager on:@"sov_recorder"]; }

+ (void)install {
    [SovereignHub addAction:@"Report a missed ad" symbol:@"flag" order:15 visible:^BOOL { return [SovereignRecorder isOn]; } handler:^(id model, UIViewController *from) {
        if (!model) return;
        [[SovereignRecorder shared] report:model];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        sovJournalToast(@"Noted", from.view, nil);
    }];
    [SovereignRegistry addSection:@"Feed recorder" rows:@[
        @{@"key": @"sov_recorder", @"title": @"Record the feed",
          @"detail": @"Writes down what TikTok says about each video, and adds \"Report a missed ad\" to the menu."},
        @{@"title": @"Export recording", @"detail": @"Share the log, for example with AirDrop.",
          @"action": ^(UIViewController *from) { [[SovereignRecorder shared] exportFrom:from]; }, @"style": @"plain"},
        @{@"title": @"Erase recording", @"detail": @"Deletes the log from this phone.", @"style": @"destructive",
          @"action": ^(UIViewController *from) {
              UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Erase the recording?" message:@"Deletes the log from this phone. This can't be undone." preferredStyle:UIAlertControllerStyleAlert];
              [a addAction:[UIAlertAction actionWithTitle:@"Erase" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
                  [[SovereignRecorder shared] erase];
                  sovJournalToast(@"Recording erased", from.view, nil);
              }]];
              [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
              [from presentViewController:a animated:YES completion:nil];
          }},
    ]];
}

- (NSString *)path {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"Sovereign"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"feed-recording.jsonl"];
}

#pragma mark - Turning a model into JSON

// Anything JSON can hold, clipped; nested TikTok models one level at a time.
static id sovPlain(id v, NSInteger depth) {
    if (!v || v == (id)[NSNull null]) return nil;
    if ([v isKindOfClass:[NSNumber class]]) {
        double d = [v doubleValue];
        return isfinite(d) ? v : nil;
    }
    if ([v isKindOfClass:[NSString class]]) return [v length] > 1500 ? [v substringToIndex:1500] : v;
    if ([v isKindOfClass:[NSURL class]]) return [v absoluteString];
    if (depth <= 0) return NSStringFromClass([v class]);
    if ([v isKindOfClass:[NSArray class]]) {
        NSMutableArray *a = [NSMutableArray array];
        for (id x in (NSArray *)v) {
            id p = sovPlain(x, depth - 1);
            if (p) [a addObject:p];
            if (a.count >= 12) break;
        }
        return a;
    }
    if ([v isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(id k, id x, BOOL *stop) {
            id p = sovPlain(x, depth - 1);
            if (p && [k isKindOfClass:[NSString class]]) d[k] = p;
        }];
        return d;
    }
    return nil;
}

// Every property that is stored in an ivar. Computed ones are skipped: calling a
// getter that does work, on a model TikTok is still using, is asking for trouble.
static NSDictionary *sovStored(id obj, NSInteger depth) {
    if (!obj) return nil;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (Class c = [obj class]; c && c != [NSObject class] && ![NSStringFromClass(c) hasPrefix:@"MTL"]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        objc_property_t *props = class_copyPropertyList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            char *ivar = property_copyAttributeValue(props[i], "V");
            if (!ivar) continue;
            free(ivar);
            NSString *key = @(property_getName(props[i]));
            id v = sovValue(obj, key);
            if (!v) continue;
            id p = sovPlain(v, depth);
            if (!p && depth > 0) p = sovStored(v, depth - 1);
            BOOL dull = !p || ([p isKindOfClass:[NSNumber class]] && [p doubleValue] == 0) ||
                        ([p respondsToSelector:@selector(count)] && [p count] == 0) ||
                        ([p isKindOfClass:[NSString class]] && [p length] == 0);
            if (!dull) out[key] = p;
        }
        free(props);
    }
    return out;
}

// The parts of a LIVE's room that could say it sells something, wherever they sit.
static void sovShopParts(id json, NSString *path, int depth, NSMutableDictionary *into) {
    if (depth > 4 || into.count > 60 || ![json isKindOfClass:[NSDictionary class]]) return;
    [(NSDictionary *)json enumerateKeysAndObjectsUsingBlock:^(NSString *k, id v, BOOL *stop) {
        if (![k isKindOfClass:[NSString class]]) return;
        NSString *at = path.length ? [NSString stringWithFormat:@"%@.%@", path, k] : k;
        BOOL named = [k rangeOfString:@"commerce|ecom|goods|shop|product|pseudo|^is_ad$|^ad_|^title$|display_id|room_tag|hashtag" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].length > 0;
        if (named) { id p = sovPlain(v, 3); if (p) into[at] = p; }
        else sovShopParts(v, at, depth + 1, into);
    }];
}

- (NSMutableDictionary *)describe:(id)m full:(BOOL)full {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = sovString(m, @"itemID");
    if (![m isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) {
        d[@"class"] = NSStringFromClass([m class]);
        return d;
    }
    d[@"caption"] = sovPlain(sovValue(m, @"descriptionString"), 1);
    d[@"by"] = sovString(sovValue(m, @"author"), @"customID");
    NSMutableArray *on = [NSMutableArray array];
    for (NSString *k in @[@"isAds", @"isSoftAds", @"hasAd", @"isPaidContent", @"isAdsOrPseudoAds", @"isVSA", @"hasVSAData", @"isBiddingAdVideo", @"isCPCAd"]) {
        if (sovBool(m, k)) [on addObject:k];
    }
    d[@"flags"] = on;
    d[@"everAdvertised"] = sovPlain(sovValue(m, @"hasEverAdvertised"), 1);
    d[@"commerceString"] = sovPlain(sovValue(m, @"commercialVideoInfoString"), 1);
    d[@"commerce"] = sovStored(sovValue(m, @"commerceModel"), full ? 3 : 1);
    d[@"anchorExtras"] = sovStored(sovValue(m, @"i18nAnchorsExtras"), 2);
    d[@"promoteTag"] = sovStored(sovValue(m, @"promoteTagInfo"), 1);
    d[@"boostTag"] = sovStored(sovValue(m, @"boostTagInfo"), 1);
    d[@"adInfo"] = sovValue(m, @"originAdInfo") ? (full ? sovStored(sovValue(m, @"originAdInfo"), 1) : @{@"present": @YES}) : nil;
    for (NSArray *pair in @[@[@"anchors", @"i18nAnchors"], @[@"boost", @"boostInfo"], @[@"declarations", @"declarationInfos"]]) {
        NSMutableArray *list = [NSMutableArray array];
        id src = sovValue(m, pair[1]);
        if ([src isKindOfClass:[NSArray class]]) for (id x in (NSArray *)src) {
            NSDictionary *s = sovStored(x, 1);
            if (s.count) [list addObject:s];
        }
        if (list.count) d[pair[0]] = list;
    }
    if (sovIsLive(m)) {
        NSMutableDictionary *live = [NSMutableDictionary dictionary];
        live[@"type"] = @(sovInteger(m, @"awemeType"));
        live[@"hasProducts"] = @(sovBool(m, @"isLiveHasProducts"));
        for (NSString *k in @[@"cellRoom", @"liveRoomRawData", @"rawDataRoomModel", @"room"]) {
            id x = sovValue(m, k);
            if (x) live[k] = NSStringFromClass([x class]);
        }
        NSString *room = sovLiveRoom(m);
        live[@"roomLength"] = @(room.length);
        id json = room ? [NSJSONSerialization JSONObjectWithData:[room dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
        NSMutableDictionary *parts = [NSMutableDictionary dictionary];
        sovShopParts(json, @"", 0, parts);
        live[@"parts"] = parts;
        if ([json isKindOfClass:[NSDictionary class]] && full) live[@"keys"] = [json allKeys];
        d[@"live"] = live;
    }
    SovereignVerdict *v = [SovereignVerdict verdictForModel:m];
    d[@"verdict"] = @{@"is": v.headline ?: @"", @"signals": @(v.signals), @"drop": @(v.shouldDrop), @"why": v.reasons ?: @[]};
    if (full) {
        d[@"music"] = sovString(sovValue(m, @"music"), @"musicName");
        d[@"stats"] = sovStored(sovValue(m, @"statistics"), 0);
        // Names only, with a clipped value for the simple ones: enough to spot a
        // field nobody has looked at yet.
        NSMutableDictionary *rest = [sovStored(m, 0) mutableCopy];
        [rest removeObjectsForKeys:@[@"video", @"music", @"author", @"shareInfo", @"shareURL", @"descriptionString"]];
        d[@"everything"] = rest;
    }
    return d;
}

#pragma mark - Writing

- (void)write:(NSDictionary *)event {
    NSMutableDictionary *e = [event mutableCopy];
    e[@"t"] = @((long long)([NSDate date].timeIntervalSince1970 * 1000));
    dispatch_async(self.queue, ^{
        NSData *json = [NSJSONSerialization isValidJSONObject:e] ? [NSJSONSerialization dataWithJSONObject:e options:0 error:nil] : nil;
        if (!json) {
            [SovereignInspector logOnce:[@"recorder could not encode: " stringByAppendingString:[e[@"event"] description]]];
            return;
        }
        NSString *path = [self path];
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([[fm attributesOfItemAtPath:path error:nil] fileSize] > kMaxBytes) {
            NSString *old = [path stringByAppendingString:@".old"];
            [fm removeItemAtPath:old error:nil];
            [fm moveItemAtPath:path toPath:old error:nil];
        }
        if (![fm fileExistsAtPath:path]) [fm createFileAtPath:path contents:nil attributes:nil];
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
        [h seekToEndOfFile];
        [h writeData:json];
        [h writeData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]];
        [h closeFile];
    });
}

- (void)noteList:(NSArray *)list where:(NSString *)where {
    if (![SovereignRecorder isOn] || ![list isKindOfClass:[NSArray class]]) return;
    NSMutableArray *ids = [NSMutableArray array];
    for (id m in list) {
        NSDictionary *d = [self describe:m full:NO];
        NSString *key = d[@"id"];
        [ids addObject:key ?: (d[@"class"] ?: @"?")];
        if (!key) continue;
        dispatch_async(self.queue, ^{
            if ([self.listed containsObject:key]) return;
            [self.listed addObject:key];
            [self write:@{@"event": @"video", @"video": d}];
        });
    }
    [self write:@{@"event": @"page", @"where": where ?: @"", @"ids": ids}];
}

- (void)start {
    if (self.started) return;
    self.started = YES;
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:self selector:@selector(blocked:) name:SovVideoBlockedNotification object:nil];
    NSBundle *app = [NSBundle mainBundle];
    [self write:@{@"event": @"launch", @"app": [app objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
                  @"ios": UIDevice.currentDevice.systemVersion}];
}

- (void)shown:(NSNotification *)n {
    if (![SovereignRecorder isOn]) return;
    [self write:@{@"event": @"shown", @"forYou": n.userInfo[@"forYou"] ?: @NO, @"video": [self describe:n.userInfo[@"model"] full:NO]}];
}

- (void)blocked:(NSNotification *)n {
    if (![SovereignRecorder isOn]) return;
    [self write:@{@"event": @"blocked", @"where": n.userInfo[@"where"] ?: @"", @"rule": n.userInfo[@"rule"] ?: @"", @"video": [self describe:n.userInfo[@"model"] full:NO]}];
}

- (void)report:(id)model { [self write:@{@"event": @"flagged", @"video": [self describe:model full:YES]}]; }

#pragma mark - Export

- (void)exportFrom:(UIViewController *)presenter {
    // What this phone's TikTok has and lacks, next to what it did.
    [self write:@{@"event": @"health", @"report": [[SovHomeHealth check] report] ?: @""}];
    [self write:@{@"event": @"inspector", @"log": [SovereignInspector dump] ?: @""}];
    dispatch_async(self.queue, ^{
        NSString *path = [self path];
        NSMutableArray *files = [NSMutableArray array];
        for (NSString *p in @[path, [path stringByAppendingString:@".old"]]) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:p]) [files addObject:[NSURL fileURLWithPath:p]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:files applicationActivities:nil];
            sheet.popoverPresentationController.sourceView = presenter.view;
            sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), 140, 1, 1);
            [presenter presentViewController:sheet animated:YES completion:nil];
        });
    });
}

- (void)erase {
    dispatch_async(self.queue, ^{
        NSString *path = [self path];
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:[path stringByAppendingString:@".old"] error:nil];
        [self.listed removeAllObjects];
    });
}

@end
