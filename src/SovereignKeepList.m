#import "SovereignKeep.h"
#import "SovereignLens.h"
#import "SovereignManager.h"

static NSDate *sovNow(void) { return SovereignKeep.shared.clock(); }

#pragma mark - The list

@interface SovKeepList ()
@property (nonatomic, assign) SovKeepTab showing;                  // not "tab": UIViewController has one of its own since iOS 18
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;     // @{@"title", @"videos"}; the row that plays everything has no videos
@property (nonatomic, copy) NSArray<SovJournalEntry *> *seen;      // nil until History has answered
@end

@implementation SovKeepList

+ (void)presentFrom:(UIViewController *)from tab:(SovKeepTab)tab {
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    [from presentViewController:sovNav([[self alloc] initWithTab:tab]) animated:YES completion:nil];
}

static NSString *sovTabKey(SovKeepTab t) { return @[@"sov_journal_back", @"sov_journal_later", @"sov_journal_remind"][t]; }
static NSString *sovTabName(SovKeepTab t) { return @[@"Just watched", @"Watch later", @"Reminders"][t]; }

- (instancetype)initWithTab:(SovKeepTab)tab {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _showing = tab;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Your lists";
    __weak SovKeepList *weak = self;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:
        [UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    // Only what is switched on. One list needs no choice.
    NSMutableArray<UIAction *> *tabs = [NSMutableArray array];
    NSInteger chosen = -1;
    for (SovKeepTab t = SovKeepTabSeen; t <= SovKeepTabReminders; t++) if ([SovereignManager on:sovTabKey(t)]) {
        if (t == self.showing) chosen = tabs.count;
        [tabs addObject:[UIAction actionWithTitle:sovTabName(t) image:nil identifier:nil handler:^(UIAction *a) { [weak p_choose:t]; }]];
    }
    if (tabs.count > 1) {
        UISegmentedControl *s = [[UISegmentedControl alloc] initWithFrame:CGRectZero actions:tabs];
        s.selectedSegmentIndex = chosen;
        s.apportionsSegmentWidthsByContent = YES;
        self.navigationItem.titleView = s;
    } else self.title = sovTabName(self.showing);
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, SovToastRoom, 0);
    [self.tableView registerClass:SovJournalCell.class forCellReuseIdentifier:@"v"];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(p_load) name:SovKeepChangedNotification object:nil];
    [self p_load];
}

- (void)p_choose:(SovKeepTab)tab {
    self.showing = tab;
    [self p_load];
    self.tableView.contentOffset = CGPointMake(0, -self.tableView.adjustedContentInset.top);
}

- (void)p_load {
    if (self.showing == SovKeepTabSeen && !self.seen) {
        __weak SovKeepList *weak = self;
        [SovereignKeep.shared recent:^(NSArray<SovJournalEntry *> *videos) {
            weak.seen = videos;
            [weak p_build];
        }];
    }
    [self p_build];
}

