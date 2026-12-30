#import "SovereignRules.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignTopics.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <stdatomic.h>

NSNotificationName const SovRulesChangedNotification = @"SovRulesChanged";

static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
NSTimeInterval (*SovRulesClock)(void);
static NSTimeInterval sovNow(void) { return SovRulesClock ? SovRulesClock() : [NSDate date].timeIntervalSince1970; }

#pragma mark - Text

// Lower case, no accents, full-width letters made normal, so "Café" is "cafe".
static NSString *sovFold(NSString *s) {
    return s.length ? [s stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:nil] : nil;
}

// Scripts written without spaces (or, for Korean, with endings stuck to the word),
// where "whole word" cannot be decided cheaply. These are looked up inside the text.
static BOOL sovUnspaced(unichar c) {
    return (c >= 0x0E00 && c <= 0x0EFF) || (c >= 0x1000 && c <= 0x109F) || (c >= 0x1780 && c <= 0x17FF) ||
           (c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF) || (c >= 0xAC00 && c <= 0xD7AF) || (c >= 0xF900 && c <= 0xFAFF);
}

static BOOL sovWordChar(unichar c) {
    if (c < 128) return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z');
    static NSCharacterSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = NSCharacterSet.alphanumericCharacterSet; });
    return [set characterIsMember:c];
}

// Splits folded text into words. "don't" is one word, @names are left out, and a
// #hashtag counts as a word too and is also added to tags.
static NSArray<NSString *> *sovWords(NSString *folded, NSMutableArray<NSString *> *tags) {
    NSUInteger n = MIN(folded.length, 4000);
    if (!n) return @[];
    unichar *text = malloc(n * sizeof(unichar)), *word = malloc(n * sizeof(unichar));
    [folded getCharacters:text range:NSMakeRange(0, n)];
    NSMutableArray *out = [NSMutableArray array];
    NSUInteger len = 0;
    BOOL inTag = NO;
    for (NSUInteger i = 0; i <= n && out.count < 500; i++) {
        unichar c = i < n ? text[i] : ' ';
        if (sovWordChar(c) || (inTag && c == '_')) { word[len++] = c; continue; }
        if ((c == '\'' || c == 0x2019) && len && !inTag) continue;
        if (len) {
            NSString *w = [NSString stringWithCharacters:word length:len];
            [out addObject:w];
            if (inTag) [tags addObject:w];
            len = 0;
        }
        inTag = c == '#' || c == 0xFF03;
        if (c == '@') while (i + 1 < n && (sovWordChar(text[i + 1]) || text[i + 1] == '.' || text[i + 1] == '_')) i++;
    }
    free(text); free(word);
    return out;
}

static NSString *sovTag(NSString *s) {
    s = sovFold([s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
    while ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    return s.length ? s : nil;
}

// On almost everything, so muting one would empty the feed and comparing by one
// would match any two videos.
static BOOL sovCommonTag(NSString *tag) {
    static NSSet *common;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        common = [NSSet setWithArray:@[@"fy", @"xyzbca", @"xyzcba", @"tiktok", @"tiktokviral", @"trend", @"trending", @"trendingvideo", @"trends",
            @"parati", @"paratii", @"pourtoi", @"explore", @"explorepage", @"blowthisup", @"goviral", @"video", @"videos", @"foruyou", @"4u", @"4upage",
            @"foru", @"forupage", @"capcut", @"blowup", @"relatable", @"tiktoktrend", @"fup", @"greenscreen", @"duet", @"stitch", @"reels"]];
    });
    return [common containsObject:tag] || [tag hasPrefix:@"fyp"] || [tag hasPrefix:@"foryou"] || [tag hasPrefix:@"viral"];
}

// Words that say nothing about what a video is.
static BOOL sovDullWord(NSString *w) {
    static NSSet *dull;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dull = [NSSet setWithArray:[@"the and for are but not you your yours all any can cant could couldnt had has have having her hers him his how its "
            "ive our ours out she was were wasnt who why what when where which will with wont would wouldnt this that thats these those they them their theyre "
            "there here from into over under about after again also always because been before being both did didnt does doesnt doing done dont down each even ever "
            "every few get gets getting got give goes going gone gonna gotta just keep know let lets like likes literally lol lmao made make makes making many may maybe me "
            "might mine more most much must need never new next now off okay old once one ones only other own part per please put really said same say says see "
            "should since some someone something still such sure take than thank thanks then thing things think though through time too try trying two until "
            "upon use used using very via wait want wants way well went while without yes yet you youre youll youve day days today tonight tomorrow yesterday week "
            "year years life people person guys everyone anyone nobody everything anything nothing love loved good great best better bad back look looks looking "
            "come came first last little big long lot lots real right left video videos follow comment comments watch tiktok link bio part2 pov omg "
            "que los las una uno por para con como pero mas muy este esta esto eso del nos sus son hay ser estoy cuando porque todo todos "
            "nao uma voce isso mais dos das les des une pour dans sur est pas qui avec tout mon mes cest und der die das ist nicht ein eine mit auf fur ich"
            componentsSeparatedByString:@" "]];
    });
    return [dull containsObject:w];
}

static BOOL sovAllDigits(NSString *w) {
    return [w rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}

static NSString *sovClip(NSString *s, NSUInteger max) {
    if (s.length <= max) return s;
    NSRange whole = [s rangeOfComposedCharacterSequenceAtIndex:max - 1];
    return [[s substringToIndex:whole.location] stringByAppendingString:@"\u2026"];
}

#pragma mark - Time

NSTimeInterval sovRuleExpiry(SovRuleSpan span, NSTimeInterval now) {
    return span == SovRuleDay ? now + 86400 : span == SovRuleWeek ? now + 7 * 86400 : 0;
}

NSString *sovRuleUntil(NSTimeInterval expires, NSTimeInterval now) {
    if (expires <= 0) return nil;
    static NSDateFormatter *hour, *weekday, *date;   // formatters are thread-safe once set up
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hour = [NSDateFormatter new]; hour.timeStyle = NSDateFormatterShortStyle; hour.dateStyle = NSDateFormatterNoStyle;
        weekday = [NSDateFormatter new]; [weekday setLocalizedDateFormatFromTemplate:@"EEEE"];
        date = [NSDateFormatter new]; [date setLocalizedDateFormatFromTemplate:@"dMMM"];
    });
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *end = [NSDate dateWithTimeIntervalSince1970:expires];
    NSDate *today = [cal startOfDayForDate:[NSDate dateWithTimeIntervalSince1970:now]];
    NSInteger days = [cal components:NSCalendarUnitDay fromDate:today toDate:[cal startOfDayForDate:end] options:0].day;
    NSString *when = days <= 0 ? [hour stringFromDate:end] : days == 1 ? @"tomorrow"
                   : days < 7 ? [weekday stringFromDate:end] : [date stringFromDate:end];
    return [@"until " stringByAppendingString:when];
}

BOOL sovRuleQuietAt(time_t when, NSInteger start, NSInteger end, NSInteger days) {
    struct tm t;
    if (!localtime_r(&when, &t)) return NO;
    NSInteger m = t.tm_hour * 60 + t.tm_min;
    BOOL today = days >> t.tm_wday & 1, yesterday = days >> (t.tm_wday + 6) % 7 & 1;
    if (start == end) return today;
    if (start < end) return today && m >= start && m < end;
    return (today && m >= start) || (yesterday && m < end);   // past midnight belongs to the evening before
}

NSString *sovRuleHours(SovRule *r) {
    if (!r.timed) return nil;
    static NSDateFormatter *clock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        clock = [NSDateFormatter new]; clock.timeStyle = NSDateFormatterShortStyle; clock.dateStyle = NSDateFormatterNoStyle;
        clock.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];   // so no hour is missing on the day clocks change
    });
    NSString *(^at)(NSInteger) = ^(NSInteger m) { return [clock stringFromDate:[NSDate dateWithTimeIntervalSince1970:m * 60]]; };
    NSString *when = r.starts == r.ends ? @"all day" : [NSString stringWithFormat:@"%@ to %@", at(r.starts), at(r.ends)];
    if (r.days == 127) return when;
    if (r.days == 0x3e || r.days == 0x41) return [when stringByAppendingString:r.days == 0x3e ? @", weekdays" : @", weekends"];
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSMutableArray *names = [NSMutableArray array];
    for (NSUInteger i = 0; i < 7; i++) {
        NSUInteger day = (cal.firstWeekday - 1 + i) % 7;
        if (r.days >> day & 1) [names addObject:cal.shortStandaloneWeekdaySymbols[day]];
    }
    return [NSString stringWithFormat:@"%@, %@", when, names.count ? [names componentsJoinedByString:@" "] : @"no days"];
}

// The ages the rules screen offers, so a reason can use the same words.
static NSString *sovAgeName(NSTimeInterval s) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{@3600: @"an hour", @21600: @"6 hours", @86400: @"a day", @259200: @"3 days", @604800: @"a week", @2592000: @"a month",
                  @7776000: @"3 months", @15552000: @"6 months", @31536000: @"a year", @63072000: @"2 years"};
    });
    return names[@((long)s)] ?: [NSString stringWithFormat:@"%ld days", MAX(1L, lround(s / 86400))];
}

// "es-MX" and "es" are the same language here. nil when TikTok does not know it.
static NSString *sovLanguage(NSString *code) {
    NSString *s = [code.lowercaseString componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]].firstObject;
    static NSSet *known;
    static NSDictionary *same;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        known = [NSSet setWithArray:NSLocale.ISOLanguageCodes];
        same = @{@"in": @"id", @"iw": @"he", @"tl": @"fil", @"no": @"nb", @"ji": @"yi", @"cmn": @"zh"};
    });
    s = same[s] ?: s;
    return s.length && ![@[@"un", @"und", @"mul", @"zxx"] containsObject:s] && [known containsObject:s] ? s : nil;
}

static NSString *sovLanguageName(NSString *code) {
    NSString *name = [NSLocale.currentLocale localizedStringForLanguageCode:code] ?: code;
    return name.length ? [[name substringToIndex:1].localizedUppercaseString stringByAppendingString:[name substringFromIndex:1]] : code;
}

#pragma mark - One rule

static NSString *const kKindNames[] = {@"creator", @"hashtag", @"word", @"sound", @"similar", @"topic"};

@implementation SovRule

+ (instancetype)kind:(SovRuleKind)kind value:(NSString *)value label:(NSString *)label {
    if (!value.length) return nil;
    SovRule *r = [self new];
    r.ruleID = NSUUID.UUID.UUIDString;
    r.kind = kind;
    r.value = value;
    r.label = label;
    r.created = sovNow();
    return r;
}

+ (instancetype)ruleFromText:(NSString *)typed {
    NSString *s = [typed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (s.length < 2 || s.length > 100) return nil;
    if ([s hasPrefix:@"@"]) {
        NSString *handle = sovFold([s substringFromIndex:1]);
        return [handle containsString:@" "] ? nil : [self kind:SovRuleCreator value:handle label:[@"@" stringByAppendingString:[s substringFromIndex:1]]];
    }
    if ([s hasPrefix:@"#"]) {
        NSString *tag = sovTag(s);
        return [tag containsString:@" "] ? nil : [self kind:SovRuleHashtag value:tag label:[@"#" stringByAppendingString:[s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]]]];
    }
    NSString *folded = sovFold(s);
    NSArray *words = sovWords(folded, nil);
    BOOL inside = NO;
    for (NSUInteger i = 0; i < folded.length && !inside; i++) inside = sovUnspaced([folded characterAtIndex:i]);
    return [self kind:SovRuleWord value:words.count && !inside ? [words componentsJoinedByString:@" "] : folded label:s];
}

+ (instancetype)topic:(NSString *)name {
    NSString *s = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length && s.length <= 100 ? [self kind:SovRuleTopic value:sovTopicKey(s) label:s] : nil;
}

- (id)copyWithZone:(NSZone *)zone {
    SovRule *r = [SovRule new];
    r.ruleID = self.ruleID; r.kind = self.kind; r.value = self.value; r.label = self.label; r.detail = self.detail;
    r.userID = self.userID; r.terms = self.terms; r.expires = self.expires; r.created = self.created; r.quietOnly = self.quietOnly;
    r.timed = self.timed; r.starts = self.starts; r.ends = self.ends; r.days = self.days; r.every = self.every;
    return r;
}

- (NSString *)key { return [NSString stringWithFormat:@"%ld:%@", (long)self.kind, self.value]; }
- (BOOL)endedAt:(NSTimeInterval)now { return self.expires > 0 && self.expires <= now; }
- (BOOL)appliesAt:(NSTimeInterval)now quiet:(BOOL)quiet {
    return ![self endedAt:now] && (quiet || !self.quietOnly) && (!self.timed || sovRuleQuietAt((time_t)now, self.starts, self.ends, self.days));
}

// Heaviest first, then by name so the order never jumps about.
static NSArray<NSString *> *sovTermOrder(NSDictionary<NSString *, NSNumber *> *terms) {
    return [terms.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [terms[b] compare:terms[a]] ?: [a compare:b];
    }];
}
static NSString *sovTermName(NSString *term, NSNumber *weight) {
    return [term hasPrefix:@"sound:"] ? @"the sound" : weight.doubleValue >= 2 ? [@"#" stringByAppendingString:term] : term;
}

- (NSString *)termList:(NSUInteger)max {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *t in sovTermOrder(self.terms)) [names addObject:sovTermName(t, self.terms[t])];
    if (names.count <= max) return [names componentsJoinedByString:@", "];
    return [[[names subarrayWithRange:NSMakeRange(0, max)] componentsJoinedByString:@", "] stringByAppendingString:@" and more"];
}

- (NSDictionary *)json {
    NSMutableDictionary *d = [@{@"id": self.ruleID ?: @"", @"kind": kKindNames[self.kind], @"value": self.value ?: @"", @"label": self.label ?: @"",
                                @"added": @((long long)self.created), @"until": @((long long)self.expires)} mutableCopy];
    d[@"detail"] = self.detail;
    d[@"userID"] = self.userID;
    d[@"terms"] = self.terms;
    if (self.quietOnly) d[@"quietHoursOnly"] = @YES;
    if (self.timed) d[@"hours"] = @{@"from": @(self.starts), @"to": @(self.ends), @"days": @(self.days)};
    if (self.every > 1) d[@"atMostOneIn"] = @(self.every);
    return d;
}

