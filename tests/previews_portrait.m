// "What TikTok thinks of you", with made-up weeks in For You.
//   tests/shot.sh out SovPortraitScreen SovPortraitMiddle SovPortraitEnd SovPortraitPicked
//     SovPortraitFirstDay SovPortraitEmpty SovPortraitOff SovPortraitBig SovPortraitBigEnd SovPortraitPicture SovPortraitStats
#import "../src/SovereignJournal.h"
#import "../src/SovereignPortrait.h"
#import "../src/SovereignRules.h"

// creator, topics, the guess, how long they stay, how long the video is, chances, weight now, weight a week ago
static NSArray *kinds(void) {
    return @[
        @[@"catnamedgerald", @[@"Animals"], @19, @41, @28, @0.26, @0.17, @0.012, @26, @9],
        @[@"deadpan.dan", @[@"Comedy", @"Funny", @"Memes"], @16, @15, @19, @0.29, @0.19, @0.006, @28, @46],
        @[@"sketchnight", @[@"Comedy", @"Funny"], @18, @17, @24, @0.25, @0.21, @0.005, @12, @16],
        @[@"the.daily.wire.room", @[@"Current Affairs"], @31, @20, @95, @0.06, @0.33, @0.003, @14, @13],
        @[@"nightskydaily", @[@"Science & Education", @"Learning"], @33, @30, @140, @0.05, @0.24, @0.004, @10, @9],
        @[@"noodle.nook", @[@"Food & Drink"], @22, @19, @42, @0.14, @0.18, @0.007, @7, @6],
        @[@"thebikefixer", @[@"DIY", @"Sports"], @26, @21, @61, @0.09, @0.14, @0.003, @4, @3],
        @[@"trainspotter_eli", @[@"Travel"], @24, @18, @50, @0.11, @0.13, @0.003, @3, @3],
        @[@"quiet.one", @[], @12, @9, @15, @0.3, @0.1, @0.002, @8, @7]];
}

static void fill(int days, int perDay) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ [SovereignPortrait install]; });
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_journal": @YES, @"sov_journalDays": @365}];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journalPortrait"];
    [SovereignJournal.shared eraseAll:nil];
    srandom(11);
    NSCalendar *c = NSCalendar.currentCalendar;
    NSDate *today = [c startOfDayForDate:[NSDate date]];
    for (int d = 0; d < days; d++) {
        NSDate *start = [c dateByAddingUnit:NSCalendarUnitDay value:-d toDate:today options:0];
        int n = d == 9 ? 4 : perDay + (perDay > 20 ? random() % 18 : 0);
        for (int i = 0; i < n; i++) {
            NSArray *k = nil;
            int column = d < 4 ? 8 : 9, sum = 0;
            for (NSArray *x in kinds()) sum += [x[column] intValue];
            int at = random() % sum;
            for (NSArray *x in kinds()) { at -= [x[column] intValue]; if (at < 0) { k = x; break; } }
            double much = (40 + random() % 120) / 100.0;
            NSMutableDictionary *e = [@{@"item": [NSString stringWithFormat:@"75%03d%014d", d, i], @"at": [start dateByAddingTimeInterval:60 * (i + 1)], @"caption": @"A video"} mutableCopy];
            e[@"handle"] = [NSString stringWithFormat:@"%@%d", k[0], (int)(random() % 40)]; e[@"uid"] = e[@"handle"];
            e[@"topics"] = k[1]; e[@"guess"] = @([k[2] doubleValue] * (80 + random() % 40) / 100.0); e[@"length"] = @([k[4] intValue] + random() % 9);
            e[@"seconds"] = random() % 3 ? @([k[3] doubleValue] * 1.35 * much) : @(1 + random() % 3);
            NSMutableArray *why = [NSMutableArray arrayWithObject:random() % 4 ? @"4\tYou may engage with this post based on your recent activity" : @"5\tThis post is popular in your country"];
            BOOL lengthy = [k[4] intValue] > 60 && random() % 3;
            if (lengthy) [why addObject:@"3\tThis video is longer, and you seem to like longer videos"];
            else if (random() % 12 == 0) { [why addObject:[NSString stringWithFormat:@"6\tYou are following %@", e[@"handle"]]]; }
            e[@"extras"] = @{@"tt_why": [why componentsJoinedByString:@"\n"], @"tt_finish": k[5], @"tt_comments": k[6], @"tt_like": k[7], @"tt_followed": @0};
            [SovereignJournal.shared write:e];
        }
        NSArray *pests = @[@"dealsbydana", @"mindsetmarcus"];
        if (days > 1 && d < 10) for (int j = 0; j < 2; j++) if (d % (j + 2) == 0) [SovereignJournal.shared write:@{@"item": [NSString stringWithFormat:@"76%d%03d", j, d], @"at": [start dateByAddingTimeInterval:90], @"handle": pests[j], @"uid": pests[j], @"caption": @"Watch this", @"seconds": @(1 + j), @"length": @40, @"guess": @14,
            @"extras": @{@"tt_why": @"5\tThis post is popular in your country", @"tt_finish": @0.1, @"tt_comments": @0.1, @"tt_like": @0.002, @"tt_followed": @0}}];
    }
}

