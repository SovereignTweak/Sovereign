#import "SovereignLine.h"
#import "SovereignSession.h"
#import "SovereignAfter.h"
#import "SovereignWeather.h"
#import "SovereignRecap.h"
#import "SovereignAhead.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignGuard.h"
#import "SovereignJournal.h"
#import "SovereignManager.h"
#import "SovereignWellbeing.h"
#import <objc/runtime.h>
#import <objc/message.h>
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wunguarded-availability"

NSNotificationName const SovSessionCoverNotification = @"SovSessionCover";

const NSTimeInterval SovSessionGap = 30 * 60;
const NSTimeInterval SovSessionGrace = 30;
const NSTimeInterval SovSessionExtra = 5 * 60;

static NSString *const kAsk = @"sov_session";
static NSString *const kNoLine = @"sov_session_noLine";
static NSString *const kNight = @"sov_session_night";
static NSString *const kAhead = @"sov_session_ahead";        // what the next videos would take
static NSString *const kManual = @"sov_session_manual";      // this sitting was started by hand
static NSString *const kLast = @"sov_session_last";          // SovPlan
static NSString *const kVideos = @"sov_session_videos";
static NSString *const kMinutes = @"sov_session_minutes";
static NSString *const kCutoff = @"sov_session_cutoff";      // minutes after midnight
static NSString *const kTonight = @"sov_session_tonight";    // epoch seconds: a one-night cutoff lapses then

static const NSInteger kMorning = 5 * 60;                    // the night ends at 5:00

static NSUserDefaults *ud(void) { return [NSUserDefaults standardUserDefaults]; }

#pragma mark - Words and numbers

static BOOL sovAsks(void) { return [SovereignManager on:kAsk] || [SovereignManager on:kManual]; }

static NSString *sovCount(NSInteger n, NSString *one, NSString *many) {
    return [NSString stringWithFormat:@"%ld %@", (long)n, n == 1 ? one : many];
}

BOOL SovSessionIsNight(NSInteger minute, NSInteger cutoff) {
    if (cutoff < kMorning) return minute >= cutoff && minute < kMorning;
    return minute >= cutoff || minute < kMorning;
}

static NSString *sovClock(NSInteger minuteOfDay) {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateStyle = NSDateFormatterNoStyle; f.timeStyle = NSDateFormatterShortStyle; });
    NSDate *d = [[NSCalendar currentCalendar] dateBySettingHour:minuteOfDay / 60 minute:minuteOfDay % 60 second:0
                                                         ofDate:[NSDate date] options:0];
    return d ? [f stringFromDate:d] : @"";
}

NSArray<NSString *> *SovSessionTags(id model) {
    static NSSet *everywhere;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        everywhere = [NSSet setWithArray:@[@"fyp", @"fy", @"fypage", @"foryou", @"foryoupage", @"foryourpage", @"fyp\u30B7", @"fyp\u30B7\u309A",
                                           @"fyp\u30B7\u309Aviral", @"viral", @"viralvideo", @"viraltiktok", @"trending", @"trend", @"tiktok",
                                           @"xyzbca", @"capcut", @"parati", @"blowthisup", @"funny", @"video", @"us", @"usa"]];
    });
    id extras = sovValue(model, @"textExtras");
    if (![extras isKindOfClass:[NSArray class]]) return @[];
    NSMutableOrderedSet *tags = [NSMutableOrderedSet orderedSet];
    for (id extra in (NSArray *)extras) {
        NSString *name = sovString(extra, @"hashtagName").lowercaseString;
        if (name.length && ![everywhere containsObject:name]) [tags addObject:name];
        if (tags.count == 8) break;
    }
    return tags.array;
}

// Saved files are read back as if a stranger wrote them.
static NSInteger sovNum(id dict, NSString *key) {
    id v = [dict isKindOfClass:[NSDictionary class]] ? dict[key] : nil;
    return [v isKindOfClass:[NSNumber class]] ? [v integerValue] : 0;
}
static NSMutableDictionary<NSString *, NSNumber *> *sovCounts(id saved) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    if (![saved isKindOfClass:[NSDictionary class]]) return out;
    [saved enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
        if ([k isKindOfClass:[NSString class]] && [v isKindOfClass:[NSNumber class]]) out[k] = v;
    }];
    return out;
}
static NSArray<NSString *> *sovByCount(NSDictionary<NSString *, NSNumber *> *counts) {
    return [counts keysSortedByValueWithOptions:0 usingComparator:^NSComparisonResult(id a, id b) { return [b compare:a]; }];
}

#pragma mark - One sitting

@interface SovSessionState ()
@property (nonatomic) NSTimeInterval from, until;      // the timed stretch, in feed seconds
@property (nonatomic) NSTimeInterval nightFrom;        // the cutoff waits until here: an extension
@property (nonatomic) NSTimeInterval nightNoticed;     // when the cutoff first applied, or -1
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *tags;
@property (nonatomic, strong) NSMutableSet<NSString *> *ids;
@property (nonatomic, copy) NSArray<NSString *> *lastTags;   // of the latest video, in case it is skipped
@end

@implementation SovSessionState

- (instancetype)init {
    if ((self = [super init])) {
        _tags = [NSMutableDictionary dictionary];
        _ids = [NSMutableSet set];
        _nightNoticed = -1;
    }
    return self;
}

+ (instancetype)stateFrom:(id)d {
    SovSessionState *s = [self new];
    s.plan = (SovPlan)MIN(MAX(sovNum(d, @"plan"), 0), SovPlanOpen);
    s.ended = (SovEnd)MIN(MAX(sovNum(d, @"ended"), 0), SovEndManual);
    s.rested = sovNum(d, @"rested") != 0;
    s.videos = MAX(sovNum(d, @"videos"), 0);
    s.limitVideos = MAX(sovNum(d, @"limitVideos"), 0);
    s.extensions = MAX(sovNum(d, @"extensions"), 0);
    s.commercial = MAX(sovNum(d, @"commercial"), 0);
    s.blocked = MAX(sovNum(d, @"blocked"), 0);
    s.seconds = MAX(sovNum(d, @"seconds"), 0);
    s.from = sovNum(d, @"from");
    s.until = sovNum(d, @"until");
    s.nightFrom = sovNum(d, @"nightFrom");
    if (sovNum(d, @"lastSeen") > 0) s.lastSeen = [NSDate dateWithTimeIntervalSince1970:sovNum(d, @"lastSeen")];
    if ([d isKindOfClass:[NSDictionary class]]) s.tags = sovCounts(d[@"tags"]);
    return s;
}

- (NSDictionary *)saved {
    return @{@"plan": @(self.plan), @"ended": @(self.ended), @"rested": @(self.rested), @"videos": @(self.videos),
             @"limitVideos": @(self.limitVideos), @"extensions": @(self.extensions), @"commercial": @(self.commercial),
             @"blocked": @(self.blocked), @"seconds": @((NSInteger)self.seconds), @"from": @((NSInteger)self.from),
             @"until": @((NSInteger)self.until), @"nightFrom": @((NSInteger)self.nightFrom),
             @"lastSeen": @((NSInteger)self.lastSeen.timeIntervalSince1970), @"tags": [self.tags copy]};
}

- (BOOL)isOverAt:(NSDate *)now {
    // fabs: a clock set back must not leave the feed resting until it catches up.
    return self.lastSeen && fabs([now timeIntervalSinceDate:self.lastSeen]) > SovSessionGap;
}

- (void)start:(SovPlan)plan videos:(NSInteger)videos minutes:(NSInteger)minutes {
    self.plan = plan;
    self.limitVideos = plan == SovPlanVideos ? self.videos + videos : 0;
    self.from = self.seconds;
    self.until = plan == SovPlanMinutes ? self.seconds + minutes * 60 : 0;
}

