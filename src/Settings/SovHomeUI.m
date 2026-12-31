#import "../SovereignMeet.h"
#import "../SovereignNews.h"
#import "../SovereignRegion.h"
#import "../SovereignWelcome.h"
#import "SovHomeUI.h"
#import "SovHomeHealth.h"
#import "SovHomeToday.h"
#import "../SovereignGuard.h"
#import "../SovereignJournal.h"

static UIFont *font(UIFontTextStyle style, UIFontWeight weight) {
    UIFont *f = [UIFont systemFontOfSize:[UIFontDescriptor preferredFontDescriptorWithTextStyle:style
        compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]].pointSize weight:weight];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:f];
}
static UILabel *label(UIFontTextStyle style, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = [UIFont preferredFontForTextStyle:style];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}
static UIStackView *stack(UILayoutConstraintAxis axis, CGFloat space, NSArray<UIView *> *views) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = space;
    return s;
}
static void fill(UIView *in, UIView *v, CGFloat h, CGFloat w) {
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [in addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:in.topAnchor constant:h], [v.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-h],
        [v.leadingAnchor constraintEqualToAnchor:in.leadingAnchor constant:w], [v.trailingAnchor constraintEqualToAnchor:in.trailingAnchor constant:-w],
    ]];
}
static BOOL big(UITraitCollection *t) { return UIContentSizeCategoryIsAccessibilityCategory(t.preferredContentSizeCategory); }

#pragma mark - One row

@interface SovHomeCell : UITableViewCell
@property (nonatomic, strong) NSDictionary *row;
@property (nonatomic, strong) UISwitch *toggle;
@property (nonatomic, copy) void (^flip)(BOOL on);
@end

@implementation SovHomeCell {
    UIView *_tile, *_dot;
    UIImageView *_glyph;
    UILabel *_title, *_detail, *_note;
    UITextField *_field;
    UIStackView *_words, *_line;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    _title = label(UIFontTextStyleBody, UIColor.labelColor);
    _detail = label(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
    _note = label(UIFontTextStyleFootnote, UIColor.systemOrangeColor);
    _words = stack(UILayoutConstraintAxisVertical, 2, @[_title, _detail, _note]);
    [_words setCustomSpacing:5 afterView:_detail];

    _tile = [UIView new];
    _tile.layer.cornerRadius = 7;
    _tile.layer.cornerCurve = kCACornerCurveContinuous;
    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.translatesAutoresizingMaskIntoConstraints = NO;
    [_tile addSubview:_glyph];
    _dot = [UIView new];
    _dot.layer.cornerRadius = 4;
    _field = [UITextField new];
    _field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _field.adjustsFontForContentSizeCategory = YES;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.returnKeyType = UIReturnKeyDone;
    [_field setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];

    _line = stack(UILayoutConstraintAxisHorizontal, 14, @[_tile, _dot, _words, _field]);
    _line.alignment = UIStackViewAlignmentCenter;
    _line.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_line];
    UILayoutGuide *m = self.contentView.layoutMarginsGuide;
    NSLayoutConstraint *low = [_line.bottomAnchor constraintEqualToAnchor:m.bottomAnchor];
    low.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [_line.topAnchor constraintEqualToAnchor:m.topAnchor], low,
        [_line.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [_line.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:46],
        [_tile.widthAnchor constraintEqualToConstant:30], [_tile.heightAnchor constraintEqualToConstant:30],
        [_glyph.centerXAnchor constraintEqualToAnchor:_tile.centerXAnchor], [_glyph.centerYAnchor constraintEqualToAnchor:_tile.centerYAnchor],
        [_dot.widthAnchor constraintEqualToConstant:8], [_dot.heightAnchor constraintEqualToConstant:8],
        [_field.heightAnchor constraintGreaterThanOrEqualToConstant:30],
    ]];
    return self;
}

