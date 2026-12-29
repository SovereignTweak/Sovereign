#import "SovereignParts.h"
#import "SovereignCore.h"

static const NSInteger kMost = 999;                // "day 412" is a series, "day 2026" is a year
static const NSTimeInterval kDay = 24 * 3600;

@interface SovPart ()
@property (nonatomic, readwrite, copy) NSString *word;
@property (nonatomic, readwrite) NSInteger number, total, season;
@property (nonatomic, readwrite) BOOL teaser;
@property (nonatomic, readwrite, copy) NSOrderedSet<NSString *> *words;
@property (nonatomic, readwrite, copy) NSSet<NSString *> *tags;
@end

#pragma mark - Patterns

static NSRegularExpression *sovRegex(NSString *pattern) {
    NSError *problem = nil;
    NSRegularExpression *r = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:&problem];
    NSCAssert(r, @"%@", problem);
    return r;
}

// Each kind of series: how the button calls it, and how people write it. The first kind
// found wins, so "day 3 of my routine, part 2" is part 2.
static NSArray<NSArray *> *sovKinds(void) {
    static NSArray *kinds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // Roman numerals only in capitals. "part I think" is not part 1, so a lone I needs an end after it.
        NSString *n = @"(\\d{1,4}|(?-i:II|III|IV|VI{0,3}|IX|X|I(?=\\s*(?:$|[\\n#.,:;!?)\\]|\\-\\u2013\\u2014])))|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|uno|dos|tres|cuatro|cinco)";
        NSMutableArray *out = [NSMutableArray array];
        for (NSArray *k in @[@[@"Part", @"part|pt|prt|parte|partie|teil|\u0447\u0430\u0441\u0442\u044c|b\u00f6l\u00fcm|bagian|ph\u1ea7n|\u092d\u093e\u0917"],
                             @[@"Episode", @"episodes?|eps?|episodio|\u00e9pisode|folge"],
                             @[@"Chapter", @"chapter|cap\u00edtulo|capitulo|chapitre|kapitel"],
                             @[@"Volume", @"vol"],
                             @[@"Day", @"day|d\u00eda|dia|jour"]]) {
            NSString *p = [NSString stringWithFormat:@"(?<![\\p{L}\\p{N}_])(?:%@)\\s*[.:#\\-\\u2013]?\\s*%@(?![\\p{L}\\p{N}_]|[.,:]\\d|\\s?%%|\\s*(?:hours?|hrs?|minutes?|mins?)\\b)"
                                                      "(?:\\s*(?:-|\\u2013|&|\\+)\\s*(\\d{1,3})(?![\\p{L}\\p{N}]))?"            // "part 1 & 2" ends with 2
                                                      "(?:\\s*(?:/|of|out of|de|von|sur|\\u0438\\u0437)\\s*(\\d{1,3})(?![\\p{L}\\p{N}]))?", k[1], n];
            [out addObject:@[k[0], sovRegex(p)]];
        }
        kinds = out;
    });
    return kinds;
}

static NSInteger sovNumberIn(NSString *s) {
    if (!s.length) return 0;
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{@"one": @1, @"two": @2, @"three": @3, @"four": @4, @"five": @5, @"six": @6, @"seven": @7, @"eight": @8, @"nine": @9, @"ten": @10, @"eleven": @11, @"twelve": @12,
                  @"uno": @1, @"dos": @2, @"tres": @3, @"cuatro": @4, @"cinco": @5,
                  @"i": @1, @"ii": @2, @"iii": @3, @"iv": @4, @"v": @5, @"vi": @6, @"vii": @7, @"viii": @8, @"ix": @9, @"x": @10};
    });
    NSNumber *named = names[s.lowercaseString];
    if (named) return named.integerValue;
    return [s stringByApplyingTransform:NSStringTransformToLatin reverse:NO].integerValue;   // \d matches the digits of every script
}

static NSString *sovGroup(NSString *s, NSTextCheckingResult *m, NSUInteger i) {
    NSRange r = i < m.numberOfRanges ? [m rangeAtIndex:i] : NSMakeRange(NSNotFound, 0);
    return r.location == NSNotFound ? nil : [s substringWithRange:r];
}

// The same length as before, so that ranges stay true.
static NSString *sovBlank(NSString *s, NSRegularExpression *what) {
    NSMutableString *out = [s mutableCopy];
    for (NSTextCheckingResult *m in [what matchesInString:s options:0 range:NSMakeRange(0, s.length)]) {
        [out replaceCharactersInRange:m.range withString:[@"" stringByPaddingToLength:m.range.length withString:@" " startingAtIndex:0]];
    }
    return out;
}

