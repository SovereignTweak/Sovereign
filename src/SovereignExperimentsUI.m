// The screens of "Experiments on you": what changed, the ones worth knowing, and
// all of them by area. Rows are made as they come on screen, so 12,000 cost nothing.
#import "SovereignExperiments.h"
#import "SovereignCore.h"
#import "SovereignJournal.h"

@interface SovExperimentRows : NSArray
+ (instancetype)count:(NSUInteger)count make:(NSDictionary *(^)(NSUInteger i))make;
@end
@implementation SovExperimentRows { NSUInteger _count; NSDictionary *(^_make)(NSUInteger); }
+ (instancetype)count:(NSUInteger)count make:(NSDictionary *(^)(NSUInteger))make {
    SovExperimentRows *r = [self new];
    r->_count = count; r->_make = [make copy];
    return r;
}
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)i { return _make(i); }
@end

@interface SovExperimentsList : SovHomeList <UISearchResultsUpdating>
- (instancetype)initWithTitle:(NSString *)title items:(NSArray<SovExperiment *> *)items look:(SovExperimentLook *)look source:(SovereignExperiments *)source;
@end
@interface SovExperimentsChanged : SovHomeList
- (instancetype)initWithTitle:(NSString *)title changes:(SovExperimentChanges *)changes look:(SovExperimentLook *)look;
@end
@interface SovExperimentsDays : SovHomeList
- (instancetype)initWithLook:(SovExperimentLook *)look;
@end
@interface SovExperimentDetail : SovHomeList
- (instancetype)initWithExperiment:(SovExperiment *)e look:(SovExperimentLook *)look;
@end

