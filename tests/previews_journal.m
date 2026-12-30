// The journal's screens with two months of made-up history.
#import "../src/SovereignJournal.h"
#import "../src/SovereignSession.h"

static void sovSample(void) {
    SovSessionLog *log = [SovSessionLog new];
    for (int i = 0; i < 9; i++) {
        NSDate *d = [NSDate dateWithTimeIntervalSinceNow:-86400.0 * (i % 6)];
        [log add:@"planned" on:d];
        if (i % 4 == 0) [log add:@"passed" on:d];
        if (i % 3 == 0) [log add:@"extra" on:d];
    }
    [SovereignSession.shared sessionsFrom:0 to:0];   // loads what is saved, so it is not read over this
    [SovereignSession.shared setValue:log forKey:@"log"];
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_journal": @YES, @"sov_journalDays": @365}];
    [SovereignJournal.shared eraseAll:nil];
    // handle, name, sound, then what they post
    NSArray *makers = @[
        @[@"noodle.nook", @"Noodle Nook", @"original sound - Noodle Nook", @"The trick to carbonara that never splits, with the heat off", @[@"pasta", @"cooking"]],
        @[@"catnamedgerald", @"Gerald", @"original sound - Gerald", @"Gerald has discovered the dishwasher", @[@"cats", @"catsoftiktok"]],
        @[@"noodle.nook", @"Noodle Nook", @"Espresso - Sabrina Carpenter", @"Three ramen shops in Queens that are open past midnight", @[@"ramen", @"nyc"]],
        @[@"slowwoodshop", @"Slow Woodshop", @"original sound - Slow Woodshop", @"Hand-cut dovetails in cherry, start to finish", @[@"woodworking", @"asmr"]],
        @[@"mayaplantsthings", @"Maya", @"Evergreen - Richy Mitch", @"Repotting the monstera I nearly gave up on", @[@"plants", @"houseplants"]],
        @[@"catnamedgerald", @"Gerald", @"original sound - Gerald", @"POV: the cat heard the treat bag from upstairs", @[@"cats"]],
        @[@"trainspotter_eli", @"Eli", @"Rises the Moon - Liana Flores", @"The last sleeper train out of Vienna is worth it", @[@"trains", @"travel"]],
        @[@"bakewithjo", @"Jo Bakes", @"original sound - Jo Bakes", @"Sourdough day 3. It lives. It is angry.", @[@"sourdough", @"baking"]],
        @[@"nightskydaily", @"Night Sky Daily", @"Cornfield Chase - Hans Zimmer", @"What you are really seeing when you look at Orion tonight", @[@"astronomy", @"space"]],
        @[@"thebikefixer", @"Sam fixes bikes", @"original sound - Sam", @"Your brakes squeal because of this one part", @[@"cycling", @"diy"]]];
    NSArray *blocked = @[
        @[@"dealsbydana", @"Buldak PRICING MISTAKE?? run don't walk before they fix it", @(SovSignalShop | SovSignalPromoText), @"Sells a TikTok Shop product: Buldak carbonara, 5 pack"],
        @[@"glowlab.official", @"My skin in 14 days, no filter", @(SovSignalPseudoAd), @"Someone paid for this video, but TikTok treats it like a normal one"],
        @[@"mobilekingdom", @"Can you beat level 9?", @(SovSignalAd), @"TikTok showed you this as an ad"],
        @[@"homewithlea", @"The mop everyone keeps asking me about", @(SovSignalDisclosed), @"Disclosure label: \"Creator earns commission\""],
        @[@"trendfinds.us", @"They messed up the price again, link below", @(SovSignalPromoText), @"Caption says \"messed up the price\" and \"link below\""],
        @[@"cryptocarl", @"This coin will change your life", @0, @""]];
    srandom(4);
    NSDate *now = [NSDate date];
    for (int day = 0; day < 58; day++) {
        int n = day == 0 ? 26 : 18 + random() % 40;
        for (int i = 0; i < n; i++) {
            NSDate *start = [NSCalendar.currentCalendar startOfDayForDate:[now dateByAddingTimeInterval:-86400.0 * day]];
            double span = day == 0 ? MAX(600, [now timeIntervalSinceDate:start]) : 86400;
            double at = day == 0 ? span * (i + 1) / (n + 1) : (random() % 10 < 6 ? 19 + random() % 5 : random() % 3 ? 12 + random() % 2 : 7 + random() % 2) * 3600 + random() % 3600;
            NSMutableDictionary *e = [@{@"item": [NSString stringWithFormat:@"74%03d%014d", day, i], @"at": [start dateByAddingTimeInterval:at]} mutableCopy];
            if (random() % 100 < 26) {
                NSArray *b = blocked[random() % 13 % blocked.count];
                e[@"handle"] = b[0]; e[@"caption"] = b[1]; e[@"signals"] = b[2]; e[@"blocked"] = @YES;
                if ([b[3] length]) e[@"reasons"] = @[b[3]]; else if (random() % 2) { e[@"rule"] = @"You muted @cryptocarl"; e[@"source"] = @"R1"; } else { e[@"rule"] = @"Longer than 3 minutes"; e[@"source"] = @"feed.long"; }
            } else {
                NSArray *m = makers[(random() % 10) * (4 + random() % 6) / 9];
                e[@"handle"] = m[0]; e[@"name"] = m[1]; e[@"sound"] = m[2]; e[@"uid"] = @"1"; e[@"caption"] = m[3];
                e[@"tags"] = [m[4] arrayByAddingObject:@"fyp"];
                e[@"seconds"] = @(random() % 3 ? 8 + random() % 170 : random() % 6);
                e[@"photo"] = @(random() % 7 == 0);
                NSArray *topic = @{@"noodle.nook": @[@"Food & Drink"], @"catnamedgerald": @[@"Animals", @"Comedy"], @"slowwoodshop": @[@"DIY"], @"mayaplantsthings": @[@"Home & Garden"],
                                   @"trainspotter_eli": @[@"Travel"], @"bakewithjo": @[@"Food & Drink"], @"nightskydaily": @[@"Science & Education"], @"thebikefixer": @[@"DIY", @"Sports"]}[m[0]];
                e[@"topics"] = topic; e[@"guess"] = @(20 + 9 * (int)([topic.firstObject length] % 9));
                if (random() % 20 == 0) { e[@"signals"] = @(SovSignalShop); e[@"reasons"] = @[@"Sells a TikTok Shop product"]; }
            }
            [SovereignJournal.shared write:e];
        }
    }
}

