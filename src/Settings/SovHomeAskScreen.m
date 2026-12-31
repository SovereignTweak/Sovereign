#import "SovHomeAskScreen.h"
#import "SovHomeAsk.h"
#import "SovHomePhone.h"
#import "../SovereignJournal.h"

@interface SovHomeList (Ask)
- (void)turn:(NSDictionary *)r on:(BOOL)on;
- (void)refresh;
@end

static BOOL big(UITraitCollection *t) { return UIContentSizeCategoryIsAccessibilityCategory(t.preferredContentSizeCategory); }
static UILabel *text(UIFontTextStyle style, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = [UIFont preferredFontForTextStyle:style]; l.adjustsFontForContentSizeCategory = YES; l.textColor = color; l.numberOfLines = 0;
    return l;
}
static UIImage *mark(NSString *name, CGFloat size) { return [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]]; }
static void inside(UIView *in, UIView *v, CGFloat y, CGFloat x) {
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [in addSubview:v];
    NSLayoutConstraint *low = [v.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-y]; low.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:in.topAnchor constant:y], low,
        [v.leadingAnchor constraintEqualToAnchor:in.leadingAnchor constant:x], [v.trailingAnchor constraintEqualToAnchor:in.trailingAnchor constant:-x]]];
}

#pragma mark - Small phones, side by side

// Round like the phone in it, whatever size it gets.
@interface SovHomeRing : UIView @end
@implementation SovHomeRing
- (void)layoutSubviews { [super layoutSubviews]; self.layer.cornerRadius = 14 * (self.bounds.size.width - 12) / 100 + 6; }
@end

@interface SovHomePick : UIControl
@property (nonatomic, readonly) SovHomePhone *phone;
@property (nonatomic, readonly) UILabel *name;
@end
@implementation SovHomePick { UIView *_ring; UIImageView *_mark; UIStackView *_all; NSLayoutConstraint *_wide; NSUInteger _of; }
- (instancetype)initWithArt:(NSString *)art title:(NSString *)title of:(NSUInteger)n {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _of = n;
    _phone = [[SovHomePhone alloc] initWithArt:art];
    _ring = [SovHomeRing new]; _ring.layer.cornerCurve = kCACornerCurveContinuous; _ring.layer.borderWidth = 3;
    inside(_ring, _phone, 6, 6);
    _mark = [UIImageView new];
    [_mark setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _name = text(n > 3 ? UIFontTextStyleFootnote : UIFontTextStyleSubheadline, UIColor.labelColor);
    _name.text = title;
    _all = [[UIStackView alloc] initWithArrangedSubviews:@[_ring, _mark, _name]];
    _all.userInteractionEnabled = NO;
    inside(self, _all, 0, 0);
    _wide = [_ring.widthAnchor constraintLessThanOrEqualToConstant:104]; _wide.active = YES;
    NSLayoutConstraint *full = [_ring.widthAnchor constraintEqualToAnchor:self.widthAnchor]; full.priority = UILayoutPriorityDefaultHigh; full.active = YES;
    self.isAccessibilityElement = YES; self.accessibilityLabel = title;
    [self fit];
    return self;
}
- (void)fit {
    BOOL tall = !big(self.traitCollection);
    _all.axis = tall ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal; _all.alignment = UIStackViewAlignmentCenter; _all.spacing = tall ? 6 : 14;
    _wide.constant = tall ? 104 : 64;
    _name.textAlignment = tall ? NSTextAlignmentCenter : NSTextAlignmentNatural;
    [_all insertArrangedSubview:_mark atIndex:tall ? 1 : 2];
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self fit]; }
- (void)setSelected:(BOOL)on {
    [super setSelected:on];
    _phone.moving = on;
    _ring.layer.borderColor = (on ? UIColor.systemBlueColor : UIColor.clearColor).CGColor;
    _mark.image = mark(on ? @"checkmark.circle.fill" : @"circle", 21); _mark.tintColor = on ? UIColor.systemBlueColor : UIColor.tertiaryLabelColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
}
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; [UIView animateWithDuration:0.18 animations:^{ self.transform = on ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; }]; }
@end

