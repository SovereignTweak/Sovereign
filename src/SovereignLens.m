#import "SovereignMeet.h"
#import "SovereignCalm.h"
#import "SovereignNews.h"
#import "SovereignPack.h"
#import "SovereignLens.h"
#import "SovereignCopies.h"
#import "SovereignCore.h"
#import "SovereignGuard.h"
#import "SovereignManager.h"
#import "SovereignSession.h"
#import "Settings/SovHomeScreen.h"
#import <objc/message.h>

static NSString *const kHub = @"sov_hub";
static NSString *const kBadge = @"sov_hubBadge";
static NSString *const kGuess = @"sov_hubGuess";
static NSString *const kRight = @"sov_hubRight";
static NSString *const kY = @"sov_hubY";
static const CGFloat kDefaultY = 152;

#pragma mark - Words

static NSString *sovCount(long long n) {
    return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle];
}

static NSString *sovDay(NSDate *d) {
    return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterLongStyle timeStyle:NSDateFormatterNoStyle];
}

static NSString *sovCountry(NSString *code) {
    if (!code.length) return nil;
    return [NSLocale.currentLocale displayNameForKey:NSLocaleCountryCode value:code.uppercaseString] ?: code;
}

static NSDate *sovDate(id seconds) {
    double s = [seconds isKindOfClass:[NSNumber class]] || [seconds isKindOfClass:[NSString class]] ? [seconds doubleValue] : 0;
    return s > 0 ? [NSDate dateWithTimeIntervalSince1970:s] : nil;
}

