#import "SovereignGood.h"
#import "SovereignMeet.h"
#import "SovereignAdvance.h"
#import "SovereignBreath.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignSession.h"
#import "SovereignTopics.h"
#import <objc/message.h>
#import <stdatomic.h>

static NSString *const kGood = @"sov_good";
static const double kBar = 0.55;                 // a second one of the same page has to be this good
static const NSInteger kInARow = 10;             // skipped on screen before one may stay
static const NSTimeInterval kCount = 2.5;        // on screen this long, it was one of the ten

static atomic_bool sovPicking;

#pragma mark - What you stay for

@implementation SovTaste {
    NSDictionary<NSString *, NSArray<NSNumber *> *> *_makers, *_topics;    // @[how many, how much more than usual]
}

+ (instancetype)tasteFrom:(NSArray<NSArray *> *)rows {
    SovTaste *t = [self new];
    NSMutableDictionary<NSString *, NSMutableArray<NSNumber *> *> *makers = [NSMutableDictionary dictionary], *topics = [NSMutableDictionary dictionary];
    double sum = 0;
    NSInteger n = 0;
    for (NSArray *r in rows) {
        if (r.count < 5) continue;
        double length = [r[2] respondsToSelector:@selector(doubleValue)] ? [r[2] doubleValue] : 0, seconds = [r[3] respondsToSelector:@selector(doubleValue)] ? [r[3] doubleValue] : 0;
        double times = [r[4] respondsToSelector:@selector(doubleValue)] ? MAX([r[4] doubleValue], 1) : 1;
        if (length < 3) continue;
        // How much of it you saw, a long one that held you for a minute counting as all of it.
        double saw = MIN(MAX(seconds / times / length, seconds / times / 60), 1.3);
        sum += saw; n++;
        void (^add)(NSMutableDictionary *, NSString *) = ^(NSMutableDictionary *to, NSString *key) {
            NSMutableArray *a = to[key] ?: (to[key] = [NSMutableArray array]);
            if (a.count < 40) [a addObject:@(saw)];
        };
        if ([r[0] isKindOfClass:[NSString class]] && [r[0] length]) add(makers, r[0]);
        if ([r[1] isKindOfClass:[NSString class]]) for (NSString *x in [r[1] componentsSeparatedByString:@"\n"]) if (x.length) add(topics, sovTopicKey(x));
    }
    double usual = n ? sum / n : 0.4;
    NSDictionary *(^weigh)(NSDictionary *) = ^NSDictionary *(NSDictionary<NSString *, NSArray<NSNumber *> *> *from) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        [from enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSArray<NSNumber *> *a, BOOL *stop) {
            double mean = [[a valueForKeyPath:@"@avg.self"] doubleValue], c = a.count;
            d[k] = @[@(c), @((mean - usual) * c / (c + 6))];                // some six of them before it says much
        }];
        return d;
    };
    t->_makers = weigh(makers);
    t->_topics = weigh(topics);
    t->_videos = n;
    return t;
}

- (double)for:(NSString *)handle topics:(NSArray<NSString *> *)topics why:(NSString **)why {
    double best = 0, sum = 0;
    NSInteger n = 0;
    NSArray *m = handle ? _makers[handle] : nil;
    if (m) { sum += 1.2 * [m[1] doubleValue]; n++; best = [m[1] doubleValue]; if (why && best > 0.12) *why = [@"You usually watch @" stringByAppendingString:handle]; }
    for (NSString *t in topics) {
        NSArray *x = _topics[sovTopicKey(t)];
        if (!x) continue;
        sum += [x[1] doubleValue]; n++;
        if ([x[1] doubleValue] > best) { best = [x[1] doubleValue]; if (why && best > 0.08) *why = [@"You usually watch " stringByAppendingString:t]; }
    }
    return n ? MIN(MAX(0.5 + 1.4 * sum / n, 0), 1) : 0.5;
}
@end

#pragma mark - Which ones

@implementation SovereignGood {
    __weak UIViewController *_feed;
    SovListenPill *_pill;
    NSMutableSet<NSString *> *_picked, *_counted, *_weighed;        // on `self`; any thread
    NSString *_item, *_note;
    NSInteger _misses;
    NSUInteger _turn;
    NSDate *_left;
}

