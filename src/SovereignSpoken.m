#import "SovereignSpoken.h"
#import "SovereignTranslate.h"
#import "SovereignAdvance.h"
#import "SovereignInspector.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignNote.h"
#import "SovereignPace.h"
#import "SovereignPlayer.h"
#import "SovereignRules.h"
#import "SovereignSession.h"
#import <objc/message.h>
#import <stdatomic.h>
#import <os/lock.h>

static NSString *const kOn = @"sov_spoken";
static NSString *const kMute = @"sov_mute_spoken";
static NSString *const kAll = @"sov_spoken_all";
static const int kSkips = 3;                             // in a row for a spoken word, then one plays
static const NSUInteger kMost = 256 * 1024;      // bytes. Ten minutes of speech is about 30 KB
static const NSUInteger kKept = 200;             // videos whose text stays in memory
static const NSUInteger kLine = 84;              // characters, about two lines on the screen
NSTimeInterval SovSpokenLook = 1.5;                     // on screen this long before anything is read, unless words are muted
static const NSTimeInterval kSeen = 3;           // and this long before the text goes into History. Less is a skip there
static const NSTimeInterval kLate = 6;           // someone is watching by now: a muted word no longer takes it away

#pragma mark - Reading a caption file

@interface SovSaidLine ()
@property (nonatomic, readwrite) double start, end;
@property (nonatomic, readwrite, copy) NSString *text;
@end
@implementation SovSaidLine
+ (instancetype)at:(double)start text:(NSString *)text {
    SovSaidLine *l = [self new];
    l.start = start;
    l.text = text;
    return l;
}
@end

// "00:01:02.345", "01:02.3" or "00:01:02,345". -1 if it is not a time.
static double sovStamp(NSString *s) {
    NSArray<NSString *> *parts = [[s stringByReplacingOccurrencesOfString:@"," withString:@"."] componentsSeparatedByString:@":"];
    if (parts.count < 2 || parts.count > 3) return -1;
    double t = 0;
    for (NSString *p in parts) {
        double n;
        NSScanner *scan = [NSScanner scannerWithString:p];
        scan.charactersToBeSkipped = nil;
        if (!p.length || ![scan scanDouble:&n] || !scan.atEnd || !isfinite(n) || n < 0) return -1;
        t = t * 60 + n;
    }
    return t < 360000 ? t : -1;
}

static NSString *sovPlain(NSString *s) {
    static NSRegularExpression *marks, *gaps;
    static NSArray<NSArray<NSString *> *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = [NSRegularExpression regularExpressionWithPattern:@"</?(c|i|b|u|v|ruby|rt|lang|font)([ .][^>]*)?>|<[0-9:.]+>|\\{\\\\[^}]*\\}" options:NSRegularExpressionCaseInsensitive error:nil];
        gaps = [NSRegularExpression regularExpressionWithPattern:@"[\\s\\u0000-\\u001F\\u200B\\u200E\\u200F\\u2028\\u2029\\uFEFF]+" options:0 error:nil];
        // One kind of apostrophe, so a search for don't finds it. &amp; last, or "&amp;lt;" would become "<".
        names = @[@[@"&lt;", @"<"], @[@"&gt;", @">"], @[@"&nbsp;", @" "], @[@"&lrm;", @""], @[@"&rlm;", @""], @[@"&quot;", @"\""], @[@"&apos;", @"'"],
                  @[@"&#39;", @"'"], @[@"&#x27;", @"'"], @[@"&amp;", @"&"], @[@"\u2019", @"'"]];
    });
    s = [marks stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
    for (NSArray *n in names) s = [s stringByReplacingOccurrencesOfString:n[0] withString:n[1]];
    s = [gaps stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return s.length > 1000 ? [s substringToIndex:[s rangeOfComposedCharacterSequenceAtIndex:1000].location] : s;
}

// Scripts written without spaces between the words.
static BOOL sovTight(unichar c) { return (c >= 0x0E00 && c <= 0x0EFF) || (c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF); }

static BOOL sovSentenceEnds(NSString *s) {
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"')]\u201D "]];
    return s.length && [@".!?\u2026\u3002\uFF01\uFF1F\u0964" rangeOfString:[s substringFromIndex:s.length - 1]].length;
}