static NSString *sovText(id v, NSUInteger max) {
    return [v isKindOfClass:[NSString class]] && [v length] && [v length] <= max ? v : nil;
}
static double sovNumber(id v) {
    double d = [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 0;
    return isfinite(d) && d > 0 && d < 1e11 ? d : 0;
}

// A whole number in that range, or -1.
static NSInteger sovWithin(id v, NSInteger lo, NSInteger hi) {
    double d = [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : -1;
    return d >= lo && d <= hi && d == floor(d) ? (NSInteger)d : -1;
}

+ (instancetype)ruleFromJSON:(id)json {
    if (![json isKindOfClass:[NSDictionary class]]) return nil;
    NSInteger kind = -1;
    for (NSInteger i = 0; i <= SovRuleTopic; i++) if ([kKindNames[i] isEqual:json[@"kind"]]) kind = i;
    NSString *value = sovText(json[@"value"], 200);
    if (kind < 0 || !value) return nil;
    SovRule *r = [self kind:kind value:kind == SovRuleTopic ? sovTopicKey(value) : kind <= SovRuleWord ? sovFold(value) : value label:sovText(json[@"label"], 200) ?: value];
    if (!r) return nil;
    r.ruleID = sovText(json[@"id"], 64) ?: r.ruleID;
    r.detail = sovText(json[@"detail"], 200);
    r.userID = sovText(json[@"userID"], 64);
    r.created = sovNumber(json[@"added"]) ?: r.created;
    r.expires = sovNumber(json[@"until"]);
    r.quietOnly = [json[@"quietHoursOnly"] isKindOfClass:[NSNumber class]] && [json[@"quietHoursOnly"] boolValue];
    // A limit or hours that cannot be read would turn "less" or "at night" into "never".
    if (json[@"hours"]) {
        NSDictionary *h = [json[@"hours"] isKindOfClass:[NSDictionary class]] ? json[@"hours"] : nil;
        r.timed = YES;
        r.starts = sovWithin(h[@"from"], 0, 1439); r.ends = sovWithin(h[@"to"], 0, 1439); r.days = sovWithin(h[@"days"], 0, 127);
        if (r.starts < 0 || r.ends < 0 || r.days < 0) return nil;
    }
    if (kind == SovRuleTopic && json[@"atMostOneIn"]) {
        r.every = sovWithin(json[@"atMostOneIn"], 2, 100);
        if (r.every < 0) return nil;
    }
    if (kind == SovRuleSimilar) {
        NSMutableDictionary *terms = [NSMutableDictionary dictionary];
        if ([json[@"terms"] isKindOfClass:[NSDictionary class]]) {
            [json[@"terms"] enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
                if (sovText(k, 100) && sovNumber(v) && sovNumber(v) <= 10 && terms.count < 60) terms[k] = v;
            }];
        }
        if (terms.count < 3) return nil;
        r.terms = terms;
    }
    return r;
}
@end

@implementation SovRulesImport
@end

#pragma mark - What a video offers to match on

// Read once per video and kept on the model, so the check when it reaches the
// screen costs next to nothing.
@interface SovTraits : NSObject {
@public
    NSString *handle, *name, *userID, *sound, *language, *caption;
    NSArray<NSString *> *tags, *words, *topics;
    double created;
    BOOL spoken;                       // a line of speech: word rules only
}
@property (atomic) uint64_t cleared;   // the state of the rules when this video was last let through
@end
@implementation SovTraits
+ (instancetype)of:(id)model fresh:(BOOL *)fresh {
    static char key;
    SovTraits *t = objc_getAssociatedObject(model, &key);
    if (t) return t;
    t = [SovTraits new];
    id author = sovValue(model, @"author");
    t->handle = sovFold(sovString(author, @"customID"));
    t->name = sovFold(sovString(author, @"nickname"));
    t->userID = sovString(author, @"userID");
    t->sound = sovString(sovValue(model, @"music"), @"musicID");
    t->language = sovLanguage(sovString(model, @"descriptionLanguage"));
    t->caption = sovFold(sovString(model, @"descriptionString"));
    id made = sovValue(model, @"createTime");
    t->created = [made isKindOfClass:[NSNumber class]] ? [made doubleValue] : 0;
    NSMutableArray *tags = [NSMutableArray array];
    t->words = sovWords(t->caption, tags);
    id extras = sovValue(model, @"textExtras");
    if ([extras isKindOfClass:[NSArray class]]) for (id x in (NSArray *)extras) {
        NSString *tag = sovTag(sovString(x, @"hashtagName"));
        if (tag) [tags addObject:tag];
    }
    t->tags = [NSOrderedSet orderedSetWithArray:tags].array;
    t->topics = sovTopicKeys(model);
    objc_setAssociatedObject(model, &key, t, OBJC_ASSOCIATION_RETAIN);
    if (fresh) *fresh = YES;
    return t;
}

// Hashtags count double, the sound one and a half, plain words once. Dull words
// and hashtags everyone uses do not count at all.
- (NSDictionary<NSString *, NSNumber *> *)terms {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *tag in tags) if (!sovCommonTag(tag)) d[tag] = @2;
    for (NSString *w in words) {
        if (w.length < 3 || w.length > 30 || sovDullWord(w) || sovCommonTag(w) || sovAllDigits(w) || sovUnspaced([w characterAtIndex:0])) continue;
        if (!d[w]) d[w] = @1;
    }
    if (sound) d[[@"sound:" stringByAppendingString:sound]] = @1.5;
    return d;
}
@end

#pragma mark - The index

// Everything the matcher needs, built once per change and never modified, so any
// number of network threads can read it while the user edits. Each lookup is by
// hash: the cost follows the length of the caption, not the number of rules.
typedef struct { uint32_t rule; float weight; } SovPosting;

@interface SovRuleIndex : NSObject {
@public
    NSUInteger count, generation;
    NSMutableDictionary<NSString *, NSMutableArray<SovRule *> *> *exact;   // "@handle", "id:1", "#tag", "sound:1", "topic:comedy", "word"
    NSMutableDictionary<NSString *, NSMutableArray<NSArray *> *> *phrases; // first word -> @[rule, words]
    NSMutableDictionary<NSNumber *, NSMutableArray<SovRule *> *> *inside;  // first character -> rules looked up inside the text
    uint8_t insideFirst[8192];
    NSArray<SovRule *> *similar, *less;                                    // less: topics that are limited, not muted
    NSMutableDictionary<NSString *, NSMutableData *> *postings;            // term -> SovPosting[]
    float *norms;
}
@end
@implementation SovRuleIndex
- (void)dealloc { free(norms); }

static void sovPut(NSMutableDictionary *d, id key, id value) {
    NSMutableArray *a = d[key];
    if (a) [a addObject:value]; else d[key] = [NSMutableArray arrayWithObject:value];
}

- (instancetype)initWithRules:(NSArray<SovRule *> *)rules now:(NSTimeInterval)now {
    self = [super init];
    static atomic_uint_fast64_t made;
    generation = (NSUInteger)atomic_fetch_add(&made, 1) + 1;
    exact = [NSMutableDictionary dictionary]; phrases = [NSMutableDictionary dictionary];
    inside = [NSMutableDictionary dictionary]; postings = [NSMutableDictionary dictionary];
    NSMutableArray *like = [NSMutableArray array], *limited = [NSMutableArray array];
    for (SovRule *r in rules) {
        if ([r endedAt:now]) continue;
        count++;
        switch (r.kind) {
            case SovRuleCreator:
                // A name with a space cannot be a handle; the older creator list allows those.
                sovPut(exact, [([r.value containsString:@" "] ? @"name:" : @"@") stringByAppendingString:r.value], r);
                if (r.userID) sovPut(exact, [@"id:" stringByAppendingString:r.userID], r);
                break;
            case SovRuleHashtag: sovPut(exact, [@"#" stringByAppendingString:r.value], r); break;
            case SovRuleSound:   sovPut(exact, [@"sound:" stringByAppendingString:r.value], r); break;
            case SovRuleSimilar: [like addObject:r]; break;
            case SovRuleTopic:
                if (r.every > 1) [limited addObject:r]; else sovPut(exact, [@"topic:" stringByAppendingString:r.value], r);
                break;
            case SovRuleWord: {
                NSArray *words = sovWords(r.value, nil);
                BOOL unspaced = !words.count;
                for (NSUInteger i = 0; i < r.value.length && !unspaced; i++) unspaced = sovUnspaced([r.value characterAtIndex:i]);
                if (unspaced) {
                    unichar c = [r.value characterAtIndex:0];
                    sovPut(inside, @(c), r);
                    insideFirst[c >> 3] |= 1 << (c & 7);
                } else if (words.count > 1) {
                    sovPut(phrases, words[0], @[r, words]);
                } else {
                    NSString *w = words[0];
                    sovPut(exact, w, r);
                    // The simple plural of a word is the same word.
                    if (w.length >= 4 && ![w hasSuffix:@"s"]) sovPut(exact, [w stringByAppendingString:@"s"], r);
                    if (w.length >= 5 && [w hasSuffix:@"s"] && ![w hasSuffix:@"ss"]) sovPut(exact, [w substringToIndex:w.length - 1], r);
                }
            }
        }
    }
    similar = like;
    less = limited;
    norms = calloc(MAX(like.count, 1), sizeof(float));
    [like enumerateObjectsUsingBlock:^(SovRule *r, NSUInteger i, BOOL *stop) {
        __block float sum = 0;
        [r.terms enumerateKeysAndObjectsUsingBlock:^(NSString *term, NSNumber *weight, BOOL *s) {
            SovPosting p = {(uint32_t)i, weight.floatValue};
            sum += p.weight * p.weight;
            NSMutableData *list = self->postings[term];
            if (!list) self->postings[term] = list = [NSMutableData data];
            [list appendBytes:&p length:sizeof p];
        }];
        self->norms[i] = sqrtf(sum);
    }];
    return self;
}

// First rule in the list that is in force now.
static SovRule *sovLive(NSArray<SovRule *> *rules, NSTimeInterval now, BOOL quiet) {
    for (SovRule *r in rules) if ([r appliesAt:now quiet:quiet]) return r;
    return nil;
}

- (SovRule *)matchCreator:(SovTraits *)t now:(NSTimeInterval)now quiet:(BOOL)quiet {
    SovRule *r = t->userID ? sovLive(exact[[@"id:" stringByAppendingString:t->userID]], now, quiet) : nil;
    if (r) return r;
    if (t->handle) for (SovRule *c in exact[[@"@" stringByAppendingString:t->handle]]) {
        // Someone else can take a handle after it is given up.
        if (c.userID && t->userID && ![c.userID isEqualToString:t->userID]) continue;
        if (sovLive(@[c], now, quiet)) return c;
    }
    return t->name ? sovLive(exact[[@"name:" stringByAppendingString:t->name]], now, quiet) : nil;
}

- (SovRule *)matchRest:(SovTraits *)t now:(NSTimeInterval)now quiet:(BOOL)quiet loose:(BOOL)loose shared:(NSArray **)shared {
    SovRule *r;
    for (NSString *topic in t->topics) if ((r = sovLive(exact[[@"topic:" stringByAppendingString:topic]], now, quiet))) return r;
    for (NSString *tag in t->tags) if ((r = sovLive(exact[[@"#" stringByAppendingString:tag]], now, quiet))) return r;
    if (t->sound && (r = sovLive(exact[[@"sound:" stringByAppendingString:t->sound]], now, quiet))) return r;
    NSUInteger n = t->words.count;
    for (NSUInteger i = 0; i < n; i++) {
        NSString *w = t->words[i];
        if ((r = sovLive(exact[w], now, quiet))) return r;
        for (NSArray *p in phrases[w]) {
            NSArray *want = p[1];
            if (i + want.count > n || !sovLive(@[p[0]], now, quiet)) continue;
            NSUInteger k = 1;
            while (k < want.count && [want[k] isEqualToString:t->words[i + k]]) k++;
            if (k == want.count) return p[0];
        }
    }
    if (inside.count) for (NSUInteger i = 0, len = MIN(t->caption.length, 4000); i < len; i++) {
        unichar c = [t->caption characterAtIndex:i];
        if (!(insideFirst[c >> 3] >> (c & 7) & 1)) continue;
        for (SovRule *x in inside[@(c)]) {
            if (i + x.value.length <= t->caption.length && [t->caption compare:x.value options:NSLiteralSearch range:NSMakeRange(i, x.value.length)] == NSOrderedSame
                && sovLive(@[x], now, quiet)) return x;
        }
    }
    return similar.count && !t->spoken ? [self matchSimilar:t now:now quiet:quiet loose:loose shared:shared] : nil;
}

// Cosine between the two sets of terms. A close match needs half; quiet hours can
// lower that to a third. It also needs two things in common including a hashtag
// or the sound, or three plain words, so a shared turn of phrase is never enough.
- (SovRule *)matchSimilar:(SovTraits *)t now:(NSTimeInterval)now quiet:(BOOL)quiet loose:(BOOL)loose shared:(NSArray **)shared {
    NSDictionary<NSString *, NSNumber *> *terms = [t terms];
    if (terms.count < 2) return nil;
    NSUInteger n = similar.count;
    float *dot = calloc(n, sizeof(float));
    uint8_t *words = calloc(n, 1), *strong = calloc(n, 1);
    __block float sum = 0;
    [terms enumerateKeysAndObjectsUsingBlock:^(NSString *term, NSNumber *weight, BOOL *stop) {
        float w = weight.floatValue;
        sum += w * w;
        NSData *list = self->postings[term];
        const SovPosting *p = list.bytes;
        for (NSUInteger i = 0; i < list.length / sizeof(SovPosting); i++) {
            dot[p[i].rule] += w * p[i].weight;
            uint8_t *hits = w > 1 && p[i].weight > 1 ? strong : words;
            if (hits[p[i].rule] < 255) hits[p[i].rule]++;
        }
    }];
    float mine = sqrtf(sum), best = loose ? 0.34f : 0.5f;
    SovRule *found = nil;
    for (NSUInteger i = 0; i < n; i++) {
        if (words[i] + strong[i] < (strong[i] ? 2 : 3)) continue;
        float score = dot[i] / (mine * norms[i]);
        if (score >= best && sovLive(@[similar[i]], now, quiet)) { best = score; found = similar[i]; }
    }
    free(dot); free(words); free(strong);
    if (found && shared) {
        NSMutableArray *both = [NSMutableArray array];
        for (NSString *term in sovTermOrder(terms)) if (found.terms[term] && both.count < 3) [both addObject:sovTermName(term, terms[term])];
        *shared = both;
    }
    return found;
}
@end

#pragma mark - The store

static const NSUInteger kRecent = 100;

