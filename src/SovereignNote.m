#import "SovereignNote.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignTranslate.h"

static NSString *const kNote = @"sov_player_note";

#pragma mark - Ingredients

static NSRegularExpression *sovRegex(NSString *pattern) {
    static NSMutableDictionary *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ all = [NSMutableDictionary dictionary]; });
    @synchronized (all) {
        NSRegularExpression *r = all[pattern];
        if (!r) all[pattern] = r = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
        return r;
    }
}
static NSTextCheckingResult *sovFirst(NSString *pattern, NSString *s) { return s ? [sovRegex(pattern) firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] : nil; }
static NSString *sovGroup(NSTextCheckingResult *m, NSUInteger i, NSString *s) { NSRange r = [m rangeAtIndex:i]; return r.location == NSNotFound ? nil : [s substringWithRange:r]; }
static NSString *sovTrim(NSString *s) { return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }

#define NUM @"(?:\\d+\\s+\\d\\s?/\\s?\\d|\\d+\\s?/\\s?\\d+|\\d+(?:[.,]\\d+)?\\s?[\\u00BC-\\u00BE\\u2150-\\u215E]?|[\\u00BC-\\u00BE\\u2150-\\u215E])"
#define ONES @"(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty)"
// How much: "2", "1 1/2", "2-3", "two and a half", "half a", "a couple of", "a".
static NSString *const kMuch = @"(?:" NUM @"(?:\\s?(?:-|\\u2013|to|or)\\s?" NUM @")?(?:\\s+and\\s+a\\s+half)?|" ONES @"(?:\\s+(?:to|or)\\s+" ONES @")?(?:\\s+and\\s+an?\\s+(?:half|quarter|third))?|"
    @"(?:a\\s+)?half(?:\\s+of)?(?:\\s+an?)?|(?:a\\s+|one\\s+)?quarter(?:\\s+of)?(?:\\s+an?)?|three\\s+quarters(?:\\s+of)?(?:\\s+an?)?|(?:a|one|two)\\s+thirds?(?:\\s+of)?(?:\\s+an?)?|a\\s+couple(?:\\s+of)?|(?:a|half\\s+a|one)\\s+dozen|another|an?)";
// Measures that are hardly used for anything but food and drink, or not in this company.
static NSString *const kMeasure = @"cups?|tablespoons?|tbsps?|tbs|teaspoons?|tsps?|grams?|grammes?|kilos?|kilograms?|millilit(?:er|re)s?|lit(?:er|re)s?|ounces?|oz|pounds?|lbs?|cloves?";
static NSString *const kShort = @"g|gr|kg|ml|cl|l";                  // only right after a figure
static NSString *const kHolder = @"cans?|tins?|sticks?|pinch(?:es)?|dash(?:es)?|splash(?:es)?|handfuls?|slices?|bunch(?:es)?|sprigs?|stalks?|packets?|packs?|jars?|scoops?|knobs?|drizzles?|sheets?|cubes?|heads?";   // only with "of", unless written
static NSString *const kCounted = @"eggs?|egg\\s+(?:yolks?|whites?)|onions?|shallots?|(?:sweet\\s+)?potato(?:es)?|tomato(?:es)?|carrots?|lemons?|limes?|bananas?|avocados?|apples?|(?:bell\\s+)?peppers?|jalape(?:n|\\u00F1)os?|chicken\\s+(?:breasts?|thighs?)|zucchinis?|courgettes?|cucumbers?|tortillas?|scallions?|sausages?|bay\\s+lea(?:f|ves)|garlic\\s+cloves?";
static NSString *const kLooks = @"(?:(?:extra\\s+)?large|big|medium|small|ripe|whole|red|green|yellow|white|boneless|skinless|fresh|heaped|heaping|level|generous|full|good|packed|frozen|roma|diced|chopped|minced|sliced)";

// "a 14 ounce can of": the size comes between the number and the thing.
static NSString *const kSize = @"(?:\\d+(?:[.,]\\d+)?|" ONES @")\\s*-?\\s*(?:ounces?|oz|grams?|g|ml|pounds?|lbs?|lit(?:er|re)s?)";
static NSString *const kSized = @"cans?|tins?|jars?|bags?|box(?:es)?|packs?|packages?|packets?|blocks?|bottles?|tubs?|cartons?";

