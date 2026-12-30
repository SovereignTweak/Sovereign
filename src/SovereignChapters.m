#import "SovereignChapters.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignGood.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignTopics.h"
#import <objc/message.h>
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wunguarded-availability"

static NSString *const kChapters = @"sov_calm_chapters";
static const NSUInteger kFewest = 4, kMost = 8;      // videos in a chapter
static const NSTimeInterval kSettled = 0.5;          // the card is up by then

#pragma mark - What a video is about

// @[subject, how it reads after "Next:", how it reads next to another one, symbol, TikTok's words for it].
// TikTok's own names are odd in a sentence ("That was Current Affairs"), and several of them
// mean the same: a joke comes as Comedy, Funny and Memes. The words are as sovTopicKey spells them.
static NSArray<NSArray *> *sovSubjects(void) {
    static NSArray *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ all = @[
        @[@"comedy", @"comedy", @"comedy", @"theatermasks", @"comedy|funny|memes|meme|humor|humour|pranks|prank|skits|jokes|stand up"],
        @[@"news", @"the news", @"the news", @"newspaper", @"current affairs|news|politics|society|social issues|social news|government"],
        @[@"learning", @"science and learning", @"science", @"graduationcap", @"science|learning|education|knowledge|history|school|languages|psychology|space"],
        @[@"food", @"food", @"food", @"fork.knife", @"food|drink|drinks|cooking|recipes|recipe|baking|beverage|mukbang|restaurants|foodie"],
        @[@"animals", @"animals", @"animals", @"pawprint", @"animals|animal|pets|pet|wildlife|cats|dogs"],
        @[@"music", @"music and dance", @"music", @"music.note", @"music|performance|dance|dancing|singing|lip sync|instruments|concerts|talent"],
        @[@"style", @"beauty and style", @"style", @"tshirt", @"beauty|style|fashion|makeup|skincare|hair|nails|outfits|outfit|personal care|beauty care"],
        @[@"travel", @"travel and the outdoors", @"travel", @"airplane", @"travel|outdoors|outdoor|nature|camping|hiking|adventure"],
        @[@"sports", @"sports", @"sports", @"sportscourt", @"sports|sport|soccer|football|basketball|baseball|extreme sports|wrestling|golf"],
        @[@"fitness", @"fitness and health", @"fitness", @"heart", @"fitness|health|workout|gym|wellness|yoga|mental health"],
        @[@"crafts", @"arts and crafts", @"crafts", @"paintbrush", @"art|arts|crafts|craft|handicrafts|diy|design|drawing|painting|woodworking"],
        @[@"home", @"home and garden", @"home", @"house", @"home|garden|gardening|cleaning|organization|life hacks|life hack|home improvement|interior design"],
        @[@"games", @"games", @"games", @"gamecontroller", @"gaming|games|game|video games|esports|puzzles"],
        @[@"cars", @"cars", @"cars", @"car", @"auto|autos|cars|car|vehicle|vehicles|motorcycles|automobiles"],
        @[@"family", @"family life", @"family", @"figure.2.and.child.holdinghands", @"family|parenting|baby|babies|kids|pregnancy"],
        @[@"love", @"love and friends", @"love", @"heart.text.square", @"relationship|relationships|romance|dating|love|friendship|wedding|weddings"],
        @[@"tech", @"tech", @"tech", @"desktopcomputer", @"tech|technology|gadgets|digital|software|programming"],
        @[@"money", @"work and money", @"money", @"briefcase", @"business|finance|money|work|career|careers|jobs|entrepreneurship|real estate|investing"],
        @[@"books", @"books", @"books", @"book", @"books|book|literature|reading|booktok"],
        @[@"satisfying", @"oddly satisfying things", @"satisfying things", @"circle.hexagongrid", @"oddly satisfying|satisfying|asmr"],
        @[@"shows", @"films and shows", @"films", @"film", @"entertainment|entertainment culture|movies|movie|film|films|tv|tv shows|tv series|drama|anime|comics|cartoons|celebrity|celebrities|pop culture|fiction"],
        @[@"life", @"daily life", @"daily life", @"sun.max", @"daily life|lifestyle|vlog|vlogs|life|campus life|motivation|advice"],
    ]; });
    return all;
}
static NSArray *sovSubject(NSString *key) {
    for (NSArray *s in sovSubjects()) if ([s[0] isEqual:key]) return s;
    return nil;
}
static NSString *sovSubjectFor(NSString *topic) {
    static NSDictionary<NSString *, NSString *> *by;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (NSArray *s in sovSubjects()) for (NSString *w in [s[4] componentsSeparatedByString:@"|"]) d[w] = s[0];
        by = d;
    });
    NSString *key = sovTopicKey(topic);
    if (!key) return nil;
    if (by[key]) return by[key];
    for (NSString *part in [key componentsSeparatedByString:@" and "]) if (by[part]) return by[part];     // "Food & Drink"
    return nil;                                          // better no chapter than "That was miscellaneous"
}