+ (instancetype)shared {
    static SovereignGood *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; s->_picked = [NSMutableSet set]; s->_counted = [NSMutableSet set]; s->_weighed = [NSMutableSet set]; });
    return s;
}
+ (BOOL)on { return atomic_load(&sovPicking) && [SovereignManager on:kGood]; }

// Where x lies between "hardly any" and "very many", on a scale that doubles.
static double sovBetween(double x, double low, double high) { return x <= 0 ? 0 : MIN(MAX(log(x / low) / log(high / low), 0), 1); }

+ (double)othersThink:(id)s why:(NSString **)why {
    double plays = sovInteger(s, @"playCount"), likes = sovInteger(s, @"diggCount"), saves = sovInteger(s, @"favoriteCount"), shares = sovInteger(s, @"shareCount");
    if (likes < 200) return -1;                          // friends and family
    double saved, liked, shared;
    if (plays > likes) {
        liked = sovBetween(likes / plays, 0.02, 0.20);
        saved = sovBetween(saves / plays, 0.001, 0.03);
        shared = sovBetween(shares / plays, 0.0005, 0.02);
    } else {                                             // not said how often it was played: then for each like
        liked = 0.5;
        saved = sovBetween(saves / likes, 0.02, 0.5);
        shared = sovBetween(shares / likes, 0.01, 0.3);
    }
    if (why) *why = saved > 0.72 && saved >= shared ? @"A lot of people saved this video" : shared > 0.78 ? @"A lot of people shared this video" : liked > 0.8 ? @"Most people who saw this video liked it" : nil;
    return 0.45 * saved + 0.35 * liked + 0.2 * shared;
}

+ (double)worthOf:(id)model taste:(SovTaste *)taste why:(NSString **)why {
    if (!sovIsVideo(model) || sovIsLive(model)) return -1;
    if ([SovereignVerdict verdictForModel:model].shouldDrop) return -1;
    NSString *caption = sovString(model, @"descriptionString");
    static NSRegularExpression *bait; static dispatch_once_t once;
    dispatch_once(&once, ^{ bait = [NSRegularExpression regularExpressionWithPattern:@"wait (for it|till|until)|like (for|if)|follow (for|me|if)|comment (\"|for|if)|link in bio|part \\d+ (soon|tomorrow)|you won.t believe" options:NSRegularExpressionCaseInsensitive error:nil]; });
    NSString *others = nil, *yours = nil;
    double crowd = [self othersThink:sovValue(model, @"statistics") why:&others];
    double you = [taste for:sovString(sovValue(model, @"author"), @"customID") topics:[SovereignReceipts topicsForModel:model] why:&yours] ;
    if (!taste) you = 0.5;
    double length = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0, stay = [SovereignReceipts expectedStayForModel:model];
    double guess = stay < 0 || length <= 0 ? 0.4 : MIN(MAX(stay / length, stay / 45), 1);
    double worth = 0.45 * (crowd < 0 ? 0.35 : crowd) + 0.3 * you + 0.25 * guess;
    if (caption && [bait firstMatchInString:caption options:0 range:NSMakeRange(0, caption.length)]) worth -= 0.15;
    if (why) *why = yours && you - 0.5 > crowd - 0.6 ? yours : others ?: yours ?: (guess > 0.75 ? @"TikTok thinks you\u2019ll love this video" : nil);
    return MAX(worth, 0);
}