- (void)extend {
    self.extensions++;
    self.ended = SovEndNone;
    self.rested = NO;
    self.nightNoticed = -1;
    self.nightFrom = self.seconds + SovSessionExtra;
    self.plan = SovPlanMinutes;
    self.limitVideos = 0;
    self.from = self.seconds;
    self.until = self.seconds + SovSessionExtra;
}

- (NSTimeInterval)holdForExtension {
    return MIN(1.0 + 0.8 * self.extensions, 8.0);
}

- (SovEnd)dueAt:(SovMoment)moment night:(BOOL)night {
    if (self.ended) return self.ended;
    BOOL midVideo = moment == SovMomentTick;
    if (!night) {
        self.nightNoticed = -1;
    } else if (self.seconds >= self.nightFrom) {
        if (self.nightNoticed < 0) self.nightNoticed = self.seconds;
        if (!midVideo || self.seconds - self.nightNoticed >= SovSessionGrace) return SovEndNight;
    }
    if (self.plan == SovPlanVideos && moment == SovMomentNextVideo && self.videos >= self.limitVideos) return SovEndPlanned;
    if (self.plan == SovPlanMinutes && self.seconds >= self.until + (midVideo ? SovSessionGrace : 0)) {
        return self.extensions ? SovEndExtra : SovEndPlanned;
    }
    return SovEndNone;
}

- (BOOL)hasSeen:(NSString *)itemID { return [self.ids containsObject:itemID]; }

- (void)count:(NSString *)itemID commercial:(BOOL)commercial tags:(NSArray<NSString *> *)tags {
    if (!itemID.length || [self hasSeen:itemID]) return;
    [self.ids addObject:itemID];
    self.videos++;
    self.commercial += commercial;
    for (NSString *t in tags) self.tags[t] = @(self.tags[t].integerValue + 1);
    self.lastTags = tags;
}

- (BOOL)uncount:(NSString *)itemID commercial:(BOOL)commercial {
    if (!itemID.length || ![self hasSeen:itemID]) return NO;
    [self.ids removeObject:itemID];
    self.videos = MAX(self.videos - 1, 0);
    self.commercial = MAX(self.commercial - commercial, 0);
    for (NSString *t in self.lastTags) {
        NSInteger left = self.tags[t].integerValue - 1;
        self.tags[t] = left > 0 ? @(left) : nil;
    }
    self.lastTags = nil;
    return YES;
}

- (double)progress {
    if (self.plan == SovPlanVideos && self.limitVideos > 0) return MIN(1, (double)self.videos / self.limitVideos);
    if (self.plan == SovPlanMinutes && self.until > self.from) return MIN(1, MAX(0, (self.seconds - self.from) / (self.until - self.from)));
    return -1;
}

- (BOOL)isNearEnd {
    if (self.plan == SovPlanVideos) return self.limitVideos - self.videos <= 2;
    return self.plan == SovPlanMinutes && self.until - self.seconds <= 120;
}

- (NSString *)progressText {
    if (self.plan == SovPlanVideos) return [NSString stringWithFormat:@"%ld of %ld videos", (long)MIN(self.videos, self.limitVideos), (long)self.limitVideos];
    if (self.plan == SovPlanMinutes) {
        NSInteger all = (NSInteger)round((self.until - self.from) / 60), used = (NSInteger)((self.seconds - self.from) / 60);
        return [NSString stringWithFormat:@"%ld of %ld %@", (long)MIN(MAX(used, 0), all), (long)all, self.extensions ? @"more minutes" : @"minutes"];
    }
    return self.plan == SovPlanOpen ? @"Until you stop scrolling" : @"Not started";
}

- (NSString *)titleWithCutoff:(NSString *)cutoff {
    switch (self.ended) {
        case SovEndPlanned:
            return self.limitVideos ? [NSString stringWithFormat:@"That was %@", sovCount(self.limitVideos, @"video", @"videos")]
                                    : [NSString stringWithFormat:@"That was %@", sovCount((NSInteger)round((self.until - self.from) / 60), @"minute", @"minutes")];
        case SovEndExtra:  return @"Your five extra minutes are over";
        case SovEndNight:  return [NSString stringWithFormat:@"It\u2019s past %@", cutoff];
        default:           return @"Your feed is taking a break";
    }
}

- (NSString *)madeOf {
    NSInteger n = self.videos;
    if (n < 1) return nil;
    NSString *selling = nil;
    if (self.commercial && self.blocked) {
        selling = [NSString stringWithFormat:@"%ld of %ld %@ selling something, and %ld more %@ blocked.", (long)self.commercial, (long)n, self.commercial == 1 ? @"was" : @"were", (long)self.blocked, self.blocked == 1 ? @"was" : @"were"];
    } else if (self.commercial) {
        selling = [NSString stringWithFormat:@"%ld of %ld %@ selling something.", (long)self.commercial, (long)n, self.commercial == 1 ? @"was" : @"were"];
    } else if (self.blocked) {
        selling = [NSString stringWithFormat:@"%ld %@ blocked.", (long)self.blocked, self.blocked == 1 ? @"video was" : @"videos were"];
    }                                                   // nothing to report, nothing said
    NSString *top = sovByCount(self.tags).firstObject;
    NSInteger times = self.tags[top ?: @""].integerValue;
    if (times < 2 || times * 5 < n) return selling;
    NSString *about = [NSString stringWithFormat:@"%@ #%@.", times * 2 >= n ? @"Mostly" : @"A lot of", top];
    return selling ? [NSString stringWithFormat:@"%@ %@", about, selling] : about;
}

@end

#pragma mark - Totals per day

@interface SovSessionLog ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSNumber *> *> *days;   // "20261227"
@end

@implementation SovSessionLog

- (instancetype)init {
    if ((self = [super init])) _days = [NSMutableDictionary dictionary];
    return self;
}

+ (instancetype)logFrom:(id)saved {
    SovSessionLog *log = [self new];
    if ([saved isKindOfClass:[NSDictionary class]]) [saved enumerateKeysAndObjectsUsingBlock:^(id day, id v, BOOL *stop) {
        if ([day isKindOfClass:[NSString class]] && [day integerValue] > 0 && sovCounts(v).count) log.days[day] = sovCounts(v);
    }];
    return log;
}

- (NSDictionary *)saved {
    NSArray *days = [self.days.allKeys sortedArrayUsingSelector:@selector(compare:)];
    if (days.count > 400) days = [days subarrayWithRange:NSMakeRange(days.count - 400, 400)];
    return [self.days dictionaryWithValuesForKeys:days];
}

- (void)add:(NSString *)field on:(NSDate *)date {
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]
        components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:date];
    NSString *day = @(c.year * 10000 + c.month * 100 + c.day).stringValue;
    NSMutableDictionary *d = self.days[day] ?: (self.days[day] = [NSMutableDictionary dictionary]);
    d[field] = @([d[field] integerValue] + 1);
}

- (NSInteger)count:(NSString *)field from:(NSInteger)day to:(NSInteger)last {
    NSInteger sum = 0;
    for (NSString *d in self.days) if (d.integerValue >= day && d.integerValue <= last) sum += self.days[d][field].integerValue;
    return sum;
}

@end

#pragma mark - On the feed

@interface SovereignSession ()
@property (nonatomic, weak) id lastShown;             // the video that is on screen, and since when
@property (nonatomic) NSTimeInterval lastAt;
@property (nonatomic) NSInteger quick;                // left within seconds
@property (nonatomic, strong) SovSessionState *state;
@property (nonatomic, strong) SovSessionLog *log;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen, inactive, playWhenClear, recheckQueued, guest;   // guest: the card is not ours
@property (nonatomic, readwrite, strong) SovSessionCover *cover;
@property (nonatomic, strong) SovSessionLine *line;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic) CFTimeInterval lastTick;
@end