@interface SovereignRules () {
    os_unfair_lock _swap, _tally;
    SovRuleIndex *_index;                                  // under _swap: read on any thread, replaced on main
    uint8_t _recent[100];                                  // 1 = let through, 2 = blocked
    NSUInteger _recentNext;
    __weak id _onScreen;                                   // main thread, like the next one
    SovereignReason *_tooSoon;                             // why it came too soon for "less" of a topic, or nil
}
@property (nonatomic, strong) SovRuleIndex *index;
@property (nonatomic, strong) SovSpacing *spacing;
@property (nonatomic, strong) dispatch_queue_t queue;      // files
@property (nonatomic, copy) NSArray<SovRule *> *all;       // main, except while loading
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *hidden;   // source -> @[count, last]
@property (nonatomic) NSInteger hiddenTotal;
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *counted;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *undos;
@property (nonatomic) BOOL started, dirty;
@end

@implementation SovereignRules

+ (instancetype)shared {
    static SovereignRules *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SovereignRules new]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    _swap = _tally = OS_UNFAIR_LOCK_INIT;
    _queue = dispatch_queue_create("tweak.sovereign.rules", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    _all = @[];
    _spacing = [SovSpacing new];
    _hidden = [NSMutableDictionary dictionary];
    _counted = [NSMutableOrderedSet orderedSet];
    _undos = [NSMutableArray array];
    return self;
}

+ (void)install {
    [self registerDefaults];
    [[self shared] start];
    [SovereignHub addAction:@"Less like this" symbol:@"hand.thumbsdown" order:20 visible:^BOOL { return [SovereignManager on:@"sov_rules"]; }
                    handler:^(id model, UIViewController *from) { [SovereignRulesUI showLessLikeThis:model from:from]; }];
    [SovereignRegistry addSection:@"Rules" rows:@[
        @{@"key": @"sov_rules", @"title": @"Use my rules", @"detail": @"Hides videos in For You that match your rules."},
        @{@"title": @"Rules", @"detail": @"Mute topics, creators, sounds, hashtags and words. You can also filter by age and language, or set quiet hours.",
          @"action": ^(UIViewController *from) { [SovereignRulesUI showRulesFrom:from]; }},
    ]];
}

+ (void)registerDefaults {
    [ud() registerDefaults:@{
        @"sov_rules": @YES, @"sov_rulesPausedUntil": @0, @"sov_rulesSpan": @(SovRuleWeek),
        @"sov_rulesKeepFollowed": @YES, @"sov_rulesMinAge": @0, @"sov_rulesMaxAge": @0, @"sov_rulesLanguages": @[],
        @"sov_rulesQuiet": @NO, @"sov_rulesQuietStart": @(22 * 60), @"sov_rulesQuietEnd": @(7 * 60),
        @"sov_rulesQuietDays": @127, @"sov_rulesQuietLoose": @YES,
    }];
}

- (void)start {
    if (self.started) return;
    self.started = YES;
    dispatch_async(self.queue, ^{ [self load]; });
    [SovereignFeedFilter addRule:^(id model) { return [[SovereignRules shared] hitForModel:model]; }];
    [SovereignFeedFilter addPageRule:^(NSArray *page, NSString *where) { return [[SovereignRules shared] tooManyIn:page where:where]; }];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:self selector:@selector(blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:self selector:@selector(flush) name:UIApplicationDidEnterBackgroundNotification object:nil];
}

#pragma mark Matching

- (SovRuleIndex *)index {
    os_unfair_lock_lock(&_swap);
    SovRuleIndex *ix = _index;
    os_unfair_lock_unlock(&_swap);
    return ix;
}
- (void)setIndex:(SovRuleIndex *)index {
    // Kept until the lock is released: freeing a big one takes a while.
    __attribute__((objc_precise_lifetime, unused)) SovRuleIndex *old = _index;
    os_unfair_lock_lock(&_swap);
    _index = index;
    os_unfair_lock_unlock(&_swap);
}

+ (BOOL)isFollowed:(id)author {
    // -[AWEUserModel following] in 48.3.0 is exactly this test. The other values
    // are -1 unknown, 0 not following, 4 follow requested.
    NSInteger s = sovInteger(author, @"followStatus");
    return s == 1 || s == 2;
}

static BOOL sovQuietNow(NSTimeInterval now) {
    NSUserDefaults *d = ud();
    return [d boolForKey:@"sov_rulesQuiet"] && sovRuleQuietAt((time_t)now, [d integerForKey:@"sov_rulesQuietStart"],
                                                              [d integerForKey:@"sov_rulesQuietEnd"], [d integerForKey:@"sov_rulesQuietDays"]);
}

#pragma mark Less of a topic
// Whether a video is one too many depends on the ones before it, so it is asked about a
// page and not about a video, and only once the other rules have taken theirs.

- (NSArray<SovRule *> *)limits {   // in force now; none while rules are paused
    NSTimeInterval now = sovNow();
    SovRuleIndex *ix = self.index;
    NSArray<SovRule *> *all = ix ? ix->less : nil;
    if (!all.count || [ud() doubleForKey:@"sov_rulesPausedUntil"] > now) return @[];
    BOOL quiet = sovQuietNow(now);
    NSMutableArray *on = [NSMutableArray array];
    for (SovRule *r in all) if ([r appliesAt:now quiet:quiet]) [on addObject:r];
    return on;
}

- (BOOL (^)(id))spare {
    if (![ud() boolForKey:@"sov_rulesKeepFollowed"]) return nil;
    return ^BOOL(id model) { return [SovereignRules isFollowed:sovValue(model, @"author")]; };
}

- (SovereignReason *)limitReason:(SovRule *)r {
    NSString *limit = sovTopicLimit(r);
    return [SovereignReason text:[NSString stringWithFormat:@"Less %@: %@%@", r.label, [[limit substringToIndex:1].lowercaseString stringByAppendingString:[limit substringFromIndex:1]],
                                  r.timed ? [@", " stringByAppendingString:sovRuleHours(r)] : @""] source:r.ruleID];
}

- (NSDictionary<NSNumber *, SovereignReason *> *)tooManyIn:(NSArray *)page where:(NSString *)where {
    if (![ud() boolForKey:@"sov_rules"]) return nil;
    NSDictionary<NSNumber *, SovRule *> *out = [self.spacing pick:page fresh:[where hasSuffix:@"refresh"] rules:[self limits] spare:[self spare]];
    if (!out.count) return nil;
    NSMutableDictionary *why = [NSMutableDictionary dictionary];
    for (NSNumber *i in out) why[i] = [self limitReason:out[i]];
    // They were counted as let through a moment ago.
    os_unfair_lock_lock(&_tally);
    NSUInteger left = out.count;
    for (NSUInteger i = 0; i < kRecent && left; i++) if (_recent[i] == 1) { _recent[i] = 2; left--; }
    os_unfair_lock_unlock(&_tally);
    return why;
}

// Posted just before the core asks whether to skip this video.
- (void)shown:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    _onScreen = model;
    _tooSoon = nil;
    if (![n.userInfo[@"forYou"] boolValue] || ![ud() boolForKey:@"sov_rules"]) return;
    SovRule *r = [self.spacing shown:model rules:[self limits] spare:[self spare]];
    if (r) _tooSoon = [self limitReason:r];
}

- (SovereignReason *)hitForModel:(id)model {
    NSUserDefaults *d = ud();
    if (!model || ![d boolForKey:@"sov_rules"]) return nil;
    NSTimeInterval now = sovNow();
    if ([d doubleForKey:@"sov_rulesPausedUntil"] > now) return nil;
    SovRuleIndex *ix = self.index;
    double youngest = [d doubleForKey:@"sov_rulesMinAge"], oldest = [d doubleForKey:@"sov_rulesMaxAge"];
    NSArray *languages = [d arrayForKey:@"sov_rulesLanguages"];
    if (!(ix ? ix->count : 0) && youngest <= 0 && oldest <= 0 && !languages.count) return nil;

    BOOL quiet = sovQuietNow(now);
    BOOL loose = quiet && [d boolForKey:@"sov_rulesQuietLoose"], keepFollowed = [d boolForKey:@"sov_rulesKeepFollowed"];

    // A video is checked in the list and again, on the main thread, when it reaches
    // the screen. If nothing changed in between, the second check is free.
    uint64_t state = 14695981039346656037ULL;
    uint64_t parts[] = {ix ? ix->generation : 0, (uint64_t)(now / 60), (uint64_t)youngest, (uint64_t)oldest, quiet | loose << 1 | keepFollowed << 2};
    for (size_t i = 0; i < sizeof parts / sizeof *parts; i++) state = (state ^ parts[i]) * 1099511628211ULL;
    for (NSString *code in languages) state = (state ^ code.hash) * 1099511628211ULL;
    BOOL fresh = NO;
    SovTraits *t = [SovTraits of:model fresh:&fresh];
    SovereignReason *soon = NSThread.isMainThread && model == _onScreen ? _tooSoon : nil;
    if (t.cleared == state) return soon;
    SovereignReason *hit = [self judge:t model:model index:ix now:now youngest:youngest oldest:oldest languages:languages
                            quiet:quiet loose:loose keepFollowed:keepFollowed];
    if (!hit) t.cleared = state;
    if (fresh) {
        os_unfair_lock_lock(&_tally);
        _recent[_recentNext++ % kRecent] = hit ? 2 : 1;
        os_unfair_lock_unlock(&_tally);
    }
    return hit ?: soon;
}

- (SovereignReason *)judge:(SovTraits *)t model:(id)model index:(SovRuleIndex *)ix now:(NSTimeInterval)now youngest:(double)youngest oldest:(double)oldest
            languages:(NSArray *)languages quiet:(BOOL)quiet loose:(BOOL)loose keepFollowed:(BOOL)keepFollowed {
    NSArray *shared = nil;
    // Muting a person is about that person, so it holds even if you follow them.
    SovRule *r = [ix matchCreator:t now:now quiet:quiet];
    NSString *source = r.ruleID, *reason = nil;
    if (!r) r = [ix matchRest:t now:now quiet:quiet loose:loose shared:&shared];
    if (r) {
        NSString *what = r.kind == SovRuleSound ? [NSString stringWithFormat:@"the sound \"%@\"", r.label]
                       : r.kind == SovRuleTopic ? [@"the topic " stringByAppendingString:r.label]
                       : r.kind == SovRuleWord ? [NSString stringWithFormat:@"\"%@\"", r.label] : r.label;
        reason = r.kind == SovRuleSimilar
            ? [@"Like a video you muted: " stringByAppendingString:[shared componentsJoinedByString:@", "]]
            : [NSString stringWithFormat:r.quietOnly ? @"Quiet hours: you muted %@" : @"You muted %@", what];
        NSString *until = r.timed ? [r.starts == r.ends ? @"" : @"from " stringByAppendingString:sovRuleHours(r)]
                        : r.quietOnly || r.kind == SovRuleSimilar ? nil : sovRuleUntil(r.expires, now);
        if (until) reason = [NSString stringWithFormat:@"%@ %@", reason, until];
        source = r.ruleID;
    } else {
        double age = t->created > 0 ? now - t->created : -1;
        if (oldest > 0 && age > oldest) {
            source = @"old"; reason = [NSString stringWithFormat:@"Posted over %@ ago", sovAgeName(oldest)];
        } else if (youngest > 0 && t->created > 0 && age < youngest) {
            source = @"new"; reason = [NSString stringWithFormat:@"Posted less than %@ ago", sovAgeName(youngest)];
        } else if (languages.count && t->language && ![languages containsObject:t->language]) {
            source = @"language"; reason = [@"The caption is in " stringByAppendingString:sovLanguageName(t->language)];
        }
    }
    if (!reason) return nil;
    if (keepFollowed && !(r && r.kind == SovRuleCreator) && [SovereignRules isFollowed:sovValue(model, @"author")]) return nil;
    return [SovereignReason text:reason source:source];
}

- (SovRule *)ruleForSpoken:(NSArray<NSString *> *)lines line:(NSUInteger *)line model:(id)model {
    NSUserDefaults *d = ud();
    NSTimeInterval now = sovNow();
    SovRuleIndex *ix = self.index;
    if (!ix || !ix->count || ![d boolForKey:@"sov_rules"] || [d doubleForKey:@"sov_rulesPausedUntil"] > now) return nil;
    if ([d boolForKey:@"sov_rulesKeepFollowed"] && [SovereignRules isFollowed:sovValue(model, @"author")]) return nil;
    BOOL quiet = [d boolForKey:@"sov_rulesQuiet"] && sovRuleQuietAt((time_t)now, [d integerForKey:@"sov_rulesQuietStart"],
                                                                   [d integerForKey:@"sov_rulesQuietEnd"], [d integerForKey:@"sov_rulesQuietDays"]);
    SovTraits *(^heard)(NSString *, NSArray *) = ^(NSString *folded, NSArray *words) {
        SovTraits *t = [SovTraits new];
        t->spoken = YES;
        t->caption = folded;
        t->words = words;
        return t;
    };
    SovRule *(^match)(SovTraits *) = ^(SovTraits *t) { return [ix matchRest:t now:now quiet:quiet loose:NO shared:NULL]; };
    BOOL phrases = ix->phrases.count || ix->inside.count;
    SovTraits *before = nil;
    for (NSUInteger i = 0; i < lines.count; i++) { @autoreleasepool {
        NSString *folded = sovFold(lines[i]);
        SovTraits *t = heard(folded, sovWords(folded, nil));
        SovRule *r = match(t);
        // A phrase can begin in one line and end in the next.
        BOOL over = !r && before && phrases;
        if (over) r = match(heard([NSString stringWithFormat:@"%@ %@", before->caption, folded], [before->words arrayByAddingObjectsFromArray:t->words]));
        if (r) { if (line) *line = over ? i - 1 : i; return r; }
        before = t;
    } }
    return nil;
}

- (void)recentlyJudged:(NSInteger *)judged blocked:(NSInteger *)blocked {
    NSInteger j = 0, h = 0;
    os_unfair_lock_lock(&_tally);
    for (NSUInteger i = 0; i < kRecent; i++) { j += _recent[i] != 0; h += _recent[i] == 2; }
    os_unfair_lock_unlock(&_tally);
    *judged = j; *blocked = h;
}

- (void)blocked:(NSNotification *)n {
    NSString *source = n.userInfo[@"source"];
    // Listen drops from the list too, after the limits have counted.
    if ([n.userInfo[@"where"] isEqual:@"on screen"] || [source isEqual:@"feed.listen"]) [self.spacing gone:n.userInfo[@"model"]];
    [self loaded];
    BOOL ours = [@[@"old", @"new", @"language"] containsObject:source ?: @""];
    for (SovRule *r in self.all) ours = ours || [r.ruleID isEqual:source];
    if (!ours) return;   // something else blocked it
    // The same video can be blocked in the list and again on screen. Count it once.
    NSString *video = sovString(n.userInfo[@"model"], @"itemID");
    if (video) {
        if ([self.counted containsObject:video]) return;
        [self.counted addObject:video];
        if (self.counted.count > 2000) [self.counted removeObjectsInRange:NSMakeRange(0, 500)];
    }
    self.hidden[source] = @[@([self blockedBy:source] + 1), @((long long)sovNow())];
    self.hiddenTotal++;
    if (self.dirty) return;
    self.dirty = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (self.dirty) [self save]; });
}

