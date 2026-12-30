// Knowing when to stop, with sample data.
//   SovCalmLineLast  SovCalmLineDull  SovCalmLineGood  SovCalmLineLarge
//   SovCalmRestNight  SovCalmRestDay  SovCalmRestBedtime  SovCalmRestLarge
//   SovCalmAsleepBlack  SovCalmAsleepMorning  SovCalmAsleepPlain  SovCalmAsleepLarge
//   SovCalmDusk  SovCalmDawn  SovCalmBedtimePick  SovCalmSettings
// The feed is dark whatever the phone is set to; only the last two have a light look.
#import "../src/SovereignCalm.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignPlayer.h"
#import "../src/Settings/SovHomeUI.h"
#import <objc/message.h>

@interface SovereignSession (CalmPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end
@interface SovereignCalm (CalmPreview)
@property (nonatomic, strong) NSDate *fadeFrom;
@property (nonatomic) NSTimeInterval fadeOver;
@property (nonatomic, copy) NSString *item;
- (void)say:(NSString *)text buttons:(NSArray *)titles for:(NSTimeInterval)seconds picked:(void (^)(NSInteger))picked;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static void sovFront(void) {                       // For You is in front, with the Sovereign button on it
    [SovereignSession install];
    [SovereignCalm install];
    [[SovereignLens shared] install];
    [[SovereignLens shared] attachTo:sovRoot()];
    [SovereignSession shared].feed = sovRoot();
    [SovereignSession shared].onScreen = YES;
}
static void sovLarge(void) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
}
static void sovSaid(NSString *text, NSArray *buttons) {
    sovFront();
    [[SovereignCalm shared] say:text buttons:buttons for:60 picked:nil];
}
static void sovRest(SovSessionCover *card) {
    sovFront();
    [[SovereignSession shared] rest:card];
}
static SovCalmSleep *sovSample(NSInteger videos) {
    SovCalmSleep *s = [SovCalmSleep new];
    s.item = @"7514830000000000001"; s.handle = @"noodle.nook"; s.caption = @"The broth takes nine hours and it is worth every one of them. Part 4";
    s.from = [NSCalendar.currentCalendar dateBySettingHour:1 minute:12 second:0 ofDate:NSDate.date options:0];
    s.to = [s.from dateByAddingTimeInterval:21 * 60];
    s.videos = videos;
    return s;
}
static UIImage *sovFrame(void) {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(270, 480)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGFloat stops[] = {0, 1};
        NSArray *colors = @[(id)[UIColor colorWithRed:.62 green:.38 blue:.22 alpha:1].CGColor, (id)[UIColor colorWithRed:.2 green:.12 blue:.1 alpha:1].CGColor];
        CGGradientRef g = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)colors, stops);
        CGContextDrawLinearGradient(c.CGContext, g, CGPointZero, CGPointMake(0, 480), 0);
        CGGradientRelease(g);
        [[UIColor colorWithRed:.95 green:.8 blue:.55 alpha:1] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(45, 190, 180, 90)] fill];
    }];
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovCalmLineLast) { sovSaid(@"This is your last video. Enjoy it.", @[@"Never mind"]); return nil; } @end
SCREEN(SovCalmLineDull) { sovSaid(@"You\u2019ve been skipping a lot of videos. Want to stop scrolling for tonight?", @[@"Stop scrolling", @"Keep scrolling"]); return nil; } @end
SCREEN(SovCalmLineGood) { sovSaid(@"That was a good video to end on. Want to stop scrolling?", @[@"Stop scrolling", @"Keep scrolling"]); return nil; } @end
SCREEN(SovCalmLineLarge) { sovLarge(); return [SovCalmLineGood sovPreview]; } @end
SCREEN(SovCalmRestNight) { sovRest([[SovCalmCard alloc] initWithWhy:SovCalmLast night:YES bedtime:@"11:00 PM"]); return nil; } @end
SCREEN(SovCalmRestDay) { sovRest([[SovCalmCard alloc] initWithWhy:SovCalmDull night:NO bedtime:@"11:00 PM"]); return nil; } @end
SCREEN(SovCalmRestBedtime) { sovRest([[SovCalmCard alloc] initWithWhy:SovCalmBedtime night:YES bedtime:@"11:00 PM"]); return nil; } @end
SCREEN(SovCalmRestDrained) { sovRest([[SovCalmCard alloc] initWithWhy:SovCalmDrained night:NO bedtime:@"45"]); return nil; } @end
SCREEN(SovCalmRestLarge) { sovLarge(); return [SovCalmRestBedtime sovPreview]; } @end
SCREEN(SovCalmAsleepBlack) { sovRest([[SovCalmCard alloc] initWithSleep:sovSample(34) picture:sovFrame() here:NO]); return nil; } @end
SCREEN(SovCalmAsleepMorning) {
    SovCalmCard *c = [[SovCalmCard alloc] initWithSleep:sovSample(34) picture:sovFrame() here:NO];
    sovRest(c); [c wake];
    return nil;
}
+ (NSNumber *)sovTakes { return @1.6; }
@end
SCREEN(SovCalmAsleepPlain) {
    SovCalmCard *c = [[SovCalmCard alloc] initWithSleep:sovSample(0) picture:nil here:YES];
    sovRest(c); [c wake];
    return nil;
}
+ (NSNumber *)sovTakes { return @1.6; }
@end
SCREEN(SovCalmAsleepLarge) { sovLarge(); return [SovCalmAsleepMorning sovPreview]; }
+ (NSNumber *)sovTakes { return @1.6; }
@end

// Half way through the fade, in the middle of the night.
SCREEN(SovCalmDusk) {
    sovFront();
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_calm_fade"];
    SovereignCalm *c = [SovereignCalm shared];
    NSDate *night = [NSCalendar.currentCalendar dateBySettingHour:23 minute:40 second:0 ofDate:NSDate.date options:0];
    c.clock = ^{ return night; };
    c.fadeFrom = [night dateByAddingTimeInterval:-600];
    c.fadeOver = 1200;
    [c tick];
    return nil;
}
+ (NSNumber *)sovTakes { return @4.6; }
@end
// A video that is not there yet.
SCREEN(SovCalmDawn) { sovFront(); [SovCalmVeil over:sovRoot() player:nil item:@"1"]; return nil; } @end
SCREEN(SovCalmBedtimePick) { return [SovCalmBedtimeSheet sheetThen:nil]; } @end
SCREEN(SovCalmSettings) {
    [SovereignSession install];
    [SovereignCalm install];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_calm_fade"];
    return [[UINavigationController alloc] initWithRootViewController:[[SovHomeGroupScreen alloc] initWithGroup:@"Calm"]];
} @end
#import "../src/SovereignAfter.h"
@interface SovCalmAfterOwn : NSObject @end
@implementation SovCalmAfterOwn + (UIViewController *)sovPreview { SovAfterScreen *s = [[SovAfterScreen alloc] initWithStyle:UITableViewStyleInsetGrouped]; SovereignAfter.shared.own = @[@"Call Sam", @"Water the basil", @"Play the piano, badly"]; return sovNav(s); } @end
