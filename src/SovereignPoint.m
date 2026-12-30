#import "SovereignPoint.h"
#import "SovereignMeet.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSpoken.h"
#import <dlfcn.h>
#import <objc/message.h>

static NSString *const kPointOn = @"sov_point";
static const double kLongEnough = 30;            // seconds. Below that you are there before it has thought
static const NSUInteger kAtOnce = 8200;          // letters: about 2,300 of the 4,096 pieces the model can hold
static const NSUInteger kAsks = 4, kParts = 9;     // questions about one video, parts in each

@implementation SovPlace @end

@implementation SovPoint

+ (NSArray<NSArray<SovSaidLine *> *> *)partsOf:(NSArray<SovSaidLine *> *)lines {
    NSUInteger letters = 0;
    for (SovSaidLine *l in lines) letters += l.text.length + 2;
    if (!letters) return @[];
    NSUInteger asks = MIN((letters + kAtOnce - 1) / kAtOnce, kAsks);
    letters = MIN(letters, asks * kAtOnce);
    NSUInteger want = asks > 1 ? asks * kParts : MIN(MAX((NSUInteger)round(lines.count / 2.5), 3), kParts), so = 0;
    NSMutableArray<NSMutableArray *> *parts = [NSMutableArray arrayWithObject:[NSMutableArray array]];
    for (SovSaidLine *l in lines) {
        if (so >= letters) break;                        // more than half an hour of talking
        if (parts.lastObject.count && so * want >= letters * parts.count && parts.count < want) [parts addObject:[NSMutableArray array]];
        [parts.lastObject addObject:l];
        so += l.text.length + 2;
    }
    return parts;
}
+ (NSArray<NSString *> *)textsFor:(NSArray<NSArray<SovSaidLine *> *> *)parts {
    NSMutableArray<NSMutableString *> *all = [NSMutableArray array];
    [parts enumerateObjectsUsingBlock:^(NSArray<SovSaidLine *> *part, NSUInteger i, BOOL *stop) {
        if (i % kParts == 0) [all addObject:[NSMutableString string]];
        NSMutableArray *words = [NSMutableArray array];
        for (SovSaidLine *l in part) [words addObject:l.text];
        [all.lastObject appendFormat:@"%lu: %@\n", (unsigned long)i + 1, [words componentsJoinedByString:@" / "]];
    }];
    return all;
}

static NSArray<NSString *> *sovTelling(NSString *text) {
    static NSSet *empty, *no; static dispatch_once_t once;
    dispatch_once(&once, ^{ no = [NSSet setWithArray:@[@"no", @"not", @"never", @"none", @"nothing", @"nicht", @"kein", @"keine", @"nunca", @"pas", @"jamais", @"non"]]; empty = [NSSet setWithArray:[@"the a an and or but so that this it its is was to of in on for with you i he she they we my your his her at as be are do does did have had just all who what how by from one" componentsSeparatedByString:@" "]]; });
    NSMutableArray *a = [NSMutableArray array];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByWords usingBlock:^(NSString *w, NSRange r, NSRange e, BOOL *stop) {
        w = w.lowercaseString;
        // "No arthritis" answers "does not cause arthritis": a no is a no.
        if ([no containsObject:w] || [w hasSuffix:@"n't"] || [w hasSuffix:@"n\u2019t"]) { [a addObject:@"\u00ac"]; return; }
        if (w.length > 1 && ![empty containsObject:w]) [a addObject:w.length > 5 ? [w substringToIndex:5] : w];     // "burn", "burned" and "burnt" are near enough
    }];
    return a;
}
+ (NSInteger)lineFor:(NSString *)sentence in:(NSArray<SovSaidLine *> *)lines {
    NSCountedSet *in = [NSCountedSet set];
    NSMutableArray<NSSet *> *sets = [NSMutableArray array];
    for (SovSaidLine *l in lines) { NSSet *w = [NSSet setWithArray:sovTelling(l.text)]; [sets addObject:w]; for (NSString *x in w) [in addObject:x]; }
    NSSet *said = [NSSet setWithArray:sovTelling(sentence)];
    __block NSInteger best = -1; __block double most = 0;
    [sets enumerateObjectsUsingBlock:^(NSSet *w, NSUInteger i, BOOL *stop) {
        double sum = 0;
        for (NSString *x in w) if ([said containsObject:x]) sum += log(1 + (double)lines.count / [in countForObject:x]);
        sum /= sqrt(w.count + 3);
        sum *= 0.3 + 0.7 * MIN(1, (lines.count > 1 ? (double)i / (lines.count - 1) : 1) / 0.5);
        static NSRegularExpression *asks; static dispatch_once_t two;
        dispatch_once(&two, ^{ asks = [NSRegularExpression regularExpressionWithPattern:@"\\?\\s*$|^(so |and |but )?(is|are|does|do|did|can|why|how|what|who) " options:NSRegularExpressionCaseInsensitive error:nil]; });
        NSString *text = lines[i].text;
        if ([asks firstMatchInString:text options:0 range:NSMakeRange(0, text.length)]) sum *= 0.5;
        if (sum > most * 1.02) { most = sum; best = i; }  // the first of two that are as good
    }];
    return most < 0.4 ? -1 : best;                       // one common word is no match
}