static void sovTell(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    if ([obj respondsToSelector:sel]) ((void (*)(id, SEL))objc_msgSend)(obj, sel);
}
static BOOL sovAskYesNo(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return [obj respondsToSelector:sel] && ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
}

@implementation SovereignSession

+ (instancetype)shared {
    static SovereignSession *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SovereignSession new]; });
    return s;
}

+ (void)present:(UIViewController *)vc from:(UIViewController *)from {
    UINavigationController *nav = sovNav(vc);
    [from presentViewController:nav animated:YES completion:nil];
}

+ (void)install {
    [ud() registerDefaults:@{kAsk: @NO, kNoLine: @NO, kNight: @NO, kAhead: @YES, kLast: @0,
                             kVideos: @30, kMinutes: @15, kCutoff: @(23 * 60), kTonight: @0}];
    void (^open)(UIViewController *) = ^(UIViewController *from) { [SovereignSession present:[SovSessionController new] from:from]; };
    [SovereignRegistry addSection:@"Session" rows:@[
        @{@"key": kAsk, @"title": @"Ask how long I want to scroll", @"detail": @"When For You opens, you pick a number of videos or minutes. After that, your feed stops."},
        @{@"key": kNight, @"title": @"Stop my feed every night", @"detail": @"Turns off For You from the time you pick until 5 in the morning. If the bedtime fade is on, your feed stops once the screen is dark."},
        @{@"key": kNoLine, @"title": @"Hide the progress line", @"detail": @"Hides the thin line at the top of your feed that shows how far along you are."},
        @{@"key": kAhead, @"title": @"Show how long the next videos take", @"detail": @"When Sovereign asks how long you want to scroll, it shows TikTok\u2019s guess for how long the next videos take."},
        SovereignWeather.rows[0], SovereignWeather.rows[1],
        @{@"title": @"Session settings", @"detail": @"Change the number of videos and minutes, and the time your feed stops at night.", @"action": open},
    ]];
    [SovereignWeather install];
    // Always in the menu: a session can be started from there with every switch off.
    [SovereignHub addAction:@"Session" symbol:@"hourglass" order:50 visible:nil handler:^(id model, UIViewController *from) { open(from); }];

    SovereignSession *me = [self shared];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:me selector:@selector(videoShown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(videoBlocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(willResign) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(didActivate) name:UIApplicationDidBecomeActiveNotification object:nil];
    // Sovereign as a whole went off or on: a card that is up goes at once.
    [nc addObserver:me selector:@selector(open) name:SovGuardChangedNotification object:nil];
}

#pragma mark Keeping it

+ (NSString *)path {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"Sovereign"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"session.json"];
}

- (instancetype)init {
    if ((self = [super init])) _queue = dispatch_queue_create("tweak.sovereign.session", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (void)load {   // a few kilobytes, once
    if (self.state && self.log) return;
    NSData *data = [NSData dataWithContentsOfFile:[SovereignSession path]];
    id saved = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![saved isKindOfClass:[NSDictionary class]]) saved = nil;
    self.state = self.state ?: [SovSessionState stateFrom:saved[@"state"]];
    self.log = self.log ?: [SovSessionLog logFrom:saved[@"days"]];
}

- (void)save {
    if (!self.state) return;
    NSDictionary *all = @{@"state": [self.state saved], @"days": [self.log saved]};
    dispatch_async(self.queue, ^{
        NSData *data = [NSJSONSerialization dataWithJSONObject:all options:0 error:nil];
        [data writeToFile:[SovereignSession path] atomically:YES];
    });
}

- (void)eraseLog {
    [self load];
    self.log = [SovSessionLog new];
    [self save];
    [[SovereignCalm shared] forget];
}

- (void)note:(NSString *)field { [self.log add:field on:[NSDate date]]; }

- (NSDictionary *)sessionsFrom:(NSInteger)day to:(NSInteger)last {
    [self load];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *f in @[@"planned", @"passed", @"extra"]) out[f] = @([self.log count:f from:day to:last]);
    return out;
}

#pragma mark What is switched on

+ (NSInteger)cutoff { return MIN(MAX([ud() integerForKey:kCutoff], 0), 24 * 60 - 1); }
// Not a switch, so SovereignGuard cannot answer for it.
+ (BOOL)tonightIsSet { return !SovereignGuard.isOff && [ud() doubleForKey:kTonight] > [NSDate date].timeIntervalSince1970; }
+ (void)setTonight:(BOOL)on {
    NSDate *morning = [[NSCalendar currentCalendar] nextDateAfterDate:[NSDate date] matchingHour:kMorning / 60 minute:0 second:0 options:NSCalendarMatchNextTime];
    [ud() setDouble:on ? morning.timeIntervalSince1970 : 0 forKey:kTonight];
}
- (BOOL)hasCutoff { return [SovereignManager on:kNight] || [SovereignSession tonightIsSet]; }
- (BOOL)isNight {
    if (![self hasCutoff] || [[SovereignCalm shared] holdsNight]) return NO;   // it gets dark slowly first
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:[NSDate date]];
    return SovSessionIsNight(c.hour * 60 + c.minute, [SovereignSession cutoff]);
}
- (BOOL)isWanted { return sovAsks() || [self hasCutoff]; }

// A switch that was turned off takes its limit and its card with it.
- (void)forgetWhatIsOff {
    SovSessionState *s = self.state;
    BOOL night = [self isNight];
    if (s.ended == SovEndNight && !night) s.ended = SovEndNone;
    // The switch takes over from a session started by hand, so turning it off ends both.
    if ([SovereignManager on:kAsk] && [SovereignManager on:kManual]) [ud() removeObjectForKey:kManual];
    if (sovAsks()) return;
    if (s.ended != SovEndNight) s.ended = SovEndNone;
    if (!night || !s.extensions) s.plan = SovPlanNone;
}

// Read what was saved, and start again if that was long enough ago.
- (void)freshen {
    [self load];
    if (!self.timer && [self.state isOverAt:[NSDate date]]) {
        self.state = [SovSessionState new];
        [ud() removeObjectForKey:kManual];
    }
    [self forgetWhatIsOff];
}

#pragma mark Coming and going

- (void)feedAppeared:(UIViewController *)feed {
    if (self.feed != feed) [self dropCover];
    self.feed = feed;
    self.onScreen = YES;
    [self open];
}

- (void)feedLeft:(UIViewController *)feed {
    if (!self.onScreen || feed != self.feed) return;
    [self tick];
    self.onScreen = NO;
    [self stopClock];
    [self save];
    [[SovereignCalm shared] feedClosed];
}

- (void)willResign {
    if (self.onScreen) [self tick];
    self.inactive = YES;
    [self stopClock];
    if (self.onScreen) [self save];
}

- (void)didActivate {
    self.inactive = NO;
    [self open];
}

// The feed is in front of you: it appeared, the app came back, or a switch moved.
- (void)open {
    UIViewController *feed = self.feed;
    if (!feed || !self.onScreen || self.inactive) return;
    [[SovereignCalm shared] feedOpened];
    if (!self.cover && ![self isWanted]) { [self stopClock]; [self drawLine]; return; }
    [self freshen];
    [self settle:SovMomentOpened];
    if (self.cover) return;
    [self startClock];
    [self showed:sovValue(feed, @"currentAweme")];
    if (!self.cover) [self drawLine];
}

// The sheet it is called from is gone by now, and For You is usually right behind it.
// If it is not, the question waits until For You opens.
- (void)startNow {
    [self freshen];
    if (self.state.ended) return;
    if (!sovAsks()) [ud() setBool:YES forKey:kManual];
    self.state.plan = SovPlanNone;
    self.state.lastSeen = [NSDate date];
    [self save];
    [self open];
}