@interface SovHomePicksCell : UITableViewCell
@property (nonatomic, copy) void (^picked)(NSDictionary *answer);
@property (nonatomic, readonly) NSArray<SovHomePick *> *picks;
@property (nonatomic, readonly) UILabel *line;
@end
@implementation SovHomePicksCell { UIStackView *_side; NSArray *_answers; }
- (instancetype)initWithQuestion:(NSDictionary *)q {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *all = [NSMutableArray array]; NSArray *answers = q[@"answers"];
    for (NSDictionary *a in answers) {
        SovHomePick *p = [[SovHomePick alloc] initWithArt:a[@"art"] title:a[@"title"] of:answers.count];
        [p addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [all addObject:p];
    }
    _picks = all;
    _side = [[UIStackView alloc] initWithArrangedSubviews:all];
    _line = text(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
    UIStackView *page = [[UIStackView alloc] initWithArrangedSubviews:@[_side, _line]];
    page.axis = UILayoutConstraintAxisVertical; page.spacing = 14;
    inside(self.contentView, page, 14, 14);
    [self fit];
    return self;
}
- (void)fit {
    BOOL tall = big(self.traitCollection);
    _side.axis = tall ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal; _side.distribution = tall ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
    _side.alignment = tall ? UIStackViewAlignmentFill : UIStackViewAlignmentTop; _side.spacing = tall ? 10 : _picks.count > 3 ? 6 : 10;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self fit]; }
- (void)show:(NSDictionary *)q {
    _answers = q[@"answers"];
    NSArray *chosen = [SovHomeAsk chosen:q];
    NSUInteger i = 0;
    for (NSDictionary *a in _answers) { _picks[i].accessibilityHint = [SovHomeAsk words:a[@"detail"]]; _picks[i].phone.art = a[@"art"]; _picks[i].selected = [SovHomeAsk isChosen:a]; i++; }
    NSString *line = chosen.count > 1 ? [SovHomeAsk words:q[@"both"]] : chosen.count ? [SovHomeAsk words:[chosen.firstObject objectForKey:@"detail"]] : @"You have your own mix here. You can see it under Every setting, or tap one of these to start over.";
    _line.text = line; _line.hidden = !line.length;
}
- (void)tapped:(SovHomePick *)p {
    NSUInteger i = [_picks indexOfObject:p];
    if (i == NSNotFound || i >= _answers.count) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.picked) self.picked(_answers[i]);
}
@end

#pragma mark - Tiles

@interface SovHomeTile : UIControl
@property (nonatomic, strong) NSDictionary *tile;
@property (nonatomic) BOOL hides;                    // on: it is gone
@end
@implementation SovHomeTile { UIImageView *_picture; UILabel *_name, *_state; }
- (instancetype)initWithTile:(NSDictionary *)t hides:(BOOL)hides {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _tile = t; _hides = hides;
    self.layer.cornerRadius = 16; self.layer.cornerCurve = kCACornerCurveContinuous;
    _picture = [[UIImageView alloc] initWithImage:mark(t[@"symbol"], 18)];
    _picture.contentMode = UIViewContentModeCenter;
    [_picture.widthAnchor constraintEqualToConstant:28].active = YES;
    _name = text(UIFontTextStyleSubheadline, UIColor.labelColor); _name.text = t[@"title"];
    _state = text(UIFontTextStyleCaption1, UIColor.secondaryLabelColor);
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[_name, _state]]; words.axis = UILayoutConstraintAxisVertical; words.spacing = 2;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[_picture, words]]; all.spacing = 8; all.alignment = UIStackViewAlignmentCenter; all.userInteractionEnabled = NO;
    inside(self, all, 11, 10);
    [self.heightAnchor constraintGreaterThanOrEqualToConstant:62].active = YES;
    self.isAccessibilityElement = YES; self.accessibilityLabel = t[@"title"];
    return self;
}
- (void)setSelected:(BOOL)on {
    [super setSelected:on];
    _state.text = _hides ? (on ? @"Hidden" : @"Shown") : on ? @"On" : @"Off";
    UIColor *c = on ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
    _state.textColor = c; _picture.tintColor = c;
    self.backgroundColor = on ? [UIColor.systemBlueColor colorWithAlphaComponent:0.14] : UIColor.tertiarySystemFillColor;
    _picture.image = mark(on && _hides ? @"eye.slash" : _tile[@"symbol"], 18);
    self.accessibilityValue = _state.text; self.accessibilityTraits = UIAccessibilityTraitButton;
}
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; [UIView animateWithDuration:0.18 animations:^{ self.transform = on ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }]; }
@end