static NSAttributedString *warning(NSString *text) {
    NSTextAttachment *mark = [NSTextAttachment new];
    mark.image = [[UIImage systemImageNamed:@"exclamationmark.triangle.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleCaption1]] imageWithTintColor:UIColor.systemOrangeColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    NSMutableAttributedString *s = [[NSAttributedString attributedStringWithAttachment:mark] mutableCopy];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:text]]];
    [s addAttribute:NSForegroundColorAttributeName value:UIColor.labelColor range:NSMakeRange(1, s.length - 1)];
    [s addAttribute:NSFontAttributeName value:[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote] range:NSMakeRange(0, s.length)];
    return s;
}

- (void)show:(NSDictionary *)r delegate:(id<UITextFieldDelegate>)delegate changed:(void (^)(void))changed {
    self.row = r;
    NSString *key = r[@"key"];
    BOOL isText = r[@"text"] != nil, isChoice = r[@"choices"] != nil, isSwitch = key && !isText && !isChoice;
    BOOL on = isSwitch && [SovHomeCatalog isOn:key];
    NSString *first = [SovHomeCatalog waitsFor:r];
    BOOL waits = first != nil;

    // Acts at once, or deletes something: blue or red, and no chevron.
    BOOL plain = [r[@"style"] isEqual:@"plain"], destructive = [r[@"style"] isEqual:@"destructive"];
    NSString *value = [r[@"value"] isKindOfClass:[NSString class]] ? r[@"value"] : r[@"value"] ? ((NSString *(^)(void))r[@"value"])() : nil;

    _title.text = r[@"title"];
    _title.textColor = r[@"tint"] ?: destructive ? UIColor.systemRedColor : plain ? UIColor.systemBlueColor : UIColor.labelColor;
    NSString *detail = r[@"detail"];
    if (waits) detail = isText ? nil : [NSString stringWithFormat:@"Turn on \"%@\" first.", [SovHomeCatalog titleForKey:first]];
    _detail.text = detail;
    _detail.hidden = !detail.length;
    NSString *note = [SovHomeCatalog conflictFor:key] && on ? [SovHomeCatalog conflictFor:key] : on ? (r[@"risk"] ?: r[@"note"]) : isSwitch ? r[@"noteOff"] : r[@"note"];
    _note.hidden = !note.length;
    if (note.length) _note.attributedText = warning(note);

    UIColor *color = r[@"color"];
    _tile.hidden = !r[@"symbol"] && !r[@"glyph"];
    _tile.backgroundColor = r[@"symbol"] ? color : UIColor.clearColor;
    _glyph.tintColor = r[@"symbol"] ? UIColor.whiteColor : color ?: UIColor.tintColor;
    _glyph.image = [UIImage systemImageNamed:r[@"symbol"] ?: r[@"glyph"] ?: @"circle"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:r[@"symbol"] ? 15 : 22 weight:UIImageSymbolWeightMedium]];
    _dot.hidden = !r[@"dot"];
    _dot.backgroundColor = r[@"dot"];

    _field.hidden = !isText;
    _line.axis = isText && big(self.traitCollection) ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _line.alignment = _line.axis == UILayoutConstraintAxisVertical ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    if (isText) {
        _field.textAlignment = _line.axis == UILayoutConstraintAxisVertical ? NSTextAlignmentNatural : NSTextAlignmentRight;
        _field.placeholder = r[@"text"];
        _field.text = [NSUserDefaults.standardUserDefaults stringForKey:key];
        _field.keyboardType = r[@"number"] ? UIKeyboardTypeNumbersAndPunctuation : UIKeyboardTypeDefault;
        _field.delegate = delegate;
        _field.accessibilityIdentifier = key;
        _field.accessibilityLabel = r[@"title"];
        _field.accessibilityHint = r[@"detail"];
    }

    self.accessoryView = nil;
    self.accessoryType = UITableViewCellAccessoryNone;
    self.selectionStyle = r[@"action"] || r[@"push"] ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (isSwitch) {
        if (!self.toggle) {
            self.toggle = [UISwitch new];
            [self.toggle addTarget:self action:@selector(flipped) forControlEvents:UIControlEventValueChanged];
        }
        if (self.toggle.on != on) [self.toggle setOn:on animated:self.window != nil];
        self.accessoryView = self.toggle;
    } else if (isChoice) {
        self.accessoryView = [self choiceButton:r waits:waits changed:changed];
    } else if (r[@"tick"]) {
        BOOL yes = [r[@"tick"] boolValue];
        UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:yes ? @"checkmark.circle.fill" : @"circle"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22]]];
        v.tintColor = yes ? UIColor.systemBlueColor : UIColor.tertiaryLabelColor;
        self.accessoryView = v;
    } else if (value) {
        UILabel *l = label(UIFontTextStyleBody, UIColor.secondaryLabelColor);
        l.numberOfLines = 1;
        l.text = value;
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
        chevron.tintColor = UIColor.tertiaryLabelColor;
        chevron.hidden = !r[@"push"] && !r[@"region"];
        UIStackView *s = stack(UILayoutConstraintAxisHorizontal, 8, @[l, chevron]);
        s.alignment = UIStackViewAlignmentCenter;
        CGSize size = [s systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
        s.frame = CGRectMake(0, 0, MIN(size.width, 190), size.height);
        self.accessoryView = s;
    } else if (r[@"push"] || (r[@"action"] && !r[@"tint"] && !r[@"glyph"] && !plain && !destructive)) {
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    self.contentView.alpha = waits ? 0.45 : 1;
    self.accessoryView.alpha = waits ? 0.45 : 1;
    self.userInteractionEnabled = !waits;

    self.isAccessibilityElement = !isText && !isChoice;
    self.accessibilityLabel = r[@"title"];
    self.accessibilityValue = isSwitch ? (on ? @"On" : @"Off") : r[@"tick"] ? ([r[@"tick"] boolValue] ? (r[@"one"] ? @"Selected" : @"Included") : r[@"one"] ? nil : @"Not changed") : value;
    self.accessibilityHint = [@[detail ?: @"", note ?: @""] componentsJoinedByString:@" "];
    self.accessibilityTraits = (isSwitch || r[@"action"] || r[@"push"] ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText)
        | (waits ? UIAccessibilityTraitNotEnabled : 0);
}

- (UIButton *)choiceButton:(NSDictionary *)r waits:(BOOL)waits changed:(void (^)(void))changed {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    id now = [d objectForKey:r[@"key"]] ?: r[@"default"];
    NSMutableArray *items = [NSMutableArray array];
    NSString *shown = nil;
    for (NSArray *c in r[@"choices"]) {
        BOOL is = [c[1] isEqual:now];
        if (is) shown = c[0];
        UIAction *a = [UIAction actionWithTitle:c[0] image:nil identifier:nil handler:^(UIAction *_) {
            [d setObject:c[1] forKey:r[@"key"]];
            if (changed) changed();
        }];
        a.state = is ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:a];
    }
    // A value set some other way is still shown as it is.
    if (!shown) shown = r[@"default"] && ![now isKindOfClass:[NSNumber class]] ? [r[@"choices"] firstObject][0]
        : [r[@"key"] isEqual:@"sov_liveButtonOpens"] ? [r[@"choices"] firstObject][0] : [now description];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.menu = [UIMenu menuWithTitle:@"" children:items];
    b.showsMenuAsPrimaryAction = YES;
    b.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    b.titleLabel.adjustsFontForContentSizeCategory = YES;
    b.enabled = !waits;
    b.tintColor = waits ? UIColor.quaternaryLabelColor : UIColor.secondaryLabelColor;
    [b setTitleColor:b.tintColor forState:UIControlStateNormal];
    [b setTitleColor:b.tintColor forState:UIControlStateDisabled];
    [b setTitle:[shown stringByAppendingString:@" "] forState:UIControlStateNormal];
    [b setImage:[UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    b.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    b.accessibilityLabel = r[@"title"];
    b.accessibilityValue = shown;
    CGSize s = [b sizeThatFits:CGSizeMake(260, 44)];
    b.frame = CGRectMake(0, 0, MIN(s.width + 4, 240), MAX(44, s.height));
    return b;
}

- (void)flipped { if (self.flip) self.flip(self.toggle.on); }
- (BOOL)accessibilityActivate {
    if (self.toggle && self.accessoryView == self.toggle) {
        if (self.flip) self.flip(!self.toggle.on);
        return YES;
    }
    return [super accessibilityActivate];
}
@end

#pragma mark - A list of rows

@implementation SovHomeList {
    UIView *_bar;
    UIButton *_button;
    void (^_press)(void);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // TikTok tints its windows; this screen keeps the system's colors.
    self.view.tintColor = UIColor.systemBlueColor;
    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [_tableView registerClass:[SovHomeCell class] forCellReuseIdentifier:@"row"];
    [self.view addSubview:_tableView];
    UINavigationBarAppearance *a = [UINavigationBarAppearance new];
    [a configureWithDefaultBackground];
    self.navigationItem.standardAppearance = a;
    if (self.navigationController.viewControllers.firstObject == self && !self.navigationItem.rightBarButtonItem) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    }
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(rebuild) name:SovGuardChangedNotification object:nil];
    [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [self rebuild];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuild];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)keyboard:(NSNotification *)n {
    CGRect end = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat under = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(end) - self.view.safeAreaInsets.bottom);
    UIEdgeInsets i = _tableView.contentInset;
    i.bottom = MAX(under, _bar && !_bar.hidden ? 76 : 0);
    _tableView.contentInset = i;
}

