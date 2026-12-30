#import "SovereignLog.h"
#import "SovereignCore.h"
#import "SovereignManager.h"

#pragma mark - Pieces

static UILabel *sovText(UIFontTextStyle style, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = [UIFont preferredFontForTextStyle:style];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    l.lineBreakMode = NSLineBreakByWordWrapping;      // a long name of TikTok's goes on the next line, not to an ellipsis
    return l;
}
static UIFont *sovMono(UIFontTextStyle style) {     // TikTok's own names, as they are in its code
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    return [UIFont fontWithDescriptor:[d fontDescriptorWithDesign:UIFontDescriptorSystemDesignMonospaced] ?: d size:0];
}
static UIStackView *sovPile(UILayoutConstraintAxis axis, CGFloat gap, NSArray<UIView *> *views) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = gap;
    return s;
}
static NSString *sovClock(NSTimeInterval when) {
    static NSDateFormatter *f;
    if (!f) { f = [NSDateFormatter new]; [f setLocalizedDateFormatFromTemplate:@"jmmss"]; }
    return [f stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:when]];
}
static NSString *sovEntries(NSInteger n) { return n == 1 ? @"1 entry" : [SovLogCount(n) stringByAppendingString:@" entries"]; }
static NSString *sovRequests(NSInteger n) { return n == 1 ? @"1 request" : [SovLogCount(n) stringByAppendingString:@" requests"]; }
static BOOL sovBig(UITraitCollection *t) { return UIContentSizeCategoryIsAccessibilityCategory(t.preferredContentSizeCategory); }

static UIImageView *sovIcon(NSString *symbol, UIColor *color) {
    UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody]]];
    v.tintColor = color;
    v.contentMode = UIViewContentModeCenter;
    v.adjustsImageSizeForAccessibilityContentSizeCategory = YES;
    [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return v;
}

// A line of any of these screens: symbol, title, detail, a mark below, a value on the right.
@interface SovLogCell : UITableViewCell
@property (nonatomic, readonly) UILabel *title, *detail, *mark, *value;
@property (nonatomic, readonly) UIImageView *icon;
@property (nonatomic, readonly) UIView *bar;
@property (nonatomic) double share;                 // below 0: no bar
@property (nonatomic, copy) NSString *spoken;       // for VoiceOver, if the words on screen are not enough
- (void)clean;
@end
@implementation SovLogCell {
    UIStackView *_words, *_line;
    UIView *_track;
    NSLayoutConstraint *_width;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    _icon = sovIcon(@"circle", UIColor.secondaryLabelColor);
    [_icon.widthAnchor constraintGreaterThanOrEqualToConstant:26].active = YES;
    _title = sovText(UIFontTextStyleBody, UIColor.labelColor);
    _detail = sovText(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
    _mark = sovText(UIFontTextStyleFootnote, UIColor.labelColor);
    _value = sovText(UIFontTextStyleBody, UIColor.secondaryLabelColor);
    [_value setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_value setContentCompressionResistancePriority:UILayoutPriorityRequired - 1 forAxis:UILayoutConstraintAxisHorizontal];
    _track = [UIView new];
    _bar = [UIView new];
    _bar.backgroundColor = UIColor.systemBlueColor;
    _bar.layer.cornerRadius = 2;
    _bar.translatesAutoresizingMaskIntoConstraints = NO;
    [_track addSubview:_bar];
    [NSLayoutConstraint activateConstraints:@[
        [_track.heightAnchor constraintEqualToConstant:4], [_bar.heightAnchor constraintEqualToConstant:4],
        [_bar.leadingAnchor constraintEqualToAnchor:_track.leadingAnchor], [_bar.topAnchor constraintEqualToAnchor:_track.topAnchor],
    ]];
    _words = sovPile(UILayoutConstraintAxisVertical, 2, @[_title, _detail, _mark, _track]);
    [_words setCustomSpacing:4 afterView:_detail];
    [_words setCustomSpacing:6 afterView:_title];
    _line = sovPile(UILayoutConstraintAxisHorizontal, 12, @[_icon, _words, _value]);
    _line.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_line];
    UILayoutGuide *m = self.contentView.layoutMarginsGuide;
    NSLayoutConstraint *low = [_line.bottomAnchor constraintEqualToAnchor:m.bottomAnchor];
    low.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [_line.topAnchor constraintEqualToAnchor:m.topAnchor], low,
        [_line.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [_line.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:46],
    ]];
    [self clean];
    return self;
}
- (void)clean {
    for (UILabel *l in @[_title, _detail, _mark, _value]) { l.attributedText = nil; l.text = nil; }
    _title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _title.textColor = UIColor.labelColor;
    _detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _detail.textColor = UIColor.secondaryLabelColor;
    _value.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _value.textColor = UIColor.secondaryLabelColor;
    _mark.textColor = UIColor.labelColor;
    _icon.tintColor = UIColor.secondaryLabelColor;
    _icon.image = nil;
    _bar.backgroundColor = UIColor.systemBlueColor;
    self.accessoryType = UITableViewCellAccessoryNone;
    self.accessoryView = nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitStaticText;
    self.spoken = nil;
    self.share = -1;
}
- (void)prepareForReuse { [super prepareForReuse]; [self clean]; }
- (void)setShare:(double)share {
    _share = share;
    _track.hidden = share < 0;
    [_words setCustomSpacing:share < 0 ? 4 : 8 afterView:_detail];
    _width.active = NO;
    if (share < 0) return;
    _width = [_bar.widthAnchor constraintEqualToAnchor:_track.widthAnchor multiplier:MAX(0.01, MIN(1, share))];
    _width.active = YES;
}
- (void)symbol:(NSString *)name {
    _icon.image = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody]];
}
- (void)fit {
    BOOL big = sovBig(self.traitCollection);
    _line.axis = big ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _line.alignment = big ? UIStackViewAlignmentLeading : UIStackViewAlignmentFirstBaseline;
    _line.spacing = big ? 6 : 12;
    _icon.hidden = !_icon.image;
    for (UILabel *l in @[_detail, _mark, _value]) l.hidden = !l.text.length;
    NSMutableArray *all = [NSMutableArray array];
    for (UILabel *l in @[_title, _value, _detail, _mark]) if (l.text.length) [all addObject:[l.text stringByReplacingOccurrencesOfString:@"\uFFFC " withString:@""]];
    self.accessibilityLabel = self.spoken ?: [all componentsJoinedByString:@", "];
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self fit]; }
@end