@interface SovHomeTilesCell : UITableViewCell
@property (nonatomic, copy) void (^flipped)(NSDictionary *tile, BOOL on);
@property (nonatomic, readonly) NSArray<SovHomeTile *> *tiles;
@end
@implementation SovHomeTilesCell { UIStackView *_rows; BOOL _one; }
- (instancetype)initWithQuestion:(NSDictionary *)q {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *all = [NSMutableArray array];
    for (NSDictionary *t in q[@"tiles"]) {
        SovHomeTile *v = [[SovHomeTile alloc] initWithTile:t hides:[q[@"kind"] isEqual:@"hide"]];
        [v addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [all addObject:v];
    }
    _tiles = all;
    _rows = [UIStackView new]; _rows.axis = UILayoutConstraintAxisVertical; _rows.spacing = 8;
    inside(self.contentView, _rows, 12, 12);
    [self fit];
    return self;
}
- (void)fit {
    BOOL one = big(self.traitCollection);
    if (_rows.arrangedSubviews.count && one == _one) return;
    _one = one;
    for (UIView *v in _rows.arrangedSubviews) [v removeFromSuperview];
    for (NSUInteger i = 0; i < _tiles.count; i += one ? 1 : 2) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:one ? @[_tiles[i]] : i + 1 < _tiles.count ? @[_tiles[i], _tiles[i + 1]] : @[_tiles[i], [UIView new]]];
        r.distribution = UIStackViewDistributionFillEqually; r.spacing = 8;
        [_rows addArrangedSubview:r];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self fit]; }
- (void)show:(NSDictionary *)q {
    NSUInteger i = 0;
    for (NSDictionary *t in q[@"tiles"]) { _tiles[i].tile = t; _tiles[i].selected = [SovHomeAsk isChosen:t]; i++; }
}
- (void)tapped:(SovHomeTile *)v { [[UISelectionFeedbackGenerator new] selectionChanged]; if (self.flipped) self.flipped(v.tile, !v.selected); }
@end

#pragma mark - A video page to tap on

