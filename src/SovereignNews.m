#import "SovereignNews.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"

NSString *const SovVersion = @"1.0.1";
NSNotificationName const SovNewsNotification = @"SovNews";
static NSString *const kOn = @"sov_news", *const kState = @"sov_newsState";
static NSString *const kAsk = @"https://api.github.com/repos/SovereignTweak/Sovereign/releases/latest";      // no drafts, no test versions
static NSString *const kPage = @"https://github.com/SovereignTweak/Sovereign/releases/latest";
static NSString *const kFile = @"https://raw.githubusercontent.com/SovereignTweak/Sovereign/main/news.json";
static NSString *const kOurs = @"https://github.com/SovereignTweak/Sovereign";
static const NSTimeInterval kEvery = 24 * 3600, kAgain = 3600, kBadge = 3 * 24 * 3600;   // ask again after, try again after a failure, and show the badge for

static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }

// "v1.0.2" is 1.0.2. Anything that is not just numbers is not for everybody ("1.1-beta").
static NSString *sovNumbers(id tag) {
    if (![tag isKindOfClass:NSString.class]) return nil;
    NSString *t = [tag hasPrefix:@"v"] ? [tag substringFromIndex:1] : tag;
    return [t rangeOfString:@"^[0-9]{1,4}(\\.[0-9]{1,4}){0,3}$" options:NSRegularExpressionSearch].length ? t : nil;
}

// The first real sentence of the release notes, without the Markdown.
static NSString *sovFirstLine(id notes) {
    if (![notes isKindOfClass:NSString.class]) return nil;
    for (NSString *raw in [notes componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *t = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!t.length || [@"#`|<!>=" rangeOfString:[t substringToIndex:1]].length) continue;
        t = [t stringByReplacingOccurrencesOfString:@"^[-*+] +" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, t.length)];
        t = [t stringByReplacingOccurrencesOfString:@"\\[([^\\]]*)\\]\\([^)]*\\)" withString:@"$1" options:NSRegularExpressionSearch range:NSMakeRange(0, t.length)];
        t = [t stringByReplacingOccurrencesOfString:@"[*`]" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, t.length)];
        t = [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (t.length < 3) continue;
        if (t.length <= 110) return t;
        NSRange space = [t rangeOfString:@" " options:NSBackwardsSearch range:NSMakeRange(0, 108)];
        return [[t substringToIndex:space.length ? space.location : 108] stringByAppendingString:@"\u2026"];
    }
    return nil;
}

#pragma mark - Announcements

static NSString *sovText(id v, NSUInteger most) {
    NSString *t = [v isKindOfClass:NSString.class] ? [v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
    return t.length && t.length <= most ? t : nil;
}
static NSDate *sovLastMoment(id day) {
    if (!sovText(day, 10)) return nil;
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd"; f.lenient = NO;
    return [[f dateFromString:day] dateByAddingTimeInterval:24 * 3600];
}

@implementation SovAnnouncement
// nil when it is not for this version, not for today, or not written the way it has to be.
+ (instancetype)from:(id)d now:(NSDate *)now {
    if (![d isKindOfClass:NSDictionary.class]) return nil;
    NSString *ident = sovText(d[@"id"], 60), *title = sovText(d[@"title"], 60);
    double left = [sovLastMoment(d[@"until"]) timeIntervalSinceDate:now];
    if (!ident || !title || !(left > 0 && left < 62 * 24 * 3600)) return nil;
    if (d[@"upTo"] && (!sovNumbers(d[@"upTo"]) || [SovereignNews is:SovVersion newerThan:d[@"upTo"]])) return nil;
    SovAnnouncement *a = [self new];
    a->_ident = ident; a->_title = title; a->_text = sovText(d[@"text"], 500);
    NSString *link = sovText(d[@"link"], 200);
    if ([link isEqual:kOurs] || [link hasPrefix:[kOurs stringByAppendingString:@"/"]]) a->_link = [NSURL URLWithString:link];
    return a;
}
@end

#pragma mark -

@implementation SovereignNews { NSDate *_tried; BOOL _asking; }

+ (instancetype)shared { static SovereignNews *me; static dispatch_once_t once; dispatch_once(&once, ^{ me = [self new]; }); return me; }
- (instancetype)init {
    if ((self = [super init])) {
        _clock = ^{ return [NSDate date]; };
        _fetch = ^(NSURL *url, void (^then)(id)) {
            NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
            c.HTTPAdditionalHeaders = @{@"User-Agent": @"Sovereign", @"Accept": @"application/vnd.github+json", @"Accept-Language": @"en"};        // or it would say TikTok, which phone, and which language
            c.HTTPShouldSetCookies = NO; c.timeoutIntervalForRequest = 12; c.timeoutIntervalForResource = 30;
            NSURLSession *s = [NSURLSession sessionWithConfiguration:c];
            [[s dataTaskWithURL:url completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                BOOL ok = d.length && d.length < 400000 && [r isKindOfClass:NSHTTPURLResponse.class] && [(NSHTTPURLResponse *)r statusCode] == 200;
                then(ok ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil);
            }] resume];
            [s finishTasksAndInvalidate];
        };
    }
    return self;
}
+ (BOOL)on { return [SovereignManager on:kOn]; }