static SovLogCell *sovCell(UITableView *t, NSIndexPath *p) { return p ? [t dequeueReusableCellWithIdentifier:@"line" forIndexPath:p] : [[SovLogCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; }
static void sovStart(UITableViewController *me, NSString *title) {
    me.title = title;
    me.view.tintColor = UIColor.systemBlueColor;      // TikTok tints its windows
    [me.tableView registerClass:[SovLogCell class] forCellReuseIdentifier:@"line"];
    me.tableView.rowHeight = UITableViewAutomaticDimension;
    me.tableView.estimatedRowHeight = 60;
    me.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
}

static NSAttributedString *sovMarked(NSString *symbol, UIColor *color, NSString *text) {
    NSTextAttachment *a = [NSTextAttachment new];
    a.image = [[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleCaption1]] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    NSMutableAttributedString *s = [[NSAttributedString attributedStringWithAttachment:a] mutableCopy];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:text]]];
    [s addAttribute:NSFontAttributeName value:[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote] range:NSMakeRange(0, s.length)];
    return s;
}
// What became of it, said once in the list and once in full.
static NSString *sovFate(SovLogFate f) { return f == SovLogHeld || f == SovLogOurs ? @"Blocked by Sovereign" : f == SovLogDropped ? @"Dropped by TikTok" : nil; }
static NSString *sovFateInFull(SovLogFate f) {
    if (f == SovLogHeld) return @"Sovereign blocked this entry before TikTok could save or send it. Other parts of TikTok on this phone could still read it.";
    if (f == SovLogOurs) return @"Sovereign blocked this entry because it named one of Sovereign\u2019s own screens. Those never get sent.";
    if (f == SovLogDropped) return @"TikTok wrote this entry, then dropped it by itself. Sovereign didn\u2019t do anything.";
    if (f == SovLogUnknown) return @"Sovereign couldn\u2019t see what happened to this entry.";
    return @"TikTok passed this entry to the part that saves and sends its log. TikTok may still drop some entries there.";
}

#pragma mark - The live list

@interface SovLogScreen ()
@property (nonatomic, strong) SovereignLog *log;
@property (nonatomic, strong) SovLogNow *now;            // what is on screen
@property (nonatomic, strong) SovLogNow *next;           // newer, waiting until you scroll back up
@property (nonatomic, strong) NSTimer *clock;
@property (nonatomic, strong) UITableViewDiffableDataSource<id, id> *source;
@property (nonatomic, strong) UISegmentedControl *which;
@property (nonatomic, strong) UIButton *fresh;
@end

@implementation SovLogScreen { NSUInteger _seen; BOOL _asking; }

