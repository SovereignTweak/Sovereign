#import "SovereignReel.h"
#import "SovereignAdvance.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignPlayer.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Read in 48.3.0, in -[AWEFeedModuleService aweAwemeDetailTableViewControllerWithDataController:
// initialIndex:referString:enterFrom:logExtraDict:], which is what a tap on a profile's grid calls:
//   +[TTKFeedContainerConfigrationGenerator detailFeedConfigration]   @16@0:8   TikTok's spelling
//   configuration.context.referString = refer
//   -[AWENewAwemeDetailTableViewController initWithDataController:initialIndex:referString:
//       enterFrom:logExtraDict:disableInteraction:configuration:]     @68@0:8@16q24@32@40@48B56@60
// The page asks its list to load once (-[TTKFeedDetailDataService initialFetch]) and waits for
// the answer, a block (NSArray *, NSError *). AWEListDataController itself never answers, so
// this list says at once: here they are, and that is all.
@protocol SovDetailPage
- (id)initWithDataController:(id)data initialIndex:(NSInteger)index referString:(NSString *)refer enterFrom:(NSString *)place
                logExtraDict:(NSDictionary *)extra disableInteraction:(BOOL)off configuration:(id)configuration;
@end

static char kReel;
static const CGFloat kPull = 70;         // this far up on the last video means: what is next?

@interface SovereignReel ()
@property (nonatomic, readwrite, copy) NSArray *videos;
@property (nonatomic, readwrite) NSInteger at;
@property (nonatomic, weak) UIViewController *page;
@property (nonatomic, strong) SovReelEnd *end;
@property (nonatomic) BOOL listening;
@end

static void sovSet(id obj, NSString *setter, BOOL on) {
    SEL s = NSSelectorFromString(setter);
    if ([obj respondsToSelector:s]) ((void (*)(id, SEL, BOOL))objc_msgSend)(obj, s, on);
}
static BOOL sovGive(id obj, NSString *setter, id value) {
    SEL s = NSSelectorFromString(setter);
    if (![obj respondsToSelector:s]) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(obj, s, value);
    return YES;
}
static void sovDo(id obj, NSString *what) {
    SEL s = NSSelectorFromString(what);
    if ([obj respondsToSelector:s]) ((void (*)(id, SEL))objc_msgSend)(obj, s);
}

static Class sovCompleteList(void) {
    static Class made;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class base = NSClassFromString(@"AWEListDataController");
        if (!base) return;
        made = objc_allocateClassPair(base, "SovCompleteList", 0);
        void (^all)(id, id) = ^(id me, void (^done)(NSArray *, NSError *)) { if (done) done([sovValue(me, @"dataSource") copy], nil); };
        void (^none)(id, id) = ^(id me, void (^done)(NSArray *, NSError *)) { if (done) done(@[], nil); };
        for (NSString *s in @[@"initFetchWithCompletion:", @"refreshWithCompletion:"]) class_addMethod(made, NSSelectorFromString(s), imp_implementationWithBlock(all), "v24@0:8@?16");
        for (NSString *s in @[@"loadMoreWithCompletion:", @"loadPreviousWithCompletion:"]) class_addMethod(made, NSSelectorFromString(s), imp_implementationWithBlock(none), "v24@0:8@?16");
        objc_registerClassPair(made);
    });
    return made;
}

@implementation SovereignReel