NSString *SovChapterSubject(NSArray<NSString *> *topics) {
    // Most of its words decide, and of as many the first. These two say little: only when nothing else does.
    NSCountedSet *votes = [NSCountedSet set];
    NSMutableArray *order = [NSMutableArray array];
    for (NSString *t in topics) {
        NSString *s = sovSubjectFor(t);
        if (!s) continue;
        [votes addObject:s];
        if (![order containsObject:s]) [order addObject:s];
    }
    if (order.count > 1) [order removeObject:@"life"];
    if (order.count > 1) [order removeObject:@"shows"];
    NSString *best = nil;
    for (NSString *s in order) if (!best || [votes countForObject:s] > [votes countForObject:best]) best = s;
    return best;
}

NSString *SovChapterName(NSArray<NSString *> *subjects) {
    if (subjects.count < 2) return sovSubject(subjects.firstObject)[1];
    return [NSString stringWithFormat:@"%@ and %@", sovSubject(subjects[0])[2], sovSubject(subjects[1])[2]];
}
NSString *SovChapterSymbol(NSArray<NSString *> *subjects) { return sovSubject(subjects.firstObject)[3] ?: @"book"; }

NSString *SovChapterLength(NSInteger videos, double seconds) {
    NSString *n = [NSString stringWithFormat:@"%ld %@", (long)videos, videos == 1 ? @"video" : @"videos"];
    if (seconds <= 0) return n;
    return [n stringByAppendingString:seconds < 45 ? @", under a minute" : [NSString stringWithFormat:@", about %ld min", MAX(lround(seconds / 60), 1)]];
}

@implementation SovChapter
- (instancetype)init { if ((self = [super init])) _items = [NSMutableArray array]; return self; }
@end

#pragma mark - Making them

@implementation SovereignChapters {
    // On `self`; any thread.
    NSMutableArray<SovChapter *> *_chapters;
    NSMutableDictionary<NSString *, SovChapter *> *_of;
    SovChapter *_open;                       // at the very end of the feed: the next page may go on with it
    NSString *_item;                         // on screen in For You
    // Main thread.
    SovChapter *_now;                        // the chapter you are in
    NSInteger _in;                           // and how many of its videos you have come by
    __weak SovChapterCard *_card;            // over the feed
    SovChapterCard *_veil;                   // the same, on the video that scrolls in
    __weak id<SovFeedPlayer> _under;         // that video
    double _start;                           // TikTok goes on where you left a video last time
    BOOL _waits;                             // the journal's clock does
}