- (void)p_build {
    SovKeepStore *store = SovereignKeep.shared.store;
    NSMutableArray *all = [NSMutableArray array];
    void (^add)(NSString *, NSArray *) = ^(NSString *title, NSArray *videos) { if (videos.count) [all addObject:@{@"title": title ?: @"", @"videos": videos}]; };
    if (self.showing == SovKeepTabLater) {
        NSArray<SovKept *> *later = store.later;
        if (later.count > 1) {
            double length = 0;
            for (SovKept *v in later) length += v.length;
            [all addObject:@{@"title": @"", @"play": later, @"detail": [NSString stringWithFormat:length >= 60 ? @"%lu videos, about %@" : @"%lu videos", (unsigned long)later.count, sovDuration(round(length / 60) * 60)]}];
        }
        add(later.count > 1 ? @"To watch" : nil, later);
        add(@"Watched", store.watched);
    } else if (self.showing == SovKeepTabReminders) {
        NSMutableArray *due = [NSMutableArray array], *day = nil;
        NSString *name = nil;
        NSMutableArray<NSArray *> *days = [NSMutableArray array];
        for (SovKept *v in store.reminders) {
            if ([v.due compare:sovNow()] != NSOrderedDescending) { [due addObject:v]; continue; }
            NSString *d = [SovKeepTimes dayFor:v.due now:sovNow()];
            if (![d isEqualToString:name]) { name = d; [days addObject:@[d, day = [NSMutableArray array]]]; }
            [day addObject:v];
        }
        add(@"Now", due);
        for (NSArray *d in days) add(d[0], d[1]);
    } else {
        NSMutableArray *day = nil;
        NSString *name = nil;
        for (SovJournalEntry *v in self.seen) {
            NSString *d = [SovKeepTimes dayFor:v.date now:sovNow()];
            if (![d isEqualToString:name]) { name = d; [all addObject:@{@"title": d, @"videos": day = [NSMutableArray array]}]; }
            [day addObject:v];
        }
        if (self.seen.count && [SovereignJournal isOn]) [all addObject:@{@"title": @"", @"more": @YES}];
    }
    self.sections = all;
    [self.tableView reloadData];
    BOOL waiting = self.showing == SovKeepTabSeen && !self.seen;
    self.tableView.backgroundView = all.count || waiting ? nil : [self p_empty];
    self.tableView.separatorStyle = all.count ? UITableViewCellSeparatorStyleSingleLine : UITableViewCellSeparatorStyleNone;
}

- (UIView *)p_empty {
    switch (self.showing) {
        case SovKeepTabLater: return sovJournalEmpty(@"clock", @"No videos saved for later", @"In the Sovereign menu, tap \"Come back to this video\", then \"Watch later\". Videos leave this list once you\u2019ve watched them.");
        case SovKeepTabReminders: return sovJournalEmpty(@"bell", @"No reminders", @"In the Sovereign menu, tap \"Come back to this video\", then \"Remind me\".");
        default: return sovJournalEmpty(@"arrow.uturn.backward", @"Nothing here yet", @"You\u2019ll see the last videos you watched here.");
    }
}

