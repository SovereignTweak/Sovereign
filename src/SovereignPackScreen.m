#import "SovereignPackScreen.h"
#import "SovereignCore.h"
#import "SovereignKeep.h"
#import "SovereignPeople.h"
#import "SovereignRoom.h"
#import "Settings/SovHomeUI.h"
#import <mach-o/dyld.h>

NSString *SovPackTime(double s) {
    NSInteger m = (NSInteger)(MAX(s, 0) / 60 + 0.5);
    if (m < 60) return [NSString stringWithFormat:@"%ld min", (long)m];
    return m % 60 ? [NSString stringWithFormat:@"%ld h %02ld", (long)(m / 60), (long)(m % 60)] : [NSString stringWithFormat:@"%ld h", (long)(m / 60)];
}
NSString *SovPackBytes(double b) {
    if (b >= 0.95e9) return [NSString stringWithFormat:@"%.1f GB", b / 1e9];
    return [NSString stringWithFormat:@"%.0f MB", MAX(b, 0) / 1e6];
}

#pragma mark - The sky

@implementation SovPackSky {
    CAGradientLayer *_air;
    CAShapeLayer *_way, *_flown, *_hills;
    NSMutableArray<CAShapeLayer *> *_clouds;
    UIImageView *_craft;
    UILabel *_from, *_to;
    CGPoint _a, _b, _c;                                      // the arc: from, over, to
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.layer.cornerRadius = 22; self.layer.cornerCurve = kCACornerCurveContinuous; self.clipsToBounds = YES;
    BOOL rising = YES; double sun = SovRoomSun(NSDate.date, NSTimeZone.localTimeZone, &rising);
    _air = [CAGradientLayer layer];
    NSMutableArray *colors = [NSMutableArray array]; for (UIColor *c in SovRoomSky(sun, rising)) [colors addObject:(id)c.CGColor];
    _air.colors = colors; [self.layer addSublayer:_air];
    _clouds = [NSMutableArray array];
    for (int i = 0; i < 4; i++) { CAShapeLayer *c = [CAShapeLayer layer]; c.fillColor = [UIColor colorWithWhite:1 alpha:sun < -6 ? 0.10 : 0.34].CGColor; [self.layer addSublayer:c]; [_clouds addObject:c]; }
    _hills = [CAShapeLayer layer]; _hills.fillColor = [UIColor colorWithWhite:0 alpha:0.22].CGColor; [self.layer addSublayer:_hills];
    _way = [CAShapeLayer layer]; _flown = [CAShapeLayer layer];
    for (CAShapeLayer *l in @[_way, _flown]) { l.fillColor = nil; l.lineWidth = 2.5; l.lineCap = kCALineCapRound; [self.layer addSublayer:l]; }
    _way.strokeColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor; _way.lineDashPattern = @[@1, @8];
    _flown.strokeColor = UIColor.whiteColor.CGColor; _flown.strokeEnd = 0;
    _craft = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"airplane" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]]];
    _craft.tintColor = UIColor.whiteColor; _craft.layer.shadowOpacity = 0.25; _craft.layer.shadowRadius = 5; _craft.layer.shadowOffset = CGSizeMake(0, 4);
    [_craft sizeToFit]; [self addSubview:_craft];
    _from = [UILabel new]; _to = [UILabel new];
    for (UILabel *l in @[_from, _to]) { l.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold] maximumPointSize:19]; l.adjustsFontForContentSizeCategory = YES; l.textColor = UIColor.whiteColor; [self addSubview:l]; }
    self.isAccessibilityElement = NO; self.accessibilityElementsHidden = YES;       // the words say all of it
    return self;
}
- (void)setStart:(NSString *)t { _start = [t copy]; _from.text = t; [self setNeedsLayout]; }
- (void)setEnd:(NSString *)t { _end = [t copy]; _to.text = t; [self setNeedsLayout]; }
- (CGPoint)p_at:(double)t { double u = 1 - t; return CGPointMake(u * u * _a.x + 2 * u * t * _b.x + t * t * _c.x, u * u * _a.y + 2 * u * t * _b.y + t * t * _c.y); }
- (double)p_turnAt:(double)t { double u = 1 - t; return atan2(2 * u * (_b.y - _a.y) + 2 * t * (_c.y - _b.y), 2 * u * (_b.x - _a.x) + 2 * t * (_c.x - _b.x)); }
- (CGPoint)plane { return _craft.center; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _air.frame = self.bounds;
    CGFloat ground = s.height - 46;
    _a = CGPointMake(34, ground - 8); _c = CGPointMake(s.width - 34, ground - 8); _b = CGPointMake(s.width / 2, -ground * 0.62);
    UIBezierPath *arc = [UIBezierPath bezierPath]; [arc moveToPoint:_a]; [arc addQuadCurveToPoint:_c controlPoint:_b];
    _way.path = _flown.path = arc.CGPath;
    UIBezierPath *h = [UIBezierPath bezierPath]; [h moveToPoint:CGPointMake(0, s.height)]; [h addLineToPoint:CGPointMake(0, ground + 10)];
    [h addCurveToPoint:CGPointMake(s.width * 0.55, ground + 12) controlPoint1:CGPointMake(s.width * 0.18, ground - 12) controlPoint2:CGPointMake(s.width * 0.34, ground + 24)];
    [h addCurveToPoint:CGPointMake(s.width, ground + 4) controlPoint1:CGPointMake(s.width * 0.72, ground + 2) controlPoint2:CGPointMake(s.width * 0.86, ground - 8)];
    [h addLineToPoint:CGPointMake(s.width, s.height)]; [h closePath]; _hills.path = h.CGPath;
    static const double where[4][3] = { { 0.20, 0.24, 1 }, { 0.74, 0.20, 0.8 }, { 0.50, 0.58, 1.15 }, { 0.90, 0.52, 0.65 } };
    [_clouds enumerateObjectsUsingBlock:^(CAShapeLayer *c, NSUInteger i, BOOL *stop) {
        double k = where[i][2] * 13;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-2.6 * k, -0.2 * k, 5.2 * k, 1.3 * k) cornerRadius:0.65 * k];
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(-1.5 * k, -1.1 * k, 1.9 * k, 1.9 * k)]]; [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(-0.1 * k, -0.8 * k, 1.5 * k, 1.5 * k)]];
        c.path = p.CGPath; c.position = CGPointMake(where[i][0] * s.width, where[i][1] * s.height);
    }];
    [CATransaction commit];
    [_from sizeToFit]; [_to sizeToFit];
    CGFloat y = s.height - 10 - _from.bounds.size.height;
    _from.frame = CGRectMake(16, y, _from.bounds.size.width, _from.bounds.size.height);
    _to.frame = CGRectMake(s.width - 16 - _to.bounds.size.width, y, _to.bounds.size.width, _to.bounds.size.height);
    [self p_put:_share];
}
- (void)p_put:(double)t {
    [CATransaction begin]; [CATransaction setDisableActions:YES]; _flown.strokeEnd = t; [CATransaction commit];
    _craft.transform = CGAffineTransformIdentity; _craft.center = [self p_at:t]; _craft.transform = CGAffineTransformMakeRotation([self p_turnAt:t]);
}
- (void)setShare:(double)t { _share = MIN(MAX(t, 0), 1); [self p_put:_share]; }
- (void)go:(double)t {
    t = MIN(MAX(t, 0), 1);
    double was = _share;
    if (fabs(t - was) < 0.002 || !self.window || UIAccessibilityIsReduceMotionEnabled()) { self.share = t; return; }
    _share = t;
    // Along the arc, not across it.
    NSMutableArray *places = [NSMutableArray array], *turns = [NSMutableArray array];
    for (int i = 0; i <= 12; i++) { double k = was + (t - was) * i / 12; [places addObject:[NSValue valueWithCGPoint:[self p_at:k]]]; [turns addObject:@([self p_turnAt:k])]; }
    [self p_put:t];
    CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position"], *turn = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    move.values = places; turn.values = turns;
    CABasicAnimation *line = [CABasicAnimation animationWithKeyPath:@"strokeEnd"]; line.fromValue = @(was); line.toValue = @(t);
    for (CAPropertyAnimation *a in @[move, turn, line]) { a.duration = 0.9; a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]; }
    move.calculationMode = turn.calculationMode = kCAAnimationLinear;
    [_craft.layer addAnimation:move forKey:@"move"]; [_craft.layer addAnimation:turn forKey:@"turn"]; [_flown addAnimation:line forKey:@"line"];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || UIAccessibilityIsReduceMotionEnabled()) return;
    [_clouds enumerateObjectsUsingBlock:^(CAShapeLayer *c, NSUInteger i, BOOL *stop) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        a.fromValue = @(14 + 5 * (double)i); a.toValue = @(-14 - 5 * (double)i); a.duration = 16 + 5 * i; a.autoreverses = YES; a.repeatCount = HUGE_VALF;
        a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [c addAnimation:a forKey:@"drift"];
    }];
}
@end

