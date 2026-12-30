#import "SovereignRecap.h"
#import "SovereignCore.h"
#import "SovereignFar.h"
#import "SovereignJournal.h"
#import "SovereignKeep.h"
#import "SovereignManager.h"
#import "SovereignSession.h"
#import "SovereignSheet.h"

static NSString *const kRecap = @"sov_calm_recap";

@implementation SovStay
- (double)worth {
    double of = self.length > 0 ? self.stay / self.length : 0;
    if (self.stay < 6 && !self.liked) return 0;
    if (!self.liked && of < 0.6 && self.stay < 25) return 0;
    return (self.liked ? 1.5 : 0) + MIN(of, 1.2) + MIN(self.stay, 120) / 200;
}
@end

@interface SovRecapStrip ()
@property (nonatomic, strong) UIStackView *row;
@end
@implementation SovRecapStrip { NSLayoutConstraint *_height; }
- (void)setSmall:(BOOL)small {
    _small = small;
    if (!_height) { _height = [self.row.heightAnchor constraintEqualToConstant:0]; _height.active = YES; }
    _height.constant = small ? 92 : 128;
}
@end

@implementation SovereignRecap {
    NSMutableArray<SovStay *> *_stays;
    SovStay *_now;
    __weak id _model;
    BOOL _likedBefore, _savedBefore;
    NSInteger _pages;                                    // that went by in this sitting
    NSDate *_since, *_left;                              // of the one on screen; when TikTok went away
}

+ (instancetype)shared {
    static SovereignRecap *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) { _stays = [NSMutableArray array]; _clock = ^{ return [NSDate date]; }; }
    return self;
}
+ (BOOL)on { return [SovereignManager on:kRecap]; }

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kRecap: @YES}];
    SovereignRecap *me = [self shared];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(p_left) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_back) name:UIApplicationDidBecomeActiveNotification object:nil];
}

// Up to now. Also asked while it is still on screen.
- (void)p_count {
    if (!_now || !_since) return;
    NSDate *until = _left ?: self.clock();
    _now.stay = MAX(_now.stay, [until timeIntervalSinceDate:_since]);
    id m = _model;
    if (m) _now.liked |= (!_likedBefore && sovBool(m, @"userDigged")) || (!_savedBefore && sovBool(m, @"userFavorited"));
}
- (void)p_shown:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    NSString *item = sovString(model, @"itemID");
    if (!item || [item isEqual:_now.item]) return;
    [self p_count];
    if (_now.worth > 0 && ![_stays containsObject:_now]) [_stays addObject:_now];
    if (_stays.count > 60) [_stays removeObjectAtIndex:0];
    _now = nil;
    if (![n.userInfo[@"forYou"] boolValue] || !sovIsVideo(model)) return;
    _pages++;
    for (SovStay *s in _stays) if ([s.item isEqual:item]) _now = s;     // back to one: it goes on counting
    _model = model;
    _since = self.clock();
    if (_now) { _since = [_since dateByAddingTimeInterval:-_now.stay]; return; }
    SovStay *s = _now = [SovStay new];
    s.item = item;
    s.facts = [SovereignJournal factsAbout:model];
    s.handle = s.facts[@"handle"]; s.caption = s.facts[@"caption"];
    s.length = [s.facts[@"length"] doubleValue];
    id cover = sovValue(sovValue(model, @"video"), @"coverURL") ?: sovValue(sovValue(model, @"video"), @"originCover");
    id list = sovValue(cover, @"originURLList");
    s.covers = [list isKindOfClass:[NSArray class]] ? list : nil;
    _likedBefore = sovBool(model, @"userDigged");
    _savedBefore = sovBool(model, @"userFavorited");
}
- (void)p_blocked:(NSNotification *)n { if ([sovString(n.userInfo[@"model"], @"itemID") isEqual:_now.item]) _now = nil; }
- (void)p_left { _left = self.clock(); }
- (void)p_back {
    NSDate *now = self.clock(), *left = _left;
    _left = nil;
    if (!left) return;
    double away = [now timeIntervalSinceDate:left];
    if (fabs(away) > SovSessionGap) { [_stays removeAllObjects]; _now = nil; _pages = 0; return; }
    _since = [_since dateByAddingTimeInterval:away];
}