+ (instancetype)shared {
    static SovereignChapters *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _chapters = [NSMutableArray array];
    _of = [NSMutableDictionary dictionary];
    _mayShow = ^BOOL {
        UIViewController *feed = [SovereignSession shared].feedInFront;
        SovereignCalm *calm = [SovereignCalm shared];
        if (!feed || [SovereignSession shared].cover || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
        // Something else decides when these end: the last one, the dark, a playlist.
        if (calm.isLast || calm.depth > 0.05 || [SovereignListen shared].ending) return NO;
        if (feed.presentedViewController || feed.viewIfLoaded.window.rootViewController.presentedViewController) return NO;
        SEL comments = NSSelectorFromString(@"isCommentPanelShowing");    // B16@0:8
        return ![feed respondsToSelector:comments] || !((BOOL (*)(id, SEL))objc_msgSend)(feed, comments);
    };
    return self;
}

+ (BOOL)on { return [SovereignManager on:kChapters] && ![SovereignGood on] && ![SovereignListen on]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kChapters: @NO}];
    [SovereignRegistry addSection:@"Chapters" rows:@[
        @{@"key": kChapters, @"title": @"Chapters", @"was": @"title page natural stop finite end caught up group topics doomscroll",
          @"detail": @"Groups your feed into short sets of videos about the same topic. Between them, there\u2019s a quiet page where you can stop scrolling.",
          @"note": @"Starts with the next videos TikTok loads. If the topics are too mixed, you won\u2019t see any pages."},
    ]];
    SovereignChapters *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(p_covered) name:SovSessionCoverNotification object:nil];
}

- (SovChapter *)chapterOf:(NSString *)item { @synchronized (self) { return item ? _of[item] : nil; } }

// Moves, and may be counted. The rest has its place from TikTok: ads and LIVEs are sold by it.
static BOOL sovMoves(id model) {
    return sovIsVideo(model) && !sovIsLive(model) && ![SovereignVerdict verdictForModel:model].isCommercial && !sovBool(model, @"isUserRecommendBigCard");
}

- (NSArray *)arrange:(NSArray *)page fresh:(BOOL)fresh {
    if (![page isKindOfClass:[NSArray class]] || !page.count) return page;
    if (![SovereignChapters on]) { @synchronized (self) { _open = nil; } return page; }
    @synchronized (self) {
        if (fresh) _open = nil;
        // A refresh can bring along the one that is playing, and the next one is ready below it.
        NSUInteger from = fresh ? 1 : 0;
        for (NSUInteger i = 0; _item && i < page.count; i++) if ([sovString(page[i], @"itemID") isEqual:_item]) from = i + 2;

        NSMutableIndexSet *places = [NSMutableIndexSet indexSet];
        NSMutableArray *rest = [NSMutableArray array];              // in TikTok's order, all the time
        NSMutableDictionary<NSString *, NSMutableArray *> *about = [NSMutableDictionary dictionary];
        NSMutableArray<NSString *> *order = [NSMutableArray array];     // of the subjects, as they first come
        NSMutableDictionary<NSString *, NSString *> *subjects = [NSMutableDictionary dictionary];
        for (NSUInteger i = from; i < page.count; i++) {
            NSString *item = sovMoves(page[i]) ? sovString(page[i], @"itemID") : nil;
            if (!item || subjects[item] || _of[item]) continue;         // sent again: TikTok will drop it
            [places addIndex:i];
            [rest addObject:page[i]];
            NSString *s = SovChapterSubject([SovereignReceipts topicsForModel:page[i]]);
            subjects[item] = s ?: @"";
            if (!s) continue;
            if (!about[s]) { about[s] = [NSMutableArray array]; [order addObject:s]; }
            [about[s] addObject:page[i]];
        }
        NSMutableArray *first = [NSMutableArray array], *last = [NSMutableArray array];
        void (^take)(NSArray *, SovChapter *, NSMutableArray *) = ^(NSArray *videos, SovChapter *c, NSMutableArray *to) {
            for (id m in videos) {
                NSString *item = sovString(m, @"itemID");
                [c.items addObject:item];
                self->_of[item] = c;
                [about[subjects[item]] removeObjectIdenticalTo:m];
                [rest removeObjectIdenticalTo:m];
                [to addObject:m];
            }
        };
        SovChapter *(^make)(NSArray *, NSArray *) = ^SovChapter *(NSArray *names, NSArray *videos) {
            SovChapter *c = [SovChapter new];
            c.subjects = names;
            [self->_chapters addObject:c];
            take(videos, c, last);
            return c;
        };
        // What the last page ended with goes on in this one.
        SovChapter *before = _open.begun ? nil : _open;
        _open = nil;
        if (before) {
            NSMutableArray *more = [NSMutableArray array];
            for (id m in rest) if ([before.subjects containsObject:subjects[sovString(m, @"itemID")]] && before.items.count + more.count < kMost) [more addObject:m];
            take(more, before, first);
        }
        for (NSString *s in order) {
            while (about[s].count >= kFewest) {
                NSUInteger n = about[s].count, size = n <= kMost ? n : n < kMost + kFewest ? n / 2 : kMost;
                _open = make(@[s], [about[s] subarrayWithRange:NSMakeRange(0, size)]);
            }
        }
        // Two small groups make one chapter about two things.
        NSArray<NSString *> *(^largest)(void) = ^{
            return [order sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [@(about[b].count) compare:@(about[a].count)]; }];
        };
        NSArray<NSString *> *two = largest();
        if (two.count > 1 && about[two[1]].count >= 2) {
            NSArray *pair = @[two[0], two[1]];
            NSMutableArray *both = [NSMutableArray array];
            for (id m in rest) if ([pair containsObject:subjects[sovString(m, @"itemID")]]) [both addObject:m];
            _open = make(pair, both);
        }
        // Two or three alike at the end: too few now, but the next page may bring more of them.
        NSString *seed = largest().firstObject;
        if (about[seed].count >= 2) _open = make(@[seed], [about[seed] copy]);

        NSMutableArray *all = [NSMutableArray arrayWithArray:first];
        [all addObjectsFromArray:rest];
        [all addObjectsFromArray:last];
        if (!last.count && !rest.count) _open = before;              // all of the page went into it
        while (_chapters.count > 60) {
            [_of removeObjectsForKeys:_chapters[0].items];
            [_chapters removeObjectAtIndex:0];
        }
        if (all.count != places.count) return page;                 // never
        NSMutableArray *out = [page mutableCopy];
        __block NSUInteger k = 0;
        [places enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) { out[i] = all[k++]; }];
        return out;
    }
}