#pragma mark - Before takeoff

@implementation SovPackCheck
+ (instancetype)good:(BOOL)good text:(NSString *)text more:(NSString *)more { SovPackCheck *c = [self new]; c.good = good; c.text = text; c.more = more; return c; }

+ (NSArray<SovPackCheck *> *)checksFor:(SovPackTrip *)trip battery:(double)battery charging:(BOOL)charging ends:(NSDate *)ends now:(NSDate *)now {
    NSMutableArray *out = [NSMutableArray array];
    double lasts = trip.secondsLeft;
    BOOL enough = lasts >= trip.hours * 3600 * 0.9;
    [out addObject:[self good:enough text:[NSString stringWithFormat:@"%ld videos on your phone", (long)trip.there] more:[NSString stringWithFormat:@"At your pace, they\u2019ll last about %@.", SovPackTime(lasts)]]];
    if (battery >= 0) {
        BOOL ok = charging || battery >= 0.5;
        [out addObject:[self good:ok text:[NSString stringWithFormat:@"Battery at %.0f %%", battery * 100] more:ok ? nil : @"Charge your phone, or bring a power bank."]];
    }
    if (ends) {
        NSDateFormatter *f = [NSDateFormatter new]; [f setLocalizedDateFormatFromTemplate:@"EEEMMMd"];
        BOOL ok = [ends timeIntervalSinceDate:now] > trip.hours * 3600 + 2 * 86400;
        [out addObject:[self good:ok text:[NSString stringWithFormat:@"This app works until %@", [f stringFromDate:ends]] more:ok ? nil : @"After that, you have to re-sign the app, and you need internet for that. Do it before you leave."]];
    }
    return out;
}