// "Follow for part 2", "part 2 tomorrow": the caption talks about another video.
static BOOL sovIsTeaser(NSString *s, NSRange r) {
    static NSRegularExpression *before, *after;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        before = sovRegex(@"\\b(?:for|wants?|wanna see|needs?|watch|see|check(?: out)?|until|till|comment|say|type|missed|posting|dropping|where(?:'s|\\u2019s| is)|para(?: la)?|quieren)\\s+(?:a |the |my |his |her |our |la )?[\"'\\u201c(#]*$");
        after = sovRegex(@"^[\\s\"')\\u201d,:\\-\\u2013]*(?:(?:is|will be|is now)\\s+)?(?:coming|soon|tomorrow|tonight|later|next\\b(?! to)|out now|up\\b|now up|live now|in (?:the )?comments?|on (?:my|the) (?:page|profile|account|channel)|already|dropping|when\\b|\\?|anyone|or nah|please|pls|loading|if (?:this|you|we)|at \\d)");
    });
    NSUInteger from = r.location > 40 ? r.location - 40 : 0;
    NSString *head = [s substringWithRange:NSMakeRange(from, r.location - from)];
    if ([before firstMatchInString:head options:0 range:NSMakeRange(0, head.length)]) return YES;
    NSString *tail = [s substringFromIndex:NSMaxRange(r)];
    return [after firstMatchInString:tail options:0 range:NSMakeRange(0, tail.length)] != nil;
}

#pragma mark - The rest of a caption

static NSString *sovFold(NSString *s) {
    return [s stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:nil];
}

static NSOrderedSet<NSString *> *sovWords(NSString *s) {
    static NSSet *small;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        small = [NSSet setWithArray:[@"the a an of to and or my is in on at it its i im for with that this was so you your me we he she they be are but like just when what how why"
                                      componentsSeparatedByString:@" "]];
    });
    NSMutableOrderedSet *all = [NSMutableOrderedSet orderedSet], *kept = [NSMutableOrderedSet orderedSet];
    NSString *f = sovFold(s);
    [f enumerateSubstringsInRange:NSMakeRange(0, f.length) options:NSStringEnumerationByWords usingBlock:^(NSString *w, NSRange r, NSRange e, BOOL *stop) {
        w = [w stringByReplacingOccurrencesOfString:@"[^\\p{L}\\p{N}]" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, w.length)];
        if (!w.length) return;
        [all addObject:w];
        if (![small containsObject:w]) [kept addObject:w];
    }];
    return kept.count ? kept : all;
}

static double sovShared(NSSet *a, NSSet *b) {                // halfway between "same" and "one is inside the other"
    if (!a.count || !b.count) return 0;
    NSMutableSet *both = [a mutableCopy];
    [both intersectSet:b];
    double n = both.count;
    return (n / (a.count + b.count - n) + n / MIN(a.count, b.count)) / 2;
}

@implementation SovPart

+ (instancetype)plain:(NSString *)caption {
    SovPart *p = [self new];
    [p p_take:caption without:nil];
    return p;
}

- (void)p_take:(NSString *)caption without:(NSArray<NSValue *> *)ranges {
    static NSRegularExpression *tag, *noise, *series;
    static NSSet *everybody;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        tag = sovRegex(@"#([\\p{L}\\p{N}\\p{M}_]+)");
        noise = sovRegex(@"https?://\\S+|(?:replying to\\s+)?@[\\p{L}\\p{N}_.]+");
        series = sovRegex(@"^(?:part|pt|parte|partie|teil|episode|ep|day|chapter|vol)_?\\d+$");
        everybody = [NSSet setWithArray:[@"fyp foryou foryoupage fypage fy viral trending viralvideo viraltiktok trend xyzbca blowthisup tiktok fypppp" componentsSeparatedByString:@" "]];
    });
    NSMutableString *left = [caption ?: @"" mutableCopy];
    for (NSValue *v in ranges) [left replaceCharactersInRange:v.rangeValue withString:[@"" stringByPaddingToLength:v.rangeValue.length withString:@" " startingAtIndex:0]];
    NSMutableSet *tags = [NSMutableSet set];
    for (NSTextCheckingResult *m in [tag matchesInString:left options:0 range:NSMakeRange(0, left.length)]) {
        NSString *t = sovFold([left substringWithRange:[m rangeAtIndex:1]]);
        if (![everybody containsObject:t] && ![series firstMatchInString:t options:0 range:NSMakeRange(0, t.length)]) [tags addObject:t];
    }
    self.tags = tags;
    self.words = sovWords(sovBlank(sovBlank(left, tag), noise));
}

