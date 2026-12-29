// Come back to a video.
//   SovKeepPillShot  SovKeepPillLargeShot  SovKeepLaterShot  SovKeepLaterLargeShot  SovKeepRemindersShot
//   SovKeepSeenShot  SovKeepEmptyShot  SovKeepCardShot  SovKeepCardsShot  SovKeepCardLargeShot  SovKeepPickerShot
#import "../src/SovereignKeep.h"
#import "../src/SovereignManager.h"

@interface SovereignKeep (Preview)
- (void)p_show:(NSArray<SovKept *> *)ripe in:(UIView *)w root:(UIViewController *)root;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static void sovLarge(void) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
}
static SovKept *sovVideo(int n, NSString *handle, NSString *caption, NSString *sound, double length) {
    NSMutableDictionary *f = [@{@"item": [NSString stringWithFormat:@"75148300000000%05d", n], @"handle": handle, @"uid": @"1", @"length": @(length)} mutableCopy];
    f[@"caption"] = caption; f[@"sound"] = sound;
    if (length == 0) f[@"photo"] = @YES;
    return [SovKept keptFrom:f];
}
static NSArray<SovKept *> *sovSome(void) {
    return @[sovVideo(1, @"noodle.nook", @"Three ingredient chili oil noodles, ready before the kettle has boiled twice", @"original sound - noodle.nook", 48),
             sovVideo(2, @"theslowmechanic", @"How to true a bicycle wheel with two zip ties and some patience", @"Golden Hour - JVKE", 172),
             sovVideo(3, @"parkranger.ed", @"Every winter this owl comes back to the same post", nil, 31),
             sovVideo(4, @"marta.builds", @"A bookshelf from one sheet of plywood. Measurements in the comments", @"original sound - marta.builds", 0),
             sovVideo(5, @"night.train.diaries", nil, @"Nocturne No. 2 - Chopin", 64),
             sovVideo(6, @"langtonlibrary", @"The oldest book in our collection, opened for the first time since 1981", nil, 205)];
}
static void sovFill(BOOL reminders) {
    [SovereignKeep install];
    SovereignKeep *k = [SovereignKeep shared];
    NSDate *now = [NSDate date];
    k.center = ^id { return nil; };
    k.store = [[SovKeepStore alloc] initWithFile:nil];
    NSArray *v = sovSome();
    [k.store save:v[5] at:[now dateByAddingTimeInterval:-9 * 86400]]; [k.store save:v[3] at:[now dateByAddingTimeInterval:-86400]];
    [k.store save:v[1] at:[now dateByAddingTimeInterval:-4000]]; [k.store save:v[0] at:[now dateByAddingTimeInterval:-600]];
    [k.store save:v[2] at:now]; [k.store watched:((SovKept *)v[2]).item at:now];
    NSCalendar *c = NSCalendar.currentCalendar;
    NSDate *(^at)(NSInteger, NSInteger) = ^(NSInteger days, NSInteger hour) { return [c dateBySettingHour:hour minute:0 second:0 ofDate:[c dateByAddingUnit:NSCalendarUnitDay value:days toDate:now options:0] options:0]; };
    [k.store remind:v[1] at:at(1, 8)];
    if (!reminders) return;
    [k.store remind:v[4] at:[now dateByAddingTimeInterval:-1200]];
    [k.store remind:v[0] at:at(1, 20)]; [k.store remind:v[5] at:at(5, 10)];
}
static UIViewController *sovList(SovKeepTab tab) {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal"];
    return sovNav([[SovKeepList alloc] initWithTab:tab]);
}
static void sovPill(void) {
    UIView *host = sovRoot().view;
    SovKeepPill *p = [[SovKeepPill alloc] initWithText:@"Go back to @noodle.nook"];
    [host addSubview:p];
    [NSLayoutConstraint activateConstraints:@[[p.centerXAnchor constraintEqualToAnchor:host.centerXAnchor], [p.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
                                              [p.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:52]]];
}
static void sovCard(NSArray *videos) {
    sovFill(YES);
    [[SovereignKeep shared] p_show:videos in:sovRoot().view.window root:sovRoot()];
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovKeepPillShot) { sovPill(); return nil; } @end
SCREEN(SovKeepPillLargeShot) { sovLarge(); sovPill(); return nil; } @end
SCREEN(SovKeepLaterShot) { sovFill(NO); return sovList(SovKeepTabLater); } @end
SCREEN(SovKeepLaterLargeShot) { sovLarge(); sovFill(NO); return sovList(SovKeepTabLater); } @end
SCREEN(SovKeepRemindersShot) { sovFill(YES); return sovList(SovKeepTabReminders); } @end
SCREEN(SovKeepEmptyShot) { sovFill(NO); [SovereignKeep shared].store = [[SovKeepStore alloc] initWithFile:nil]; return sovList(SovKeepTabLater); } @end
SCREEN(SovKeepSeenShot) {
    sovFill(NO);
    NSArray *all = sovSome();
    UIViewController *list = sovList(SovKeepTabSeen);
    [SovereignJournal.shared eraseAll:nil];
    for (NSUInteger i = 0; i < all.count; i++) {
        NSMutableDictionary *e = [[all[i] valueForKey:@"facts"] mutableCopy];
        [e removeObjectForKey:@"told"];
        e[@"at"] = [NSDate dateWithTimeIntervalSinceNow:-60.0 * i - (i > 3 ? 90000 : 0)]; e[@"seconds"] = @(7 + 9 * i); e[@"times"] = @1;
        [SovereignJournal.shared write:e];
    }
    return list;
} @end
SCREEN(SovKeepCardShot) { sovCard(@[sovSome()[1]]); return nil; } @end
SCREEN(SovKeepCardsShot) { sovCard([sovSome() subarrayWithRange:NSMakeRange(0, 3)]); return nil; } @end
SCREEN(SovKeepCardLargeShot) { sovLarge(); sovCard(@[sovSome()[1]]); return nil; } @end
SCREEN(SovKeepPickerShot) { return [SovKeepPicker sheetAt:[NSDate dateWithTimeIntervalSinceNow:3600] from:[NSDate date] then:^(NSDate *d) {}]; } @end
