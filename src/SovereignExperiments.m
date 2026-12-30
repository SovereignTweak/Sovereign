#import "SovereignExperiments.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import <objc/message.h>

static NSString *const kOn = @"sov_experiments";
static NSString *const kHidden = @"(hidden)";
static const NSTimeInterval kVisit = 6 * 3600;      // opening the screen twice in one evening is one visit
static const NSUInteger kLog = 4000, kParts = 30;   // changes kept, and lines kept for one of them

@interface SovExperiment ()
@property (nonatomic, copy) NSString *name, *title, *hay;
@property (nonatomic) NSUInteger area, partCount;
@property (nonatomic, strong) id value, before;
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *parts;
@end
@interface SovExperimentChanges ()
@property (nonatomic, strong) NSDate *when;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSArray<SovExperiment *> *changed, *started, *stopped, *restless;
@end
@interface SovExperimentLook ()
@property (nonatomic, copy) NSArray<SovExperiment *> *all;
@property (nonatomic, strong) NSDate *since;
@property (nonatomic, strong) SovExperimentChanges *changes;
@property (nonatomic, copy) NSArray<SovExperimentChanges *> *days;
@property (nonatomic, copy) NSDictionary<NSString *, SovExperiment *> *byName;
@property (nonatomic, copy) NSArray<NSArray<SovExperiment *> *> *byArea;
@end

static NSString *sovCount(NSUInteger n, NSString *one, NSString *many) {
    return [NSString stringWithFormat:@"%@ %@", [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle], n == 1 ? one : many];
}

#pragma mark - Names

// The words in a name: comment_suggestedSearch -> comment, suggested, search.
static NSArray<NSString *> *sovWords(NSString *name) {
    NSMutableArray *out = [NSMutableArray array];
    unichar c[200];
    NSUInteger n = MIN(name.length, 200), start = 0;
    [name getCharacters:c range:NSMakeRange(0, n)];
    for (NSUInteger i = 0; i <= n; i++) {
        BOOL word = i < n && c[i] < 128 && isalnum(c[i]);
        BOOL hump = word && i > start && isupper(c[i]) && c[i - 1] < 128 && (islower(c[i - 1]) || isdigit(c[i - 1]) || (i + 1 < n && c[i + 1] < 128 && islower(c[i + 1])));
        if (word && !hump) continue;
        if (i > start) [out addObject:[name substringWithRange:NSMakeRange(start, i - start)].lowercaseString];
        start = hump ? i : i + 1;
    }
    return out;
}
static NSSet *sovSet(NSString *words) { return [NSSet setWithArray:[words componentsSeparatedByString:@" "]]; }

@implementation SovereignExperiments {
    NSString *_folder;
    NSDictionary *(^_read)(void);
    dispatch_queue_t _queue;
    NSDate *_last;        // of the last comparison; only on the queue
    BOOL _waiting;        // main thread
}

+ (NSArray<NSDictionary *> *)areas {
    static NSArray *all; static dispatch_once_t once;
    dispatch_once(&once, ^{ all = @[
        @{@"title": @"Feed", @"symbol": @"rectangle.stack.fill", @"color": UIColor.systemPinkColor,
          @"w": @"feed fyp foryou homepage home detail explore nearby landscape seekbar dislike clear pip playlist scroll anchor photomode photo tag hashtag caption captions cla translation translate desc description fcp card survey bottom gesture longpress panel interest refresh engagement"},
        @{@"title": @"Comments", @"symbol": @"bubble.left.fill", @"color": UIColor.systemTealColor, @"w": @"comment comments subcomment"},
        @{@"title": @"Search", @"symbol": @"magnifyingglass", @"color": UIColor.systemBlueColor, @"w": @"search sug query"},
        @{@"title": @"LIVE", @"symbol": @"dot.radiowaves.left.and.right", @"color": UIColor.systemRedColor, @"w": @"live ttlive livesdk webcast gift"},
        @{@"title": @"Shop and places", @"symbol": @"bag.fill", @"color": UIColor.systemOrangeColor,
          @"w": @"ec ecom ecommerce shop ttshop mall tiktokec product seller affiliate pipo merchant order poi ttls ls pdp cart paywall coin wallet payment"},
        @{@"title": @"Ads", @"symbol": @"megaphone.fill", @"color": UIColor.systemBrownColor, @"w": @"ad ads advert splash topview commerce sponsor promote"},
        @{@"title": @"AI", @"symbol": @"sparkles", @"color": UIColor.systemPurpleColor, @"w": @"tako ai aikit llm chatbot gpt"},
        @{@"title": @"Messages and inbox", @"symbol": @"paperplane.fill", @"color": UIColor.systemGreenColor,
          @"w": @"im imsdk dm chat message messages msg inbox notice notification push reddot red outreach streak call"},
        @{@"title": @"Privacy and sign-in", @"symbol": @"hand.raised.fill", @"color": UIColor.systemIndigoColor,
          @"w": @"privacy pns consent location gps permission pumbaa pumbaapro bpea att idfa sensor sensors dsa age minor u18 personalized personalization clipboard compliance passport login"},
        @{@"title": @"Profiles and friends", @"symbol": @"person.2.fill", @"color": UIColor.systemCyanColor,
          @"w": @"profile friend friends follow following followers story skylight repost social avatar thought thoughts user users contact contacts relation favorite favorites collection nickname bio psp muf upvote share account mention"},
        @{@"title": @"Playing and sound", @"symbol": @"play.fill", @"color": UIColor.systemMintColor,
          @"w": @"ttplayer player playback play playable video volume audio sound music hdr subtitle offline bitrate vod mdl sr ttm speed lyrics casting drama short"},
        @{@"title": @"Camera and editing", @"symbol": @"camera.fill", @"color": UIColor.systemYellowColor,
          @"w": @"effect effects ve vesdk veabtest studio camera edit editing editor creative creation capture record recorder shoot sticker stickers template templates bach amg effectab aigc draft drafts publish upload mdp nle ep qc capcut cc makeup beauty swing enigma creator algorithm"},
        @{@"title": @"Behind the scenes", @"symbol": @"gearshape.2.fill", @"color": UIColor.systemGrayColor,
          @"w": @"perf prf gecko spark lynx ttnet cronet network net tttracker applog launch launcher launching monitor crash heimdallr cache memory preload db disk log tracker sdk cold boost starship flash ldc tars pitaya fishhook libra btm async thread hybrid image bdimage sandbox queue dealloc api request ab ug track event boston ckresource awe scene tab asset webview js jsb url tux font ui view performance"},
        @{@"title": @"Everything else", @"symbol": @"ellipsis", @"color": UIColor.systemGrayColor, @"w": @""},
    ]; });
    return all;
}