#pragma mark Files

- (NSString *)path {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Sovereign"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"rules.json"];
}

- (void)load {   // queue
    NSString *path = [self path];
    NSData *data = [NSData dataWithContentsOfFile:path];
    NSDictionary *file = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (data && (![file isKindOfClass:[NSDictionary class]] || ![file[@"rules"] isKindOfClass:[NSArray class]])) {
        [SovereignInspector log:@"rules.json could not be read; kept as rules.json.bad"];
        NSString *bad = [path stringByAppendingString:@".bad"];
        [NSFileManager.defaultManager removeItemAtPath:bad error:nil];
        [NSFileManager.defaultManager moveItemAtPath:path toPath:bad error:nil];
        file = nil;
    }
    NSTimeInterval now = sovNow();
    NSMutableArray *rules = [NSMutableArray array];
    for (id j in file[@"rules"]) {
        SovRule *r = [SovRule ruleFromJSON:j];
        // Ended rules stay a month, so they can be renewed.
        if (r && !(r.expires > 0 && r.expires < now - 30 * 86400)) [rules addObject:r];
    }
    if ([file[@"hidden"] isKindOfClass:[NSDictionary class]]) {
        [file[@"hidden"] enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
            if ([v isKindOfClass:[NSArray class]] && [v count] == 2 && [v[0] isKindOfClass:[NSNumber class]] && [v[1] isKindOfClass:[NSNumber class]]) self.hidden[k] = v;
        }];
    }
    self.hiddenTotal = (NSInteger)sovNumber(file[@"hiddenInAll"]);
    self.all = rules;
    self.index = [[SovRuleIndex alloc] initWithRules:rules now:now];
}

// Everything on the main thread goes through here first, so it never sees a half
// loaded store. After launch this is a no-op.
- (void)loaded {
    if (!self.index) dispatch_sync(self.queue, ^{});
}

- (void)save {
    self.dirty = NO;
    NSMutableArray *rules = [NSMutableArray array];
    NSMutableDictionary *hidden = [NSMutableDictionary dictionary];
    for (NSString *f in @[@"old", @"new", @"language"]) hidden[f] = self.hidden[f];
    for (SovRule *r in self.all) hidden[r.ruleID] = self.hidden[r.ruleID];
    NSArray *all = self.all;
    NSInteger total = self.hiddenTotal;
    dispatch_async(self.queue, ^{
        for (SovRule *r in all) [rules addObject:[r json]];
        NSData *data = [NSJSONSerialization dataWithJSONObject:@{@"format": @"sovereign-rules", @"version": @1, @"rules": rules, @"hidden": hidden, @"hiddenInAll": @(total)} options:0 error:nil];
        NSError *e = nil;
        if (![data writeToFile:[self path] options:NSDataWritingAtomic error:&e]) [SovereignInspector log:[NSString stringWithFormat:@"rules not saved: %@", e.localizedDescription]];
    });
}

- (void)flush {
    if (self.dirty) [self save];
    dispatch_sync(self.queue, ^{});
}

#pragma mark Changing rules

- (NSArray<SovRule *> *)rules { [self loaded]; return self.all; }

- (SovRule *)ruleLike:(SovRule *)rule {
    for (SovRule *r in self.rules) if (r.kind == rule.kind && [r.value isEqualToString:rule.value]) return r;
    return nil;
}

- (void)setRules:(NSArray<SovRule *> *)rules saying:(NSString *)what {
    [self loaded];
    if (what) {
        NSMutableSet *gone = [NSMutableSet setWithArray:self.all], *came = [NSMutableSet setWithArray:rules];
        [gone minusSet:came];
        [came minusSet:[NSSet setWithArray:self.all]];
        [self.undos addObject:@{@"title": what, @"gone": gone.allObjects, @"came": [came.allObjects valueForKey:@"ruleID"]}];
        if (self.undos.count > 20) [self.undos removeObjectAtIndex:0];
    }
    self.all = rules;
    self.index = [[SovRuleIndex alloc] initWithRules:rules now:sovNow()];
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:SovRulesChangedNotification object:nil];
}

- (void)add:(NSArray<SovRule *> *)rules saying:(NSString *)what {
    if (!rules.count) return;
    NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSet];
    NSMutableArray *next = [NSMutableArray array];
    for (SovRule *r in [rules arrayByAddingObjectsFromArray:self.rules]) {
        if ([keys containsObject:r.key]) continue;
        [keys addObject:r.key];
        [next addObject:r];
    }
    [self setRules:next saying:what];
}

- (void)remove:(NSArray<SovRule *> *)rules saying:(NSString *)what {
    NSMutableArray *next = [self.rules mutableCopy];
    [next removeObjectsInArray:rules];
    if (next.count != self.all.count) [self setRules:next saying:what];
}

- (void)replace:(SovRule *)rule with:(SovRule *)edited {
    NSUInteger i = [self.rules indexOfObject:rule];
    if (i == NSNotFound) return;
    NSMutableArray *next = [self.all mutableCopy];
    next[i] = edited;
    [self setRules:next saying:nil];
}

- (NSString *)undoTitle { return self.undos.lastObject[@"title"]; }

- (void)undo {
    NSDictionary *last = self.undos.lastObject;
    if (!last) return;
    [self.undos removeLastObject];
    if (last[@"lists"]) [SovereignRules setOldLists:last[@"lists"]];
    // Taken back piece by piece, so anything edited since is kept.
    NSMutableArray *next = [last[@"gone"] mutableCopy];
    NSSet *keys = [NSSet setWithArray:[next valueForKey:@"key"]];
    for (SovRule *r in self.rules) if (![last[@"came"] containsObject:r.ruleID] && ![keys containsObject:r.key]) [next addObject:r];
    [self setRules:next saying:nil];
}

- (NSInteger)blockedBy:(NSString *)source { [self loaded]; return [self.hidden[source].firstObject integerValue]; }
- (NSTimeInterval)lastBlockedBy:(NSString *)source { [self loaded]; return [self.hidden[source].lastObject doubleValue]; }
- (NSInteger)blockedInAll { [self loaded]; return self.hiddenTotal; }

#pragma mark What a video offers

+ (NSArray<SovRule *> *)suggestionsForModel:(id)model {
    if (!model) return @[];
    NSMutableArray *out = [NSMutableArray array];
    SovTraits *t = [SovTraits of:model fresh:NULL];
    id author = sovValue(model, @"author"), music = sovValue(model, @"music");
    NSString *handle = sovString(author, @"customID");
    if (handle) {
        SovRule *r = [SovRule kind:SovRuleCreator value:t->handle label:[@"@" stringByAppendingString:handle]];
        r.userID = t->userID;
        r.detail = sovString(author, @"nickname");
        [out addObject:r];
    }
    if (t->sound) {
        SovRule *r = [SovRule kind:SovRuleSound value:t->sound label:sovClip(sovString(music, @"musicName") ?: @"This sound", 80)];
        r.detail = sovString(music, @"authorName");
        [out addObject:r];
    }
    NSDictionary *terms = [t terms];
    NSString *video = sovString(model, @"itemID");
    if (terms.count >= 3 && video) {
        NSString *caption = [[sovString(model, @"descriptionString") componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        SovRule *r = [SovRule kind:SovRuleSimilar value:video label:caption ? sovClip(caption, 60) : @"A video with no caption"];
        r.detail = handle ? [@"@" stringByAppendingString:handle] : nil;
        NSMutableDictionary *top = [NSMutableDictionary dictionary];
        for (NSString *term in sovTermOrder(terms)) if (top.count < 40) top[term] = terms[term];
        r.terms = top;
        [out addObject:r];
    }
    for (NSString *name in [SovereignReceipts topicsForModel:model]) {
        SovRule *r = [SovRule topic:name];
        if (r) [out addObject:r];
    }
    for (NSString *tag in t->tags) {
        if (!sovCommonTag(tag)) [out addObject:[SovRule kind:SovRuleHashtag value:tag label:[@"#" stringByAppendingString:tag]]];
    }
    for (NSString *word in [self captionWords:sovString(model, @"descriptionString")]) {
        SovRule *r = [SovRule ruleFromText:word];
        if (r) [out addObject:r];
    }
    return out;
}

+ (NSArray<NSString *> *)commonHashtagsForModel:(id)model {
    NSMutableArray *out = [NSMutableArray array];
    if (model) for (NSString *tag in [SovTraits of:model fresh:NULL]->tags) if (sovCommonTag(tag)) [out addObject:[@"#" stringByAppendingString:tag]];
    return out;
}

// Words worth muting, spelled as written. The system splitter is used here because
// it also knows Chinese, Japanese and Thai; it is too slow for the feed.
+ (NSArray<NSString *> *)captionWords:(NSString *)caption {
    if (!caption) return @[];
    static NSRegularExpression *marks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ marks = [NSRegularExpression regularExpressionWithPattern:@"[#\uFF03@][\\w.]+|https?://\\S+" options:0 error:nil]; });
    NSString *text = [marks stringByReplacingMatchesInString:caption options:0 range:NSMakeRange(0, caption.length) withTemplate:@" "];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByWords usingBlock:^(NSString *w, NSRange r, NSRange e, BOOL *stop) {
        NSString *f = [[sovFold(w) stringByReplacingOccurrencesOfString:@"'" withString:@""] stringByReplacingOccurrencesOfString:@"\u2019" withString:@""];
        if (f.length < (f.length && sovUnspaced([f characterAtIndex:0]) ? 2 : 3) || f.length > 30 || sovDullWord(f) || sovAllDigits(f) || [seen containsObject:f]) return;
        [seen addObject:f];
        [out addObject:w.localizedLowercaseString];
        *stop = out.count >= 14;
    }];
    return out;
}

#pragma mark Files to share

- (NSData *)exportData {
    NSUserDefaults *d = ud();
    NSMutableArray *rules = [NSMutableArray array];
    for (SovRule *r in self.rules) if (![r endedAt:sovNow()]) [rules addObject:[r json]];
    NSDictionary *file = @{@"format": @"sovereign-rules", @"version": @1, @"rules": rules, @"filters": @{
        @"keepFollowed": @([d boolForKey:@"sov_rulesKeepFollowed"]), @"minAge": @([d doubleForKey:@"sov_rulesMinAge"]),
        @"maxAge": @([d doubleForKey:@"sov_rulesMaxAge"]), @"languages": [d arrayForKey:@"sov_rulesLanguages"] ?: @[],
        @"quiet": @([d boolForKey:@"sov_rulesQuiet"]), @"quietStart": @([d integerForKey:@"sov_rulesQuietStart"]),
        @"quietEnd": @([d integerForKey:@"sov_rulesQuietEnd"]), @"quietDays": @([d integerForKey:@"sov_rulesQuietDays"]),
        @"quietLoose": @([d boolForKey:@"sov_rulesQuietLoose"])}};
    return [NSJSONSerialization dataWithJSONObject:file options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
}

- (SovRulesImport *)readImport:(NSData *)data error:(NSString **)problem {
    NSDictionary *file = data.length && data.length < 8 << 20 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![file isKindOfClass:[NSDictionary class]] || ![file[@"format"] isEqual:@"sovereign-rules"] || ![file[@"rules"] isKindOfClass:[NSArray class]]) {
        if (problem) *problem = @"That\u2019s not a Sovereign rules file.";
        return nil;
    }
    SovRulesImport *im = [SovRulesImport new];
    NSMutableArray *fresh = [NSMutableArray array];
    NSMutableSet *have = [NSMutableSet set];
    for (SovRule *r in self.rules) if (![r endedAt:sovNow()]) [have addObject:r.key];
    for (id j in file[@"rules"]) {
        SovRule *r = [SovRule ruleFromJSON:j];
        if (!r || [r endedAt:sovNow()] || fresh.count >= 5000) { im.unreadable++; continue; }
        if ([have containsObject:r.key]) { im.known++; continue; }
        [have addObject:r.key];
        r.ruleID = NSUUID.UUID.UUIDString;
        [fresh addObject:r];
    }
    im.fresh = fresh;
    im.filters = [file[@"filters"] isKindOfClass:[NSDictionary class]] ? file[@"filters"] : nil;
    return im;
}

+ (void)applyFilters:(NSDictionary *)f {
    NSUserDefaults *d = ud();
    NSNumber *(^number)(NSString *, double, double) = ^NSNumber *(NSString *k, double lo, double hi) {
        id v = f[k];
        return [v isKindOfClass:[NSNumber class]] && [v doubleValue] >= lo && [v doubleValue] <= hi ? v : nil;
    };
    for (NSArray *row in @[@[@"keepFollowed", @"sov_rulesKeepFollowed", @1], @[@"minAge", @"sov_rulesMinAge", @(30 * 86400)],
                           @[@"maxAge", @"sov_rulesMaxAge", @(20 * 365 * 86400.0)], @[@"quiet", @"sov_rulesQuiet", @1],
                           @[@"quietStart", @"sov_rulesQuietStart", @1439], @[@"quietEnd", @"sov_rulesQuietEnd", @1439],
                           @[@"quietDays", @"sov_rulesQuietDays", @127], @[@"quietLoose", @"sov_rulesQuietLoose", @1]]) {
        NSNumber *v = number(row[0], 0, [row[2] doubleValue]);
        if (v) [d setObject:v forKey:row[1]];
    }
    // A pair that leaves no room between them would hide everything.
    if ([d doubleForKey:@"sov_rulesMaxAge"] > 0 && [d doubleForKey:@"sov_rulesMaxAge"] <= [d doubleForKey:@"sov_rulesMinAge"]) [d setObject:@0 forKey:@"sov_rulesMinAge"];
    if ([f[@"languages"] isKindOfClass:[NSArray class]]) {
        NSMutableOrderedSet *codes = [NSMutableOrderedSet orderedSet];
        for (id c in f[@"languages"]) if (sovText(c, 20) && sovLanguage(c)) [codes addObject:sovLanguage(c)];
        [d setObject:codes.array forKey:@"sov_rulesLanguages"];
    }
}

#pragma mark The older lists

+ (NSArray<SovRule *> *)rulesFromOldLists {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *c in [SovereignManager creatorBlocklist]) {
        NSString *name = [c hasPrefix:@"@"] ? [c substringFromIndex:1] : c;
        SovRule *r = [SovRule kind:SovRuleCreator value:sovFold(name) label:[name containsString:@" "] ? name : [@"@" stringByAppendingString:name]];
        if (r) [out addObject:r];
    }
    for (NSString *t in [SovereignManager hashtagBlocklist]) {
        NSString *tag = sovTag(t);
        SovRule *r = [SovRule kind:SovRuleHashtag value:tag label:tag ? [@"#" stringByAppendingString:tag] : nil];
        if (r) [out addObject:r];
    }
    for (NSString *k in [SovereignManager keywordBlocklist]) {
        SovRule *r = [SovRule ruleFromText:k];
        if (r) [out addObject:r];
    }
    return out;
}