- (NSArray<NSDictionary *> *)build { return self.sections; }
- (void)rebuild {
    if (!self.isViewLoaded) return;
    self.sections = [self build];
    [_tableView reloadData];
}

- (void)setBottomButton:(NSString *)title action:(void (^)(void))action {
    _press = [action copy];
    if (!_bar && title) {
        UIVisualEffectView *bar = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
        _button = [UIButton buttonWithType:UIButtonTypeSystem];
        _button.titleLabel.font = font(UIFontTextStyleBody, UIFontWeightSemibold);
        _button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [_button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        [_button setTitleColor:UIColor.tertiaryLabelColor forState:UIControlStateDisabled];
        _button.layer.cornerRadius = 14;
        _button.layer.cornerCurve = kCACornerCurveContinuous;
        [_button addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[bar, _button]) v.translatesAutoresizingMaskIntoConstraints = NO;
        [bar.contentView addSubview:_button];
        [self.view addSubview:bar];
        UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
            [bar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
            [_button.topAnchor constraintEqualToAnchor:bar.topAnchor constant:12],
            [_button.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
            [_button.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20], [_button.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
            [_button.heightAnchor constraintGreaterThanOrEqualToConstant:50],
        ]];
        _bar = bar;
        _tableView.contentInset = UIEdgeInsetsMake(0, 0, 76, 0);
    }
    _bar.hidden = !title;
    [UIView performWithoutAnimation:^{
        [self->_button setTitle:title forState:UIControlStateNormal];
        [self->_button layoutIfNeeded];
    }];
    _button.enabled = action != nil;
    _button.backgroundColor = action ? UIColor.systemBlueColor : UIColor.tertiarySystemFillColor;
}
- (void)pressed { if (_press) _press(); }

- (void)say:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark table

- (NSDictionary *)rowAt:(NSIndexPath *)p { return self.sections[p.section][@"rows"][p.row]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [self.sections[s][@"rows"] count]; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.sections[s][@"title"]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return self.sections[s][@"footer"]; }
- (void)tableView:(UITableView *)t willDisplayHeaderView:(UITableViewHeaderFooterView *)v forSection:(NSInteger)s {
    // The system's own look for these headers is capitals; the words read calmer without.
    v.textLabel.text = self.sections[s][@"title"];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    NSDictionary *r = [self rowAt:p];
    if (r[@"cell"]) return r[@"cell"];
    SovHomeCell *c = [t dequeueReusableCellWithIdentifier:@"row" forIndexPath:p];
    [self fill:c with:r];
    return c;
}
- (void)fill:(SovHomeCell *)c with:(NSDictionary *)r {
    __weak typeof(self) me = self;
    if (r[@"region"]) {
        NSMutableDictionary *full = [r mutableCopy];
        full[@"value"] = [SovereignRegion words];
        r = full;
    }
    [c show:r delegate:self changed:^{ [me refresh]; }];
    c.flip = ^(BOOL on) { [me turn:r on:on]; };
}
// Notes and dependent rows follow a switch without a full reload. Rows that only
// matter while it is on slide in and out below it.
static NSString *nameOf(NSDictionary *r) { return r[@"key"] ?: r[@"title"] ?: @""; }

- (void)refresh {
    NSArray<NSDictionary *> *before = self.sections, *now = [self build];
    NSMutableArray<NSIndexPath *> *gone = [NSMutableArray array], *new = [NSMutableArray array];
    BOOL same = before.count == now.count;
    for (NSUInteger s = 0; same && s < now.count; s++) {
        NSArray *old = before[s][@"rows"], *next = now[s][@"rows"];
        same = before[s][@"title"] == now[s][@"title"] || [before[s][@"title"] isEqual:now[s][@"title"]];
        NSMutableSet *had = [NSMutableSet set], *has = [NSMutableSet set];
        for (NSDictionary *r in old) [had addObject:nameOf(r)];
        for (NSDictionary *r in next) [has addObject:nameOf(r)];
        [old enumerateObjectsUsingBlock:^(NSDictionary *r, NSUInteger i, BOOL *stop) { if (![has containsObject:nameOf(r)]) [gone addObject:[NSIndexPath indexPathForRow:i inSection:s]]; }];
        [next enumerateObjectsUsingBlock:^(NSDictionary *r, NSUInteger i, BOOL *stop) { if (![had containsObject:nameOf(r)]) [new addObject:[NSIndexPath indexPathForRow:i inSection:s]]; }];
        same = same && old.count - [[gone filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"section == %lu", s]] count]
                       + [[new filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"section == %lu", s]] count] == next.count;
    }
    if (!same || !self.view.window) { [self rebuild]; return; }
    self.sections = now;
    [_tableView performBatchUpdates:^{
        [self->_tableView deleteRowsAtIndexPaths:gone withRowAnimation:UITableViewRowAnimationFade];
        [self->_tableView insertRowsAtIndexPaths:new withRowAnimation:UITableViewRowAnimationFade];
    } completion:nil];
    for (SovHomeCell *c in _tableView.visibleCells) {
        NSIndexPath *p = [_tableView indexPathForCell:c];
        if ([c isKindOfClass:[SovHomeCell class]] && p) [self fill:c with:[self rowAt:p]];
    }
    [_tableView performBatchUpdates:nil completion:nil];   // notes can change a row's height
}

