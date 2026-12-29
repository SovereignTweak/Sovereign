// How far you scrolled, from the first day to the second year. Names for tests/shot.sh:
//   FarFirstDay  FarSome  FarMonths  FarYears  FarYearsFilm  FarLarge  FarMoon  FarSpace  FarStreet
//   FarLine  FarLineWhale  FarLineLarge  FarCard  FarCardFilm (Stats)  FarShare  FarRecap
#import "../src/SovereignFar.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignJournal.h"
#import <objc/message.h>
#import <objc/runtime.h>

@interface SovereignSession (FarPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end

// So many videos over so many days up to today, twenty seconds on each. Some days are longer than others.
SovFarStory *sovFarSample(NSInteger videos, NSInteger days) {
    NSCalendar *c = NSCalendar.currentCalendar;
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger left = videos;
    for (NSInteger d = days - 1; d >= 0; d--) {
        NSDateComponents *p = [c components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:[c dateByAddingUnit:NSCalendarUnitDay value:-d toDate:NSDate.date options:0]];
        NSInteger n = d ? MIN(lround((double)videos / days * (0.6 + 0.8 * ((d * 7919) % 97) / 96.0)), left) : left;
        left -= n;
        if (n > 0) [rows addObject:@[@(p.year * 10000 + p.month * 100 + p.day), @(n), @(n * 20)]];
    }
    return [[SovFarStory alloc] initWithDays:rows page:0.14461 now:NSDate.date];
}

static UIViewController *shown(NSInteger videos, NSInteger days, SovFarWay way) {
    SovereignFar.way = way;
    SovFarScreen *s = [[SovFarScreen alloc] initWithStory:sovFarSample(videos, days)];
    s.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nil action:nil];
    return sovNav(s);
}
static void later(double seconds, dispatch_block_t then) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), then); }
static UIViewController *large(UIViewController *vc) {
    if (@available(iOS 17, *)) vc.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return vc;
}
static UIViewController *lookingAt(UIViewController *nav, double where) {        // 0: the street, 1: all the way up
    later(4.2, ^{
        UIScrollView *s = [((UINavigationController *)nav).topViewController valueForKey:@"_scroll"];
        s.contentOffset = CGPointMake(0, (1 - where) * (s.contentSize.height - s.bounds.size.height + s.contentInset.bottom));
    });
    return nav;
}
#define FAR(name, takes, vc) @interface name : NSObject @end @implementation name \
    + (NSNumber *)sovTakes { return @(takes); } + (UIViewController *)sovPreview { return vc; } @end
FAR(FarFirstDay, 5.5, shown(12, 1, SovFarThumb))
FAR(FarSome, 5.5, shown(226, 3, SovFarThumb))
FAR(FarMonths, 5.5, shown(5000, 34, SovFarThumb))
FAR(FarYears, 5.5, shown(90000, 610, SovFarThumb))
FAR(FarYearsFilm, 5.5, shown(90000, 610, SovFarFilm))
FAR(FarLarge, 5.5, large(shown(5000, 34, SovFarThumb)))
FAR(FarMoon, 5.5, lookingAt(shown(90000, 610, SovFarFilm), 1))
FAR(FarSpace, 5.5, lookingAt(shown(90000, 610, SovFarThumb), 0.42))
FAR(FarStreet, 5.5, lookingAt(shown(90000, 610, SovFarThumb), 0))

static UIViewController *root(void) {
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) return s.windows.firstObject.rootViewController;
    return nil;
}
static UIViewController *said(NSString *ident, BOOL big) {
    [SovereignSession shared].feed = root();
    [SovereignSession shared].onScreen = YES;
    if (@available(iOS 17, *)) if (big) root().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    [SovereignFar shared].talk([SovFarThing named:ident]);
    return nil;
}
FAR(FarLine, 1.2, said(@"eiffel", NO))
FAR(FarLineWhale, 1.2, said(@"whale", NO))
FAR(FarLineLarge, 1.2, said(@"washington", YES))

@interface NSObject (FarPreview) + (void)sovPrepare; @end
@interface FarCard : SovJournalFeed @end
@implementation FarCard
+ (void)sovPrepare { [SovJournalFeed sovPrepare]; SovereignFar.way = SovFarThumb; }
@end
@interface FarCardFilm : SovJournalFeed @end
@implementation FarCardFilm
+ (void)sovPrepare { [SovJournalFeed sovPrepare]; SovereignFar.way = SovFarFilm; }
@end

@interface FarShare : UIViewController @end
@implementation FarShare
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    SovFarStory *s = sovFarSample(5000, 34);
    UIImageView *v = [[UIImageView alloc] initWithImage:[SovFarScreen pictureOf:s way:SovFarThumb saying:[SovFarSaying about:[s metres:SovFarThumb]].firstObject]];
    v.contentMode = UIViewContentModeScaleAspectFit;
    v.frame = self.view.bounds; v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
}
+ (UIViewController *)sovPreview { return [self new]; }
@end

// The card when the feed rests, with its one line.
@interface FarRecap : NSObject @end
@implementation FarRecap
+ (void)sovPrepare { [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_journal": @YES}]; [[NSClassFromString(@"SovereignRecap") performSelector:@selector(shared)] setValue:@84 forKey:@"_pages"]; }
+ (UIViewController *)sovPreview { return [NSClassFromString(@"SovWowPicked") sovPreview]; }
@end

// With the history itself, as it opens from Stats; and with a finger on it.
@interface FarReal : NSObject @end
@implementation FarReal
+ (void)sovPrepare { [SovJournalFeed sovPrepare]; SovereignFar.way = SovFarThumb; }
+ (NSNumber *)sovTakes { return @6; }
+ (UIViewController *)sovPreview { return sovNav([SovFarScreen new]); }
@end
@interface FarHeldScroll : UIScrollView @end
@implementation FarHeldScroll
- (BOOL)isDragging { return YES; }
@end
@interface FarHeld : FarReal @end
@implementation FarHeld
+ (UIViewController *)sovPreview {
    UINavigationController *nav = (UINavigationController *)shown(5000, 34, SovFarThumb);
    for (int i = 0; i < 30; i++) later(4.6 + i * 0.4, ^{                 // it does not hold still
        UIScrollView *s = [nav.topViewController valueForKey:@"_scroll"];
        object_setClass(s, FarHeldScroll.class);
        s.contentOffset = CGPointMake(0, s.contentOffset.y - (i ? 1 : 700));
    });
    return nav;
}
@end