static UIViewController *nav(UIViewController *root) { return sovNav(root); }
static void later(UIViewController *vc, void (^go)(UIScrollView *)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6e8), dispatch_get_main_queue(), ^{
        for (UIView *s in vc.view.subviews) if ([s isKindOfClass:UIScrollView.class]) go((UIScrollView *)s);
    });
}

@interface SovPortraitScreen (SovPreview) @end
@implementation SovPortraitScreen (SovPreview)
+ (void)sovPrepare { fill(14, 24); }
+ (NSNumber *)sovTakes { return @1.6; }
+ (UIViewController *)sovPreview {
    SovPortraitScreen *s = [self new];
    s.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nil action:nil];
    return nav(s);
}
@end

@interface SovPortraitMiddle : SovPortraitScreen @end
@implementation SovPortraitMiddle
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; later(self, ^(UIScrollView *s) { s.contentOffset = CGPointMake(0, 640); }); }
@end
@interface SovPortraitEnd : SovPortraitScreen @end
@implementation SovPortraitEnd
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; later(self, ^(UIScrollView *s) { s.contentOffset = CGPointMake(0, MAX(0, s.contentSize.height - s.bounds.size.height + s.adjustedContentInset.bottom)); }); }
@end
static UIView *find(UIView *v, NSString *cls) {
    if ([v isKindOfClass:NSClassFromString(cls)]) return v;
    for (UIView *s in v.subviews) { UIView *f = find(s, cls); if (f) return f; }
    return nil;
}
// One day picked, and every topic listed.
@interface SovPortraitPicked : SovPortraitScreen @end
@implementation SovPortraitPicked
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    later(self, ^(UIScrollView *s) {
        id days = find(s, @"SovPortraitDays");
        [days setValue:@12 forKey:@"picked"];
        ((void (^)(NSInteger))[days valueForKey:@"onPick"])(12);
        [(UIButton *)find(s, @"UIButton") sendActionsForControlEvents:UIControlEventTouchUpInside];
    });
}
@end
@interface SovPortraitFirstDay : SovPortraitScreen @end
@implementation SovPortraitFirstDay
+ (void)sovPrepare { fill(1, 44); }
@end
@interface SovPortraitEmpty : SovPortraitScreen @end
@implementation SovPortraitEmpty
+ (void)sovPrepare { fill(1, 12); }
@end
@interface SovPortraitOff : SovPortraitScreen @end
@implementation SovPortraitOff
+ (void)sovPrepare { fill(1, 0); [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_journalPortrait"]; }
@end
@interface SovPortraitBig : SovPortraitScreen @end
@implementation SovPortraitBig
+ (UIViewController *)sovPreview {
    SovPortraitScreen *s = [self new];
    UINavigationController *n = sovNav(s);
    [n setOverrideTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityLarge] forChildViewController:s];
    return n;
}
@end
@interface SovPortraitBigEnd : SovPortraitBig @end
@implementation SovPortraitBigEnd
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; later(self, ^(UIScrollView *s) { s.contentOffset = CGPointMake(0, 1500); }); }
@end
// The picture that Share makes; also saved as Documents/picture.png.
@interface SovPortraitPicture : UIViewController @end
@implementation SovPortraitPicture
+ (void)sovPrepare { fill(14, 24); }
+ (NSNumber *)sovTakes { return @1.6; }
+ (UIViewController *)sovPreview { SovPortraitPicture *p = [self new]; p.modalPresentationStyle = UIModalPresentationFullScreen; return p; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    UIImageView *v = [[UIImageView alloc] initWithFrame:self.view.bounds];
    v.contentMode = UIViewContentModeScaleAspectFit;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
    [SovPortrait readFrom:SovereignJournal.shared then:^(SovPortrait *p) {
        v.image = [SovPortraitPoster pictureOf:p];
        [UIImagePNGRepresentation(v.image) writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/picture.png"] atomically:YES];
    }];
}
@end
@interface SovPortraitStats : SovJournalFeed @end
@implementation SovPortraitStats
+ (void)sovPrepare { fill(14, 24); }
@end