// What can be there, where, and which switch it is. Hides: the switch takes it away.
@interface SovHomeStage : UIView
@property (nonatomic, copy) void (^tapped)(NSString *key, BOOL on);
@end
@implementation SovHomeStage { NSMutableArray<UIControl *> *_parts; NSMutableArray<NSDictionary *> *_what; CAGradientLayer *_back; }
static NSArray<NSDictionary *> *parts(void) {
    NSDictionary *(^p)(NSString *, NSString *, BOOL, NSString *, NSString *, CGFloat, CGFloat, CGFloat) = ^(NSString *key, NSString *name, BOOL hides, NSString *symbol, NSString *words, CGFloat x, CGFloat y, CGFloat w) {
        NSMutableDictionary *d = [@{@"key": key, @"name": name, @"hides": @(hides), @"at": @[@(x), @(y), @(w)]} mutableCopy]; d[@"symbol"] = symbol; d[@"words"] = words; return (NSDictionary *)d;
    };
    return @[
        p(@"sov_hideFriendsTab", @"Friends", YES, nil, @"Friends", 74, 26, 64),
        p(@"sov_eyeButton", @"Eye button", NO, @"eye", nil, 226, 70, 40),
        p(@"sov_hideCommentElement", @"Comments", YES, @"ellipsis.bubble.fill", nil, 226, 186, 40),
        p(@"sov_notInterested", @"Not interested", NO, @"hand.thumbsdown.fill", nil, 226, 230, 40),
        p(@"sov_hideShareElement", @"Share", YES, @"arrowshape.turn.up.right.fill", nil, 226, 274, 40),
        p(@"sov_hideMusicElement", @"Sound", YES, @"music.note", nil, 226, 318, 40),
        p(@"sov_noTako", @"AI button", YES, @"sparkles", @"Ask AI", 52, 252, 84),
        p(@"sov_handles", @"Handles instead of names", NO, nil, @"@handle", 47, 288, 74),
        p(@"sov_postedFlag", @"Country", NO, @"flag.fill", nil, 108, 288, 36),
        p(@"sov_progressBar", @"Progress bar", NO, nil, @"bar", 125, 350, 230),
        p(@"sov_hidePlusButton", @"+ button", YES, @"plus.app.fill", nil, 125, 384, 44),
    ];
}
- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.layer.cornerRadius = 30; self.layer.cornerCurve = kCACornerCurveContinuous; self.clipsToBounds = YES;
    _back = [CAGradientLayer layer]; _back.colors = @[(id)[UIColor colorWithRed:0.17 green:0.24 blue:0.42 alpha:1].CGColor, (id)[UIColor colorWithRed:0.42 green:0.29 blue:0.42 alpha:1].CGColor, (id)[UIColor colorWithRed:0.62 green:0.34 blue:0.33 alpha:1].CGColor];
    [self.layer addSublayer:_back];
    [self.widthAnchor constraintEqualToConstant:250].active = YES; [self.heightAnchor constraintEqualToConstant:410].active = YES;
    // What stays: so that it looks like the page it is about.
    void (^fixed)(NSString *, NSString *, CGFloat, CGFloat, CGFloat, CGFloat) = ^(NSString *symbol, NSString *words, CGFloat size, CGFloat x, CGFloat y, CGFloat a) {
        UIView *v;
        if (symbol) { v = [[UIImageView alloc] initWithImage:mark(symbol, size)]; v.tintColor = UIColor.whiteColor; }
        else { UILabel *l = [UILabel new]; l.text = words; l.font = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold]; l.textColor = UIColor.whiteColor; v = l; }
        [v sizeToFit]; v.center = CGPointMake(x, y); v.alpha = a; v.isAccessibilityElement = NO; [self addSubview:v];
    };
    fixed(nil, @"For You", 14, 140, 26, 1); fixed(@"magnifyingglass", nil, 14, 228, 26, 1); fixed(@"heart.fill", nil, 22, 226, 146, 1);
    fixed(nil, @"The best noodles in town", 13, 90, 316, 0.9);
    fixed(@"house.fill", nil, 17, 25, 384, 1); fixed(@"person.2.fill", nil, 16, 75, 384, 0.7); fixed(@"tray.fill", nil, 16, 175, 384, 0.7); fixed(@"person.fill", nil, 17, 225, 384, 0.7);
    _parts = [NSMutableArray array]; _what = [NSMutableArray array];
    for (NSDictionary *d in parts()) {
        if (![SovHomeCatalog rowForKey:d[@"key"]]) continue;
        CGFloat x = [d[@"at"][0] doubleValue], y = [d[@"at"][1] doubleValue], w = [d[@"at"][2] doubleValue];
        BOOL bar = [d[@"words"] isEqual:@"bar"];
        UIControl *c = [[UIControl alloc] initWithFrame:CGRectMake(x - w / 2, y - 18, w, 36)];
        c.layer.cornerRadius = 11; c.layer.cornerCurve = kCACornerCurveContinuous;
        UIStackView *in = [UIStackView new]; in.spacing = 4; in.alignment = UIStackViewAlignmentCenter; in.userInteractionEnabled = NO; in.translatesAutoresizingMaskIntoConstraints = NO;
        if (d[@"symbol"]) { UIImageView *i = [[UIImageView alloc] initWithImage:mark(d[@"symbol"], d[@"words"] ? 12 : [d[@"key"] isEqual:@"sov_hidePlusButton"] ? 26 : 19)]; i.tintColor = UIColor.whiteColor; [in addArrangedSubview:i]; }
        if (d[@"words"] && !bar) { UILabel *l = [UILabel new]; l.text = d[@"words"]; l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; l.textColor = UIColor.whiteColor; [in addArrangedSubview:l]; }
        if (bar) {
            UIView *line = [UIView new], *part = [UIView new]; line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35]; part.backgroundColor = UIColor.whiteColor; line.layer.cornerRadius = part.layer.cornerRadius = 2;
            part.frame = CGRectMake(0, 0, 90, 4); [line addSubview:part]; [in addArrangedSubview:line]; [NSLayoutConstraint activateConstraints:@[[line.widthAnchor constraintEqualToConstant:w - 18], [line.heightAnchor constraintEqualToConstant:4]]];
        }
        [c addSubview:in]; [NSLayoutConstraint activateConstraints:@[[in.centerXAnchor constraintEqualToAnchor:c.centerXAnchor], [in.centerYAnchor constraintEqualToAnchor:c.centerYAnchor]]];
        CAShapeLayer *dash = [CAShapeLayer layer]; dash.name = @"dash"; dash.fillColor = nil; dash.strokeColor = [UIColor colorWithWhite:1 alpha:0.75].CGColor; dash.lineWidth = 1; dash.lineDashPattern = @[@4, @3];
        dash.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(c.bounds, 1, 1) cornerRadius:10].CGPath; [c.layer addSublayer:dash];
        [c addTarget:self action:@selector(hit:) forControlEvents:UIControlEventTouchUpInside];
        c.isAccessibilityElement = YES; c.accessibilityLabel = d[@"name"]; c.accessibilityTraits = UIAccessibilityTraitButton;
        [self addSubview:c]; [_parts addObject:c]; [_what addObject:d];
    }
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; _back.frame = self.bounds; }
- (BOOL)there:(NSDictionary *)d { return [SovHomeCatalog isOn:d[@"key"]] != [d[@"hides"] boolValue]; }
- (void)show {
    [_parts enumerateObjectsUsingBlock:^(UIControl *c, NSUInteger i, BOOL *_) {
        BOOL there = [self there:self->_what[i]];
        UIView *in = c.subviews.firstObject;
        c.accessibilityValue = there ? @"Shown" : @"Hidden";
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            in.alpha = there ? 1 : 0.32; in.transform = there ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.82, 0.82);
            c.backgroundColor = there ? [UIColor colorWithWhite:1 alpha:0.14] : UIColor.clearColor;
        } completion:nil];
        for (CALayer *l in c.layer.sublayers) if ([l.name isEqual:@"dash"]) l.hidden = there;
    }];
}
- (void)hit:(UIControl *)c {
    NSDictionary *d = _what[[_parts indexOfObject:c]];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.tapped) self.tapped(d[@"key"], ![SovHomeCatalog isOn:d[@"key"]]);
}
@end

