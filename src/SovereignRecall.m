#import "SovereignRecall.h"
#import "SovereignAdvance.h"
#import "SovereignCalm.h"
#import "SovereignGood.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignSheet.h"
#import <objc/message.h>

static NSString *const kRecall = @"sov_calm_recall";
static NSString *const kDay = @"sov_calm_recallDay";       // the last one it asked on, like 20261228
static const NSInteger kAfter = 25, kLately = 10;
static const double kLooked = 3;                           // shorter than this nobody can be expected to know

@implementation SovRecallPick
+ (instancetype)from:(id)model {
    if (!sovIsVideo(model) || sovIsLive(model)) return nil;
    id video = sovValue(model, @"video");
    id list = sovValue(sovValue(video, @"coverURL") ?: sovValue(video, @"originCover"), @"originURLList");
    if (![list isKindOfClass:[NSArray class]] || ![list count]) return nil;
    SovRecallPick *p = [self new];
    p.item = sovString(model, @"itemID");
    p.covers = list;
    p.handle = sovString(sovValue(model, @"author"), @"customID") ?: sovString(sovValue(model, @"author"), @"uniqueID");
    p.caption = sovString(model, @"descriptionString");
    return p.item ? p : nil;
}
@end

@implementation SovereignRecall {
    NSMutableArray<SovRecallPick *> *_lately;              // the last one is on screen
    NSMutableSet<NSString *> *_seen;
    NSString *_item;
    NSDate *_since, *_last;
    NSUInteger _turn;                                      // of making the three ready
    BOOL _making;
}

+ (instancetype)shared {
    static SovereignRecall *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _lately = [NSMutableArray array];
    _seen = [NSMutableSet set];
    _clock = ^{ return [NSDate date]; };
    _mayAsk = ^BOOL {
        SovereignSession *s = [SovereignSession shared];
        SovereignCalm *calm = [SovereignCalm shared];
        UIViewController *feed = s.feedInFront;
        if (!feed || s.cover || calm.line || calm.isLast || calm.depth > 0 || [SovereignListen on] || [SovereignGood on]) return NO;
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
        if (feed.presentedViewController || feed.viewIfLoaded.window.rootViewController.presentedViewController) return NO;
        if (sovIsLive(sovValue(feed, @"currentAweme"))) return NO;
        SEL comments = NSSelectorFromString(@"isCommentPanelShowing");    // B16@0:8
        if ([feed respondsToSelector:comments] && ((BOOL (*)(id, SEL))objc_msgSend)(feed, comments)) return NO;
        return NSProcessInfo.processInfo.systemUptime - [SovereignAdvance shared].touchedAt < 5;        // they swiped, it did not come by itself
    };
    // As in SovereignAhead.m: AWEHotListDataController.dataSource is what the list shows, row by row.
    _ahead = ^NSArray * {
        UIViewController *feed = [SovereignSession shared].feedInFront;
        NSArray *list = sovValue(sovValue(feed, @"dataController"), @"dataSource");
        id now = sovValue(feed, @"currentAweme");
        if (![list isKindOfClass:[NSArray class]] || !now) return nil;
        list = [list copy];
        NSUInteger at = [list indexOfObjectIdenticalTo:now];
        return at == NSNotFound ? nil : [list subarrayWithRange:NSMakeRange(at + 1, list.count - at - 1)];
    };
    _load = ^(NSArray *covers, void (^done)(UIImage *)) { SovLoadPicture(covers, done); };
    _show = ^(SovRecallCard *card) {
        __weak SovRecallCard *weak = card;
        card.onOn = ^{ [[SovereignSession shared] lift:weak]; };
        card.onEnough = ^{ [[SovereignCalm shared] rest:SovCalmLeft]; };
        [[SovereignSession shared] rest:card];
    };
    return self;
}
+ (BOOL)on { return [SovereignManager on:kRecall]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kRecall: @NO}];
    [SovereignRegistry addSection:@"Noticing time" rows:@[
        @{@"key": kRecall, @"title": @"Ask which video I just saw", @"detail": @"Once a day, after 25 videos, Sovereign shows you three pictures and asks which video you just saw.", @"was": @"memory quiz blur remember doomscroll",
          @"skip": @"This depends on what you like"},
    ]];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:[self shared] selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:[self shared] selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
}