// Server text can carry markup.
static NSString *sovClean(NSString *s) {
    if (!s) return nil;
    s = [s stringByReplacingOccurrencesOfString:@"<[^>]+>" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length ? s : nil;
}

static NSArray *sovList(id obj, NSString *key) {
    id v = sovValue(obj, key);
    return [v isKindOfClass:[NSArray class]] ? v : @[];
}

#pragma mark - Receipts

static NSString *const kSame = @"TikTok treats this as the same video as";
static NSString *sovWhere(SovereignBoost *b) { return sovCountry(b.region) ?: @"TikTok doesn\u2019t say"; }

@interface SovereignReceipts ()
@property (nonatomic, readwrite) SovSignal signals;
@property (nonatomic, readwrite, copy) NSString *headline, *byline, *link;
@property (nonatomic, readwrite, copy) NSArray *evidence, *boosts, *tiktokSays, *facts, *guess;
@property (nonatomic, readwrite, copy) NSArray *made;
@property (nonatomic, readwrite) long long views;
@property (nonatomic, readwrite, strong) NSDate *now;
@end

@implementation SovereignReceipts

// What TikTok's own "Why this video" sheet is built from (-[AWEAwemeModel
// recReason]), the tag version of it, and the reasons given to new accounts.
static NSArray<NSString *> *sovTikTokSays(id model) {
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    void (^add)(NSString *) = ^(NSString *s) { s = sovClean(s); if (s) [out addObject:s]; };
    id why = sovValue(model, @"recReason");
    for (id entry in sovList(why, @"recReasons")) add(sovString(entry, @"desc"));
    if (!out.count) {
        add(sovString(why, @"recBody"));
        add(sovString(why, @"recSubBody"));
    }
    add(sovString(sovValue(model, @"recReasonTag"), @"desc"));
    for (id entry in sovList(sovValue(model, @"recommendReasonStruct"), @"recommendedReasonEntryList")) {
        add(sovString(entry, @"text") ?: sovString(entry, @"detail"));
    }
    return out.array;
}

// TikTok scores every video for you before it sends it, and the scores come along:
// AWEVideoMetaModel.json {rec_staytime, rec_finish, ...}, numbers as text. On all 13
// videos of the first map. rec_staytime is in seconds: as tenths it would contradict
// rec_finish. The second copy, preloadModel.predictConfigStr, also has share_in.
static double sovScore(id model, NSString *key, NSString *second) {   // -1: not given
    id v = [sovValue(sovValue(sovValue(model, @"video"), @"meta"), @"json") isKindOfClass:[NSDictionary class]] && key ? sovValue(sovValue(sovValue(model, @"video"), @"meta"), @"json")[key] : nil;
    if (!v) {
        NSData *d = [sovString(sovValue(model, @"preloadModel"), @"predictConfigStr") dataUsingEncoding:NSUTF8StringEncoding];
        id all = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        v = [all isKindOfClass:[NSDictionary class]] ? all[second] : nil;
    }
    BOOL number = [v isKindOfClass:[NSNumber class]] || ([v isKindOfClass:[NSString class]] && [v length]);
    double x = number ? [v doubleValue] : -1;
    return isfinite(x) && x >= 0 ? x : -1;
}
static NSString *sovLength(double seconds) {
    long s = lround(seconds);
    return s < 60 ? [NSString stringWithFormat:@"%ld s", s] : s % 60 ? [NSString stringWithFormat:@"%ld min %ld s", s / 60, s % 60] : [NSString stringWithFormat:@"%ld min", s / 60];
}
static NSString *sovChance(double p) {
    p = MIN(p, 1) * 100;
    return p < 0.1 ? @"Under 0.1%" : [NSString stringWithFormat:p < 9.95 ? @"%.1f%%" : @"%.0f%%", p];
}
static NSArray *sovGuess(id model) {
    NSMutableArray *out = [NSMutableArray array];
    double stay = sovScore(model, @"rec_staytime", @"staytime_ds");
    if (stay > 0) {
        id ms = sovValue(sovValue(model, @"video"), @"duration");
        double length = [ms respondsToSelector:@selector(doubleValue)] ? [ms doubleValue] / 1000 : 0;
        [out addObject:@[@"You\u2019ll watch for", length >= 1 ? [NSString stringWithFormat:@"%@ of %@", sovLength(stay), sovLength(length)] : sovLength(stay)]];
    }
    void (^chance)(NSString *, NSString *, NSString *) = ^(NSString *label, NSString *key, NSString *second) {
        double p = sovScore(model, key, second);
        if (p >= 0) [out addObject:@[label, sovChance(p)]];
    };
    chance(@"You\u2019ll watch to the end", @"rec_finish", @"finish");
    chance(@"You\u2019ll skip it", @"rec_skip", @"skip");
    chance(@"You\u2019ll open the comments", @"rec_click_comment_model_score", @"click_comment");
    chance(@"You\u2019ll like it", @"rec_like_model_score", @"like");
    chance(@"You\u2019ll send it to someone", nil, @"share_in");
    chance(@"You\u2019ll follow the creator", @"rec_follow", @"follow");
    return out;
}

+ (double)expectedStayForModel:(id)model { return sovScore(model, @"rec_staytime", @"staytime_ds"); }
+ (NSArray<NSString *> *)topicsForModel:(id)model {
    NSMutableArray *topics = [NSMutableArray array];
    for (id t in sovList(sovValue(model, @"video"), @"interestSelectionTags")) if ([t isKindOfClass:[NSString class]] && sovClean(t)) [topics addObject:sovClean(t)];
    return topics;
}
+ (NSString *)shortGuessForModel:(id)model {
    double stay = [self expectedStayForModel:model];
    return stay > 0 ? sovLength(stay) : nil;
}

+ (instancetype)receiptsForModel:(id)model now:(NSDate *)now {
    if (!model) return nil;
    SovereignReceipts *r = [self new];
    SovereignVerdict *verdict = [SovereignVerdict verdictForModel:model];
    r.signals = verdict.signals;
    r.headline = (verdict.signals & ~SovSignalLive) ? verdict.headline : @"This video doesn\u2019t seem to be selling anything";

    r.evidence = verdict.reasons;
    r.boosts = verdict.boosts;
    r.now = now;

    id plays = sovValue(sovValue(model, @"statistics"), @"playCount");
    r.views = [plays respondsToSelector:@selector(longLongValue)] ? [plays longLongValue] : -1;
    r.tiktokSays = sovTikTokSays(model);
    r.guess = sovGuess(model);

    NSDate *posted = sovDate(sovValue(model, @"createTime"));
    NSString *ago = nil;
    if (posted) {
        NSRelativeDateTimeFormatter *f = [NSRelativeDateTimeFormatter new];
        ago = [f localizedStringForDate:posted relativeToDate:now];
    }
    id author = sovValue(model, @"author");
    NSString *handle = sovString(author, @"customID");
    NSString *who = handle ? [@"@" stringByAppendingString:handle] : sovString(author, @"nickname");
    r.byline = who && ago ? [NSString stringWithFormat:@"%@, posted %@", who, ago]
             : who ?: (ago ? [@"Posted " stringByAppendingString:ago] : nil);
    NSString *itemID = sovString(model, @"itemID");
    if (handle && itemID) r.link = [NSString stringWithFormat:@"https://www.tiktok.com/@%@/video/%@", handle, itemID];

    NSMutableArray *facts = [NSMutableArray array];
    if (posted) [facts addObject:@[@"Posted", sovDay(posted)]];
    NSString *from = sovCountry(sovString(model, @"region"));
    if (from) [facts addObject:@[@"Posted from", from]];
    if (r.views >= 0) [facts addObject:@[@"Views", sovCount(r.views)]];
    id ever = sovValue(model, @"hasEverAdvertised");
    if ([ever isKindOfClass:[NSNumber class]]) [facts addObject:@[@"Has been used as an ad", [ever boolValue] ? @"Yes" : @"No"]];
    NSArray *topics = [self topicsForModel:model];
    if (topics.count) [facts addObject:@[topics.count > 1 ? @"Topics" : @"Topic", [topics componentsJoinedByString:@", "]]];
    r.facts = facts;
    r.copies = [SovereignCopies copiesOf:model seen:@[] now:now];
    r.made = [SovereignCopies howItWasMade:model];
    return r;
}

- (NSString *)noSign {
    return @"TikTok doesn\u2019t call this an ad, it has no paid label or Shop product, and the caption doesn\u2019t sound like it\u2019s selling something.";
}

- (NSString *)text {
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithObject:self.headline ?: @""];
    if (self.byline) [out addObject:self.byline];
    if (self.link) [out addObject:self.link];
    void (^part)(NSString *, NSArray<NSString *> *) = ^(NSString *title, NSArray<NSString *> *lines) {
        if (lines.count) [out addObject:[NSString stringWithFormat:@"\n%@\n%@", title, [lines componentsJoinedByString:@"\n"]]];
    };
    NSMutableArray *boosts = [NSMutableArray array];
    for (SovereignBoost *b in self.boosts) {
        NSString *line = [sovWhere(b) stringByAppendingString:b.target > 0 ? [NSString stringWithFormat:@": target %@ views", sovCount(b.target)] : @": no target given"];
        if (b.ends) line = [line stringByAppendingFormat:@", %@ %@", [b.ends compare:self.now] == NSOrderedDescending ? @"runs until" : @"ended", sovDay(b.ends)];
        [boosts addObject:line];
    }
    part(@"Is this an ad?", self.evidence.count ? self.evidence : @[[self noSign]]);
    part(@"TikTok\u2019s boost record", boosts);
    part(@"Why TikTok says it showed you this video", self.tiktokSays);
    NSMutableArray *guess = [NSMutableArray array];
    for (NSArray *g in self.guess) [guess addObject:[NSString stringWithFormat:@"%@: %@", g[0], g[1]]];
    part(@"TikTok\u2019s guess about you", guess);
    NSArray *(^lines)(NSArray *) = ^(NSArray *rows) {
        NSMutableArray *lines = [NSMutableArray array];
        for (NSArray *f in rows) [lines addObject:[NSString stringWithFormat:@"%@: %@", f[0], f[1]]];
        return lines;
    };
    part(kSame, lines(self.copies));
    part(@"About the video", lines(self.facts));
    part(@"How it was made", lines(self.made));
    return [out componentsJoinedByString:@"\n"];
}

@end