// Listened to only while a card is up: the clock looks at the switches otherwise,
// and TikTok writes defaults all day, from any thread.
- (void)defaultsChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.recheckQueued || !self.cover) return;
        self.recheckQueued = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            self.recheckQueued = NO;
            if (self.cover) [self open];
        });
    });
}

- (void)watchSwitches:(BOOL)on {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc removeObserver:self name:NSUserDefaultsDidChangeNotification object:nil];
    if (on) [nc addObserver:self selector:@selector(defaultsChanged) name:NSUserDefaultsDidChangeNotification object:nil];
}

#pragma mark The clock

- (void)startClock {
    if (self.timer) return;
    self.lastTick = CACurrentMediaTime();
    __weak SovereignSession *weakSelf = self;
    // Default run loop mode on purpose: it does not fire while a finger is scrolling.
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [weakSelf ticked]; }];
    self.timer.tolerance = 0.3;
}

- (void)stopClock {
    [self.timer invalidate];
    self.timer = nil;
}

- (void)tick {   // add the time since last time
    if (!self.timer || self.cover) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSTimeInterval dt = MIN(MAX(now - self.lastTick, 0), 60);
    self.lastTick = now;
    self.state.seconds += dt;
    self.state.lastSeen = [NSDate date];
}

- (void)ticked {
    if (self.playWhenClear) [self resume];
    if (![self isWanted] && !self.playWhenClear) { [self stopClock]; [self drawLine]; return; }   // it only ran to press play
    [self tick];
    [self forgetWhatIsOff];
    [self settle:SovMomentTick];
    if (!self.cover) [self drawLine];
}

#pragma mark Videos

- (void)videoShown:(NSNotification *)n {
    if (!self.onScreen || ![n.userInfo[@"forYou"] boolValue] || ![self isWanted]) return;
    id model = n.userInfo[@"model"];
    if (!self.cover) { [self freshen]; [self startClock]; }
    [self showed:model];
}

- (void)showed:(id)model {
    if (!self.onScreen || self.inactive || self.cover || !sovIsVideo(model)) return;
    NSString *itemID = sovString(model, @"itemID");
    [self tick];
    // The one before was left within seconds: it was not one of the thirty. Five of those are one,
    // or a session would never end for somebody who only skips.
    NSTimeInterval up = self.uptime ? self.uptime() : NSProcessInfo.processInfo.systemUptime;
    id last = self.lastShown;
    if (last && ![itemID isEqual:sovString(last, @"itemID")]) {
        double stay = up - self.lastAt, length = sovInteger(sovValue(last, @"video"), @"duration") / 1000.0;
        if (stay < SovSkip && !(length > 0 && stay >= 0.9 * length) && !sovBool(last, @"userDigged") && ++self.quick % 5)
            [self.state uncount:sovString(last, @"itemID") commercial:[SovereignVerdict verdictForModel:last].isCommercial];
    }
    if (last != model) { self.lastShown = model; self.lastAt = up; }
    BOOL seen = [self.state hasSeen:itemID];
    [self settle:seen ? SovMomentTick : SovMomentNextVideo];
    if (seen || self.cover) return;
    BOOL sells = [SovereignVerdict verdictForModel:model].isCommercial;
    NSArray *tags = SovSessionTags(model);
    [self.state count:itemID commercial:sells tags:tags];
    [self drawLine];
}

- (void)videoBlocked:(NSNotification *)n {
    if (!self.onScreen || !self.state || ![self isWanted]) return;
    BOOL sells = [n.userInfo[@"verdict"] isCommercial];
    // Reached the screen and is being skipped: it was not one of your videos.
    if ([n.userInfo[@"where"] isEqual:@"on screen"] && [self.state uncount:sovString(n.userInfo[@"model"], @"itemID") commercial:sells]) {
        [self drawLine];
    }
    self.state.blocked++;
}

- (void)settle:(SovMoment)moment {
    if (self.guest && !SovereignGuard.isOff) return;
    SovEnd end = [self.state dueAt:moment night:[self isNight]];
    if (end) { [self endWith:end]; return; }
    if (moment != SovMomentTick && self.state.plan == SovPlanNone && sovAsks()) { [self ask]; return; }
    [self uncover];
}

#pragma mark Cards

- (BOOL)isHolding:(id)feed {
    UIView *on = self.cover.superview;
    return on && [feed isKindOfClass:[UIViewController class]] && on == ((UIViewController *)feed).viewIfLoaded;
}

- (BOOL)isHoldingService:(id)playControl {
    if (!self.cover) return NO;
    return [self isHolding:sovValue(sovValue(playControl, @"context"), @"container")];
}

- (void)tellCover { [[NSNotificationCenter defaultCenter] postNotificationName:SovSessionCoverNotification object:nil]; }

- (void)coverWith:(SovSessionCover *)card {
    UIView *page = self.feed.view;
    if (!page) return;
    [self stopClock];
    [self dropCover];
    [self.line removeFromSuperview];
    self.line = nil;
    self.playWhenClear = NO;
    card.frame = page.bounds;
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    card.layer.zPosition = 50;                          // over the water of SovereignTide, which stands in the same page
    self.cover = card;
    self.guest = NO;
    [self watchSwitches:YES];
    [page addSubview:card];
    [self priceNext];
    card.alpha = 0;
    [UIView animateWithDuration:0.35 animations:^{ card.alpha = 1; }];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, card);
    [self tellCover];

    // From here the feed's play service refuses to start a video (see the .x
    // file). What is already playing has to be told, and a video that was just
    // loading can start late, so look again a few times.
    sovTell(self.feed, @"pause");
    __weak SovereignSession *weakSelf = self;
    for (NSNumber *later in @[@0.3, @1, @2.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(later.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *feed = weakSelf.feed;
            if ([weakSelf isHolding:feed] && sovAskYesNo(feed, @"isPlaying")) sovTell(feed, @"pause");
            [weakSelf priceNext];   // at launch the list is not there yet
        });
    }
}

// The video under the card counts if you have not seen it.
- (void)priceNext {
    UILabel *l = self.cover.ahead;
    if (!l.hidden || self.state.rested) return;
    BOOL seen = [self.state hasSeen:sovString(sovValue(self.feed, @"currentAweme"), @"itemID")];
    l.text = [SovereignAhead costIn:self.feed withCurrent:!seen];
    l.accessibilityLabel = [l.text stringByReplacingOccurrencesOfString:@" min" withString:@" minutes"];
    l.hidden = !l.text;
}

- (void)dropCover {
    if (!self.cover) return;
    [self watchSwitches:NO];
    [self.cover removeFromSuperview];
    self.cover = nil;
    self.guest = NO;
    [self tellCover];
}

- (void)uncover {
    SovSessionCover *card = self.cover;
    if (!card) return;
    self.cover = nil;
    self.guest = NO;
    [self watchSwitches:NO];
    card.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{ card.alpha = 0; } completion:^(BOOL done) { [card removeFromSuperview]; }];
    [self tellCover];
    if (self.onScreen && !self.inactive) {
        [self startClock];
        self.playWhenClear = YES;
        [self resume];
    }
}

- (void)resume {
    UIViewController *top = self.feed.view.window.rootViewController;
    if (self.cover || top.presentedViewController) return;   // the clock tries again
    self.playWhenClear = NO;
    sovTell(self.feed, @"play");
}