static UIViewController *sovWrap(UIViewController *root) {
    root.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nil action:nil];
    return [[UINavigationController alloc] initWithRootViewController:root];
}
static UIScrollView *sovScroll(UIView *v) {
    for (UIView *s in v.subviews) if ([s isKindOfClass:UIScrollView.class]) return (UIScrollView *)s;
    return nil;
}

@interface SovJournalFind (SovPreview) @end
@implementation SovJournalFind (SovPreview)
+ (void)sovPrepare { sovSample(); }
+ (UIViewController *)sovPreview { return sovWrap([self new]); }
@end

@interface SovJournalFeed (SovPreview) @end
@implementation SovJournalFeed (SovPreview)
+ (void)sovPrepare { sovSample(); }
+ (UIViewController *)sovPreview { return sovWrap([self new]); }
@end

@interface SovJournalBlocked (SovPreview) @end
@implementation SovJournalBlocked (SovPreview)
+ (void)sovPrepare { sovSample(); }
+ (UIViewController *)sovPreview { return sovWrap([self new]); }
@end

// The same screens in other states.
@interface SovShotSearch : SovJournalFind @end
@implementation SovShotSearch
+ (UIViewController *)sovPreview { SovJournalFind *f = [SovJournalFind new]; [f setValue:@"cat" forKey:@"text"]; return sovWrap(f); }
@end
@interface SovShotNone : SovJournalFind @end
@implementation SovShotNone
+ (UIViewController *)sovPreview { SovJournalFind *f = [SovJournalFind new]; [f setValue:@"zeppelin" forKey:@"text"]; return sovWrap(f); }
@end
@interface SovShotFeedEnd : SovJournalFeed @end
@implementation SovShotFeedEnd
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5e8), dispatch_get_main_queue(), ^{
        UIScrollView *s = sovScroll(self.view);
        s.contentOffset = CGPointMake(0, MAX(0, s.contentSize.height - s.bounds.size.height + s.adjustedContentInset.bottom));
    });
}
@end
@interface SovShotFeedMiddle : SovJournalFeed @end
@implementation SovShotFeedMiddle
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5e8), dispatch_get_main_queue(), ^{ sovScroll(self.view).contentOffset = CGPointMake(0, 560); });
}
@end
@interface SovShotWeeks : SovJournalFeed @end
@implementation SovShotWeeks
- (void)viewDidLoad {
    [super viewDidLoad];
    UISegmentedControl *c = [self valueForKey:@"scale"];
    c.selectedSegmentIndex = 1;
    [c sendActionsForControlEvents:UIControlEventValueChanged];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4e8), dispatch_get_main_queue(), ^{
        id bars = [self valueForKey:@"bars"];
        [bars setValue:@5 forKey:@"picked"];
        ((void (^)(NSInteger))[bars valueForKey:@"onPick"])(5);
    });
}
@end
@interface SovShotEmpty : SovJournalFeed @end
@implementation SovShotEmpty
+ (void)sovPrepare { sovSample(); [SovereignJournal.shared eraseAll:nil]; }
@end
@interface SovShotWhy : SovJournalBlocked @end
@implementation SovShotWhy
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3e8), dispatch_get_main_queue(), ^{ [self tableView:self.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]]; });
}
@end
// Largest text size.
@interface SovShotBigFeed : SovJournalFeed @end
@interface SovShotBigFind : SovJournalFind @end
static UIViewController *sovBig(UIViewController *vc) {
    UINavigationController *nav = (UINavigationController *)sovWrap(vc);
    [nav setOverrideTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityLarge] forChildViewController:vc];
    return nav;
}
@implementation SovShotBigFeed
+ (UIViewController *)sovPreview { return sovBig([self new]); }
@end
@implementation SovShotBigFind
+ (UIViewController *)sovPreview { return sovBig([self new]); }
@end
// After "Stop blocking".
@interface SovShotUndo : SovJournalBlocked @end
@implementation SovShotUndo
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3e8), dispatch_get_main_queue(), ^{
        extern void sovJournalToast(NSString *, UIView *, void (^)(void));
        sovJournalToast(@"Shop videos will show up in your feed again.", self.navigationController.view, ^{});
    });
}
@end