+ (void)presentFrom:(UIViewController *)from {
    SovLogScreen *s = [[self alloc] initWithLog:[SovereignLog shared]];
    __weak UIViewController *weak = s;
    s.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:
        [UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    [from presentViewController:sovNav(s) animated:YES completion:nil];
}
- (instancetype)initWithLog:(SovereignLog *)log {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _log = log; _seen = NSNotFound; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    sovStart(self, @"What TikTok logs");
    __weak SovLogScreen *weak = self;
    UIAction *forget = [UIAction actionWithTitle:@"Forget everything" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *a) { [weak forget]; }];
    forget.attributes = UIMenuElementAttributesDestructive;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[UIMenu menuWithChildren:@[forget]]];
    self.navigationItem.leftBarButtonItem.accessibilityLabel = @"More";

    [self.tableView registerClass:[UITableViewHeaderFooterView class] forHeaderFooterViewReuseIdentifier:@"video"];
    self.which = [[UISegmentedControl alloc] initWithItems:@[@"About you", @"Everything"]];
    self.which.selectedSegmentIndex = 0;
    [self.which addAction:[UIAction actionWithHandler:^(UIAction *a) { [weak show:weak.next ?: weak.now animated:NO]; }] forControlEvents:UIControlEventValueChanged];

    self.source = [[UITableViewDiffableDataSource alloc] initWithTableView:self.tableView cellProvider:^UITableViewCell *(UITableView *t, NSIndexPath *p, id item) { return [weak cellFor:item at:p]; }];
    self.source.defaultRowAnimation = UITableViewRowAnimationTop;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self look];
    __weak SovLogScreen *weak = self;
    self.clock = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [weak look]; }];
    self.clock.tolerance = 0.3;
    [NSRunLoop.mainRunLoop addTimer:self.clock forMode:NSDefaultRunLoopMode];     // not while a finger is on the list
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.clock invalidate];
    self.clock = nil;
}
- (void)dealloc { [_clock invalidate]; }

- (void)look {
    NSUInteger changes = self.log.changes;
    if (_asking || (changes == _seen && self.now)) return;
    _asking = YES;
    _seen = changes;
    __weak SovLogScreen *weak = self;
    [self.log now:^(SovLogNow *n) {
        SovLogScreen *me = weak;
        if (!me) return;
        me->_asking = NO;
        if (me.now && me.scrolledAway) {
            me.next = n;
            [me showFresh];
        } else [me show:n animated:me.now != nil];
    }];
}
// Past the newest entry: adding rows above would move what is being read.
- (BOOL)scrolledAway {
    NSIndexPath *first = self.tableView.indexPathsForVisibleRows.firstObject;
    return first.section > 2 || (first.section == 2 && first.row > 0);
}

- (NSArray<SovLogEntry *> *)shownOf:(SovLogNow *)n {
    if (self.which.selectedSegmentIndex == 1) return n.entries;
    NSMutableArray *out = [NSMutableArray array];
    for (SovLogEntry *e in n.entries) if ([SovLogKind named:e.name].aboutYou) [out addObject:e];
    return out;
}

- (void)show:(SovLogNow *)n animated:(BOOL)animated {
    if (!n) return;
    self.now = n;
    self.next = nil;
    [self showFresh];
    NSDiffableDataSourceSnapshot *s = [NSDiffableDataSourceSnapshot new];
    [s appendSectionsWithIdentifiers:@[@"today"]];
    NSMutableArray *top = [NSMutableArray array];
    if (![SovereignLog isOn]) [top addObject:@"off"];
    [top addObject:@"total"];
    if (n.today.held || [SovereignManager on:@"sov_eventPipeDrop"]) [top addObject:@"held"];
    [top addObjectsFromArray:@[@"kinds", @"servers"]];
    if (n.days.count) [top addObject:@"days"];
    [s appendItemsWithIdentifiers:top];
    [s appendSectionsWithIdentifiers:@[@"which"]];           // the choice, right above the newest entry
    id last = nil;
    NSArray<SovLogEntry *> *shown = [self shownOf:n];
    for (SovLogEntry *e in shown) {
        id section = e.video ?: (id)@"before";
        if (section != last) {
            last = section;
            if ([s indexOfSectionIdentifier:section] == NSNotFound) [s appendSectionsWithIdentifiers:@[section]];
        }
        [s appendItemsWithIdentifiers:@[e] intoSectionWithIdentifier:section];
    }
    if (!shown.count) { [s appendSectionsWithIdentifiers:@[@"none"]]; [s appendItemsWithIdentifiers:@[@"none"]]; }
    [s reconfigureItemsWithIdentifiers:shown.count ? top : [top arrayByAddingObject:@"none"]];
    [self.source applySnapshot:s animatingDifferences:animated && !UIAccessibilityIsReduceMotionEnabled()];
    // The counts in the headers on screen.
    for (NSInteger i = 2; i < s.numberOfSections; i++) {
        UITableViewHeaderFooterView *h = [self.tableView headerViewForSection:i];
        if ([h isKindOfClass:[UITableViewHeaderFooterView class]]) [self fillHeader:h for:s.sectionIdentifiers[i]];
    }
}

