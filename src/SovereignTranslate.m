#import "SovereignTranslate.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignPoint.h"
#import "SovereignHUD.h"
#import <NaturalLanguage/NaturalLanguage.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kTranslate = @"sov_translate";

@protocol SovTranslator
+ (void)translate:(NSArray<NSString *> *)texts from:(NSArray<NSString *> *)from to:(NSString *)to done:(void (^)(NSInteger i, NSString *text, NSString *why))done;
@end

@implementation SovereignTranslate

static void (^_translator)(NSString *, NSString *, NSString *, void (^)(NSString *, NSString *));
static NSDictionary *_abilities;
+ (void (^)(NSString *, NSString *, NSString *, void (^)(NSString *, NSString *)))translator { return _translator; }
+ (void)setTranslator:(void (^)(NSString *, NSString *, NSString *, void (^)(NSString *, NSString *)))t { _translator = [t copy]; }
+ (NSDictionary *)abilities { @synchronized (self) { return _abilities; } }
+ (void)setAbilities:(NSDictionary *)a { @synchronized (self) { _abilities = [a copy]; } }

+ (BOOL)on { return [SovereignManager on:kTranslate]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kTranslate: @YES}];
    [SovereignRegistry addSection:@"Comments in other languages" rows:@[
        @{@"key": kTranslate, @"title": @"Translate on this iPhone", @"detail": @"Adds a Translate button under comments in languages you don\u2019t read, and in What was said. Your iPhone does the translating. If it can\u2019t, TikTok does.",
          @"was": @"translation language see translation foreign spanish caption"},
    ]];
    // Known before anybody can open the comments: the first video has to be there first.
    __block id once = [NSNotificationCenter.defaultCenter addObserverForName:SovVideoShownNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        if (once) [NSNotificationCenter.defaultCenter removeObserver:once];
        once = nil;
        [self look];
    }];
    // You may have added a language in the meantime.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { if (self.abilities) [self look]; }];
}

#pragma mark - Which language

static NSString *sovBase(NSString *code) { return [[code componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]].firstObject lowercaseString]; }

// What the translator has. zh is two for it, and one for a reader.
static NSArray<NSString *> *sovKnown(void) {
    return @[@"es", @"pt", @"de", @"fr", @"it", @"id", @"hi", @"ja", @"ko", @"zh-Hans", @"zh-Hant", @"ar", @"ru", @"tr", @"vi", @"nl", @"pl", @"th", @"uk", @"sv", @"da", @"nb", @"fi", @"he", @"ms", @"en"];
}

