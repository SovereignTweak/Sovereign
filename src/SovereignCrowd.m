#import "SovereignCrowd.h"
#import "SovereignCore.h"
#import "SovereignGood.h"
#import "SovereignInspector.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPoint.h"
#import "SovereignMeet.h"
#import "SovereignLens.h"
#import "SovereignUseful.h"
#import <objc/message.h>

static NSString *const kCrowd = @"sov_crowd";
static void sovFetch(id model, NSUInteger offset, void (^done)(NSArray *));
static const NSUInteger kPage = 20, kRead = 40;

@implementation SovSaying @end

#pragma mark - What they agree on

@implementation SovCrowd {
    NSString *_caption;
}

// Each says it about the video, not about the world: "this is AI", but not "I use AI at work". Tried on the
// comments of 57,000 videos (tests/backtest). What it took to be right there: "reposted" is praise since TikTok has
// a Repost button, "paid actor" is a joke, "10/10 rage bait" is about somebody in the video.
static NSArray<NSRegularExpression *> *sovSays(void) {
    static NSArray *all; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *said = @[
            @"\\b(?:this|that|it|its|it['\u2019]s|that['\u2019]s|thats|vid|video|clip|pic|picture|image|voice|obviously|clearly|definitely|totally|100%|pure|all|so|just|more|another|looks?(?: like)?|must be|gotta be|has to be) (?:\\w+ ){0,2}a\\.?i\\b(?!\\s+(?:is|will|can|tool|model|app|compan|bubble|job|class|stuff|shot|accent|asmr|chat))|\\ba\\.?i[- ]?(?:slop|generated|gen|made|garbage|crap|trash|video|vid|clip|voice|image|bs)\\b|\\bmade (?:by|with|using) a\\.?i\\b|^\\W*(?:fake |more |bad |good |ew |ugh |nah |bro |omg |wow |lol )?a\\.?i\\W*(?:\\w+\\W*)?$|\\bsora (?:watermark|video|logo)\\b",      // made by AI
            @"\\b(?:staged|scripted|(?:it['\u2019]?s|this is|that['\u2019]?s|obviously|clearly) (?:\\w+ )?(?:a )?(?:skit|acting|set ?up|fake|fake af))\\b|^\\W*(?:so |clearly |obviously |totally |super )?(?:fake|staged|scripted|cap)\\W*$",      // staged
            @"\\b(?:this|it|that|video|post)(?:['\u2019]?s| is| was| has to be| must be| gotta be)? (?:just |literally |clearly |obviously |definitely |pure |such |all |actual )*(?:an? )?(?:obvious |pure |clear )?(?:rage|engagement|click)[- ]?bait\\b(?!\\w)|\\b(?:obvious|clearly|just|definitely) (?:rage|engagement)[- ]?bait\\b|\\b(?:engagement|click)[- ]?bait\\b|\\brage[- ]?bait used to be\\b|^\\W*(?:rage|engagement|click)[- ]?bait\\W*$",      // bait
            @"\\b(?:this|it|that)(?:['\u2019]?s| is| was| has to be| must be) (?:just |literally |clearly |obviously |basically )?(?:an? )?(?:paid |hidden |secret )?(?:ad|advert|advertisement|commercial|promo|promotion)\\b|^\\W*(?:nice |another |good )?ad\\W*$|\\bundisclosed (?:ad|sponsor)|\\bpaid promo",      // an ad
            @"\\b(?:this|that|it)(?:['\u2019]?s| is) (?:\\w+ )?(?:not true|untrue|false|incorrect|misinformation|a (?:lie|myth)|bs|bullshit)\\b|\\bmisinformation\\b|\\bfake news\\b|\\b(?:has been|was|been) debunked\\b|\\bstop spreading (?:lies|false|fake|mis|this)\\b|\\b(?:false|wrong|incorrect) info(?:rmation)?\\b",      // not true
            @"\\b(?:this|it|that)(?:['\u2019]?s| is| was) (?:just |literally |clearly |obviously )?(?:a )?(?:stolen|repost|re-?upload)\\b|\\bstolen (?:video|content|clip|post|vid)\\b|^\\W*(?:stolen|repost)\\W*$|\\bstop (?:stealing|re-?uploading|reposting)\\b|\\bstole (?:this|that|the|my|his|her|their|someone['\u2019]?s) (?:video|content|clip|vid|post|idea)\\b|\\bstole (?:this|it) from\\b|\\brepost(?:ed)? from\\b|\\bre-?upload(?:ed)?\\b|\\bnot (?:your|ur) (?:video|content|vid)\\b|\\b(?:give|where['\u2019]?s|where is|no|proper|without) (?:(?:the|them|him|her|any|some|proper) )?credits?\\b(?! card| score)|\\bcredit (?:the|to the) (?:og|original|creator|artist|owner)\\b|\\boriginal (?:video|creator|poster) is\\b",      // somebody else's
            @"\\b(?:do not|don['\u2019]?t|dont|never|please don['\u2019]?t|nobody|no one)(?: should)? (?:ever )?(?:try|do|attempt|eat|drink|mix|copy) (?:this|that)(?: at home| yourself| please| guys| ever|\\s*[,.!;]|\\W*$)|\\b(?:this|that)(?:['\u2019]?s| is) (?:\\w+ ){0,2}(?:dangerous|deadly|not safe|unsafe)\\b",      // do not do this
        ];
        NSMutableArray *a = [NSMutableArray array];
        for (NSString *s in said) {
            NSError *e = nil;
            NSRegularExpression *r = [NSRegularExpression regularExpressionWithPattern:s options:NSRegularExpressionCaseInsensitive error:&e];
            NSCAssert(r, @"%@", e);
            if (r) [a addObject:r];
        }
        all = a;
    });
    return all;
}
static BOOL sovFinds(NSRegularExpression *r, NSString *text) { return [r firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil; }

+ (NSInteger)kindOf:(NSString *)text {
    if (!text.length || text.length > 400) return 0;
    static NSRegularExpression *no, *asks, *quoted; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSRegularExpression *(^make)(NSString *) = ^(NSString *p) { return [NSRegularExpression regularExpressionWithPattern:p options:NSRegularExpressionCaseInsensitive error:nil]; };
        no = make(@"\\b(?:not|isn['\u2019]?t|aint|ain['\u2019]t|wasn['\u2019]?t|no way|never) (?:\\w+ ){0,3}(?:a\\.?i\\b|fake|staged|scripted|an? ad\\b|stolen|(?:rage|click)[- ]?bait|dangerous)|\\b(?:everyone|everybody|people|ppl|yall|y['\u2019]all|you guys|who|why|stop|haters) (?:\\w+ ){0,5}(?:say|says|saying|sayin|think|thinks|thinking|call|calling)\\b|\\bbetter than a\\.?i\\b|\\bbut (?:i know |i swear )?it['\u2019]?s not\\b");
        // Asking is not knowing. Nor is "I thought it was AI", "rather AI or not", or a joke about what somebody would have loved.
        asks = make(@"^\\W*(?:is|are|was|isn['\u2019]?t) (?:this|that|it|the)\\b|\\?\\W*$|\\b(?:thought|think(?:ing)?|convinced|told|swore|pray(?:ing)?|hop(?:e|ing)|wish) (?:\\w+ ){0,3}(?:this|it|that)?\\W?(?:s|was|is|were)? ?(?:\\w+ ){0,2}(?:a\\.?i\\b|fake|staged|scripted)|\\bwould(?:['\u2019]?ve| have| of|a)? (?:\\w+ )?love|\\b(?:can['\u2019]?t|cannot|couldn['\u2019]?t|hard to|trying to|trying my \\w+ to|even|how to) tell (?:if|whether)|\\b(?:idk|not sure|unsure|wonder|don['\u2019]?t know|doesn['\u2019]?t matter|don['\u2019]?t care|idc|even|what|only|as) if\\b|\\b(?:or not|imitate|replicate|recreate)\\b");
        quoted = make(@"[\\\"\u201C\u201D][^\\\"\u201C\u201D]{3,}[\\\"\u201C\u201D]");
    });
    // What stands in quotes is what somebody in the video says.
    NSString *own = [quoted stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@" \u2026 "];
    NSArray *says = sovSays();
    for (NSUInteger i = 0; i < says.count; i++) {
        if (!sovFinds(says[i], own)) continue;
        if (sovFinds(no, own)) return -(NSInteger)(i + 1);
        return sovFinds(asks, own) ? 0 : i + 1;
    }
    return 0;
}