- (NSArray<SovStay *> *)best:(NSUInteger)most {
    [self p_count];
    NSMutableArray *all = [_stays mutableCopy];
    if (_now.worth > 0 && ![all containsObject:_now]) [all addObject:_now];
    [all sortUsingComparator:^NSComparisonResult(SovStay *a, SovStay *b) { return [@(b.worth) compare:@(a.worth)]; }];
    return [all subarrayWithRange:NSMakeRange(0, MIN(most, all.count))];
}

#pragma mark - On the card

- (SovRecapStrip *)strip {
    if (![SovereignRecap on] || UIContentSizeCategoryIsAccessibilityCategory(UIScreen.mainScreen.traitCollection.preferredContentSizeCategory)) return nil;
    NSArray<SovStay *> *best = [self best:3];
    if (best.count < 2) return nil;
    UILabel *title = [UILabel new];
    title.text = [SovereignFar recapFor:_pages] ?: @"Videos you really watched";
    title.numberOfLines = 0;
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.secondaryLabelColor;
    title.textAlignment = NSTextAlignmentCenter;
    UIStackView *row = [UIStackView new];
    row.spacing = 10;
    for (SovStay *s in best) [row addArrangedSubview:[self p_cover:s]];

    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.title = best.count == 2 ? @"Save both for later" : @"Save them all for later";
    c.image = [UIImage systemImageNamed:@"bookmark"];
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
    c.imagePadding = 6;
    c.baseForegroundColor = UIColor.secondaryLabelColor;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *d = [a mutableCopy]; d[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline]; return d; };
    UIButton *keep = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) {
        UIButton *b = a.sender;
        SovKeepStore *store = [SovereignKeep shared].store;
        for (SovStay *s in best) if (![store entry:s.item].saved) [store save:[SovKept keptFrom:s.facts] at:[NSDate date]];
        UIButtonConfiguration *k = b.configuration;
        k.title = @"Saved to Watch later";
        k.image = [UIImage systemImageNamed:@"bookmark.fill"];
        b.configuration = k;
        b.userInteractionEnabled = NO;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    }]];
    keep.hidden = ![SovereignManager on:@"sov_journal_later"];

    SovRecapStrip *all = [[SovRecapStrip alloc] initWithArrangedSubviews:@[title, row, keep]];
    all.row = row;
    all.axis = UILayoutConstraintAxisVertical;
    all.alignment = UIStackViewAlignmentCenter;
    all.spacing = 12;
    [all setCustomSpacing:4 afterView:row];
    all.small = NO;
    return all;
}

- (UIView *)p_cover:(SovStay *)s {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    b.layer.cornerRadius = 13;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.clipsToBounds = YES;
    b.accessibilityIgnoresInvertColors = YES;
    b.accessibilityLabel = [NSString stringWithFormat:@"@%@, %@", s.handle ?: @"", s.caption ?: @"a video"];
    b.accessibilityHint = @"Opens the video";
    UIImageView *picture = [UIImageView new];
    picture.contentMode = UIViewContentModeScaleAspectFill;
    picture.alpha = 0;
    UILabel *who = [UILabel new];
    who.text = s.handle ? [@"@" stringByAppendingString:s.handle] : @"";
    who.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    who.textColor = UIColor.whiteColor;
    who.shadowColor = [UIColor colorWithWhite:0 alpha:0.6];
    who.shadowOffset = CGSizeMake(0, 1);
    for (UIView *v in @[picture, who]) { v.userInteractionEnabled = NO; v.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [b.widthAnchor constraintEqualToAnchor:b.heightAnchor multiplier:0.75],
        [picture.topAnchor constraintEqualToAnchor:b.topAnchor], [picture.bottomAnchor constraintEqualToAnchor:b.bottomAnchor],
        [picture.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [picture.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
        [who.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:8], [who.trailingAnchor constraintLessThanOrEqualToAnchor:b.trailingAnchor constant:-8],
        [who.bottomAnchor constraintEqualToAnchor:b.bottomAnchor constant:-7],
    ]];
    SovLoadPicture(s.covers, ^(UIImage *image) {
        picture.image = image;
        [UIView animateWithDuration:0.35 animations:^{ picture.alpha = image ? 0.9 : 0; }];
    });
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) {
        SovKept *v = [SovKept keptFrom:s.facts];
        UIViewController *from = [SovereignSession shared].feedInFront;
        if (v && from) [[SovereignKeep shared] play:@[v] inARow:NO from:from];
    }] forControlEvents:UIControlEventTouchUpInside];
    return b;
}
@end