- (SovJournalEntry *)p_at:(NSIndexPath *)p {
    NSArray *v = p.section < (NSInteger)self.sections.count ? self.sections[p.section][@"videos"] : nil;
    return p.row < (NSInteger)v.count ? v[p.row] : nil;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { NSArray *v = self.sections[s][@"videos"]; return v ? v.count : 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return [self.sections[s][@"title"] length] ? self.sections[s][@"title"] : nil; }
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return [self.sections[s][@"title"] length] ? UITableViewAutomaticDimension : 0; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovJournalEntry *e = [self p_at:p];
    if (!e) {
        NSDictionary *s = self.sections[p.section];
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration;
        k.text = s[@"play"] ? @"Play all of these videos" : @"Every video you\u2019ve seen";
        k.secondaryText = s[@"detail"];
        k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
        k.image = [UIImage systemImageNamed:s[@"play"] ? @"play.fill" : @"magnifyingglass"];
        c.contentConfiguration = k;
        c.accessoryType = s[@"play"] ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
        c.accessibilityTraits = UIAccessibilityTraitButton;
        return c;
    }
    SovJournalCell *c = [t dequeueReusableCellWithIdentifier:@"v" forIndexPath:p];
    [c show:e blocked:NO words:nil];
    if (![e isKindOfClass:[SovKept class]] || self.showing == SovKeepTabSeen) return c;
    // The same row, about when it comes back and not about how long you stayed.
    SovKept *v = (SovKept *)e;
    NSMutableArray *more = [NSMutableArray array];
    if (v.length > 0) [more addObject:sovDuration(v.length)];
    if (self.showing == SovKeepTabReminders) {
        if ([v.due compare:sovNow()] != NSOrderedDescending) c.when.text = [SovKeepTimes textFor:v.due now:sovNow()];
        else c.when.text = [NSDateFormatter localizedStringFromDate:v.due dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        if (v.saved) [more addObject:@"also in Watch later"];
    } else {
        c.when.text = [SovKeepTimes shortDayFor:v.date now:sovNow()];
        if (v.due) [more addObject:[@"reminder " stringByAppendingString:[SovKeepTimes inText:v.due now:sovNow()]]];
    }
    if (v.sound) [more addObject:v.sound];
    c.more.text = [more componentsJoinedByString:@" \u00b7 "];
    c.more.superview.hidden = !more.count && c.mark.hidden;
    c.accessibilityLabel = [@[c.who.text ?: @"", c.caption.text ?: @"", c.more.text ?: @"", c.when.text ?: @""] componentsJoinedByString:@", "];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    SovJournalEntry *e = [self p_at:p];
    NSDictionary *s = self.sections[p.section];
    if (e) {     // the ones below it follow when you swipe
        NSArray *v = s[@"videos"];
        [SovereignKeep.shared play:[v subarrayWithRange:NSMakeRange(p.row, v.count - p.row)] inARow:NO from:self];
    } else if (s[@"play"]) [SovereignKeep.shared play:s[@"play"] inARow:YES from:self];
    else [self.navigationController pushViewController:[SovJournalFind new] animated:YES];
}

#pragma mark Taking things out

- (void)p_remove:(SovJournalEntry *)e {
    SovereignKeep *k = SovereignKeep.shared;
    SovKept *v = [k.store entry:e.item];
    NSDate *saved = v.saved, *due = v.due;
    void (^undo)(void) = nil;
    if (self.showing == SovKeepTabReminders) {
        [k unremind:v.item];
        undo = ^{ [k remind:v at:due from:nil]; };
    } else if (saved) {
        [k.store unsave:v.item];
        undo = ^{ [k.store save:v at:saved]; };
    } else { [k.store forget:v.item]; return; }
    sovJournalToast(self.showing == SovKeepTabReminders ? @"Reminder removed" : @"Removed from Watch later", self.view.superview ?: self.view, undo);
}
- (void)p_later:(SovJournalEntry *)e {
    SovKept *v = [SovereignKeep.shared.store entry:e.item] ?: [self p_kept:e];
    [SovereignKeep.shared.store save:v at:sovNow()];
    sovJournalToast(@"Saved to Watch later", self.view.superview ?: self.view, nil);
}
// Something from History, ready to go into a list.
- (SovKept *)p_kept:(SovJournalEntry *)e {
    if ([e isKindOfClass:[SovKept class]]) return (SovKept *)e;
    NSMutableDictionary *f = [@{@"item": e.item, @"photo": @(e.photo), @"signals": @(e.signals)} mutableCopy];
    f[@"uid"] = e.uid; f[@"handle"] = e.handle; f[@"name"] = e.name; f[@"caption"] = e.caption; f[@"sound"] = e.sound;
    return [SovKept keptFrom:f];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)p {
    SovJournalEntry *e = [self p_at:p];
    BOOL later = [SovereignManager on:sovTabKey(SovKeepTabLater)];
    BOOL adds = self.showing == SovKeepTabSeen || (self.showing == SovKeepTabLater && !((SovKept *)e).saved);     // seen, or watched already
    if (!e || (adds && !later)) return [UISwipeActionsConfiguration configurationWithActions:@[]];
    UIContextualAction *a = [UIContextualAction contextualActionWithStyle:adds ? UIContextualActionStyleNormal : UIContextualActionStyleDestructive title:adds ? @"Watch later" : @"Remove"
        handler:^(UIContextualAction *x, UIView *v, void (^done)(BOOL)) {
            done(YES);
            if (adds) [self p_later:e]; else [self p_remove:e];
        }];
    if (adds) a.backgroundColor = UIColor.systemBlueColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[a]];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)t contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)p point:(CGPoint)at {
    SovJournalEntry *e = [self p_at:p];
    if (!e) return nil;
    __weak SovKeepList *weak = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        SovKept *mine = [SovereignKeep.shared.store entry:e.item];
        NSMutableArray *items = [NSMutableArray array];
        UIAction *(^add)(NSString *, NSString *, void (^)(void)) = ^(NSString *title, NSString *symbol, void (^tap)(void)) {
            UIAction *a = [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *x) { tap(); }];
            [items addObject:a];
            return a;
        };
        add(@"Play in TikTok", @"play", ^{ [SovereignKeep.shared play:@[e] inARow:NO from:weak]; });
        if (!mine.saved && [SovereignManager on:sovTabKey(SovKeepTabLater)]) add(@"Watch later", @"clock", ^{ [weak p_later:e]; });
        if ([SovereignManager on:sovTabKey(SovKeepTabReminders)]) {
            [items addObject:[UIMenu menuWithTitle:mine.due ? @"Change the reminder" : @"Remind me" image:[UIImage systemImageNamed:@"bell"] identifier:nil options:0
                                          children:[SovereignKeep.shared timesFor:mine ?: [weak p_kept:e] from:weak] ?: @[]]];
        }
        if (e.uid) add(@"Open profile", @"person.crop.circle", ^{ [SovJournalKeeper openCreator:e from:weak]; });
        add(@"Copy link", @"link", ^{ UIPasteboard.generalPasteboard.string = e.link; });
        if (mine && weak.showing != SovKeepTabSeen) add(@"Remove", @"trash", ^{ [weak p_remove:e]; }).attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:@"" children:items];
    }];
}
@end