+ (instancetype)from:(NSArray *)comments caption:(NSString *)caption {
    SovCrowd *me = [self new];
    me->_caption = caption;
    NSMutableArray<SovSaying *> *all = [NSMutableArray array];
    NSInteger yes[SovCrowdKinds] = {0}, no[SovCrowdKinds] = {0};
    BOOL loud[SovCrowdKinds] = {NO};
    NSMutableSet *had = [NSMutableSet set];
    NSInteger most = 0;
    for (id c in comments) {
        NSString *text = [sovString(c, @"content") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length || sovValue(c, @"originAdInfo")) continue;
        NSString *words = sovCommentWords(text, sovValue(c, @"textExtras"));
        if (!words.length || [had containsObject:words]) continue;
        [had addObject:words];
        SovSaying *s = [SovSaying new];
        s.text = text;
        id by = sovValue(c, @"author");
        s.who = sovString(by, @"customID") ?: sovString(by, @"nickname");
        s.likes = sovInteger(c, @"diggCount");
        most = MAX(most, s.likes);
        s.kind = [self kindOf:text];
        [all addObject:s];
    }
    for (SovSaying *s in all) {
        NSInteger k = s.kind;
        if (k > 0) { yes[k]++; loud[k] |= s.likes >= 50 && s.likes * 4 >= most; }
        else if (k < 0) { no[-k]++; s.kind = SovCrowdNothing; }
    }
    [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SovSaying *a, SovSaying *b) { return a.likes == b.likes ? NSOrderedSame : a.likes > b.likes ? NSOrderedAscending : NSOrderedDescending; }];
    me->_all = all;
    // Three of twenty, or two when one of them is among the most liked or there are only a few: of the
    // twenty TikTok asks for by itself about eight have words. Who disagrees counts against it.
    BOOL few = all.count <= 10;
    for (NSInteger k = 1; k < SovCrowdKinds; k++) {
        if (yes[k] <= me->_agree || yes[k] - no[k] < (loud[k] || few ? 2 : 3)) continue;
        me->_kind = k;
        me->_agree = yes[k];
    }
    return me;
}