NSArray<SovSaidLine *> *sovReadCaptions(NSData *file) {
    if (!file.length || file.length > kMost) return @[];
    NSString *text = [[NSString alloc] initWithData:file encoding:NSUTF8StringEncoding];
    if (!text) [NSString stringEncodingForData:file encodingOptions:@{NSStringEncodingDetectionSuggestedEncodingsKey: @[@(NSUTF8StringEncoding)], NSStringEncodingDetectionAllowLossyKey: @YES}
                               convertedString:&text usedLossyConversion:NULL];
    text = [[text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];

    NSMutableArray<NSArray *> *cues = [NSMutableArray array];      // start, end, text
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    __block double start = -1, end = -1;
    void (^close)(void) = ^{
        NSString *s = start >= 0 ? sovPlain([words componentsJoinedByString:@" "]) : nil;
        if (s.length && cues.count < 5000) [cues addObject:@[@(start), @(MAX(start, end)), s]];
        [words removeAllObjects];
        start = -1;
    };
    // A piece begins at "time --> time" and ends at an empty line. The heading, notes,
    // styles and numbers around the pieces are never inside one, so they fall away.
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *bare = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!bare.length) { close(); continue; }
        NSRange arrow = [bare rangeOfString:@"-->"];
        if (arrow.length) {
            NSString *to = [[bare substringFromIndex:NSMaxRange(arrow)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            double a = sovStamp([[bare substringToIndex:arrow.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]);
            double b = sovStamp([to componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet].firstObject);
            if (a >= 0 && b >= 0) { close(); start = a; end = b; continue; }
        }
        if (start >= 0) [words addObject:bare];
    }
    close();
    [cues sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *x, NSArray *y) { return [x[0] compare:y[0]]; }];

    // A caption is a few words. Join them up to the end of a sentence, a pause or a
    // full line, so that a line can be read, searched and jumped to.
    NSMutableArray<SovSaidLine *> *lines = [NSMutableArray array];
    double until = 0;
    NSArray *before = nil;
    for (NSArray *c in cues) {
        if ([before[0] isEqual:c[0]] && [before[2] isEqual:c[2]]) continue;    // sent twice
        before = c;
        SovSaidLine *last = lines.lastObject;
        NSString *s = c[2];
        if (last && [c[0] doubleValue] - until <= 1.2 && last.text.length + s.length < kLine && ![s hasPrefix:@"-"] && ![s hasPrefix:@">"] && !sovSentenceEnds(last.text)) {
            BOOL tight = sovTight([last.text characterAtIndex:last.text.length - 1]) && sovTight([s characterAtIndex:0]);
            last.text = [NSString stringWithFormat:tight ? @"%@%@" : @"%@ %@", last.text, s];
        } else {
            [lines addObject:[SovSaidLine at:[c[0] doubleValue] text:s]];
        }
        until = [c[1] doubleValue];
        lines.lastObject.end = MAX(lines.lastObject.end, until);
    }
    return lines;
}

NSString *sovClock(double seconds) {
    long s = isfinite(seconds) && seconds > 0 ? (long)seconds : 0;
    return s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, s / 60 % 60, s % 60] : [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}

// In History the text is one column, a line each, and the times another, in tenths of
// a second ("12-35 40-61"): words to search must not have numbers between them.
static NSDictionary *sovPack(NSArray<SovSaidLine *> *lines) {
    NSMutableArray *times = [NSMutableArray array];
    for (SovSaidLine *l in lines) [times addObject:[NSString stringWithFormat:l.end > 0 ? @"%ld-%ld" : @"%ld", lround(l.start * 10), lround(l.end * 10)]];
    return @{@"said": [[lines valueForKey:@"text"] componentsJoinedByString:@"\n"], @"said_at": [times componentsJoinedByString:@" "]};
}
static NSArray<SovSaidLine *> *sovUnpack(id said, id at) {
    if (![said isKindOfClass:[NSString class]] || ![said length]) return nil;
    NSArray<NSString *> *times = [at isKindOfClass:[NSString class]] ? [at componentsSeparatedByString:@" "] : @[];
    NSMutableArray *lines = [NSMutableArray array];
    for (NSString *s in [said componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *t = lines.count < times.count ? [times[lines.count] componentsSeparatedByString:@"-"] : @[@""];
        SovSaidLine *l = [SovSaidLine at:t[0].doubleValue / 10 text:s];
        if (t.count > 1) l.end = t[1].doubleValue / 10;
        [lines addObject:l];
    }
    return lines;
}

#pragma mark - Which captions

// Several addresses for the same file. The first will do.
static NSURL *sovAddress(id caption) {
    id more = sovValue(caption, @"urlList");
    NSString *s = sovString(caption, @"url") ?: ([more isKindOfClass:[NSArray class]] && [[more firstObject] isKindOfClass:[NSString class]] ? [more firstObject] : nil);
    NSURL *url = s ? [NSURL URLWithString:s] : nil;
    return [url.scheme.lowercaseString isEqualToString:@"https"] && url.host.length ? url : nil;
}

id sovPickCaptions(id cla) {
    id list = sovValue(cla, @"captionList");
    if (![list isKindOfClass:[NSArray class]]) return nil;
    NSString *own = sovString(sovValue(cla, @"originalCaptionLanguage"), @"languageCode");
    id best = nil;
    NSInteger top = -1;
    for (id c in (NSArray *)list) {
        NSString *format = sovString(c, @"format").lowercaseString;
        if (!sovAddress(c) || (format && ![@[@"webvtt", @"vtt", @"srt"] containsObject:format])) continue;
        NSInteger n = 0;
        if (sovBool(c, @"isOriginalCaption")) n += 8;
        if (own && [sovString(c, @"languageCode") isEqualToString:own]) n += 4;
        if (!sovInteger(c, @"translationType")) n += 2;
        if (!sovBool(c, @"isAutoGenerated")) n += 1;       // the maker's own words over a machine's
        if (n > top) { top = n; best = c; }
    }
    return best;
}

#pragma mark - One file, one address

@interface SovSaidLoader : NSObject <NSURLSessionDataDelegate>
- (void)load:(NSURL *)url then:(void (^)(NSData *))done;
@end

@implementation SovSaidLoader {
    NSURLSession *_session;
    NSMutableDictionary<NSNumber *, NSArray *> *_going;    // task: data so far, whom to tell. On the session's queue
}
- (instancetype)init {
    if ((self = [super init])) {
        _going = [NSMutableDictionary dictionary];
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.HTTPShouldSetCookies = NO;
        c.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        c.HTTPCookieStorage = nil;
        c.URLCredentialStorage = nil;
        c.URLCache = nil;
        c.timeoutIntervalForRequest = 5;
        c.timeoutIntervalForResource = 8;
        c.allowsConstrainedNetworkAccess = NO;             // Low Data Mode is on: leave it
        NSOperationQueue *q = [NSOperationQueue new];
        q.maxConcurrentOperationCount = 1;
        _session = [NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:q];
    }
    return self;
}
- (void)load:(NSURL *)url then:(void (^)(NSData *))done {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
    r.HTTPShouldHandleCookies = NO;
    [_session.delegateQueue addOperationWithBlock:^{
        NSURLSessionDataTask *t = [self->_session dataTaskWithRequest:r];
        self->_going[@(t.taskIdentifier)] = @[[NSMutableData data], [done copy]];
        [t resume];
    }];
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t willPerformHTTPRedirection:(NSHTTPURLResponse *)r newRequest:(NSURLRequest *)to completionHandler:(void (^)(NSURLRequest *))go {
    go(nil);                                               // that is another address
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveResponse:(NSURLResponse *)r completionHandler:(void (^)(NSURLSessionResponseDisposition))go {
    BOOL ok = [r isKindOfClass:[NSHTTPURLResponse class]] && ((NSHTTPURLResponse *)r).statusCode == 200 && r.expectedContentLength <= (long long)kMost;
    go(ok ? NSURLSessionResponseAllow : NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveData:(NSData *)d {
    NSMutableData *all = _going[@(t.taskIdentifier)][0];
    [all appendData:d];
    if (all.length > kMost) [t cancel];
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didCompleteWithError:(NSError *)e {
    NSArray *mine = _going[@(t.taskIdentifier)];
    _going[@(t.taskIdentifier)] = nil;
    if (mine) ((void (^)(NSData *))mine[1])(e ? nil : mine[0]);
}
@end

// TikTok's own copy, if it has all of it.
@protocol SovMediaCache <NSObject>
+ (BOOL)ls_isStarted;                                      // on TTVideoEngine, B16@0:8
+ (id)ls_getCacheFileInfoByKey:(NSString *)key;            // @24@0:8@16
- (NSInteger)mediaSize;                                    // on TTVideoEngineLocalServerCacheInfo, q16@0:8
- (NSInteger)cacheSizeFromZero;
- (NSString *)localFilePath;
@end

static NSData *sovAlreadyHere(NSString *key) {
    Class engine = NSClassFromString(@"TTVideoEngine");
    if (!key.length || ![engine respondsToSelector:@selector(ls_getCacheFileInfoByKey:)] || ![engine respondsToSelector:@selector(ls_isStarted)]) return nil;
    if (![(Class<SovMediaCache>)engine ls_isStarted]) return nil;   // or it would wait for it
    id<SovMediaCache> info = [(Class<SovMediaCache>)engine ls_getCacheFileInfoByKey:key];
    if (![info respondsToSelector:@selector(mediaSize)] || ![info respondsToSelector:@selector(cacheSizeFromZero)] || ![info respondsToSelector:@selector(localFilePath)]) return nil;
    NSInteger size = info.mediaSize;
    if (size < 1 || size > (NSInteger)kMost || info.cacheSizeFromZero != size) return nil;
    NSString *path = info.localFilePath;
    if (![path isKindOfClass:[NSString class]]) return nil;
    unsigned long long whole = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileSize;
    if (whole < (unsigned long long)size || whole > 4 * kMost) return nil;
    NSData *file = [NSData dataWithContentsOfFile:path];
    return (NSInteger)file.length >= size ? [file subdataWithRange:NSMakeRange(0, size)] : nil;
}

#pragma mark - The text of each video

@interface SovSaidVideo ()
@property (atomic) BOOL passed;                          // a muted word had its say about this one
@property (atomic) BOOL asked, hit;                      // may be fetched; a muted word was found in it
@property (nonatomic) BOOL going, stored;
@property (nonatomic) NSTimeInterval stay;
@property (nonatomic, strong) NSMutableArray *waiting;
@end
@implementation SovSaidVideo
@end

@implementation SovereignSpoken {
    os_unfair_lock _lock;
    NSMutableDictionary<NSString *, SovSaidVideo *> *_videos;    // under _lock
    NSMutableArray<NSString *> *_order;                          // main thread, like everything below
    NSString *_item, *_blocked;                                  // on screen; the last one something skipped
    __weak UIViewController *_page;
    NSTimeInterval _since;
    dispatch_queue_t _queue;
    atomic_int _inRow;                                           // skipped for a spoken word, one after the other
}

+ (instancetype)shared {
    static SovereignSpoken *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _lock = OS_UNFAIR_LOCK_INIT;
        _videos = [NSMutableDictionary dictionary];
        _order = [NSMutableArray array];
        _queue = dispatch_queue_create("tweak.sovereign.spoken", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
        _cached = ^(NSString *key) { return sovAlreadyHere(key) ?: [NSData dataWithContentsOfFile:[SovereignSpoken p_along:key]]; };
        __block SovSaidLoader *loader;                    // made for the first file, on _queue
        _load = ^(NSURL *url, void (^done)(NSData *)) {
            loader = loader ?: [SovSaidLoader new];
            [loader load:url then:done];
        };
    }
    return self;
}
- (SovereignJournal *)journal { return _journal ?: SovereignJournal.shared; }

+ (BOOL)isOn { return [SovereignManager on:kOn]; }

// Captions taken along on a flight, one file each, by TikTok's number for them.
+ (NSString *)p_along:(NSString *)key {
    static NSString *folder; static dispatch_once_t once;
    dispatch_once(&once, ^{ folder = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Sovereign/captions"]; });
    return key ? [folder stringByAppendingPathComponent:[key.lastPathComponent stringByAppendingPathExtension:@"vtt"]] : folder;
}
- (NSString *)takeAlong:(id)model {
    id captions = sovPickCaptions(sovValue(sovValue(model, @"video"), @"cla"));
    NSInteger number = sovInteger(captions, @"subtitleID"); NSURL *url = sovAddress(captions);
    if (!number || !url || ![SovereignSpoken isOn]) return nil;
    NSString *to = [SovereignSpoken p_along:@(number).stringValue];
    dispatch_async(_queue, ^{
        if ([NSFileManager.defaultManager fileExistsAtPath:to] || self.cached(@(number).stringValue)) return;
        self.load(url, ^(NSData *file) {
            if (!file.length || ![self p_isCaptionFile:file]) return;
            [NSFileManager.defaultManager createDirectoryAtPath:to.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
            [file writeToFile:to atomically:YES];
        });
    });
    return @(number).stringValue;
}
+ (void)leaveBehind:(NSArray<NSString *> *)numbers { for (NSString *n in numbers) [NSFileManager.defaultManager removeItemAtPath:[self p_along:n] error:nil]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES, kMute: @YES, kAll: @NO}];
    [SovereignJournal remember:@"said" type:@"TEXT" from:nil];
    [SovereignJournal remember:@"said_at" type:@"TEXT" from:nil];
    [SovereignFeedFilter addRule:^(id model) { return [[SovereignSpoken shared] hitForModel:model]; }];
    [NSNotificationCenter.defaultCenter addObserver:[self shared] selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    [SovereignHub addAction:@"What was said" symbol:@"captions.bubble" order:12 visible:^BOOL { return [SovereignSpoken isOn]; }
                    handler:^(id model, UIViewController *from) { [SovSaidScreen presentFrom:from model:model]; }];
    [SovereignRegistry addSection:@"What was said" rows:@[
        @{@"key": kOn, @"title": @"Read what\u2019s being said", @"yours": @YES,
          @"detail": @"Search the words in a video and read along while you watch.",
          @"note": @"Uses captions TikTok has already loaded. If they\u2019re missing, Sovereign downloads them once, without your TikTok login, when you open What was said or have muted words."},
        @{@"key": kAll, @"title": @"Get captions for every video", @"yours": @YES, @"needs": kOn,
          @"detail": @"Downloads captions for every video, so you can search all of them. TikTok could notice the extra downloads."},
        @{@"key": kMute, @"title": @"Mute words people say, too", @"yours": @YES, @"needs": kOn,
          @"detail": @"Skips a video in For You if someone says a word you muted."},
    ]];
}

#pragma mark Keeping them

- (SovSaidVideo *)p_known:(NSString *)item {               // any thread
    if (!item) return nil;
    os_unfair_lock_lock(&_lock);
    SovSaidVideo *v = _videos[item];
    os_unfair_lock_unlock(&_lock);
    return v;
}

- (SovSaidVideo *)p_video:(NSString *)item {
    SovSaidVideo *v = [self p_known:item];
    if (v) return v;
    v = [SovSaidVideo new];
    v.item = item;
    v.waiting = [NSMutableArray array];
    os_unfair_lock_lock(&_lock);
    _videos[item] = v;
    [_order addObject:item];
    if (_order.count > kKept) {
        [_videos removeObjectForKey:_order[0]];
        [_order removeObjectAtIndex:0];
    }
    os_unfair_lock_unlock(&_lock);
    return v;
}

- (void)remembered:(NSString *)item then:(void (^)(NSArray<SovSaidLine *> *))done {
    if (!item.length || ![SovereignJournal isOn]) { done(nil); return; }
    [self.journal ask:@"SELECT said, said_at FROM video WHERE item=? AND said IS NOT NULL" with:@[item] then:^(NSArray<NSArray *> *rows) {
        done(rows.count ? sovUnpack(rows[0][0], rows[0][1]) : nil);
    }];
}

// Into History, once it has been on screen for a while. The journal only writes a
// video down when it leaves, so it is told to do that first.
- (void)p_keep:(SovSaidVideo *)v {
    BOOL here = [v.item isEqualToString:_item];
    if (here) v.stay = MAX(v.stay, self.clock() - _since);
    if (v.stored || v.state != SovSaidReady || v.stay < kSeen || ![SovereignJournal isOn] || ![SovereignSpoken isOn]) return;
    v.stored = YES;
    if (here) [self.journal checkpoint];
    [self.journal note:sovPack(v.lines) item:v.item];
}

#pragma mark Reading

- (void)p_finish:(SovSaidVideo *)v lines:(NSArray *)lines state:(SovSaid)state {
    v.lines = lines;
    v.state = state;
    v.going = NO;
    NSArray *waiting = [v.waiting copy];
    [v.waiting removeAllObjects];
    for (void (^done)(SovSaidVideo *) in waiting) done(v);
}

- (void)read:(id)model again:(BOOL)again then:(void (^)(SovSaidVideo *))done { [self p_read:model again:again asking:YES then:done]; }

// Without asking, only what is already on the phone. Then the state stays "waiting".
- (void)p_read:(id)model again:(BOOL)again asking:(BOOL)ask then:(void (^)(SovSaidVideo *))done {
    NSString *item = sovString(model, @"itemID");
    if (!item) return;
    SovSaidVideo *v = [self p_video:item];
    id captions = sovPickCaptions(sovValue(sovValue(model, @"video"), @"cla"));
    NSURL *url = sovAddress(captions);
    NSInteger number = sovInteger(captions, @"subtitleID"), until = sovInteger(captions, @"expire");
    BOOL ranOut = until > 0 && until < [NSDate date].timeIntervalSince1970;
    if ((again && v.state == SovSaidFailed) || (v.state == SovSaidRunOut && captions && !ranOut)) v.state = SovSaidWaiting;
    if (v.state != SovSaidWaiting) { if (done) done(v); return; }
    if (ask) v.asked = YES;
    if (done) [v.waiting addObject:[done copy]];
    if (v.going) return;
    v.going = YES;

    v.byMachine = sovBool(captions, @"isAutoGenerated");

    void (^back)(NSArray *, SovSaid) = ^(NSArray *lines, SovSaid state) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (state == SovSaidWaiting && v.asked) { v.going = NO; [self p_read:model again:NO asking:YES then:nil]; return; }   // meanwhile somebody did
            [self p_finish:v lines:lines state:state];
        });
    };
    [self remembered:item then:^(NSArray *lines) {
        if (lines.count) { v.stored = YES; [self p_finish:v lines:lines state:SovSaidReady]; return; }
        if (!captions) { [self p_finish:v lines:nil state:SovSaidNothing]; return; }
        dispatch_async(self->_queue, ^{
            NSArray *here = number ? sovReadCaptions(self.cached(@(number).stringValue)) : nil;
            if (here.count) { [SovereignInspector logOnce:@"captions: found one TikTok already had"]; back(here, SovSaidReady); return; }
            if (!v.asked) { back(nil, SovSaidWaiting); return; }
            [SovereignInspector logOnce:@"captions: had to ask for one"];
            if (ranOut) { back(nil, SovSaidRunOut); return; }
            self.load(url, ^(NSData *file) {
                NSArray *read = file ? sovReadCaptions(file) : nil;
                if (!file || (file.length && !read.count && ![self p_isCaptionFile:file])) [SovereignInspector logOnce:file ? @"captions: not a caption file" : @"captions: no answer"];
                back(read, read.count ? SovSaidReady : file && [self p_isCaptionFile:file] ? SovSaidNothing : SovSaidFailed);
            });
        });
    }];
}

// An empty caption file is an answer. A page that says something went wrong is not.
- (BOOL)p_isCaptionFile:(NSData *)file {
    NSString *top = [[NSString alloc] initWithData:[file subdataWithRange:NSMakeRange(0, MIN(file.length, (NSUInteger)12))] encoding:NSISOLatin1StringEncoding];
    return [top containsString:@"WEBVTT"];
}

#pragma mark On screen

- (BOOL)p_muting {
    if (![SovereignSpoken isOn] || ![SovereignManager on:kMute] || ![SovereignManager on:@"sov_rules"]) return NO;
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    for (SovRule *r in SovereignRules.shared.rules) if (r.kind == SovRuleWord && ![r endedAt:now]) return YES;
    return NO;
}
- (BOOL)p_forYou {
    if (![_page isKindOfClass:NSClassFromString(@"AWENewFeedTableViewController")]) return NO;
    id data = sovValue(_page, @"dataController");
    return [data isKindOfClass:NSClassFromString(@"AWEHotListDataController")];
}

- (void)p_blocked:(NSNotification *)n {
    _blocked = sovString(n.userInfo[@"model"], @"itemID");
    if ([n.userInfo[@"where"] isEqual:@"on screen"] && [self p_known:_blocked].hit) atomic_fetch_add(&_inRow, 1);
}

- (void)shown:(id)model on:(UIViewController *)page {
    NSString *item = [SovereignSpoken isOn] && sovIsVideo(model) ? sovString(model, @"itemID") : nil;
    if (item && [item isEqualToString:_item]) { _page = page; return; }      // back from another screen
    if (_item) {
        SovSaidVideo *last = [self p_known:_item];
        [last setStay:MAX(last.stay, self.clock() - _since)];
        if (last ? last.stay >= kSeen : self.clock() - _since >= kSeen) atomic_store(&_inRow, item && [item isEqualToString:_blocked] ? 1 : 0);   // this one may be the first
        _item = nil;
        if (last) [self p_keep:last];
    }
    if (!item || [item isEqualToString:_blocked]) return;                    // something skipped it: it is on its way out
    _item = item;
    _page = page;
    _since = self.clock();
    // A common word can be in nearly everything. Enough of that: this one plays.
    if (atomic_load(&_inRow) >= kSkips) { [self p_video:item].passed = YES; atomic_store(&_inRow, 0); }
    BOOL muting = [self p_muting] && [self p_forYou];
    if (muting) { [self p_look:model]; return; }
    if (![SovereignJournal isOn]) return;                                    // nowhere to keep it
    __weak id weakModel = model;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(SovSpokenLook * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakModel && [item isEqualToString:self->_item]) [self p_look:weakModel];
    });
}

- (void)p_look:(id)model {
    __weak id weakModel = model;
    BOOL ask = [SovereignManager on:kAll] || ([self p_muting] && [self p_forYou]);
    [self p_read:model again:NO asking:ask then:^(SovSaidVideo *v) {
        if (![v.item isEqualToString:self->_item]) { [self p_keep:v]; return; }   // too late, but it may have been watched
        BOOL muting = [self p_muting] && [self p_forYou];
        if (muting && [self p_skip:v]) return;
        [self p_keep:v];
        double left = kSeen - (self.clock() - self->_since);
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((left + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self p_keep:v]; });
        if (muting) [self p_readAfter:weakModel];
    }];
}

// So that a muted word is known before the next video comes, not after it started.
- (void)p_readAfter:(id)model {
    id list = sovValue(sovValue(_page, @"dataController"), @"dataSource");
    if (!model || ![list isKindOfClass:[NSArray class]]) return;
    NSUInteger i = [list indexOfObjectIdenticalTo:model];
    id next = i != NSNotFound && i + 1 < [list count] ? list[i + 1] : nil;
    if (sovIsVideo(next)) [self read:next again:NO then:nil];
}

- (SovereignReason *)hitForModel:(id)model {
    if (![SovereignSpoken isOn] || ![SovereignManager on:kMute] || atomic_load(&_inRow) >= kSkips) return nil;
    SovSaidVideo *v = [self p_known:sovString(model, @"itemID")];
    NSArray<SovSaidLine *> *lines = v.lines;
    if (!lines.count || v.passed) return nil;
    NSUInteger line = 0;
    SovRule *r = [SovereignRules.shared ruleForSpoken:[lines valueForKey:@"text"] line:&line model:model];
    if (!r) return nil;
    v.hit = YES;
    NSString *until = r.quietOnly ? nil : sovRuleUntil(r.expires, [NSDate date].timeIntervalSince1970);
    NSString *text = [NSString stringWithFormat:@"%@ \"%@\" at %@, which you muted", r.quietOnly ? @"Quiet hours: says" : @"Says", r.label, sovClock(lines[line].start)];
    return [SovereignReason text:until ? [NSString stringWithFormat:@"%@ %@", text, until] : text source:r.ruleID];
}

// The way a rule skips on screen (SovereignScreen.m), only a moment later: so not from under
// open comments or a sheet, and not once someone is watching.
//   AWENewFeedTableViewController -currentAweme @16@0:8, -scrollToNextVideo v16@0:8
- (BOOL)p_skip:(SovSaidVideo *)v {
    UIViewController *page = _page;
    id model = sovValue(page, @"currentAweme");
    if (![sovString(model, @"itemID") isEqualToString:v.item]) return NO;
    SovereignReason *why = [self hitForModel:model];
    if (!why) return NO;
    v.passed = YES;                                        // whatever happens now, it does not happen twice
    if (self.clock() - _since > kLate || !SovereignAdvance.shared.free(page)) return NO;
    [SovereignManager forgetSeenAwemeId:v.item.lowercaseString];          // it was noted when it came up
    [SovereignBus postBlocked:model reason:why where:@"on screen"];
    ((void (*)(id, SEL))objc_msgSend)(page, NSSelectorFromString(@"scrollToNextVideo"));
    return YES;
}

#pragma mark Finding

// At the start of a word, like the search itself.
static BOOL sovHas(NSString *text, NSString *word) {
    NSRange from = NSMakeRange(0, text.length), hit;
    while ((hit = [text rangeOfString:word options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch range:from]).length) {
        unichar before = hit.location ? [text characterAtIndex:hit.location - 1] : ' ';
        if (![NSCharacterSet.alphanumericCharacterSet characterIsMember:before] || [text characterAtIndex:hit.location] >= 0x0E00) return YES;
        from = NSMakeRange(NSMaxRange(hit), text.length - NSMaxRange(hit));
    }
    return NO;
}

+ (NSString *)quote:(NSString *)said at:(NSString *)times words:(NSArray<NSString *> *)words shown:(NSString *)shown {
    NSMutableArray *want = [NSMutableArray array];
    for (NSString *w in words) {
        NSString *s = [w stringByReplacingOccurrencesOfString:@"\u2019" withString:@"'"];
        if (![s hasPrefix:@"@"] && ![s hasPrefix:@"#"] && !sovHas(shown ?: @"", s)) [want addObject:s];
    }
    if (!want.count) return nil;
    SovSaidLine *best = nil;
    NSUInteger most = 0;
    for (SovSaidLine *l in sovUnpack(said, times)) {
        NSUInteger n = 0;
        for (NSString *w in want) n += sovHas(l.text, w);
        if (n > most) { most = n; best = l; }
    }
    return best ? [NSString stringWithFormat:@"Said at %@: \"%@\"", sovClock(best.start), best.text] : nil;
}
@end

#pragma mark - What was said

@interface SovSaidCell : UITableViewCell
- (void)show:(SovSaidLine *)line column:(NSString *)widest;
@property (nonatomic) BOOL now, plays;
@end

@implementation SovSaidCell {
    UILabel *_time, *_text;
    UIStackView *_row;
    NSLayoutConstraint *_width;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) return nil;
    _time = [UILabel new];
    _time.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular]];
    _text = [UILabel new];
    _text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _text.numberOfLines = 0;
    for (UILabel *l in @[_time, _text]) l.adjustsFontForContentSizeCategory = YES;
    _row = [[UIStackView alloc] initWithArrangedSubviews:@[_time, _text]];
    _row.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_row];
    UILayoutGuide *in = self.contentView.layoutMarginsGuide;
    _width = [_time.widthAnchor constraintEqualToConstant:0];
    NSLayoutConstraint *tall = [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:44];
    tall.priority = 999;
    [NSLayoutConstraint activateConstraints:@[tall, [_row.leadingAnchor constraintEqualToAnchor:in.leadingAnchor], [_row.trailingAnchor constraintEqualToAnchor:in.trailingAnchor],
        [_row.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:9], [_row.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-9],
        [_row.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor]]];
    self.isAccessibilityElement = YES;
    return self;
}
- (void)show:(SovSaidLine *)line column:(NSString *)widest {
    _time.text = sovClock(line.start);
    _text.text = line.text;
    BOOL big = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _row.axis = big ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _row.alignment = big ? UIStackViewAlignmentLeading : UIStackViewAlignmentFirstBaseline;
    _row.spacing = big ? 2 : 12;
    _width.active = !big;
    _width.constant = ceil([widest sizeWithAttributes:@{NSFontAttributeName: _time.font}].width);
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", line.text, _time.text];
}
- (void)setPlays:(BOOL)plays {
    _plays = plays;
    self.selectionStyle = plays ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    self.accessibilityHint = plays ? @"Plays the video from here" : nil;
}
- (void)setNow:(BOOL)now {
    _now = now;
    _time.textColor = now ? UIColor.labelColor : UIColor.secondaryLabelColor;
    UIBackgroundConfiguration *b = UIBackgroundConfiguration.listPlainCellConfiguration;
    b.backgroundColor = now ? UIColor.tertiarySystemFillColor : UIColor.clearColor;
    b.cornerRadius = 10;
    b.backgroundInsets = NSDirectionalEdgeInsetsMake(1, 8, 1, 8);
    self.backgroundConfiguration = b;
    self.accessibilityTraits = (self.plays ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText) | (now ? UIAccessibilityTraitSelected : 0);
}
@end