// Where a name ends.
static BOOL sovStops(NSString *word) {
    static NSSet *stops;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ stops = [NSSet setWithArray:[@"and or then to in into with for on onto over until till that that's which so i i'm i'll you you're we we're we'll it it's its is are was were be now just but if because at from about per as plus "
        "mix add stir whisk fold pour cook bake fry chop shake strain blend drained rinsed put place let get give take make while when where next also this these those the a an my your our goes go going like right here there okay ok um uh er each every day week not no don't do does did will would "
        "can could should have has had they he she him her them me us all some more too very really maybe well first second finally after before again out up down off through until instead one two three four five six half" componentsSeparatedByString:@" "]]; });
    return [stops containsObject:word.lowercaseString];
}
// Up to four words from here on. nil if there is no name.
static NSString *sovName(NSString *s, NSUInteger from) {
    NSString *rest = [s substringFromIndex:from];
    NSTextCheckingResult *skip = sovFirst(@"^\\s*(?:of\\s+)?(?:(?:the|your|my|this|that|some|our)\\s+)?", rest);
    rest = [rest substringFromIndex:NSMaxRange(skip.range)];
    NSString *clause = sovGroup(sovFirst(@"^([^,.;:!?()\\n\\u2022\\u2013\\u2014+*]*)", rest), 1, rest);
    NSMutableArray *name = [NSMutableArray array];
    for (NSString *w in [clause componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (!w.length) continue;
        if (name.count == 4 || sovStops(w) || !sovFirst(@"^[\\p{L}%][\\p{L}'%/-]*$", w)) break;
        [name addObject:w];
    }
    NSString *all = [name componentsJoinedByString:@" "];
    // What a portion contains is not what goes into it.
    if (all.length < 3 || sovFirst(@"^(?:net\\s+|total\\s+|of\\s+)?(?:proteins?|carbs?|carbohydrates?|fats?|fib(?:er|re)|calories|sodium|time|each|heat)$", all)) return nil;
    return all;
}

static NSString *sovFigure(NSString *much) {
    much = [[sovTrim(much).lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet] componentsJoinedByString:@" "];
    static NSArray *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = @[@"one", @"two", @"three", @"four", @"five", @"six", @"seven", @"eight", @"nine", @"ten", @"eleven", @"twelve"]; });
    for (NSArray *p in @[@[@"^half a dozen$", @"6"], @[@"^(?:a|one) dozen$", @"12"], @[@"^another$", @"1"], @[@"^(?:a )?half\\b.*", @"1/2"], @[@"^(?:a |one )?quarter\\b.*", @"1/4"], @[@"^three quarters\\b.*", @"3/4"], @[@"^(?:a|one) third\\b.*", @"1/3"], @[@"^two thirds\\b.*", @"2/3"],
                         @[@"^a couple\\b.*", @"2"], @[@"^an?$", @"1"], @[@" and an? half$", @" 1/2"], @[@" and an? quarter$", @" 1/4"], @[@" and an? third$", @" 1/3"]]) {
        much = [sovRegex(p[0]) stringByReplacingMatchesInString:much options:0 range:NSMakeRange(0, much.length) withTemplate:p[1]];
    }
    for (NSUInteger i = 0; i < names.count; i++) {
        much = [sovRegex([NSString stringWithFormat:@"\\b%@\\b", names[i]]) stringByReplacingMatchesInString:much options:0 range:NSMakeRange(0, much.length) withTemplate:@(i + 1).stringValue];
    }
    return much;
}