// "3/5", for captions that use no word for it. Dates, ratings and half a cup look the
// same, so it has to stand alone: in brackets, or at the very start or end of the text.
+ (NSTextCheckingResult *)p_fractionIn:(NSString *)s {
    static NSRegularExpression *fraction, *tag, *rating, *unit;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fraction = sovRegex(@"(?<![\\p{N}/.,:$\\p{L}])(\\d{1,2})\\s?/\\s?(\\d{1,2})(?![\\p{N}/.,:\\p{L}%])");
        tag = sovRegex(@"#[\\p{L}\\p{N}\\p{M}_]+");
        rating = sovRegex(@"\\b(?:a|an|solid|it|rating|rated|rate|score|scored|only|like|about|probably|got|was|on|since|by|until|before)\\s*:?\\s*$");
        unit = sovRegex(@"^\\s*(?:stars?|rating|cups?|tsp|tbsp|teaspoons?|tablespoons?|inch(?:es)?|miles?|lbs?|pounds?|oz|off|price|of|finals?|marathon|times?|people|chance|hours?|years?|recommend|would)\\b");
    });
    NSString *text = sovBlank(s, tag);
    NSCharacterSet *gap = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    for (NSTextCheckingResult *m in [fraction matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSInteger a = sovNumberIn(sovGroup(text, m, 1)), b = sovNumberIn(sovGroup(text, m, 2));
        if (a < 1 || b < 2 || a > b || b > 30) continue;
        NSString *head = [text substringToIndex:m.range.location], *tail = [text substringFromIndex:NSMaxRange(m.range)];
        BOOL bracket = [@"([{" containsString:head.length ? [head substringFromIndex:head.length - 1] : @" "] && [@")]}" containsString:tail.length ? [tail substringToIndex:1] : @" "];
        if (bracket) return m;
        if (b > 12 || b == 10 || (a == 9 && b == 11)) continue;
        BOOL starts = ![head stringByTrimmingCharactersInSet:gap].length, ends = ![tail stringByTrimmingCharactersInSet:gap].length;
        if (!starts && !ends) continue;
        if ([rating firstMatchInString:head options:0 range:NSMakeRange(0, head.length)] || [unit firstMatchInString:tail options:0 range:NSMakeRange(0, tail.length)]) continue;
        return m;
    }
    return nil;
}

+ (instancetype)in:(NSString *)caption {
    if (!caption.length || caption.length > 6000) return nil;
    static NSRegularExpression *mention, *season;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mention = sovRegex(@"https?://\\S+|@[\\p{L}\\p{N}_.]+");
        season = sovRegex(@"(?<![\\p{L}\\p{N}])(?:season|s)\\s*(\\d{1,2})[\\s,:.|\\-]*(?:episode|ep|e)\\.?\\s*(\\d{1,3})(?![\\p{L}\\p{N}])");
    });
    NSString *s = sovBlank(caption, mention);
    NSRange all = NSMakeRange(0, s.length);
    SovPart *p = [self new];

    NSTextCheckingResult *m = [season firstMatchInString:s options:0 range:all];
    if (m) {
        p.word = @"Episode";
        p.season = sovNumberIn(sovGroup(s, m, 1));
        p.number = sovNumberIn(sovGroup(s, m, 2));
        if (p.number < 1) return nil;
        [p p_take:caption without:@[[NSValue valueWithRange:m.range]]];
        return p;
    }

    NSMutableArray<NSValue *> *gone = [NSMutableArray array];
    NSInteger teased = 0;
    NSString *teasedWord = nil;
    for (NSArray *kind in sovKinds()) {
        for (NSTextCheckingResult *m in [kind[1] matchesInString:s options:0 range:all]) {
            NSInteger n = sovNumberIn(sovGroup(s, m, 1)), to = sovNumberIn(sovGroup(s, m, 2)), of = sovNumberIn(sovGroup(s, m, 3));
            if (n < 1 || n > kMost) continue;
            [gone addObject:[NSValue valueWithRange:m.range]];
            if (sovIsTeaser(s, m.range)) {
                if (!teased) { teased = n; teasedWord = kind[0]; }
                continue;
            }
            if (p.number) continue;
            p.word = kind[0];
            p.number = to > n && to <= n + 5 ? to : n;
            p.total = of >= p.number && of > 1 ? of : 0;
        }
    }
    if (!p.number && (m = [self p_fractionIn:s])) {
        [gone addObject:[NSValue valueWithRange:m.range]];
        p.word = @"Part";
        p.number = sovNumberIn(sovGroup(s, m, 1));
        p.total = sovNumberIn(sovGroup(s, m, 2));
    }
    if (!p.number && teased > 1) {
        p.word = teasedWord;
        p.number = teased - 1;
        p.teaser = YES;
    }
    if (!p.number) return nil;
    [p p_take:caption without:gone];
    return p;
}

