#import "SovereignLog.h"
#import "SovereignCore.h"
#import "SovereignManager.h"

NSString *const SovLogOn = @"sov_trackLog";
static const NSUInteger kEntries = 1000, kDaysKept = 90, kNames = 2000;

#pragma mark - A copy that is ours

// Made on TikTok's thread, so nothing of TikTok's is kept alive, let go of on another
// thread, or read while it changes. Strings and numbers cost a retain.
static id sovPlain(id v, int depth) {
    static Class string, number, dictionary, array;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ string = NSString.class; number = NSNumber.class; dictionary = NSDictionary.class; array = NSArray.class; });
    if ([v isKindOfClass:string]) {
        if ([v length] <= 20000) return [v copy];
        return [[v substringWithRange:[v rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 20000)]] stringByAppendingString:@"\u2026"];
    }
    if ([v isKindOfClass:number]) return v;
    BOOL dict = [v isKindOfClass:dictionary];
    if (dict || [v isKindOfClass:array]) {
        NSUInteger n = [v count];
        if (!n) return dict ? @{} : @[];
        if (depth <= 0 || n > 3000) return [NSString stringWithFormat:@"(%lu values)", (unsigned long)n];
        if (!dict) {
            NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
            for (id x in (NSArray *)v) [out addObject:sovPlain(x, depth - 1)];
            return out;
        }
        NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:n];
        [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(id k, id x, BOOL *stop) {
            out[[k isKindOfClass:string] ? k : [k isKindOfClass:number] ? [k stringValue] : NSStringFromClass([k class])] = sovPlain(x, depth - 1);
        }];
        return out;
    }
    if (!v || v == (id)[NSNull null]) return @"";
    return [NSString stringWithFormat:@"(%@)", NSStringFromClass([v class])];
}
NSDictionary *SovLogCopy(id params) {
    id said = nil;
    @try { said = [params isKindOfClass:[NSDictionary class]] ? sovPlain(params, 4) : nil; }
    @catch (NSException *e) {}      // TikTok changed it on another thread meanwhile
    return [said isKindOfClass:[NSDictionary class]] ? said : @{};
}

#pragma mark - Doors

static __thread SovLogDoor *sovOpen;

static SovLogDoor *sovDoorFor(id name) {
    for (SovLogDoor *d = sovOpen; d; d = d->outer) if (d->name == name || [d->name isEqualToString:name]) return d;
    return NULL;
}
static SovereignLog *sovSwitchedOn(void) { return [SovereignLog isOn] ? [SovereignLog shared] : nil; }

BOOL SovLogEnter(SovLogDoor *door, id name) {
    if (![name isKindOfClass:[NSString class]] || sovDoorFor(name) || ![SovereignLog isOn]) return NO;
    *door = (SovLogDoor){.outer = sovOpen, .name = name, .said = NULL, .fate = SovLogDropped};
    sovOpen = door;
    return YES;
}
void SovLogLeave(SovLogDoor *door, id params) {
    sovOpen = door->outer;
    NSDictionary *said = door->said ? CFBridgingRelease(door->said) : SovLogCopy(params);
    [[SovereignLog shared] note:door->name said:said fate:door->fate when:CFAbsoluteTimeGetCurrent()];
}
void SovLogMark(id name, id params, SovLogFate fate) {
    if (![name isKindOfClass:[NSString class]]) return;
    SovLogDoor *d = sovDoorFor(name);
    if (!d) {   // came in some other way
        [sovSwitchedOn() note:name said:SovLogCopy(params) fate:fate when:CFAbsoluteTimeGetCurrent()];
    } else if (d->fate == SovLogDropped) {
        d->fate = fate;
        d->said = CFBridgingRetain(SovLogCopy(params));   // the last form it had: TikTok adds to it on the way
    }
}
void SovLogAsk(id task) {
    SovereignLog *log = sovSwitchedOn();
    if (!log) return;
    id request = sovValue(task, @"request"), url = sovValue(request, @"urlString") ?: sovValue(request, @"URL");
    if ([url isKindOfClass:[NSURL class]]) url = [url absoluteString];
    if ([url isKindOfClass:[NSString class]]) [log request:url when:CFAbsoluteTimeGetCurrent()];
}