static NSString *sovNeat(id text, NSUInteger most) {
    if (![text isKindOfClass:[NSString class]]) return nil;
    NSString *t = [[text stringByReplacingOccurrencesOfString:@"\n" withString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \t\"\u201c\u201d"]];
    if (!t.length) return nil;
    if (t.length > most) t = [[t substringToIndex:[t rangeOfComposedCharacterSequenceAtIndex:most].location] stringByAppendingString:@"\u2026"];
    return t;
}

// What the model was asked to write:
//   1 | what happens in the first part
//   GIST: one sentence
// It keeps to that most of the time, and to something close to it otherwise.
+ (instancetype)pointFrom:(NSString *)answer parts:(NSArray<NSArray<SovSaidLine *> *> *)parts {
    if (!answer.length) return nil;
    SovPoint *p = [SovPoint new];
    NSMutableArray<SovPlace *> *moments = [NSMutableArray array];
    NSString *bare = nil;
    static NSRegularExpression *row, *label; static dispatch_once_t once;
    dispatch_once(&once, ^{
        row = [NSRegularExpression regularExpressionWithPattern:@"^[-*\\s\\[]*(?:part\\s*|line\\s*)?(\\d{1,3})\\]?\\s*[|:.)\\u2013\\u2014-]+\\s*(.+)$" options:NSRegularExpressionCaseInsensitive error:nil];
        label = [NSRegularExpression regularExpressionWithPattern:@"^[*#\\s]*GIST[*\\s]*:[*\\s]*(.+)$" options:NSRegularExpressionCaseInsensitive error:nil];
    });
    for (NSString *raw in [answer componentsSeparatedByString:@"\n"]) {
        NSString *l = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSRange all = NSMakeRange(0, l.length);
        NSTextCheckingResult *m = [label firstMatchInString:l options:0 range:all];
        if (m) { p.gist = p.gist ?: sovNeat([l substringWithRange:[m rangeAtIndex:1]], 240); continue; }
        // The iPhone's model leaves the label away and writes the sentence below the parts. The Mac's does not.
        if (!(m = [row firstMatchInString:l options:0 range:all])) { if (l.length > 15 && moments.count) bare = l; continue; }
        NSInteger n = [l substringWithRange:[m rangeAtIndex:1]].integerValue;
        if (n < 1 || n > (NSInteger)parts.count || !parts[n - 1].count) continue;
        SovPlace *x = [SovPlace new];
        x.at = parts[n - 1][0].start;
        x.title = sovNeat([l substringWithRange:[m rangeAtIndex:2]], 80);
        BOOL had = !x.title;
        for (SovPlace *o in moments) had |= o.at == x.at;
        if (!had) [moments addObject:x];
    }
    p.gist = p.gist ?: sovNeat(bare, 240);
    if (!p.gist) return nil;
    // "The video says that x" is x.
    NSRange about = [p.gist rangeOfString:@"^(the|this) (video|clip|speaker|creator) (says|shows|explains|argues|claims|reveals|concludes|suggests) that " options:NSRegularExpressionSearch | NSCaseInsensitiveSearch];
    if (about.length && about.length < p.gist.length) {
        NSString *rest = [p.gist substringFromIndex:about.length];
        p.gist = [[rest substringToIndex:1].uppercaseString stringByAppendingString:[rest substringFromIndex:1]];
    }
    [moments sortUsingComparator:^NSComparisonResult(SovPlace *a, SovPlace *b) { return [@(a.at) compare:@(b.at)]; }];
    p.moments = moments;
    NSMutableArray<SovSaidLine *> *lines = [NSMutableArray array];
    for (NSArray *part in parts) [lines addObjectsFromArray:part];
    NSInteger i = [self lineFor:p.gist in:lines];
    p.at = i < 0 ? -1 : lines[i].start;
    if (i >= 0) {                                        // captions come in scraps: a few of them make a sentence
        NSMutableString *said = [lines[i].text mutableCopy];
        for (NSUInteger k = i + 1; k < lines.count && said.length < 45; k++) [said appendFormat:@" %@", lines[k].text];
        p.quote = sovNeat(said, 150);
    }
    return p;
}