#pragma mark - Where one begins

// What the feed really holds from here on, not what was planned: TikTok drops doubles, and changes
// its mind about videos you have not reached. nil: no page here.
- (SovChapterCard *)p_pageFor:(id)model {
    NSString *item = sovString(model, @"itemID");
    SovChapter *c = [self chapterOf:item];
    if (!c || c.begun || [item isEqual:_item] || ![SovereignChapters on] || !self.mayShow()) return nil;
    NSArray *list = sovValue(sovValue([SovereignSession shared].feedInFront, @"dataController"), @"dataSource");
    if (![list isKindOfClass:[NSArray class]]) return nil;
    list = [list copy];
    NSUInteger at = [list indexOfObjectPassingTest:^BOOL(id m, NSUInteger i, BOOL *stop) { return m == model || [sovString(m, @"itemID") isEqual:item]; }];
    if (at == NSNotFound || !at || !_item) return nil;      // nobody opens TikTok to a title page
    NSInteger videos = 0, timed = 0;
    double seconds = 0;
    for (NSUInteger i = at; i < list.count; i++) {
        id m = list[i];
        BOOL counts = sovMoves(m) && ![SovereignVerdict verdictForModel:m].shouldDrop && ![SovereignFeedFilter ruleBlocking:m];
        if (!counts) { if (i == at) return nil; continue; }
        if ([self chapterOf:sovString(m, @"itemID")] != c) break;
        videos++;
        double stay = [SovereignReceipts expectedStayForModel:m];
        if (stay > 0) { seconds += stay; timed++; }
    }
    if (videos < kFewest) return nil;
    seconds = timed * 2 >= videos ? seconds * videos / timed : 0;
    return [[SovChapterCard alloc] initWithSubjects:c.subjects after:_in >= 3 ? _now.subjects : nil videos:videos seconds:seconds];
}