- (void)ask {
    if ([self.cover isKindOfClass:[SovSessionAskCard class]]) return;
    SovereignWeather *weather = [SovereignWeather shared];
    [weather freshen];      // for the next time; nobody waits for it
    NSInteger videos = [weather bend:MAX([ud() integerForKey:kVideos], 1)], minutes = [weather bend:MAX([ud() integerForKey:kMinutes], 1)];
    SovSessionAskCard *card = [[SovSessionAskCard alloc] initWithVideos:videos minutes:minutes last:(SovPlan)[ud() integerForKey:kLast] why:weather.now.why];
    __weak SovereignSession *weakSelf = self;
    card.onPick = ^(SovPlan plan, BOOL remember) {
        SovereignSession *me = weakSelf;
        if (remember) [ud() setInteger:plan forKey:kLast];
        [me.state start:plan videos:videos minutes:minutes];
        me.state.lastSeen = [NSDate date];
        if (plan != SovPlanOpen) [me note:@"planned"];
        else [ud() removeObjectForKey:kManual];   // no limit: nothing left to do
        [me carryOn];
    };
    [self coverWith:card];
}

- (void)endWith:(SovEnd)end {
    [self load];
    [self tick];
    SovSessionState *s = self.state;
    if (!s.ended) s.rested = NO;
    s.ended = end;
    if ([self.cover isKindOfClass:[SovSessionEndCard class]] || !self.onScreen) return;
    if (!s.lastSeen) s.lastSeen = [NSDate date];
    NSString *cutoff = sovClock([SovereignSession cutoff]);
    SovSessionEndCard *card = [[SovSessionEndCard alloc] initWithState:s cutoff:cutoff reopens:sovClock(kMorning)];
    __weak SovereignSession *weakSelf = self;
    __weak SovSessionEndCard *weakCard = card;
    card.onDone = ^{
        weakSelf.state.rested = YES;
        [UIView transitionWithView:weakCard duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ [weakCard rest]; } completion:nil];
        [weakSelf save];
    };
    card.onMore = ^{
        SovereignSession *me = weakSelf;
        if (me.state.ended == SovEndPlanned) [me note:@"passed"];
        [me note:@"extra"];
        [me.state extend];
        [me carryOn];
    };
    if ([SovereignJournal isOn]) card.onWeek = ^{ [SovJournalFeed presentFrom:weakSelf.feed]; };
    [self coverWith:card];
    [self save];
}

- (void)carryOn {   // after an answer or an extension
    [self uncover];
    [self showed:sovValue(self.feed, @"currentAweme")];
    [self drawLine];
    [self save];
}

#pragma mark Cards of SovereignCalm

- (UIViewController *)feedInFront { return self.onScreen ? self.feed : nil; }
- (BOOL)isNearEnd { return sovAsks() && [self.state isNearEnd]; }
- (BOOL)isExtended { return self.state.extensions > 0; }
- (void)rest:(SovSessionCover *)guest {
    if (!self.feedInFront) return;
    [self tick];
    [self coverWith:guest];
    self.guest = YES;
}
- (void)lift:(SovSessionCover *)guest {
    if (!guest || self.cover != guest) return;
    self.guest = NO;
    if (!self.onScreen || self.inactive) { [self uncover]; return; }
    [self freshen];
    [self settle:SovMomentOpened];       // its own card takes the place, or nothing does
    if (self.cover) return;
    if (![self isWanted] && !self.playWhenClear) [self stopClock];
    [self drawLine];
}

#pragma mark The line

- (void)drawLine {
    UIView *page = self.feed.viewIfLoaded;
    double p = [self isWanted] ? self.state.progress : -1;
    if (!page || !self.state || self.cover || p < 0 || [SovereignManager on:kNoLine]) {
        [self.line removeFromSuperview];
        self.line = nil;
        return;
    }
    BOOL fresh = self.line.superview != page;
    if (fresh) {
        [self.line removeFromSuperview];
        self.line = [SovSessionLine new];
        [page addSubview:self.line];
    }
    CGFloat top = page.window.safeAreaInsets.top;
    self.line.frame = CGRectMake(16, MAX(top - 3, 2), page.bounds.size.width - 32, 2);
    [self.line show:p text:self.state.progressText animated:!fresh];
}

@end

#pragma mark - Shared pieces

static UILabel *sovLabel(NSString *text, UIFontTextStyle style, UIFontDescriptorSymbolicTraits traits, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    l.font = [UIFont fontWithDescriptor:traits ? ([d fontDescriptorWithSymbolicTraits:traits] ?: d) : d size:0];
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = color;
    l.text = text;
    return l;
}

static UIStackView *sovStack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = spacing;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}

static UIButton *sovButton(NSString *title, BOOL prominent, dispatch_block_t tapped) {
    UIButtonConfiguration *c = prominent ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.title = title;
    c.buttonSize = UIButtonConfigurationSizeLarge;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    if (!prominent) { c = [UIButtonConfiguration filledButtonConfiguration]; c.title = title; c.buttonSize = UIButtonConfigurationSizeLarge; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule; c.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.16]; }
    c.baseForegroundColor = prominent ? UIColor.blackColor : UIColor.whiteColor;
    if (prominent) c.baseBackgroundColor = UIColor.whiteColor;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
        NSMutableDictionary *a = [in mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        return a;
    };
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { tapped(); }]];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    return b;
}

#pragma mark - The progress line

@implementation SovSessionLine {
    UIView *_fill;
    double _progress;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
        self.layer.cornerRadius = 1;
        self.clipsToBounds = YES;
        _fill = [UIView new];
        _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.8];
        [self addSubview:_fill];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = @"Session";
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_fill.layer.animationKeys.count) _fill.frame = CGRectMake(0, 0, self.bounds.size.width * _progress, self.bounds.size.height);
}
- (void)show:(double)progress text:(NSString *)text animated:(BOOL)animated {
    self.accessibilityValue = text;
    if (progress == _progress) return;
    _progress = progress;
    CGRect f = CGRectMake(0, 0, self.bounds.size.width * progress, self.bounds.size.height);
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) { _fill.frame = f; return; }
    UIView *fill = _fill;
    [UIView animateWithDuration:0.9 delay:0 options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ fill.frame = f; } completion:nil];
}
@end

#pragma mark - The cover

@interface SovSessionCover () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIPanGestureRecognizer *stop;
@property (nonatomic, copy) NSArray<dispatch_block_t> *spare;
@end