+ (NSDate *)endIn:(NSData *)d {
    if (!d.length) return nil;
    NSRange from = [d rangeOfData:[@"<?xml" dataUsingEncoding:NSASCIIStringEncoding] options:0 range:NSMakeRange(0, d.length)];
    NSRange to = [d rangeOfData:[@"</plist>" dataUsingEncoding:NSASCIIStringEncoding] options:NSDataSearchBackwards range:NSMakeRange(0, d.length)];
    if (from.location == NSNotFound || to.location == NSNotFound || to.location < from.location) return nil;
    id p = [NSPropertyListSerialization propertyListWithData:[d subdataWithRange:NSMakeRange(from.location, NSMaxRange(to) - from.location)] options:0 format:NULL error:nil];
    id end = [p isKindOfClass:[NSDictionary class]] ? p[@"ExpirationDate"] : nil;
    return [end isKindOfClass:[NSDate class]] ? end : nil;
}
+ (NSDate *)signatureEnds {
    static NSDate *end; static dispatch_once_t once;
    dispatch_once(&once, ^{
        // In LiveContainer the app that is signed is not the one that runs, but its code is loaded too.
        NSMutableOrderedSet *apps = [NSMutableOrderedSet orderedSet];
        for (uint32_t i = 0; i < _dyld_image_count(); i++) {
            NSString *path = @(_dyld_get_image_name(i) ?: "");
            NSRange r = [path rangeOfString:@".app/"];
            if (r.length) [apps addObject:[path substringToIndex:NSMaxRange(r)]];
        }
        for (NSString *app in apps) {
            NSDate *d = [self endIn:[NSData dataWithContentsOfFile:[app stringByAppendingPathComponent:@"embedded.mobileprovision"]]];
            if (d && (!end || [d compare:end] == NSOrderedAscending)) end = d;
        }
    });
    return end;
}
@end