+ (NSString *)target {
    Class cls = NSClassFromString(@"TTKCommentModelUtil");            // +targetLanguageCode  @16@0:8
    SEL sel = NSSelectorFromString(@"targetLanguageCode");
    id t = [cls respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(cls, sel) : nil;
    return [t isKindOfClass:[NSString class]] && [t length] ? t : NSLocale.preferredLanguages.firstObject ?: @"en";
}

// Also what you told TikTok not to translate.
static BOOL sovReads(NSString *language) {
    NSString *base = sovBase(language);
    Class cls = NSClassFromString(@"TTKCommentModelUtil");            // +doNotTranslateLanguageCodes  @16@0:8, a set
    SEL sel = NSSelectorFromString(@"doNotTranslateLanguageCodes");
    id not = [cls respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(cls, sel) : nil;
    if ([not isKindOfClass:[NSSet class]]) for (id l in not) if ([l isKindOfClass:[NSString class]] && [sovBase(l) isEqual:base]) return YES;
    for (NSString *l in NSLocale.preferredLanguages) if ([sovBase(l) isEqual:base]) return YES;
    return [sovBase([SovereignTranslate target]) isEqual:base];
}

+ (NSString *)nameOf:(NSString *)language {
    return [[NSLocale currentLocale] localizedStringForLanguageCode:sovBase(language)] ?: language;
}

static NSRegularExpression *sovRegex(NSString *p) { return [NSRegularExpression regularExpressionWithPattern:p options:NSRegularExpressionCaseInsensitive error:NULL]; }

// Only the words. A name, a link and "jajaja" say nothing about the language, and "muuuy" is "muy".
static NSString *sovBare(NSString *text) {
    static NSRegularExpression *junk, *laugh, *run;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        junk = sovRegex(@"[@#\uFF20\uFF03]\\S+|https?://\\S+|www\\.\\S+|\\[[^\\[\\]\\s]{1,24}\\]|</?no_trans>");
        laugh = sovRegex(@"\\b(a?(ja|je|ji|ha|he|hi|hua|wk|xa|rs|ks|lo){2,}[a-z]?|k{2,}|w{3,}|x+d+|l+o+l+|l+m+f?a+o+|omg|pls|bro)\\b");
        run = sovRegex(@"(\\p{L})\\1{2,}");
    });
    NSString *s = text;
    for (NSRegularExpression *x in @[junk, laugh]) s = [x stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    s = [run stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    NSMutableCharacterSet *keep = [NSMutableCharacterSet letterCharacterSet];
    [keep addCharactersInString:@"'\u2019"];
    NSArray *words = [s componentsSeparatedByCharactersInSet:keep.invertedSet];
    return [[words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
}

// Hindi is mostly typed in Latin letters, and iOS takes that for Indonesian or Vietnamese. The
// words that hold a sentence together give it away; the weak ones mean something elsewhere too.
static BOOL sovHinglish(NSArray<NSString *> *words) {
    static NSSet *sure, *weak;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sure = [NSSet setWithArray:[@"hai hain nahi nahin nhi kya kyu kyun kyon bhai yaar toh mera meri mere mujhe mujhko tujhe tera teri tere tumhe tumhara aap aapka aapke aapki aapne apna apne apni karo karle karke karna karta karti karte raha rahi rahe gaya gayi gaye hoga hogi kaise kaisa kaun kahan yahan wahan bahut bohot bahot accha acha achha matlab wala wali wale kuch koi abhi aur dil ghar bhi samajh pehle phir lekin agar bolti bolta bola batao dekho dekha sundar maza mazaa chahiye liya diya kitna kitni itna sahi bilkul zindagi log hum tum woh yeh" componentsSeparatedByString:@" "]];
        weak = [NSSet setWithArray:[@"ko ki ka ke se ho hi na ye mai main par pe sab baat bas ek do aa ja le de" componentsSeparatedByString:@" "]];
    });
    NSUInteger s = 0, w = 0;
    for (NSString *x in words) { NSString *l = x.lowercaseString; if ([sure containsObject:l]) s++; else if ([weak containsObject:l]) w++; }
    return s >= 2 ? (s + w) * 10 >= words.count * 3 : s == 1 && w >= 1 && (s + w) * 2 >= words.count;
}

// The framework is loaded by hand, so that no list of frameworks has to know about it.
static NSDictionary<NSString *, NSNumber *> *sovGuess(NSString *text) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/Frameworks/NaturalLanguage.framework/NaturalLanguage", RTLD_LAZY);
        cls = NSClassFromString(@"NLLanguageRecognizer");
    });
    NLLanguageRecognizer *r = [cls new];
    [r processString:text];
    return [r languageHypothesesWithMaximum:60] ?: @{};
}

// Wrong is worse than nothing here: a button under "slayyy queen" would be silly.
+ (NSString *)languageOf:(NSString *)text {
    if (![text isKindOfClass:[NSString class]] || !text.length) return nil;
    NSString *bare = sovBare(text.length > 1200 ? [text substringToIndex:1200] : text);
    NSArray *words = [bare componentsSeparatedByString:@" "];
    __block NSUInteger letters = 0, latin = 0;
    [bare enumerateSubstringsInRange:NSMakeRange(0, bare.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *c, NSRange r, NSRange e, BOOL *stop) {
        unichar u = [c characterAtIndex:0];
        if (u == ' ') return;
        letters++;
        latin += u < 0x0250 || (u >= 0x1E00 && u < 0x1F00);
    }];
    if (letters < 2) return nil;
    BOOL other = latin * 2 < letters;
    if (!other && (words.count < 2 || letters < 8)) return nil;
    if (!other && sovHinglish(words)) return @"hi";

    NSDictionary<NSString *, NSNumber *> *guess = sovGuess(bare);
    NSString *best = [guess keysSortedByValueUsingSelector:@selector(compare:)].lastObject;
    if (!best) return nil;
    if ([best isEqual:@"mr"] && guess[@"hi"].doubleValue > 0.2) best = @"hi";       // the same letters, and short
    double sure = guess[best].doubleValue;
    double english = [best isEqual:@"en"] ? 0 : guess[@"en"].doubleValue;           // slang is always a bit of that
    if (!other && letters * 2 < words.count * (words.count < 5 ? 6 : 5)) return nil;   // "ts pmo sm icl", "do re mi fa so"
    double least = other ? 0.35 : words.count >= 6 ? 0.6 : words.count >= 3 ? 0.93 : 0.97;
    if (sure < least || (!other && english > 0.02)) return nil;
    return [sovKnown() containsObject:best] ? best : nil;
}