- (void)showFresh {
    NSInteger more = 0;
    if (self.next) {
        SovLogEntry *top = [self shownOf:self.now].firstObject;
        for (SovLogEntry *e in [self shownOf:self.next]) { if (e == top) break; more++; }
    }
    if (!more) { [self.fresh removeFromSuperview]; self.fresh = nil; return; }
    if (!self.fresh) {
        UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
        c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        c.image = [UIImage systemImageNamed:@"arrow.up" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote]];
        c.imagePadding = 6;
        __weak SovLogScreen *weak = self;
        self.fresh = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) {
            [weak show:weak.next animated:NO];
            [weak.tableView setContentOffset:CGPointMake(0, -weak.tableView.adjustedContentInset.top) animated:!UIAccessibilityIsReduceMotionEnabled()];
        }]];
        self.fresh.translatesAutoresizingMaskIntoConstraints = NO;
        self.fresh.layer.zPosition = 10;
        [self.tableView addSubview:self.fresh];
        [NSLayoutConstraint activateConstraints:@[
            [self.fresh.centerXAnchor constraintEqualToAnchor:self.tableView.frameLayoutGuide.centerXAnchor],
            [self.fresh.topAnchor constraintEqualToAnchor:self.tableView.safeAreaLayoutGuide.topAnchor constant:8],
            [self.fresh.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        ]];
    }
    UIButtonConfiguration *c = self.fresh.configuration;
    c.title = [NSString stringWithFormat:@"%@ new", SovLogCount(more)];
    self.fresh.configuration = c;
}
- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    if (self.next && !self.scrolledAway && !scroll.isDecelerating && !scroll.isTracking) [self show:self.next animated:YES];
}
- (void)scrollViewDidEndDecelerating:(UIScrollView *)scroll { [self scrollViewDidScroll:scroll]; }

- (void)forget {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Forget everything?" message:@"This deletes the entries and the counts for every day from your phone. TikTok keeps everything it already received." preferredStyle:UIAlertControllerStyleAlert];
    __weak SovLogScreen *weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Forget" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [weak.log forgetEverything]; [weak look]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark cells

- (UITableViewCell *)cellFor:(id)item at:(NSIndexPath *)p {
    SovLogCell *c = sovCell(self.tableView, p);
    [c clean];
    SovLogDay *t = self.now.today;
    if ([item isKindOfClass:[SovLogEntry class]]) {
        SovLogEntry *e = item;
        SovLogKind *k = [SovLogKind named:e.name];
        [c symbol:k.symbol];
        c.title.text = k.title;
        if (!k.known) c.title.font = sovMono(UIFontTextStyleSubheadline);
        c.detail.text = SovLogReading(e) ?: k.line;
        // Since the video came on screen; the header has the time of day.
        c.value.text = e.video ? [@"+" stringByAppendingString:sovDuration(MAX(0, e.when - e.video.when.timeIntervalSinceReferenceDate))] : sovClock(e.when);
        c.value.font = [UIFont monospacedDigitSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1].pointSize weight:UIFontWeightRegular];
        if (sovFate(e.fate)) c.mark.attributedText = sovMarked(e.fate == SovLogHeld || e.fate == SovLogOurs ? @"hand.raised.fill" : @"minus.circle", e.fate == SovLogHeld ? UIColor.systemGreenColor : UIColor.secondaryLabelColor, sovFate(e.fate));
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.accessibilityTraits = UIAccessibilityTraitButton;
    } else if ([item isEqual:@"total"]) {
        c.title.text = SovLogCount(t.entries);
        c.title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:[UIFont systemFontOfSize:34 weight:UIFontWeightBold]];
        c.detail.text = t.typical ? [NSString stringWithFormat:@"%@ in TikTok\u2019s log today. About %@ per video.", t.entries == 1 ? @"entry" : @"entries", SovLogCount(t.typical)]
                                  : [NSString stringWithFormat:@"%@ in TikTok's log today.", t.entries == 1 ? @"entry" : @"entries"];
        c.spoken = [NSString stringWithFormat:@"%@ %@", c.title.text, c.detail.text];
    } else if ([item isEqual:@"held"]) {
        [c symbol:@"hand.raised.fill"];
        c.icon.tintColor = UIColor.systemGreenColor;
        c.title.text = @"Blocked by Sovereign";
        c.value.text = SovLogCount(t.held);
        c.detail.text = [SovereignManager on:@"sov_eventPipeDrop"]
            ? @"\"Only tell TikTok when I open and close the app\" is on. Entries it stops never reach the part that sends. Requests for videos, comments and searches still tell TikTok what you open."
            : @"Blocked by \"Only tell TikTok when I open and close the app\" while it was on.";
    } else if ([item isEqual:@"gate"]) {
        [c symbol:@"exclamationmark.triangle"];
        c.icon.tintColor = UIColor.systemOrangeColor;
        c.title.text = @"The log is still on";
        c.detail.text = @"\"Turn off TikTok\u2019s event log\" is on, but this version of TikTok ignores it.";
    } else if ([item isEqual:@"off"]) {
        c.title.text = @"Keep an eye on TikTok's log";
        c.detail.text = @"This is off, so Sovereign isn\u2019t counting new entries.";
        UISwitch *s = [UISwitch new];
        s.on = NO;
        __weak SovLogScreen *weak = self;
        [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
            [NSUserDefaults.standardUserDefaults setBool:YES forKey:SovLogOn];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weak show:weak.now animated:YES]; });
        }] forControlEvents:UIControlEventValueChanged];
        c.accessoryView = s;
        c.isAccessibilityElement = NO;
    } else if ([item isEqual:@"none"]) {
        c.title.text = self.now.entries.count ? @"Nothing about you yet" : @"Nothing here yet";
        c.detail.text = @"Swipe through a few videos, then come back here.";
    } else {
        BOOL kinds = [item isEqual:@"kinds"], servers = [item isEqual:@"servers"];
        c.title.text = kinds ? @"Kinds of entries" : servers ? @"TikTok's servers" : @"Day by day";
        c.value.text = kinds ? SovLogCount(t.kinds.count) : servers ? sovRequests(t.requests) : nil;
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.accessibilityTraits = UIAccessibilityTraitButton;
    }
    [c fit];
    return c;
}