- (void)turn:(NSDictionary *)r on:(BOOL)on {
    void (^set)(void) = ^{ [SovHomeCatalog set:on row:r]; [self refresh]; };
    NSString *rival = on ? [SovHomeCatalog rival:r[@"key"]] : nil;
    if (!on || (!r[@"risk"] && !rival)) { set(); return; }

    NSMutableArray *why = [NSMutableArray array];
    if (r[@"risk"]) [why addObject:r[@"risk"]];
    if (rival) [why addObject:[SovHomeCatalog conflictFor:r[@"key"]]];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Turn on \"%@\"?", r[@"title"]]
        message:[why componentsJoinedByString:@"\n\n"] preferredStyle:UIAlertControllerStyleAlert];
    if (rival) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Turn on instead of \"%@\"", [SovHomeCatalog titleForKey:rival]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [SovHomeCatalog set:NO row:[SovHomeCatalog rowForKey:rival]];
            set();
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:rival ? @"Turn it on and keep both" : @"Turn on" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) { [self refresh]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    NSDictionary *r = [self rowAt:p];
    UIViewController *(^push)(void) = r[@"push"];
    void (^action)(UIViewController *) = r[@"action"];
    if (push) [self.navigationController pushViewController:push() animated:YES];
    else if (action) action(self);
}

#pragma mark text

- (BOOL)textFieldShouldReturn:(UITextField *)f { [f resignFirstResponder]; return YES; }
- (void)textFieldDidEndEditing:(UITextField *)f {
    NSString *key = f.accessibilityIdentifier;
    if (!key.length) return;
    NSString *text = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([SovHomeCatalog rowForKey:key][@"number"]) {
        text = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet] componentsJoinedByString:@""];
        f.text = text;
    }
    [NSUserDefaults.standardUserDefaults setObject:text forKey:key];
}
@end

#pragma mark - One group

@implementation SovHomeGroupScreen { NSString *_name; }
- (instancetype)initWithGroup:(NSString *)title {
    self = [super init];
    _name = [title copy];
    self.title = title;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    NSMutableArray *out = [NSMutableArray array];
    BOOL lists = NO;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) {
        if ([g.title isEqual:_name]) for (NSDictionary *r in g.rows) lists |= [r[@"filled"] boolValue] && [[NSUserDefaults.standardUserDefaults stringForKey:r[@"key"]] length];
    }
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:_name]) for (NSDictionary *s in g.sections) {
        // Only what can do something now. Search still finds the rest, and says what to turn on.
        NSArray *rows = [s[@"rows"] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *r, id _) {
            if ([SovHomeCatalog waitsFor:r]) return NO;
            if ([r[@"filled"] boolValue]) return [[NSUserDefaults.standardUserDefaults stringForKey:r[@"key"]] length] > 0;
            return !r[@"oldLists"] || lists;
        }]];
        if (!rows.count) continue;
        NSMutableDictionary *section = [s mutableCopy];
        section[@"rows"] = rows;
        [out addObject:section];
    }
    return out;
}
@end

