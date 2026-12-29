// My people, and the end of a list.
//   SovPeopleNobody  SovPeopleReady  SovPeopleLooking  SovPeopleFound  SovPeopleNothing
//   SovPeopleLarge  SovPeoplePick  SovReelEndShown  SovReelEndLarge
#import "../src/SovereignPeople.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignPosts.h"
#import "../src/SovereignReel.h"

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static void sovLarge(void) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
}
static NSDictionary *sovVideo(NSString *uid, NSString *handle, NSString *name, double hoursAgo, double seconds) {
    static long long n = 7514830000000001000;
    return @{@"itemID": @(n++).stringValue, @"descriptionString": @"sample", @"createTime": @(NSDate.date.timeIntervalSince1970 - hoursAgo * 3600),
             @"author": @{@"userID": uid, @"secUserID": @"s", @"customID": handle, @"nickname": name}, @"video": @{@"duration": @(seconds * 1000)}};
}
static NSArray *sovCast(void) {
    return @[@[@"1", @"noodle.nook", @"Noodle Nook"], @[@"2", @"the.fence.diaries", @"The Fence Diaries"], @[@"3", @"slow.trains", @"Slow Trains of Europe"], @[@"4", @"aunt.vera", @"Aunt Vera"]];
}
// what: how many new ones for each of the four, or nil to leave them alone.
static UIViewController *sovPeople(NSArray<NSNumber *> *what, BOOL looking) {
    SovereignPeople *all = SovereignPeople.shared;
    for (SovPerson *p in all.people) [all remove:p];
    for (NSArray *c in sovCast()) [all add:[SovPerson personFrom:sovVideo(c[0], c[1], c[2], 0, 1)]];
    SovereignPosts.shared.pause = 0;
    __block NSInteger asked = 0;
    SovereignPosts.shared.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) {
        if (looking && ++asked == 3) return;           // the third one never answers
        NSArray *c = sovCast()[uid.integerValue - 1];
        NSMutableArray *posts = [NSMutableArray array];
        for (NSInteger i = 0; i < what[uid.integerValue - 1].integerValue; i++) [posts addObject:sovVideo(uid, c[1], c[2], 5 + i * 9, 34 + i * 7)];
        answer(posts, nil, nil);
    };
    SovPeopleScreen *s = [[SovPeopleScreen alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = sovNav(s);
    if (what) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [s performSelector:NSSelectorFromString(@"tapped")]; });
    return nav;
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovPeopleNobody) {
    for (SovPerson *p in SovereignPeople.shared.people) [SovereignPeople.shared remove:p];
    return sovNav([[SovPeopleScreen alloc] initWithStyle:UITableViewStyleInsetGrouped]);
} @end
SCREEN(SovPeopleReady) { return sovPeople(nil, NO); } @end
SCREEN(SovPeopleLooking) { return sovPeople(@[@3, @0, @1, @2], YES); } @end
SCREEN(SovPeopleFound) { return sovPeople(@[@3, @0, @1, @2], NO); } @end
SCREEN(SovPeopleNothing) { return sovPeople(@[@0, @0, @0, @0], NO); } @end
SCREEN(SovPeopleLarge) { sovLarge(); return sovPeople(@[@3, @0, @1, @2], NO); } @end
SCREEN(SovPeoplePick) {
    [SovereignJournal install];
    for (SovPerson *p in SovereignPeople.shared.people) [SovereignPeople.shared remove:p];
    NSInteger n = 0;
    for (NSArray *c in sovCast()) for (int i = 0; i < 9 - 2 * n; i++) {
        NSMutableDictionary *e = [SovereignJournal factsAbout:sovVideo(c[0], c[1], c[2], i, 40)];
        e[@"at"] = [NSDate dateWithTimeIntervalSinceNow:-3600.0 * i];
        e[@"seconds"] = @(38 - 5 * n);
        [SovereignJournal.shared write:e];
        if (i == 0) n++;
    }
    [SovereignJournal.shared checkpoint];
    [SovereignBus postShown:sovVideo(@"9", @"brick.by.brick", @"Brick by Brick", 1, 40) forYou:YES];
    UINavigationController *nav = sovNav([[SovPeopleScreen alloc] initWithStyle:UITableViewStyleInsetGrouped]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [nav pushViewController:[[SovPeoplePicker alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:NO]; });
    return nav;
}
+ (NSNumber *)sovTakes { return @1.6; }
@end
static void sovEnd(void) {
    SovReelEnd *e = [[SovReelEnd alloc] initWithTitle:@"You\u2019re all caught up" line:@"6 videos from 3 people, 4m 12s."];
    e.frame = sovRoot().view.bounds;
    [sovRoot().view addSubview:e];
}
SCREEN(SovReelEndShown) { sovEnd(); return nil; } @end
SCREEN(SovReelEndLarge) { sovLarge(); sovEnd(); return nil; } @end