// The first word that says anything wins: comment_suggested_search is about
// comments, prf_opt_feed_cache about speed. An ad is an ad wherever it is.
+ (NSUInteger)areaOf:(NSString *)name {
    static NSDictionary<NSString *, NSNumber *> *index; static NSSet *ads; static NSUInteger ad, camera, playing; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        NSArray *all = [self areas];
        for (NSUInteger i = 0; i < all.count; i++) for (NSString *w in [all[i][@"w"] componentsSeparatedByString:@" "]) if (w.length) d[w] = @(i);
        index = d;
        ads = sovSet(@"ad ads splash topview");
        NSArray *titles = [all valueForKey:@"title"];
        ad = [titles indexOfObject:@"Ads"]; camera = [titles indexOfObject:@"Camera and editing"]; playing = [titles indexOfObject:@"Playing and sound"];
    });
    // Two engines name theirs in capitals: VEKKeyIsHDR..., VCKeyOption..., KeyIsLoadControl...
    if ([name hasPrefix:@"VE"]) return camera;
    if ([name hasPrefix:@"VC"] || [name hasPrefix:@"KeyIs"] || [name hasPrefix:@"TTVideo"]) return playing;
    NSNumber *first = nil;
    BOOL isAd = NO;
    for (NSString *w in sovWords(name)) {
        first = first ?: index[w];
        isAd |= [ads containsObject:w];
    }
    if (isAd && !(first && first.unsignedIntegerValue == camera)) return ad;
    return first ? first.unsignedIntegerValue : [self areas].count - 1;
}

+ (NSString *)titleOf:(NSString *)name {
    static NSSet *capitals; static dispatch_once_t once;
    dispatch_once(&once, ^{ capitals = sovSet(@"ai ui id ids url hdr pip ios gps json sdk dm im live api db cdn js usb fps cpu gpu ip tts ocr qr us eu tt ttk poi ec ve"); });
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *w in sovWords(name)) {
        [out addObject:[capitals containsObject:w] ? w.uppercaseString : out.count ? w : [[w substringToIndex:1].uppercaseString stringByAppendingString:[w substringFromIndex:1]]];
    }
    return out.count ? [out componentsJoinedByString:@" "] : name;
}

#pragma mark - What may be shown

// A name that promises an account, a device, a place or a key.
static BOOL sovPersonal(NSString *name) {
    static NSCache *seen; static NSSet *alone, *ids, *keys; static dispatch_once_t once;
    dispatch_once(&once, ^{
        seen = [NSCache new];
        alone = sovSet(@"token tokens cookie cookies secret secrets password passwd email mail phone mobile uid uids openudid udid iid did odin idfa idfv ticket csrf birth birthday address signature sid contact nickname username userid deviceid ak aks sk apikey appkey credential credentials latitude longitude lat lng");
        ids = sovSet(@"device install user sec vendor client session request log trace author owner creator open union room account advertiser candidate unique custom customer member");
        keys = sovSet(@"api access app private public secret encrypt encryption");
    });
    if (!name) return NO;
    NSNumber *known = [seen objectForKey:name];
    if (known) return known.boolValue;
    BOOL yes = NO;
    NSString *last = nil;
    for (NSString *w in sovWords(name)) {
        yes |= [alone containsObject:w] || (([w isEqual:@"id"] || [w isEqual:@"ids"]) && [ids containsObject:last]) || ([w hasPrefix:@"key"] && [keys containsObject:last])
            || ([w isEqual:@"name"] && ([last isEqual:@"nick"] || [last isEqual:@"user"] || [last isEqual:@"screen"]));
        last = w;
    }
    [seen setObject:@(yes) forKey:name];
    return yes;
}

// Takes out what is an account number, a key or a hash whatever its name says, and
// leaves the words around it: ug_resource_7647000000000000008 -> ug_resource_(hidden).
static NSString *sovMask(NSString *s) {
    NSUInteger n = s.length;
    if (n < 7) return s;
    if ([s containsString:@"@"] || (n >= 7 && [s containsString:@"."]) || (n >= 36 && [s containsString:@"-"])) {
        static NSRegularExpression *re; static dispatch_once_t once;   // mail, IP address, UUID
        dispatch_once(&once, ^{
            re = [NSRegularExpression regularExpressionWithPattern:@"[\\w.+-]+@[\\w-]+\\.[\\w.]+|\\b\\d{1,3}(\\.\\d{1,3}){3}\\b|[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}" options:NSRegularExpressionCaseInsensitive error:nil];
        });
        s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, n) withTemplate:kHidden];
        n = s.length;
    }
    unichar small[256], *c = n <= 256 ? small : malloc(n * sizeof(unichar));
    [s getCharacters:c range:NSMakeRange(0, n)];
    NSMutableString *out = nil;
    NSUInteger done = 0;
    for (NSUInteger i = 0; i < n; i++) {
        if (c[i] >= 128 || !isalnum(c[i])) continue;
        NSUInteger j = i, digits = 0, upper = 0, lower = 0, groups = 0, turns = 0, row = 0, longest = 0;
        int kind = 0;
        for (; j < n && c[j] < 128 && isalnum(c[j]); j++) {
            int k = isdigit(c[j]) ? 1 : isupper(c[j]) ? 2 : 3;
            digits += k == 1; upper += k == 2; lower += k == 3;
            turns += kind && k != kind;
            groups += k == 1 && kind != 1;
            row = k == 1 ? row + 1 : 0;
            longest = MAX(longest, row);
            kind = k;
        }
        NSUInteger length = j - i;
        BOOL key = (length >= 20 && digits >= 4 && upper + lower >= 4) || (length >= 12 && groups >= 2 && upper >= 2 && lower >= 2 && turns >= 6);
        if (key || longest >= 9) {
            out = out ?: [NSMutableString string];
            [out appendString:[s substringWithRange:NSMakeRange(done, i - done)]];
            [out appendString:kHidden];
            done = j;
        }
        i = j;
    }
    if (c != small) free(c);
    if (!out) return s;
    [out appendString:[s substringFromIndex:done]];
    return out;
}