static const CGFloat kBetween = 28;       // the words and the buttons
@implementation SovSessionCover {
    UIView *_page;
    NSLayoutConstraint *_top, *_bottom;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        // The feed is always dark, whatever the phone is set to, and so is this.
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        self.accessibilityViewIsModal = YES;
        // Touches here never reach the video list, which is a view beside this
        // one. TikTok also listens for drags on the views above both of us
        // (paging, pull to refresh, swipe to profile). Those wait for this one,
        // and it always wins.
        self.stop = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(stopped)];
        self.stop.cancelsTouchesInView = NO;
        self.stop.delegate = self;
        [self addGestureRecognizer:self.stop];
        _ahead = sovLabel(nil, UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor);
        _ahead.hidden = YES;
    }
    return self;
}
- (void)stopped {}
- (void)layWords:(UIStackView *)words buttons:(UIStackView *)buttons lift:(CGFloat)lift spare:(NSArray<dispatch_block_t> *)spare {
    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = NO;
    scroll.delaysContentTouches = NO;
    scroll.scrollsToTop = NO;
    // The margins below are all there is. With iOS's own on top, a card that was a little too tall scrolled by a hundred points.
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:scroll];
    UIView *page = [UIView new];
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [page addSubview:words];
    [page addSubview:buttons];
    [scroll addSubview:page];
    _page = page;
    self.spare = spare;
    UILayoutGuide *c = scroll.contentLayoutGuide, *f = scroll.frameLayoutGuide;
    NSLayoutConstraint *wide = [words.widthAnchor constraintEqualToAnchor:page.widthAnchor constant:-56];
    wide.priority = UILayoutPriorityRequired - 1;        // above what a long line would like
    NSLayoutConstraint *middle = [words.centerYAnchor constraintEqualToAnchor:page.centerYAnchor constant:-lift];
    middle.priority = UILayoutPriorityDefaultLow;
    // One screen tall unless the text is too large for that. Without this the
    // page would grow to keep the words in its middle.
    NSLayoutConstraint *oneScreen = [page.heightAnchor constraintEqualToAnchor:f.heightAnchor];
    oneScreen.priority = UILayoutPriorityDefaultLow + 1;
    _top = [words.topAnchor constraintGreaterThanOrEqualToAnchor:page.topAnchor];
    _bottom = [page.bottomAnchor constraintEqualToAnchor:buttons.bottomAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.topAnchor], [scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [page.topAnchor constraintEqualToAnchor:c.topAnchor], [page.bottomAnchor constraintEqualToAnchor:c.bottomAnchor],
        [page.leadingAnchor constraintEqualToAnchor:c.leadingAnchor], [page.trailingAnchor constraintEqualToAnchor:c.trailingAnchor],
        [page.widthAnchor constraintEqualToAnchor:f.widthAnchor], [page.heightAnchor constraintGreaterThanOrEqualToAnchor:f.heightAnchor],
        wide, middle, oneScreen, [words.widthAnchor constraintLessThanOrEqualToConstant:380], [words.centerXAnchor constraintEqualToAnchor:page.centerXAnchor],
        _top, _bottom, [buttons.topAnchor constraintGreaterThanOrEqualToAnchor:words.bottomAnchor constant:kBetween],
        [buttons.widthAnchor constraintEqualToAnchor:words.widthAnchor], [buttons.centerXAnchor constraintEqualToAnchor:page.centerXAnchor],
    ]];
    [self p_fit];
}
// The window's, because what a view gets depends on what TikTok put around it.
- (UIEdgeInsets)p_safe { return self.window.safeAreaInsets; }
// Clear of TikTok's tabs, which lie on top at both ends, and on one screen.
- (void)p_fit {
    if (!_page) return;
    UIEdgeInsets safe = [self p_safe];
    _top.constant = safe.top + 58;
    _bottom.constant = safe.bottom + 70;
    CGSize size = self.bounds.size;
    if (size.height < 1 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) return;       // very large text scrolls
    CGSize wide = CGSizeMake(MIN(size.width - 56, 380), UILayoutFittingCompressedSize.height);
    CGFloat (^tall)(UIView *) = ^CGFloat(UIView *v) { return [v systemLayoutSizeFittingSize:wide withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height; };
    CGFloat room = size.height - _top.constant - kBetween - tall(_page.subviews[1]) - _bottom.constant;
    while (self.spare.count && tall(_page.subviews[0]) > room + 0.5) {
        dispatch_block_t less = self.spare.firstObject;
        self.spare = [self.spare subarrayWithRange:NSMakeRange(1, self.spare.count - 1)];
        less();
    }
}
- (void)layoutSubviews { [self p_fit]; [super layoutSubviews]; }
- (void)didMoveToWindow { [super didMoveToWindow]; [self setNeedsLayout]; }
- (BOOL)isOutside:(UIGestureRecognizer *)other { return other.view && ![other.view isDescendantOfView:self]; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return g == self.stop && [other isKindOfClass:[UIPanGestureRecognizer class]] && [self isOutside:other];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return g == self.stop && ![self isOutside:other];
}
@end

#pragma mark - How long this time?

@implementation SovSessionAskCard

- (instancetype)initWithVideos:(NSInteger)videos minutes:(NSInteger)minutes last:(SovPlan)last { return [self initWithVideos:videos minutes:minutes last:last why:nil]; }
- (instancetype)initWithVideos:(NSInteger)videos minutes:(NSInteger)minutes last:(SovPlan)last why:(NSString *)why {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    UIView *dim = [UIView new];
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    dim.translatesAutoresizingMaskIntoConstraints = NO;
    [dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(skipped)]];
    [self addSubview:dim];

    __weak SovSessionAskCard *weakSelf = self;
    NSArray *choices = @[@[@(SovPlanVideos), sovCount(videos, @"video", @"videos")],
                         @[@(SovPlanMinutes), sovCount(minutes, @"minute", @"minutes")],
                         @[@(SovPlanOpen), @"Until I stop scrolling"]];
    UILabel *title = sovLabel(@"How long this time?", UIFontTextStyleTitle2, UIFontDescriptorTraitBold, UIColor.labelColor);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    SovLineIcon *icon = [SovLineIcon new];
    [icon symbol:@"hourglass" color:[UIColor colorWithRed:0.38 green:0.36 blue:0.90 alpha:1]];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[icon]];
    top.axis = UILayoutConstraintAxisVertical; top.alignment = UIStackViewAlignmentCenter;
    NSMutableArray *rows = [NSMutableArray arrayWithObjects:top, title, nil];
    UILabel *reason = why.length ? sovLabel(why, UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor) : nil;
    if (reason) [rows addObject:reason];
    for (NSArray *c in choices) {
        SovPlan plan = (SovPlan)[c[0] integerValue];
        UIButton *b = sovButton(c[1], plan == last, ^{ [weakSelf pick:plan remember:YES]; });
        if (plan == last) b.accessibilityHint = @"Your last choice";
        // No limit is not the end of it while the fade is on: two things that stop a feed, on one card.
        NSString *fade = plan == SovPlanOpen ? [[SovereignCalm shared] fadeAhead] : nil;
        if (fade) {
            UIButtonConfiguration *two = b.configuration;
            two.subtitle = fade; two.titleAlignment = UIButtonConfigurationTitleAlignmentCenter; two.titlePadding = 2;
            two.contentInsets = NSDirectionalEdgeInsetsMake(10, 16, 10, 16);
            UIColor *quiet = [(plan == last ? UIColor.blackColor : UIColor.whiteColor) colorWithAlphaComponent:0.65];
            two.subtitleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
                NSMutableDictionary *a = [in mutableCopy];
                a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; a[NSForegroundColorAttributeName] = quiet;
                return a;
            };
            b.configuration = two;
        }
        [rows addObject:b];
    }
    UIStackView *stack = sovStack(rows, UILayoutConstraintAxisVertical, 10);
    [stack setCustomSpacing:12 afterView:top];
    [stack setCustomSpacing:reason ? 6 : 18 afterView:title];
    if (reason) [stack setCustomSpacing:18 afterView:reason];

    UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:SovCardGlass()];
    card.layer.cornerRadius = 40;
    card.contentView.backgroundColor = [UIColor colorWithWhite:0.07 alpha:0.5];
    card.layer.borderWidth = 0.5; card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:stack];
    [self addSubview:card];
    // Below the card, so that nothing moves under a finger when it comes a moment later.
    self.ahead.translatesAutoresizingMaskIntoConstraints = NO;
    self.ahead.textColor = UIColor.labelColor;
    [self addSubview:self.ahead];
    NSLayoutConstraint *wide = [card.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-48];
    wide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [dim.topAnchor constraintEqualToAnchor:self.topAnchor], [dim.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [dim.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [dim.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:24],
        [stack.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-20],
        [stack.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-20],
        [card.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [card.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        wide, [card.widthAnchor constraintLessThanOrEqualToConstant:380],
        [self.ahead.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:16],
        [self.ahead.leadingAnchor constraintEqualToAnchor:card.leadingAnchor], [self.ahead.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
    ]];
    return self;
}

- (void)pick:(SovPlan)plan remember:(BOOL)remember {
    void (^pick)(SovPlan, BOOL) = self.onPick;
    self.onPick = nil;   // one answer
    if (pick) pick(plan, remember);
}
// A tap beside the card means "not now": no limit, and nothing to remember.
- (void)skipped { [self pick:SovPlanOpen remember:NO]; }
- (BOOL)accessibilityPerformEscape { [self skipped]; return YES; }
@end

#pragma mark - Hold for five more

@interface SovSessionHold : UIControl
@property (nonatomic, copy) dispatch_block_t onHeld;
- (instancetype)initWithTitle:(NSString *)title seconds:(NSTimeInterval)seconds;
@end

@implementation SovSessionHold {
    UIView *_fill;
    UILabel *_label;
    NSTimeInterval _seconds;
    NSTimer *_timer;
}
- (instancetype)initWithTitle:(NSString *)title seconds:(NSTimeInterval)seconds {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _seconds = seconds;
    self.backgroundColor = UIColor.tertiarySystemFillColor;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _fill = [UIView new];
    _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.28];
    _fill.userInteractionEnabled = NO;
    [self addSubview:_fill];
    _label = sovLabel(title, UIFontTextStyleHeadline, 0, UIColor.whiteColor);
    _label.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_label];
    [NSLayoutConstraint activateConstraints:@[
        [_label.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [_label.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [_label.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
        [_label.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:52],
    ]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = @"Five more minutes";
    self.accessibilityHint = [NSString stringWithFormat:@"Double-tap, then wait %.0f seconds", ceil(seconds)];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_timer) _fill.frame = CGRectMake(0, 0, 0, self.bounds.size.height);
}
- (void)fill {
    if (_timer) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    __weak SovSessionHold *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:_seconds repeats:NO block:^(NSTimer *t) { [weakSelf held]; }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    _fill.frame = CGRectMake(0, 0, 0, self.bounds.size.height);
    UIView *fill = _fill;
    CGRect full = self.bounds;
    [UIView animateWithDuration:_seconds delay:0 options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ fill.frame = full; } completion:nil];
}
- (void)letGo {
    if (!_timer) return;
    [_timer invalidate];
    _timer = nil;
    UIView *fill = _fill;
    CGFloat h = self.bounds.size.height;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ fill.frame = CGRectMake(0, 0, 0, h); } completion:nil];
}
- (void)held {
    _timer = nil;
    self.userInteractionEnabled = NO;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    dispatch_block_t held = self.onHeld;
    self.onHeld = nil;
    if (held) held();
}
- (void)willMoveToWindow:(UIWindow *)window { [super willMoveToWindow:window]; if (!window) [self letGo]; }
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event { [self fill]; return YES; }
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (CGRectContainsPoint(CGRectInset(self.bounds, -30, -30), [touch locationInView:self])) return YES;
    [self letGo];
    return NO;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event { [self letGo]; }