- (NSInteger)next { return self.number < 1 || (self.total && self.number >= self.total) ? 0 : self.number + 1; }
- (NSString *)nameOf:(NSInteger)number { return [NSString stringWithFormat:@"%@ %ld", self.word ?: @"Part", (long)number]; }

- (double)likeness:(SovPart *)other {
    if (self.number && other.number) {
        BOOL days = [self.word isEqual:@"Day"], theirs = [other.word isEqual:@"Day"];
        if (days != theirs) return -1;
        if (self.season && other.season && self.season != other.season) return -1;
        if (self.total && other.total && self.total != other.total) return -1;
    }
    NSSet *a = self.words.set, *b = other.words.set;
    double tags = sovShared(self.tags, other.tags);
    if (!a.count && !b.count) return self.tags.count && other.tags.count ? 0.4 + 0.6 * tags : 0.5;   // "Part 1" and "Part 2", and nothing else
    if (!a.count || !b.count) return 0.3 + 0.4 * tags;
    double words = sovShared(a, b);
    return self.tags.count && other.tags.count ? 0.75 * words + 0.25 * tags : words;
}
@end

#pragma mark - Finding it

@interface SovPartMatch ()
@property (nonatomic, readwrite, strong) id model;
@property (nonatomic, readwrite) double score;
@property (nonatomic, readwrite) BOOL sure, numbered;
@end
@implementation SovPartMatch
@end

@implementation SovPartFinder

+ (NSArray<SovPartMatch *> *)find:(NSInteger)wanted of:(id)model in:(NSArray *)posts {
    NSString *item = sovString(model, @"itemID"), *who = sovString(sovValue(model, @"author"), @"userID"), *caption = sovString(model, @"descriptionString");
    double at = [sovValue(model, @"createTime") doubleValue];
    SovPart *mine = [SovPart in:caption] ?: [SovPart plain:caption];
    BOOL forward = wanted > mine.number;
    NSMutableArray<SovPartMatch *> *out = [NSMutableArray array];
    NSMutableSet *had = [NSMutableSet set];
    for (id post in posts) {
        NSString *id_ = sovString(post, @"itemID");
        if (!id_ || [id_ isEqual:item] || [had containsObject:id_]) continue;
        [had addObject:id_];
        NSString *by = sovString(sovValue(post, @"author"), @"userID");
        if (who && by && ![who isEqual:by]) continue;
        NSString *text = sovString(post, @"descriptionString");
        SovPart *p = [SovPart in:text];
        BOOL numbered = p != nil && !p.teaser;
        if (p.number && p.number != wanted) continue;            // it says it is another one
        if (!p) p = [SovPart plain:text];
        double like = [mine likeness:p];
        if (like < 0) continue;

        double days = at > 0 ? ([sovValue(post, @"createTime") doubleValue] - at) / kDay : 0;
        BOOL right = forward ? days >= 0 : days <= 0;            // the next part comes later, nearly always
        double near = 1 / (1 + fabs(days) / 7) * (right ? 1 : 0.4);
        BOOL bare = mine.words.count < 2 || p.words.count < 2;   // hardly any words to compare
        if (!numbered && (like < 0.6 || bare || fabs(days) > 14)) continue;   // no number: only the same words, soon after

        SovPartMatch *m = [SovPartMatch new];
        m.model = post;
        m.numbered = numbered;
        m.score = (0.6 * like + 0.4 * near) * (numbered ? 1 : 0.6);
        m.sure = numbered && (like >= 0.5 && !bare ? YES : right && fabs(days) <= 14 && like >= 0.3);
        [out addObject:m];
    }
    [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SovPartMatch *a, SovPartMatch *b) { return a.score < b.score ? NSOrderedDescending : a.score > b.score ? NSOrderedAscending : NSOrderedSame; }];
    // Two that fit about as well: that is a question for the person, not a guess.
    if (out.count > 1 && out[0].sure && out[1].sure && out[0].score - out[1].score < 0.05) out[0].sure = NO;
    return out;
}
@end