#pragma mark - What will change

@implementation SovHomeChangesScreen {
    NSString *_name, *_intro;
    NSArray<SovHomeChange *> *_changes;
    NSArray<NSDictionary *> *_left;
}
- (instancetype)initWithName:(NSString *)name intro:(NSString *)intro changes:(NSArray<SovHomeChange *> *)changes leftAlone:(NSArray<NSDictionary *> *)left {
    self = [super init];
    _name = [name copy]; _intro = [intro copy]; _changes = changes; _left = left;
    self.title = name;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    __weak typeof(self) me = self;
    NSMutableArray *on = [NSMutableArray array], *off = [NSMutableArray array], *other = [NSMutableArray array];
    NSInteger count = 0;
    NSMutableArray<SovHomeChange *> *small = [NSMutableArray array];   // times, lists and positions that no switch shows
    for (SovHomeChange *c in _changes) {
        if (!c.title) { [small addObject:c]; continue; }
        count += !c.skipped;
        [(c.turnsOn ? on : c.turnsOff ? off : other) addObject:@{@"title": c.title, @"detail": c.detail ?: @"", @"tick": @(!c.skipped),
            @"action": ^(UIViewController *_) { c.skipped = !c.skipped; [me rebuild]; }}];
    }
    if (small.count) {
        BOOL skipped = small.firstObject.skipped;
        count += skipped ? 0 : small.count;
        [other addObject:@{@"title": small.count == 1 ? @"1 smaller setting" : [NSString stringWithFormat:@"%lu smaller settings", (unsigned long)small.count],
            @"detail": @"These are times, lists and positions from other Sovereign screens.", @"tick": @(!skipped),
            @"action": ^(UIViewController *_) { for (SovHomeChange *c in small) c.skipped = !skipped; [me rebuild]; }}];
    }
    NSMutableArray *all = [NSMutableArray array];
    [all addObject:@{@"rows": @[@{@"title": _changes.count ? @"Nothing has changed yet" : @"Nothing to change",
        @"detail": _changes.count ? [_intro stringByAppendingString:@" Tap anything you want to keep as is."] : @"Everything is already set this way.",
        @"glyph": _changes.count ? @"list.bullet.rectangle" : @"checkmark.circle"}]}];
    void (^add)(NSString *, NSArray *) = ^(NSString *title, NSArray *rows) {
        if (rows.count) [all addObject:@{@"title": [NSString stringWithFormat:@"%@ (%lu)", title, (unsigned long)rows.count], @"rows": rows}];
    };
    add(@"Turns on", on);
    add(@"Turns off", off);
    add(@"Changes", other);
    if (_left.count) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *l in _left) [rows addObject:@{@"title": l[@"title"], @"detail": l[@"why"]}];
        add(@"Staying the same", rows);
    }
    if (_changes.count) {
        [self setBottomButton:count == 0 ? @"Nothing selected" : count == 1 ? @"Make 1 change" : [NSString stringWithFormat:@"Make %ld changes", (long)count]
                       action:count == 0 ? nil : ^{ [me go]; }];
    }
    return all;
}
- (void)go {
    [SovHomeCatalog apply:_changes named:_name];
    UINotificationFeedbackGenerator *g = [UINotificationFeedbackGenerator new];
    [g notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self.navigationController popViewControllerAnimated:YES];
}
@end

static NSDictionary *undoSection(SovHomeList *screen) {
    NSString *name = [SovHomeCatalog undoName];
    if (!name) return nil;
    __weak SovHomeList *me = screen;
    return @{@"rows": @[@{@"title": [NSString stringWithFormat:@"Undo \"%@\"", name], @"detail": @"Puts every setting back to how it was.", @"glyph": @"arrow.uturn.backward",
        @"tint": UIColor.systemBlueColor, @"action": ^(UIViewController *_) { [SovHomeCatalog undo]; [me rebuild]; }}]};
}

#pragma mark - Presets

@implementation SovHomePresetsScreen
- (instancetype)init {
    self = [super init];
    self.title = @"Presets";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    NSMutableArray *rows = [NSMutableArray array];
    NSArray *colors = @[UIColor.systemRedColor, UIColor.systemGreenColor, UIColor.systemIndigoColor];
    for (NSDictionary *p in [SovHomeCatalog presets]) {
        NSArray *changes = [SovHomeCatalog changesTo:p[@"values"]];
        [rows addObject:@{@"title": p[@"title"], @"detail": p[@"detail"], @"symbol": p[@"symbol"], @"color": colors[rows.count % colors.count],
            @"value": changes.count ? @(changes.count).stringValue : @"Set", @"push": ^UIViewController *{
                return [[SovHomeChangesScreen alloc] initWithName:p[@"title"] intro:p[@"detail"] changes:[SovHomeCatalog changesTo:p[@"values"]]
                                                        leftAlone:p[@"all"] ? [SovHomeCatalog leftAlone] : nil];
            }}];
    }
    NSDictionary *undo = undoSection(self);
    return [@[@{@"rows": rows, @"footer": @"The number shows how many settings would change. You\u2019ll see all the changes before you decide."}]
        arrayByAddingObjectsFromArray:undo ? @[undo] : @[]];
}
@end