// Most of what recipes are made of. Not to name an ingredient, only to know a kitchen from a workshop.
static BOOL sovIsFood(NSString *s) {
    return sovFirst(@"\\b(flour|sugar|butter|oil|salt|pepper|garlic|onion|shallot|scallion|egg|yolk|milk|cream|cheese|parmesan|mozzarella|cheddar|feta|yogh?urt|chicken|beef|pork|lamb|turkey|bacon|sausage|steak|mince|fish|salmon|tuna|shrimp|prawn|tofu|"
        @"rice|pasta|spaghetti|noodle|macaroni|bread|breadcrumb|panko|tortilla|oat|oatmeal|quinoa|lentil|bean|chickpea|corn|cornstarch|starch|pea|potato|tomato|carrot|celery|spinach|kale|broccoli|cauliflower|cabbage|lettuce|mushroom|zucchini|courgette|cucumber|eggplant|aubergine|avocado|"
        @"lemon|lime|orange|apple|banana|berry|berries|blueberries|strawberries|raspberries|mango|pineapple|date|raisin|coconut|soy|sauce|vinegar|ketchup|mustard|mayo|mayonnaise|sriracha|stock|broth|bouillon|water|ice|wine|vodka|gin|rum|tequila|vermouth|bourbon|whisky|whiskey|syrup|honey|maple|molasses|juice|coffee|espresso|tea|matcha|"
        @"yeast|starter|baking\\s+(?:powder|soda)|vanilla|cinnamon|nutmeg|cocoa|chocolate|chips|paprika|cumin|turmeric|curry|coriander|cilantro|parsley|basil|oregano|thyme|rosemary|dill|mint|ginger|chil(?:i|li|e)|jalape(?:n|\\u00F1)o|cayenne|masala|seasoning|spice|sesame|tahini|"
        @"peanut|almond|walnut|pecan|cashew|pistachio|ghee|lard|gelatin|protein\\s+powder|granola|zest|miso|gochujang|triple\\s+sec|bitters|cream\\s+cheese|breast|thigh)(?:s|es)?\\b", s) != nil;
}
// Said while something is being made.
static NSString *const kDoing = @"\\b(?:add(?:ing)?|put(?:ting)?|pour(?:ing)?|mix(?:ing)?|stir(?:ring)?|combine|whisk|blend|shake|knead|need|you\\s+want|use|using|take|start(?:ing)?\\s+with|toss|throw|top\\s+(?:it\\s+)?with|goes|going\\s+in|followed\\s+by|feed|then\\s+(?:a|an|one|two|three|\\d))\\b";