@implementation SovSaidScreen {
    __weak id _model;
    BOOL _live;                      // about the video on screen, not one from History
    NSString *_item, *_widest;
    SovSaidVideo *_video;
    NSArray<SovSaidLine *> *_lines;
    SovNote *_note;                  // nil if there is nothing to note, or no wish to
    CGFloat _headWidth;
    NSInteger _now;                  // the line being said, -1 before the first
    NSTimer *_timer;
    NSTimeInterval _touched;
}

static __weak SovSaidScreen *sovSaidOpen;

+ (void)p_present:(SovSaidScreen *)me from:(UIViewController *)from {
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = YES;
    if (me->_live) {
        // The video above stays bright, and you can still tap and swipe it.
        sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
        sovHalfSheet(nav);
    }
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    sovSaidOpen = me;
    SovereignPlayer *player = [SovereignPlayer shared];
    BOOL playing = me->_live && [player.player isPlaying];
    __weak id shown = player.player;
    [from presentViewController:nav animated:YES completion:^{
        // TikTok pauses for some screens that cover the feed. This one should not.
        if (playing && shown && shown == player.player && ![player.player isPlaying]) [player togglePlay];
    }];
}

+ (void)presentFrom:(UIViewController *)from model:(id)model {
    if (!from || sovSaidOpen.viewIfLoaded.window) return;     // the feed can still be touched, the button too
    SovSaidScreen *me = [self new];
    me->_model = model;
    me->_live = YES;
    [self p_present:me from:from];
}