// The page comes in with the swipe: until the card lies over the feed, its twin lies on the video.
- (void)willShow:(id<SovFeedPlayer>)player {
    UIViewController *cell = [player respondsToSelector:@selector(container)] ? [player container] : nil;
    if (_veil && _veil.superview == cell.viewIfLoaded) [self p_unveil];
    UIViewController *feed = [SovereignSession shared].feedInFront;
    if (!cell || !feed || cell.parentViewController != feed) return;
    SovChapterCard *page = [self p_pageFor:[player model]];
    if (!page) return;
    [self p_unveil];
    page.userInteractionEnabled = NO;
    page.accessibilityViewIsModal = NO;
    page.accessibilityElementsHidden = YES;
    page.layer.zPosition = 1001;                             // over whatever TikTok adds to the video meanwhile
    page.frame = cell.view.bounds;
    page.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [cell.view addSubview:page];
    _veil = page;
    _under = player;
    [SovereignPlayer mute:player on:YES];
    __weak SovChapterCard *weak = page;                      // whatever happens, this is the longest it stays
    __weak SovereignChapters *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SovereignChapters *s = me; if (weak && s && s->_veil == weak) [s p_unveil]; });
}
- (void)gone:(id<SovFeedPlayer>)player { if (player && player == _under && !_card) [self p_unveil]; }

- (void)p_unveil {
    [_veil removeFromSuperview];
    _veil = nil;
    if (_under) [SovereignPlayer mute:_under on:NO];
    _under = nil;
}

- (void)p_shown:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    NSString *item = sovString(model, @"itemID");
    if (!item || ![n.userInfo[@"forYou"] boolValue] || [item isEqual:_item]) return;
    SovChapterCard *page = [self p_pageFor:model];
    SovChapter *c = [self chapterOf:item];
    @synchronized (self) { _item = [item copy]; c.begun = YES; }
    _in = c && c == _now ? _in + 1 : c ? 1 : 0;
    _now = c;
    if (!page) { [self p_unveil]; return; }
    double t = [_under currentPlaybackTime];
    _start = isfinite(t) && t > 1.5 ? t : 0;
    // Session counts this video and Calm may have the last word; both listen to the same. Then it is our turn.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![item isEqual:self->_item] || self.mayShow == nil || !self.mayShow()) { [self p_unveil]; return; }
        [self p_put:page over:model];
    });
}
// Sovereign itself moves on from this one. If it was the first of a chapter, the next one opens it.
- (void)p_blocked:(NSNotification *)n {
    NSString *item = sovString(n.userInfo[@"model"], @"itemID");
    if (![n.userInfo[@"where"] isEqual:@"on screen"] || !item || ![item isEqual:_item]) return;
    @synchronized (self) { _item = @""; if (_in == 1) _now.begun = NO; }
    _in--;
    [self p_unveil];
}

- (void)p_put:(SovChapterCard *)page over:(id)model {
    SovereignSession *session = [SovereignSession shared];
    __weak SovereignChapters *me = self;
    __weak SovChapterCard *weak = page;
    __weak UIViewController *feed = session.feedInFront;
    page.onTouch = ^{ [me p_rewind]; [me p_unveil]; };
    page.onGo = ^{ [me p_rewind]; [me p_unveil]; [session lift:weak]; };
    page.onBack = ^{
        [me p_unveil];
        [session lift:weak];
        SEL back = NSSelectorFromString(@"scrollToPreviousVideo");       // v16@0:8
        if ([feed respondsToSelector:back]) ((void (*)(id, SEL))objc_msgSend)(feed, back);
    };
    page.onStop = ^{
        // The next card comes up slowly. What it comes over is this page, not the video.
        UIView *behind = [[UIView alloc] initWithFrame:weak.frame];
        behind.backgroundColor = weak.backgroundColor;
        behind.layer.zPosition = weak.layer.zPosition - 1;
        [weak.superview addSubview:behind];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [behind removeFromSuperview]; });
        [me p_rewind];
        [[SovereignCalm shared] rest:SovCalmChapter];
    };
    _card = page;
    [session rest:page];
    if (session.cover != page) { _card = nil; [self p_unveil]; return; }
    [[SovereignJournal shared] covered:model];              // reading a title page is not watching
    _waits = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSettled * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (weak && session.cover == weak) { [me p_rewind]; [me p_unveil]; } });
    // TikTok keeps the screen on while something plays. Nothing does now, so the phone may lock.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (weak && session.cover == weak) UIApplication.sharedApplication.idleTimerDisabled = NO; });
}