static BOOL sovIsBool(id v) { return [v isKindOfClass:[NSNumber class]] && CFGetTypeID((__bridge CFTypeRef)v) == CFBooleanGetTypeID(); }
static BOOL sovIsBox(id v) { return [v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]; }

static id sovClean(id v, NSString *name, int depth) {
    if (!v || v == (id)[NSNull null]) return nil;
    if ([v isKindOfClass:[NSNumber class]]) {
        if (sovIsBool(v)) return v;
        double d = [v doubleValue];
        if (!isfinite(d)) return nil;
        if (fabs(d) >= 1e13) return kHidden;    // longer than any time, size or count: an ID
        if (sovPersonal(name) && (fabs(d) >= 1e5 || d != floor(d))) return kHidden;
        return [v isKindOfClass:[NSDecimalNumber class]] ? @(d) : v;
    }
    if ([v isKindOfClass:[NSURL class]]) v = [v absoluteString];
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = v;
        if (!s.length) return @"";
        unichar first = [s characterAtIndex:0];
        if ((first == '{' || first == '[') && s.length < 200000 && depth < 12) {   // settings packed into a string
            id inner = [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            if (sovIsBox(inner)) return sovClean(inner, name, depth + 1);
        }
        if (sovPersonal(name)) return kHidden;
        if ([s containsString:@"://"]) {        // what follows the ? is a signature, or somebody's
            NSUInteger cut = [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]].location;
            if (cut != NSNotFound) s = [s substringToIndex:cut];
        }
        s = sovMask(s);
        return s.length > 600 ? [[s substringToIndex:[s rangeOfComposedCharacterSequenceAtIndex:600].location] stringByAppendingString:@"\u2026"] : [s copy];
    }
    if ([v isKindOfClass:[NSSet class]]) v = [v allObjects];
    if (sovIsBox(v) && depth >= 12) return @"(more)";
    if ([v isKindOfClass:[NSArray class]]) {
        NSMutableArray *a = [NSMutableArray arrayWithCapacity:[v count]];
        for (id x in (NSArray *)v) { id c = sovClean(x, name, depth + 1); if (c) [a addObject:c]; }
        return a;
    }
    if ([v isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithCapacity:[v count]];
        [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(id k, id x, BOOL *stop) {
            NSString *key = [k isKindOfClass:[NSString class]] ? k : [k description];
            id c = sovClean(x, key, depth + 1);
            if (!c) return;
            // An account's number can be the key itself. Several of them become one list.
            BOOL number = key.length >= 6 && [key rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
            NSString *shown = number ? kHidden : sovMask(key);
            if (d[shown] && ![shown isEqualToString:key]) {
                NSMutableArray *list = [d[shown] isKindOfClass:[NSMutableArray class]] ? d[shown] : [NSMutableArray arrayWithObject:d[shown]];
                [list addObject:c];
                c = list;
            }
            d[shown] = c;
        }];
        return d;
    }
    if ([v isKindOfClass:[NSDate class]]) return @([v timeIntervalSince1970]);
    return [NSString stringWithFormat:@"(%@)", [v class]];
}
+ (id)clean:(id)value name:(NSString *)name { return sovClean(value, name, 0); }

#pragma mark - In words

static NSString *sovSpan(double seconds) {
    double days = seconds / 86400;
    return days >= 2 && fabs(days - round(days)) < 1e-6 ? [NSString stringWithFormat:@"%.0f days", days] : sovDuration(seconds);
}

+ (NSString *)wordsFor:(id)value name:(NSString *)name {
    if (!value) return @"Not sent";
    if (sovIsBool(value)) return [value boolValue] ? @"On" : @"Off";
    if ([value isKindOfClass:[NSString class]]) {
        if (![value length]) return @"Empty";
        if ([value isEqual:kHidden]) return @"Hidden";
        return [value stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    }
    if ([value isKindOfClass:[NSDictionary class]]) return [value count] ? sovCount([value count], @"setting", @"settings") : @"Empty";
    if ([value isKindOfClass:[NSArray class]]) {
        NSArray *a = value;
        if (!a.count) return @"Empty";
        NSMutableArray *few = [NSMutableArray array];
        if (a.count <= 4) for (id x in a) if (!sovIsBox(x)) [few addObject:[self wordsFor:x name:name]];
        NSString *line = [few componentsJoinedByString:@", "];
        return few.count == a.count && line.length <= 40 ? line : sovCount(a.count, @"item", @"items");
    }
    if (![value isKindOfClass:[NSNumber class]]) return [value description];

    double d = [value doubleValue];
    NSArray *words = sovWords(name);
    NSString *plain = [NSNumberFormatter localizedStringFromNumber:value numberStyle:NSNumberFormatterDecimalStyle];
    if (d != floor(d)) return [NSString stringWithFormat:@"%.6g", d];
    static NSSet *moment; static dispatch_once_t once;
    dispatch_once(&once, ^{ moment = sovSet(@"time ts timestamp date at deadline"); });
    BOOL s = d >= 1.4e9 && d < 2.5e9, ms = d >= 1.4e12 && d < 2.5e12;
    if ((s || ms) && [moment intersectsSet:[NSSet setWithArray:words]]) {
        return [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:ms ? d / 1000 : d] dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];
    }
    // The unit is at the end of the name, or one word before it.
    if (d > 0) for (NSUInteger i = words.count; i-- > 0 && i + 2 >= words.count;) {
        NSString *w = words[i];
        if ([@[@"ms", @"millisecond", @"milliseconds", @"millis"] containsObject:w]) return d < 1000 ? [plain stringByAppendingString:@" ms"] : fmod(d, 1000) ? [NSString stringWithFormat:@"%.4gs", d / 1000] : sovSpan(d / 1000);
        if ([@[@"second", @"seconds", @"sec", @"secs", @"insecond", @"inseconds"] containsObject:w]) return sovSpan(d);
        if ([w isEqual:@"minutes"] || [w isEqual:@"minute"]) return sovSpan(d * 60);
        if ([w isEqual:@"hours"] || [w isEqual:@"hour"]) return sovSpan(d * 3600);
        if ([w isEqual:@"days"] || [w isEqual:@"day"]) return d == 1 ? @"1 day" : [plain stringByAppendingString:@" days"];
        if ([w isEqual:@"mb"] || [w isEqual:@"kb"]) return [NSString stringWithFormat:@"%@ %@", plain, w.uppercaseString];
    }
    return plain;
}