#pragma mark - The sheet

@implementation SovPackScreen {
    UIStackView *_page;
    UILabel *_big, *_line, *_small;
    UISlider *_long;
    UISwitch *_later, *_people;
    NSInteger _shown;                                        // which of the four faces is built
    NSInteger _kept, _new;
    UIButton *_go;
}

+ (void)presentFrom:(UIViewController *)from {
    SovPackScreen *me = [self new];
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    [from presentViewController:nav animated:YES completion:nil];
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _pack = SovereignPack.shared;
    double last = [NSUserDefaults.standardUserDefaults doubleForKey:@"sov_packHours"];
    _hours = last >= 1 && last <= 14 ? last : 5;
    _shown = -1;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Pack for a flight";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(p_close)];
    UIScrollView *scroll = [UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints = NO; scroll.alwaysBounceVertical = YES;
    _page = [UIStackView new]; _page.axis = UILayoutConstraintAxisVertical; _page.spacing = 14; _page.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll]; [scroll addSubview:_page];
    UILayoutGuide *in = scroll.contentLayoutGuide, *frame = scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor], [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_page.topAnchor constraintEqualToAnchor:in.topAnchor constant:12], [_page.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-28],
        [_page.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor constant:18], [_page.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor constant:-18],
    ]];
    _sky = [SovPackSky new]; [_sky.heightAnchor constraintEqualToConstant:176].active = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(show) name:SovPackChangedNotification object:nil];
    _kept = SovereignKeep.shared.store.later.count; _new = SovereignPeople.shared.videos.count;
    [_pack look];
    [self show];
    __weak SovPackScreen *me = self;
    [_pack learn:^{ [me show]; }];
}
- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark Pieces