// It ran for a moment behind the page.
- (void)p_rewind {
    id<SovFeedPlayer> p = [SovereignPlayer shared].player;
    if (![sovString([p model], @"itemID") isEqual:_item]) return;
    double t = [p currentPlaybackTime];
    if (isfinite(t) && t - _start > 0.05) [p seekToTime:_start completion:^(BOOL ok) {}];
}

// The page was lifted, or another card took its place.
- (void)p_covered {
    if (_card && [SovereignSession shared].cover != _card) { _card = nil; [self p_unveil]; }
    if (!_waits) return;
    dispatch_async(dispatch_get_main_queue(), ^{          // between two cards there is none for a moment
        if (!self->_waits || [SovereignSession shared].cover) return;
        self->_waits = NO;
        [[SovereignJournal shared] resumed:[SovereignHub currentModel]];
    });
}
@end

#pragma mark - The title page

@interface SovSessionCover (Drag) <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIPanGestureRecognizer *stop;       // already wins over every drag of TikTok's
- (void)stopped;
@end

@implementation SovChapterCard {
    BOOL _moving, _left;
}

static UILabel *sovLabel(NSString *text, UIFontTextStyle style, BOOL bold, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    l.font = [UIFont fontWithDescriptor:bold ? [d fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] ?: d : d size:0];
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = color;
    l.text = text;
    return l;
}

- (instancetype)initWithSubjects:(NSArray<NSString *> *)subjects after:(NSArray<NSString *> *)before videos:(NSInteger)videos seconds:(double)seconds {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    NSString *name = SovChapterName(subjects);
    _before = before ? [NSString stringWithFormat:@"Those videos were about %@.", SovChapterName(before)] : nil;
    _title = [NSString stringWithFormat:[before isEqual:subjects] ? @"Next up: more %@" : @"Next up: %@", [before isEqual:subjects] && [name hasPrefix:@"the "] ? [name substringFromIndex:4] : name];
    _text = SovChapterLength(videos, seconds);
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    // Not see-through: it is a page of its own, and the video behind it is still to come.
    self.backgroundColor = [UIColor colorWithWhite:0.035 alpha:1];
    self.stop.cancelsTouchesInView = YES;                    // a swipe that starts on the button is a swipe

    UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:SovChapterSymbol(subjects) withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightLight]]];
    symbol.contentMode = UIViewContentModeCenter;
    symbol.tintColor = UIColor.tertiaryLabelColor;
    UILabel *title = sovLabel(_title, UIFontTextStyleTitle1, YES, [UIColor colorWithWhite:1 alpha:0.86]);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *length = sovLabel(_text, UIFontTextStyleBody, NO, UIColor.secondaryLabelColor);
    length.accessibilityLabel = [_text hasSuffix:@" min"] ? [_text stringByAppendingString:[_text hasSuffix:@" 1 min"] ? @"ute" : @"utes"] : _text;
    NSMutableArray *rows = [NSMutableArray arrayWithObjects:symbol, title, length, nil];
    if (_before) [rows insertObject:sovLabel(_before, UIFontTextStyleBody, NO, UIColor.secondaryLabelColor) atIndex:1];
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:rows];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 8;
    [words setCustomSpacing:22 afterView:symbol];

    __weak SovChapterCard *me = self;
    UIButtonConfiguration *gray = [UIButtonConfiguration grayButtonConfiguration], *plain = [UIButtonConfiguration plainButtonConfiguration];
    gray.title = @"Stop scrolling";
    gray.baseForegroundColor = UIColor.whiteColor;
    gray.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    plain.title = @"Swipe up to keep scrolling";
    plain.image = [UIImage systemImageNamed:@"chevron.compact.up"];
    plain.imagePlacement = NSDirectionalRectEdgeTop;
    plain.imagePadding = 4;
    plain.baseForegroundColor = UIColor.secondaryLabelColor;
    UIButton *stop = [UIButton buttonWithConfiguration:gray primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_stop]; }]];
    UIButton *on = [UIButton buttonWithConfiguration:plain primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me go]; }]];
    on.accessibilityLabel = @"Keep scrolling";
    [stop.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    [on.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[stop, on]];
    buttons.axis = UILayoutConstraintAxisVertical;
    buttons.spacing = 14;
    for (UIView *v in @[words, buttons]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v]; }
    NSLayoutConstraint *wide = [words.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-56], *middle = [words.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-40];
    wide.priority = UILayoutPriorityRequired - 1;
    middle.priority = UILayoutPriorityDefaultLow;
    // Where the cards of Calm have theirs, so a thumb finds them.
    NSLayoutConstraint *low = [buttons.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-100];
    low.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        wide, middle, low, [words.widthAnchor constraintLessThanOrEqualToConstant:380], [words.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [words.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:110],
        [buttons.topAnchor constraintGreaterThanOrEqualToAnchor:words.bottomAnchor constant:24],
        [buttons.widthAnchor constraintEqualToAnchor:words.widthAnchor], [buttons.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
    ]];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(go)];
    tap.delegate = self;
    [self addGestureRecognizer:tap];
    return self;
}
// A tap anywhere goes on, except on the button that does not.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (![g isKindOfClass:[UITapGestureRecognizer class]]) return YES;
    for (UIView *v = touch.view; v && v != self; v = v.superview) if ([v isKindOfClass:[UIControl class]]) return NO;
    return YES;
}