+ (instancetype)join:(NSArray<SovPoint *> *)parts {
    if (parts.count < 2) return parts.firstObject;
    SovPoint *p = [SovPoint new];
    NSMutableArray *gists = [NSMutableArray array];
    for (SovPoint *x in parts) [gists addObject:x.gist];
    p.gist = [gists componentsJoinedByString:@" "];
    p.at = -1;
    NSMutableArray *all = [NSMutableArray array];
    for (SovPoint *x in parts) {                         // three of each, spread over it
        NSUInteger n = x.moments.count, step = MAX(1, (n + 2) / 3);
        for (NSUInteger k = 0; k < n; k += step) [all addObject:x.moments[k]];
    }
    p.moments = all;
    return p;
}
@end

#pragma mark - The model

@protocol SovMind
+ (NSString *)state;
+ (void)ask:(NSString *)prompt instructions:(NSString *)how done:(void (^)(NSString *, NSString *))done;
@end

@implementation SovereignPoint

static void (^_asker)(NSString *, void (^)(NSString *, NSString *));
+ (void (^)(NSString *, void (^)(NSString *, NSString *)))asker { return _asker; }
+ (void)setAsker:(void (^)(NSString *, void (^)(NSString *, NSString *)))a { _asker = [a copy]; }

// Beside us in the app. Loaded once, when somebody wants something from it.
static Class<SovMind> sovMind(void) {
    static Class c; static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (@available(iOS 26.0, *)) {} else return;
        Dl_info me;
        if (!dladdr((void *)sovMind, &me) || !me.dli_fname) return;
        NSString *path = [@(me.dli_fname).stringByDeletingLastPathComponent stringByAppendingPathComponent:@"SovereignMind.dylib"];
        if (access(path.fileSystemRepresentation, R_OK)) return;
        if (!dlopen(path.fileSystemRepresentation, RTLD_NOW)) { [SovereignInspector log:[NSString stringWithFormat:@"mind: %s", dlerror()]]; return; }
        c = NSClassFromString(@"SovereignMind");
    });
    return (Class<SovMind>)c;
}

+ (NSString *)whyNot {
    if (_asker) return nil;
    Class<SovMind> mind = sovMind();
    NSString *s = mind ? [mind state] : @"phone";
    return [@{@"off": @"To use this, turn on Apple Intelligence in your iPhone\u2019s Settings.", @"loading": @"Your iPhone is still getting its AI model ready.",
              @"old": @"This needs iOS 26.", @"phone": @"This iPhone doesn\u2019t have its own AI model."} objectForKey:s];
}
+ (BOOL)canAsk { return [self whyNot] == nil; }

+ (void)ask:(NSString *)prompt instructions:(NSString *)how then:(void (^)(NSString *, NSString *))done {
    if (_asker) { _asker(prompt, done); return; }
    NSString *why = [self whyNot];
    if (why) { done(nil, why); return; }
    [sovMind() ask:prompt instructions:how done:done];
}