// Everything named with an amount, in order, but only where it goes into something: near a
// word like "add", or in a row with one that is. A caption may just list them.
// written: a caption, where "1 can beans" is one.
static NSArray<NSString *> *sovAmounts(NSString *text, BOOL written) {
    if (!text.length) return @[];
    NSString *sized = [NSString stringWithFormat:@"(?<![\\p{L}\\d$\\u00A3\\u20AC./])(?:(%@)\\s+)?(%@)\\.?\\s+(%@)\\b(?:\\s+of\\b)?", kMuch, kSize, kSized];
    NSString *measured = [NSString stringWithFormat:@"(?<![\\p{L}\\d$\\u00A3\\u20AC./])(?:(%@)\\s*-?\\s*(?:%@\\s+)?(%@|%@)|(%@)\\s?(%@))\\b\\.?(\\s+and\\s+a\\s+half)?(\\s+of\\b)?", kMuch, kLooks, kMeasure, kHolder, NUM, kShort];
    NSString *counted = [NSString stringWithFormat:@"(?<![\\p{L}\\d$\\u00A3\\u20AC./])(%@)\\s+((?:%@\\s+){0,2}(?:%@))\\b", kMuch, kLooks, kCounted];
    NSMutableArray<NSArray *> *found = [NSMutableArray array];      // @[place, words, key]
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (NSTextCheckingResult *m in [sovRegex(sized) matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSString *name = sovName(text, NSMaxRange(m.range));
        if (!name) continue;
        NSString *line = [NSString stringWithFormat:@"%@ %@ %@ %@", sovFigure(sovGroup(m, 1, text) ?: @"a"), sovFigure(sovGroup(m, 2, text)), sovGroup(m, 3, text), name];
        [found addObject:@[@(m.range.location), line, line.lowercaseString, @(NSMaxRange(m.range) + name.length)]];
        [used addIndexesInRange:m.range];
    }
    for (NSTextCheckingResult *m in [sovRegex(measured) matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        if ([used intersectsIndexesInRange:m.range]) continue;
        NSString *much = sovGroup(m, 1, text) ?: sovGroup(m, 3, text), *unit = sovGroup(m, 2, text) ?: sovGroup(m, 4, text);
        BOOL holder = sovFirst([NSString stringWithFormat:@"^(?:%@)$", kHolder], unit) != nil, of = sovGroup(m, 6, text) != nil;
        if (holder && !of && !(written && sovFirst(@"^\\s*[\\d\\u00BC-\\u00BE]", much))) continue;
        NSString *name = sovName(text, NSMaxRange(m.range));
        if (!name) continue;
        NSString *figure = sovFigure(much);
        if (sovGroup(m, 5, text)) figure = [figure stringByAppendingString:@" 1/2"];     // "a cup and a half"
        BOOL tight = sovGroup(m, 4, text) && ![[text substringWithRange:m.range] containsString:@" "];
        [found addObject:@[@(m.range.location), [NSString stringWithFormat:tight ? @"%@%@ %@" : @"%@ %@ %@", figure, unit, name], [NSString stringWithFormat:@"%@ %@ %@", figure, unit, name].lowercaseString, @(NSMaxRange(m.range) + name.length)]];
        [used addIndexesInRange:m.range];
    }
    for (NSTextCheckingResult *m in [sovRegex(counted) matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        if ([used intersectsIndexesInRange:m.range]) continue;
        NSString *line = [NSString stringWithFormat:@"%@ %@", sovFigure(sovGroup(m, 1, text)), sovGroup(m, 2, text)];
        [found addObject:@[@(m.range.location), line, line.lowercaseString, @(NSMaxRange(m.range))]];
    }
    [found sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
    NSMutableIndexSet *sure = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0, j; i < found.count; i = j) {
        // A row: each named shortly after the one before.
        for (j = i + 1; j < found.count && [found[j][0] integerValue] - [found[j - 1][3] integerValue] < 45; j++);
        NSUInteger from = [found[i][0] unsignedIntegerValue], to = MIN(text.length, [found[j - 1][3] unsignedIntegerValue] + 40);
        from -= MIN(from, 70);
        if ((written && j - i >= 3) || sovFirst(kDoing, [text substringWithRange:NSMakeRange(from, to - from)])) [sure addIndexesInRange:NSMakeRange(i, j - i)];
    }
    if (sure.count < 3) return @[];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *known = [NSMutableSet set];
    __block NSUInteger food = 0;
    [found enumerateObjectsUsingBlock:^(NSArray *f, NSUInteger i, BOOL *stop) {
        BOOL eaten = sovIsFood(f[1]);
        if ([known containsObject:f[2]] || !(eaten || [sure containsIndex:i])) return;     // said again, or something else
        [known addObject:f[2]];
        [out addObject:f[1]];
        food += eaten;
    }];
    return food >= out.count * 0.6 ? out : @[];
}

// Two different words from a kitchen, at least.
static BOOL sovCooking(NSString *text) {
    NSMutableSet *words = [NSMutableSet set];
    for (NSTextCheckingResult *m in [sovRegex(@"\\b(recipe|ingredients|oven|bak(?:e|ing)|preheat|skillet|saucepan|frying|pan|pot|stir|whisk|simmer|boil|fry|saut[e\\u00E9]|chop|dic(?:e|ed)|minced?|season(?:ing)?|marinate|dough|batter|garnish|grill|roast|blender|knead|cook(?:ing)?|air\\s*fryer|microwave|toast|fridge|serve|shake|strain|cocktail|blend|sear|drain|pour|melt(?:ed)?|whipped|rinse|bowl|broiler|griddle|sheet\\s+(?:pan|tray))\\b")
                                          matchesInString:text options:0 range:NSMakeRange(0, text.length)]) [words addObject:[text substringWithRange:m.range].lowercaseString];
    return words.count >= 2;
}

// The maker's own list: what stands under "Ingredients", a line or a comma each.
static NSArray<NSString *> *sovList(NSString *caption) {
    NSTextCheckingResult *head = sovFirst(@"(?:^|[\\n.!?\\p{So}])[^\\p{L}\\n]*((?:the\\s+)?(?:ingredients?(?:\\s+list)?|ingredientes|ingr[e\\u00E9]dients|ingredienti|ingredi[e\\u00EB]nten|zutaten))\\b([^:\\n\\d]{0,40}:|[^\\p{L}\\n\\d]*\\n|\\s*-)", caption);
    if (!head) return nil;
    NSString *rest = [caption substringFromIndex:NSMaxRange(head.range)];
    NSTextCheckingResult *end = sovFirst(@"(?:^|[\\n.!?;,\\p{So}]|\\s-)[^\\p{L}\\n\\d]*(?:method|instructions?|directions?|steps?\\b|step\\s*1|how\\s+to|preparation|procedure|to\\s+make|what\\s+to\\s+do|recipe|zubereitung|preparaci[o\\u00F3]n|enjoy|1\\s?[.)]\\s)", rest);
    if (end) rest = [rest substringToIndex:end.range.location];
    rest = [sovRegex(@"#\\S+") stringByReplacingMatchesInString:rest options:0 range:NSMakeRange(0, rest.length) withTemplate:@""];
    rest = sovTrim(rest);
    BOOL lines = [rest containsString:@"\n"];
    NSArray *pieces;
    if (lines) pieces = [rest componentsSeparatedByString:@"\n"];
    else {
        // In one line. A comma in brackets, or in a figure, does not end an ingredient.
        NSString *marked = [sovRegex(@"[,;\\u2022](?![^(]*\\))(?!\\d)|\\s[-*\\u2013]\\s") stringByReplacingMatchesInString:rest options:0 range:NSMakeRange(0, rest.length) withTemplate:@"\n"];
        pieces = [marked componentsSeparatedByString:@"\n"];
    }
    NSMutableArray *out = [NSMutableArray array];
    NSUInteger real = 0, empty = 0;
    for (NSString *p in pieces) {
        NSString *s = [sovRegex(@"^[^\\p{L}\\d\\u00BC-\\u00BE\\u2150-\\u215E]+|[\\s,;]+$") stringByReplacingMatchesInString:p options:0 range:NSMakeRange(0, p.length) withTemplate:@""];
        if (!s.length) { empty++; if (empty > 1 && real > 1) break; continue; }
        empty = 0;
        if (s.length > 70 || [s componentsSeparatedByString:@" "].count > 11) {   // a sentence: the list is over, or it never was one
            if (lines && real > 1) break;
            return nil;
        }
        [out addObject:s];
        if (![s hasSuffix:@":"]) real++;
        if (real == 40) break;
    }
    while ([out.lastObject hasSuffix:@":"]) [out removeLastObject];
    // "Ingredients: patience and love"
    NSUInteger sure = 0;
    for (NSString *s in out) sure += ![s hasSuffix:@":"] && (sovFirst(@"[\\d\\u00BC-\\u00BE\\u2150-\\u215E]", s) || sovIsFood(s));
    return real >= 2 && sure * 2 >= real ? out : nil;
}

@implementation SovIngredients
@end

SovIngredients *sovIngredients(NSString *caption, NSString *said) {
    caption = [caption stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] ?: @"";
    said = [said stringByReplacingOccurrencesOfString:@"\n" withString:@" "] ?: @"";
    SovIngredients *me = [SovIngredients new];
    me.list = sovList(caption);
    me.listed = me.list != nil;
    if (me.list) return me;
    if (!sovCooking([NSString stringWithFormat:@"%@ %@", caption, said])) return nil;
    NSArray *written = sovAmounts(caption, YES), *spoken = sovAmounts(said, NO);
    me.list = written.count >= 3 && written.count >= spoken.count ? written : spoken;
    return me.list.count >= 3 ? me : nil;                            // two could be anything
}

#pragma mark - The note

@implementation SovNote {
    BOOL _read;
    SovIngredients *_ingredients;
}

+ (BOOL)isOn { return [SovereignManager on:kNote]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kNote: @YES}];
    [SovereignRegistry addSection:@"Turn a video into a note" rows:@[
        @{@"key": kNote, @"title": @"Make a note of a video", @"yours": @YES, @"keep": @YES, @"needs": @"sov_spoken",
          @"detail": @"Under What was said, you can copy or share the caption, the words and the link. If it\u2019s a recipe, the ingredients are at the top."},
    ]];
}

// The caption the way it was written. TikTok sends the lines apart, as a JSON list, when
// there is more than one; descriptionString has them all in one.
static NSString *sovCaption(id model) {
    NSData *d = [sovString(model, @"lineBreakCaptionJSONString") dataUsingEncoding:NSUTF8StringEncoding];
    id lines = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if ([lines isKindOfClass:[NSArray class]]) {
        NSArray *text = [lines filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id x, id _) { return [x isKindOfClass:[NSString class]]; }]];
        NSString *all = sovTrim([text componentsJoinedByString:@"\n"]);
        if (all.length) return all;
    }
    return sovString(model, @"descriptionString");
}