- (NSString *)line {
    NSArray *lines = @[@"", @"People say it\u2019s AI", @"People say it\u2019s staged", @"People call it rage bait", @"People say it\u2019s an ad", @"People say it\u2019s wrong", @"People say it\u2019s stolen", @"People warn about this"];
    return _kind ? lines[_kind] : nil;
}

- (NSArray<SovSaying *> *)best:(NSUInteger)most {
    NSMutableArray *a = [NSMutableArray array];
    if (_kind) for (SovSaying *s in _all) if (s.kind == _kind && a.count < MAX(most - 1, 1)) [a addObject:s];
    for (SovSaying *s in _all) {
        if (a.count >= most) break;
        if ([a containsObject:s] || [s.text componentsSeparatedByString:@" "].count < 4 || s.text.length > 220) continue;
        [a addObject:s];
    }
    return a;
}

+ (NSString *)sayFrom:(NSString *)answer useful:(NSInteger *)useful {
    NSString *say = nil;
    NSInteger number = 0;
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    for (NSString *raw in [answer componentsSeparatedByString:@"\n"]) {
        NSString *l = [raw stringByTrimmingCharactersInSet:space];
        NSRange u = [l rangeOfString:@"USEFUL" options:NSCaseInsensitiveSearch | NSAnchoredSearch];
        if (u.length) { number = [[l substringFromIndex:u.length] stringByTrimmingCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].integerValue; continue; }
        if (l.length && l.length < 4 && l.integerValue > 0) { number = l.integerValue; continue; }      // the phone leaves the labels out at times
        if (say || !l.length) continue;
        NSRange a = [l rangeOfString:@"SAY:" options:NSCaseInsensitiveSearch | NSAnchoredSearch];
        l = [[l substringFromIndex:a.length] stringByTrimmingCharactersInSet:space];
        say = [l stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"\u201c\u201d*"]];
    }
    if (useful) *useful = number;
    return say.length > 8 && say.length < 400 ? say : nil;
}