- (void)cancelTrackingWithEvent:(UIEvent *)event { [self letGo]; }
// VoiceOver and Switch Control cannot hold, so a double-tap waits the same time.
- (BOOL)accessibilityActivate { [self fill]; return YES; }
@end

#pragma mark - The end card

@implementation SovSessionEndCard {
    SovSessionState *_state;
    NSString *_reopens;
    UILabel *_title, *_line, *_hint;
    UIView *_numbers;
    UIButton *_done, *_week;
    UIImageView *_symbol;
    NSArray<dispatch_block_t> *_spareAtRest;
}

static UIView *sovNumber(NSString *value, NSString *caption) {
    UILabel *v = sovLabel(value, UIFontTextStyleTitle1, UIFontDescriptorTraitBold, UIColor.labelColor);
    v.numberOfLines = 1;
    v.adjustsFontSizeToFitWidth = YES;
    v.minimumScaleFactor = 0.5;
    UIStackView *s = sovStack(@[v, sovLabel(caption, UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor)], UILayoutConstraintAxisVertical, 2);
    s.isAccessibilityElement = YES;
    s.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", value, caption];
    return s;
}

- (instancetype)initWithState:(SovSessionState *)state cutoff:(NSString *)cutoff reopens:(NSString *)reopens {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _state = state;
    _reopens = reopens;
    __weak SovSessionEndCard *weakSelf = self;

    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    back.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:back];
    [NSLayoutConstraint activateConstraints:@[
        [back.topAnchor constraintEqualToAnchor:self.topAnchor], [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    ]];

    BOOL night = state.ended == SovEndNight;
    _symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:night ? @"moon.stars" : @"checkmark.circle"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightLight]]];
    _symbol.tintColor = UIColor.secondaryLabelColor;
    _symbol.contentMode = UIViewContentModeCenter;
    _title = sovLabel([state titleWithCutoff:cutoff], UIFontTextStyleTitle1, UIFontDescriptorTraitBold, UIColor.labelColor);
    _title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *numbers = sovStack(@[sovNumber(sovDuration(state.seconds), @"in For You"),
                                      sovNumber(@(state.videos).stringValue, state.videos == 1 ? @"video" : @"videos")], UILayoutConstraintAxisHorizontal, 16);
    numbers.distribution = UIStackViewDistributionFillEqually;
    _numbers = numbers;
    _numbers.hidden = state.videos == 0;
    _line = sovLabel([state madeOf] ?: (night ? @"You asked For You to stop around now." : @""), UIFontTextStyleBody, 0, UIColor.secondaryLabelColor);
    UIStackView *words = sovStack(@[_symbol, _title, _numbers, _line, self.ahead], UILayoutConstraintAxisVertical, 14);
    SovAfterLine *after = [SovAfterLine line];
    if (after) { [words insertArrangedSubview:after atIndex:4]; self.ahead.hidden = YES; self.ahead.alpha = 0; }
    SovRecapStrip *strip = [[SovereignRecap shared] strip];
    if (strip) { [words insertArrangedSubview:strip atIndex:after ? 5 : 4]; self.ahead.hidden = YES; self.ahead.alpha = 0; _symbol.hidden = YES; }        // there is not room for everything
    [words setCustomSpacing:22 afterView:_title];
    [words setCustomSpacing:16 afterView:_numbers];
    if (after || strip) [words setCustomSpacing:22 afterView:_line];
    if (after) [words setCustomSpacing:22 afterView:after];

    _done = sovButton(@"Done", YES, ^{ if (weakSelf.onDone) weakSelf.onDone(); });
    SovSessionHold *hold = [[SovSessionHold alloc] initWithTitle:@"Hold to scroll for five more minutes" seconds:state.holdForExtension];
    hold.onHeld = ^{ if (weakSelf.onMore) weakSelf.onMore(); };
    _hint = sovLabel(@"You have to hold a little longer each time.", UIFontTextStyleFootnote, 0, UIColor.secondaryLabelColor);
    _hint.hidden = state.extensions == 0;
    UIButtonConfiguration *link = [UIButtonConfiguration plainButtonConfiguration];
    link.title = @"See how my week went";
    link.baseForegroundColor = UIColor.secondaryLabelColor;
    link.buttonSize = UIButtonConfigurationSizeMedium;
    _week = [UIButton buttonWithConfiguration:link primaryAction:[UIAction actionWithHandler:^(UIAction *a) { if (weakSelf.onWeek) weakSelf.onWeek(); }]];
    [_week.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    _week.hidden = YES;
    UIStackView *buttons = sovStack(@[_done, hold, _hint, _week], UILayoutConstraintAxisVertical, 12);

    UILabel *line = _line;
    UIImageView *symbol = _symbol;
    dispatch_block_t plain = ^{ symbol.hidden = YES; }, small = ^{ strip.small = YES; }, fewer = ^{ line.hidden = YES; }, alone = ^{ after.hidden = YES; }, bare = ^{ strip.hidden = YES; };
    [self layWords:words buttons:buttons lift:70 spare:@[plain, small, fewer, alone, bare]];
    _spareAtRest = @[plain, small, bare, alone];
    if (state.rested) [self rest];
    return self;
}