#pragma mark - The sheet

static UIColor *sovTint(SovSignal s) {
    if (s & ~SovSignalNeutral) return UIColor.systemOrangeColor;
    return s & SovSignalHeated ? UIColor.systemPinkColor : UIColor.secondaryLabelColor;
}
static NSString *sovSymbol(SovSignal s) {
    if (s & ~SovSignalNeutral) return @"dollarsign.circle.fill";
    return s & SovSignalHeated ? @"flame.fill" : @"checkmark.circle";
}

// The system draws a half-height sheet as glass. Over a bright video small text on
// it cannot be read, so ours are dark, like the feed, and nearly solid.
void sovHalfSheet(UIViewController *vc) {
    vc.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    SEL background = NSSelectorFromString(@"setBackgroundEffect:");   // iOS 26, not in the 16.5 SDK
    UISheetPresentationController *sheet = vc.sheetPresentationController;
    if ([sheet respondsToSelector:background]) {
        ((void (*)(id, SEL, id))objc_msgSend)(sheet, background, [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]);
    }
    // On the phone the bar of such a sheet has no background, and a list runs through its title.
    if (![vc isKindOfClass:[UINavigationController class]]) return;
    UINavigationBar *bar = ((UINavigationController *)vc).navigationBar;
    UINavigationBarAppearance *solid = [UINavigationBarAppearance new];
    [solid configureWithOpaqueBackground];
    solid.backgroundColor = [UIColor colorWithWhite:0.115 alpha:1];
    solid.shadowColor = nil;
    solid.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
    bar.standardAppearance = bar.compactAppearance = bar.scrollEdgeAppearance = solid;
}

NSAttributedString *sovWhole(NSString *text) {
    if (!text) return nil;
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.hyphenationFactor = 0;
    if ([p respondsToSelector:@selector(setUsesDefaultHyphenation:)]) p.usesDefaultHyphenation = NO;
    p.lineBreakMode = NSLineBreakByWordWrapping;
    return [[NSAttributedString alloc] initWithString:text attributes:@{NSParagraphStyleAttributeName: p}];
}

// "1,431,208 of 2,000,000 views" over a bar.
@interface SovProgressCell : UITableViewCell
- (void)setViews:(long long)views target:(long long)target;
@end
@implementation SovProgressCell {
    UILabel *_count, *_share;
    UIProgressView *_bar;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    _count = [UILabel new];
    _count.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _share = [UILabel new];
    _share.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _share.textColor = UIColor.secondaryLabelColor;
    for (UILabel *l in @[_count, _share]) { l.numberOfLines = 0; l.adjustsFontForContentSizeCategory = YES; }
    _bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _bar.progressTintColor = UIColor.systemPinkColor;
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[_count, _bar, _share]];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 8;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:s];
    UILayoutGuide *m = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
        [s.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14],
    ]];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.isAccessibilityElement = YES;
    return self;
}
- (void)setViews:(long long)views target:(long long)target {
    double share = (double)views / target;
    _count.text = [NSString stringWithFormat:@"%@ of %@ views", sovCount(views), sovCount(target)];
    _share.text = [NSString stringWithFormat:@"%@ of TikTok\u2019s target", [NSNumberFormatter localizedStringFromNumber:@(share) numberStyle:NSNumberFormatterPercentStyle]];
    _bar.progress = MIN(1, share);
    self.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", _count.text, _share.text];
}
@end

@interface SovereignAboutViewController ()
@property (nonatomic, strong) SovereignReceipts *receipts;
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;   // title, rows, footer
@end

@implementation SovereignAboutViewController

+ (UIViewController *)sheetForModel:(id)model {
    SovereignAboutViewController *vc = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.receipts = [SovereignReceipts receiptsForModel:model now:[NSDate date]];
    // The history answers a moment later.
    __weak SovereignAboutViewController *me = vc;
    [SovereignCopies seenCopiesOf:model then:^(NSArray<SovJournalEntry *> *seen) {
        if (!seen.count) return;
        me.receipts.copies = [SovereignCopies copiesOf:model seen:seen now:me.receipts.now];
        me.sections = [me build];
        if (me.isViewLoaded) [me.tableView reloadData];
    }];
    UINavigationController *nav = sovNav(vc);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = YES;
    sovHalfSheet(nav);
    return nav;
}

// A row is: an NSString (a sentence), @[label, value], @[label, value,
// SovJournalEntry] (a tap plays it), or a SovereignBoost (the progress bar).
- (NSArray<NSDictionary *> *)build {
    SovereignReceipts *r = self.receipts;
    if (!r) return @[];
    // Only what there is. A list of things TikTok did not send says nothing.
    NSMutableArray *out = [NSMutableArray array];
    [out addObject:r.evidence.count ? @{@"title": @"Is this an ad?", @"rows": r.evidence} : @{@"title": @"", @"rows": @[[r noSign]]}];
    if (r.copies.count) [out addObject:@{@"title": kSame, @"rows": r.copies,
        @"footer": @"TikTok decides which posts are the same video, and it can be wrong. Older posts may have been deleted by now."}];
    if (r.guess.count) [out addObject:@{@"title": @"TikTok\u2019s guess about you", @"rows": r.guess,
        @"footer": @"TikTok guesses these things before it shows you a video. It doesn\u2019t say how it comes up with them."}];
    for (SovereignBoost *b in r.boosts) {
        NSMutableArray *rows = [NSMutableArray array];
        if (b.target > 0 && r.views >= 0) [rows addObject:b];
        else if (b.target > 0) [rows addObject:@[@"Target", [sovCount(b.target) stringByAppendingString:@" views"]]];
        [rows addObject:@[@"Region", sovWhere(b)]];
        if (b.ends) [rows addObject:@[[b.ends compare:r.now] == NSOrderedDescending ? @"Boosted until" : @"Ended", sovDay(b.ends)]];
        [out addObject:@{@"title": b == r.boosts.firstObject ? @"Boosted by TikTok" : @"", @"rows": rows,
                         @"footer": b == r.boosts.lastObject ? @"TikTok staff can pick a video and decide how many views it should get. The view count is worldwide, but the target is just for the region." : @""}];
    }
    if (r.tiktokSays.count) [out addObject:@{@"title": @"Why TikTok says it showed you this video", @"rows": r.tiktokSays}];
    if (r.facts.count) [out addObject:@{@"title": @"About the video", @"rows": r.facts}];
    if (r.made.count) [out addObject:@{@"title": @"How it was made", @"rows": r.made,
        @"footer": @"What TikTok recorded when it was posted. Editing done in other apps doesn\u2019t show up here."}];
    return out;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"About this video";
    self.sections = [self build];
    // Without a header view a grouped table starts with a blank band.
    self.tableView.tableHeaderView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, CGFLOAT_MIN)];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"text"];
    [self.tableView registerClass:[SovProgressCell class] forCellReuseIdentifier:@"progress"];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    if (self.receipts) [self showCopied:NO];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)showCopied:(BOOL)copied {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:copied ? @"checkmark" : @"doc.on.doc"]
                                                             style:UIBarButtonItemStylePlain target:self action:@selector(copyReceipts)];
    item.accessibilityLabel = copied ? @"Copied" : @"Copy";
    self.navigationItem.leftBarButtonItem = item;
}