- (NSInteger)p_today {
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:self.clock()];
    return c.year * 10000 + c.month * 100 + c.day;
}
- (void)p_drop { _ready = nil; _making = NO; _turn++; }

- (void)p_shown:(NSNotification *)n {
    if (![SovereignRecall on]) return;
    id model = n.userInfo[@"model"];
    NSString *item = sovString(model, @"itemID");
    if (!item || [item isEqual:_item]) return;
    NSDate *now = self.clock();
    if (_last && fabs([now timeIntervalSinceDate:_last]) > SovSessionGap) {      // a new sitting
        [_lately removeAllObjects]; [_seen removeAllObjects];
        _videos = 0;
        [self p_drop];
    } else if (_since && [_lately.lastObject.item isEqual:_item]) _lately.lastObject.stay += [now timeIntervalSinceDate:_since];
    _item = item;
    _since = _last = now;
    if (![n.userInfo[@"forYou"] boolValue] || !sovIsVideo(model) || [_seen containsObject:item]) return;
    [_seen addObject:item];
    _videos++;
    SovRecallPick *p = [SovRecallPick from:model] ?: [SovRecallPick new];        // without a picture it still is one of the ten
    p.item = item;
    [_lately addObject:p];
    if (_lately.count > kLately + 1) [_lately removeObjectAtIndex:0];
    if (_videos < kAfter - 1 || [NSUserDefaults.standardUserDefaults integerForKey:kDay] == [self p_today]) return;
    if (_ready && ![self p_holds]) [self p_drop];
    if (!_ready) { if (!_making) [self p_make]; return; }
    if (_videos < kAfter) return;
    // A moment later: a limit may end the sitting with this same video, and that comes first.
    dispatch_async(dispatch_get_main_queue(), ^{ [self p_ask]; });
}
- (void)p_blocked:(NSNotification *)n {
    NSString *item = sovString(n.userInfo[@"model"], @"itemID");
    if (![n.userInfo[@"where"] isEqual:@"on screen"] || ![_lately.lastObject.item isEqual:item]) return;
    [_lately removeLastObject];                            // gone at once: nobody saw that
    _videos--;
}

// Still one of the last ten, and the other two still new.
- (BOOL)p_holds {
    for (SovRecallPick *p in _ready) {
        BOOL lately = NO;
        for (SovRecallPick *l in _lately) lately |= l != _lately.lastObject && [l.item isEqual:p.item];
        if (p.seen ? !lately : [_seen containsObject:p.item]) return NO;
    }
    return _ready.count == 3;
}

- (void)p_make {
    NSMutableArray<SovRecallPick *> *known = [NSMutableArray array];
    // Not the one on screen, and not the oldest, which is out of the ten by the time it asks.
    for (NSUInteger i = _lately.count > kLately ? 1 : 0; i + 1 < _lately.count; i++) if (_lately[i].covers.count && _lately[i].stay >= kLooked) [known addObject:_lately[i]];
    if (!known.count) return;
    SovRecallPick *was = known[arc4random_uniform((uint32_t)known.count)];
    // From the far end of what is loaded, so that it is not the very next video.
    NSMutableArray<SovRecallPick *> *three = [NSMutableArray arrayWithObject:was];
    for (id m in [self.ahead() reverseObjectEnumerator]) {
        SovRecallPick *p = [SovRecallPick from:m];
        if (!p || [_seen containsObject:p.item] || [SovereignVerdict verdictForModel:m].shouldDrop) continue;
        BOOL same = NO;
        for (SovRecallPick *t in three) same |= [t.item isEqual:p.item] || (p.handle && [t.handle isEqual:p.handle]) || [t.covers.firstObject isEqual:p.covers.firstObject];
        if (!same) [three addObject:p];
        if (three.count == 3) break;
    }
    if (three.count < 3) return;                           // the next video tries again
    was.seen = YES;
    [three exchangeObjectAtIndex:0 withObjectAtIndex:arc4random_uniform(3)];
    _making = YES;
    NSUInteger mine = ++_turn;
    __block NSInteger left = 3;
    __block BOOL all = YES;
    __weak SovereignRecall *me = self;
    for (SovRecallPick *p in three) self.load(p.covers, ^(UIImage *image) {
        p.image = image;
        all = all && image;
        if (--left == 0) [me p_made:all ? three : nil turn:mine];
    });
}
- (void)p_made:(NSArray *)three turn:(NSUInteger)turn {
    if (turn != _turn) return;
    _making = NO;
    _ready = three;
}