static NSString *sovLink(NSString *handle, NSString *item, BOOL photo) {
    return handle.length && item.length ? [NSString stringWithFormat:@"https://www.tiktok.com/@%@/%@/%@", handle, photo ? @"photo" : @"video", item] : nil;
}

+ (instancetype)noteFor:(id)model lines:(NSArray<SovSaidLine *> *)lines {
    SovNote *n = [self new];
    n.caption = sovCaption(model);
    n.handle = sovString(sovValue(model, @"author"), @"customID");
    n.link = sovLink(n.handle, sovString(model, @"itemID"), sovValue(model, @"photoAlbum") != nil);
    n.lines = lines;
    return n;
}

+ (void)noteForItem:(NSString *)item lines:(NSArray<SovSaidLine *> *)lines then:(void (^)(SovNote *))done {
    [SovereignSpoken.shared.journal ask:@"SELECT caption, handle, photo FROM video WHERE item=?" with:@[item ?: @""] then:^(NSArray<NSArray *> *rows) {
        NSString *(^text)(NSUInteger) = ^NSString *(NSUInteger i) { id v = rows.count ? rows[0][i] : nil; return [v isKindOfClass:[NSString class]] && [v length] ? v : nil; };
        SovNote *n = [self new];
        n.caption = text(0);
        n.handle = text(1);
        n.link = sovLink(n.handle, item, rows.count && [rows[0][2] isKindOfClass:[NSNumber class]] && [rows[0][2] boolValue]);
        n.lines = lines;
        done(n);
    }];
}