- (NSString *)question {
    NSMutableString *q = [NSMutableString string];
    if (_caption.length) [q appendFormat:@"The video's title: %@\n\n", _caption.length > 250 ? [_caption substringToIndex:250] : _caption];
    [q appendString:@"Comments, the most liked first:\n"];
    NSUInteger n = 0;
    for (SovSaying *s in _all) {
        NSString *t = [s.text stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        [q appendFormat:@"%lu: %@\n", (unsigned long)n + 1, t.length > 180 ? [[t substringToIndex:[t rangeOfComposedCharacterSequenceAtIndex:180].location] stringByAppendingString:@"…"] : t];
        if (++n >= kRead || q.length > 6500) break;
    }
    return q;
}
@end

#pragma mark - On the feed

@implementation SovereignCrowd {
    NSCache<NSString *, SovCrowd *> *_known;
    NSString *_item;
    __weak UIViewController *_feed;
    SovListenPill *_pill;
}

+ (instancetype)shared {
    static SovereignCrowd *s; static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [self new];
        s->_known = [NSCache new]; s->_known.countLimit = 200;
        s.fetch = ^(id model, NSUInteger offset, void (^done)(NSArray *)) { sovFetch(model, offset, done); };
    });
    return s;
}
+ (BOOL)on { return [SovereignManager on:kCrowd]; }
- (SovCrowd *)known:(NSString *)item { return item ? [_known objectForKey:item] : nil; }

// 48.3.0, read in the binary:
//   +[TTKCommentNetworkService requestCommentListV2:completion:]  @32@0:8@16@?24
//   TTKCommentListRequestModel: needs itemID, and offset or count
static void sovFetch(id model, NSUInteger offset, void (^done)(NSArray *)) {
    Class service = NSClassFromString(@"TTKCommentNetworkService"), request = NSClassFromString(@"TTKCommentListRequestModel");
    SEL ask = NSSelectorFromString(@"requestCommentListV2:completion:");
    NSString *item = sovString(model, @"itemID");
    if (!request || !item || ![service respondsToSelector:ask]) { done(nil); return; }
    id r = [request new];
    for (NSString *s in @[@"setItemID:", @"setOffset:", @"setCount:", @"setAuthorID:"]) if (![r respondsToSelector:NSSelectorFromString(s)]) { done(nil); return; }
    ((void (*)(id, SEL, id))objc_msgSend)(r, NSSelectorFromString(@"setItemID:"), item);
    ((void (*)(id, SEL, NSUInteger))objc_msgSend)(r, NSSelectorFromString(@"setOffset:"), offset);
    ((void (*)(id, SEL, NSUInteger))objc_msgSend)(r, NSSelectorFromString(@"setCount:"), kPage);
    NSString *by = sovString(sovValue(model, @"author"), @"userID");
    if (by) ((void (*)(id, SEL, id))objc_msgSend)(r, NSSelectorFromString(@"setAuthorID:"), by);
    void (^got)(id, NSError *) = ^(id page, NSError *error) {
        NSArray *list = sovValue(page, @"commentArray");
        if (error) [SovereignInspector logOnce:[NSString stringWithFormat:@"crowd: %@ %ld", error.domain, (long)error.code]];
        dispatch_async(dispatch_get_main_queue(), ^{ done([list isKindOfClass:[NSArray class]] ? list : nil); });
    };
    ((id (*)(id, SEL, id, id))objc_msgSend)(service, ask, r, got);
}