#pragma mark - The point

+ (BOOL)suits:(id)model {
    if (!sovIsVideo(model) || sovValue(model, @"photoAlbum")) return NO;
    double seconds = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0;
    return seconds >= kLongEnough && [SovereignListen speechIn:model] > 0.3;
}

static NSString *const kHow =
    @"You read the captions of a short video, cut into numbered parts, and save somebody the time of watching it.\n"
    @"For each part write one line that says what happens in it. Then write, in one sentence, the answer, the result or the ending of the whole video. Use exactly this form and write nothing else:\n"
    @"1 | what happens, in three to eight words\n"
    @"2 | what happens, in three to eight words\n"
    @"GIST: one plain sentence, at most 24 words, that gives it away\n"
    @"\n"
    @"Example. For these captions:\n"
    @"1: everybody asks how I sleep eight hours now. I tried pills and I tried tea. the tea did nothing at all\n"
    @"2: then my doctor asked about my phone. I put it in the kitchen at nine. and that was it, I sleep like a baby\n"
    @"the answer is:\n"
    @"1 | Pills and tea do not help\n"
    @"2 | The phone goes in the kitchen at nine\n"
    @"GIST: Leaving the phone in the kitchen at nine fixed the bad sleep; pills and tea did not.\n"
    @"\n"
    @"Say only what the captions say, and check who did what. Write in the language of the captions. Never tease and never say that the video explains something.";

+ (void)find:(id)model then:(void (^)(SovPoint *, NSString *))done {
    static NSCache *known; static dispatch_once_t once;
    dispatch_once(&once, ^{ known = [NSCache new]; known.countLimit = 60; });
    NSString *item = sovString(model, @"itemID");
    SovPoint *had = item ? [known objectForKey:item] : nil;
    if (had) { done(had, nil); return; }
    NSString *caption = sovNeat(sovString(model, @"descriptionString"), 300);
    [[SovereignSpoken shared] read:model again:YES then:^(SovSaidVideo *said) {
        NSArray<SovSaidLine *> *lines = said.lines;
        if (said.state != SovSaidReady || lines.count < 3) { done(nil, @"This video has no captions to read."); return; }
        NSArray<NSArray<SovSaidLine *> *> *cut = [SovPoint partsOf:lines];
        NSArray<NSString *> *texts = [SovPoint textsFor:cut];
        NSMutableArray<SovPoint *> *parts = [NSMutableArray array];
        NSDate *start = [NSDate date];
        __block void (^next)(NSUInteger) = nil;
        next = ^(NSUInteger i) {
            __unused __strong id me = next;              // it lets go of itself at the end, and has to live until then
            if (i >= texts.count) {
                SovPoint *p = [SovPoint join:parts];
                next = nil;
                if (p && item) [known setObject:p forKey:item];
                [SovereignInspector log:[NSString stringWithFormat:@"point: %lu lines, %lu parts, %.1f s", (unsigned long)lines.count, (unsigned long)texts.count, -start.timeIntervalSinceNow]];
                done(p, p ? nil : @"The AI model couldn\u2019t make sense of this video.");
                return;
            }
            NSString *prompt = [NSString stringWithFormat:@"%@Captions:\n%@", caption ? [NSString stringWithFormat:@"The maker's own title: %@\n\n", caption] : @"", texts[i]];
            [self ask:prompt instructions:kHow then:^(NSString *answer, NSString *problem) {
                SovPoint *p = [SovPoint pointFrom:answer parts:cut];
                if (p) [parts addObject:p];
                else {
                    [SovereignInspector log:[@"point: " stringByAppendingString:problem ?: answer ?: @"nothing"]];
                    if (texts.count == 1) { next = nil; done(nil, [problem containsString:@"uardrail"] || [problem containsString:@"efus"] || [problem containsString:@"ensitive"] ? @"Your iPhone\u2019s AI model won\u2019t sum up this video." : @"The AI model couldn\u2019t make sense of this video."); return; }
                }
                next(i + 1);
            }];
        };
        next(0);
    }];
}

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kPointOn: @YES}];
    [SovereignHub addAction:@"Get to the point" symbol:@"scope" order:11
                    visible:^BOOL { return [SovereignManager on:kPointOn] && [SovereignSpoken isOn] && [self suits:[SovereignHub currentModel]] && [self canAsk]; }
                    handler:^(id model, UIViewController *from) { [SovPointScreen presentFrom:from model:model]; }];
    [SovereignRegistry addSection:@"Get to the point" rows:@[
        @{@"key": kPointOn, @"title": @"Get to the point", @"keep": @YES, @"needs": @"sov_spoken", @"was": @"ai summary summarize tldr answer jump apple intelligence long video",
          @"detail": @"In the Sovereign menu, on long videos with talking. The AI model on your iPhone reads the captions, tells you the main point and jumps to that part of the video.",
          @"note": @"Nothing leaves your phone. Needs Apple Intelligence."},
    ]];
}
@end