// TikTok's own taps on the page wait for it, or one of them would pause what has just started.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    if ([g isKindOfClass:[UITapGestureRecognizer class]]) return [other isKindOfClass:[UITapGestureRecognizer class]] && ![other.view isDescendantOfView:self];
    return [super gestureRecognizer:g shouldBeRequiredToFailByGestureRecognizer:other];
}

- (void)p_stop {
    if (_left) return;
    _left = YES;
    if (self.onStop) self.onStop();
}

// Up: the page goes and the video under it starts. Down: back to the one before.
- (void)stopped {
    UIPanGestureRecognizer *pan = self.stop;
    BOOL over = pan.state == UIGestureRecognizerStateEnded, off = pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed;
    [self moved:off ? 0 : [pan translationInView:self.superview].y speed:off ? 0 : [pan velocityInView:self.superview].y ended:over || off];
}
- (void)moved:(CGFloat)by speed:(CGFloat)speed ended:(BOOL)ended {
    if (_left) return;
    if (!_moving) { _moving = YES; if (self.onTouch) self.onTouch(); }
    if (!UIAccessibilityIsReduceMotionEnabled()) self.transform = CGAffineTransformMakeTranslation(0, by < 0 ? by : by * 0.3);
    if (!ended) return;
    _moving = NO;
    if ((by < -90 && speed < 200) || (by < -20 && speed < -450)) { [self go]; return; }
    if ((by > 90 && speed > -200) || (by > 20 && speed > 450)) { _left = YES; if (self.onBack) self.onBack(); return; }
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)go {
    if (_left) return;
    _left = YES;
    if (!UIAccessibilityIsReduceMotionEnabled())
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ self.transform = CGAffineTransformMakeTranslation(0, -self.bounds.size.height); } completion:nil];
    if (self.onGo) self.onGo();
}
- (BOOL)accessibilityPerformEscape { [self go]; return YES; }
- (BOOL)accessibilityScroll:(UIAccessibilityScrollDirection)to {      // three fingers, as between two videos
    if (to == UIAccessibilityScrollDirectionDown) { [self go]; return YES; }
    if (to == UIAccessibilityScrollDirectionUp && !_left) { _left = YES; if (self.onBack) self.onBack(); return YES; }
    return NO;
}
@end