+ (NSString *)foreign:(NSString *)text {
    NSString *l = [self languageOf:text];
    return l && !sovReads(l) ? l : nil;
}

#pragma mark - What the phone can do

static Class<SovTranslator> sovPhone(void) {
    if (@available(iOS 26.0, *)) {} else return nil;
    [SovereignPoint canAsk];                                          // loads the library
    Class c = NSClassFromString(@"SovereignMind");
    return [c respondsToSelector:@selector(translate:from:to:done:)] ? (Class<SovTranslator>)c : nil;
}

+ (void)look {
    if (_translator || ![self on]) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *target = [self target];
        NSArray *known = sovKnown();
        NSMutableDictionary *can = [NSMutableDictionary dictionary];
        Class<SovTranslator> phone = sovPhone();
        if (!phone) { self.abilities = @{}; return; }
        [phone translate:@[] from:known to:target done:^(NSInteger i, NSString *how, NSString *why) {
            can[known[i]] = how;
            if (i + 1 < (NSInteger)known.count) return;
            self.abilities = can;
            [SovereignInspector log:[NSString stringWithFormat:@"translate: %lu languages into %@", (unsigned long)can.count, target]];
        }];
    });
}
+ (BOOL)can:(NSString *)language { return language && self.abilities[language] != nil; }

static NSString *const kHow = @"You translate what people write under videos into %@. Keep the tone, the emoji and every name as they are. Add nothing. Answer with the translation and nothing else.";

+ (void)p_one:(NSString *)text from:(NSString *)from to:(NSString *)to then:(void (^)(NSString *, NSString *))done {
    if (_translator) { _translator(text, from, to, done); return; }
    if ([self.abilities[from] isEqual:@"model"]) {
        NSString *name = [[NSLocale localeWithLocaleIdentifier:@"en"] localizedStringForLanguageCode:sovBase(to)] ?: @"English";
        [SovereignPoint ask:text instructions:[NSString stringWithFormat:kHow, name] then:done];
        return;
    }
    Class<SovTranslator> phone = sovPhone();
    if (!phone) { done(nil, @"phone"); return; }
    [phone translate:@[text] from:@[from] to:to done:^(NSInteger i, NSString *t, NSString *why) { done(t, why); }];
}

// Names, hashtags and TikTok's own emoji ([laughwithtears]) come out as they went in.
static NSString *sovKeepNames(NSString *was, NSString *now) {
    static NSRegularExpression *x;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ x = sovRegex(@"\\[[^\\[\\]\\s]{1,24}\\]|[@#][^\\s@#]+"); });
    NSArray<NSTextCheckingResult *> *a = [x matchesInString:was options:0 range:NSMakeRange(0, was.length)];
    if (!a.count) return now;
    // A bracket the translator put a space into is still one.
    NSArray<NSTextCheckingResult *> *b = [sovRegex(@"\\[[^\\[\\]]{1,40}\\]|[@#][^\\s@#]+") matchesInString:now options:0 range:NSMakeRange(0, now.length)];
    NSMutableString *out = [now mutableCopy];
    if (b.count == a.count) {
        for (NSInteger i = (NSInteger)a.count - 1; i >= 0; i--) [out replaceCharactersInRange:b[i].range withString:[was substringWithRange:a[i].range]];
    } else for (NSTextCheckingResult *m in a) {
        NSString *name = [was substringWithRange:m.range];
        if ([out rangeOfString:name].location == NSNotFound) [out appendFormat:@" %@", name];
    }
    return out;
}