#pragma mark - The screen

@implementation SovPointWait {
    NSMutableArray<CAGradientLayer *> *_bars;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _bars = [NSMutableArray array];
    for (int i = 0; i < 3; i++) {
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.08].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.26].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.08].CGColor];
        g.startPoint = CGPointMake(0, 0.5); g.endPoint = CGPointMake(1, 0.5);
        g.locations = @[@-0.6, @-0.3, @0];
        g.cornerRadius = 7;
        [self.layer addSublayer:g];
        [_bars addObject:g];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Reading";
    [self.heightAnchor constraintEqualToConstant:78].active = YES;
    return self;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || UIAccessibilityIsReduceMotionEnabled()) return;
    for (CAGradientLayer *g in _bars) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"locations"];
        a.fromValue = @[@-0.6, @-0.3, @0]; a.toValue = @[@1, @1.3, @1.6];
        a.duration = 1.4; a.repeatCount = HUGE_VALF;
        [g addAnimation:a forKey:@"shine"];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    [_bars enumerateObjectsUsingBlock:^(CAGradientLayer *g, NSUInteger i, BOOL *stop) { g.frame = CGRectMake(0, i * 28 + 2, w * (i == 2 ? 0.55 : i ? 0.94 : 1), 16); }];
}
@end

@implementation SovPointScreen {
    id _model;
    UIStackView *_page;
    SovPoint *_point;
}

+ (void)presentFrom:(UIViewController *)from model:(id)model {
    [SovereignMeet used:@"point"];
    SovPointScreen *me = [self new];
    me->_model = model;
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = YES;
    sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;     // the video stays bright, and plays on
    sovHalfSheet(nav);
    [from presentViewController:nav animated:YES completion:nil];
}