- (void)moveOldLists {
    NSArray *lists = @[[SovereignManager keywordBlocklistString], [SovereignManager creatorBlocklistString], [SovereignManager hashtagBlocklistString]];
    NSMutableArray *fresh = [NSMutableArray array];
    for (SovRule *r in [SovereignRules rulesFromOldLists]) if (![self ruleLike:r]) [fresh addObject:r];
    [SovereignRules setOldLists:@[@"", @"", @""]];
    [self add:fresh saying:@"Moved the older lists"];
    if (!fresh.count) return;
    NSMutableDictionary *entry = [self.undos.lastObject mutableCopy];
    entry[@"lists"] = lists;
    self.undos[self.undos.count - 1] = entry;
}

+ (void)setOldLists:(NSArray<NSString *> *)lists {
    [SovereignManager setKeywordBlocklistFromString:lists[0]];
    [SovereignManager setCreatorBlocklistFromString:lists[1]];
    [SovereignManager setHashtagBlocklistFromString:lists[2]];
}
@end

#pragma mark - Screens: shared pieces

// Rows are described once and drawn by one table controller, so each screen below
// is only its content.
@interface SovRow : NSObject
@property (nonatomic, copy) UITableViewCell *(^cell)(UITableView *);
@property (nonatomic, copy) void (^tap)(void);
@property (nonatomic, copy) void (^remove)(void);     // swipe to delete
@end
@implementation SovRow
+ (instancetype)cell:(UITableViewCell *(^)(UITableView *))cell tap:(void (^)(void))tap {
    SovRow *r = [self new];
    r.cell = cell;
    r.tap = tap;
    return r;
}
@end

@interface SovRuleList : UITableViewController
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;   // @{@"title", @"footer", @"rows"}
- (void)build;     // override: set sections
- (void)refresh;
@end
@implementation SovRuleList
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.estimatedRowHeight = 56;
    self.tableView.sectionHeaderTopPadding = 0;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:SovRulesChangedNotification object:nil];
    [self refresh];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)build {}
- (void)refresh { [self build]; [self.tableView reloadData]; }
- (SovRow *)row:(NSIndexPath *)p { return self.sections[p.section][@"rows"][p.row]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [self.sections[s][@"rows"] count]; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.sections[s][@"title"]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return [self.sections[s][@"footer"] length] ? self.sections[s][@"footer"] : nil; }
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return self.sections[s][@"title"] ? UITableViewAutomaticDimension : s ? 18 : 8; }
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s { return [self.sections[s][@"footer"] length] ? UITableViewAutomaticDimension : 4; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p { return [self row:p].cell(t); }
- (NSIndexPath *)tableView:(UITableView *)t willSelectRowAtIndexPath:(NSIndexPath *)p { return [self row:p].tap ? p : nil; }
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    void (^tap)(void) = [self row:p].tap;
    if (tap) tap();
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)p {
    void (^remove)(void) = [self row:p].remove;
    if (!remove) return [UISwipeActionsConfiguration configurationWithActions:@[]];
    UIContextualAction *a = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete"
        handler:^(UIContextualAction *x, UIView *v, void (^done)(BOOL)) { done(YES); remove(); }];
    return [UISwipeActionsConfiguration configurationWithActions:@[a]];
}
@end

static UITableViewCell *sovRowCell(UITableView *t, NSString *symbol, NSString *title, NSString *detail) {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"row"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"row"];
    UIListContentConfiguration *k = [UIListContentConfiguration subtitleCellConfiguration];
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(t.traitCollection.preferredContentSizeCategory);
    k.attributedText = sovWhole(title);
    k.textProperties.numberOfLines = large ? 0 : 2;
    k.secondaryText = detail;
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    k.textToSecondaryTextVerticalPadding = 2;
    if (symbol) {
        k.image = [UIImage systemImageNamed:symbol];
        k.imageProperties.tintColor = UIColor.secondaryLabelColor;
        k.imageProperties.reservedLayoutSize = CGSizeMake(28, 0);
    }
    c.contentConfiguration = k;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.accessoryView = nil;
    c.isAccessibilityElement = NO;
    c.accessibilityLabel = c.accessibilityValue = c.accessibilityHint = nil;
    return c;
}

// At the largest text sizes a name needs the whole width, so the button goes below.
static UITableViewCell *sovStackedCell(NSString *symbol, NSString *title, NSString *detail, UIButton *button) {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *k = [UIListContentConfiguration subtitleCellConfiguration];
    k.attributedText = sovWhole(title);
    k.secondaryText = detail;
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    k.textToSecondaryTextVerticalPadding = 2;
    k.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(12, 0, 4, 0);
    UIView *words = [[UIListContentView alloc] initWithConfiguration:k];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[words, button]];
    s.axis = UILayoutConstraintAxisVertical;
    s.alignment = UIStackViewAlignmentLeading;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [words.widthAnchor constraintEqualToAnchor:s.widthAnchor].active = YES;
    [c.contentView addSubview:s];
    UILayoutGuide *m = c.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:c.contentView.topAnchor], [s.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor constant:-14]]];
    return c;
}

static UITableViewCell *sovValueCell(UITableView *t, NSString *title, NSString *value) {
    UITableViewCell *c = sovRowCell(t, nil, title, nil);
    UIListContentConfiguration *k = [UIListContentConfiguration valueCellConfiguration];
    k.text = title;
    k.secondaryText = value;
    c.contentConfiguration = k;
    return c;
}

static UITableViewCell *sovSwitchCell(UITableView *t, NSString *title, NSString *detail, NSString *key, void (^changed)(void)) {
    UITableViewCell *c = sovRowCell(t, nil, title, detail);
    UISwitch *s = [UISwitch new];
    s.on = [ud() boolForKey:key];
    s.accessibilityLabel = title;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
        [ud() setBool:((UISwitch *)a.sender).on forKey:key];
        if (changed) changed();
    }] forControlEvents:UIControlEventValueChanged];
    c.accessoryView = s;
    return c;
}

// A segmented control as wide as the list, with no card behind it.
static UITableViewCell *sovSegmentCell(NSArray<NSString *> *names, NSInteger chosen, NSString *label, void (^picked)(NSInteger)) {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    UISegmentedControl *s = [[UISegmentedControl alloc] initWithItems:names];
    s.selectedSegmentIndex = chosen;
    s.accessibilityLabel = label;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) { picked(((UISegmentedControl *)a.sender).selectedSegmentIndex); }] forControlEvents:UIControlEventValueChanged];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [c.contentView addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:c.contentView.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:c.contentView.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:c.contentView.topAnchor], [s.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor],
        [s.heightAnchor constraintGreaterThanOrEqualToConstant:44]]];
    return c;
}

// A row that opens a menu wherever you touch it.
@interface SovMenuCell : UITableViewCell
@property (nonatomic, strong) UIButton *cover;
@end
@implementation SovMenuCell
+ (instancetype)in:(UITableView *)t title:(NSString *)title detail:(NSString *)detail value:(NSString *)value choices:(NSArray<NSArray *> *)choices picked:(void (^)(NSInteger))picked {
    SovMenuCell *c = [t dequeueReusableCellWithIdentifier:@"menu"];
    if (!c) {
        c = [[self alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"menu"];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UIImageView *arrows = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote]]];
        arrows.tintColor = UIColor.tertiaryLabelColor;
        c.accessoryView = arrows;
        c.cover = [UIButton buttonWithType:UIButtonTypeCustom];
        c.cover.showsMenuAsPrimaryAction = YES;
        [c addSubview:c.cover];
    }
    UIListContentConfiguration *k = [UIListContentConfiguration valueCellConfiguration];
    k.text = title;
    k.secondaryText = value;
    c.contentConfiguration = k;
    c.cover.accessibilityLabel = title;
    c.cover.accessibilityValue = detail ? [NSString stringWithFormat:@"%@, %@", value, detail] : value;
    NSMutableArray *items = [NSMutableArray array];
    [choices enumerateObjectsUsingBlock:^(NSArray *choice, NSUInteger i, BOOL *stop) {
        UIAction *a = [UIAction actionWithTitle:choice[0] image:nil identifier:nil handler:^(UIAction *x) { picked(i); }];
        a.state = [choice[1] boolValue] ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:a];
    }];
    c.cover.menu = [UIMenu menuWithTitle:@"" children:items];
    return c;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.cover.frame = self.bounds;
    [self bringSubviewToFront:self.cover];
}
@end

// Hashtags and words, wrapped like text. 36 pt pills on a 44 pt pitch.
@interface SovChip : UIButton
@end
@implementation SovChip
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e { return CGRectContainsPoint(CGRectInset(self.bounds, -4, -4), p); }
@end

@interface SovChipsCell : UITableViewCell
@property (nonatomic, copy) NSArray<SovChip *> *chips;
@end
@implementation SovChipsCell
- (instancetype)initWithRules:(NSArray<SovRule *> *)rules isOn:(BOOL (^)(SovRule *))isOn tapped:(void (^)(SovRule *))tapped {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *chips = [NSMutableArray array];
    for (SovRule *r in rules) {
        SovChip *b = [SovChip buttonWithType:UIButtonTypeSystem];
        b.selected = isOn(r);
        b.configurationUpdateHandler = ^(UIButton *x) {
            UIButtonConfiguration *k = x.selected ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
            k.attributedTitle = [[NSAttributedString alloc] initWithString:r.label attributes:@{NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline]}];
            k.titleLineBreakMode = NSLineBreakByTruncatingTail;
            k.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            k.contentInsets = NSDirectionalEdgeInsetsMake(8, 14, 8, 14);
            if (!x.selected) k.baseForegroundColor = UIColor.labelColor;
            x.configuration = k;
        };
        [b setNeedsUpdateConfiguration];
        b.accessibilityLabel = r.label;
        b.accessibilityHint = b.selected ? @"Muted. Double-tap to undo" : @"Double-tap to mute";
        [b addAction:[UIAction actionWithHandler:^(UIAction *a) { tapped(r); }] forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:b];
        [chips addObject:b];
    }
    self.chips = chips;
    return self;
}
- (CGFloat)flowIn:(CGFloat)width place:(BOOL)place {
    CGFloat x = 16, y = 12, line = 0, right = width - 16;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    for (SovChip *b in self.chips) {
        CGSize s = b.intrinsicContentSize;
        s.width = MIN(s.width, width - 32);
        if (x > 16 && x + s.width > right) { x = 16; y += line + 8; line = 0; }
        if (place) b.frame = CGRectMake(rtl ? width - x - s.width : x, y, s.width, s.height);
        x += s.width + 8;
        line = MAX(line, s.height);
    }
    return y + line + 12;
}
- (void)layoutSubviews { [super layoutSubviews]; [self flowIn:self.contentView.bounds.size.width place:YES]; }
- (CGSize)systemLayoutSizeFittingSize:(CGSize)s withHorizontalFittingPriority:(UILayoutPriority)h verticalFittingPriority:(UILayoutPriority)v {
    return CGSizeMake(s.width, [self flowIn:s.width place:NO]);
}
@end

@interface SovRulesNav : UINavigationController
@property (nonatomic, copy) void (^onClose)(void);
@end
@implementation SovRulesNav
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.isBeingDismissed || !self.onClose) return;
    void (^close)(void) = self.onClose;
    self.onClose = nil;
    close();
}
@end

static NSString *sovCount(NSInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static NSString *sovBlocked(NSInteger n) { return n ? [sovCount(n) stringByAppendingString:@" blocked"] : @"No rules yet"; }
static NSString *sovCapital(NSString *s) { return s.length ? [[s substringToIndex:1].localizedUppercaseString stringByAppendingString:[s substringFromIndex:1]] : s; }
static NSString *sovRuleName(SovRule *r) {
    return r.kind == SovRuleSimilar ? @"videos like it" : r.kind == SovRuleSound ? @"the sound" : r.label;
}
static NSString *sovPausedText(void) {   // nil when rules are running
    if (![ud() boolForKey:@"sov_rules"]) return @"Your rules are off";
    double until = [ud() doubleForKey:@"sov_rulesPausedUntil"], now = sovNow();
    return until <= now ? nil : [@"Your rules are paused " stringByAppendingString:sovRuleUntil(until, now)];
}
static void sovResume(void) {
    [ud() setBool:YES forKey:@"sov_rules"];
    [ud() setDouble:0 forKey:@"sov_rulesPausedUntil"];
}
static NSString *const kSymbols[] = {@"person.crop.circle", @"number", @"textformat", @"music.note", @"rectangle.on.rectangle", @"tag"};

@interface SovLessController : SovRuleList
- (instancetype)initWithModel:(id)model;
@end
@interface SovRulesController : SovRuleList <UISearchResultsUpdating, UIDocumentPickerDelegate>
@property (nonatomic) NSInteger page;   // 0 muted, 1 filters
@end
@interface SovRuleEditController : SovRuleList
- (instancetype)initWithRule:(SovRule *)rule;
@end
@interface SovLanguagesController : SovRuleList
@end

#pragma mark - Less like this

@implementation SovLessController {
    __weak id _model;
    NSArray<SovRule *> *_offers;
    NSArray<NSString *> *_common;
    NSMutableSet<NSString *> *_added;      // keys muted from this sheet: these follow the length control
    BOOL _followed;
}

- (instancetype)initWithModel:(id)model {
    self = [super init];
    _model = model;
    _offers = [SovereignRules suggestionsForModel:model];
    _common = [SovereignRules commonHashtagsForModel:model];
    _followed = [SovereignRules isFollowed:sovValue(model, @"author")];
    _added = [NSMutableSet set];
    self.title = @"Less like this";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    __weak typeof(self) me = self;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"All rules" image:nil identifier:nil handler:^(UIAction *a) {
        [me.navigationController pushViewController:[SovRulesController new] animated:YES];
    }]];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (SovRule *)muted:(SovRule *)offer {
    SovRule *r = [SovereignRules.shared ruleLike:offer];
    return r && ![r endedAt:sovNow()] ? r : nil;
}