+ (void)chooseFrom:(NSMutableArray *)page dropped:(NSMutableArray *)dropped {
    if (![self on]) return;
    SovereignGood *me = [self shared];
    SovTaste *taste = me.taste;
    NSMutableArray<NSArray *> *all = [NSMutableArray array];
    for (id m in page) if (sovString(m, @"itemID")) [all addObject:@[m, @([self worthOf:m taste:taste why:nil])]];
    if (!all.count) return;
    [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    SovereignReason *why = [SovereignReason text:@"The other videos were better than this one" source:@"feed.good"];
    NSUInteger kept = 0;
    @synchronized (me) {
        me->_looked += all.count;
        for (NSArray *a in all) {
            double worth = [a[1] doubleValue];
            BOOL stays = worth >= 0 && (kept == 0 || (kept == 1 && worth >= kBar && all.count >= 6));
            if (stays) { kept++; [me->_picked addObject:sovString(a[0], @"itemID")]; continue; }
            [page removeObjectIdenticalTo:a[0]];
            [dropped addObject:@[a[0], why]];
        }
    }
}

+ (SovereignReason *)reasonToSkip:(id)model {
    if (![self on] || !model) return nil;
    SovereignGood *me = [self shared];
    NSString *item = sovString(model, @"itemID");
    @synchronized (me) { if (item && ([me->_picked containsObject:item] || [me->_counted containsObject:item])) return nil; }
    // Loaded before it was switched on. It may be a good one as well.
    if ([self worthOf:model taste:me.taste why:nil] >= kBar || me->_misses >= kInARow) return nil;
    return [SovereignReason text:@"You asked for only the good videos" source:@"feed.good"];
}

#pragma mark - Starting and stopping

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kGood: @YES}];
    SovereignGood *me = [self shared];
    [SovereignHub addMenu:@"Just the good ones" symbol:@"sparkles" order:44
                  visible:^BOOL { return [SovereignManager on:kGood] && ![SovereignGood on]; }
                    items:^NSArray<UIMenuElement *> *(id model, UIViewController *(^from)(void)) {
        NSMutableArray *a = [NSMutableArray array];
        for (NSNumber *n in @[@5, @10, @20]) [a addObject:[UIAction actionWithTitle:[NSString stringWithFormat:@"The best %@", n] image:nil identifier:nil handler:^(UIAction *x) { [me start:n.integerValue]; }]];
        return a;
    } handler:^(id model, UIViewController *from) { [me start:10]; }];
    [SovereignHub addAction:@"Back to all videos" symbol:@"stop.circle" order:44 visible:^BOOL { return [SovereignGood on]; } handler:^(id model, UIViewController *from) { [me stop]; }];
    [SovereignRegistry addSection:@"Just the good ones" rows:@[
        @{@"key": kGood, @"title": @"Just the good ones", @"was": @"best of highlights curated finite quality top picks doomscroll",
          @"detail": @"In the Sovereign menu. Sovereign picks ten videos out of about a hundred, based on what people save and what you usually watch. After those ten, your feed stops."},
    ]];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(p_covered) name:SovSessionCoverNotification object:nil];
    [nc addObserver:me selector:@selector(p_left) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:me selector:@selector(p_back) name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)start:(NSInteger)videos {
    [SovereignMeet used:@"good"];
    if ([SovereignListen on]) [[SovereignListen shared] stop];
    @synchronized (self) { [_picked removeAllObjects]; [_counted removeAllObjects]; [_weighed removeAllObjects]; _looked = 0; }
    _wanted = MAX(videos, 1);
    _seen = 0; _misses = 0; _item = nil;
    _turn++;
    atomic_store(&sovPicking, true);
    [self p_note:@"Looking for good videos"];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    NSUInteger turn = _turn;
    void (^go)(void) = ^{
        if (turn != self->_turn || ![SovereignGood on] || !self->_feed) return;
        id now = sovValue(self->_feed, @"currentAweme");
        if ([SovereignGood reasonToSkip:now]) ((void (*)(id, SEL))objc_msgSend)(self->_feed, NSSelectorFromString(@"scrollToNextVideo"));
        else [self p_came:now];
    };
    if (self.taste.videos || ![SovereignJournal isOn]) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), go); return; }
    [[SovereignJournal shared] ask:@"SELECT handle, topics, length, seconds, times FROM video WHERE seen IS NOT NULL AND length > 0 ORDER BY seen DESC LIMIT 1500" with:@[] then:^(NSArray<NSArray *> *rows) {
        self.taste = [SovTaste tasteFrom:rows];
        go();
    }];
}

- (void)stop {
    if (!atomic_load(&sovPicking)) return;
    atomic_store(&sovPicking, false);
    _turn++;
    [self draw];
    [[UIImpactFeedbackGenerator new] impactOccurred];
}