- (void)setOnWeek:(dispatch_block_t)onWeek {
    _onWeek = [onWeek copy];
    _week.hidden = !onWeek;
}

- (void)rest {
    _title.text = @"See you later";
    _symbol.image = [UIImage systemImageNamed:@"moon.zzz" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightLight]];
    _line.text = _state.ended == SovEndNight
        ? [NSString stringWithFormat:@"For You comes back at %@. Messages, search and your profile still work.", _reopens]
        : @"For You comes back after you\u2019ve been away for half an hour. Messages, search and your profile still work.";
    _symbol.hidden = _line.hidden = NO;       // there is room again without the numbers and the button
    self.spare = _spareAtRest;
    _numbers.hidden = YES;
    self.ahead.hidden = YES;
    _done.hidden = YES;
    [self setNeedsLayout];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _title);
}
@end

#pragma mark - Session settings

@implementation SovSessionController {
    UIDatePicker *_picker;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Session";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    [[SovereignSession shared] freshen];
    _picker = [UIDatePicker new];
    _picker.datePickerMode = UIDatePickerModeTime;
    _picker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    _picker.accessibilityLabel = @"Cutoff";
    NSInteger m = [SovereignSession cutoff];
    _picker.date = [[NSCalendar currentCalendar] dateBySettingHour:m / 60 minute:m % 60 second:0 ofDate:[NSDate date] options:0] ?: [NSDate date];
    [_picker addTarget:self action:@selector(cutoffChanged) forControlEvents:UIControlEventValueChanged];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)cutoffChanged {
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:_picker.date];
    [ud() setInteger:c.hour * 60 + c.minute forKey:kCutoff];
    UITableViewHeaderFooterView *foot = [self.tableView footerViewForSection:2];
    foot.textLabel.text = [self tableView:self.tableView titleForFooterInSection:2];
    [foot setNeedsLayout];
}

// One sitting, seen from here: a limit is running, it is used up, or neither.
- (BOOL)isRunning {
    SovSessionState *s = [SovereignSession shared].state;
    return !s.ended && s.plan != SovPlanNone && sovAsks();
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? ([self isRunning] ? 2 : 1) : s == 1 ? 4 : 3; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @[@"Now", @"How long", @"At night"][s]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0) return [[SovereignAhead costIn:[SovereignSession shared].feed withCurrent:NO] stringByAppendingString:@", if you stay as long as TikTok expects."];
    if (s == 1) {
        NSString *card = @"These are the options on the card. If Ask how long I want to scroll is on, you\u2019ll see the card when For You opens, and again when you\u2019ve been gone for half an hour.";
        return SovereignWeather.on ? [card stringByAppendingString:@" You\u2019re following the weather, so the card may make it a little shorter or longer."] : card;
    }
    if (s == 2) return [NSString stringWithFormat:@"For You is off from %@ to %@. Everything else keeps working.", sovClock([SovereignSession cutoff]), sovClock(kMorning)];
    return nil;
}

- (UITableViewCell *)cell:(NSString *)title detail:(NSString *)detail {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *k = [UIListContentConfiguration subtitleCellConfiguration];
    k.text = title;
    k.secondaryText = detail;
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    c.contentConfiguration = k;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}

- (UITableViewCell *)cell:(NSString *)title on:(BOOL)on changed:(void (^)(BOOL on))changed {
    UITableViewCell *c = [self cell:title detail:nil];
    UISwitch *s = [UISwitch new];
    s.on = on;
    s.accessibilityLabel = title;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) { changed(((UISwitch *)a.sender).on); }] forControlEvents:UIControlEventValueChanged];
    c.accessoryView = s;
    return c;
}

- (UITableViewCell *)cellForKey:(NSString *)key title:(NSString *)title {
    __weak typeof(self) me = self;
    return [self cell:title on:[SovereignManager on:key] changed:^(BOOL on) {
        [ud() setBool:on forKey:key];
        [me redrawNow];
    }];
}

// The first section says what the switches and numbers below it add up to.
- (void)redrawNow {
    [[SovereignSession shared] freshen];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
}

- (UITableViewCell *)amountCell:(NSString *)key unit:(NSString *)unit {
    NSInteger now = MAX([ud() integerForKey:key], 1);
    UITableViewCell *c = [self cell:[NSString stringWithFormat:@"%ld %@", (long)now, unit] detail:nil];
    UIStepper *s = [UIStepper new];
    s.minimumValue = 5; s.maximumValue = 100; s.stepValue = 5; s.value = now;
    s.accessibilityLabel = unit;
    __weak UITableViewCell *weakCell = c;
    __weak typeof(self) me = self;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
        NSInteger v = (NSInteger)((UIStepper *)a.sender).value;
        [ud() setInteger:v forKey:key];
        UIListContentConfiguration *k = (UIListContentConfiguration *)weakCell.contentConfiguration;
        k.text = [NSString stringWithFormat:@"%ld %@", (long)v, unit];
        weakCell.contentConfiguration = k;
        [me redrawNow];
    }] forControlEvents:UIControlEventValueChanged];
    c.accessoryView = s;
    return c;
}

- (UITableViewCell *)button:(NSString *)title detail:(NSString *)detail {
    UITableViewCell *c = [self cell:title detail:detail];
    UIListContentConfiguration *k = (UIListContentConfiguration *)c.contentConfiguration;
    k.textProperties.color = UIColor.systemBlueColor;
    c.contentConfiguration = k;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    c.accessibilityTraits = UIAccessibilityTraitButton;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    SovSessionState *state = [SovereignSession shared].state;
    switch (ip.section * 10 + ip.row) {
        case 0: {
            if (!state.ended && ![self isRunning]) {
                return [self button:@"Start a scrolling session" detail:[NSString stringWithFormat:@"Pick %@ or %@", sovCount([SovereignWeather.shared bend:MAX([ud() integerForKey:kVideos], 1)], @"video", @"videos"), sovCount([SovereignWeather.shared bend:MAX([ud() integerForKey:kMinutes], 1)], @"minute", @"minutes")]];
            }
            NSString *spent = [sovDuration(state.seconds) stringByAppendingString:@" in For You"];
            if (state.ended || state.plan != SovPlanVideos) spent = [spent stringByAppendingFormat:@", %@", sovCount(state.videos, @"video", @"videos")];
            return [self cell:state.ended ? @"Your feed is taking a break" : state.progressText detail:state.seconds >= 1 || state.videos ? spent : nil];
        }
        case 1:  return [self button:@"End this session now" detail:nil];
        case 10: return [self cellForKey:kAsk title:@"Ask how long I want to scroll"];
        case 11: return [self amountCell:kVideos unit:@"videos"];
        case 12: return [self amountCell:kMinutes unit:@"minutes"];
        case 13: return [self cellForKey:kNoLine title:@"Hide the progress line"];
        case 20: {
            UITableViewCell *c = [self cell:@"Stop my feed at" detail:nil];
            [_picker sizeToFit];
            c.accessoryView = _picker;
            return c;
        }
        case 21: return [self cell:@"Only stop my feed tonight" on:[SovereignSession tonightIsSet] changed:^(BOOL on) { [SovereignSession setTonight:on]; }];
        default: return [self cellForKey:kNight title:@"Stop my feed every night"];
    }
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section) return;
    BOOL running = [self isRunning];
    if (running ? ip.row != 1 : [SovereignSession shared].state.ended != SovEndNone) return;
    [self dismissViewControllerAnimated:YES completion:^{
        SovereignSession *s = [SovereignSession shared];
        if (!running) { [s startNow]; return; }
        [s endWith:SovEndManual];
        [s save];
    }];
}
@end