- (void)toggle:(SovRule *)offer {
    SovRule *on = [self muted:offer];
    NSString *name = sovRuleName(offer), *said;
    if (on) {
        [_added removeObject:offer.key];
        [SovereignRules.shared remove:@[on] saying:[@"Unmuted " stringByAppendingString:name]];
        said = [NSString stringWithFormat:@"%@ is no longer muted", offer.label];
    } else {
        SovRule *r = [offer copy];
        r.ruleID = NSUUID.UUID.UUIDString;
        r.created = sovNow();
        r.expires = sovRuleExpiry([ud() integerForKey:@"sov_rulesSpan"], r.created);
        [_added addObject:offer.key];
        [SovereignRules.shared add:@[r] saying:[@"Muted " stringByAppendingString:name]];
        said = [NSString stringWithFormat:@"Muted %@ %@", offer.label, sovRuleUntil(r.expires, r.created) ?: @"for good"];
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, said);
}

- (UITableViewCell *)spanCell {
    __weak typeof(self) me = self;
    return sovSegmentCell(@[@"A day", @"A week", @"Forever"], MAX(0, MIN(2, [ud() integerForKey:@"sov_rulesSpan"])), @"Mute for", ^(NSInteger i) { [me spanChanged:i]; });
}

- (void)spanChanged:(NSInteger)span {
    [ud() setInteger:span forKey:@"sov_rulesSpan"];
    for (SovRule *offer in _offers) {
        SovRule *on = [_added containsObject:offer.key] ? [self muted:offer] : nil;
        if (!on) continue;
        SovRule *next = [on copy];
        next.expires = sovRuleExpiry(span, sovNow());
        [SovereignRules.shared replace:on with:next];
    }
}

- (SovRow *)rowFor:(SovRule *)offer {
    __weak typeof(self) me = self;
    SovRule *on = [self muted:offer];
    BOOL like = offer.kind == SovRuleSimilar;
    NSString *title = like ? @"Videos like this one" : offer.label;
    NSString *what = like ? [@"Compares " stringByAppendingString:[offer termList:3]]
                   : offer.kind == SovRuleSound ? (offer.detail ? [@"Sound by " stringByAppendingString:offer.detail] : @"Sound")
                   : _followed ? @"You\u2019ll follow the creator" : offer.detail;
    if (on) what = on.quietOnly ? @"Muted in quiet hours" : [@"Muted " stringByAppendingString:sovRuleUntil(on.expires, sovNow()) ?: @"for good"];
    return [SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovRowCell(t, kSymbols[offer.kind], title, what);
        UIButtonConfiguration *k = on ? [UIButtonConfiguration grayButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
        k.attributedTitle = [[NSAttributedString alloc] initWithString:on ? @"Undo" : @"Mute" attributes:@{NSFontAttributeName:
            [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]]}];
        k.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        UIButton *b = [UIButton buttonWithConfiguration:k primaryAction:nil];
        b.userInteractionEnabled = NO;   // the whole row is the button
        [b sizeToFit];
        if (UIContentSizeCategoryIsAccessibilityCategory(t.traitCollection.preferredContentSizeCategory)) c = sovStackedCell(kSymbols[offer.kind], title, what, b);
        else c.accessoryView = b;
        c.isAccessibilityElement = YES;
        c.accessibilityTraits = UIAccessibilityTraitButton;
        c.accessibilityLabel = title;
        c.accessibilityValue = what;
        c.accessibilityHint = on ? @"Double-tap to undo" : @"Double-tap to mute";
        return c;
    } tap:^{ [me toggle:offer]; }];
}

// Topics have more than on and off, so each opens a menu and says what it is set to.
- (UITableViewCell *)topicsCell:(NSArray<SovRule *> *)topics {
    __weak typeof(self) me = self;
    NSMutableArray *shown = [NSMutableArray array];
    for (SovRule *offer in topics) {
        SovRule *on = [self muted:offer], *r = [offer copy];
        NSString *how = on.every > 2 ? [NSString stringWithFormat:@"1 in %ld", (long)on.every] : on.every ? @"not in a row" : on.timed ? sovRuleHours(on) : on ? @"muted" : nil;
        if (how) r.label = [NSString stringWithFormat:@"%@: %@", offer.label, how];
        [shown addObject:r];
    }
    SovChipsCell *c = [[SovChipsCell alloc] initWithRules:shown isOn:^BOOL(SovRule *r) { return [me muted:r] != nil; } tapped:^(SovRule *r) {}];
    [c.chips enumerateObjectsUsingBlock:^(SovChip *b, NSUInteger i, BOOL *stop) {
        SovRule *offer = topics[i];
        b.menu = sovTopicMenu(offer, [ud() integerForKey:@"sov_rulesSpan"], ^(SovRule *now) { [me chose:now for:offer]; });
        b.showsMenuAsPrimaryAction = YES;
        b.accessibilityHint = @"Opens a menu";
    }];
    return c;
}
- (void)chose:(SovRule *)now for:(SovRule *)offer { if (now) [_added addObject:offer.key]; else [_added removeObject:offer.key]; }

- (void)build {
    __weak typeof(self) me = self;
    NSMutableArray *sections = [NSMutableArray array], *whole = [NSMutableArray array], *tags = [NSMutableArray array], *words = [NSMutableArray array], *topics = [NSMutableArray array];
    BOOL like = NO;
    for (SovRule *r in _offers) {
        if (r.kind == SovRuleHashtag) [tags addObject:r];
        else if (r.kind == SovRuleTopic) [topics addObject:r];
        else if (r.kind == SovRuleWord) [words addObject:r];
        else { [whole addObject:[self rowFor:r]]; like |= r.kind == SovRuleSimilar; }
    }
    NSString *paused = sovPausedText();
    if (paused) {
        [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
            UITableViewCell *c = sovRowCell(t, @"pause.circle", paused, @"Tap to turn your rules back on");
            c.accessibilityTraits = UIAccessibilityTraitButton;
            return c;
        } tap:^{ sovResume(); [me refresh]; }]]}];
    }
    if (!_offers.count) {
        [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
            return sovRowCell(t, nil, @"There\u2019s no video on screen", @"Open this while you\u2019re watching a video.");
        } tap:nil]]}];
        self.sections = sections;
        return;
    }
    [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) { return [me spanCell]; } tap:nil]]}];
    if (topics.count) [sections addObject:@{@"title": @"Topics", @"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) { return [me topicsCell:topics]; } tap:nil]],
                                            @"footer": @"These are the topics TikTok gave this video. Tap a topic to see less of it, or none at all."}];
    [sections addObject:@{@"rows": whole, @"footer": like ? @"\u201CVideos like this one\u201D only blocks videos with very similar hashtags, sound and caption." : @""}];

    SovRow *(^chips)(NSArray *) = ^(NSArray *rules) {
        return [SovRow cell:^UITableViewCell *(UITableView *t) {
            return [[SovChipsCell alloc] initWithRules:rules isOn:^BOOL(SovRule *r) { return [me muted:r] != nil; } tapped:^(SovRule *r) { [me toggle:r]; }];
        } tap:nil];
    };
    NSString *left = !_common.count ? @"" : _common.count == 1 ? [NSString stringWithFormat:@"Sovereign ignores %@ because it\u2019s on almost every video.", _common[0]]
        : [NSString stringWithFormat:@"Sovereign ignores %@ and %@ because they\u2019re on almost every video.", _common[0], _common.count == 2 ? _common[1] : [NSString stringWithFormat:@"%lu others", (unsigned long)_common.count - 1]];
    if (tags.count) [sections addObject:@{@"title": @"Hashtags", @"rows": @[chips(tags)], @"footer": left}];
    if (words.count) [sections addObject:@{@"title": @"Words in the caption", @"rows": @[chips(words)], @"footer": [SovereignManager on:@"sov_spoken"] && [SovereignManager on:@"sov_mute_spoken"] ? @"Sovereign looks for the whole word and its plural in captions, hashtags and what people say." : @"Sovereign looks for the whole word and its plural in captions and hashtags."}];
    if (_followed && [ud() boolForKey:@"sov_rulesKeepFollowed"]) {
        NSMutableDictionary *last = [sections.lastObject mutableCopy];
        last[@"footer"] = [[last[@"footer"] stringByAppendingString:[last[@"footer"] length] ? @"\n" : @""]
            stringByAppendingString:@"Sovereign only blocks people you follow if you mute them by name."];
        sections[sections.count - 1] = last;
    }
    self.sections = sections;
}
@end

#pragma mark - Hours, for quiet hours and for one rule

static SovRow *sovTimeRow(NSString *title, NSInteger (^minutes)(void), void (^set)(NSInteger), void (^done)(void)) {
    return [SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovRowCell(t, nil, title, nil);
        UIDatePicker *p = [UIDatePicker new];
        p.datePickerMode = UIDatePickerModeTime;
        p.preferredDatePickerStyle = UIDatePickerStyleCompact;
        p.minuteInterval = 5;
        NSInteger m = minutes();
        p.date = [NSCalendar.currentCalendar dateBySettingHour:m / 60 minute:m % 60 second:0 ofDate:[NSDate date] options:0] ?: [NSDate date];
        p.accessibilityLabel = title;
        [p addAction:[UIAction actionWithHandler:^(UIAction *a) {
            NSDateComponents *d = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:((UIDatePicker *)a.sender).date];
            set(d.hour * 60 + d.minute);
        }] forControlEvents:UIControlEventValueChanged];
        [p addAction:[UIAction actionWithHandler:^(UIAction *a) { done(); }] forControlEvents:UIControlEventEditingDidEnd];
        [p sizeToFit];
        c.accessoryView = p;
        return c;
    } tap:nil];
}

static SovRow *sovDaysRow(NSInteger on, void (^set)(NSInteger)) {
    return [SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        NSCalendar *cal = NSCalendar.currentCalendar;
        UIStackView *row = [UIStackView new];
        row.distribution = UIStackViewDistributionEqualSpacing;
        for (NSInteger i = 0; i < 7; i++) {
            NSInteger day = (cal.firstWeekday - 1 + i) % 7;   // 0 = Sunday
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            BOOL lit = on >> day & 1;
            [b setTitle:cal.veryShortStandaloneWeekdaySymbols[day] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
            [b setTitleColor:lit ? UIColor.whiteColor : UIColor.labelColor forState:UIControlStateNormal];
            b.backgroundColor = lit ? UIColor.systemIndigoColor : UIColor.tertiarySystemFillColor;
            b.layer.cornerRadius = 20;
            b.accessibilityLabel = cal.standaloneWeekdaySymbols[day];
            if (lit) b.accessibilityTraits |= UIAccessibilityTraitSelected;
            [b addAction:[UIAction actionWithHandler:^(UIAction *a) { set(on ^ 1 << day); }] forControlEvents:UIControlEventTouchUpInside];
            [b.widthAnchor constraintEqualToConstant:40].active = YES;
            [b.heightAnchor constraintEqualToConstant:40].active = YES;
            [row addArrangedSubview:b];
        }
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [c.contentView addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:c.contentView.leadingAnchor constant:14], [row.trailingAnchor constraintEqualToAnchor:c.contentView.trailingAnchor constant:-14],
            [row.topAnchor constraintEqualToAnchor:c.contentView.topAnchor constant:8], [row.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor constant:-8]]];
        return c;
    } tap:nil];
}

#pragma mark - Rules and filters

@implementation SovRulesController {
    UISearchController *_search;
    UIBarButtonItem *_more;
    NSDictionary *_offered;    // the undo that was last put on screen
}

- (void)viewDidLoad {
    __weak typeof(self) me = self;
    self.title = @"Rules";
    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addTyped)];
    add.accessibilityLabel = @"Add a rule";
    _more = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[UIMenu menuWithChildren:@[
        [UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) { done([me moreItems]); }]]]];
    _more.accessibilityLabel = @"More";
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
        self.navigationItem.leftBarButtonItems = @[add, _more];
    } else {
        self.navigationItem.rightBarButtonItems = @[_more, add];
    }
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"Search rules";
    // On top, because Undo has the bottom of the screen.
    if (@available(iOS 16.0, *)) self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    _offered = SovereignRules.shared.undos.lastObject;
    [super viewDidLoad];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)s { [self refresh]; }

- (UIBarButtonItem *)moreButton { return _more; }

- (NSArray<UIMenuElement *> *)moreItems {
    __weak typeof(self) me = self;
    UIAction *(^item)(NSString *, NSString *, void (^)(void)) = ^(NSString *title, NSString *symbol, void (^act)(void)) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *a) { act(); }];
    };
    NSMutableArray *items = [NSMutableArray array];
    // The line at the bottom goes away by itself; this stays until TikTok closes.
    NSString *undo = SovereignRules.shared.undoTitle;
    if (undo) [items addObject:item([@"Undo: " stringByAppendingString:undo], @"arrow.uturn.backward", ^{ [SovereignRules.shared undo]; })];
    [items addObject:item(@"Export to a file", @"square.and.arrow.up", ^{ [me exportFile]; })];
    [items addObject:item(@"Import from a file", @"square.and.arrow.down", ^{ [me importFile]; })];
    UIAction *clear = item(@"Delete all rules", @"trash", ^{ [me clearAll]; });
    clear.attributes = UIMenuElementAttributesDestructive | (SovereignRules.shared.rules.count ? 0 : UIMenuElementAttributesDisabled);
    [items addObject:clear];
    return items;
}

- (void)refresh {
    [super refresh];
    NSDictionary *undo = SovereignRules.shared.undos.lastObject;
    if (undo != _offered && self.view.window) {
        _offered = undo;
        if (undo) sovJournalToast(undo[@"title"], self.navigationController.view ?: self.view, ^{ [SovereignRules.shared undo]; });
    }
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, undo ? SovToastRoom : 0, 0);
    self.navigationItem.searchController = self.page == 0 && (SovereignRules.shared.rules.count > 12 || _search.isActive) ? _search : nil;
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self refresh]; }

// The two halves of the screen, under the title.
- (NSDictionary *)pagesSection {
    __weak typeof(self) me = self;
    return @{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
        return sovSegmentCell(@[@"Muted", @"Filters"], me.page, @"Show", ^(NSInteger i) { me.page = i; [me refresh]; });
    } tap:nil]]};
}

- (void)build {
    NSArray *rest = self.page ? [self filterSections] : [self mutedSections];
    self.sections = _search.searchBar.text.length && !self.page ? rest : [@[[self pagesSection]] arrayByAddingObjectsFromArray:rest];
}