+ (void)presentFrom:(UIViewController *)from item:(NSString *)item {
    if (!from || !item) return;
    SovSaidScreen *me = [self new];
    me->_item = item;
    [self p_present:me from:from];
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _now = -1;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"What was said";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(p_close)];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 58;
    [self.tableView registerClass:[SovSaidCell class] forCellReuseIdentifier:@"line"];
    if (_live) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(p_another:) name:SovVideoShownNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(p_close) name:SovSessionCoverNotification object:nil];   // it would lie on top of the card
    }
    [self p_read:NO];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_live) return;
    __weak SovSaidScreen *weak = self;
    [_timer invalidate];
    _timer = [NSTimer timerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) { if (weak) [weak p_tick]; else [t invalidate]; }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_timer invalidate];
    _timer = nil;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old {
    [super traitCollectionDidChange:old];
    if (old && ![old.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) { [self p_head]; [self.tableView reloadData]; }
}
- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; }

// You swiped on with the sheet open.
- (void)p_another:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    if (!model || [sovString(model, @"itemID") isEqualToString:_item]) return;
    _model = model;
    [self p_read:NO];
}

- (void)p_read:(BOOL)again {
    __weak SovSaidScreen *weak = self;
    _video = nil;
    _lines = nil;
    _note = nil;
    [self p_offerTranslation];
    _now = -1;
    if (_live) _item = _model && sovIsVideo(_model) ? sovString(_model, @"itemID") : nil;
    NSString *item = _item;
    if (!_live) {
        [[SovereignSpoken shared] remembered:item then:^(NSArray *lines) {
            SovSaidVideo *v = [SovSaidVideo new];
            v.lines = lines;
            v.state = lines.count ? SovSaidReady : SovSaidNothing;
            [weak p_got:v];
        }];
    } else if (!item) {
        SovSaidVideo *none = [SovSaidVideo new];
        none.state = SovSaidNothing;
        _video = none;
    } else {
        [[SovereignSpoken shared] read:_model again:again then:^(SovSaidVideo *v) { if ([v.item isEqualToString:item]) [weak p_got:v]; }];
    }
    [self p_show];
}
- (void)p_got:(SovSaidVideo *)v {
    if (_live && ![v.item isEqualToString:_item]) return;
    _video = v;
    _lines = v.lines;
    [self p_offerTranslation];
    if ([SovNote isOn] && _live && _model) {
        SovNote *n = [SovNote noteFor:_model lines:_lines];
        _note = n.empty ? nil : n;
    } else if ([SovNote isOn] && !_live) {
        __weak SovSaidScreen *weak = self;
        [SovNote noteForItem:_item lines:_lines then:^(SovNote *n) {
            SovSaidScreen *me = weak;
            if (!me || n.empty) return;
            me->_note = n;
            [me p_show];
        }];
    }
    [self p_show];
    [self p_tick];
}