- (void)p_shown:(NSNotification *)n {
    if (![SovereignGood on] || ![n.userInfo[@"forYou"] boolValue]) return;
    [self p_came:n.userInfo[@"model"]];
}
- (void)p_came:(id)model {
    NSString *item = sovString(model, @"itemID");
    if (!item || [item isEqual:_item]) return;
    // Loaded before it was switched on, so no page has counted it.
    @synchronized (self) { if (![_picked containsObject:item] && ![_counted containsObject:item] && ![_weighed containsObject:item]) { [_weighed addObject:item]; _looked++; } }
    if ([SovereignGood reasonToSkip:model]) { _misses++; return; }       // on its way out
    _item = item;
    _misses = 0;
    BOOL known;
    @synchronized (self) { known = [_counted containsObject:item]; }
    if (known) return;
    if (_seen >= _wanted) { [self p_over]; return; }
    NSString *why = nil;
    [SovereignGood worthOf:model taste:self.taste why:&why];
    // One that is left at once is not one of the ten.
    NSUInteger turn = _turn;
    __weak SovereignGood *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kCount * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SovereignGood *s = me;
        if (!s || turn != s->_turn || ![SovereignGood on] || ![item isEqual:s->_item]) return;
        @synchronized (s) { [s->_counted addObject:item]; }
        s->_seen++;
        [s draw];
    });
    [self p_note:why];
}
- (void)p_blocked:(NSNotification *)n { if ([sovString(n.userInfo[@"model"], @"itemID") isEqual:_item]) _item = nil; }

- (void)p_over {
    NSInteger seen = _seen, looked = _looked;
    [self stop];
    SovereignSession *session = [SovereignSession shared];
    if (!session.feedInFront) return;
    SovCalmCard *card = [[SovCalmCard alloc] initWithPicked:seen of:MAX(looked, seen)];
    __weak SovCalmCard *weak = card;
    __weak SovereignGood *me = self;
    card.onBack = ^{ [session lift:weak]; };
    card.onMore = ^{ [session lift:weak]; [me start:seen]; };
    [session rest:card];
}
// Half an hour later nobody remembers that these were the good ones.
- (void)p_left { _left = [NSDate date]; }
- (void)p_back {
    if (_left && -_left.timeIntervalSinceNow > SovSessionGap) [self stop];
    _left = nil;
}
// Another card came: a session that ran out, or bedtime.
// Not for the breath: whoever opens the feed after it goes on where they were.
- (void)p_covered { SovSessionCover *c = [SovereignSession shared].cover; if ([SovereignGood on] && c && ![c isKindOfClass:[SovBreathCard class]]) [self stop]; }

#pragma mark - The pill

- (void)feedAppeared:(UIViewController *)feed {
    Class forYou = NSClassFromString(@"AWEHotListDataController");
    if (!forYou || ![sovValue(feed, @"dataController") isKindOfClass:forYou]) return;
    _feed = feed;
    [self draw];
}
- (void)p_note:(NSString *)text {
    _note = text;
    [self draw];
    if (!text) return;
    __weak SovereignGood *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SovereignGood *s = me; if (s && s->_note == text) { s->_note = nil; [s draw]; } });
}
- (void)draw {
    UIView *host = _feed.viewIfLoaded;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    SovListenPill *pill = _pill;
    if (!host.window || ![SovereignGood on]) {
        if (!pill) return;
        _pill = nil;
        pill.userInteractionEnabled = NO;
        [UIView animateWithDuration:0.25 animations:^{ pill.alpha = 0; } completion:^(BOOL done) { [pill removeFromSuperview]; }];
        return;
    }
    if (pill.superview != host) {
        [pill removeFromSuperview];
        _pill = pill = [SovListenPill buttonWithType:UIButtonTypeCustom];
        [pill addTarget:self action:@selector(stop) forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:pill];
        CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
        [NSLayoutConstraint activateConstraints:@[
            [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:host.topAnchor constant:host.window.safeAreaInsets.top + 52 - (above > 0 && above < 150 ? above : 0)],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
        ]];
    }
    NSInteger at = MIN(_seen + 1, _wanted);
    @synchronized (self) { if (_item && [_counted containsObject:_item]) at = _seen; }
    NSString *text = _item ? [NSString stringWithFormat:@"%ld of %ld", (long)MAX(at, 1), (long)_wanted] : _note ?: @"Looking";
    if (_item && _note) text = [text stringByAppendingFormat:@"  %@", _note];
    [pill showText:text spoken:text symbol:@"sparkles"];
}
@end