- (void)copyReceipts {
    UIPasteboard.generalPasteboard.string = [self.receipts text];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Copied");
    [self showCopied:YES];
    __weak SovereignAboutViewController *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me showCopied:NO]; });
}

// Section 0 is the verdict.
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1 + (NSInteger)self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? 1 : (NSInteger)[self.sections[s - 1][@"rows"] count];
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    NSString *title = s == 0 ? nil : self.sections[s - 1][@"title"];
    return title.length ? title : nil;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return s == 0 ? CGFLOAT_MIN : UITableViewAutomaticDimension; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    NSString *footer = s == 0 ? nil : self.sections[s - 1][@"footer"];
    return footer.length ? footer : nil;
}

- (SovJournalEntry *)opens:(NSIndexPath *)path {
    id row = path.section == 0 ? nil : self.sections[path.section - 1][@"rows"][path.row];
    return [row isKindOfClass:[NSArray class]] && [row count] > 2 ? row[2] : nil;
}
- (BOOL)tableView:(UITableView *)t shouldHighlightRowAtIndexPath:(NSIndexPath *)path { return [self opens:path] != nil; }
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)path {
    [t deselectRowAtIndexPath:path animated:YES];
    SovJournalEntry *e = [self opens:path];
    if (e) [SovJournalKeeper open:e from:self];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    id row = path.section == 0 ? nil : self.sections[path.section - 1][@"rows"][path.row];
    if ([row isKindOfClass:[SovereignBoost class]]) {
        SovProgressCell *cell = [t dequeueReusableCellWithIdentifier:@"progress" forIndexPath:path];
        [cell setViews:self.receipts.views target:((SovereignBoost *)row).target];
        return cell;
    }
    UITableViewCell *cell = [t dequeueReusableCellWithIdentifier:@"text" forIndexPath:path];
    UIListContentConfiguration *c;
    if (!row) {
        c = UIListContentConfiguration.subtitleCellConfiguration;
        c.attributedText = sovWhole(self.receipts.headline ?: @"No video on screen");
        c.secondaryAttributedText = sovWhole(self.receipts.byline);
        UIFont *title = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
        c.textProperties.font = [UIFont fontWithDescriptor:[title.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] size:0];
        c.secondaryTextProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        c.secondaryTextProperties.color = UIColor.secondaryLabelColor;
        c.textToSecondaryTextVerticalPadding = 2;
        c.image = [UIImage systemImageNamed:self.receipts ? sovSymbol(self.receipts.signals) : @"video.slash"];
        c.imageProperties.tintColor = sovTint(self.receipts.signals);
        c.imageProperties.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle1];
        c.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 4, 0, 4);
        cell.backgroundConfiguration = UIBackgroundConfiguration.clearConfiguration;
        cell.accessibilityTraits = UIAccessibilityTraitHeader;
    } else {
        if ([row isKindOfClass:[NSArray class]]) {
            c = UIListContentConfiguration.valueCellConfiguration;
            c.text = row[0];
            c.secondaryText = row[1];
        } else {
            c = UIListContentConfiguration.cellConfiguration;
            c.text = row;
        }
        cell.backgroundConfiguration = UIBackgroundConfiguration.listGroupedCellConfiguration;
        cell.accessibilityTraits = UIAccessibilityTraitNone;
    }
    BOOL opens = [self opens:path] != nil;
    cell.accessoryType = opens ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.accessibilityHint = opens ? @"Plays the video in TikTok" : nil;
    if (opens) cell.accessibilityTraits = UIAccessibilityTraitButton;
    cell.contentConfiguration = c;
    return cell;
}

@end

#pragma mark - The button

CGRect SovLensFrame(CGSize size, UIEdgeInsets safe, BOOL right, CGFloat y, NSArray<NSValue *> *taken) {
    const CGFloat side = 44, margin = 12, gap = 8;
    const CGFloat tabs = 52, tabBar = 49, caption = 240, rail = 420;
    CGFloat low = safe.top + tabs;
    CGFloat high = MAX(low, size.height - safe.bottom - tabBar - (right ? rail : caption) - side);
    CGRect f = CGRectMake(right ? size.width - margin - side : margin, 0, side, side);
    f.origin.y = MIN(MAX(safe.top + y, low), high);
    // Step below whatever is in the way; if that runs out of room, step above it.
    for (NSUInteger pass = 0; pass < 2; pass++) {
        for (NSValue *v in taken) {
            CGRect t = v.CGRectValue;
            if (!CGRectIntersectsRect(CGRectInset(f, 0, -gap + 1), t)) continue;
            CGFloat below = CGRectGetMaxY(t) + gap;
            f.origin.y = below <= high ? below : MAX(low, CGRectGetMinY(t) - gap - side);
        }
    }
    return f;
}