#pragma mark headers

- (id)sectionAt:(NSInteger)i {
    NSArray *all = self.source.snapshot.sectionIdentifiers;
    return i < (NSInteger)all.count ? all[i] : nil;
}
- (void)fillHeader:(UITableViewHeaderFooterView *)h for:(id)section {
    UIListContentConfiguration *c = [UIListContentConfiguration groupedHeaderConfiguration];
    c.textProperties.transform = UIListContentTextTransformNone;
    c.textProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    if ([section isKindOfClass:[SovLogVideo class]]) {
        SovLogVideo *v = section;
        c.text = [NSString stringWithFormat:@"%@, %@", v.who ?: @"A video", sovClock(v.when.timeIntervalSinceReferenceDate)];
        c.secondaryText = [NSString stringWithFormat:@"%@ since it came on screen", sovEntries(v.count)];
        c.secondaryTextProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    } else c.text = [section isEqual:@"before"] ? @"Before the first video" : nil;
    h.contentConfiguration = c;
}
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)i {
    id section = [self sectionAt:i];
    if (!section || [section isEqual:@"today"] || [section isEqual:@"none"]) return nil;
    if ([section isEqual:@"which"]) {
        UIView *box = [UIView new];
        self.which.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:self.which];
        [NSLayoutConstraint activateConstraints:@[
            [self.which.topAnchor constraintEqualToAnchor:box.topAnchor constant:4], [self.which.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-4],
            [self.which.leadingAnchor constraintEqualToAnchor:box.leadingAnchor], [self.which.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        ]];
        return box;
    }
    UITableViewHeaderFooterView *h = [t dequeueReusableHeaderFooterViewWithIdentifier:@"video"];
    [self fillHeader:h for:section];
    return h;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)i {
    id section = [self sectionAt:i];
    return [section isEqual:@"today"] || [section isEqual:@"none"] ? 8 : [section isEqual:@"which"] ? 44 : UITableViewAutomaticDimension;
}
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)i { return [[self sectionAt:i] isEqual:@"which"] ? CGFLOAT_MIN : 8; }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    id item = [self.source itemIdentifierForIndexPath:p];
    UIViewController *to = nil;
    if ([item isKindOfClass:[SovLogEntry class]]) to = [[SovLogEntryScreen alloc] initWithEntry:item];
    else if ([item isEqual:@"kinds"]) to = [[SovLogKindsScreen alloc] initWithDay:self.now.today];
    else if ([item isEqual:@"servers"]) to = [[SovLogServersScreen alloc] initWithDay:self.now.today];
    else if ([item isEqual:@"days"]) to = [[SovLogDaysScreen alloc] initWithNow:self.now];
    if (to) [self.navigationController pushViewController:to animated:YES];
}
@end