+ (NSArray<NSArray<NSString *> *> *)inside:(id)value {
    NSMutableArray *out = [NSMutableArray array];
    [self p_inside:value name:@"" path:nil into:out];
    return out;
}
+ (void)p_inside:(id)v name:(NSString *)name path:(NSString *)path into:(NSMutableArray *)out {
    NSString *(^under)(NSString *) = ^(NSString *k) { return path ? [NSString stringWithFormat:@"%@ \u203A %@", path, k] : k; };
    if ([v isKindOfClass:[NSDictionary class]] && [v count]) {
        for (NSString *k in [[v allKeys] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) [self p_inside:v[k] name:k path:under(k) into:out];
    } else if ([v isKindOfClass:[NSArray class]] && [v count]) {
        [v enumerateObjectsUsingBlock:^(id x, NSUInteger i, BOOL *stop) { [self p_inside:x name:name path:under(@(i + 1).stringValue) into:out]; }];
    } else if (path) {
        [out addObject:@[path, [self wordsFor:v name:name]]];
    }
}

+ (NSString *)since:(NSDate *)date now:(NSDate *)now {
    NSCalendar *c = NSCalendar.currentCalendar;
    if ([c isDate:date inSameDayAsDate:now]) return [@"since " stringByAppendingString:[NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]];
    NSInteger days = [c components:NSCalendarUnitDay fromDate:[c startOfDayForDate:date] toDate:[c startOfDayForDate:now] options:0].day;
    if (days == 1) return @"since yesterday";
    NSDateFormatter *f = [NSDateFormatter new];
    [f setLocalizedDateFormatFromTemplate:days < 7 && days > 0 ? @"EEEE" : @"MMMMd"];
    return [@"since " stringByAppendingString:[f stringFromDate:date]];
}

#pragma mark - Comparing

// Every single value inside. A list has no numbers in its path, so the same things
// in another order are the same: TikTok's server shuffles several of its lists.
static void sovLeaves(id v, NSString *path, NSString *name, void (^each)(NSString *path, NSString *name, id leaf)) {
    if ([v isKindOfClass:[NSDictionary class]]) {
        [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(NSString *k, id x, BOOL *stop) { sovLeaves(x, path ? [NSString stringWithFormat:@"%@ \u203A %@", path, k] : k, k, each); }];
    } else if ([v isKindOfClass:[NSArray class]]) {
        for (id x in (NSArray *)v) sovLeaves(x, path, name, each);
    } else if (![name hasSuffix:@"_ts"] && ![name hasSuffix:@"timestamp"]) {   // the time of the request is new every time
        each(path ?: @"", name, v);
    }
}
// Two spellings of the same value: true and 1, and one picture on two of TikTok's servers.
static NSString *sovSame(id leaf) {
    if ([leaf isKindOfClass:[NSNumber class]]) return [NSString stringWithFormat:@"%.10g", [leaf doubleValue]];
    NSRange p = [leaf rangeOfString:@"://p"];
    if (p.location != NSNotFound) {
        NSUInteger end = NSMaxRange(p);
        while (end < [leaf length] && [leaf characterAtIndex:end] >= '0' && [leaf characterAtIndex:end] <= '9') end++;
        return [@"s" stringByAppendingString:[leaf stringByReplacingCharactersInRange:NSMakeRange(p.location, end - p.location) withString:@"://p"]];
    }
    return [@"s" stringByAppendingString:leaf];
}
static uint64_t sovHash(NSString *s, uint64_t h) {
    unichar c[128];
    for (NSUInteger at = 0, n = s.length; at < n; at += 128) {
        NSUInteger m = MIN(n - at, 128);
        [s getCharacters:c range:NSMakeRange(at, m)];
        for (NSUInteger i = 0; i < m; i++) h = (h ^ c[i]) * 1099511628211ULL;
    }
    return h;
}
// The same for the same things in any order.
static NSNumber *sovPrint(id v) {
    __block uint64_t sum = sovIsBox(v) ? 7 : 3;
    sovLeaves(v, nil, nil, ^(NSString *path, NSString *name, id leaf) { sum += sovHash(sovSame(leaf), sovHash(path, 14695981039346656037ULL) * 31); });
    return @((long long)sum);
}

// @[path, was, is] for what differs inside two boxes. "" for not there.
static NSArray *sovParts(id was, id is) {
    NSMutableDictionary<NSString *, NSArray *> *what = [NSMutableDictionary dictionary];   // line -> path, words
    NSCountedSet *(^lines)(id) = ^(id v) {
        NSCountedSet *all = [NSCountedSet set];
        sovLeaves(v, nil, nil, ^(NSString *path, NSString *name, id leaf) {
            NSString *line = [NSString stringWithFormat:@"%@\n%@", path, sovSame(leaf)];
            [all addObject:line];
            if (!what[line]) what[line] = @[path, [SovereignExperiments wordsFor:leaf name:name]];
        });
        return all;
    };
    NSCountedSet *a = lines(was), *b = lines(is);
    NSMutableDictionary<NSString *, NSArray<NSMutableArray *> *> *byPath = [NSMutableDictionary dictionary];
    void (^sort)(NSCountedSet *, NSCountedSet *, int) = ^(NSCountedSet *in, NSCountedSet *other, int side) {
        for (NSString *line in in) for (NSInteger n = [in countForObject:line] - (NSInteger)[other countForObject:line]; n > 0; n--) {
            NSArray *w = what[line];
            if (!byPath[w[0]]) byPath[w[0]] = @[[NSMutableArray array], [NSMutableArray array]];
            [byPath[w[0]][side] addObject:w[1]];
        }
    };
    sort(a, b, 0);
    sort(b, a, 1);
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *path in [byPath.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSArray *gone = [byPath[path][0] sortedArrayUsingSelector:@selector(compare:)], *new = [byPath[path][1] sortedArrayUsingSelector:@selector(compare:)];
        // One for one is a change. In a list where more moved, nobody can say what became what.
        if (gone.count == 1 && new.count == 1) { [out addObject:@[path, gone[0], new[0]]]; continue; }
        for (NSString *w in gone) [out addObject:@[path, w, @""]];
        for (NSString *w in new) [out addObject:@[path, @"", w]];
    }
    return out;
}

// A change as it is kept: n the name, b and a before and after, x and y their prints,
// p what differs inside and c how much. A box is kept as words: its insides are in p.
static id sovKept(id v, NSString *name) { return sovIsBox(v) ? [SovereignExperiments wordsFor:v name:name] : v; }

static NSArray<NSDictionary *> *sovCompare(NSDictionary *was, NSDictionary *is) {
    NSMutableArray *out = [NSMutableArray array];
    void (^one)(NSString *, id, id) = ^(NSString *name, id b, id a) {
        if (b && a && [b isEqual:a]) return;
        if ([name hasSuffix:@"_ts"] || [name hasSuffix:@"timestamp"]) return;
        NSNumber *x = b ? sovPrint(b) : nil, *y = a ? sovPrint(a) : nil;
        if (x && y && [x isEqual:y]) return;
        NSMutableDictionary *c = [@{@"n": name} mutableCopy];
        c[@"b"] = sovKept(b, name); c[@"a"] = sovKept(a, name);
        c[@"x"] = x; c[@"y"] = y;
        if (sovIsBox(b) && sovIsBox(a)) {
            NSArray *parts = sovParts(b, a);
            c[@"c"] = @(parts.count);
            c[@"p"] = parts.count > kParts ? [parts subarrayWithRange:NSMakeRange(0, kParts)] : parts;
        }
        [out addObject:c];
    };
    [was enumerateKeysAndObjectsUsingBlock:^(NSString *name, id b, BOOL *stop) { one(name, b, is[name]); }];
    [is enumerateKeysAndObjectsUsingBlock:^(NSString *name, id a, BOOL *stop) { if (!was[name]) one(name, nil, a); }];
    return out;
}

// Several comparisons as one: what it was at first and what it is at last. What went
// and came back is gone from the list.
static NSArray<NSDictionary *> *sovFold(NSArray<NSArray<NSDictionary *> *> *lists) {
    NSMutableDictionary<NSString *, NSMutableDictionary *> *net = [NSMutableDictionary dictionary];
    for (NSArray *list in lists) for (NSDictionary *c in list) {
        NSMutableDictionary *e = net[c[@"n"]];
        if (!e) { net[c[@"n"]] = [c mutableCopy]; continue; }
        e[@"a"] = c[@"a"]; e[@"y"] = c[@"y"];
        NSMutableArray *parts = [e[@"p"] mutableCopy] ?: [NSMutableArray array];
        for (NSArray *p in c[@"p"]) {
            NSUInteger at = [parts indexOfObjectPassingTest:^BOOL(NSArray *q, NSUInteger i, BOOL *stop) { return [q[0] isEqual:p[0]] && [q[2] isEqual:p[1]]; }];
            if (at == NSNotFound) { [parts addObject:p]; continue; }
            if ([parts[at][1] isEqual:p[2]]) [parts removeObjectAtIndex:at];
            else parts[at] = @[p[0], parts[at][1], p[2]];
        }
        if (!e[@"p"] && !c[@"p"]) continue;
        NSUInteger most = MAX([e[@"c"] unsignedIntegerValue], [c[@"c"] unsignedIntegerValue]);
        e[@"p"] = parts;
        e[@"c"] = @(most > kParts ? most : parts.count);
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *e in net.allValues) if (!(e[@"x"] == e[@"y"] || [e[@"x"] isEqual:e[@"y"]])) [out addObject:e];
    return out;
}

#pragma mark - Remembering

+ (instancetype)shared {
    static SovereignExperiments *s; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Sovereign"];
        //   +[AWEOnlineABTestManager sharedManager]  @16@0:8
        //   -[AWEOnlineABTestManager abTestData]     @16@0:8, atomic
        //   -[AWEABTestManager hasReadAllData]       B16@0:8. NO while TikTok starts: until then the
        //   dictionary holds only what the start needs, and the rest would look taken away.
        s = [[self alloc] initWithFolder:dir read:^NSDictionary *{
            id (^only)(NSString *) = ^id(NSString *name) {
                Class c = NSClassFromString(name);
                SEL shared = NSSelectorFromString(@"sharedManager");
                return [c respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(c, shared) : nil;
            };
            id state = only(@"AWEABTestManager");
            id store = only(@"AWEOnlineABTestManager");
            return sovBool(state, @"hasReadAllData") ? sovValue(store, @"abTestData") : nil;
        }];
    });
    return s;
}