// Not in the 16.5 SDK. Opens the menu of a button whose menu is its main action.
@interface UIControl (SovPrimaryAction)
- (void)performPrimaryAction;   // iOS 17.4
@end
static BOOL sovCanOpenMenus(void) {
    return [UIButton instancesRespondToSelector:@selector(performPrimaryAction)];
}

@interface SovMenuButton : UIButton
@property (nonatomic, copy) void (^onMenu)(BOOL open);
@end
@implementation SovMenuButton
- (void)contextMenuInteraction:(UIContextMenuInteraction *)i willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)c animator:(id<UIContextMenuInteractionAnimating>)a {
    [super contextMenuInteraction:i willDisplayMenuForConfiguration:c animator:a];
    if (self.onMenu) self.onMenu(YES);
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)i willEndForConfiguration:(UIContextMenuConfiguration *)c animator:(id<UIContextMenuInteractionAnimating>)a {
    [super contextMenuInteraction:i willEndForConfiguration:c animator:a];
    if (self.onMenu) self.onMenu(NO);
}
@end

// 44 pt to touch, 32 pt to look at. A tap opens the menu; a drag, or a press and
// then a drag, moves it.
@interface SovHubView : UIView
@property (nonatomic, strong) SovMenuButton *button;
@property (nonatomic, strong) UIView *disc;
@property (nonatomic, strong) UIImageView *glyph, *badge;
@property (nonatomic, strong) UILabel *guess;
@property (nonatomic, assign) BOOL lit;
@property (nonatomic, copy) void (^onActivate)(void);
@end

@implementation SovHubView
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _disc = [[UIView alloc] initWithFrame:CGRectMake(6, 6, 32, 32)];
    _disc.layer.cornerRadius = 16;
    _disc.userInteractionEnabled = NO;
    [self addSubview:_disc];

    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"crown.fill" withConfiguration:size]];
    _glyph.frame = _disc.bounds;
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = UIColor.whiteColor;
    _glyph.layer.shadowColor = UIColor.blackColor.CGColor;
    _glyph.layer.shadowOpacity = 0.35;
    _glyph.layer.shadowRadius = 2;
    _glyph.layer.shadowOffset = CGSizeZero;
    [_disc addSubview:_glyph];

    _button = [SovMenuButton buttonWithType:UIButtonTypeCustom];
    _button.frame = self.bounds;
    _button.showsMenuAsPrimaryAction = YES;
    [self addSubview:_button];

    _badge = [[UIImageView alloc] initWithFrame:CGRectMake(26, 3, 15, 15)];
    _badge.contentMode = UIViewContentModeCenter;
    _badge.tintColor = UIColor.whiteColor;
    _badge.layer.cornerRadius = 7.5;
    _badge.hidden = YES;
    [self addSubview:_badge];

    _guess = [[UILabel alloc] initWithFrame:CGRectMake(-14, 39, 72, 14)];
    _guess.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightSemibold];
    _guess.textAlignment = NSTextAlignmentCenter;
    _guess.textColor = UIColor.whiteColor;
    _guess.adjustsFontSizeToFitWidth = YES;
    _guess.layer.shadowColor = UIColor.blackColor.CGColor;
    _guess.layer.shadowOpacity = 0.6;
    _guess.layer.shadowRadius = 2;
    _guess.layer.shadowOffset = CGSizeZero;
    [self addSubview:_guess];

    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Sovereign";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.lit = YES;
    return self;
}
- (void)setLit:(BOOL)lit {
    _lit = lit;
    BOOL strong = UIAccessibilityDarkerSystemColorsEnabled() || UIAccessibilityIsVoiceOverRunning();
    _disc.backgroundColor = [UIColor colorWithWhite:0 alpha:lit ? 0.45 : 0.15];
    _glyph.alpha = lit ? 1 : strong ? 0.85 : 0.5;
    _guess.alpha = lit ? 1 : strong ? 0.9 : 0.7;
}
- (void)setSignals:(SovSignal)s headline:(NSString *)headline {
    s &= ~SovSignalLive;                       // you can see that it is a LIVE
    self.badge.hidden = s == 0;
    self.accessibilityValue = s ? headline : nil;
    if (!s) return;
    BOOL boosted = !(s & ~SovSignalNeutral);   // selling matters more when both apply
    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightBold];
    self.badge.image = [UIImage systemImageNamed:boosted ? @"flame.fill" : @"dollarsign" withConfiguration:size];
    self.badge.backgroundColor = boosted ? UIColor.systemPinkColor : UIColor.systemOrangeColor;
}
// A newer Sovereign or an announcement, on videos that have nothing to say themselves.
- (void)setNews:(SovereignNews *)news {
    if (!news.unseen || !self.badge.hidden) return;
    self.badge.hidden = NO;
    self.badge.image = [UIImage systemImageNamed:news.announcement ? @"exclamationmark" : @"arrow.down" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightBold]];
    self.badge.backgroundColor = UIColor.systemBlueColor;
    self.accessibilityValue = news.announcement.title ?: @"A new version is out";
}
// Something looks or sounds different on purpose: whoever wonders finds out here.
- (void)setOdd:(BOOL)odd {
    if (!odd || !self.badge.hidden) return;
    self.badge.hidden = NO;
    self.badge.image = [UIImage systemImageNamed:@"moon.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightBold]];
    self.badge.backgroundColor = UIColor.systemIndigoColor;
    self.accessibilityValue = @"Your feed looks or sounds different on purpose";
}
// Where the menu can be opened from code, this view keeps the touches, so that a
// press can start a drag instead of opening the menu.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v && sovCanOpenMenus() ? self : v;
}
- (BOOL)accessibilityActivate {
    if (!sovCanOpenMenus()) return NO;
    if (self.onActivate) self.onActivate();
    return YES;
}
@end

@interface SovereignLens () <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic, weak) UIView *tabs;          // TikTok's top tabs
@property (nonatomic, strong) SovHubView *hub;
@property (nonatomic, assign) CGPoint grip;
@property (nonatomic, assign) BOOL tabsSeen, commentsUp, menuUp, dragging;
@property (nonatomic, assign) BOOL sawPlaying, paused, checking;
@end