- (SovIngredients *)ingredients {
    if (!_read) _ingredients = sovIngredients(self.caption, [[self.lines valueForKey:@"text"] componentsJoinedByString:@"\n"]);
    _read = YES;
    return _ingredients;
}

// Without the hashtags at its end.
- (NSString *)p_caption {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *l in [self.caption componentsSeparatedByString:@"\n"]) {
        NSString *s = sovTrim([sovRegex(@"(?:\\s*#[^\\s#]+)+\\s*$") stringByReplacingMatchesInString:l options:0 range:NSMakeRange(0, l.length) withTemplate:@""]);
        if (s.length || (out.count && [out.lastObject length])) [out addObject:s];      // never two empty lines
    }
    return sovTrim([out componentsJoinedByString:@"\n"]);
}

- (NSString *)title {
    NSString *line = [[self p_caption] componentsSeparatedByString:@"\n"].firstObject;
    NSTextCheckingResult *end = sovFirst(@"[.!?]+(?:\\s|$)", line);
    if (end && end.range.location >= 8) line = [line substringToIndex:NSMaxRange(end.range)];
    line = sovTrim(line);
    if ([line hasSuffix:@"."]) line = [line substringToIndex:line.length - 1];
    if (line.length > 70) {
        NSUInteger cut = [line rangeOfString:@" " options:NSBackwardsSearch range:NSMakeRange(0, 68)].location;
        line = [[line substringToIndex:cut == NSNotFound || cut < 30 ? [line rangeOfComposedCharacterSequenceAtIndex:66].location : cut] stringByAppendingString:@"\u2026"];
    }
    return line.length ? line : self.handle ? [@"A video by @" stringByAppendingString:self.handle] : @"A video";
}

// Captions are short lines. A paragraph ends at a pause, or at the end of a sentence once it is long enough.
- (NSString *)p_words {
    NSMutableString *all = [NSMutableString string];
    NSUInteger length = 0;
    SovSaidLine *before = nil;
    for (SovSaidLine *l in self.lines) {
        if (before) {
            BOOL pause = before.end > 0 && l.start - before.end >= 2;
            BOOL ended = sovFirst(@"[.!?\\u2026\\u3002\\uFF01\\uFF1F\\u0964][\"')\\]]*$", before.text) != nil;
            BOOL new = (length > 80 && pause) || (length > 280 && ended) || length > 700;
            [all appendString:new ? @"\n\n" : @" "];
            if (new) length = 0;
        }
        [all appendString:l.text];
        length += l.text.length + 1;
        before = l;
    }
    return all;
}