#pragma mark - Backup

@implementation SovHomeBackupScreen
- (instancetype)init {
    self = [super init];
    self.title = @"Backup";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    __weak typeof(self) me = self;
    NSMutableArray *all = [@[
        @{@"rows": @[
            @{@"title": @"Save a backup", @"detail": @"Saves your settings and rules in one file. You can keep the file anywhere.", @"glyph": @"square.and.arrow.up", @"action": ^(UIViewController *_) { [me save]; }},
            @{@"title": @"Restore a backup", @"detail": @"You\u2019ll see what would change before you decide.", @"glyph": @"square.and.arrow.down", @"action": ^(UIViewController *_) { [me open]; }},
        ], @"footer": @"Your watch history isn\u2019t included. You can export it from History."},
        @{@"rows": @[@{@"title": @"Start over", @"detail": @"Resets every Sovereign setting. You keep your rules and history.", @"glyph": @"arrow.counterclockwise", @"push": ^UIViewController *{
            return [[SovHomeChangesScreen alloc] initWithName:@"Start over" intro:@"This resets every Sovereign setting. You keep your rules and history."
                                                      changes:[SovHomeCatalog changesTo:[SovHomeCatalog defaultValues]] leftAlone:nil];
        }}]},
    ] mutableCopy];
    NSDictionary *undo = undoSection(self);
    if (undo) [all insertObject:undo atIndex:0];
    return all;
}
- (void)save {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyy-MM-dd";
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"Sovereign settings %@.plist", [f stringFromDate:[NSDate date]]]]];
    if (![[SovHomeCatalog backup] writeToURL:url atomically:YES]) {
        [self say:@"Couldn\u2019t save the backup" message:@"Your phone might be out of space."];
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), 140, 1, 1);
    share.completionWithItemsHandler = ^(UIActivityType t, BOOL done, NSArray *items, NSError *e) { [[NSFileManager defaultManager] removeItemAtURL:url error:nil]; };
    [self presentViewController:share animated:YES completion:nil];
}
- (void)open {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)p didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    NSNumber *size = nil;
    [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    NSString *problem = @"This isn't a Sovereign backup.";
    NSDictionary *values = size.longLongValue < 5000000 ? [SovHomeCatalog readBackup:[NSData dataWithContentsOfURL:url] error:&problem] : nil;
    if (!values) { [self say:problem message:@"Pick a file you made with Save a backup."]; return; }
    [self.navigationController pushViewController:[[SovHomeChangesScreen alloc] initWithName:@"Restore" intro:@"Here\u2019s what the backup would change."
        changes:[SovHomeCatalog changesTo:values] leftAlone:nil] animated:YES];
}
@end

#pragma mark - Conflicts

@implementation SovHomeConflictsScreen
- (instancetype)init {
    self = [super init];
    self.title = @"Choose which to keep";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    // Built once per visit, so a pair stays put while you try either side.
    if (self.sections.count) return self.sections;
    NSMutableArray *all = [NSMutableArray array];
    for (NSDictionary *c in [SovHomeCatalog conflicts]) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *k in @[c[@"a"], c[@"b"]]) if ([SovHomeCatalog rowForKey:k]) [rows addObject:[SovHomeCatalog rowForKey:k]];
        [all addObject:@{@"rows": rows}];
    }
    return all;
}
@end

#pragma mark - Health