@implementation SovereignLens

+ (instancetype)shared {
    static SovereignLens *l;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ l = [SovereignLens new]; });
    return l;
}

- (void)install {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud registerDefaults:@{kHub: @YES, kBadge: @YES, kGuess: @NO, kRight: @NO, kY: @(kDefaultY)}];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    // So the switches work while the feed is right behind the settings screen.
    [ud addObserver:self forKeyPath:kHub options:0 context:NULL];
    [ud addObserver:self forKeyPath:kBadge options:0 context:NULL];
    [ud addObserver:self forKeyPath:kGuess options:0 context:NULL];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:SovGuardChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:SovNewsNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sessionCovered) name:SovSessionCoverNotification object:nil];

    [SovereignHub addAction:@"About this video" symbol:@"info.circle" order:10 visible:nil handler:^(id model, UIViewController *from) {
        [from presentViewController:[SovereignAboutViewController sheetForModel:model] animated:YES completion:nil];
    }];
    [SovereignHub addAction:@"Settings" symbol:@"gearshape" order:90 visible:nil handler:^(id model, UIViewController *from) {
        [from presentViewController:sovNav([SovHomeScreen new]) animated:YES completion:nil];
    }];
    [ud addObserver:self forKeyPath:@"sov_news" options:0 context:NULL];
    [SovereignRegistry addSection:@"Sovereign crown" rows:@[
        @{@"key": kHub, @"title": @"Show the crown on For You",
          @"detail": @"The crown opens the Sovereign menu. You can drag it to either side of the screen."},
        @{@"key": kBadge, @"title": @"Mark videos that sell something", @"detail": @"Puts a small badge on the crown when the video you\u2019re watching is selling something."},
        @{@"key": kGuess, @"title": @"Show how long TikTok expects you to stay", @"detail": @"Shows how many seconds TikTok expects you to watch, under the crown. You\u2019ll find more in About this video."},
        SovereignNews.rows[0],
        @{@"title": @"Put the crown back", @"detail": @"Moves the crown back to where it started.", @"style": @"plain",
          @"action": ^(UIViewController *from) {
              [[SovereignLens shared] resetPosition];
              UIAlertController *a = [UIAlertController alertControllerWithTitle:@"The crown is back at the top left" message:nil preferredStyle:UIAlertControllerStyleAlert];
              [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
              [from presentViewController:a animated:YES completion:nil];
          }},
    ]];
}

- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
}

#pragma mark Coming and going

- (void)feedAppeared:(UIViewController *)feed {
    // Following and Friends use the same controller class with another data source.
    Class forYou = NSClassFromString(@"AWEHotListDataController");
    if (forYou && [sovValue(feed, @"dataController") isKindOfClass:forYou]) [self attachTo:feed];
}

- (void)attachTo:(UIViewController *)feed {
    self.feed = feed;
    self.commentsUp = [self feedSays:@selector(isCommentPanelShowing)];
    [self refresh];
    [self wake];
}

- (void)shown:(NSNotification *)n {
    self.sawPlaying = self.paused = NO;
    self.commentsUp = [self feedSays:@selector(isCommentPanelShowing)];
    [self refresh];
    if (self.hub.lit) [self wake];   // left bright by a pause on the last video
}

- (BOOL)feedSays:(SEL)sel {   // a method that takes nothing and returns BOOL
    id feed = self.feed;
    return [feed respondsToSelector:sel] && ((BOOL (*)(id, SEL))objc_msgSend)(feed, sel);
}

- (void)refresh {
    UIViewController *feed = self.feed;
    UIView *host = feed.isViewLoaded ? feed.view : nil;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    if (!host.window || ![SovereignManager on:kHub]) {
        if (!host || ![SovereignManager on:kHub]) [self.hub removeFromSuperview];
        return;
    }
    if (!self.hub) [self makeHub];
    if (self.hub.superview != host) [host addSubview:self.hub];
    else if (host.subviews.lastObject != self.hub) [host bringSubviewToFront:self.hub];
    if (!self.dragging) [self place];

    self.tabs = sovValue([feed respondsToSelector:@selector(tabContainerController)] ? sovValue(feed, @"tabContainerController") : nil, @"tabControl");
    [self follow];

    SovereignVerdict *v = [SovereignManager on:kBadge] ? [SovereignVerdict verdictForModel:[self model]] : nil;
    [self.hub setSignals:v.signals headline:v.headline];
    [self.hub setNews:SovereignNews.shared];
    [self.hub setOdd:[SovereignCalm shared].rightNow.count > 0];
    self.hub.guess.text = [SovereignPack.shared left] ?: [SovereignManager on:kGuess] ? [SovereignReceipts shortGuessForModel:[self model]] : nil;
    if (self.hub.guess.text) self.hub.accessibilityValue = [NSString stringWithFormat:@"%@TikTok expects you to stay %@", self.hub.accessibilityValue ? [self.hub.accessibilityValue stringByAppendingString:@". "] : @"", self.hub.guess.text];
}

// TikTok hides its top tabs whenever the video should have the screen to itself.
// If they were never there to begin with (restricted accounts), ignore them.
- (void)follow {
    UIView *tabs = self.tabs;
    CGFloat a = tabs.hidden ? 0 : tabs.alpha;
    if (tabs && a > 0.5) self.tabsSeen = YES;
    if (!tabs || !self.tabsSeen) a = 1;
    // A session card covers the feed, and nothing in the menu should reach under it.
    if (self.commentsUp || [[SovereignSession shared] isHolding:self.feed]) a = 0;
    SovHubView *hub = self.hub;
    if (hub.alpha == a) return;
    hub.alpha = a;
    hub.userInteractionEnabled = a > 0.5;
    hub.accessibilityElementsHidden = a <= 0.5;
}

- (void)topTabsChanged:(UIView *)tabs {
    if (self.hub && tabs == self.tabs) [self follow];
}