static UILabel *sovWords(NSString *text, UIFontTextStyle style, UIFontWeight weight, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFont *f = [UIFont preferredFontForTextStyle:style];
    l.font = weight > UIFontWeightRegular ? [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:[UIFontDescriptor preferredFontDescriptorWithTextStyle:style compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]].pointSize weight:weight]] : f;
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    l.textColor = color;
    l.attributedText = sovWhole(text ?: @"");
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"The main point";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(p_close)];
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];
    _page = [UIStackView new];
    _page.axis = UILayoutConstraintAxisVertical;
    _page.spacing = 18;
    _page.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:_page];
    UILayoutGuide *c = scroll.contentLayoutGuide, *f = scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor], [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_page.topAnchor constraintEqualToAnchor:c.topAnchor constant:14], [_page.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-24],
        [_page.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:22], [_page.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-22],
        [_page.widthAnchor constraintEqualToAnchor:f.widthAnchor constant:-44],
    ]];
    [_page addArrangedSubview:[SovPointWait new]];
    __weak SovPointScreen *me = self;
    [SovereignPoint find:_model then:^(SovPoint *point, NSString *problem) { [me show:point problem:problem]; }];
}
- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)show:(SovPoint *)point problem:(NSString *)problem {
    _point = point;
    NSMutableArray<UIView *> *rows = [NSMutableArray array];
    if (!point) [rows addObject:sovWords(problem, UIFontTextStyleBody, UIFontWeightRegular, UIColor.secondaryLabelColor)];
    else {
        [rows addObject:sovWords(point.gist, UIFontTextStyleTitle3, UIFontWeightSemibold, UIColor.labelColor)];
        double now = [SovereignPlayer shared].time;
        if (point.quote) [rows addObject:sovWords([NSString stringWithFormat:@"\u201c%@\u201d", point.quote], UIFontTextStyleSubheadline, UIFontWeightRegular, UIColor.secondaryLabelColor)];
        if (point.at >= 0) {
            UIButtonConfiguration *b = [UIButtonConfiguration filledButtonConfiguration];
            b.cornerStyle = UIButtonConfigurationCornerStyleLarge;
            b.baseBackgroundColor = UIColor.whiteColor; b.baseForegroundColor = UIColor.blackColor;
            b.title = [NSString stringWithFormat:@"Jump to %@", sovClock(point.at)];
            b.image = [UIImage systemImageNamed:@"scope"];
            b.imagePadding = 8;
            double saves = point.at - now;
            if (saves >= 10) b.subtitle = [NSString stringWithFormat:@"Skips %@ of the video", sovDuration(round(saves))];
            b.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
            __weak SovPointScreen *me = self;
            double at = point.at;
            UIButton *go = [UIButton buttonWithConfiguration:b primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_go:at]; [me p_close]; }]];
            [go.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
            [rows addObject:go];
        }
        if (point.moments.count) {
            UIStackView *list = [UIStackView new];
            list.axis = UILayoutConstraintAxisVertical;
            for (SovPlace *m in point.moments) [list addArrangedSubview:[self p_row:m]];
            [rows addObject:list];
        }
        [rows addObject:sovWords(point.quote ? @"The AI model on your iPhone wrote the sentence, so it can be wrong. Anything in quotes was really said." : @"Written from the captions by the AI model on your iPhone. It can be wrong.", UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.tertiaryLabelColor)];
        [[UIImpactFeedbackGenerator new] impactOccurred];
    }
    UIStackView *page = _page;
    [UIView transitionWithView:page duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
        for (UIView *v in page.arrangedSubviews) [v removeFromSuperview];
        for (UIView *v in rows) [page addArrangedSubview:v];
    } completion:^(BOOL done) { UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, rows.firstObject); }];
}

- (UIView *)p_row:(SovPlace *)m {
    UIButtonConfiguration *b = [UIButtonConfiguration plainButtonConfiguration];
    b.contentInsets = NSDirectionalEdgeInsetsMake(11, 0, 11, 0);
    b.baseForegroundColor = UIColor.labelColor;
    double at = m.at;
    __weak SovPointScreen *me = self;
    UIButton *row = [UIButton buttonWithConfiguration:b primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_go:at]; }]];
    UILabel *time = sovWords(sovClock(m.at), UIFontTextStyleSubheadline, UIFontWeightMedium, UIColor.secondaryLabelColor);
    time.font = [UIFont monospacedDigitSystemFontOfSize:time.font.pointSize weight:UIFontWeightMedium];
    UILabel *title = sovWords(m.title, UIFontTextStyleBody, UIFontWeightRegular, UIColor.labelColor);
    [time setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [time setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[time, title]];
    s.spacing = 14;
    s.alignment = UIStackViewAlignmentFirstBaseline;
    s.userInteractionEnabled = NO;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [time.widthAnchor constraintGreaterThanOrEqualToConstant:44],
        [s.topAnchor constraintEqualToAnchor:row.topAnchor constant:11], [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-11],
        [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    row.accessibilityLabel = [NSString stringWithFormat:@"%@, at %@", m.title, sovClock(m.at)];
    return row;
}

// Half a second early: a word that is cut in half is not the point.
- (void)p_go:(double)at {
    SovereignPlayer *p = [SovereignPlayer shared];
    [p beginScrub];
    [p scrubTo:MAX(0, at - 0.5)];
    [p endScrub];
    if (![p.player isPlaying]) [p.player play];
    [[UISelectionFeedbackGenerator new] selectionChanged];
}
@end
