// "About this video" for a re-upload, with a history that has seen it before.
//   SovCopiesSeen  SovCopiesNew  SovCopiesBig  SovCopiesMade  SovCopiesBlocked  SovCopiesStats  SovCopiesSwitch
#import "../src/SovereignCopies.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeUI.h"

@interface SovLensVideo : NSObject   // previews_lens.m
+ (id)with:(NSDictionary *)d;
@end
void sovInstallModules(void);        // previews_home.m

static NSString *number(double daysAgo) { return @(((unsigned long long)([NSDate date].timeIntervalSince1970 - daysAgo * 86400) << 32) | 77).stringValue; }
static NSString *first, *mine;

static id sovAgain(void) {
    return [SovLensVideo with:@{
        @"itemID": mine, @"groupID": first, @"descriptionString": @"wait for the dishwasher", @"region": @"US",
        @"author": @{@"customID": @"best.of.cats", @"nickname": @"Best of cats"}, @"createTime": @((long long)([NSDate date].timeIntervalSince1970 - 2 * 86400)),
        @"statistics": @{@"playCount": @220418}, @"hasEverAdvertised": @NO,
        @"video": @{@"duration": @24000, @"interestSelectionTags": @[@"Animals", @"Comedy"]},
        @"preloadModel": @{@"predictConfigStr": @"{\"staytime_ds\":14.2,\"finish\":0.21,\"skip\":0.402,\"click_comment\":0.19,\"like\":0.011,\"share_in\":0.024,\"follow\":0.0006}"},
        @"contentOriginalType": @1, @"aigcInfoModel": @{@"aigcLabelType": @0},
        @"creationInfo": @{@"usedFunctions": @[@"filter", @"text", @"subtitle", @"editor_pro", @"beautify_used"]},
        @"music": @{@"extraModel": @{@"extractItemId": @(first.longLongValue)}},
    }];
}

static void sovHistory(BOOL seen) {
    first = number(1480); mine = number(2);
    sovInstallModules();
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_copies"];
    SovereignJournal *j = SovereignJournal.shared;
    [j eraseAll:nil];
    void (^add)(NSString *, NSString *, NSString *, double, NSDictionary *) = ^(NSString *item, NSString *who, NSString *caption, double daysAgo, NSDictionary *more) {
        NSMutableDictionary *e = [@{@"item": item, @"handle": who, @"caption": caption, @"at": [NSDate dateWithTimeIntervalSinceNow:-daysAgo * 86400], @"seconds": @11, @"extras": @{@"copyGroup": first}} mutableCopy];
        [e addEntriesFromDictionary:more ?: @{}];
        [j write:e];
    };
    if (seen) {
        add(number(9), @"catnamedgerald", @"Gerald has discovered the dishwasher", 5, nil);
        add(number(40), @"dailypaws", @"he does this every night", 31, nil);
    }
    NSDictionary *copy = @{@"blocked": @YES, @"rule": @"TikTok says you\u2019ve already seen this video", @"source": @"feed.copy"};
    add(number(1), @"funny.animals.tv", @"POV: your cat is a plumber", 0.02, copy);
    add(number(1.5), @"meme.archive", @"this one again lol", 0.1, copy);
    add(number(3), @"dealsbydana", @"run don't walk", 0.12, @{@"blocked": @YES, @"signals": @(SovSignalShop), @"reasons": @[@"Sells a TikTok Shop product: Pasta maker"]});
    add(number(4), @"longtalks", @"the full interview", 0.2, @{@"blocked": @YES, @"rule": @"Longer than 3 minutes", @"source": @"feed.long"});
}

static UIViewController *sovFull(UIViewController *vc) {
    vc.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
    return vc;
}

#define SHOW(name, history, vc) @interface name : NSObject @end @implementation name \
+ (void)sovPrepare { sovHistory(history); } \
+ (UIViewController *)sovPreview { return vc; } @end
SHOW(SovCopiesSeen, YES, [SovereignAboutViewController sheetForModel:sovAgain()])
SHOW(SovCopiesNew, NO, sovFull([SovereignAboutViewController sheetForModel:sovAgain()]))
SHOW(SovCopiesBlocked, YES, sovNav([SovJournalBlocked new]))
SHOW(SovCopiesSwitch, YES, sovNav([[SovHomeGroupScreen alloc] initWithGroup:@"Your feed"]))

@interface SovCopiesStats : NSObject @end   // down at what was blocked
@implementation SovCopiesStats
+ (void)sovPrepare { sovHistory(YES); }
+ (UIViewController *)sovPreview {
    SovJournalFeed *stats = [SovJournalFeed new];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        for (UIScrollView *s in [@[stats.view] arrayByAddingObjectsFromArray:stats.view.subviews]) if ([s isKindOfClass:[UIScrollView class]]) s.contentOffset = CGPointMake(0, 560);
    });
    return sovNav(stats);
}
+ (NSNumber *)sovTakes { return @1.8; }
@end

@interface SovCopiesMade : NSObject @end   // the end of the sheet
@implementation SovCopiesMade
+ (void)sovPrepare { sovHistory(YES); }
+ (UIViewController *)sovPreview {
    UIViewController *vc = sovFull([SovereignAboutViewController sheetForModel:sovAgain()]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
        UITableView *t = ((UITableViewController *)((UINavigationController *)vc).viewControllers.firstObject).tableView;
        NSInteger s = t.numberOfSections - 1;
        [t scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:[t numberOfRowsInSection:s] - 1 inSection:s] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    });
    return vc;
}
+ (NSNumber *)sovTakes { return @1.6; }
@end

@interface SovCopiesBig : NSObject @end
@implementation SovCopiesBig
+ (void)sovPrepare { sovHistory(YES); }
+ (UIViewController *)sovPreview {
    UIViewController *vc = sovFull([SovereignAboutViewController sheetForModel:sovAgain()]);
    if (@available(iOS 17.0, *)) vc.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return vc;
}
@end