+ (void)translate:(NSArray<NSString *> *)texts from:(NSArray<NSString *> *)languages to:(NSString *)target each:(void (^)(NSUInteger, NSString *))each then:(void (^)(NSString *))done {
    static NSCache *known;                                            // the note after "What was said" has the same lines
    static dispatch_once_t once;
    dispatch_once(&once, ^{ known = [NSCache new]; known.countLimit = 600; });
    __block NSUInteger worked = 0;
    __block void (^next)(NSUInteger);
    next = ^(NSUInteger i) {
        if (i == texts.count) {
            if (done) done(worked || !texts.count ? nil : @"Your iPhone couldn\u2019t translate this comment.");
            next = nil;
            return;
        }
        NSString *was = [[texts[i] stringByReplacingOccurrencesOfString:@"<no_trans>" withString:@""] stringByReplacingOccurrencesOfString:@"</no_trans>" withString:@""];
        if (!sovBare(was).length) {                                    // an empty line, or only hashtags
            if (each) each(i, was);
            if (next) next(i + 1);
            return;
        }
        NSString *key = [NSString stringWithFormat:@"%@ %@", target, was], *before = [known objectForKey:key];
        if (before) {
            worked++;
            if (each) each(i, before);
            if (next) next(i + 1);
            return;
        }
        [self p_one:was from:languages[i] to:target then:^(NSString *now, NSString *why) {
            now = [now stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (now.length) { worked++; now = sovKeepNames(was, now); [known setObject:now forKey:key]; }
            else [SovereignInspector log:[NSString stringWithFormat:@"translate: %@ %@", languages[i], why]];
            if (each) each(i, now.length ? now : was);
            if (next) next(i + 1);
        }];
    };
    next(0);
}

#pragma mark - TikTok's comments

static char kLanguage;

// Asked for every row, again and again. The words of a comment never change.
static NSString *sovLanguageOf(id comment) {
    NSString *l = objc_getAssociatedObject(comment, &kLanguage);
    if (!l) {
        l = [SovereignTranslate languageOf:sovString(comment, @"content")] ?: @"";
        objc_setAssociatedObject(comment, &kLanguage, l, OBJC_ASSOCIATION_RETAIN);
    }
    return l.length ? l : nil;
}

+ (BOOL)offers:(id)comment {
    if (!comment || ![self on] || !self.abilities.count) return NO;
    NSString *l = sovLanguageOf(comment);
    if (![self can:l] || sovReads(l)) return NO;
    return !sovBool(comment, @"isReplyWithVideo") && sovValue(comment, @"originAdInfo") == nil;
}

// Two newer tests have a button of their own in the row, or translate everything unasked.
//   +hidesLegacyInlineCTA  B16@0:8     -commentAutoTranslationDefaultEnabled  B16@0:8, of +[ABTestCodeGen TikTokCommentImpl]
+ (BOOL)draws {
    if (![self on]) return NO;
    BOOL (*ask)(id, SEL) = (BOOL (*)(id, SEL))objc_msgSend;
    Class tests = NSClassFromString(@"_TtC17TikTokCommentImpl43TTKCommentTranslationExperimentCapabilities"), all = NSClassFromString(@"ABTestCodeGen");
    SEL hides = NSSelectorFromString(@"hidesLegacyInlineCTA"), part = NSSelectorFromString(@"TikTokCommentImpl"), itself = NSSelectorFromString(@"commentAutoTranslationDefaultEnabled");
    if ([tests respondsToSelector:hides] && ask(tests, hides)) return NO;
    id mine = [all respondsToSelector:part] ? ((id (*)(id, SEL))objc_msgSend)(all, part) : nil;
    return !([mine respondsToSelector:itself] && ask(mine, itself));
}

static void sovSay(NSString *text) {
    UIWindow *window = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) window = w;
    }
    if (!window) return;
    [[SovHUD in:window text:text] goAfter:2.5];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}

// The one TikTok's list wants back: AWEContentTranslationModel.
static id sovContent(id comment, NSString *was, NSString *now, NSString *language) {
    id m = [NSClassFromString(@"AWEContentTranslationModel") new];
    @try {
        [m setValue:sovString(comment, @"commentID") forKey:@"contentID"];
        [m setValue:was forKey:@"originalContent"];
        [m setValue:now forKey:@"translatedContent"];
        [m setValue:language forKey:@"sourceLanguage"];
    } @catch (NSException *e) { return nil; }
    return m;
}