static NSString *number(NSUInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static NSString *areaTitle(SovExperiment *e) { return [SovereignExperiments areas][e.area][@"title"]; }

// In a list of changes the ones we know go by what they do. Everywhere else by name,
// because "Tako entrance hide feed: Off" and "AI button on videos: Shown" are the same.
static NSString *plainTitle(SovExperiment *e) { return [SovereignExperiments knownNamed:e.name][@"title"] ?: e.title; }
static NSString *plainWords(SovExperiment *e, id value) {
    NSString *(^words)(id) = [SovereignExperiments knownNamed:e.name][@"words"];
    return (value && words ? words(value) : nil) ?: [SovereignExperiments wordsFor:value name:e.name];
}
static NSString *summary(SovExperimentChanges *c) {
    NSMutableArray *parts = [NSMutableArray array];
    if (c.changed.count) [parts addObject:[number(c.changed.count) stringByAppendingString:@" different"]];
    if (c.started.count) [parts addObject:[number(c.started.count) stringByAppendingString:@" new"]];
    if (c.stopped.count) [parts addObject:[number(c.stopped.count) stringByAppendingString:@" no longer sent"]];
    return [parts componentsJoinedByString:@", "];
}
static NSString *upper(NSString *s) { return s.length ? [[s substringToIndex:1].uppercaseString stringByAppendingString:[s substringFromIndex:1]] : s; }

static NSDictionary *listRow(SovExperiment *e, SovExperimentLook *look) {
    return @{@"title": e.title, @"value": e.words, @"push": ^UIViewController *{ return [[SovExperimentDetail alloc] initWithExperiment:e look:look]; }};
}
static NSDictionary *changeRow(SovExperiment *e, SovExperimentLook *look) {
    NSString *detail = areaTitle(e), *value;
    if (e.partCount) {
        detail = [NSString stringWithFormat:@"%@, %@ inside", detail, e.partCount == 1 ? @"1 difference" : [number(e.partCount) stringByAppendingString:@" differences"]];
        value = nil;
    } else {
        if (e.before) detail = [NSString stringWithFormat:@"%@, was %@", detail, plainWords(e, e.before)];
        value = e.value ? plainWords(e, e.value) : nil;
    }
    NSMutableDictionary *r = [@{@"title": plainTitle(e), @"detail": detail, @"push": ^UIViewController *{ return [[SovExperimentDetail alloc] initWithExperiment:e look:look]; }} mutableCopy];
    r[@"value"] = value;
    return r;
}
static NSArray *listRows(NSArray<SovExperiment *> *items, SovExperimentLook *look) {
    return [SovExperimentRows count:items.count make:^NSDictionary *(NSUInteger i) { return listRow(items[i], look); }];
}
static NSArray *changeRows(NSArray<SovExperiment *> *items, SovExperimentLook *look) {
    return [SovExperimentRows count:items.count make:^NSDictionary *(NSUInteger i) { return changeRow(items[i], look); }];
}
static NSArray *nothingFound(void) {
    return @[@{@"rows": @[@{@"title": @"Nothing found", @"detail": @"These names come from TikTok, and they\u2019re in English. Try searching for \u201Cfeed\u201D or \u201Cred dot\u201D.", @"glyph": @"magnifyingglass", @"color": UIColor.secondaryLabelColor}]}];
}
static UISearchController *searchFor(SovHomeList<UISearchResultsUpdating> *screen, NSString *placeholder) {
    UISearchController *s = [[UISearchController alloc] initWithSearchResultsController:nil];
    s.searchResultsUpdater = screen;
    s.obscuresBackgroundDuringPresentation = NO;
    s.searchBar.placeholder = placeholder;
    s.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    s.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    screen.navigationItem.searchController = s;
    screen.navigationItem.hidesSearchBarWhenScrolling = NO;
    screen.definesPresentationContext = YES;
    return s;
}

// The few that go on the front page: one we can explain, then a plain old and new
// value, then a group of settings; camera and inner workings after what you can see.
static NSArray<SovExperiment *> *telling(NSArray<SovExperiment *> *changed) {
    NSInteger (^rank)(SovExperiment *) = ^NSInteger(SovExperiment *e) {
        return [SovereignExperiments knownNamed:e.name] ? 0 : 1 + (e.partCount > 0) + (e.area + 3 >= [SovereignExperiments areas].count ? 2 : 0);
    };
    NSMutableArray<NSMutableArray *> *ranks = [NSMutableArray array];
    for (int i = 0; i < 5; i++) [ranks addObject:[NSMutableArray array]];
    for (SovExperiment *e in changed) [ranks[rank(e)] addObject:e];
    NSArray *all = [ranks valueForKeyPath:@"@unionOfArrays.self"];
    return [all subarrayWithRange:NSMakeRange(0, MIN(3, all.count))];
}

#pragma mark - The headline

static UILabel *cardLabel(UIFontTextStyle style, UIColor *color, NSString *text) {
    UILabel *l = [UILabel new];
    l.font = [UIFont preferredFontForTextStyle:style];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    l.text = text;
    return l;
}
// "14 values changed since Tuesday", as large as it deserves.
static UITableViewCell *changeCard(SovExperimentChanges *c, NSString *since, BOOL big) {
    BOOL some = c.changed.count > 0, new = !some && c.started.count;
    NSUInteger n = some ? c.changed.count : new ? c.started.count : c.stopped.count;
    NSString *what = [NSString stringWithFormat:some ? (n == 1 ? @"value changed %@" : @"values changed %@") : new ? (n == 1 ? @"new value %@" : @"new values %@") : (n == 1 ? @"value no longer sent %@" : @"values no longer sent %@"), since];
    NSMutableArray *more = [NSMutableArray array];
    if (some && c.started.count) [more addObject:[number(c.started.count) stringByAppendingString:c.started.count == 1 ? @" is new" : @" are new"]];
    if ((some || new) && c.stopped.count) [more addObject:[number(c.stopped.count) stringByAppendingString:c.stopped.count == 1 ? @" is no longer sent" : @" are no longer sent"]];
    NSString *sub = more.count ? [[more componentsJoinedByString:@", "] stringByAppendingString:@"."] : @"";
    if (c.version) sub = [NSString stringWithFormat:@"%@%@TikTok was updated to %@, which changes many settings at once.", sub, sub.length ? @" " : @"", c.version];

    UILabel *figure = cardLabel(UIFontTextStyleLargeTitle, UIColor.labelColor, number(n));
    UIFont *heavy = [UIFont systemFontOfSize:44 weight:UIFontWeightBold];
    UIFontDescriptor *round = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    figure.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:round ? [UIFont fontWithDescriptor:round size:44] : heavy];
    figure.numberOfLines = 1;
    [figure setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [figure setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *head = cardLabel(UIFontTextStyleHeadline, UIColor.labelColor, what), *rest = cardLabel(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, sub);
    rest.hidden = !sub.length;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[head, rest]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[figure, words]];
    line.axis = big ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    line.alignment = big ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    line.spacing = big ? 2 : 14;
    line.translatesAutoresizingMaskIntoConstraints = NO;

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    [cell.contentView addSubview:line];
    UILayoutGuide *m = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [line.topAnchor constraintEqualToAnchor:m.topAnchor constant:4], [line.bottomAnchor constraintEqualToAnchor:m.bottomAnchor constant:-4],
        [line.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [line.trailingAnchor constraintEqualToAnchor:m.trailingAnchor]]];
    cell.isAccessibilityElement = YES;
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@ %@. %@", number(n), what, sub];
    cell.accessibilityTraits = UIAccessibilityTraitButton;
    return cell;
}