+ (void)install {
    [ud() registerDefaults:@{kOn: @YES}];
    // Not while TikTok is busy starting.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [SovereignNews.shared freshen]; });
    }];
}

+ (NSArray<NSDictionary *> *)rows {
    return @[@{@"key": kOn, @"title": @"Tell me about new versions", @"was": @"update updates upgrade release github check notify notification news announcement announcements",
               @"detail": @"And the rare thing everyone should know. Once a day, Sovereign asks GitHub, and if there\u2019s something, the button gets a blue badge. GitHub sees your IP address, and nothing about you."}];
}

+ (BOOL)is:(NSString *)version newerThan:(NSString *)other {
    NSArray<NSString *> *a = [sovNumbers(version) componentsSeparatedByString:@"."], *b = [sovNumbers(other) componentsSeparatedByString:@"."];
    if (!a || !b) return NO;
    for (NSUInteger i = 0; i < MAX(a.count, b.count); i++) {
        NSInteger x = i < a.count ? a[i].integerValue : 0, y = i < b.count ? b[i].integerValue : 0;
        if (x != y) return x > y;
    }
    return NO;
}

#pragma mark What we know

- (id)p_known:(NSString *)key as:(Class)cls { id v = [ud() dictionaryForKey:kState][key]; return [v isKindOfClass:cls] ? v : nil; }
- (NSString *)newer {
    NSString *v = [self p_known:@"latest" as:NSString.class];
    return [SovereignNews is:v newerThan:SovVersion] ? v : nil;       // nil again by itself once it is installed
}
- (NSString *)line { NSString *l = self.newer ? [self p_known:@"line" as:NSString.class] : nil; return l.length ? l : nil; }
- (NSDate *)asked { return [self p_known:@"asked" as:NSDate.class]; }
- (SovAnnouncement *)announcement {
    NSArray *done = [self p_known:@"read" as:NSArray.class];
    for (id d in [self p_known:@"told" as:NSArray.class]) {
        SovAnnouncement *a = [SovAnnouncement from:d now:self.clock()];
        if (a && ![done containsObject:a.ident]) return a;
    }
    return nil;
}
- (void)read:(SovAnnouncement *)a from:(UIViewController *)from {
    NSArray *done = [[self p_known:@"read" as:NSArray.class] ?: @[] arrayByAddingObject:a.ident];
    [self p_keep:@{@"read": [done subarrayWithRange:NSMakeRange(MAX((NSInteger)done.count - 30, 0), MIN(done.count, 30))]}];
    UIAlertController *box = [UIAlertController alertControllerWithTitle:a.title message:a.text preferredStyle:UIAlertControllerStyleAlert];
    if (a.link) [box addAction:[UIAlertAction actionWithTitle:@"Read more" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIApplication.sharedApplication openURL:a.link options:@{} completionHandler:nil]; }]];
    UIAlertAction *ok = [UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil];
    [box addAction:ok];
    [from presentViewController:box animated:YES completion:nil];
}
- (BOOL)unseen {
    if (![SovereignNews on]) return NO;
    SovAnnouncement *a = self.announcement;
    if (a && ![[self p_known:@"seenNote" as:NSString.class] isEqual:a.ident]) return YES;
    NSString *v = self.newer;
    if (!v || [[self p_known:@"seen" as:NSString.class] isEqual:v]) return NO;
    return fabs([self.clock() timeIntervalSinceDate:[self p_known:@"found" as:NSDate.class] ?: NSDate.distantPast]) < kBadge;
}
- (void)p_keep:(NSDictionary *)more {
    NSMutableDictionary *d = [[ud() dictionaryForKey:kState] ?: @{} mutableCopy];
    [d addEntriesFromDictionary:more];
    [ud() setObject:d forKey:kState];
    [NSNotificationCenter.defaultCenter postNotificationName:SovNewsNotification object:nil];
}
- (void)seen { if (self.unseen) [self p_keep:@{@"seen": self.newer ?: @"", @"seenNote": self.announcement.ident ?: @""}]; }