#pragma mark - The offer on the feed

@implementation SovKeepPill
- (instancetype)initWithText:(NSString *)text {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;     // the feed is always dark
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.title = text;
    c.titleLineBreakMode = NSLineBreakByTruncatingMiddle;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
        NSMutableDictionary *a = [in mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        return a;
    };
    c.image = [UIImage systemImageNamed:@"arrow.uturn.backward"];
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleSubheadline scale:UIImageSymbolScaleMedium];
    c.imagePadding = 7;
    c.baseForegroundColor = UIColor.whiteColor;
    c.contentInsets = NSDirectionalEdgeInsetsMake(11, 13, 11, 15);
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.background.visualEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
    c.background.backgroundInsets = NSDirectionalEdgeInsetsMake(5, 0, 5, 0);     // 34 pt to look at, 44 to touch
    self.configuration = c;
    self.titleLabel.numberOfLines = 1;
    [self.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    self.accessibilityLabel = text;
    self.accessibilityHint = @"Plays the video you were watching before TikTok refreshed your feed";
    return self;
}
@end

#pragma mark - A reminder whose time has come

@implementation SovKeepCard

static UILabel *sovLine(NSString *text, UIFontTextStyle style, UIColor *color, NSInteger lines) {
    UILabel *l = [UILabel new];
    l.font = [UIFont preferredFontForTextStyle:style];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = lines;
    l.text = text;
    return l;
}
static UIButton *sovTap(NSString *title, BOOL strong, void (^tap)(void)) {
    UIButtonConfiguration *c = strong ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
        NSMutableDictionary *a = [in mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        return a;
    };
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { tap(); }]];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return b;
}