- (void)commentsShowing:(BOOL)showing {
    self.commentsUp = showing;
    if (self.hub) [UIView animateWithDuration:0.2 animations:^{ [self follow]; }];
}

- (void)sessionCovered { [self commentsShowing:self.commentsUp]; }

#pragma mark Bright and quiet

- (void)light:(BOOL)on {
    if (self.hub.lit == on) return;
    [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.hub.lit = on; } completion:nil];
}
- (void)wake {
    [self light:YES];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rest) object:nil];
    [self performSelector:@selector(rest) withObject:nil afterDelay:2.5];
}
- (void)rest {
    if (!self.paused && !self.menuUp && !self.dragging) [self light:NO];
}

// Asked a moment later and at most once per moment: a looping video also reports
// a stop between two rounds.
- (void)playbackChanged {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self playbackChanged]; }); return; }
    if (self.checking || !self.hub.superview) return;
    self.checking = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.checking = NO;
        BOOL playing = [self feedSays:@selector(isPlaying)];
        if (playing) self.sawPlaying = YES;
        self.paused = !playing && self.sawPlaying;
        if (self.paused) [self light:YES]; else if (playing && self.hub.lit) [self wake];
    });
}

#pragma mark The menu

- (id)model {
    id feed = self.feed;
    id m = [feed respondsToSelector:@selector(currentAweme)] ? ((id (*)(id, SEL))objc_msgSend)(feed, @selector(currentAweme)) : nil;
    return m ?: [SovereignHub currentModel];
}

- (UIViewController *)presenter {
    UIViewController *vc = self.feed.viewIfLoaded.window.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
    return vc;
}

// What goes one step further in. A group with only one thing to show is not one.
static NSArray<NSArray *> *sovMenuGroups(void) {   // title, symbol, order, what is in it
    return @[
        // Seventeen entries were seen here on 2026-12-28. On top stays what people come for; what
        // is running at the moment ("Stop listening") is never inside anything.
        @[@"This video", @"play.rectangle", @30, @[@"About this video", @"What was said", @"Next part", @"Playback", @"Send and open", @"Copy the recipe", @"Report a missed ad"]],
        @[@"Stop scrolling", @"moon", @45, @[@"This is my last video", @"Keep scrolling after this video", @"Turn off my feed for today", @"Session"]],
        @[@"More", @"ellipsis.circle", @48, @[@"Listen", @"My people", @"Find a video", @"Open copied link", @"Pack for a flight", @"Stats"]],
    ];
}

- (UIMenu *)menu {
    __weak id model = [self model];
    __weak SovereignLens *me = self;
    NSMutableArray<NSArray *> *all = [NSMutableArray array];             // @[order, element]
    NSMutableDictionary<NSString *, NSMutableArray *> *inside = [NSMutableDictionary dictionary];
    for (NSDictionary *a in [SovereignHub actions]) {
        void (^handler)(id, UIViewController *) = a[@"handler"];
        NSArray *(^items)(id, UIViewController *(^)(void)) = a[@"items"];
        UIImage *image = [UIImage systemImageNamed:a[@"symbol"]];
        UIMenuElement *e = items ? [UIMenu menuWithTitle:a[@"title"] image:image identifier:nil options:0 children:items(model, ^{ return [me presenter]; })]
                                 : [UIAction actionWithTitle:a[@"title"] image:image identifier:nil handler:^(UIAction *x) {
            UIViewController *from = [me presenter];
            if (from) handler(model, from);
        }];
        NSString *group = nil;
        for (NSArray *g in sovMenuGroups()) if ([g[3] containsObject:a[@"title"]]) group = g[0];
        if (!group) { [all addObject:@[a[@"order"], e]]; continue; }
        if (!inside[group]) inside[group] = [NSMutableArray array];
        [inside[group] addObject:e];
    }
    for (NSArray *g in sovMenuGroups()) {
        NSArray *in = inside[g[0]];
        if (in.count) [all addObject:@[g[2], in.count == 1 ? in[0] : [UIMenu menuWithTitle:g[0] image:[UIImage systemImageNamed:g[1]] identifier:nil options:0 children:in]]];
    }
    [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *x, NSArray *y) { return [x[0] compare:y[0]]; }];
    NSMutableArray *video = [NSMutableArray array], *screens = [NSMutableArray array];   // with a line between them
    for (NSArray *x in all) [[x[0] integerValue] < 40 ? video : screens addObject:x[1]];
    SovereignVerdict *v = [SovereignVerdict verdictForModel:model];
    UIMenu *(^group)(NSArray *) = ^(NSArray *items) { return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:items]; };
    NSMutableArray *parts = [@[group(video), group(screens)] mutableCopy];
    NSArray *news = [self p_news];
    if (news.count) [parts insertObject:group(news) atIndex:SovereignNews.shared.unseen ? 0 : parts.count];      // on top the first time, then out of the way
    // Above everything else. The words are the heading of what can be done about it.
    NSMutableArray *odd = [NSMutableArray array];
    for (NSDictionary *d in [SovereignCalm shared].rightNow) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSArray *r in d[@"rows"]) { dispatch_block_t go = r[2]; [rows addObject:[UIAction actionWithTitle:r[0] image:[UIImage systemImageNamed:r[1]] identifier:nil handler:^(UIAction *a) { go(); }]]; }
        [odd addObject:[UIMenu menuWithTitle:d[@"title"] image:nil identifier:nil options:UIMenuOptionsDisplayInline children:rows]];
    }
    if ([SovereignMeet shared].askedLately) [odd addObject:group(@[[UIAction actionWithTitle:@"Stop asking me questions" image:[UIImage systemImageNamed:@"bubble.left.and.exclamationmark.bubble.right"] identifier:nil handler:^(UIAction *a) { [SovereignMeet stopAsking]; }]])];
    [parts insertObjects:odd atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, odd.count)]];
    return [UIMenu menuWithTitle:v.signals ? v.headline : @"" children:parts];
}