#pragma mark - What is kept

@interface SovLogVideo ()
@property (atomic) NSInteger count;
@end
@implementation SovLogVideo
- (instancetype)initWithWho:(NSString *)who when:(NSTimeInterval)when {
    if ((self = [super init])) { _who = [who copy]; _when = [NSDate dateWithTimeIntervalSinceReferenceDate:when]; }
    return self;
}
@end

@implementation SovLogEntry
+ (instancetype)name:(NSString *)name said:(NSDictionary *)said when:(NSTimeInterval)when fate:(SovLogFate)fate video:(SovLogVideo *)video {
    SovLogEntry *e = [self new];
    e->_name = [name copy]; e->_said = said ?: @{}; e->_when = when; e->_fate = fate; e->_video = video;
    return e;
}
@end

@implementation SovLogDay
- (id)copyWithZone:(NSZone *)z {
    SovLogDay *d = [SovLogDay new];
    d.day = self.day; d.entries = self.entries; d.held = self.held; d.dropped = self.dropped; d.videos = self.videos;
    d.requests = self.requests; d.batches = self.batches; d.typical = self.typical; d.kinds = self.kinds; d.servers = self.servers;
    return d;
}
static NSArray<NSString *> *sovNumbers(void) { return @[@"entries", @"held", @"dropped", @"videos", @"requests", @"batches", @"typical"]; }
- (NSDictionary *)plist {
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:self.day ?: @"" forKey:@"day"];
    for (NSString *k in sovNumbers()) d[k] = [self valueForKey:k];
    return d;
}
+ (instancetype)from:(NSDictionary *)plist {
    if (![plist isKindOfClass:[NSDictionary class]] || ![plist[@"day"] isKindOfClass:[NSString class]]) return nil;
    SovLogDay *d = [self new];
    d.day = plist[@"day"];
    for (NSString *k in sovNumbers()) if ([plist[k] isKindOfClass:[NSNumber class]]) [d setValue:plist[k] forKey:k];
    return d;
}
@end

@interface SovLogNow ()
@property (nonatomic, strong) NSArray *entries, *days;
@property (nonatomic, strong) SovLogDay *today;
@end
@implementation SovLogNow @end

#pragma mark - Counting (everything below the line runs on its own queue)

@interface SovereignLog ()
@property (atomic) NSUInteger changes;
@end

@implementation SovereignLog {
    dispatch_queue_t _q;
    NSString *_path;
    NSMutableArray<SovLogEntry *> *_entries;                    // oldest first
    NSMutableArray<SovLogDay *> *_days;                         // oldest first, without today
    SovLogDay *_today;
    NSMutableDictionary<NSString *, NSNumber *> *_kinds, *_servers;
    NSMutableArray<NSNumber *> *_between;                       // entries from one video to the next
    SovLogVideo *_video;
    NSString *_number;                                          // of the video on screen
    NSTimeInterval _began, _ends;                               // of today
    BOOL _waiting, _arrives;                                    // _arrives: something was seen to reach the part that sends
}

+ (instancetype)shared {
    static SovereignLog *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Sovereign"];
        s = [[self alloc] initWithFile:[dir stringByAppendingPathComponent:@"log.plist"]];
    });
    return s;
}
+ (BOOL)isOn { return [SovereignManager on:SovLogOn]; }

+ (void)install {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud registerDefaults:@{SovLogOn: @YES}];
    SovereignLog *log = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:SovVideoShownNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        if (![self isOn]) return;
        id model = n.userInfo[@"model"];
        NSString *handle = sovString(sovValue(model, @"author"), @"customID");
        [log video:sovString(model, @"itemID") who:handle ? [@"@" stringByAppendingString:handle] : nil when:CFAbsoluteTimeGetCurrent()];
    }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [log saveSoon:0]; }];
    [nc addObserverForName:UIApplicationWillTerminateNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [log flush]; }];
    [nc addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [log keepLast:100]; }];
    [ud addObserver:log forKeyPath:SovLogOn options:0 context:NULL];

    [SovereignRegistry addSection:@"What TikTok logs" rows:@[
        @{@"title": @"See what TikTok logs", @"detail": @"See everything TikTok writes down about you: what you watched, for how long, and what TikTok expected you to do.",
          @"action": ^(UIViewController *from) { [SovLogScreen presentFrom:from]; }},
        @{@"key": SovLogOn, @"title": @"Keep an eye on TikTok\u2019s log", @"detail": @"Sovereign saves how much TikTok writes down about you. The details are deleted when TikTok closes.", @"keep": @YES},
    ]];
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    if (![SovereignLog isOn]) [self forgetEntries];
}