- (BOOL)empty { return ![self p_caption].length && !self.lines.count; }

- (NSArray<NSArray<NSString *> *> *)parts {
    NSMutableArray *out = [NSMutableArray array], *from = [NSMutableArray array];
    NSString *title = self.title, *caption = [self p_caption], *words = [self p_words];
    if (self.handle && ![title containsString:self.handle]) [from addObject:[@"By @" stringByAppendingString:self.handle]];
    if (self.link) [from addObject:self.link];
    [out addObject:@[title, [from componentsJoinedByString:@"\n"]]];
    SovIngredients *in = self.ingredients;
    if (in) {
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *i in in.list) [list addObject:[i hasSuffix:@":"] ? i : [@"- " stringByAppendingString:i]];
        [out addObject:@[in.listed ? @"Ingredients" : @"Ingredients with amounts", [list componentsJoinedByString:@"\n"]]];
    }
    NSString *bare = [caption hasSuffix:@"."] ? [caption substringToIndex:caption.length - 1] : caption;
    if (caption.length && ![bare isEqualToString:title]) [out addObject:@[@"Caption", caption]];
    if (words.length) [out addObject:@[@"What was said", words]];
    return out;
}

- (NSString *)text {
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray<NSString *> *p in self.parts) [out addObject:p[1].length ? [NSString stringWithFormat:@"%@\n%@", p[0], p[1]] : p[0]];
    return [out componentsJoinedByString:@"\n\n"];
}
@end

#pragma mark - The screen

// The text for whatever takes it, and the title for a mail or a file.
@interface SovNoteItem : NSObject <UIActivityItemSource>
@property (nonatomic, copy) NSString *text, *title;
@end
@implementation SovNoteItem
- (id)activityViewControllerPlaceholderItem:(UIActivityViewController *)c { return self.text; }
- (id)activityViewController:(UIActivityViewController *)c itemForActivityType:(UIActivityType)t { return self.text; }
- (NSString *)activityViewController:(UIActivityViewController *)c subjectForActivityType:(UIActivityType)t { return self.title; }
@end

@implementation SovNoteScreen {
    SovNote *_note;
    UITextView *_view;
    UIButton *_copy, *_share;
}
- (instancetype)initWithNote:(SovNote *)note {
    if ((self = [super initWithNibName:nil bundle:nil])) _note = note;
    return self;
}

- (UIButton *)p_button:(NSString *)title symbol:(NSString *)symbol filled:(BOOL)filled action:(SEL)action {
    UIButtonConfiguration *c = filled ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.title = title;
    c.image = [UIImage systemImageNamed:symbol];
    c.imagePadding = 7;
    c.buttonSize = UIButtonConfigurationSizeLarge;
    c.titleLineBreakMode = NSLineBreakByTruncatingTail;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    b.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _note.ingredients ? @"Recipe" : @"Note";
    self.view.backgroundColor = UIColor.clearColor;               // the sheet has its own
    _view = [UITextView new];
    _view.editable = NO;
    _view.backgroundColor = UIColor.clearColor;
    _view.alwaysBounceVertical = YES;
    _view.dataDetectorTypes = UIDataDetectorTypeNone;             // a tap on the link would leave the sheet for this very video
    _view.textContainerInset = UIEdgeInsetsMake(12, 16, 16, 16);
    _copy = [self p_button:@"Copy" symbol:@"doc.on.doc" filled:NO action:@selector(p_copy)];
    _share = [self p_button:@"Share" symbol:@"square.and.arrow.up" filled:YES action:@selector(p_share)];
    _share.accessibilityHint = @"You can save the note to the Notes app";
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_copy, _share]];
    row.spacing = 12;
    row.distribution = UIStackViewDistributionFillEqually;
    for (UIView *v in @[_view, row]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:v];
    }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_view.topAnchor constraintEqualToAnchor:self.view.topAnchor], [_view.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_view.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor], [_view.bottomAnchor constraintEqualToAnchor:row.topAnchor constant:-8],
        [row.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20], [row.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
        [row.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
    ]];
    [self p_draw];
    [self p_offerTranslation];
}