- (void)p_ask {
    if (!_ready || ![self p_holds] || !self.mayAsk()) return;
    [NSUserDefaults.standardUserDefaults setInteger:[self p_today] forKey:kDay];
    NSArray *three = _ready;
    [self p_drop];
    self.show([[SovRecallCard alloc] initWithPicks:three]);
}
@end

#pragma mark - The card

@implementation SovRecallCard {
    NSArray<SovRecallPick *> *_picks;
    NSMutableArray<UIButton *> *_covers;
    UILabel *_head, *_line;
    UIButton *_unsure, *_enough, *_go;
    BOOL _answered, _gone;
}

static UILabel *sovWords(UIFontTextStyle style, BOOL bold, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    l.font = [UIFont fontWithDescriptor:bold ? [d fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] ?: d : d size:0];
    l.adjustsFontForContentSizeCategory = YES;
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 0;
    l.textColor = color;
    return l;
}
static UIButton *sovPress(NSString *title, BOOL white, dispatch_block_t then) {
    UIButtonConfiguration *c = white ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration plainButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.baseBackgroundColor = white ? UIColor.whiteColor : UIColor.clearColor;
    c.baseForegroundColor = white ? UIColor.blackColor : UIColor.secondaryLabelColor;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { then(); }]];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:white ? 52 : 44].active = YES;
    return b;
}

- (instancetype)initWithPicks:(NSArray<SovRecallPick *> *)picks {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _picks = [picks copy];
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    UIView *dark = [UIView new];
    dark.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    for (UIView *v in @[back, dark]) {
        v.frame = self.bounds;
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:v];
    }
    __weak SovRecallCard *me = self;
    _head = sovWords(UIFontTextStyleTitle2, YES, [UIColor colorWithWhite:1 alpha:0.9]);
    _head.text = _title = @"Which of these videos did you just see?";
    _head.accessibilityTraits |= UIAccessibilityTraitHeader;
    _line = sovWords(UIFontTextStyleBody, NO, UIColor.secondaryLabelColor);
    _line.text = _text = @"You saw one of these in your last ten videos.";
    UIStackView *row = [UIStackView new];
    row.spacing = 12;
    row.distribution = UIStackViewDistributionFillEqually;
    _covers = [NSMutableArray array];
    [_picks enumerateObjectsUsingBlock:^(SovRecallPick *p, NSUInteger i, BOOL *stop) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setImage:p.image forState:UIControlStateNormal];
        b.imageView.contentMode = UIViewContentModeScaleAspectFill;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
        b.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
        b.adjustsImageWhenHighlighted = NO;
        b.clipsToBounds = YES;
        b.layer.cornerRadius = 16; b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor; b.layer.borderWidth = 1;
        b.accessibilityIgnoresInvertColors = YES;
        b.accessibilityLabel = [NSString stringWithFormat:@"@%@, %@", p.handle ?: @"somebody", p.caption ?: @"a video"];
        [b addAction:[UIAction actionWithHandler:^(UIAction *a) { [me answer:i]; }] forControlEvents:UIControlEventTouchUpInside];
        [b.heightAnchor constraintEqualToAnchor:b.widthAnchor multiplier:1.5].active = YES;
        [b setContentCompressionResistancePriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisHorizontal];     // a cover is larger than its place
        [b setContentCompressionResistancePriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisVertical];
        [row addArrangedSubview:b];
        [self->_covers addObject:b];
    }];
    _unsure = sovPress(@"Not sure", NO, ^{ [me answer:-1]; });
    _enough = sovPress(@"I\u2019m done scrolling for now", YES, ^{ if (me.onEnough) me.onEnough(); });
    _go = sovPress(@"Keep scrolling", NO, ^{ [me p_go]; });
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[_head, _line]], *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_unsure, _enough, _go]];
    for (UIStackView *s in @[words, buttons]) { s.axis = UILayoutConstraintAxisVertical; s.spacing = 8; }
    _enough.hidden = _go.hidden = YES;
    for (UIView *v in @[words, row, buttons]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v]; }
    NSLayoutConstraint *wide = [row.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-40], *full = [buttons.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-56];
    wide.priority = full.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        wide, full, [row.widthAnchor constraintLessThanOrEqualToConstant:420], [buttons.widthAnchor constraintLessThanOrEqualToConstant:380],
        [row.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-40], [buttons.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-56],
        [row.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [row.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-16],
        [words.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [words.widthAnchor constraintLessThanOrEqualToAnchor:self.widthAnchor constant:-56], [words.bottomAnchor constraintEqualToAnchor:row.topAnchor constant:-30],
        [buttons.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [buttons.topAnchor constraintEqualToAnchor:row.bottomAnchor constant:26],
    ]];
    // Anywhere else, tapped or swiped: not now.
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(skip)];
    [dark addGestureRecognizer:tap];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(p_panned:)];
    [self addGestureRecognizer:pan];
    return self;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _head);
}