+ (BOOL)answer:(NSArray *)comments infos:(NSArray *)infos to:(NSString *)target
          rest:(void (^)(NSArray *, NSArray *, id))rest done:(void (^)(NSArray *, NSNumber *, NSError *))done {
    if (![self on] || !done || !self.abilities.count || !NSClassFromString(@"AWEContentTranslationModel")) return NO;
    NSMutableDictionary<NSString *, id> *info = [NSMutableDictionary dictionary];
    for (id i in infos) if (sovString(i, @"contentID")) info[sovString(i, @"contentID")] = i;

    NSMutableArray *ours = [NSMutableArray array], *texts = [NSMutableArray array], *from = [NSMutableArray array];
    NSMutableArray *theirs = [NSMutableArray array], *theirInfos = [NSMutableArray array];
    for (id c in comments) {
        NSString *number = sovString(c, @"commentID");
        id i = number ? info[number] : nil;
        NSString *text = sovString(i, @"content") ?: sovString(c, @"content");
        // TikTok's server may know better what three words are.
        NSString *l = sovLanguageOf(c) ?: sovString(c, @"commentLanguage");
        if ([l isEqual:@"zh"]) l = @"zh-Hans";
        if (number && text && [self can:l] && ![sovBase(l) isEqual:sovBase(target)]) { [ours addObject:c]; [texts addObject:text]; [from addObject:l]; }
        else { [theirs addObject:c]; if (i) [theirInfos addObject:i]; }
    }
    if (!ours.count) return NO;

    NSMutableArray *contents = [NSMutableArray array];
    [self translate:texts from:from to:target ?: [self target] each:^(NSUInteger i, NSString *now) {
        // Left out, TikTok goes back to the original by itself.
        id m = [now isEqual:texts[i]] ? nil : sovContent(ours[i], texts[i], now, from[i]);
        if (m) [contents addObject:m];
    } then:^(NSString *problem) {
        if (problem) sovSay(problem);
        if (!theirs.count) { done(contents, @0, nil); return; }
        void (^both)(NSArray *, NSNumber *, NSError *) = ^(NSArray *more, NSNumber *status, NSError *error) {
            if ([more isKindOfClass:[NSArray class]]) [contents addObjectsFromArray:more];
            done(contents, status, contents.count ? nil : error);
        };
        rest(theirs, theirInfos, both);
    }];
    return YES;
}
@end

#pragma mark - The button for a whole text

@implementation SovTranslateItem {
    NSArray<NSString *> *_lines;
    NSMutableArray<NSString *> *_now;
    NSString *_language;
    BOOL _busy, _ready;
}

+ (instancetype)itemFor:(NSArray<NSString *> *)lines {
    if (![SovereignTranslate on] || !lines.count) return nil;
    NSString *l = [SovereignTranslate foreign:[lines componentsJoinedByString:@" "]];
    if (!l) return nil;
    SovTranslateItem *b = [[self alloc] initWithTitle:@"Translate" style:UIBarButtonItemStylePlain target:nil action:@selector(tap)];
    b.target = b;
    b->_lines = [lines copy];
    b->_language = l;
    b.accessibilityHint = [NSString stringWithFormat:@"From %@, on this iPhone", [SovereignTranslate nameOf:l]];
    return b;
}

- (void)p_show:(NSUInteger)done {
    self.title = _busy ? (_lines.count > 1 ? [NSString stringWithFormat:@"%lu of %lu", (unsigned long)MIN(done + 1, _lines.count), (unsigned long)_lines.count] : @"Translating") : _shows ? @"Original" : @"Translate";
    self.accessibilityLabel = _busy ? [@"Translating, " stringByAppendingString:self.title] : _shows ? @"Show the original" : nil;
    if (self.onChange) self.onChange(_shows ? [_now copy] : _lines);
}

- (void)tap {
    if (_busy) return;
    if (![SovereignTranslate can:_language]) {
        sovSay([NSString stringWithFormat:@"Your iPhone can\u2019t translate %@ by itself yet.\nLook for it in the Translate app.", [SovereignTranslate nameOf:_language]]);
        return;
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (_ready) { _shows = !_shows; [self p_show:0]; return; }
    _busy = _shows = YES;
    _now = [_lines mutableCopy];
    [self p_show:0];
    NSMutableArray *from = [NSMutableArray array];
    for (NSUInteger i = 0; i < _lines.count; i++) [from addObject:_language];
    __weak SovTranslateItem *weak = self;
    [SovereignTranslate translate:_lines from:from to:[SovereignTranslate target] each:^(NSUInteger i, NSString *text) {
        SovTranslateItem *me = weak;
        if (!me) return;
        me->_now[i] = text;
        [me p_show:i + 1];
    } then:^(NSString *problem) {
        SovTranslateItem *me = weak;
        if (!me) return;
        me->_busy = NO;
        me->_ready = me->_shows = !problem;
        [me p_show:0];
        if (problem) sovSay(problem);
        else UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Translated");
    }];
}
@end