// The same lines at the same times, in your words.
- (void)p_offerTranslation {
    NSArray<SovSaidLine *> *was = _lines;
    SovTranslateItem *b = [SovTranslateItem itemFor:[was valueForKey:@"text"]];
    __weak SovSaidScreen *weak = self;
    b.onChange = ^(NSArray<NSString *> *now) {
        SovSaidScreen *me = weak;
        if (!me || now.count != was.count) return;
        NSMutableArray *lines = [NSMutableArray array];
        for (NSUInteger i = 0; i < was.count; i++) [lines addObject:[now[i] isEqual:was[i].text] ? was[i] : [SovSaidLine at:was[i].start text:now[i]]];
        me->_lines = lines;
        [UIView performWithoutAnimation:^{ [me.tableView reloadData]; }];
    };
    UIBarButtonItem *close = self.navigationItem.rightBarButtonItem;
    self.navigationItem.rightBarButtonItems = b ? @[close, b] : @[close];
}

#pragma mark Looking at it

- (UIView *)p_word:(NSString *)symbol title:(NSString *)title text:(NSString *)text button:(BOOL)button {
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleLargeTitle]]];
    icon.tintColor = UIColor.tertiaryLabelColor;
    UILabel *a = [UILabel new], *b = [UILabel new];
    a.text = title; a.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    b.text = text; b.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline]; b.textColor = UIColor.secondaryLabelColor;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[icon, a, b]];
    for (UILabel *l in @[a, b]) { l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter; l.adjustsFontForContentSizeCategory = YES; }
    all.axis = UILayoutConstraintAxisVertical;
    all.alignment = UIStackViewAlignmentCenter;
    all.spacing = 8;
    if (button) {
        __weak SovSaidScreen *weak = self;
        UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"Try again" image:nil identifier:nil handler:^(UIAction *x) { [weak p_read:YES]; }]];
        go.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [go.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [all addArrangedSubview:go];
    }
    all.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *box = [UIView new];
    [box addSubview:all];
    [NSLayoutConstraint activateConstraints:@[[all.centerXAnchor constraintEqualToAnchor:box.centerXAnchor], [all.centerYAnchor constraintEqualToAnchor:box.safeAreaLayoutGuide.centerYAnchor],
                                              [all.widthAnchor constraintLessThanOrEqualToAnchor:box.widthAnchor constant:-64]]];
    return box;
}