- (instancetype)initWithFile:(NSString *)path {
    if ((self = [super init])) {
        _path = [path copy];
        _q = dispatch_queue_create("tweak.sovereign.log", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
        dispatch_async(_q, ^{ [self p_open]; });
    }
    return self;
}

- (void)note:(NSString *)name said:(NSDictionary *)said fate:(SovLogFate)fate when:(NSTimeInterval)when {
    name = [name copy];
    dispatch_async(_q, ^{ [self p_note:name said:said fate:fate when:when]; });
}
- (void)request:(NSString *)address when:(NSTimeInterval)when {
    address = [address copy];
    dispatch_async(_q, ^{ [self p_request:address when:when]; });
}
- (void)video:(NSString *)number who:(NSString *)who when:(NSTimeInterval)when {
    dispatch_async(_q, ^{ [self p_video:number who:who when:when]; });
}
- (void)now:(void (^)(SovLogNow *))then {
    dispatch_async(_q, ^{
        SovLogNow *n = [self p_now];
        dispatch_async(dispatch_get_main_queue(), ^{ then(n); });
    });
}
- (SovLogNow *)nowAtOnce {
    __block SovLogNow *n;
    dispatch_sync(_q, ^{ n = [self p_now]; });
    return n;
}
- (void)keepLast:(NSUInteger)n {
    dispatch_async(_q, ^{
        if (self->_entries.count > n) [self->_entries removeObjectsInRange:NSMakeRange(0, self->_entries.count - n)];
        self.changes++;
    });
}
- (void)forgetEntries { [self keepLast:0]; }
- (void)forgetEverything {
    dispatch_async(_q, ^{
        [self->_entries removeAllObjects];
        [self->_days removeAllObjects];
        [self p_newDay:self->_today.day];
        self.changes++;
        [self p_save];
    });
}
- (void)saveSoon:(NSTimeInterval)wait {
    dispatch_async(_q, ^{ [self p_saveIn:wait]; });
}
- (void)flush { dispatch_sync(_q, ^{ [self p_save]; }); }

#pragma mark On the queue

static NSString *sovDayName(NSTimeInterval when) {
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                                                              fromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:when]];
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)c.year, (long)c.month, (long)c.day];
}

- (SovLogNow *)p_now {
    [self p_roll:CFAbsoluteTimeGetCurrent()];
    SovLogNow *n = [SovLogNow new];
    n.entries = _entries.reverseObjectEnumerator.allObjects;
    n.days = _days.reverseObjectEnumerator.allObjects;
    n.today = [self p_today];
    return n;
}
- (void)p_open {
    _entries = [NSMutableArray array];
    _days = [NSMutableArray array];
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:_path];
    for (id d in [saved[@"days"] isKindOfClass:[NSArray class]] ? saved[@"days"] : @[]) {
        SovLogDay *day = [SovLogDay from:d];
        if (day) [_days addObject:day];
    }
    SovLogDay *last = [SovLogDay from:saved[@"today"]];
    [self p_newDay:last.day];
    if (!last) return;
    _today = last;
    for (NSString *part in @[@"kinds", @"servers"]) {
        id d = saved[part];
        if ([d isKindOfClass:[NSDictionary class]]) [[part isEqual:@"kinds"] ? _kinds : _servers addEntriesFromDictionary:d];
    }
    for (id n in [saved[@"between"] isKindOfClass:[NSArray class]] ? saved[@"between"] : @[]) if ([n isKindOfClass:[NSNumber class]]) [_between addObject:n];
}
- (void)p_newDay:(NSString *)name {
    _today = [SovLogDay new];
    _today.day = name;
    _kinds = [NSMutableDictionary dictionary];
    _servers = [NSMutableDictionary dictionary];
    _between = [NSMutableArray array];
}
// Knowing where the day ends saves working out the date for every entry.
- (void)p_roll:(NSTimeInterval)when {
    if (when >= _began && when < _ends) return;
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *start = [cal startOfDayForDate:[NSDate dateWithTimeIntervalSinceReferenceDate:when]];
    _began = start.timeIntervalSinceReferenceDate;
    _ends = [cal startOfDayForDate:[start dateByAddingTimeInterval:36 * 3600]].timeIntervalSinceReferenceDate;
    NSString *name = sovDayName(when);
    if ([_today.day isEqualToString:name]) return;
    if (_today.day && (_today.entries || _today.requests)) {
        SovLogDay *done = [self p_today];
        done.kinds = done.servers = nil;
        [_days addObject:done];
        if (_days.count > kDaysKept) [_days removeObjectsInRange:NSMakeRange(0, _days.count - kDaysKept)];
    }
    [self p_newDay:name];
    _video = nil;      // the first video of a day is not the end of a swipe
    _number = nil;
}
- (SovLogDay *)p_today {
    SovLogDay *d = [_today copy];
    NSArray<NSNumber *> *all = [_between sortedArrayUsingSelector:@selector(compare:)];
    d.typical = all.count >= 3 ? all[all.count / 2].integerValue : 0;
    d.kinds = _kinds;
    d.servers = _servers;
    return d;
}