+ (void)loaded:(id)response for:(id)request {
    if (![self on]) return;
    NSString *item = sovString(request, @"itemID");
    NSArray *list = sovValue(response, @"commentArray");
    if (!item || ![list isKindOfClass:[NSArray class]] || list.count < 3 || sovInteger(request, @"offset") > 0) return;
    list = [list copy];
    static dispatch_queue_t queue; static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("tweak.sovereign.crowd", dispatch_queue_attr_make_with_qos_class(NULL, QOS_CLASS_UTILITY, 0)); });
    dispatch_async(queue, ^{
        SovereignCrowd *me = [self shared];
        SovCrowd *c = [SovCrowd from:list caption:nil];
        [me->_known setObject:c forKey:item];
        if (c.kind) [SovereignInspector log:[NSString stringWithFormat:@"crowd: %@, %ld of %lu", c.line, (long)c.agree, (unsigned long)c.all.count]];
        dispatch_async(dispatch_get_main_queue(), ^{ if ([item isEqual:me->_item]) [me draw]; });
    });
}

- (void)shown:(id)model {
    _item = sovString(model, @"itemID");
    [self draw];
}

- (void)feedAppeared:(UIViewController *)feed { _feed = feed; [self draw]; }

// One line, where "3 of 10" would be; that one goes first.
- (void)draw {
    SovCrowd *c = [SovereignCrowd on] && ![SovereignGood on] && ![SovereignListen on] ? [self known:_item] : nil;
    UIView *host = _feed.viewIfLoaded;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    SovListenPill *old = _pill;
    if (!c.line || !host.window) {
        _pill = nil;
        old.userInteractionEnabled = NO;
        if (old) [UIView animateWithDuration:0.2 animations:^{ old.alpha = 0; } completion:^(BOOL done) { [old removeFromSuperview]; }];
        return;
    }
    if (old.superview != host) {
        [old removeFromSuperview];
        SovListenPill *pill = _pill = [SovListenPill buttonWithType:UIButtonTypeCustom];
        pill.opens = YES;
        [pill addTarget:self action:@selector(p_open) forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:pill];
        CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
        [NSLayoutConstraint activateConstraints:@[
            [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:host.topAnchor constant:host.window.safeAreaInsets.top + 52 - (above > 0 && above < 150 ? above : 0)],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
        ]];
        pill.alpha = 0;
        [UIView animateWithDuration:0.3 animations:^{ pill.alpha = 1; }];
    }
    [_pill showText:c.line spoken:c.line symbol:c.kind == SovCrowdWarns ? @"exclamationmark.triangle" : @"text.bubble"];
}
- (void)p_open {
    id model = [SovereignHub currentModel];
    UIViewController *top = _feed;
    if (!model || !top || top.presentedViewController) return;
    [SovCrowdScreen presentFrom:top model:model];
}