- (instancetype)initWithVideos:(NSArray<SovKept *> *)videos {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    self.backgroundColor = UIColor.tertiarySystemBackgroundColor;      // solid: it lies on a video
    self.layer.cornerRadius = 20;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.shadowOpacity = 0.35;
    self.layer.shadowRadius = 16;
    self.layer.shadowOffset = CGSizeMake(0, 4);
    BOOL one = videos.count == 1;
    __weak SovKeepCard *weak = self;

    UIImageView *bell = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bell.fill"]];
    bell.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
    bell.tintColor = UIColor.secondaryLabelColor;
    [bell setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *a) { if (weak.onClose) weak.onClose(); }]];
    [close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote]] forState:UIControlStateNormal];
    close.tintColor = UIColor.secondaryLabelColor;
    close.accessibilityLabel = @"Not now";
    close.accessibilityHint = @"The video stays in your reminders";
    [close.widthAnchor constraintEqualToConstant:44].active = [close.heightAnchor constraintEqualToConstant:44].active = YES;
    UILabel *title = sovLine(one ? @"You wanted to watch this video" : [NSString stringWithFormat:@"You wanted to watch these %lu videos", (unsigned long)videos.count], UIFontTextStyleFootnote, UIColor.secondaryLabelColor, 0);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[bell, title, close]];
    head.spacing = 6;
    head.alignment = UIStackViewAlignmentCenter;

    NSMutableArray *names = [NSMutableArray array];
    for (SovKept *v in videos) {
        NSString *n = v.handle ? [@"@" stringByAppendingString:v.handle] : v.name;
        if (n && ![names containsObject:n]) [names addObject:n];
    }
    NSString *who = names.count > 3 ? [NSString stringWithFormat:@"%@, %@ and %lu more", names[0], names[1], (unsigned long)names.count - 2]
        : names.count > 1 ? [NSString stringWithFormat:@"%@ and %@", [[names subarrayWithRange:NSMakeRange(0, names.count - 1)] componentsJoinedByString:@", "], names.lastObject] : names.firstObject ?: @"Unknown creator";
    UILabel *name = sovLine(nil, UIFontTextStyleHeadline, UIColor.labelColor, 2);
    name.attributedText = sovWhole(who);
    NSMutableArray *words = [NSMutableArray arrayWithObject:name];
    NSString *caption = one ? [videos[0].caption stringByReplacingOccurrencesOfString:@"\n" withString:@" "] : nil;
    if (caption) [words addObject:sovLine(caption, UIFontTextStyleSubheadline, UIColor.labelColor, 2)];
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:words];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;

    UIStackView *taps = [[UIStackView alloc] initWithArrangedSubviews:@[
        sovTap(one ? @"Play" : @"Play all", YES, ^{ if (weak.onPlay) weak.onPlay(); }),
        sovTap(one ? @"In an hour" : @"Show the list", NO, ^{ if (weak.onOther) weak.onOther(); })]];
    taps.spacing = 10;
    taps.distribution = UIStackViewDistributionFillEqually;
    if (UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory)) taps.axis = UILayoutConstraintAxisVertical;

    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[head, text, taps]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 12;
    [all setCustomSpacing:0 afterView:head];
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:self.topAnchor constant:2], [all.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16],
        [all.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16], [all.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [close.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4]]];
    return self;
}
- (BOOL)accessibilityPerformEscape { if (self.onClose) self.onClose(); return YES; }
@end

#pragma mark - A time of your own

@implementation SovKeepPicker {
    UIDatePicker *_picker;
    NSDate *_start, *_earliest;
    void (^_done)(NSDate *);
}

+ (UIViewController *)sheetAt:(NSDate *)start from:(NSDate *)earliest then:(void (^)(NSDate *))done {
    SovKeepPicker *p = [self new];
    p->_start = start; p->_earliest = earliest; p->_done = [done copy];
    UINavigationController *nav = sovNav(p);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    sovHalfSheet(nav);          // nearly solid, or the video shows through the numbers
    return nav;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Remind me";
    self.view.backgroundColor = UIColor.clearColor;
    __weak SovKeepPicker *weak = self;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel primaryAction:
        [UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    _picker = [UIDatePicker new];
    _picker.datePickerMode = UIDatePickerModeDateAndTime;
    _picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    _picker.minimumDate = [_earliest dateByAddingTimeInterval:60];
    _picker.maximumDate = [_earliest dateByAddingTimeInterval:366 * 86400.0];
    _picker.minuteInterval = 5;
    _picker.date = _start;
    UIButton *set = sovTap(@"Set the reminder", YES, ^{ [weak p_set]; });
    for (UIView *v in @[_picker, set]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *in = self.view.safeAreaLayoutGuide, *side = self.view.readableContentGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_picker.topAnchor constraintEqualToAnchor:in.topAnchor constant:4], [_picker.centerXAnchor constraintEqualToAnchor:in.centerXAnchor],
        [_picker.widthAnchor constraintLessThanOrEqualToAnchor:in.widthAnchor],
        [set.topAnchor constraintEqualToAnchor:_picker.bottomAnchor constant:12],
        [set.leadingAnchor constraintEqualToAnchor:side.leadingAnchor], [set.trailingAnchor constraintEqualToAnchor:side.trailingAnchor]]];
}
- (void)p_set {
    NSDate *d = _picker.date;
    void (^done)(NSDate *) = _done;
    [self dismissViewControllerAnimated:YES completion:^{ done(d); }];
}
@end