#pragma mark - One entry

@implementation SovLogEntryScreen {
    SovLogEntry *_entry;
    SovLogKind *_kind;
    NSArray<NSArray<NSString *> *> *_guesses;
    NSArray<SovLogFact *> *_facts, *_empty;
    NSString *_reading;
    BOOL _open;
}
- (instancetype)initWithEntry:(SovLogEntry *)entry {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _entry = entry;
        _kind = [SovLogKind named:entry.name];
        _guesses = SovLogGuesses(entry.said);
        _reading = SovLogReading(entry);
        NSMutableArray *full = [NSMutableArray array], *empty = [NSMutableArray array];
        for (SovLogFact *f in SovLogFacts(entry.said)) [f.empty ? empty : full addObject:f];
        // What has words first: the rest is for the curious.
        _facts = [full sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(SovLogFact *a, SovLogFact *b) { return [@(b.meaning != nil) compare:@(a.meaning != nil)]; }];
        _empty = empty;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    sovStart(self, @"Entry");
    __weak SovLogEntryScreen *weak = self;
    SovLogEntry *e = _entry;
    UIBarButtonItem *copy = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"Copy" image:nil identifier:nil handler:^(UIAction *a) {
        UIPasteboard.generalPasteboard.string = SovLogText(e);
        [weak copied:a.sender];
    }]];
    copy.accessibilityLabel = @"Copy this entry";
    self.navigationItem.rightBarButtonItem = copy;
}
- (void)copied:(UIBarButtonItem *)b {
    b.title = @"Copied";
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Copied");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ b.title = @"Copy"; });
}

// 0 what it is, 1 what TikTok expected, 2 what it said, 3 what was empty
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 4; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return 2;
    if (s == 1) return _guesses.count;
    if (s == 2) return MAX(1, _facts.count);
    return !_empty.count ? 0 : _open ? _empty.count : 1;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 1 && _guesses.count ? @"What TikTok expected from you" : s == 2 ? @"Everything in this entry" : nil;
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    BOOL hidden = NO;
    for (SovLogFact *f in _facts) hidden |= f.hidden;
    if (s == 1 && _guesses.count) return @"These are TikTok\u2019s own guesses. They came with the video, and TikTok logs them next to what you actually did.";
    if (s == 2 && hidden) return @"Anything that looks like an account, contact, place or key is hidden here. TikTok still has it.";
    return nil;
}
- (void)tableView:(UITableView *)t willDisplayHeaderView:(UITableViewHeaderFooterView *)v forSection:(NSInteger)s {
    v.textLabel.text = [self tableView:t titleForHeaderInSection:s];
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return [self tableView:t numberOfRowsInSection:s] ? UITableViewAutomaticDimension : CGFLOAT_MIN; }
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s { return [self tableView:t numberOfRowsInSection:s] ? UITableViewAutomaticDimension : CGFLOAT_MIN; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovLogCell *c = sovCell(t, p);
    if (p.section == 0 && p.row == 0) {
        [c symbol:_kind.symbol];
        c.title.text = _kind.title;
        c.title.font = _kind.known ? [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle3] scaledFontForFont:[UIFont systemFontOfSize:20 weight:UIFontWeightSemibold]] : sovMono(UIFontTextStyleBody);
        c.detail.text = _reading ?: _kind.line ?: @"Sovereign doesn\u2019t know what this one is. Here\u2019s what TikTok wrote.";
        if (_reading && _kind.line) c.mark.text = _kind.line;
        c.detail.textColor = _reading ? UIColor.labelColor : UIColor.secondaryLabelColor;
        c.mark.textColor = UIColor.secondaryLabelColor;
    } else if (p.section == 0) {
        NSString *who = _entry.video.who ? [NSString stringWithFormat:@"%@, after %@ came on screen", sovClock(_entry.when), _entry.video.who] : sovClock(_entry.when);
        c.title.text = who;
        c.title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        c.detail.text = sovFateInFull(_entry.fate);
        c.detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        if (_kind.known) {
            c.mark.text = [@"TikTok calls it " stringByAppendingString:_entry.name];
            c.mark.textColor = UIColor.secondaryLabelColor;
        }
    } else if (p.section == 1) {
        c.title.text = _guesses[p.row][0];
        c.value.text = _guesses[p.row][1];
    } else if (p.section == 2 && !_facts.count) {
        c.title.text = @"TikTok only wrote down the name.";
        c.title.textColor = UIColor.secondaryLabelColor;
    } else if (p.section == 3 && !_open) {
        c.title.text = _empty.count == 1 ? @"1 more is empty, zero or no" : [NSString stringWithFormat:@"%@ more are empty, zero or no", SovLogCount(_empty.count)];
        c.title.textColor = UIColor.systemBlueColor;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.accessibilityTraits = UIAccessibilityTraitButton;
    } else {
        SovLogFact *f = p.section == 2 ? _facts[p.row] : _empty[p.row];
        c.title.text = f.path;
        c.title.font = sovMono(UIFontTextStyleFootnote);
        c.title.textColor = UIColor.secondaryLabelColor;
        c.detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        c.detail.textColor = f.hidden || f.empty ? UIColor.secondaryLabelColor : UIColor.labelColor;
        if (f.hidden) {
            NSMutableAttributedString *s = [sovMarked(@"lock.fill", UIColor.secondaryLabelColor, [@"Hidden: " stringByAppendingString:f.value]) mutableCopy];
            c.detail.attributedText = s;
        } else c.detail.text = f.value.length ? f.value : @"empty";
        if (f.meaning) { c.mark.text = f.meaning; c.mark.textColor = UIColor.secondaryLabelColor; }
        c.spoken = [NSString stringWithFormat:@"%@: %@", f.meaning ?: [f.path stringByReplacingOccurrencesOfString:@"_" withString:@" "], f.hidden ? [@"hidden, " stringByAppendingString:f.value] : c.detail.text];
    }
    [c fit];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (p.section != 3 || _open) return;
    _open = YES;
    [t reloadSections:[NSIndexSet indexSetWithIndex:3] withRowAnimation:UITableViewRowAnimationNone];
}
- (UIContextMenuConfiguration *)tableView:(UITableView *)t contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)p point:(CGPoint)at {
    if (p.section < 2 || (p.section == 3 && !_open) || (p.section == 2 && !_facts.count)) return nil;
    SovLogFact *f = p.section == 2 ? _facts[p.row] : _empty[p.row];
    if (f.hidden) return nil;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *_) {
        return [UIMenu menuWithChildren:@[[UIAction actionWithTitle:@"Copy" image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction *a) { UIPasteboard.generalPasteboard.string = f.value; }]]];
    }];
}
@end