static UILabel *sovText(UIFontTextStyle style, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight]];
    l.adjustsFontForContentSizeCategory = YES; l.numberOfLines = 0; l.textColor = color; l.textAlignment = NSTextAlignmentCenter;
    return l;
}
- (UIButton *)p_button:(NSString *)title filled:(BOOL)filled go:(void (^)(void))go {
    UIButtonConfiguration *c = filled ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration plainButtonConfiguration];
    c.title = title; c.cornerStyle = UIButtonConfigurationCornerStyleLarge; c.contentInsets = NSDirectionalEdgeInsetsMake(filled ? 15 : 10, 16, filled ? 15 : 10, 16);
    if (filled) c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline]; return m; };
    return [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { go(); }]];
}
// White rows in one round box.
- (UIView *)p_box:(NSArray<UIView *> *)rows {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:rows]; s.axis = UILayoutConstraintAxisVertical; s.spacing = 0;
    s.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor; s.layer.cornerRadius = 16; s.layer.cornerCurve = kCACornerCurveContinuous;
    s.layoutMarginsRelativeArrangement = YES; s.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(4, 16, 4, 16);
    return s;
}
- (UIView *)p_row:(NSString *)title more:(NSString *)more left:(UIView *)left right:(UIView *)right {
    UILabel *a = sovText(UIFontTextStyleBody, 17, UIFontWeightRegular, UIColor.labelColor); a.text = title; a.textAlignment = NSTextAlignmentNatural;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[a]]; words.axis = UILayoutConstraintAxisVertical; words.spacing = 2;
    if (more) { UILabel *b = sovText(UIFontTextStyleFootnote, 13, UIFontWeightRegular, UIColor.secondaryLabelColor); b.text = more; b.textAlignment = NSTextAlignmentNatural; [words addArrangedSubview:b]; }
    UIStackView *r = [UIStackView new]; r.spacing = 12; r.alignment = UIStackViewAlignmentCenter; r.layoutMarginsRelativeArrangement = YES; r.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(10, 0, 10, 0);
    if (left) { [left setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; [left setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; [r addArrangedSubview:left]; }
    [r addArrangedSubview:words];
    if (right) { [right setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; [right setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; right.accessibilityLabel = title; [r addArrangedSubview:right]; }
    return r;
}
- (UISwitch *)p_switch:(NSString *)key {
    UISwitch *s = [UISwitch new];
    s.on = [NSUserDefaults.standardUserDefaults objectForKey:key] ? [NSUserDefaults.standardUserDefaults boolForKey:key] : YES;
    __weak SovPackScreen *me = self; __weak UISwitch *w = s;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) { [NSUserDefaults.standardUserDefaults setBool:w.on forKey:key]; [me show]; }] forControlEvents:UIControlEventValueChanged];
    return s;
}

#pragma mark Its four faces

- (NSInteger)p_face {
    SovPackTrip *t = _pack.trip;
    return _pack.state == SovPackIdle ? 0 : _pack.state == SovPackBusy ? 1 : t.landed ? 3 : t.left ? 4 : 2;
}

- (void)show {
    if (!self.isViewLoaded) return;
    NSInteger face = [self p_face];
    if (face != _shown) { _shown = face; [self p_build:face]; }
    SovPackTrip *t = _pack.trip;
    if (face == 0) {
        double room = [_pack.shelf room], bytes = [_pack.pace bytesFor:_hours];
        _big.text = SovPackTime(_hours * 3600);
        _line.text = [NSString stringWithFormat:@"About %ld videos, %@", (long)[_pack.pace videosFor:_hours], SovPackBytes(bytes)];
        NSString *problem = [_pack.shelf problem] ?: room - bytes < 5e9 ? [NSString stringWithFormat:@"You only have %@ of space left. Pick a shorter flight or free up some space.", SovPackBytes(room)] : nil;
        double here = t.secondsLeft;
        _small.text = problem ?: here >= 600 ? [NSString stringWithFormat:@"You already have %@ of videos on your phone.", SovPackTime(MIN(here, _hours * 3600))]
            : [NSString stringWithFormat:@"You spend about %.0f seconds on a video. At that rate, the 60 TikTok saves on its own would last %@.", _pack.pace.perVideo, SovPackTime(60 * _pack.pace.perVideo)];
        _small.textColor = problem ? UIColor.systemOrangeColor : UIColor.secondaryLabelColor;
        _sky.start = @"Now"; _sky.end = SovPackTime(_hours * 3600); _sky.share = 0;
        _go.enabled = !problem;
    } else if (face == 1) {
        _big.text = [NSString stringWithFormat:@"%@ ready", SovPackTime(t.ready)];
        _line.text = _pack.waiting ?: _pack.secondsToGo < 0 ? @"Picking good videos" : _pack.secondsToGo < 45 ? @"Almost there" : [NSString stringWithFormat:@"%@ to go", SovPackTime(_pack.secondsToGo)];
        _line.textColor = _pack.waiting ? UIColor.systemOrangeColor : UIColor.secondaryLabelColor;
        _small.text = [NSString stringWithFormat:@"%ld videos, %@. Keep TikTok open while they download. You can keep watching.", (long)t.there, SovPackBytes(t.bytes)];
        _sky.start = @"Now"; _sky.end = SovPackTime(t.hours * 3600);
        [_sky go:t.ready / MAX(t.hours * 3600 * 1.1, 1)];
        _go.hidden = ![_pack.waiting isEqual:@"Waiting for Wi-Fi"];
    } else if (face == 2) {
        _big.text = @"Ready for takeoff";
        _line.text = @"In airplane mode, just open TikTok and swipe.";
        _sky.start = SovPackBytes(t.bytes); _sky.end = SovPackTime(t.hours * 3600); [_sky go:0.02];
    } else if (face == 4) {
        double flown = -t.left.timeIntervalSinceNow, way = t.hours * 3600;
        _big.text = [NSString stringWithFormat:@"%@ left", SovPackTime(t.secondsLeft)];
        _line.text = [NSString stringWithFormat:@"%ld of %ld watched", (long)t.watched, (long)t.there];
        _small.text = flown < way ? [NSString stringWithFormat:@"%@ in the air, %@ to go.", SovPackTime(flown), SovPackTime(way - flown)] : @"Your flight should be over by now.";
        _sky.start = nil; _sky.end = nil; [_sky go:MIN(flown / way, 1)];
    } else {
        _big.text = @"Welcome back";
        _line.text = [NSString stringWithFormat:@"%ld of %ld watched", (long)t.watched, (long)t.there];
        _small.text = [NSString stringWithFormat:@"You have %@ of videos left for the trip home.", SovPackTime(t.secondsLeft)];
        _sky.start = nil; _sky.end = nil; [_sky go:1];
    }
}