static void sovAdd(NSMutableDictionary<NSString *, NSNumber *> *counts, NSString *name) {
    NSNumber *n = counts[name];
    if (n || counts.count < kNames) counts[name] = @(n.integerValue + 1);
}

- (void)p_note:(NSString *)name said:(NSDictionary *)said fate:(SovLogFate)fate when:(NSTimeInterval)when {
    [self p_roll:when];
    if (fate == SovLogPassedOn) _arrives = YES;
    if (fate == SovLogDropped && !_arrives) fate = SovLogUnknown;
    _today.entries++;
    if (fate == SovLogHeld) _today.held++;
    if (fate == SovLogDropped) _today.dropped++;
    sovAdd(_kinds, name);
    _video.count++;
    [_entries addObject:[SovLogEntry name:name said:said when:when fate:fate video:_video]];
    if (_entries.count > kEntries + 100) [_entries removeObjectsInRange:NSMakeRange(0, _entries.count - kEntries)];
    self.changes++;
    [self p_saveIn:30];
}
- (void)p_request:(NSString *)address when:(NSTimeInterval)when {
    NSURLComponents *u = [NSURLComponents componentsWithString:address];
    if (!u.host.length) return;
    [self p_roll:when];
    _today.requests++;
    // The four addresses seen: app_log, app_log_forward, app_log_forward_backup, app_log/performance/p2.
    if ([u.path containsString:@"/app_log"]) _today.batches++;
    sovAdd(_servers, u.host.lowercaseString);
    self.changes++;
    [self p_saveIn:30];
}
- (void)p_video:(NSString *)number who:(NSString *)who when:(NSTimeInterval)when {
    [self p_roll:when];
    if (number && [number isEqualToString:_number]) return;    // back from another screen
    if (_video) {
        [_between addObject:@(_video.count)];
        if (_between.count > 2000) [_between removeObjectAtIndex:0];
    }
    _number = [number copy];
    _video = [[SovLogVideo alloc] initWithWho:who when:when];
    _today.videos++;
    self.changes++;
}

- (void)p_saveIn:(NSTimeInterval)wait {
    if (wait <= 0) { [self p_save]; return; }
    if (_waiting) return;
    _waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), _q, ^{
        self->_waiting = NO;
        [self p_save];
    });
}
// Numbers and TikTok's own names for its entries and servers. Nothing an entry said.
- (void)p_save {
    if (!_path || !_today.day) return;
    NSMutableArray *days = [NSMutableArray array];
    for (SovLogDay *d in _days) [days addObject:d.plist];
    NSDictionary *all = @{@"days": days, @"today": [self p_today].plist, @"kinds": _kinds, @"servers": _servers, @"between": _between};
    [NSFileManager.defaultManager createDirectoryAtPath:_path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSPropertyListSerialization dataWithPropertyList:all format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil] writeToFile:_path atomically:YES];
    [[NSURL fileURLWithPath:_path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];   // "on this phone"
}
@end