- (void)p_go { if (_gone) return; _gone = YES; if (self.onOn) self.onOn(); }
- (void)skip { if (!_answered || _blurred) [self p_go]; }
- (void)p_panned:(UIPanGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateEnded) [self skip]; }
- (BOOL)accessibilityPerformEscape { [self skip]; return YES; }

- (void)answer:(NSInteger)index {
    if (_answered || _gone) return;
    _answered = YES;
    NSUInteger right = [_picks indexOfObjectPassingTest:^BOOL(SovRecallPick *p, NSUInteger i, BOOL *stop) { return p.seen; }];
    if (right == NSNotFound) { [self p_go]; return; }
    BOOL knew = index == (NSInteger)right;
    _blurred = !knew;
    NSArray *where = @[@"the first picture", @"the picture in the middle", @"the last picture"];
    _title = knew ? @"Yes, that\u2019s the video" : @"The videos are starting to blur together";
    _text = knew ? @"You\u2019re still paying attention." : [NSString stringWithFormat:@"The right answer was %@.", right < where.count ? where[right] : @"another video"];
    void (^change)(void) = ^{
        self->_head.text = self->_title;
        self->_line.text = self->_text;
        [self->_covers enumerateObjectsUsingBlock:^(UIButton *b, NSUInteger i, BOOL *stop) {
            b.userInteractionEnabled = NO;
            b.alpha = i == right ? 1 : 0.3;
            b.layer.borderColor = [UIColor colorWithWhite:1 alpha:i == right ? 0.95 : 0.14].CGColor;
            b.layer.borderWidth = i == right ? 2.5 : 1;
        }];
        self->_unsure.hidden = YES;
        self->_enough.hidden = self->_go.hidden = knew;
    };
    [UIView transitionWithView:self duration:0.35 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [NSString stringWithFormat:@"%@. %@", _title, _text]);
    if (!knew) return;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self p_sparkleOn:_covers[right]];
    __weak SovRecallCard *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me p_go]; });
}
- (void)p_sparkleOn:(UIView *)cover {
    [self layoutIfNeeded];
    UIImageView *s = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightRegular]]];
    s.tintColor = [UIColor colorWithRed:1 green:0.89 blue:0.55 alpha:1];
    s.layer.shadowColor = s.tintColor.CGColor; s.layer.shadowOpacity = 0.7; s.layer.shadowRadius = 10; s.layer.shadowOffset = CGSizeZero;
    CGRect r = [cover convertRect:cover.bounds toView:self];
    s.center = CGPointMake(CGRectGetMaxX(r) - 8, CGRectGetMinY(r) + 4);
    [self addSubview:s];
    s.alpha = 0;
    if (UIAccessibilityIsReduceMotionEnabled()) { [UIView animateWithDuration:0.3 animations:^{ s.alpha = 1; }]; return; }
    s.transform = CGAffineTransformRotate(CGAffineTransformMakeScale(0.2, 0.2), -0.6);
    [UIView animateWithDuration:0.6 delay:0.05 usingSpringWithDamping:0.5 initialSpringVelocity:0.6 options:0 animations:^{ s.alpha = 1; s.transform = CGAffineTransformIdentity; } completion:nil];
}
@end