- (NSDictionary *)pauseSection {
    __weak typeof(self) me = self;
    SovereignRules *R = SovereignRules.shared;
    NSInteger judged, hidden;
    [R recentlyJudged:&judged blocked:&hidden];
    NSMutableString *foot = !R.blockedInAll ? [NSMutableString stringWithString:@"Your rules work in For You. They haven\u2019t blocked any videos yet."]
        : [NSMutableString stringWithFormat:@"Your rules work in For You. They\u2019ve blocked %@ so far.", R.blockedInAll == 1 ? @"1 video" : [sovCount(R.blockedInAll) stringByAppendingString:@" videos"]];
    if (judged >= 30 && hidden * 2 > judged) [foot appendFormat:@"\nThey blocked %ld of the last %ld videos, so TikTok doesn\u2019t have much left to show you.", (long)hidden, (long)judged];
    double until = [ud() doubleForKey:@"sov_rulesPausedUntil"], now = sovNow();
    BOOL on = [ud() boolForKey:@"sov_rules"], paused = on && until > now;
    NSString *value = !on ? @"Off" : paused ? [@"Paused " stringByAppendingString:sovRuleUntil(until, now)] : @"On";
    SovRow *pause = [SovRow cell:^UITableViewCell *(UITableView *t) {
        return [SovMenuCell in:t title:@"Rules" detail:nil value:value choices:@[@[@"On", @(on && !paused)], @[@"Pause my rules for an hour", @NO],
            @[@"Pause my rules until tomorrow morning", @NO], @[@"Off", @(!on)]] picked:^(NSInteger i) {
            sovResume();
            NSDate *next = [NSCalendar.currentCalendar nextDateAfterDate:[NSDate date] matchingHour:6 minute:0 second:0 options:NSCalendarMatchNextTime];
            if (i == 1 || i == 2) [ud() setDouble:i == 1 ? sovNow() + 3600 : next.timeIntervalSince1970 forKey:@"sov_rulesPausedUntil"];
            if (i == 3) [ud() setBool:NO forKey:@"sov_rules"];   // the same switch as in settings
            [me refresh];
        }];
    } tap:nil];
    return @{@"rows": @[pause], @"footer": foot};
}

- (NSArray *)mutedSections {
    __weak typeof(self) me = self;
    SovereignRules *R = SovereignRules.shared;
    NSTimeInterval now = sovNow();
    NSMutableArray *sections = [NSMutableArray array];
    NSString *find = sovFold(_search.searchBar.text);
    if (!find) [sections addObject:[self pauseSection]];

    NSArray *titles = @[@"Creators", @"Hashtags", @"Words", @"Sounds", @"Videos like these", @"Topics", @"Ended"];
    NSMutableArray<NSMutableArray *> *groups = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) [groups addObject:[NSMutableArray array]];
    NSArray *sorted = [R.rules sortedArrayUsingComparator:^NSComparisonResult(SovRule *a, SovRule *b) { return a.created < b.created ? NSOrderedDescending : a.created > b.created ? NSOrderedAscending : [a.label compare:b.label]; }];
    for (SovRule *r in sorted) {
        if (find && ![sovFold(r.label) containsString:find] && ![sovFold(r.detail) containsString:find]) continue;
        BOOL ended = [r endedAt:now];
        SovRow *row = [SovRow cell:^UITableViewCell *(UITableView *t) {
            NSString *when = ended ? @"Ended" : sovCapital(sovRuleUntil(r.expires, now)) ?: @"Forever";
            if (r.every > 1 && !ended) when = [sovTopicLimit(r) stringByAppendingString:r.expires ? [@", " stringByAppendingString:sovRuleUntil(r.expires, now)] : @""];
            if (r.timed && !ended) when = [NSString stringWithFormat:@"%@, %@", when, sovRuleHours(r)];
            if (r.quietOnly && !ended) when = r.expires || r.every > 1 ? [when stringByAppendingString:@", quiet hours only"] : @"Quiet hours only";
            UITableViewCell *c = sovRowCell(t, kSymbols[r.kind], r.label, [NSString stringWithFormat:@"%@ \u00b7 %@", when, sovBlocked([R blockedBy:r.ruleID])]);
            c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return c;
        } tap:^{ [me.navigationController pushViewController:[[SovRuleEditController alloc] initWithRule:r] animated:YES]; }];
        row.remove = ^{ [R remove:@[r] saying:[@"Deleted " stringByAppendingString:sovRuleName(r)]]; };
        [groups[ended ? SovRuleTopic + 1 : r.kind] addObject:row];
    }
    if (!find) [groups[SovRuleTopic] addObject:[SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovRowCell(t, @"plus.circle", @"Choose topics", @"Pick from topics in videos you\u2019ve seen");
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    } tap:^{ [me.navigationController pushViewController:[SovTopicsController new] animated:YES]; }]];
    if (groups[SovRuleTopic].count) [sections addObject:@{@"title": titles[SovRuleTopic], @"rows": groups[SovRuleTopic]}];
    [groups enumerateObjectsUsingBlock:^(NSMutableArray *rows, NSUInteger i, BOOL *stop) {
        if (rows.count && i != SovRuleTopic) [sections addObject:@{@"title": titles[i], @"rows": rows}];
    }];
    if (find && !sections.count) [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) { return sovRowCell(t, nil, @"No matching rules", nil); } tap:nil]]}];
    if (find) return sections;

    if (!R.rules.count) {
        [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
            return sovRowCell(t, @"hand.thumbsdown", @"You haven\u2019t muted anything yet", @"While you\u2019re watching a video, open the Sovereign menu and tap Less like this. You can also tap + and type a word, #hashtag or @creator.");
        } tap:nil]]}];
    }
    NSUInteger old = [SovereignRules rulesFromOldLists].count;
    if (old) {
        [sections addObject:@{@"title": @"Older lists", @"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
            UITableViewCell *c = sovRowCell(t, @"tray.and.arrow.down", @"Move my older lists here",
                [NSString stringWithFormat:@"%@ from the older word, creator and hashtag lists", old == 1 ? @"1 entry" : [sovCount(old) stringByAppendingString:@" entries"]]);
            c.accessibilityTraits = UIAccessibilityTraitButton;
            return c;
        } tap:^{ [SovereignRules.shared moveOldLists]; }]]}];
    }
    return sections;
}

- (SovRow *)ageRow:(NSString *)title key:(NSString *)key source:(NSString *)source choices:(NSArray<NSNumber *> *)ages {
    __weak typeof(self) me = self;
    double current = [ud() doubleForKey:key];
    NSMutableArray *choices = [NSMutableArray arrayWithObject:@[@"Off", @(current <= 0)]];
    for (NSNumber *a in ages) [choices addObject:@[sovCapital(sovAgeName(a.doubleValue)), @(a.doubleValue == current)]];
    return [SovRow cell:^UITableViewCell *(UITableView *t) {
        return [SovMenuCell in:t title:title detail:nil value:current > 0 ? sovCapital(sovAgeName(current)) : @"Off" choices:choices picked:^(NSInteger i) {
            [ud() setDouble:i ? ages[i - 1].doubleValue : 0 forKey:key];
            [me refresh];
        }];
    } tap:nil];
}

- (SovRow *)timeRow:(NSString *)title key:(NSString *)key {
    __weak typeof(self) me = self;
    return sovTimeRow(title, ^NSInteger { return [ud() integerForKey:key]; }, ^(NSInteger m) { [ud() setInteger:m forKey:key]; }, ^{ [me refresh]; });
}

- (SovRow *)daysRow {
    __weak typeof(self) me = self;
    return sovDaysRow([ud() integerForKey:@"sov_rulesQuietDays"], ^(NSInteger days) {
        [ud() setInteger:days forKey:@"sov_rulesQuietDays"];
        [me refresh];
    });
}

- (NSArray *)filterSections {
    __weak typeof(self) me = self;
    SovereignRules *R = SovereignRules.shared;
    NSMutableArray *sections = [NSMutableArray array];
    [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
        return sovSwitchCell(t, @"Never block people I follow", nil, @"sov_rulesKeepFollowed", nil);
    } tap:nil]], @"footer": @"This doesn\u2019t apply to people you mute by name."}];

    NSInteger aged = [R blockedBy:@"old"] + [R blockedBy:@"new"];
    [sections addObject:@{@"title": @"Age", @"rows": @[
        [self ageRow:@"Block older than" key:@"sov_rulesMaxAge" source:@"old" choices:@[@604800, @2592000, @7776000, @15552000, @31536000, @63072000]],
        [self ageRow:@"Block newer than" key:@"sov_rulesMinAge" source:@"new" choices:@[@3600, @21600, @86400, @259200]],
    ], @"footer": aged ? [sovCount(aged) stringByAppendingString:@" blocked by age."] : @""}];

    NSArray *codes = [ud() arrayForKey:@"sov_rulesLanguages"];
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *code in codes) [names addObject:sovLanguageName(code)];
    NSInteger foreign = [R blockedBy:@"language"];
    [sections addObject:@{@"title": @"Language", @"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovValueCell(t, @"Caption language", !names.count ? @"Any" : names.count < 3 ? [names componentsJoinedByString:@", "] : [NSString stringWithFormat:@"%lu languages", (unsigned long)names.count]);
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    } tap:^{ [me.navigationController pushViewController:[SovLanguagesController new] animated:YES]; }]], @"footer": foreign ? [sovCount(foreign) stringByAppendingString:@" blocked by language."] : @""}];

    BOOL quiet = [ud() boolForKey:@"sov_rulesQuiet"];
    NSInteger start = [ud() integerForKey:@"sov_rulesQuietStart"], end = [ud() integerForKey:@"sov_rulesQuietEnd"], days = [ud() integerForKey:@"sov_rulesQuietDays"], only = 0;
    for (SovRule *r in R.rules) only += r.quietOnly && ![r endedAt:sovNow()];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:[SovRow cell:^UITableViewCell *(UITableView *t) {
        return sovSwitchCell(t, @"Quiet hours", @"Use stricter rules at times you choose", @"sov_rulesQuiet", ^{ dispatch_async(dispatch_get_main_queue(), ^{ [me refresh]; }); });
    } tap:nil]];
    if (quiet) {
        [rows addObjectsFromArray:@[[self timeRow:@"Starts" key:@"sov_rulesQuietStart"], [self timeRow:@"Ends" key:@"sov_rulesQuietEnd"], [self daysRow],
            [SovRow cell:^UITableViewCell *(UITableView *t) {
                return sovSwitchCell(t, @"Block more similar videos", @"\u201CVideos like this one\u201D also blocks videos that are less similar", @"sov_rulesQuietLoose", nil);
            } tap:nil],
            [SovRow cell:^UITableViewCell *(UITableView *t) {
                UITableViewCell *c = sovRowCell(t, nil, @"Add a quiet hours rule", nil);
                UIListContentConfiguration *k = (UIListContentConfiguration *)c.contentConfiguration;
                k.textProperties.color = UIColor.systemBlueColor;
                c.contentConfiguration = k;
                c.accessibilityTraits = UIAccessibilityTraitButton;
                return c;
            } tap:^{ [me addTypedForQuiet:YES]; }]]];
    }
    NSString *state = !quiet ? @"" : [NSString stringWithFormat:@"%@ %@", sovRuleQuietAt(time(NULL), start, end, days) ? @"Quiet hours are on right now." : @"Quiet hours are off right now.",
        only ? [NSString stringWithFormat:@"%@ only during quiet hours.", only == 1 ? @"1 rule applies" : [NSString stringWithFormat:@"%ld rules apply", (long)only]] : @"You can set any rule to only work during quiet hours."];
    [sections addObject:@{@"rows": rows, @"footer": state}];
    return sections;
}

#pragma mark Actions

- (void)say:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)addTyped { [self addTypedForQuiet:NO]; }
- (void)addTypedForQuiet:(BOOL)quiet {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:quiet ? @"Add a quiet hours rule" : @"Add a rule"
        message:@"Type a word, a phrase, a #hashtag or a @creator. Use commas to add more than one." preferredStyle:UIAlertControllerStyleAlert];
    __weak UIAlertController *box = a;
    __weak typeof(self) me = self;
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"giveaway, #grwm";
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIAlertAction *add = [UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSMutableArray *rules = [NSMutableArray array], *refused = [NSMutableArray array];
        for (NSString *part in [box.textFields.firstObject.text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",\n"]]) {
            NSString *text = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            SovRule *r = [SovRule ruleFromText:text];
            r.quietOnly = quiet;
            if (r) [rules addObject:r]; else if (text.length) [refused addObject:text];
        }
        [SovereignRules.shared add:rules saying:rules.count == 1 ? [@"Muted " stringByAppendingString:sovRuleName(rules[0])] : [NSString stringWithFormat:@"Muted %lu things", (unsigned long)rules.count]];
        if (refused.count) [me say:@"Couldn\u2019t add everything" message:[NSString stringWithFormat:@"%@ is too short, or isn\u2019t a single name or hashtag.", [refused componentsJoinedByString:@", "]]];
    }];
    [a addAction:add];
    a.preferredAction = add;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)sheet:(NSString *)title message:(NSString *)message actions:(NSArray<UIAlertAction *> *)actions {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleActionSheet];
    for (UIAlertAction *x in actions) [a addAction:x];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), 80, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)clearAll {
    NSArray *rules = SovereignRules.shared.rules;
    if (!rules.count) return;
    [self sheet:nil message:@"You can undo this until TikTok closes." actions:@[[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Delete %@", rules.count == 1 ? @"1 rule" : [sovCount(rules.count) stringByAppendingString:@" rules"]]
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) { [SovereignRules.shared remove:rules saying:@"Deleted all rules"]; }]]];
}

- (void)exportFile {
    NSData *data = [SovereignRules.shared exportData];
    __weak typeof(self) me = self;
    dispatch_async(SovereignRules.shared.queue, ^{
        NSURL *file = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"Sovereign rules.json"];
        BOOL ok = [data writeToURL:file options:NSDataWritingAtomic error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) { [me say:@"Couldn\u2019t save the file" message:nil]; return; }
            UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
            share.completionWithItemsHandler = ^(UIActivityType t, BOOL d, NSArray *i, NSError *e) { [NSFileManager.defaultManager removeItemAtURL:file error:nil]; };
            share.popoverPresentationController.barButtonItem = me.moreButton;
            [me presentViewController:share animated:YES completion:nil];
        });
    });
}

- (void)importFile {
    // UTType through the runtime: the framework is loaded by UIKit but the tweak does not link it.
    id json = ((id (*)(id, SEL, id))objc_msgSend)(NSClassFromString(@"UTType"), NSSelectorFromString(@"typeWithIdentifier:"), @"public.json");
    if (!json) return;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[json] asCopy:YES];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    __weak typeof(self) me = self;
    dispatch_async(SovereignRules.shared.queue, ^{
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{ [me offerImport:data]; });
    });
}