- (instancetype)initWithFolder:(NSString *)folder read:(NSDictionary *(^)(void))read {
    self = [super init];
    _folder = [folder copy];
    _read = [read copy];
    _queue = dispatch_queue_create("tweak.sovereign.experiments", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    _clock = ^NSDate *{ return [NSDate date]; };
    _version = ^NSString *{ return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @""; };
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSURL fileURLWithPath:folder isDirectory:YES] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];   // "on this phone only"
    return self;
}

// The values are kept as JSON, which packs to two thirds of a property list. The log has dates.
- (NSDictionary *)p_open:(NSString *)file {
    NSData *d = [NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:file]];
    d = [d decompressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:nil];
    id v = !d ? nil : [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] ?: [NSPropertyListSerialization propertyListWithData:d options:0 format:nil error:nil];
    return [v isKindOfClass:[NSDictionary class]] ? v : nil;
}
- (void)p_save:(NSDictionary *)v as:(NSString *)file {
    NSData *d = [NSJSONSerialization isValidJSONObject:v] ? [NSJSONSerialization dataWithJSONObject:v options:NSJSONWritingWithoutEscapingSlashes error:nil] : nil;
    d = d ?: [NSPropertyListSerialization dataWithPropertyList:v format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    [[d compressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:nil] writeToFile:[_folder stringByAppendingPathComponent:file] atomically:YES];
}

// Reads, compares with last time and writes down what is new. On the queue.
//   experiments-now   the values, cleaned, as of the last comparison
//   experiments-log   last, visit, since: dates. looks: how many comparisons, often: name -> how
//                     many of them it differed in. days: w when, v a new TikTok version, c changes
- (SovExperimentLook *)p_look:(BOOL)visit {
    NSDictionary *raw = _read ? _read() : nil;
    if (![raw isKindOfClass:[NSDictionary class]] || !raw.count) return visit ? [SovExperimentLook new] : nil;
    NSMutableDictionary *now = [NSMutableDictionary dictionaryWithCapacity:raw.count];
    [raw enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
        // A name can hold a bug's number (fix_7377384279_...). An account's is longer, or all there is.
        if (![k isKindOfClass:[NSString class]] || [k rangeOfString:@"^[0-9]{6,}$|[0-9]{15}" options:NSRegularExpressionSearch].length) return;
        now[k] = sovClean(v, k, 0);
    }];

    NSDate *date = self.clock();
    NSString *version = self.version() ?: @"";
    NSDictionary *was = [self p_open:@"experiments-now"];
    NSMutableDictionary *log = [[self p_open:@"experiments-log"] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableArray *days = [log[@"days"] mutableCopy] ?: [NSMutableArray array];
    NSMutableDictionary *often = [log[@"often"] mutableCopy] ?: [NSMutableDictionary dictionary];
    BOOL first = ![was[@"values"] isKindOfClass:[NSDictionary class]] || !log[@"last"];
    if (first) {
        [log removeAllObjects]; [days removeAllObjects]; [often removeAllObjects];
        log[@"since"] = date;
        [self p_save:@{@"version": version, @"values": now} as:@"experiments-now"];
    } else {
        NSArray *changes = sovCompare(was[@"values"], now);
        BOOL updated = ![version isEqual:was[@"version"]];
        // Looking again right away proves nothing about how often a value moves.
        if ([date timeIntervalSinceDate:log[@"last"]] >= 3600 || changes.count) log[@"looks"] = @([log[@"looks"] integerValue] + 1);
        for (NSDictionary *c in changes) often[c[@"n"]] = @([often[c[@"n"]] integerValue] + 1);
        if (changes.count) {
            NSMutableDictionary *day = [@{@"w": date, @"c": changes} mutableCopy];
            if (updated) day[@"v"] = version;
            [days addObject:day];
        }
        if (changes.count || updated) [self p_save:@{@"version": version, @"values": now} as:@"experiments-now"];
    }
    if (visit) {
        NSDate *before = log[@"visit"];
        if (!before) log[@"visit"] = date;
        else if ([date timeIntervalSinceDate:before] > kVisit) { log[@"since"] = before; log[@"visit"] = date; }
    }
    NSUInteger total = 0;
    for (NSDictionary *day in days) total += [day[@"c"] count];
    while (total > kLog && days.count > 1) {
        // What falls off the end can't be part of "since" any more.
        if ([days[0][@"w"] compare:log[@"since"]] == NSOrderedDescending) log[@"since"] = days[0][@"w"];
        total -= [days[0][@"c"] count];
        [days removeObjectAtIndex:0];
    }
    log[@"last"] = _last = date;
    log[@"days"] = days;
    log[@"often"] = often;
    [self p_save:log as:@"experiments-log"];
    return visit ? [self p_lookWith:now log:log first:first] : nil;
}

- (void)compareIfDue {
    dispatch_async(_queue, ^{ @autoreleasepool {
        NSDate *last = self->_last ?: (self->_last = [self p_open:@"experiments-log"][@"last"]);
        if (last && [NSCalendar.currentCalendar isDate:last inSameDayAsDate:self.clock()]) return;
        [self p_look:NO];
    } });
}

- (void)look:(void (^)(SovExperimentLook *))done {
    dispatch_async(_queue, dispatch_block_create_with_qos_class(DISPATCH_BLOCK_ENFORCE_QOS_CLASS, QOS_CLASS_USER_INITIATED, 0, ^{ @autoreleasepool {
        SovExperimentLook *look = [self p_look:YES];
        dispatch_async(dispatch_get_main_queue(), ^{ done(look); });
    } }));
}
- (void)wait { dispatch_sync(_queue, ^{}); }

#pragma mark - Settings

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES}];
    [SovereignRegistry addSection:@"Experiments" rows:@[
        @{@"title": @"Experiments on you", @"detail": @"Shows which tests TikTok is running on your account, and what has changed since you last looked.",
          @"action": ^(UIViewController *from) {
              UIViewController *screen = [[SovExperimentsScreen alloc] initWithSource:[SovereignExperiments shared]];
              if (from.navigationController) [from.navigationController pushViewController:screen animated:YES];
              else [from presentViewController:sovNav(screen) animated:YES completion:nil];
          }},
        @{@"key": kOn, @"title": @"Look for changes once a day", @"detail": @"Checks once a day if TikTok changed any of its tests on you. The results stay on your phone.", @"keep": @YES},
    ]];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [[self shared] p_later]; }];
}
// Half a minute after TikTok opens, when it is done with its own start.
- (void)p_later {
    if (_waiting || ![SovereignManager on:kOn]) return;
    _waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * (int64_t)NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        self->_waiting = NO;
        if ([SovereignManager on:kOn]) [self compareIfDue];
    });
}