- (instancetype)initWithVideos:(NSArray *)videos page:(UIViewController *)page {
    if ((self = [super init])) {
        _videos = [videos copy];
        _at = -1;
        _page = page;
        // As long as the page: closing it is all the tidying there is.
        if (page) objc_setAssociatedObject(page, &kReel, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return self;
}

+ (SovereignReel *)reelOn:(UIViewController *)page {
    for (UIViewController *vc = page; vc; vc = vc.parentViewController) {
        SovereignReel *r = objc_getAssociatedObject(vc, &kReel);
        if (r) return r;
    }
    return nil;
}

- (BOOL)over { return self.end != nil; }

#pragma mark - Opening

+ (UIViewController *)pageFor:(NSArray *)videos title:(NSString *)title enterFrom:(NSString *)place {
    Class page = NSClassFromString(@"AWENewAwemeDetailTableViewController"), config = NSClassFromString(@"TTKFeedContainerConfigrationGenerator");
    SEL make = @selector(initWithDataController:initialIndex:referString:enterFrom:logExtraDict:disableInteraction:configuration:), get = NSSelectorFromString(@"detailFeedConfigration");
    if (!videos.count || ![page instancesRespondToSelector:make] || ![config respondsToSelector:get]) return nil;
    id data = [sovCompleteList() new];
    if (!sovGive(data, @"setDataSource:", [videos mutableCopy])) return nil;
    for (NSString *s in @[@"setLoadmoreHasMore:", @"setRefreshHasMore:", @"setRefreshHasPrevious:", @"setLoadPreviousHasPrevious:"]) sovSet(data, s, NO);
    id settings = ((id (*)(id, SEL))objc_msgSend)(config, get);
    if (!settings) return nil;
    sovGive(sovValue(settings, @"context"), @"setReferString:", place);
    id<SovDetailPage> blank = [page alloc];
    UIViewController *vc = (id)[blank initWithDataController:data initialIndex:0 referString:place enterFrom:place logExtraDict:@{@"enter_from": place} disableInteraction:NO configuration:settings];
    if (title) sovGive(vc, @"setTitleInAllFeeds:", title);
    vc.hidesBottomBarWhenPushed = YES;
    return vc;
}

//   +[BTDResponder topViewController]  @16@0:8   where TikTok pushes such a page from
+ (SovereignReel *)play:(NSArray *)videos title:(NSString *)title enterFrom:(NSString *)place from:(UIViewController *)from on:(UINavigationController *)on {
    UIViewController *vc = nil;
    @try { vc = [self pageFor:videos title:title enterFrom:place]; }
    @catch (NSException *e) { [SovereignInspector logOnce:[NSString stringWithFormat:@"reel: %@", e.reason]]; }
    if (![vc isKindOfClass:[UIViewController class]]) return nil;
    SovereignReel *reel = [[self alloc] initWithVideos:videos page:vc];
    void (^push)(void) = ^{
        Class responder = NSClassFromString(@"BTDResponder");
        SEL sel = NSSelectorFromString(@"topViewController");
        UIViewController *top = [responder respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(responder, sel) : nil;
        UINavigationController *nav = on ?: [top isKindOfClass:[UINavigationController class]] ? (id)top : [top isKindOfClass:[UIViewController class]] ? top.navigationController : nil;
        if (nav) { [nav pushViewController:vc animated:YES]; return; }
        [SovereignInspector logOnce:@"reel: nowhere to open it"];
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Couldn\u2019t open the list" message:@"Go back to For You and try again from there." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        if ([top isKindOfClass:[UIViewController class]]) [top presentViewController:a animated:YES completion:nil];
    };
    // Sovereign's own screens go first, or it would open inside one of them.
    UIViewController *root = from.viewIfLoaded.window.rootViewController;
    if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:push];
    else push();
    return reel;
}

#pragma mark - Playing

static BOOL sovCommentsUp;

+ (void)shown:(UIViewController *)video { [[self reelOn:video] p_shown:sovValue(video, @"model")]; }

- (void)p_shown:(id)model {
    sovCommentsUp = NO;                             // they do not outlive their video
    NSString *item = sovString(model, @"itemID");
    if (!item) return;
    NSUInteger i = [self.videos indexOfObjectPassingTest:^BOOL(id m, NSUInteger n, BOOL *stop) { return [sovString(m, @"itemID") isEqual:item]; }];
    if (i == NSNotFound) return;
    BOOL again = (NSInteger)i == self.at;           // TikTok repeats itself after another screen
    self.at = (NSInteger)i;
    if (!again && self.onShown) self.onShown(self.videos[i]);
    if (!again) [self p_watchForEnd:self.at];
    if (self.end || self.at < (NSInteger)self.videos.count - 1 || self.listening) return;
    // Nothing follows, so a pull up at the last one is a question. TikTok listens to this
    // recognizer the same way.
    UITableView *table = sovValue(self.page, @"tableView");
    if (![table isKindOfClass:[UIScrollView class]]) return;
    self.listening = YES;
    [table.panGestureRecognizer addTarget:self action:@selector(pulled:)];
}

// With repeating switched off a video stops at its end, and TikTok says nothing about it.
- (void)p_watchForEnd:(NSInteger)at {
    __weak SovereignReel *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        SovereignReel *me = weak;
        if (!me.page || me.at != at) return;
        SovereignPlayer *p = SovereignPlayer.shared;
        BOOL here = [sovString([p.player model], @"itemID") isEqual:sovString(me.videos[at], @"itemID")];
        if (here && !me.end && p.duration > 0 && p.time >= p.duration - 0.5 && ![p.player isPlaying]) [me p_looped];
        [me p_watchForEnd:at];
    });
}

- (void)pulled:(UIPanGestureRecognizer *)pan {
    if (pan.state != UIGestureRecognizerStateEnded || self.at != (NSInteger)self.videos.count - 1) return;
    if ([pan translationInView:pan.view].y < -kPull) [self p_end];
}

+ (void)commentsShowing:(BOOL)showing { sovCommentsUp = showing; }
+ (void)looped:(UIViewController *)page { [[self reelOn:page] p_looped]; }

- (void)p_looped {
    UIViewController *page = self.page;
    if (!page || self.end || self.at < 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        // Not while somebody reads the comments, or is somewhere else.
        if (sovCommentsUp || !SovereignAdvance.shared.free(page)) return;
        if (self.at < (NSInteger)self.videos.count - 1) sovDo(page, @"scrollToNextVideo");
        else [self p_end];
    });
}

#pragma mark - The end