- (void)ask:(id)model then:(void (^)(SovCrowd *, NSString *))done {
    NSString *caption = sovString(model, @"descriptionString");
    NSUInteger total = sovInteger(sovValue(model, @"statistics"), @"commentCount");
    void (^fetch)(id, NSUInteger, void (^)(NSArray *)) = self.fetch;
    fetch(model, 0, ^(NSArray *first) {
        if (!first.count) { done(nil, total ? @"Couldn\u2019t get the comments from TikTok." : @"Nobody has commented yet."); return; }
        void (^all)(NSArray *) = ^(NSArray *list) {
            SovCrowd *c = [SovCrowd from:list caption:caption];
            NSString *item = sovString(model, @"itemID");
            if (item) [self->_known setObject:c forKey:item];
            [self draw];
            done(c, c.all.count ? nil : @"All the comments are pictures and emoji.");
        };
        if (first.count < kPage - 4 || total <= kPage) { all(first); return; }
        fetch(model, kPage, ^(NSArray *more) { all(more ? [first arrayByAddingObjectsFromArray:more] : first); });
    });
}

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kCrowd: @YES}];
    [[NSNotificationCenter defaultCenter] addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        [[self shared] shown:[n.userInfo[@"forYou"] boolValue] ? n.userInfo[@"model"] : nil];
    }];
    [SovereignHub addAction:@"What people say" symbol:@"text.bubble" order:13
                    visible:^BOOL { return [self on] && sovInteger(sovValue([SovereignHub currentModel], @"statistics"), @"commentCount") >= 5; }
                    handler:^(id model, UIViewController *from) { [SovCrowdScreen presentFrom:from model:model]; }];
    [SovereignRegistry addSection:@"Comments" rows:@[
        @{@"key": kCrowd, @"title": @"What people say", @"keep": @YES, @"was": @"ai generated fake staged scripted rage bait stolen misinformation summary comments crowd fact check apple intelligence",
          @"detail": @"If several top comments say a video is AI, staged, stolen or wrong, a small line on the video tells you. The Sovereign menu also sums up the comments in one sentence.",
          @"note": @"The line uses comments TikTok has already loaded. The AI model on your iPhone writes the sentence."},
    ]];
}
@end

#pragma mark - The screen

// Tried on made-up comment sections: asked to write down the useful part as well, it made things
// up. Asked for the number of the comment that has it, it was right in six of six.
static NSString *const kHow =
    @"You are given the numbered comments people left under a short video. Somebody wants to know what is being said there without reading it. Write exactly two lines and nothing else:\n"
    @"SAY: one plain sentence of 8 to 22 words: what these people think or feel, or what they keep coming back to. If they disagree, say about what.\n"
    @"USEFUL: the number of the one comment that helps most, because it corrects something, warns, answers a question or gives a better way. 0 if they are only jokes and feelings.\n"
    @"\n"
    @"Example. For these comments:\n"
    @"1: the tent is upside down 😭\n"
    @"2: how did he not notice\n"
    @"3: that brand leaks, get the green one, same price\n"
    @"4: upside down tent guy is my hero\n"
    @"the answer is:\n"
    @"SAY: Everybody is laughing that he put the tent up the wrong way round and never noticed.\n"
    @"USEFUL: 3\n"
    @"\n"
    @"Use only what is in the comments, and get right who does what. Do not mention likes. Write the sentence in the language of the comments.";

@implementation SovCrowdScreen {
    id _model;
    UIStackView *_page;
    UILabel *_say;
}

+ (void)presentFrom:(UIViewController *)from model:(id)model {
    [SovereignMeet used:@"people"];
    SovCrowdScreen *me = [self new];
    me->_model = model;
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = YES;
    sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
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
    l.text = text;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"What people say";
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
    __weak SovCrowdScreen *me = self;
    [[SovereignCrowd shared] ask:_model then:^(SovCrowd *crowd, NSString *problem) { [me p_show:crowd problem:problem]; }];
}
- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; }