- (NSArray<UIMenuElement *> *)p_news {
    SovereignNews *n = SovereignNews.shared;
    NSMutableArray *all = [NSMutableArray array];
    if (![SovereignNews on]) return all;
    void (^add)(NSString *, NSString *, NSString *, dispatch_block_t) = ^(NSString *title, NSString *more, NSString *symbol, dispatch_block_t tapped) {
        UIAction *a = [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *x) { tapped(); }];
        a.subtitle = more;
        [all addObject:a];
    };
    SovAnnouncement *a = n.announcement;
    __weak SovereignLens *me = self;
    if (a) add(a.title, a.text.length > 90 ? @"Tap to read the announcement." : a.text, @"megaphone", ^{ UIViewController *from = [me presenter]; if (from) [n read:a from:from]; });
    if (n.newer) add([NSString stringWithFormat:@"Sovereign %@ is available", n.newer], n.line ?: @"You can download it from GitHub.", @"arrow.down.circle", ^{ [n open]; });
    return all;
}

- (void)openMenu {
    if (!sovCanOpenMenus() || !self.hub.window) return;
    self.hub.button.menu = [self menu];
    [self.hub.button performPrimaryAction];
}

- (void)makeHub {
    __weak SovereignLens *me = self;
    SovHubView *h = [[SovHubView alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
    h.onActivate = ^{ [me openMenu]; };
    h.button.onMenu = ^(BOOL open) {
        me.menuUp = open;
        if (!open) [SovereignNews.shared seen];
        [me wake];
    };
    // Before iOS 17.4 the button opens its own menu, filled in as it opens.
    h.button.menu = [UIMenu menuWithChildren:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) {
        done([me menu].children ?: @[]);
    }]]];
    if (sovCanOpenMenus()) {
        [h addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openMenu)]];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
        press.minimumPressDuration = 0.25;
        press.delegate = self;
        [h addGestureRecognizer:press];
    }
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    pan.delegate = self;
    [h addGestureRecognizer:pan];
    h.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:@"Move the crown to the other side" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
        NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
        [ud setBool:![ud boolForKey:kRight] forKey:kRight];
        [me place];
        return YES;
    }]];
    self.hub = h;
}

#pragma mark Moving it

// The other buttons Sovereign can put on the video, in window coordinates.
- (NSArray<NSValue *> *)takenIn:(CGSize)size top:(CGFloat)top right:(BOOL)right {
    NSMutableArray *out = [NSMutableArray array];
    if (right) {
        if ([SovereignManager on:@"sov_eyeButton"]) [out addObject:@(CGRectMake(size.width - 40, top + 50, 30, 30))];
        if ([SovereignManager on:@"sov_saveButton"]) [out addObject:@(CGRectMake(size.width - 40, top + 90, 30, 30))];
    }
    return out;
}

// Everything is measured from the window, because TikTok can end the feed's view
// at the tab bar. Ignores the offset while the view is being slid around.
static CGFloat sovTopOf(UIView *host) {
    CGFloat y = [host convertPoint:CGPointZero toView:nil].y;
    return y > 0 && y < 150 ? y : 0;
}

- (void)place {
    SovHubView *hub = self.hub;
    UIView *host = hub.superview;
    if (!host.window) return;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    BOOL right = [ud boolForKey:kRight];
    UIEdgeInsets safe = host.window.safeAreaInsets;
    CGSize size = CGSizeMake(host.bounds.size.width, host.window.bounds.size.height);
    CGRect f = SovLensFrame(size, safe, right, [ud doubleForKey:kY], [self takenIn:size top:safe.top right:right]);
    CGPoint c = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f) - sovTopOf(host));
    hub.autoresizingMask = UIViewAutoresizingFlexibleBottomMargin | (right ? UIViewAutoresizingFlexibleLeftMargin : UIViewAutoresizingFlexibleRightMargin);
    if (!CGPointEqualToPoint(hub.center, c)) hub.center = c;
}

- (void)resetPosition {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removeObjectForKey:kRight];
    [ud removeObjectForKey:kY];
    [self place];
    [self wake];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
}

- (void)dragged:(UIGestureRecognizer *)g {
    SovHubView *hub = self.hub;
    UIView *host = hub.superview;
    if (!host) return;
    CGPoint p = [g locationInView:host];
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    if (g.state == UIGestureRecognizerStateBegan) {
        self.dragging = YES;
        self.grip = CGPointMake(hub.center.x - p.x, hub.center.y - p.y);
        [self light:YES];
        if (!still) [UIView animateWithDuration:0.2 animations:^{ hub.transform = CGAffineTransformMakeScale(1.2, 1.2); }];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGRect room = CGRectInset(host.bounds, 22, 22);
        hub.center = CGPointMake(MIN(MAX(p.x + self.grip.x, CGRectGetMinX(room)), CGRectGetMaxX(room)),
                                 MIN(MAX(p.y + self.grip.y, CGRectGetMinY(room)), CGRectGetMaxY(room)));
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
        if (g.state == UIGestureRecognizerStateEnded) {
            CGPoint v = [g isKindOfClass:[UIPanGestureRecognizer class]] ? [(UIPanGestureRecognizer *)g velocityInView:host] : CGPointZero;
            CGFloat x = hub.center.x + v.x * 0.12, y = hub.center.y + v.y * 0.12;
            NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
            [ud setBool:x > host.bounds.size.width / 2 forKey:kRight];
            [ud setDouble:y + sovTopOf(host) - 22 - host.window.safeAreaInsets.top forKey:kY];
        }
        self.dragging = NO;
        void (^settle)(void) = ^{ hub.transform = CGAffineTransformIdentity; [self place]; };
        if (still) [UIView animateWithDuration:0.2 animations:settle];
        else [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionAllowUserInteraction animations:settle completion:nil];
        [self wake];
    }
}

// TikTok's own swipes (tabs, drawer, pull to refresh) sit on views around this
// one. A touch that starts on the button belongs to the button.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return other.view != self.hub && [self.hub isDescendantOfView:other.view];
}

@end
