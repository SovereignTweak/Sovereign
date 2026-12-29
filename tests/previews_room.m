// The room and "Which one did you just see?", over a page built like TikTok's.
//   SovRoom<25|60|100><Dawn|Day|Dusk|Night>  SovRoomLarge  SovRoomWinter  SovRecallAsk  SovRecallRight  SovRecallBlur
#import "../src/SovereignCalm.h"
#import "../src/SovereignRecall.h"
#import "../src/SovereignRoom.h"

@interface SovereignSession (RoomPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    return nil;
}
static UIImage *sovBowl(CGSize s, CGFloat hue) {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:s] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef c = context.CGContext;
        CGFloat w = s.width, h = s.height;
        [[UIColor colorWithHue:hue saturation:.55 brightness:.20 alpha:1] setFill]; [context fillRect:(CGRect){CGPointZero, s}];
        [[UIColor colorWithHue:hue + .02 saturation:.50 brightness:.38 alpha:1] setFill]; [context fillRect:CGRectMake(0, h * .56, w, h)];
        void (^oval)(CGFloat, CGFloat, CGFloat, CGFloat, UIColor *) = ^(CGFloat x, CGFloat y, CGFloat a, CGFloat b, UIColor *f) { [f setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(w * (x - a), h * y - w * b, 2 * w * a, 2 * w * b)] fill]; };
        oval(.5, .66, .44, .16, [UIColor colorWithWhite:0 alpha:.28]);
        [[UIColor colorWithHue:hue + .52 saturation:.35 brightness:.62 alpha:1] setFill];
        UIBezierPath *bowl = [UIBezierPath bezierPathWithArcCenter:CGPointMake(w * .5, h * .5) radius:w * .40 startAngle:0 endAngle:M_PI clockwise:YES]; [bowl fill];
        oval(.5, .5, .40, .13, [UIColor colorWithHue:hue + .52 saturation:.18 brightness:.86 alpha:1]);
        oval(.5, .503, .365, .112, [UIColor colorWithHue:hue + .03 saturation:.80 brightness:.78 alpha:1]);
        [[UIColor colorWithRed:1 green:.88 blue:.58 alpha:1] setStroke];
        for (int i = 0; i < 9; i++) { UIBezierPath *n = [UIBezierPath bezierPath]; [n moveToPoint:CGPointMake(w * (.22 + .03 * i), h * .502)]; [n addCurveToPoint:CGPointMake(w * (.50 + .032 * i), h * .498) controlPoint1:CGPointMake(w * (.30 + .03 * i), h * .46) controlPoint2:CGPointMake(w * (.40 + .03 * i), h * .55)]; n.lineWidth = w * .011; [n stroke]; }
        oval(.66, .488, .085, .042, UIColor.whiteColor); oval(.66, .488, .042, .022, [UIColor colorWithRed:1 green:.66 blue:.16 alpha:1]);
        oval(.33, .515, .05, .02, [UIColor colorWithRed:.36 green:.62 blue:.30 alpha:1]); oval(.43, .53, .04, .016, [UIColor colorWithRed:.45 green:.70 blue:.34 alpha:1]);
    }];
}
static UIView *sovPage(void) {
    UIView *all = sovRoot().view;
    CGFloat w = all.bounds.size.width, h = all.bounds.size.height, bar = 83;
    UIView *page = [[UIView alloc] initWithFrame:all.bounds], *root = [[UIView alloc] initWithFrame:all.bounds];
    page.backgroundColor = UIColor.blackColor;
    UITableView *list = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, w, h - bar)];
    list.backgroundColor = UIColor.blackColor;
    list.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    UIImageView *video = [[UIImageView alloc] initWithFrame:list.bounds]; video.image = sovBowl(list.bounds.size, .05);
    [all addSubview:page]; [page addSubview:root]; [root addSubview:list]; [list addSubview:video];
    UILabel *(^text)(UIView *, NSString *, CGRect, UIFont *) = ^(UIView *in, NSString *s, CGRect f, UIFont *font) {
        UILabel *l = [[UILabel alloc] initWithFrame:f]; l.text = s; l.font = font; l.textColor = UIColor.whiteColor; l.numberOfLines = 0; [in addSubview:l]; return l;
    };
    text(video, @"noodle.nook", CGRectMake(14, h - bar - 82, w - 100, 22), [UIFont boldSystemFontOfSize:17]);
    text(video, @"The broth takes nine hours and I would do it again", CGRectMake(14, h - bar - 60, w - 110, 44), [UIFont systemFontOfSize:15]);
    NSArray *side = @[@"heart.fill", @"ellipsis.message.fill", @"bookmark.fill", @"arrowshape.turn.up.right.fill"];
    for (NSUInteger i = 0; i < side.count; i++) {
        UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:side[i]]];
        v.tintColor = UIColor.whiteColor; v.contentMode = UIViewContentModeScaleAspectFit; v.frame = CGRectMake(w - 50, h - bar - 330 + i * 66, 34, 34);
        [video addSubview:v];
    }
    text(all, @"Explore    Following    For You", CGRectMake(0, all.window.safeAreaInsets.top, w, 44), [UIFont boldSystemFontOfSize:17]).textAlignment = NSTextAlignmentCenter;
    UIView *floor = [[UIView alloc] initWithFrame:CGRectMake(0, h - bar, w, bar)]; floor.backgroundColor = UIColor.blackColor; [all addSubview:floor];
    text(floor, @"Home      Friends      +      Inbox      Profile", CGRectMake(0, 8, w, 30), [UIFont systemFontOfSize:14]).textAlignment = NSTextAlignmentCenter;
    return page;
}
static UIViewController *sovRoom(double amount, NSString *when) {
    SovereignRoom.zone = [NSTimeZone timeZoneWithName:@"America/New_York"];
    NSDate *d = [[NSISO8601DateFormatter new] dateFromString:when];
    SovereignRoom.clock = ^{ return d; };
    [SovereignRoom set:amount on:sovPage() over:0.6];
    return nil;
}
#define ROOM(name, amount, when) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview { return sovRoom(amount, when); } + (NSNumber *)sovTakes { return @2.4; } @end
#define HOURS(n, amount) ROOM(SovRoom##n##Dawn, amount, @"2027-04-05T07:00:00-04:00") ROOM(SovRoom##n##Day, amount, @"2027-04-05T13:00:00-04:00") \
    ROOM(SovRoom##n##Dusk, amount, @"2027-04-05T19:30:00-04:00") ROOM(SovRoom##n##Night, amount, @"2027-04-15T23:30:00-04:00")
HOURS(25, 0.25)
HOURS(60, 0.6)
HOURS(100, 1)
ROOM(SovRoomWinter, 1, @"2026-12-28T16:45:00-05:00")
@interface SovRoomLarge : NSObject @end @implementation SovRoomLarge
+ (UIViewController *)sovPreview { if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge; return sovRoom(1, @"2027-04-05T13:00:00-04:00"); }
+ (NSNumber *)sovTakes { return @2.4; }
@end

static SovRecallCard *sovAsk(void) {
    UIView *page = sovPage();
    NSMutableArray *three = [NSMutableArray array];
    for (int i = 0; i < 3; i++) { SovRecallPick *p = [SovRecallPick new]; p.item = @(i).stringValue; p.handle = @"noodle.nook"; p.image = sovBowl(CGSizeMake(270, 480), [@[@.55, @.05, @.78][i] doubleValue]); p.seen = i == 1; [three addObject:p]; }
    SovRecallCard *card = [[SovRecallCard alloc] initWithPicks:three];
    card.frame = page.bounds; [page addSubview:card];
    return card;
}
@interface SovRecallAsk : NSObject @end @implementation SovRecallAsk + (UIViewController *)sovPreview { sovAsk(); return nil; } @end
@interface SovRecallRight : NSObject @end @implementation SovRecallRight + (UIViewController *)sovPreview { [sovAsk() answer:1]; return nil; } @end
@interface SovRecallBlur : NSObject @end @implementation SovRecallBlur + (UIViewController *)sovPreview { [sovAsk() answer:-1]; return nil; } @end