#pragma mark - For the screens

static NSArray<SovExperiment *> *sovSorted(NSArray<SovExperiment *> *list, BOOL byArea) {
    return [list sortedArrayUsingComparator:^NSComparisonResult(SovExperiment *a, SovExperiment *b) {
        if (byArea && a.area != b.area) return a.area < b.area ? NSOrderedAscending : NSOrderedDescending;
        return [a.title compare:b.title options:NSCaseInsensitiveSearch | NSNumericSearch];
    }];
}
static SovExperiment *sovMake(NSString *name, id value) {
    SovExperiment *e = [SovExperiment new];
    e.name = name;
    e.title = [SovereignExperiments titleOf:name];
    e.area = [SovereignExperiments areaOf:name];
    e.value = value;
    return e;
}
static SovExperimentChanges *sovChanges(NSArray<NSDictionary *> *list, NSSet *restless) {
    NSMutableArray *changed = [NSMutableArray array], *started = [NSMutableArray array], *stopped = [NSMutableArray array], *noise = [NSMutableArray array];
    for (NSDictionary *c in list) {
        SovExperiment *e = sovMake(c[@"n"], c[@"a"]);
        e.before = c[@"b"]; e.parts = c[@"p"]; e.partCount = [c[@"c"] unsignedIntegerValue];
        [([restless containsObject:e.name] ? noise : !e.before ? started : !e.value ? stopped : changed) addObject:e];
    }
    SovExperimentChanges *all = [SovExperimentChanges new];
    all.changed = sovSorted(changed, YES); all.started = sovSorted(started, YES); all.stopped = sovSorted(stopped, YES); all.restless = sovSorted(noise, YES);
    return all;
}