@interface SovHomeStageCell : UITableViewCell
@property (nonatomic, readonly) SovHomeStage *stage;
@end
@implementation SovHomeStageCell
- (instancetype)init {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _stage = [SovHomeStage new]; _stage.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_stage];
    NSLayoutConstraint *low = [_stage.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-16]; low.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[[_stage.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:16], low, [_stage.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor]]];
    return self;
}
@end

#pragma mark - The page

@implementation SovHomeAskScreen { NSString *_page, *_at; NSMutableDictionary<NSString *, UITableViewCell *> *_cells; }

- (instancetype)initWithPage:(NSString *)page { return [self initWithPage:page at:nil]; }
- (instancetype)initWithPage:(NSString *)page at:(NSString *)question {
    if (!(self = [super init])) return nil;
    _page = [page copy]; _at = [question copy]; _cells = [NSMutableDictionary dictionary];
    self.title = page;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}

- (NSArray *)build {
    __weak typeof(self) me = self;
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *q in [SovHomeAsk questionsFor:_page]) {
        NSString *ask = q[@"ask"], *kind = q[@"kind"];
        NSMutableArray *rows = [NSMutableArray array];
        if ([kind isEqual:@"phones"]) {
            SovHomePicksCell *c = (id)_cells[ask];
            if (!c) { _cells[ask] = c = [[SovHomePicksCell alloc] initWithQuestion:q]; c.picked = ^(NSDictionary *a) { [me pick:a]; }; }
            [c show:q];
            [rows addObject:@{@"title": ask, @"cell": c}];
            NSArray *chosen = [SovHomeAsk chosen:q];
            NSMutableArray *then = [NSMutableArray array];          // the bedtime of two answers is one row
            for (NSDictionary *a in chosen) for (id r in a[@"then"]) if (![then containsObject:r]) [then addObject:r];
            NSMutableSet *there = [NSMutableSet set];
            for (NSDictionary *r in [SovHomeAsk rows:then]) { NSString *n = r[@"key"] ?: r[@"title"]; if (![there containsObject:n]) { [there addObject:n]; [rows addObject:r]; } }
        } else if ([kind isEqual:@"list"]) {
            for (NSDictionary *a in q[@"answers"]) {
                NSMutableDictionary *r = [@{@"title": a[@"title"], @"tick": @([SovHomeAsk isChosen:a]), @"one": @YES, @"action": ^(UIViewController *_) { [me pick:a]; }} mutableCopy];
                r[@"detail"] = [SovHomeAsk words:a[@"detail"]];
                [rows addObject:r];
            }
        } else if (q[@"tiles"]) {
            SovHomeTilesCell *c = (id)_cells[ask];
            if (!c) { _cells[ask] = c = [[SovHomeTilesCell alloc] initWithQuestion:q]; c.flipped = ^(NSDictionary *t, BOOL on) { [me flip:t on:on]; }; }
            [c show:q];
            [rows addObject:@{@"title": ask, @"cell": c}];
        } else if ([kind isEqual:@"buttons"]) {
            SovHomeStageCell *c = (id)_cells[ask];
            if (!c) { _cells[ask] = c = [SovHomeStageCell new]; c.stage.tapped = ^(NSString *key, BOOL on) { [me turn:[SovHomeCatalog rowForKey:key] on:on]; }; }
            [c.stage show];
            [rows addObject:@{@"title": ask, @"cell": c}];
        }
        [rows addObjectsFromArray:[SovHomeAsk rows:q[@"rows"]]];
        if (!rows.count) continue;
        NSMutableDictionary *s = [@{@"title": ask, @"rows": rows} mutableCopy];
        s[@"footer"] = [SovHomeAsk words:q[@"footer"]];
        [out addObject:s];
    }
    NSString *page = _page;
    NSUInteger n = 0;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:page]) n = g.rows.count;
    if (n) [out addObject:@{@"rows": @[@{@"title": @"Every setting", @"detail": [NSString stringWithFormat:@"All %lu settings on this page, one by one.", (unsigned long)n], @"push": ^UIViewController *{
        UIViewController *all = [[SovHomeGroupScreen alloc] initWithGroup:page]; all.title = @"Every setting"; return all;
    }}]}];
    return out;
}