#pragma mark - Kinds

@implementation SovLogKindsScreen { NSArray<NSArray *> *_parts; SovLogDay *_day; }      // @[title, footer, kinds]
- (instancetype)initWithDay:(SovLogDay *)today {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _day = today;
        NSMutableArray *you = [NSMutableArray array], *app = [NSMutableArray array], *raw = [NSMutableArray array];
        for (NSString *name in [today.kinds keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }]) {
            SovLogKind *k = [SovLogKind named:name];
            [k.aboutYou ? you : k.known ? app : raw addObject:k];
        }
        NSMutableArray *parts = [NSMutableArray array];
        if (you.count) [parts addObject:@[@"About you", @"", you]];
        if (app.count) [parts addObject:@[@"How TikTok is running", @"", app]];
        if (raw.count) [parts addObject:@[@"By TikTok's own names", @"These entries are mostly about how fast things loaded. Tap one to see everything in it.", raw]];
        _parts = parts;
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; sovStart(self, @"Kinds of entries"); }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return MAX(1, _parts.count); }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _parts.count ? [_parts[s][2] count] : 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return _parts.count ? _parts[s][0] : nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return _parts.count && [_parts[s][1] length] ? _parts[s][1] : nil; }
- (void)tableView:(UITableView *)t willDisplayHeaderView:(UITableViewHeaderFooterView *)v forSection:(NSInteger)s { v.textLabel.text = [self tableView:t titleForHeaderInSection:s]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovLogCell *c = sovCell(t, p);
    if (!_parts.count) { c.title.text = @"Nothing yet today"; [c fit]; return c; }
    SovLogKind *k = _parts[p.section][2][p.row];
    if (k.known) [c symbol:k.symbol];
    c.title.text = k.title;
    if (!k.known) c.title.font = sovMono(UIFontTextStyleSubheadline);
    c.detail.text = k.line;
    c.value.text = SovLogCount(_day.kinds[k.name].integerValue);
    [c fit];
    return c;
}
@end

#pragma mark - Servers