- (SovExperimentLook *)p_lookWith:(NSDictionary *)now log:(NSDictionary *)log first:(BOOL)first {
    SovExperimentLook *look = [SovExperimentLook new];
    NSMutableArray *all = [NSMutableArray arrayWithCapacity:now.count], *areas = [NSMutableArray array];
    NSMutableDictionary *byName = [NSMutableDictionary dictionaryWithCapacity:now.count];
    for (NSUInteger i = 0; i < [SovereignExperiments areas].count; i++) [areas addObject:[NSMutableArray array]];
    [now enumerateKeysAndObjectsUsingBlock:^(NSString *name, id v, BOOL *stop) { [all addObject:byName[name] = sovMake(name, v)]; }];
    look.all = sovSorted(all, NO);
    for (SovExperiment *e in look.all) [areas[e.area] addObject:e];
    look.byName = byName;
    look.byArea = areas;

    // Different in most comparisons, and more than twice: that is how it is, not news.
    NSMutableSet *restless = [NSMutableSet set];
    NSInteger looks = [log[@"looks"] integerValue];
    [log[@"often"] enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSNumber *n, BOOL *stop) { if (n.integerValue > 2 && n.integerValue * 2 > looks) [restless addObject:name]; }];
    NSMutableArray *recent = [NSMutableArray array], *days = [NSMutableArray array];
    NSString *updated = nil;
    for (NSDictionary *day in log[@"days"]) {
        if ([day[@"w"] compare:log[@"since"]] == NSOrderedDescending) { [recent addObject:day[@"c"]]; updated = day[@"v"] ?: updated; }
        SovExperimentChanges *c = sovChanges(day[@"c"], restless);
        c.when = day[@"w"]; c.version = day[@"v"];
        if (c.count || c.version) [days insertObject:c atIndex:0];
    }
    look.days = days;
    look.since = first ? nil : log[@"since"];
    look.changes = sovChanges(sovFold(recent), restless);
    look.changes.version = updated;
    return look;
}

- (void)find:(NSString *)text in:(NSArray<SovExperiment *> *)list then:(void (^)(NSArray<SovExperiment *> *))done {
    NSMutableArray *words = [[text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet] mutableCopy];
    [words removeObject:@""];
    dispatch_async(_queue, dispatch_block_create_with_qos_class(DISPATCH_BLOCK_ENFORCE_QOS_CLASS, QOS_CLASS_USER_INITIATED, 0, ^{ @autoreleasepool {
        NSMutableArray *found = [NSMutableArray array];
        for (SovExperiment *e in list) {
            // Only this queue reads or writes `hay`.
            if (!e.hay) e.hay = [NSString stringWithFormat:@"%@ %@ %@", e.name, e.title, [SovereignExperiments knownNamed:e.name][@"title"] ?: @""].lowercaseString;
            BOOL all = YES;
            for (NSString *w in words) if (![e.hay containsString:w]) { all = NO; break; }
            if (all) [found addObject:e];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(found); });
    } }));
}

#pragma mark - The ones whose code was read

// Only what the code of 48.3.0 shows, with the method that reads the flag.
static double sovIn(id box, NSString *key) {
    id v = [box isKindOfClass:[NSDictionary class]] ? box[key] : nil;
    return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 0;
}
static NSString *sovYes(BOOL yes, NSString *a, NSString *b) { return yes ? a : b; }