// Not a warning: a shorter history takes away what is older, and that does not come back.
- (void)pick:(NSDictionary *)a {
    void (^now)(void) = ^{ [SovHomeAsk choose:a]; [self refresh]; };
    NSInteger days = [a[@"days"] integerValue], was = [NSUserDefaults.standardUserDefaults integerForKey:@"sov_journalDays"];
    if (!days || (was && days >= was)) { now(); return; }
    UIAlertController *ask = [UIAlertController alertControllerWithTitle:@"Delete older history?" message:[NSString stringWithFormat:@"Sovereign will delete every video from your history that you watched more than %ld days ago. You can\u2019t undo this.", (long)days] preferredStyle:UIAlertControllerStyleAlert];
    [ask addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { now(); }]];
    [ask addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ask animated:YES completion:nil];
}
- (void)flip:(NSDictionary *)t on:(BOOL)on {
    NSDictionary *r = t[@"key"] ? [SovHomeCatalog rowForKey:t[@"key"]] : nil;
    if (r) { [self turn:r on:on]; return; }                 // asks first where two switches fight
    [SovHomeAsk put:t on:on];
    [self refresh];
}

#pragma mark table

- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    NSString *title = self.sections[s][@"title"];
    if (!title) return nil;
    UITableViewHeaderFooterView *v = [t dequeueReusableHeaderFooterViewWithIdentifier:@"ask"] ?: [[UITableViewHeaderFooterView alloc] initWithReuseIdentifier:@"ask"];
    UIListContentConfiguration *c = [UIListContentConfiguration prominentInsetGroupedHeaderConfiguration];
    c.text = title;
    v.contentConfiguration = c;
    return v;
}
- (void)tableView:(UITableView *)t willDisplayHeaderView:(UITableViewHeaderFooterView *)v forSection:(NSInteger)s {}

- (void)refresh {
    [super refresh];
    // The line below the tiles says what stops working, so it changes with them.
    for (NSUInteger s = 0; s < self.sections.count; s++) {
        UITableViewHeaderFooterView *f = [self.tableView footerViewForSection:s];
        if (f && ![f.textLabel.text ?: @"" isEqual:self.sections[s][@"footer"] ?: @""]) { [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:s] withRowAnimation:UITableViewRowAnimationNone]; }
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_at) return;
    NSUInteger s = [self.sections indexOfObjectPassingTest:^BOOL(NSDictionary *d, NSUInteger i, BOOL *_) { return [d[@"title"] isEqual:self->_at]; }];
    _at = nil;
    if (s != NSNotFound) [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:s] atScrollPosition:UITableViewScrollPositionTop animated:NO];
}
@end