#pragma mark Asking

- (void)freshen {
    if (![SovereignNews on] || _asking) return;
    NSDate *t = self.clock();
    if (self.asked && fabs([t timeIntervalSinceDate:self.asked]) < kEvery) return;
    if (_tried && fabs([t timeIntervalSinceDate:_tried]) < kAgain) return;
    [self look:nil];
}
- (void)look:(void (^)(BOOL))then {
    if (_asking) return;          // the answer is on its way
    _asking = YES; _tried = self.clock();
    void (^fetch)(NSURL *, void (^)(id)) = self.fetch;
    fetch([NSURL URLWithString:kAsk], ^(id json) { fetch([NSURL URLWithString:kFile], ^(id file) { dispatch_async(dispatch_get_main_queue(), ^{
        self->_asking = NO;
        BOOL answered = NO;
        // Nobody needs this badly enough to lose TikTok over it.
        @try { answered = [self p_took:json file:file]; }
        @catch (NSException *e) { [SovereignInspector log:[@"news: " stringByAppendingString:e.reason ?: e.name]]; [ud() removeObjectForKey:kState]; }
        if (then) then(answered);
    }); }); });
}
// NO when GitHub did not say which release is the newest.
- (BOOL)p_took:(id)json file:(id)file {
    NSDictionary *r = [json isKindOfClass:NSDictionary.class] ? json : nil;
    NSString *v = sovNumbers(r[@"tag_name"]);
    [SovereignInspector log:[@"news: " stringByAppendingString:v ?: @"no answer"]];
    if (v) {
        NSMutableDictionary *k = [@{@"asked": self.clock(), @"latest": v, @"line": sovFirstLine(r[@"body"]) ?: @""} mutableCopy];
        if (![[self p_known:@"latest" as:NSString.class] isEqual:v]) k[@"found"] = self.clock();
        _tried = nil;
        [self p_keep:k];
    }
    // An answer without announcements takes the old ones back. No answer leaves them.
    id told = [file isKindOfClass:NSDictionary.class] ? file[@"announcements"] : nil;
    if ([told isKindOfClass:NSArray.class]) {
        NSMutableArray *good = [NSMutableArray array];
        for (id d in told) if (good.count < 5 && [SovAnnouncement from:d now:self.clock()]) {
            NSMutableDictionary *k = [NSMutableDictionary dictionary];
            for (NSString *key in @[@"id", @"title", @"text", @"until", @"upTo", @"link"]) if ([d[key] isKindOfClass:NSString.class]) k[key] = d[key];
            [good addObject:k];
        }
        if (![good isEqual:[self p_known:@"told" as:NSArray.class] ?: @[]]) [self p_keep:@{@"told": good}];
    }
    return v != nil;
}

- (void)open { [UIApplication.sharedApplication openURL:[NSURL URLWithString:kPage] options:@{} completionHandler:nil]; }
@end