+ (NSArray<NSDictionary *> *)known {
    static NSArray *all; static dispatch_once_t once;
    NSDictionary *(^flag)(NSString *, NSString *, NSString *, NSString *(^)(id)) = ^(NSString *name, NSString *title, NSString *what, NSString *(^words)(id)) {
        return @{@"name": name, @"title": title, @"what": what, @"words": ^NSString *(id v) { return [v isKindOfClass:[NSNumber class]] ? words(v) : nil; }};
    };
    NSDictionary *(^box)(NSString *, NSString *, NSString *(^)(id), NSString *) = ^(NSString *name, NSString *title, NSString *(^what)(id), NSString *key) {
        return @{@"name": name, @"title": title, @"what": what, @"words": ^NSString *(id v) { return [v isKindOfClass:[NSDictionary class]] ? sovYes(sovIn(v, key) != 0, @"On", @"Off") : nil; }};
    };
    dispatch_once(&once, ^{ all = @[
        // -[TTKUGLowActiveUserSurveyInvestigator isEnabledBySettings], isEnableDisplayInterval, isHitRandomRate
        box(@"low_active_survey", @"Questions about videos", ^NSString *(id v) {
            double gap = sovIn(v, @"min_vv_interval"), ratio = sovIn(v, @"ratio");
            BOOL even = ratio > 0 && fabs(1 / ratio - round(1 / ratio)) < 0.01;
            NSString *chance = ratio >= 1 ? @"every time" : even ? [NSString stringWithFormat:@"one time in %.0f", 1 / ratio] : [NSString stringWithFormat:@"%.0f times in 100", ratio * 100];
            NSString *how = gap >= 1 && ratio > 0 ? [NSString stringWithFormat:@" At least %.0f videos apart, and then %@.", gap, chance] : @"";
            return [@"TikTok asks people who don\u2019t use it much what they think of a video." stringByAppendingString:how];
        }, @"is_enable"),
        // -[TTKFeedAbnormalRecoveryComponent tryInsertCachedAwemeAtTop], -[TTKFeedAbnormalRecoverManager abnoralRecoveryExpireTimeInSeconds]
        box(@"refresh_recovery_config", @"Coming back to the same video", ^NSString *(id v) {
            double s = sovIn(v, @"background_expire_time_insecond");
            return [@"If iOS closed TikTok in the background, TikTok opens on the video you were watching" stringByAppendingString:s > 0 ? [NSString stringWithFormat:@", for up to %@.", sovSpan(s)] : @"."];
        }, @"enable_background_exit_recovery"),
        // TTKFeedInteractionPlayProgressManager, through the Swift readers of its Duration and Playback
        box(@"feed_play_progress_continue_config", @"Picking up where you left off", ^NSString *(id v) {
            double longer = sovIn(v, @"duration") / 1000, watched = sovIn(v, @"playback") / 1000;
            return longer > 0 && watched > 0 ? [NSString stringWithFormat:@"Videos longer than %@ pick up where you left off if you watched %@ of them.", sovDuration(longer), sovDuration(watched)] : @"Long videos pick up where you left off.";
        }, @"enable"),
        // -[AWEBackgroundAudioSettingsManager backgroundAudioMode]
        flag(@"background_play_enable", @"Sound with the screen off", @"Keeps a video\u2019s sound playing when you lock your phone or leave TikTok.", ^NSString *(id v) {
            return [v integerValue] == 1 ? @"Until you close it" : sovYes([v integerValue] > 0, @"On", @"Off"); }),
        // showFeedTakoButtonImpl(enterFrom:playlistPreviousPage:), Swift
        flag(@"tako_entrance_hide_feed", @"AI button on videos", @"The small face above the creator\u2019s picture opens TikTok\u2019s AI chat.", ^NSString *(id v) { return sovYes([v boolValue], @"Hidden", @"Shown"); }),
        // +[TTKFeedInteractionUniversalConfig rightContainerChildNodesWithPageContext:]
        flag(@"dislike_to_main_area", @"Not interested button", @"You tap a button next to the video instead of holding the video.", ^NSString *(id v) { return sovYes([v integerValue] > 0, @"On", @"Off"); }),
        // the same list; a C function reads the key
        flag(@"expose_repost_button", @"Repost button", @"You tap a button next to the video instead of opening the share menu.", ^NSString *(id v) { return sovYes([v integerValue] > 0, @"On", @"Off"); }),
        // -[AWEAntiAddictedTimeManager showEngagementCount], -[TTKFeedEngagementCountHiddenService isHidden]
        flag(@"hidden_engagement_count_status", @"Numbers under the buttons", @"Shows how many likes, comments, saves and shares a video has. Family settings can hide these numbers, too.", ^NSString *(id v) {
            NSInteger n = [v integerValue]; return sovYes(n == 1 || n == 2, @"Hidden", @"Shown"); }),
        // +[AWEAppDarkForestSettingManager commentSuggestedSearchStyle]
        flag(@"comment_suggested_search", @"Search line above comments", @"Suggests something to search for above the comments.", ^NSString *(id v) { return sovYes([v integerValue] != 0, @"On", @"Off"); }),
        // +[TTKABTest shouldHideEngagementData], asked by the cells of the search results
        flag(@"search_should_hide_engagement_data", @"Like counts in search results", @"Decides if search shows how many likes a video has.", ^NSString *(id v) { return sovYes([v boolValue], @"Hidden", @"Shown"); }),
        // -[AWEOfflineVideoDataService deleteUselessCacheWithCompletion:]
        flag(@"offline_mode_expire_interval_hour_settings", @"How long offline videos stay", @"After that, TikTok deletes what you downloaded for offline use.", ^NSString *(id v) { return sovSpan([v doubleValue] * 3600); }),
        // -[TTKFriendsConfigImpl enableRedDotPolling], asked by -[TTKFriendsRedDotAggregateManager startPolling]
        flag(@"friend_tab_red_dot_with_polling", @"Looking for new red dots", @"The Friends tab keeps checking for new posts.", ^NSString *(id v) { return sovYes([v boolValue], @"On", @"Off"); }),
        // -[TTKVideoAutoScrollConfig enabledFYPAutoScroll]
        flag(@"fyp_auto_scroll", @"TikTok's own auto scroll", @"Decides if For You has TikTok\u2019s auto scroll.", ^NSString *(id v) { return sovYes([v boolValue], @"On", @"Off"); }),
    ]; });
    return all;
}
+ (NSDictionary *)knownNamed:(NSString *)name {
    static NSDictionary *index; static dispatch_once_t once;
    dispatch_once(&once, ^{ index = [NSDictionary dictionaryWithObjects:[self known] forKeys:[[self known] valueForKey:@"name"]]; });
    return name ? index[name] : nil;
}
+ (NSString *)whatOf:(NSString *)name value:(id)value {
    id what = [self knownNamed:name][@"what"];
    return !what || [what isKindOfClass:[NSString class]] ? what : ((NSString *(^)(id))what)(value);
}
@end

@implementation SovExperiment
- (NSString *)words { return [SovereignExperiments wordsFor:self.value name:self.name]; }
- (NSString *)wordsBefore { return [SovereignExperiments wordsFor:self.before name:self.name]; }
@end

@implementation SovExperimentChanges
- (NSUInteger)count { return self.changed.count + self.started.count + self.stopped.count; }
@end

@implementation SovExperimentLook
- (SovExperiment *)named:(NSString *)name { return name ? self.byName[name] : nil; }
- (NSArray<SovExperiment *> *)inArea:(NSUInteger)area { return area < self.byArea.count ? self.byArea[area] : @[]; }
@end