// The caption and the words, in yours.
- (void)p_offerTranslation {
    SovNote *was = _note;
    NSArray *caption = was.caption.length ? [was.caption componentsSeparatedByString:@"\n"] : @[];
    SovTranslateItem *b = [SovTranslateItem itemFor:[caption arrayByAddingObjectsFromArray:[was.lines valueForKey:@"text"] ?: @[]]];
    __weak SovNoteScreen *weak = self;
    b.onChange = ^(NSArray<NSString *> *now) {
        SovNoteScreen *me = weak;
        if (!me) return;
        SovNote *n = [SovNote new];
        n.handle = was.handle; n.link = was.link;
        n.caption = caption.count ? [[now subarrayWithRange:NSMakeRange(0, caption.count)] componentsJoinedByString:@"\n"] : nil;
        NSMutableArray *lines = [NSMutableArray array];
        for (NSUInteger i = 0; i < was.lines.count; i++) [lines addObject:[SovSaidLine at:was.lines[i].start text:now[caption.count + i]]];
        n.lines = lines;
        me->_note = [now isEqual:[caption arrayByAddingObjectsFromArray:[was.lines valueForKey:@"text"] ?: @[]]] ? was : n;
        [me p_draw];
    };
    self.navigationItem.rightBarButtonItem = b;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old {
    [super traitCollectionDidChange:old];
    if (![old.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) [self p_draw];
}

- (void)p_draw {
    NSMutableAttributedString *all = [NSMutableAttributedString new];
    UITraitCollection *size = self.traitCollection;
    UIFont *(^font)(UIFontTextStyle, BOOL) = ^UIFont *(UIFontTextStyle style, BOOL bold) {
        UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style compatibleWithTraitCollection:size];
        return [UIFont fontWithDescriptor:bold ? [d fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] ?: d : d size:0];
    };
    void (^add)(NSString *, UIFont *, UIColor *, CGFloat, CGFloat) = ^(NSString *text, UIFont *f, UIColor *color, CGFloat before, CGFloat hang) {
        NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
        p.paragraphSpacingBefore = before;
        p.headIndent = hang;
        p.lineSpacing = 2;
        if (hang) p.tabStops = @[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentNatural location:hang options:@{}]];
        [all appendAttributedString:[[NSAttributedString alloc] initWithString:[text stringByAppendingString:@"\n"] attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: p}]];
    };
    BOOL first = YES;
    for (NSArray<NSString *> *p in _note.parts) {
        add(p[0], font(first ? UIFontTextStyleTitle2 : UIFontTextStyleHeadline, YES), UIColor.labelColor, first ? 0 : 20, 0);
        for (NSString *line in [p[1] componentsSeparatedByString:@"\n"]) {
            if (!line.length) continue;
            BOOL item = !first && [line hasPrefix:@"- "] && ![p[0] isEqual:@"Caption"];
            add(item ? [@"\u2022\t" stringByAppendingString:[line substringFromIndex:2]] : line, font(first ? UIFontTextStyleSubheadline : UIFontTextStyleBody, NO),
                first ? UIColor.secondaryLabelColor : UIColor.labelColor, first ? 2 : item ? 4 : 7, item ? 18 : 0);
        }
        first = NO;
    }
    _view.attributedText = all;
}

- (void)p_copy {
    UIPasteboard.generalPasteboard.string = _note.text;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Copied");
    void (^say)(NSString *, NSString *) = ^(NSString *title, NSString *symbol) {
        UIButtonConfiguration *c = self->_copy.configuration;
        c.title = title;
        c.image = [UIImage systemImageNamed:symbol];
        self->_copy.configuration = c;
    };
    say(@"Copied", @"checkmark");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ say(@"Copy", @"doc.on.doc"); });
}

- (void)p_share {
    SovNoteItem *item = [SovNoteItem new];
    item.text = _note.text;
    item.title = _note.title;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[item] applicationActivities:nil];
    share.popoverPresentationController.sourceView = _share;
    share.popoverPresentationController.sourceRect = _share.bounds;
    [self presentViewController:share animated:YES completion:nil];
}
@end