@implementation SovLogServersScreen { NSArray<NSArray *> *_parts; SovLogDay *_day; }    // @[title, line, count, hosts]
- (instancetype)initWithDay:(SovLogDay *)today {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _day = today;
        NSMutableDictionary<NSString *, NSMutableArray *> *by = [NSMutableDictionary dictionary];
        NSMutableDictionary<NSString *, NSString *> *lines = [NSMutableDictionary dictionary];
        NSMutableDictionary<NSString *, NSNumber *> *sums = [NSMutableDictionary dictionary];
        for (NSString *host in [today.servers keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }]) {
            NSArray<NSString *> *w = SovLogServer(host);
            if (!by[w[0]]) by[w[0]] = [NSMutableArray array];
            [by[w[0]] addObject:host];
            lines[w[0]] = w[1];
            sums[w[0]] = @(sums[w[0]].integerValue + today.servers[host].integerValue);
        }
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *title in [sums keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }]) [parts addObject:@[title, lines[title], sums[title], by[title]]];
        [parts sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [@([b[0] isEqual:@"The log itself"]) compare:@([a[0] isEqual:@"The log itself"])]; }];
        _parts = parts;
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; sovStart(self, @"TikTok's servers"); }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1 + _parts.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s ? 1 + [_parts[s - 1][3] count] : 1; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return s ? nil : @"These are the requests TikTok sent today. Loading the videos themselves isn\u2019t counted.";
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovLogCell *c = sovCell(t, p);
    if (!p.section) {
        c.title.text = SovLogCount(_day.requests);
        c.title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:[UIFont systemFontOfSize:34 weight:UIFontWeightBold]];
        c.detail.text = _day.batches ? [NSString stringWithFormat:@"requests today. %@ of them carried log entries.", SovLogCount(_day.batches)] : @"requests today.";
        c.spoken = [NSString stringWithFormat:@"%@ %@", c.title.text, c.detail.text];
    } else if (!p.row) {
        NSArray *part = _parts[p.section - 1];
        c.title.text = part[0];
        c.title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        c.detail.text = part[1];
        c.value.text = SovLogCount([part[2] integerValue]);
    } else {
        NSString *host = _parts[p.section - 1][3][p.row - 1];
        c.title.text = host;
        c.title.font = sovMono(UIFontTextStyleFootnote);
        c.title.textColor = UIColor.secondaryLabelColor;
        c.title.lineBreakMode = NSLineBreakByCharWrapping;
        c.value.text = SovLogCount(_day.servers[host].integerValue);
        c.value.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    }
    [c fit];
    return c;
}
@end

#pragma mark - Days

@implementation SovLogDaysScreen { NSArray<SovLogDay *> *_days; NSInteger _most; }
- (instancetype)initWithNow:(SovLogNow *)now {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _days = [@[now.today] arrayByAddingObjectsFromArray:now.days];
        _most = 1;
        for (SovLogDay *d in _days) _most = MAX(_most, d.entries);
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; sovStart(self, @"Day by day"); }
static NSString *sovDayWords(NSString *day) {
    static NSDateFormatter *read, *write;
    if (!read) {
        read = [NSDateFormatter new];
        read.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        read.dateFormat = @"yyyy-MM-dd";
        write = [NSDateFormatter new];
        write.dateStyle = NSDateFormatterFullStyle;
        write.doesRelativeDateFormatting = NO;
        [write setLocalizedDateFormatFromTemplate:@"EEEEdMMMM"];
    }
    NSDate *d = [read dateFromString:day ?: @""];
    if (!d) return day;
    return [NSCalendar.currentCalendar isDateInToday:d] ? @"Today" : [NSCalendar.currentCalendar isDateInYesterday:d] ? @"Yesterday" : [write stringFromDate:d];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _days.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return @"These are the entries in TikTok\u2019s log. Sovereign only saves the counts, on your phone, for 90 days."; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovLogCell *c = sovCell(t, p);
    SovLogDay *d = _days[p.row];
    c.title.text = sovDayWords(d.day);
    c.value.text = SovLogCount(d.entries);
    NSMutableArray *more = [NSMutableArray array];
    if (d.typical) [more addObject:[NSString stringWithFormat:@"about %@ from one video to the next", SovLogCount(d.typical)]];
    if (d.held) [more addObject:[SovLogCount(d.held) stringByAppendingString:@" held back"]];
    NSString *s = [more componentsJoinedByString:@", "];
    if (s.length) c.detail.text = [[[s substringToIndex:1].uppercaseString stringByAppendingString:[s substringFromIndex:1]] stringByAppendingString:@"."];
    c.share = (double)d.entries / _most;
    [c fit];
    return c;
}
@end