@implementation SovHomeHealthScreen { SovHomeHealth *_health; NSMutableSet *_open; BOOL _all; }
- (instancetype)initWithHealth:(SovHomeHealth *)health {
    self = [super init];
    _health = health;
    _open = [NSMutableSet set];
    self.title = @"Health";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    __weak typeof(self) me = self;
    NSMutableSet *open = _open;
    NSArray *broken = _health.broken;
    BOOL same = !_health.version.length || [_health.version isEqual:SovBuiltFor];
    NSMutableArray *all = [NSMutableArray array];
    [all addObject:@{@"rows": @[@{@"title": [_health verdict], @"glyph": broken.count ? @"exclamationmark.triangle.fill" : @"checkmark.seal.fill",
        @"color": broken.count ? UIColor.systemOrangeColor : UIColor.systemGreenColor,
        @"detail": same ? [NSString stringWithFormat:@"Checked just now in TikTok %@.", SovBuiltFor]
                        : [NSString stringWithFormat:@"This is TikTok %@. Sovereign was made for %@.", _health.version, SovBuiltFor]}]}];

    NSMutableArray *gone = [NSMutableArray array], *part = [NSMutableArray array], *good = [NSMutableArray array];
    for (SovHealthItem *i in _health.items) {
        if (i.state == SovHealthGood) { [good addObject:@{@"title": i.title}]; continue; }
        BOOL shown = [open containsObject:i.title];
        NSString *plain = i.state == SovHealthGone ? @"This version of TikTok doesn\u2019t have what this feature needs."
            : [NSString stringWithFormat:@"%ld of its %ld parts %@ missing.", (long)(i.total - i.found), (long)i.total, i.total - i.found == 1 ? @"is" : @"are"];
        if (!i.used) plain = [plain stringByAppendingString:@" You have it off."];
        [(i.state == SovHealthGone ? gone : part) addObject:@{@"title": i.title,
            @"detail": shown ? [NSString stringWithFormat:@"%@\n\n%@", plain, [i.missing componentsJoinedByString:@"\n"]] : plain,
            @"dot": i.state == SovHealthGone ? UIColor.systemRedColor : UIColor.systemOrangeColor,
            @"action": ^(UIViewController *_) { if (shown) [open removeObject:i.title]; else [open addObject:i.title]; [me rebuild]; }}];
    }
    if (gone.count) [all addObject:@{@"title": @"Can't work here", @"rows": gone, @"footer": @"You can leave these on. Tap a feature to see what\u2019s missing."}];
    if (part.count) [all addObject:@{@"title": @"May only partly work", @"rows": part}];
    if (_health.unread.count) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *u in _health.unread) [rows addObject:@{@"title": u}];
        [all addObject:@{@"title": @"Not found", @"rows": rows, @"footer": @"Video details Sovereign looked for and didn\u2019t find since TikTok opened. Filters that need one of these won\u2019t work."}];
    }
    NSMutableArray *works = [@[@{@"title": [NSString stringWithFormat:@"%lu features have everything they need", (unsigned long)good.count], @"value": _all ? @"Hide" : @"Show",
        @"action": ^(UIViewController *_) { [me showAll]; }}] mutableCopy];
    if (_all) [works addObjectsFromArray:good];
    if (good.count) [all addObject:@{@"title": @"Fine", @"rows": works}];
    [all addObject:@{@"rows": @[@{@"title": @"Copy the full report", @"tint": UIColor.systemBlueColor, @"glyph": @"doc.on.doc", @"action": ^(UIViewController *_) { [me copyReport]; }}],
        @"footer": @"This checks if TikTok still has everything Sovereign needs. It can\u2019t tell if TikTok still uses those parts the same way."}];
    return all;
}
- (void)showAll { _all = !_all; [self rebuild]; }
- (void)copyReport {
    UIPasteboard.generalPasteboard.string = [_health report];
    [self say:@"Copied" message:@"You can paste the report anywhere."];
}
@end

#pragma mark - Today

UITableViewCell *sovTodayCard(SovHomeToday *today) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSInteger total = today.total, watched = today.videosWatched;
    NSArray *kinds = today.kinds;

    UILabel *number = label(UIFontTextStyleLargeTitle, UIColor.labelColor);
    UIFont *heavy = [UIFont systemFontOfSize:44 weight:UIFontWeightBold];
    UIFontDescriptor *round = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    number.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:round ? [UIFont fontWithDescriptor:round size:44] : heavy];
    number.text = [NSNumberFormatter localizedStringFromNumber:@(total) numberStyle:NSNumberFormatterDecimalStyle];
    [number setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [number setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *what = label(UIFontTextStyleHeadline, UIColor.labelColor);
    what.text = total == 1 ? @"video blocked today" : @"videos blocked today";
    UILabel *sub = label(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
    sub.text = watched == 1 ? @"You watched 1." : [NSString stringWithFormat:@"You watched %@.", [NSNumberFormatter localizedStringFromNumber:@(watched) numberStyle:NSNumberFormatterDecimalStyle]];
    UIStackView *head = stack(UILayoutConstraintAxisHorizontal, 12, @[number, stack(UILayoutConstraintAxisVertical, 1, @[what, sub])]);
    head.alignment = UIStackViewAlignmentCenter;
    NSMutableArray *views = [@[head] mutableCopy];

    if (total) {
        UIStackView *bar = stack(UILayoutConstraintAxisHorizontal, 2, @[]);
        bar.layer.cornerRadius = 5;
        bar.clipsToBounds = YES;
        [bar.heightAnchor constraintEqualToConstant:10].active = YES;
        UIView *first = nil;
        NSMutableAttributedString *legend = [NSMutableAttributedString new];
        for (NSDictionary *k in kinds) {
            UIView *v = [UIView new];
            v.backgroundColor = sovKindColor([k[@"kind"] integerValue]);
            [bar addArrangedSubview:v];
            if (first) {
                NSLayoutConstraint *w = [v.widthAnchor constraintEqualToAnchor:first.widthAnchor multiplier:[k[@"count"] doubleValue] / [kinds[0][@"count"] doubleValue]];
                w.priority = UILayoutPriorityDefaultHigh;
                w.active = YES;
            }
            [v.widthAnchor constraintGreaterThanOrEqualToConstant:4].active = YES;
            first = first ?: v;
            // Non-breaking inside an entry, breaking between them.
            NSString *text = [[NSString stringWithFormat:@"\u25CF %@ %@", k[@"count"], k[@"title"]] stringByReplacingOccurrencesOfString:@" " withString:@"\u00A0"];
            NSMutableAttributedString *one = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSForegroundColorAttributeName: UIColor.secondaryLabelColor}];
            [one addAttribute:NSForegroundColorAttributeName value:sovKindColor([k[@"kind"] integerValue]) range:NSMakeRange(0, 1)];
            if (legend.length) [legend appendAttributedString:[[NSAttributedString alloc] initWithString:@"    "]];
            [legend appendAttributedString:one];
        }
        UILabel *words = label(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
        [legend addAttribute:NSFontAttributeName value:words.font range:NSMakeRange(0, legend.length)];
        words.attributedText = legend;
        [views addObjectsFromArray:@[bar, words]];
    }
    UIStackView *all = stack(UILayoutConstraintAxisVertical, 12, views);
    fill(cell.contentView, all, 16, 18);
    cell.accessoryType = total ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle = total ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.isAccessibilityElement = YES;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSDictionary *k in kinds) [parts addObject:[NSString stringWithFormat:@"%@ %@", k[@"count"], k[@"title"]]];
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@ %@. %@ %@", number.text, what.text, [parts componentsJoinedByString:@", "], sub.text];
    cell.accessibilityTraits = total ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    return cell;
}