- (void)p_end {
    UIView *host = self.page.viewIfLoaded;
    if (self.end || !host.window) return;
    SovReelEnd *end = self.onEnd ? self.onEnd() : [[SovReelEnd alloc] initWithTitle:@"That was the last video" line:nil];
    self.end = end;
    __weak SovereignReel *me = self;
    __weak SovReelEnd *weakEnd = end;
    dispatch_block_t done = end.onDone;
    end.onDone = ^{
        if (done) done();
        [me p_close];
    };
    end.onBack = ^{
        me.end = nil;
        weakEnd.userInteractionEnabled = NO;
        [UIView animateWithDuration:0.25 animations:^{ weakEnd.alpha = 0; } completion:^(BOOL x) { [weakEnd removeFromSuperview]; }];
        sovDo(me.page, @"play");
    };
    end.frame = host.bounds;
    end.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host addSubview:end];
    end.alpha = 0;
    [UIView animateWithDuration:0.35 animations:^{ end.alpha = 1; }];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, end);
    // It has just started again under the screen, and may do so a moment late.
    sovDo(self.page, @"pause");
    for (NSNumber *later in @[@0.3, @1]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(later.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (weakEnd && me.end == weakEnd) sovDo(me.page, @"pause");
        });
    }
}

//   -closeWithAnimated:  v20@0:8B16
- (void)p_close {
    UIViewController *page = self.page;
    if (page.navigationController.topViewController == page && page.navigationController.viewControllers.count > 1) [page.navigationController popViewControllerAnimated:YES];
    else sovSet(page, @"closeWithAnimated:", YES);
}
@end

#pragma mark - The end screen

@implementation SovReelEnd

- (instancetype)initWithTitle:(NSString *)title line:(NSString *)line {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = NO;
    scroll.scrollsToTop = NO;
    for (UIView *v in @[back, scroll]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [v.topAnchor constraintEqualToAnchor:self.topAnchor], [v.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [v.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [v.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
    }
    UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightLight]]];
    symbol.tintColor = UIColor.secondaryLabelColor;
    symbol.contentMode = UIViewContentModeCenter;
    UILabel *(^text)(NSString *, UIFontTextStyle, UIFontDescriptorSymbolicTraits, UIColor *) = ^(NSString *s, UIFontTextStyle style, UIFontDescriptorSymbolicTraits traits, UIColor *color) {
        UILabel *l = [UILabel new];
        UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
        l.font = [UIFont fontWithDescriptor:traits ? [d fontDescriptorWithSymbolicTraits:traits] ?: d : d size:0];
        l.adjustsFontForContentSizeCategory = YES;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = color;
        l.text = s;
        l.hidden = !s.length;
        return l;
    };
    UILabel *head = text(title, UIFontTextStyleTitle1, UIFontDescriptorTraitBold, UIColor.labelColor);
    head.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *body = text(line, UIFontTextStyleBody, 0, UIColor.secondaryLabelColor), *rest = text(@"You\u2019ve seen all the videos. You can close TikTok now.", UIFontTextStyleBody, 0, UIColor.secondaryLabelColor);

    __weak SovReelEnd *me = self;
    UIButtonConfiguration *fill = [UIButtonConfiguration filledButtonConfiguration];
    fill.title = @"Done";
    fill.buttonSize = UIButtonConfigurationSizeLarge;
    fill.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    fill.baseForegroundColor = UIColor.blackColor;
    fill.baseBackgroundColor = UIColor.whiteColor;
    fill.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
        NSMutableDictionary *a = [in mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        return a;
    };
    UIButton *done = [UIButton buttonWithConfiguration:fill primaryAction:[UIAction actionWithHandler:^(UIAction *a) { if (me.onDone) me.onDone(); }]];
    [done.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    UIButtonConfiguration *plain = [UIButtonConfiguration plainButtonConfiguration];
    plain.title = @"Back to the last video";
    plain.baseForegroundColor = UIColor.secondaryLabelColor;
    UIButton *again = [UIButton buttonWithConfiguration:plain primaryAction:[UIAction actionWithHandler:^(UIAction *a) { if (me.onBack) me.onBack(); }]];
    [again.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;

    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[symbol, head, body, rest, done, again]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 14;
    [all setCustomSpacing:4 afterView:body];
    [all setCustomSpacing:32 afterView:rest];
    [all setCustomSpacing:6 afterView:done];
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:all];
    NSLayoutConstraint *wide = [all.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-56], *middle = [all.centerYAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.centerYAnchor];
    wide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.contentLayoutGuide.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        [scroll.contentLayoutGuide.heightAnchor constraintGreaterThanOrEqualToAnchor:scroll.safeAreaLayoutGuide.heightAnchor],
        [all.topAnchor constraintGreaterThanOrEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:24],
        [all.bottomAnchor constraintLessThanOrEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [all.centerXAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.centerXAnchor], middle,
        wide, [all.widthAnchor constraintLessThanOrEqualToConstant:380],
    ]];
    return self;
}
- (BOOL)accessibilityPerformEscape { if (self.onDone) self.onDone(); return YES; }
@end