- (void)p_show {
    UIView *behind = nil;
    if (!_video) {
        UIActivityIndicatorView *wait = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [wait startAnimating];
        wait.accessibilityLabel = @"Loading";
        behind = wait;
    } else if (!_item) {
        behind = [self p_word:@"captions.bubble" title:@"No captions" text:@"There\u2019s no video on screen." button:NO];
    } else if (_video.state == SovSaidNothing) {
        behind = [self p_word:@"captions.bubble" title:@"No captions" text:_live ? @"TikTok didn\u2019t send any captions for this video." : @"Your history doesn\u2019t have the captions for this video." button:NO];
    } else if (_video.state == SovSaidRunOut) {
        behind = [self p_word:@"clock.badge.exclamationmark" title:@"The captions have expired" text:@"TikTok\u2019s link to the captions expired. You\u2019ll get a new one when the video comes up again." button:NO];
    } else if (_video.state == SovSaidFailed) {
        behind = [self p_word:@"wifi.exclamationmark" title:@"Couldn\u2019t load the captions" text:@"TikTok\u2019s link to the captions didn\u2019t work." button:YES];
    }
    self.tableView.backgroundView = behind;
    self.tableView.scrollEnabled = behind == nil;
    _widest = sovClock(_lines.lastObject.start);
    [self p_foot];
    [self.tableView reloadData];
    self.navigationItem.leftBarButtonItem = _lines.count || _note ? [self p_copyButton:NO] : nil;
    [self p_head];
}