@implementation SovHomeTodayScreen { SovHomeToday *_today; }
- (instancetype)initWithToday:(SovHomeToday *)today {
    self = [super init];
    _today = today;
    self.title = @"Blocked today";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *i in _today.items) {
        NSString *when = [NSDateFormatter localizedStringFromDate:i[@"when"] dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        NSString *text = [[i[@"text"] componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        [rows addObject:@{@"title": i[@"who"], @"dot": sovKindColor([i[@"kind"] integerValue]), @"value": when,
            @"detail": [text length] ? [NSString stringWithFormat:@"%@\n\u201C%@\u201D", i[@"why"], text] : i[@"why"]}];
    }
    if (!rows.count) return @[@{@"rows": @[@{@"title": @"Nothing blocked yet", @"detail": @"You\u2019ll see blocked videos here, and why Sovereign blocked them.", @"glyph": @"tray"}]}];
    return @[@{@"rows": rows, @"title": @"Newest first",
        @"footer": @"Turn on Remember videos to keep this list and watch blocked videos. Without it, the list clears at midnight."}];
}
@end

#pragma mark - About

@implementation SovHomeAboutScreen { NSString *_said; }
- (instancetype)init {
    self = [super init];
    self.title = @"About";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
// What there is, or a way to look.
- (NSDictionary *)p_news {
    SovereignNews *n = SovereignNews.shared;
    if (n.newer) return @{@"title": [NSString stringWithFormat:@"Sovereign %@ is available", n.newer], @"detail": n.line ?: @"You can download it from GitHub.", @"glyph": @"arrow.down.circle.fill", @"color": UIColor.systemBlueColor,
        @"action": ^(UIViewController *_) { [n open]; }};
    __weak typeof(self) me = self;
    NSString *when = n.asked ? [NSDateFormatter localizedStringFromDate:n.asked dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle] : nil;
    return @{@"title": @"Look for a new version", @"detail": _said ?: (when ? [NSString stringWithFormat:@"You have the newest version. Sovereign last checked %@.", when] : @"Checks GitHub for a new version."), @"glyph": @"arrow.clockwise", @"color": UIColor.systemBlueColor, @"style": @"plain",
        @"action": ^(UIViewController *_) {
            [n look:^(BOOL answered) {
                typeof(self) us = me;
                if (!us) return;
                us->_said = answered ? nil : @"Couldn\u2019t reach GitHub. Are you online?";
                [us rebuild];
            }];
        }};
}
- (NSArray *)build {
    void (^(^web)(NSString *))(UIViewController *) = ^(NSString *link) {
        return ^(UIViewController *_) { [UIApplication.sharedApplication openURL:[NSURL URLWithString:link] options:@{} completionHandler:nil]; };
    };
    return @[
        @{@"rows": @[@{@"title": [@"Sovereign " stringByAppendingString:SovVersion], @"detail": [NSString stringWithFormat:@"Your feed, your data, your time. Made for TikTok %@.", SovBuiltFor], @"glyph": @"crown.fill"}],
          @"footer": @"Everything Sovereign learns stays on your phone."},
        @{@"title": @"New versions", @"rows": @[[self p_news], [SovHomeCatalog rowForKey:@"sov_news"] ?: @{}]},
        @{@"rows": @[@{@"title": @"Show the welcome", @"detail": @"Shows you the three welcome cards again.", @"glyph": @"hand.wave.fill", @"color": UIColor.systemYellowColor, @"was": @"onboarding intro tutorial first run", @"action": ^(UIViewController *from) { [SovereignWelcome showFrom:from]; }},
            @{@"title": @"Ask me the questions again", @"detail": @"Sovereign asks you about LIVEs, AI videos, photo posts and more as they come up. If you don\u2019t answer, your settings go back to how they are now.", @"glyph": @"questionmark.bubble.fill", @"color": UIColor.systemYellowColor,
              @"was": @"onboarding questions first time", @"action": ^(UIViewController *from) { [SovereignMeet again]; [from.navigationController dismissViewControllerAnimated:YES completion:nil]; }}]},
        @{@"title": @"Thanks", @"rows": @[
            @{@"title": @"BHTikTok++ by Raul Saeed", @"detail": @"Sovereign started from this project. All of the code has been rewritten since.", @"glyph": @"link", @"tint": UIColor.systemBlueColor,
              @"action": web(@"https://github.com/raulsaeed")},
        ]},
    ];
}
@end