- (void)offerImport:(NSData *)data {
    NSString *problem = nil;
    SovRulesImport *im = [SovereignRules.shared readImport:data error:&problem];
    if (!im) { [self say:@"Nothing imported" message:problem]; return; }
    NSString *n = im.fresh.count == 1 ? @"1 new rule" : [sovCount(im.fresh.count) stringByAppendingString:@" new rules"];
    NSMutableString *about = [NSMutableString stringWithString:n];
    if (im.known) [about appendFormat:@", %lu you already have", (unsigned long)im.known];
    if (im.unreadable) [about appendFormat:@", %lu ended or not readable", (unsigned long)im.unreadable];
    [about appendString:@"."];
    __weak typeof(self) me = self;
    void (^add)(void) = ^{ [SovereignRules.shared add:im.fresh saying:[@"Imported " stringByAppendingString:n]]; };
    NSMutableArray *actions = [NSMutableArray array];
    if (im.fresh.count) [actions addObject:[UIAlertAction actionWithTitle:@"Add the rules" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { add(); }]];
    if (im.filters) [actions addObject:[UIAlertAction actionWithTitle:im.fresh.count ? @"Add the rules and use the file\u2019s filters" : @"Use the file\u2019s filters" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        add();
        [SovereignRules applyFilters:im.filters];
        [me refresh];
    }]];
    if (actions.count) [self sheet:@"Import rules" message:about actions:actions];
    else [self say:@"Nothing to import" message:about];
}
@end

#pragma mark - One rule

@implementation SovRuleEditController {
    SovRule *_rule;
    NSMutableDictionary<NSString *, void (^)(SovRule *)> *_picked;   // chosen in a date or time picker, applied when it closes: a change redraws the row
}

- (instancetype)initWithRule:(SovRule *)rule {
    self = [super init];
    _rule = rule;
    self.title = rule.kind == SovRuleSimilar ? @"Videos like this one" : rule.kind == SovRuleSound ? @"Sound" : rule.label;
    return self;
}

- (void)change:(void (^)(SovRule *))edit {
    SovRule *next = [_rule copy], *old = _rule;
    edit(next);
    _rule = next;
    [SovereignRules.shared replace:old with:next];
    [self refresh];
}
- (void)pick:(NSString *)what as:(void (^)(SovRule *))edit {
    if (!_picked) _picked = [NSMutableDictionary dictionary];
    _picked[what] = edit;
}
- (void)applyPick {
    NSArray *edits = _picked.allValues;
    _picked = nil;
    if (edits.count) [self change:^(SovRule *x) { for (void (^edit)(SovRule *) in edits) edit(x); }];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self applyPick];
}

- (void)build {
    __weak typeof(self) me = self;
    SovRule *r = _rule;
    NSTimeInterval now = sovNow();
    NSMutableArray *sections = [NSMutableArray array];
    if (r.kind == SovRuleSimilar || r.kind == SovRuleSound) {
        [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) { return sovRowCell(t, kSymbols[r.kind], r.label, r.detail); } tap:nil]],
            @"footer": r.kind == SovRuleSimilar ? [NSString stringWithFormat:@"Compares %@.", [r termList:20]] : @""}];
    }
    SovRow *(^choice)(NSString *, BOOL, void (^)(SovRule *)) = ^(NSString *title, BOOL ticked, void (^edit)(SovRule *)) {
        return [SovRow cell:^UITableViewCell *(UITableView *t) {
            UITableViewCell *c = sovRowCell(t, nil, title, nil);
            if (ticked) c.accessoryType = UITableViewCellAccessoryCheckmark;
            c.accessibilityTraits = UIAccessibilityTraitButton | (ticked ? UIAccessibilityTraitSelected : 0);
            return c;
        } tap:^{ [me change:edit]; }];
    };
    SovRow *(^span)(NSString *, SovRuleSpan, BOOL) = ^(NSString *title, SovRuleSpan s, BOOL ticked) {
        return choice(title, ticked, ^(SovRule *x) { x.expires = sovRuleExpiry(s, sovNow()); });
    };
    if (r.kind == SovRuleTopic) {
        NSMutableArray *much = [NSMutableArray arrayWithObject:choice(@"Don\u2019t show me any", r.every < 2, ^(SovRule *x) { x.every = 0; })];
        for (NSNumber *n in sovTopicLimits(r)) {
            SovRule *like = [SovRule new];
            like.every = n.integerValue;
            [much addObject:choice(sovTopicLimit(like), r.every == n.integerValue, ^(SovRule *x) { x.every = n.integerValue; })];
        }
        [sections addObject:@{@"title": @"How much to show me", @"rows": much, @"footer": r.every > 1 ? @"This counts videos in For You. If TikTok has nothing else to show you, one video gets through." : @""}];
    }
    SovRow *date = [SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovRowCell(t, nil, [r endedAt:now] ? @"Ended" : @"Ends", nil);
        UIDatePicker *p = [UIDatePicker new];
        p.datePickerMode = UIDatePickerModeDate;
        p.preferredDatePickerStyle = UIDatePickerStyleCompact;
        p.date = [NSDate dateWithTimeIntervalSince1970:r.expires];
        if (![r endedAt:now]) p.minimumDate = [NSDate date];
        p.accessibilityLabel = @"End date";
        [p addAction:[UIAction actionWithHandler:^(UIAction *a) {
            // The end of the chosen day, so "until Friday" includes Friday.
            NSCalendar *cal = NSCalendar.currentCalendar;
            NSDate *end = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[cal startOfDayForDate:((UIDatePicker *)a.sender).date] options:0];
            [me pick:@"end" as:^(SovRule *x) { x.expires = end.timeIntervalSince1970 - 60; }];
        }] forControlEvents:UIControlEventValueChanged];
        [p addAction:[UIAction actionWithHandler:^(UIAction *a) { [me applyPick]; }] forControlEvents:UIControlEventEditingDidEnd];
        [p sizeToFit];
        c.accessoryView = p;
        return c;
    } tap:nil];
    NSMutableArray *rows = [NSMutableArray arrayWithArray:@[span(@"Ends in a day", SovRuleDay, NO), span(@"Ends in a week", SovRuleWeek, NO), span(@"Forever", SovRuleForGood, r.expires <= 0)]];
    if (r.expires > 0) [rows addObject:date];
    [sections addObject:@{@"title": @"How long", @"rows": rows}];

    SovRow *(^flip)(NSString *, BOOL, void (^)(SovRule *, BOOL)) = ^(NSString *title, BOOL is, void (^edit)(SovRule *, BOOL)) {
        return [SovRow cell:^UITableViewCell *(UITableView *t) {
            UITableViewCell *c = sovRowCell(t, nil, title, nil);
            UISwitch *s = [UISwitch new];
            s.on = is;
            s.accessibilityLabel = title;
            [s addAction:[UIAction actionWithHandler:^(UIAction *a) { BOOL on = ((UISwitch *)a.sender).on; [me change:^(SovRule *x) { edit(x, on); }]; }] forControlEvents:UIControlEventValueChanged];
            c.accessoryView = s;
            return c;
        } tap:nil];
    };
    // One or the other: a rule with hours of its own does not need quiet hours.
    NSMutableArray *when = [NSMutableArray arrayWithObjects:flip(@"Only in quiet hours", r.quietOnly, ^(SovRule *x, BOOL on) { x.quietOnly = on; if (on) x.timed = NO; }),
        flip(@"Only at certain times", r.timed, ^(SovRule *x, BOOL on) {
            x.timed = on;
            if (!on) return;
            x.quietOnly = NO;
            if (!x.days) { x.starts = [ud() integerForKey:@"sov_rulesQuietStart"]; x.ends = [ud() integerForKey:@"sov_rulesQuietEnd"]; x.days = 127; }
        }), nil];
    if (r.timed) [when addObjectsFromArray:@[
        sovTimeRow(@"Starts", ^NSInteger { return r.starts; }, ^(NSInteger m) { [me pick:@"starts" as:^(SovRule *x) { x.starts = m; }]; }, ^{ [me applyPick]; }),
        sovTimeRow(@"Ends", ^NSInteger { return r.ends; }, ^(NSInteger m) { [me pick:@"ends" as:^(SovRule *x) { x.ends = m; }]; }, ^{ [me applyPick]; }),
        sovDaysRow(r.days, ^(NSInteger days) { [me change:^(SovRule *x) { x.days = days; }]; })]];
    NSString *state = r.quietOnly && ![ud() boolForKey:@"sov_rulesQuiet"] ? @"Quiet hours are off, so this rule isn\u2019t doing anything. Turn them on under Filters."
        : !r.timed ? @"" : !r.days ? @"No days are picked, so this rule isn\u2019t doing anything." : [NSString stringWithFormat:@"%@%@", [r appliesAt:now quiet:YES] ? @"Quiet hours are on right now." : @"Quiet hours are off right now.",
            r.starts == r.ends ? @" It lasts all day." : r.starts > r.ends ? @" Nights count as the day they start on." : @""];
    [sections addObject:@{@"title": @"When", @"rows": when, @"footer": state}];

    NSDateFormatter *f = [NSDateFormatter new];
    f.dateStyle = NSDateFormatterMediumStyle;
    f.timeStyle = NSDateFormatterShortStyle;
    f.doesRelativeDateFormatting = YES;
    NSString *(^stamp)(NSTimeInterval) = ^(NSTimeInterval s) { return s > 0 ? [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:s]] : @"Never"; };
    NSMutableArray *facts = [NSMutableArray array];
    for (NSArray *pair in @[@[@"Videos blocked", sovCount([SovereignRules.shared blockedBy:r.ruleID])], @[@"Last blocked", stamp([SovereignRules.shared lastBlockedBy:r.ruleID])], @[@"Added", stamp(r.created)]])
        [facts addObject:[SovRow cell:^UITableViewCell *(UITableView *t) { return sovValueCell(t, pair[0], pair[1]); } tap:nil]];
    [sections addObject:@{@"rows": facts}];

    [sections addObject:@{@"rows": @[[SovRow cell:^UITableViewCell *(UITableView *t) {
        UITableViewCell *c = sovRowCell(t, nil, @"Delete rule", nil);
        UIListContentConfiguration *k = (UIListContentConfiguration *)c.contentConfiguration;
        k.textProperties.color = UIColor.systemRedColor;
        c.contentConfiguration = k;
        c.accessibilityTraits = UIAccessibilityTraitButton;
        return c;
    } tap:^{
        [SovereignRules.shared remove:@[r] saying:[@"Deleted " stringByAppendingString:sovRuleName(r)]];
        [me.navigationController popViewControllerAnimated:YES];
    }]]}];
    self.sections = sections;
}
@end

#pragma mark - Languages

@implementation SovLanguagesController { NSArray<NSString *> *_order; }   // chosen ones first, fixed while the screen is open

- (instancetype)init { self = [super init]; self.title = @"Caption language"; return self; }

- (void)build {
    __weak typeof(self) me = self;
    NSArray *chosen = [ud() arrayForKey:@"sov_rulesLanguages"] ?: @[];
    NSMutableSet *codes = [NSMutableSet setWithArray:chosen];
    [codes addObjectsFromArray:[@"en es pt fr de it nl sv nb da fi pl cs sk hu ro bg el tr ru uk sr hr sl lt lv et ar he fa ur hi bn mr ta te ml kn gu pa si ne th vi id ms fil km lo my zh ja ko sw am" componentsSeparatedByString:@" "]];
    if (!_order) _order = [codes.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL x = [chosen containsObject:a], y = [chosen containsObject:b];
        return x != y ? (x ? NSOrderedAscending : NSOrderedDescending) : [sovLanguageName(a) localizedCaseInsensitiveCompare:sovLanguageName(b)];
    }];
    SovRow *(^row)(NSString *, BOOL, void (^)(void)) = ^(NSString *title, BOOL on, void (^tap)(void)) {
        return [SovRow cell:^UITableViewCell *(UITableView *t) {
            UITableViewCell *c = sovRowCell(t, nil, title, nil);
            if (on) c.accessoryType = UITableViewCellAccessoryCheckmark;
            c.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
            return c;
        } tap:tap];
    };
    NSMutableArray *rows = [NSMutableArray array];
    for (NSString *code in _order) {
        [rows addObject:row(sovLanguageName(code), [chosen containsObject:code], ^{
            NSMutableArray *next = [chosen mutableCopy];
            if ([next containsObject:code]) [next removeObject:code]; else [next addObject:code];
            [ud() setObject:next forKey:@"sov_rulesLanguages"];
            [me refresh];
        })];
    }
    self.sections = @[@{@"rows": @[row(@"Any language", !chosen.count, ^{ [ud() setObject:@[] forKey:@"sov_rulesLanguages"]; [me refresh]; })],
                        @"footer": @"Sovereign checks the language of the caption, not what people say. If it can\u2019t tell the language, you\u2019ll still see the video."},
                      @{@"title": @"Only show videos in", @"rows": rows}];
}
@end

#pragma mark - Entry points

// Goes on to the next video, the way the core does when it blocks one on screen.
// For You only, and only if that video is still the one showing.
static void sovMoveOn(id model) {
    Class feed = NSClassFromString(@"AWENewFeedTableViewController"), forYou = NSClassFromString(@"AWEHotListDataController");
    SEL next = NSSelectorFromString(@"scrollToNextVideo");
    if (!model || !feed || !forYou || ![SovereignRules.shared hitForModel:model]) return;
    NSMutableArray<UIViewController *> *look = [NSMutableArray array];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.rootViewController) [look addObject:w.rootViewController];
    }
    for (NSUInteger i = 0; i < look.count && i < 500; i++) {
        UIViewController *c = look[i];
        if ([c isKindOfClass:feed] && [c respondsToSelector:next] && sovValue(c, @"currentAweme") == model &&
            [sovValue(c, @"dataController") isKindOfClass:forYou]) {
            ((void (*)(id, SEL))objc_msgSend)(c, next);
            return;
        }
        [look addObjectsFromArray:c.childViewControllers];
        if (c.presentedViewController && ![look containsObject:c.presentedViewController]) [look addObject:c.presentedViewController];
    }
}

@implementation SovereignRulesUI

+ (void)present:(UIViewController *)screen from:(UIViewController *)from half:(BOOL)half onClose:(void (^)(void))onClose {
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    if (!from) return;
    SovRulesNav *nav = [[SovRulesNav alloc] initWithRootViewController:screen];
    sovOwnBar(nav);
    nav.view.tintColor = UIColor.systemBlueColor;
    nav.onClose = onClose;
    if (half) {
        UISheetPresentationController *sheet = nav.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sheet.prefersGrabberVisible = YES;
        sovHalfSheet(nav);
    }
    [from presentViewController:nav animated:YES completion:nil];
}

+ (void)showLessLikeThis:(id)model from:(UIViewController *)from {
    __weak id video = model;
    [self present:[[SovLessController alloc] initWithModel:model] from:from half:YES onClose:^{ sovMoveOn(video); }];
}

+ (void)showRulesFrom:(UIViewController *)from {
    [self present:[SovRulesController new] from:from half:NO onClose:nil];
}
@end