// A recipe that can be told for one is offered as a note, above the words.
- (void)p_head {
    if (!_note.ingredients) { self.tableView.tableHeaderView = nil; return; }
    NSUInteger n = [_note.ingredients.list filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT self ENDSWITH ':'"]].count;
    UIButtonConfiguration *c = [UIButtonConfiguration tintedButtonConfiguration];
    c.title = @"Copy the recipe";
    c.subtitle = [NSString stringWithFormat:@"%lu ingredients, with the words and the link", (unsigned long)n];
    c.image = [UIImage systemImageNamed:@"note.text"];
    c.imagePadding = 12;
    c.contentInsets = NSDirectionalEdgeInsetsMake(10, 16, 10, 16);
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    [b addTarget:self action:@selector(p_makeNote) forControlEvents:UIControlEventTouchUpInside];
    CGFloat w = self.tableView.bounds.size.width ?: 320;
    CGFloat h = MAX(44, ceil([b systemLayoutSizeFittingSize:CGSizeMake(w - 32, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height));
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h + 16)];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:b];
    NSLayoutConstraint *right = [b.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16];
    right.priority = 999;                                  // the sheet starts out without a width
    [NSLayoutConstraint activateConstraints:@[right, [b.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
        [b.topAnchor constraintEqualToAnchor:box.topAnchor constant:4], [b.heightAnchor constraintEqualToConstant:h]]];
    _headWidth = w;
    self.tableView.tableHeaderView = box;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (self.tableView.tableHeaderView && w > 0 && fabs(w - _headWidth) > 0.5) [self p_head];     // it may need more lines now
}
- (void)p_makeNote {
    if (_note && self.navigationController.topViewController == self) [self.navigationController pushViewController:[[SovNoteScreen alloc] initWithNote:_note] animated:YES];
}

- (void)p_foot {
    if (!_lines.count || !_live) { self.tableView.tableFooterView = nil; return; }
    UILabel *l = [UILabel new];
    l.text = _video.byMachine ? @"TikTok wrote these captions automatically, so expect some mistakes." : @"The creator added these captions.";
    NSString *pace = [SovereignPace noteFor:_lines];
    if (pace) l.text = [NSString stringWithFormat:@"%@ %@", l.text, pace];
    l.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    l.textColor = UIColor.secondaryLabelColor;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    CGFloat w = self.tableView.bounds.size.width ?: 320;
    CGFloat h = [l sizeThatFits:CGSizeMake(w - 64, CGFLOAT_MAX)].height;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, ceil(h) + 32)];
    l.frame = CGRectMake(32, 16, w - 64, ceil(h));
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [box addSubview:l];
    self.tableView.tableFooterView = box;
}