#pragma mark - Front

@implementation SovExperimentsScreen {
    SovereignExperiments *_source;
    SovExperimentLook *_look;
    NSArray<SovExperiment *> *_found;     // nil while nothing is searched for
    NSUInteger _asked;
}
- (instancetype)initWithSource:(SovereignExperiments *)source {
    self = [super init];
    _source = source;
    self.title = @"Experiments on you";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (void)viewDidLoad {
    searchFor(self, @"Search every value");
    [super viewDidLoad];
    __weak typeof(self) me = self;
    [_source look:^(SovExperimentLook *look) { [me p_show:look]; }];
}
- (void)p_show:(SovExperimentLook *)look {
    _look = look;
    self.navigationItem.searchController.searchBar.placeholder = look.all.count ? [NSString stringWithFormat:@"Search %@ values", number(look.all.count)] : @"Search every value";
    [self updateSearchResultsForSearchController:self.navigationItem.searchController];
    [self rebuild];
}
- (void)traitCollectionDidChange:(UITraitCollection *)before {
    [super traitCollectionDidChange:before];
    if (![before.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) [self rebuild];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    NSString *text = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSUInteger ask = ++_asked;
    if (!text.length || !_look) {
        if (_found) { _found = nil; [self rebuild]; }
        return;
    }
    __weak typeof(self) me = self;
    [_source find:text in:_look.all then:^(NSArray<SovExperiment *> *found) { [me p_found:found asked:ask]; }];
}
- (void)p_found:(NSArray *)found asked:(NSUInteger)ask {
    if (ask != _asked) return;
    _found = found;
    [self rebuild];
}

- (NSArray *)build {
    SovExperimentLook *look = _look;
    if (_found) return _found.count ? @[@{@"title": [number(_found.count) stringByAppendingString:@" found"], @"rows": listRows(_found, look)}] : nothingFound();
    if (!look) return @[@{@"rows": @[@{@"title": @"Reading TikTok's values", @"glyph": @"hourglass", @"color": UIColor.secondaryLabelColor}]}];
    if (!look.all.count) return @[@{@"rows": @[@{@"title": @"Nothing to read", @"detail": @"TikTok hasn\u2019t heard back from its server yet, or this version keeps its tests somewhere else.", @"glyph": @"questionmark.circle", @"color": UIColor.secondaryLabelColor}]}];

    NSMutableArray *all = [NSMutableArray array];
    [all addObject:[self p_changes]];

    NSMutableArray *known = [NSMutableArray array], *unsent = [NSMutableArray array];
    for (NSDictionary *k in [SovereignExperiments known]) {
        SovExperiment *e = [look named:k[@"name"]];
        NSString *what = [SovereignExperiments whatOf:k[@"name"] value:e.value];
        if (e) [known addObject:@{@"title": k[@"title"], @"detail": what, @"value": plainWords(e, e.value), @"push": ^UIViewController *{ return [[SovExperimentDetail alloc] initWithExperiment:e look:look]; }}];
        else [unsent addObject:@{@"title": k[@"title"], @"detail": what, @"value": @"Not sent"}];
    }
    [known addObjectsFromArray:unsent];
    [all addObject:@{@"title": @"Worth knowing", @"rows": known,
        @"footer": unsent.count ? @"\u201CNot sent\u201D means TikTok uses its normal setting." : @"Sovereign knows what these do from TikTok\u2019s code. For all the others, it only knows the name."}];

    NSMutableArray *areas = [NSMutableArray array];
    [[SovereignExperiments areas] enumerateObjectsUsingBlock:^(NSDictionary *a, NSUInteger i, BOOL *stop) {
        NSArray *items = [look inArea:i];
        if (items.count) [areas addObject:@{@"title": a[@"title"], @"symbol": a[@"symbol"], @"color": a[@"color"], @"value": number(items.count),
            @"push": ^UIViewController *{ return [[SovExperimentsList alloc] initWithTitle:a[@"title"] items:items look:look source:self->_source]; }}];
    }];
    [all addObject:@{@"title": @"Everything, by area", @"rows": areas,
        @"footer": @"Sovereign guesses the categories from TikTok\u2019s names. It only reads these settings and never changes them. Accounts and keys are hidden."}];
    return all;
}

- (NSDictionary *)p_changes {
    SovExperimentLook *look = _look;
    SovExperimentChanges *c = look.changes;
    NSMutableArray *rows = [NSMutableArray array];
    NSString *since = look.since ? [SovereignExperiments since:look.since now:_source.clock()] : nil;
    if (!since) {
        [rows addObject:@{@"title": [number(look.all.count) stringByAppendingString:@" values remembered"], @"detail": @"From now on, you\u2019ll see every change TikTok makes here. Check back tomorrow.", @"glyph": @"eye.fill", @"color": UIColor.systemBlueColor}];
    } else if (!c.count) {
        [rows addObject:@{@"title": [@"Nothing changed " stringByAppendingString:since], @"detail": [NSString stringWithFormat:@"TikTok\u2019s server sent %@ settings, and they\u2019re all the same as before.", number(look.all.count)], @"glyph": @"checkmark.circle.fill", @"color": UIColor.systemGreenColor}];
    } else {
        UIViewController *(^list)(void) = ^UIViewController *{ return [[SovExperimentsChanged alloc] initWithTitle:upper(since) changes:c look:look]; };
        [rows addObject:@{@"cell": changeCard(c, since, UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)), @"push": list}];
        for (SovExperiment *e in telling(c.changed)) [rows addObject:changeRow(e, look)];
    }
    if (look.days.count) [rows addObject:@{@"title": @"Day by day", @"detail": @"Shows every change since Sovereign started checking.", @"push": ^UIViewController *{ return [[SovExperimentsDays alloc] initWithLook:look]; }}];
    return @{@"rows": rows, @"footer": @"TikTok tests things on some people and not on others. A change usually starts the next time you open TikTok."};
}
@end

#pragma mark - One area

@implementation SovExperimentsList {
    NSArray<SovExperiment *> *_items, *_found;
    SovExperimentLook *_look;
    SovereignExperiments *_source;
    NSUInteger _asked;
}
- (instancetype)initWithTitle:(NSString *)title items:(NSArray<SovExperiment *> *)items look:(SovExperimentLook *)look source:(SovereignExperiments *)source {
    self = [super init];
    _items = items; _look = look; _source = source;
    self.title = title;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (void)viewDidLoad {
    searchFor(self, [NSString stringWithFormat:@"Search %@ values", number(_items.count)]);
    [super viewDidLoad];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    NSString *text = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSUInteger ask = ++_asked;
    if (!text.length) {
        if (_found) { _found = nil; [self rebuild]; }
        return;
    }
    __weak typeof(self) me = self;
    [_source find:text in:_items then:^(NSArray<SovExperiment *> *found) { [me p_found:found asked:ask]; }];
}
- (void)p_found:(NSArray *)found asked:(NSUInteger)ask {
    if (ask != _asked) return;
    _found = found;
    [self rebuild];
}
- (NSArray *)build {
    if (_found) return _found.count ? @[@{@"title": [number(_found.count) stringByAppendingString:@" found"], @"rows": listRows(_found, _look)}] : nothingFound();
    return @[@{@"rows": listRows(_items, _look)}];
}
@end

#pragma mark - What changed

@implementation SovExperimentsChanged { SovExperimentChanges *_changes; SovExperimentLook *_look; }
- (instancetype)initWithTitle:(NSString *)title changes:(SovExperimentChanges *)changes look:(SovExperimentLook *)look {
    self = [super init];
    _changes = changes; _look = look;
    self.title = title;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    NSMutableArray *all = [NSMutableArray array];
    if (_changes.version) [all addObject:@{@"rows": @[@{@"title": [@"TikTok was updated to " stringByAppendingString:_changes.version], @"detail": @"A new version of TikTok uses different settings, so a lot of these changes come from the update.", @"glyph": @"arrow.down.app.fill", @"color": UIColor.systemBlueColor}]}];
    void (^add)(NSString *, NSArray *, NSString *) = ^(NSString *title, NSArray *items, NSString *footer) {
        if (items.count) [all addObject:@{@"title": [NSString stringWithFormat:@"%@ (%@)", title, number(items.count)], @"rows": changeRows(items, self->_look), @"footer": footer}];
    };
    add(@"Different", _changes.changed, @"");
    add(@"New", _changes.started, @"TikTok\u2019s server didn\u2019t send these settings before.");
    add(@"No longer sent", _changes.stopped, @"TikTok uses its normal settings for these now.");
    add(@"Different nearly every time", _changes.restless, @"These change so often that they don\u2019t mean much, so Sovereign doesn\u2019t count them.");
    return all;
}
@end

@implementation SovExperimentsDays { SovExperimentLook *_look; }
- (instancetype)initWithLook:(SovExperimentLook *)look {
    self = [super init];
    _look = look;
    self.title = @"Day by day";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
- (NSArray *)build {
    NSDateFormatter *f = [NSDateFormatter new];
    [f setLocalizedDateFormatFromTemplate:@"EEEEMMMMd"];
    NSMutableArray *rows = [NSMutableArray array];
    for (SovExperimentChanges *c in _look.days) {
        NSString *day = [f stringFromDate:c.when], *detail = summary(c);
        if (c.version) detail = [NSString stringWithFormat:@"%@TikTok was updated to %@.", detail.length ? [detail stringByAppendingString:@". "] : @"", c.version];
        [rows addObject:@{@"title": day, @"detail": detail, @"value": [NSDateFormatter localizedStringFromDate:c.when dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle],
            @"push": ^UIViewController *{ return [[SovExperimentsChanged alloc] initWithTitle:day changes:c look:self->_look]; }}];
    }
    return @[@{@"rows": rows, @"footer": @"Each time Sovereign found a change. The oldest changes disappear when the list gets long."}];
}
@end

#pragma mark - One value

@implementation SovExperimentDetail { SovExperiment *_e; SovExperimentLook *_look; NSArray *_inside; }
- (instancetype)initWithExperiment:(SovExperiment *)e look:(SovExperimentLook *)look {
    self = [super init];
    _e = e; _look = look;
    self.title = areaTitle(e);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    return self;
}
// "3 \u203A cards \u203A id": the last part is the title, the rest says where.
static NSDictionary *insideRow(NSArray<NSString *> *line, NSString *detail, NSString *value) {
    NSMutableArray *path = [[line[0] componentsSeparatedByString:@" \u203A "] mutableCopy];
    NSString *last = path.lastObject;
    [path removeLastObject];
    // A number is a place in a list: it needs the list's name.
    if (path.count && last.integerValue && [last isEqual:@(last.integerValue).stringValue]) { last = [NSString stringWithFormat:@"%@ %@", path.lastObject, last]; [path removeLastObject]; }
    NSMutableArray *lines = [NSMutableArray array];
    if (path.count) [lines addObject:[@"In " stringByAppendingString:[path componentsJoinedByString:@" \u203A "]]];
    if (detail) [lines addObject:detail];
    // The value may be a list itself: then there is no name to give.
    if (!last.length) return @{@"title": detail ?: value ?: @""};
    NSMutableDictionary *r = [@{@"title": last, @"detail": [lines componentsJoinedByString:@"\n"]} mutableCopy];
    r[@"value"] = value;
    return r;
}
- (NSArray *)build {
    // An entry of an older day shows what was found then; the value is always today's.
    SovExperiment *now = [_look named:_e.name];
    id value = now.value;
    BOOL box = [value isKindOfClass:[NSDictionary class]] || [value isKindOfClass:[NSArray class]];
    NSMutableArray *all = [NSMutableArray array];
    NSString *what = [SovereignExperiments whatOf:_e.name value:value];
    NSMutableArray *head = [@[@{@"title": plainTitle(_e), @"detail": what ?: _e.name}] mutableCopy];
    if (what) [head addObject:@{@"title": @"TikTok's name for it", @"detail": _e.name}];
    [all addObject:@{@"rows": head}];

    if (box && [value count]) {
        NSArray *inside = _inside ?: (_inside = [SovereignExperiments inside:value]);
        [all addObject:@{@"title": [NSString stringWithFormat:@"Set to (%@)", number(inside.count)], @"rows": [SovExperimentRows count:inside.count make:^NSDictionary *(NSUInteger i) {
            NSString *words = inside[i][1];
            return words.length > 24 ? insideRow(inside[i], words, nil) : insideRow(inside[i], nil, words);
        }]}];
    } else {
        [all addObject:@{@"title": @"Set to", @"rows": @[@{@"title": now ? plainWords(now, value) : @"Not sent"}], @"footer": now ? @"" : @"TikTok uses its normal setting."}];
    }

    NSDateFormatter *f = [NSDateFormatter new];
    [f setLocalizedDateFormatFromTemplate:@"EEEEMMMMd"];
    for (SovExperimentChanges *day in _look.days) {
        for (NSArray *list in @[day.changed, day.started, day.stopped, day.restless]) for (SovExperiment *c in list) {
            if (![c.name isEqual:_e.name]) continue;
            NSMutableArray *rows = [NSMutableArray array];
            if (!c.before) [rows addObject:@{@"title": [@"New: " stringByAppendingString:plainWords(c, c.value)]}];
            else if (!c.value) [rows addObject:@{@"title": @"No longer sent", @"detail": [@"Was " stringByAppendingString:plainWords(c, c.before)]}];
            else if (!c.partCount) [rows addObject:@{@"title": [@"Became " stringByAppendingString:plainWords(c, c.value)], @"detail": [@"Was " stringByAppendingString:plainWords(c, c.before)]}];
            for (NSArray *p in c.parts) {
                NSString *was = p[1], *is = p[2];
                [rows addObject:insideRow(p, !was.length ? [@"New: " stringByAppendingString:is] : !is.length ? [NSString stringWithFormat:@"Gone. Was %@", was] : [NSString stringWithFormat:@"Was %@, became %@", was, is], nil)];
            }
            if (c.partCount > c.parts.count) [rows addObject:@{@"title": [NSString stringWithFormat:@"And %@ more", number(c.partCount - c.parts.count)]}];
            [all addObject:@{@"title": [f stringFromDate:day.when], @"rows": rows}];
        }
    }

    __weak typeof(self) me = self;
    [all addObject:@{@"rows": @[@{@"title": @"Copy name and value", @"style": @"plain", @"action": ^(UIViewController *_) { [me p_copy:value]; }}]}];
    return all;
}
- (void)p_copy:(id)value {
    NSString *text = [SovereignExperiments wordsFor:value name:nil];
    if ([value isKindOfClass:[NSDictionary class]] || [value isKindOfClass:[NSArray class]]) {
        NSData *json = [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes error:nil];
        text = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    }
    UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@ = %@", _e.name, text];
    sovJournalToast(@"Copied", self.view, nil);
}
@end