- (void)p_build:(NSInteger)face {
    for (UIView *v in _page.arrangedSubviews) [v removeFromSuperview];
    __weak SovPackScreen *me = self; SovereignPack *pack = _pack;
    _big = sovText(UIFontTextStyleLargeTitle, 38, UIFontWeightBold, UIColor.labelColor);
    _line = sovText(UIFontTextStyleBody, 17, UIFontWeightMedium, UIColor.secondaryLabelColor);
    _small = sovText(UIFontTextStyleFootnote, 13, UIFontWeightRegular, UIColor.secondaryLabelColor);
    UIFontDescriptor *round = [_big.font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    if (round) _big.font = [UIFont fontWithDescriptor:round size:0];
    for (UIView *v in @[_sky, _big, _line]) [_page addArrangedSubview:v];
    [_page setCustomSpacing:18 afterView:_sky]; [_page setCustomSpacing:4 afterView:_big];
    void (^add)(UIView *) = ^(UIView *v) { [self->_page addArrangedSubview:v]; };
    if (face == 0) {
        _long = [UISlider new]; _long.minimumValue = 1; _long.maximumValue = 14; _long.value = _hours; _long.accessibilityLabel = @"Length of the flight";
        [_long addAction:[UIAction actionWithHandler:^(UIAction *a) {
            double h = round_(me.p_slider.value);
            if (h != me.hours) { me.hours = h; [NSUserDefaults.standardUserDefaults setDouble:h forKey:@"sov_packHours"]; [[UISelectionFeedbackGenerator new] selectionChanged]; [me show]; }
        }] forControlEvents:UIControlEventValueChanged];
        add(_long); add(_small);
        _later = [self p_switch:@"sov_packLater"]; _people = [self p_switch:@"sov_packPeople"];
        NSMutableArray *rows = [NSMutableArray array];
        if (_kept) [rows addObject:[self p_row:@"Watch later" more:[NSString stringWithFormat:@"%ld videos you kept", (long)_kept] left:nil right:_later]];
        if (_new) [rows addObject:[self p_row:@"My people" more:[NSString stringWithFormat:@"%ld new videos", (long)_new] left:nil right:_people]];
        if (rows.count) add([self p_box:rows]);
        _go = [self p_button:@"Pack" filled:YES go:^{ [me p_start]; }]; add(_go);
        UILabel *note = sovText(UIFontTextStyleFootnote, 13, UIFontWeightRegular, UIColor.secondaryLabelColor); note.text = @"You won\u2019t get ads, Shop videos or videos you\u2019ve already seen. The best videos download first, in case you board early."; add(note);
        UISwitch *always = [self p_switch:@"sov_packAlways"];
        [always addAction:[UIAction actionWithHandler:^(UIAction *a) { [pack tend]; [me show]; }] forControlEvents:UIControlEventValueChanged];
        [_page setCustomSpacing:26 afterView:note];
        add([self p_box:@[[self p_row:@"Always have videos ready" more:@"Keeps two hours of videos on your phone and updates them on Wi-Fi while you watch. If you lose your connection, you can keep watching." left:nil right:always]]]);
    } else if (face == 1) {
        add(_small);
        _go = [self p_button:@"Download over cellular, too" filled:YES go:^{ pack.cellular = YES; [pack tick]; }]; add(_go);
        add([self p_button:@"Stop downloading" filled:NO go:^{ [pack enough]; }]);
    } else if (face == 2) {
        UIDevice *d = UIDevice.currentDevice; BOOL was = d.batteryMonitoringEnabled; d.batteryMonitoringEnabled = YES;
        double battery = d.batteryLevel; BOOL charging = d.batteryState == UIDeviceBatteryStateCharging || d.batteryState == UIDeviceBatteryStateFull; d.batteryMonitoringEnabled = was;
        NSMutableArray *rows = [NSMutableArray array];
        for (SovPackCheck *c in [SovPackCheck checksFor:pack.trip battery:battery charging:charging ends:SovPackCheck.signatureEnds now:NSDate.date]) {
            UIImageView *mark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:c.good ? @"checkmark.circle.fill" : @"exclamationmark.triangle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle3]]];
            mark.tintColor = c.good ? UIColor.systemGreenColor : UIColor.systemOrangeColor;
            [rows addObject:[self p_row:c.text more:c.more left:mark right:nil]];
        }
        add([self p_box:rows]);
        UIButton *gone = [self p_button:[NSString stringWithFormat:@"Delete these videos (%@)", SovPackBytes(pack.trip.bytes)] filled:NO go:^{ [pack drop]; }];
        gone.configuration.baseForegroundColor = UIColor.systemRedColor; add(gone);
    } else if (face == 4) {
        add(_small);
    } else {
        add([self p_button:[NSString stringWithFormat:@"Delete watched videos (%@)", SovPackBytes(pack.trip.bytes)] filled:YES go:^{ [pack drop]; [me p_close]; }]);
        add([self p_button:@"Keep the videos I haven\u2019t watched" filled:NO go:^{ [pack keep]; }]);
        add(_small);
    }
}
static double round_(double v) { return v < 6 ? floor(v * 2 + 0.5) / 2 : floor(v + 0.5); }
- (UISlider *)p_slider { return _long; }

- (void)p_start {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    _pack.cellular = NO;
    [_pack start:_hours later:_kept && _later.on people:_new && _people.on];
    [self show];
}

- (NSArray<NSString *> *)words {
    NSMutableArray *out = [NSMutableArray array];
    __block void (^in)(UIView *); __weak __block void (^again)(UIView *);
    again = in = ^(UIView *v) {
        if (v.hidden) return;
        if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [out addObject:[(UILabel *)v text]];
        else if ([v isKindOfClass:[UIButton class]]) { if ([(UIButton *)v configuration].title) [out addObject:[(UIButton *)v configuration].title]; }
        else for (UIView *s in v.subviews) again(s);
    };
    for (UIView *v in _page.arrangedSubviews) in(v);
    return out;
}
@end