- (UIBarButtonItem *)p_copyButton:(BOOL)copied {
    __weak SovSaidScreen *weak = self;
    NSArray *copies = _lines.count ? @[
        [UIAction actionWithTitle:@"Copy all the captions" image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction *a) { [weak p_copy:NO]; }],
        [UIAction actionWithTitle:@"Copy all the captions with times" image:[UIImage systemImageNamed:@"clock"] identifier:nil handler:^(UIAction *a) { [weak p_copy:YES]; }],
    ] : @[];
    UIAction *note = [UIAction actionWithTitle:_note.ingredients ? @"Copy the recipe" : @"Make a note" image:[UIImage systemImageNamed:@"note.text"] identifier:nil handler:^(UIAction *a) { [weak p_makeNote]; }];
    UIMenu *menu = [UIMenu menuWithTitle:@"" children:_note ? [copies arrayByAddingObject:note] : copies];
    UIBarButtonItem *b = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:copied ? @"checkmark" : @"doc.on.doc"] menu:menu];
    b.accessibilityLabel = copied ? @"Copied" : @"Copy";
    return b;
}
- (void)p_copy:(BOOL)times {
    NSMutableArray *out = [NSMutableArray array];
    for (SovSaidLine *l in _lines) [out addObject:times ? [NSString stringWithFormat:@"%@  %@", sovClock(l.start), l.text] : l.text];
    [self p_copied:[out componentsJoinedByString:@"\n"]];
}
- (void)p_copied:(NSString *)text {
    UIPasteboard.generalPasteboard.string = text;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Copied");
    self.navigationItem.leftBarButtonItem = [self p_copyButton:YES];
    __weak SovSaidScreen *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SovSaidScreen *me = weak;
        if (me && (me->_lines.count || me->_note)) me.navigationItem.leftBarButtonItem = [me p_copyButton:NO];
    });
}

#pragma mark Following along

// The player has this very video.
- (BOOL)p_playable {
    return _live && _item && [sovString([[SovereignPlayer shared].player model], @"itemID") isEqualToString:_item];
}

- (void)p_tick {
    if (!_lines.count) return;
    NSInteger now = -1;
    if ([self p_playable]) {
        double t = [SovereignPlayer shared].time + 0.05;
        for (NSInteger i = 0; i < (NSInteger)_lines.count && _lines[i].start <= t; i++) now = i;
    }
    if (now == _now) return;
    BOOL first = _now < 0;
    _now = now;
    for (SovSaidCell *c in self.tableView.visibleCells) c.now = [self.tableView indexPathForCell:c].row == now;
    // Your own scrolling wins for a while, and always with VoiceOver.
    UITableView *t = self.tableView;
    if (now < 0 || t.isTracking || t.isDecelerating || UIAccessibilityIsVoiceOverRunning() || NSProcessInfo.processInfo.systemUptime - _touched < 5) return;
    [t scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:now inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:!first && !UIAccessibilityIsReduceMotionEnabled()];
}
- (void)scrollViewDidEndDragging:(UIScrollView *)s willDecelerate:(BOOL)more { _touched = NSProcessInfo.processInfo.systemUptime; }

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)_lines.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovSaidCell *c = [t dequeueReusableCellWithIdentifier:@"line" forIndexPath:p];
    [c show:_lines[p.row] column:_widest];
    c.plays = [self p_playable];
    c.now = p.row == _now;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (![self p_playable]) return;
    SovereignPlayer *player = [SovereignPlayer shared];
    double at = MAX(0, _lines[p.row].start - 0.1);         // a breath early, or the first sound is cut off
    if (player.looping && (at < player.loopStart || at >= player.loopEnd)) [player clearLoop];   // it would pull you straight back
    [[UISelectionFeedbackGenerator new] selectionChanged];
    BOOL playing = [player.player isPlaying];
    [player beginScrub];
    [player scrubTo:at];
    [player endScrub];
    if (!playing) [player togglePlay];
    _touched = 0;
}
- (UIContextMenuConfiguration *)tableView:(UITableView *)t contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)p point:(CGPoint)at {
    NSString *text = _lines[p.row].text;
    __weak SovSaidScreen *weak = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *s) {
        return [UIMenu menuWithTitle:@"" children:@[[UIAction actionWithTitle:@"Copy" image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction *a) { [weak p_copied:text]; }]]];
    }];
}
@end