// Everything that is known is there at once; the sentence comes when it is written.
- (void)p_show:(SovCrowd *)crowd problem:(NSString *)problem {
    for (UIView *v in _page.arrangedSubviews) [v removeFromSuperview];
    if (problem) { [_page addArrangedSubview:sovWords(problem, UIFontTextStyleBody, UIFontWeightRegular, UIColor.secondaryLabelColor)]; return; }
    if (crowd.line) {
        UILabel *l = sovWords([NSString stringWithFormat:@"%@: Sovereign read %ld of the %lu comments", crowd.line, (long)crowd.agree, (unsigned long)crowd.all.count], UIFontTextStyleSubheadline, UIFontWeightSemibold, UIColor.systemOrangeColor);
        [_page addArrangedSubview:l];
    }
    BOOL writes = [SovereignPoint canAsk] && crowd.all.count >= 4;
    UIView *wait = writes ? [SovPointWait new] : nil;
    if (wait) [_page addArrangedSubview:wait];
    UIStackView *said = [UIStackView new];
    said.axis = UILayoutConstraintAxisVertical;
    said.spacing = 14;
    for (SovSaying *s in [crowd best:4]) [said addArrangedSubview:[self p_saying:s useful:NO]];
    [_page addArrangedSubview:said];
    UILabel *foot = sovWords(writes ? @"The first sentence was written by the AI model on your iPhone, so it can be wrong. The rest are real comments." : [SovereignPoint whyNot] ?: @"", UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.tertiaryLabelColor);
    if (foot.text.length) [_page addArrangedSubview:foot];
    if (!writes) return;
    __weak SovCrowdScreen *me = self;
    NSDate *start = [NSDate date];
    [SovereignPoint ask:crowd.question instructions:kHow then:^(NSString *answer, NSString *why) {
        SovCrowdScreen *s = me;
        if (!s) return;
        NSInteger number = 0;
        NSString *say = [SovCrowd sayFrom:answer useful:&number];
        SovSaying *best = number > 0 && number <= (NSInteger)crowd.all.count ? crowd.all[number - 1] : nil;
        if ([best.text componentsSeparatedByString:@" "].count < 5) best = nil;          // "why?" helps nobody
        [SovereignInspector log:[NSString stringWithFormat:@"crowd: %lu comments, %.1f s%@", (unsigned long)crowd.all.count, -start.timeIntervalSinceNow, say.length ? @"" : [@", " stringByAppendingString:why ?: @"nothing"]]];
        UIStackView *page = s->_page;
        [UIView transitionWithView:page duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
            NSUInteger at = [page.arrangedSubviews indexOfObject:wait];
            [wait removeFromSuperview];
            if (!say.length) { foot.text = @"Your iPhone\u2019s AI model couldn\u2019t sum up these comments."; return; }
            s->_say = sovWords(say, UIFontTextStyleTitle3, UIFontWeightSemibold, UIColor.labelColor);
            [page insertArrangedSubview:s->_say atIndex:at == NSNotFound ? 0 : at];
            if (!best) return;
            for (UIView *v in said.arrangedSubviews) [v removeFromSuperview];
            [said addArrangedSubview:[s p_saying:best useful:YES]];
            for (SovSaying *x in [crowd best:5]) if (x != best && said.arrangedSubviews.count < 5) [said addArrangedSubview:[s p_saying:x useful:NO]];
        } completion:^(BOOL done) { if (s->_say) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, s->_say); }];
    }];
}

- (UIView *)p_saying:(SovSaying *)s useful:(BOOL)useful {
    UIStackView *v = [UIStackView new];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 2;
    if (useful) [v addArrangedSubview:sovWords(@"The most useful comment", UIFontTextStyleFootnote, UIFontWeightSemibold, UIColor.systemTealColor)];
    [v addArrangedSubview:sovWords(s.text, UIFontTextStyleBody, UIFontWeightRegular, UIColor.labelColor)];
    NSString *likes = s.likes ? [NSString stringWithFormat:@"%@ %@", [NSNumberFormatter localizedStringFromNumber:@(s.likes) numberStyle:NSNumberFormatterDecimalStyle], s.likes == 1 ? @"like" : @"likes"] : nil;
    NSString *by = [@[s.who ? [@"@" stringByAppendingString:s.who] : @"", likes ?: @""] componentsJoinedByString:s.who && likes ? @"  " : @""];
    if (by.length) [v addArrangedSubview:sovWords(by, UIFontTextStyleFootnote, UIFontWeightRegular, UIColor.secondaryLabelColor)];
    v.isAccessibilityElement = YES;
    v.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", s.text, by];
    return v;
}
@end
