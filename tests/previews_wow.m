// The breath, the good ones, what stayed with you and the point, with sample data.
//   SovWowBreath  SovWowBreathAsk  SovWowGoodCall  SovWowPicked  SovWowLast  SovWowNight  SovWowPill
//   SovWowPointWait  SovWowPoint  SovWowPointNo  SovWowPointLarge
#import "../src/SovereignBreath.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignGood.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignPoint.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignRecap.h"
#import <objc/message.h>
#import <objc/runtime.h>

@interface SovereignSession (WowPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end
@interface SovPointScreen (WowPreview)
- (void)show:(SovPoint *)point problem:(NSString *)problem;
@end
@interface SovBreathCard (WowPreview)
- (void)p_turn;
@end

// TikTok's image library, for three plates of food.
@interface SovWowPictures : NSObject @end
@implementation SovWowPictures
+ (id)sharedManager { static id m; return m = m ?: [self new]; }
- (id)requestImage:(NSURL *)url options:(NSInteger)o complete:(void (^)(id, UIImage *, NSData *, NSError *, NSInteger))done {
    CGFloat hue = url.lastPathComponent.doubleValue / 10;
    done(nil, [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(270, 360)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIColor colorWithHue:hue saturation:.55 brightness:.42 alpha:1] setFill]; [c fillRect:CGRectMake(0, 0, 270, 360)];
        [[UIColor colorWithHue:hue + .08 saturation:.5 brightness:.9 alpha:1] setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(45, 120, 180, 120)] fill];
    }], nil, nil, 0);
    return nil;
}
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    return nil;
}
static void sovFront(void) {
    if (!NSClassFromString(@"BDWebImageManager")) objc_registerClassPair(objc_allocateClassPair([SovWowPictures class], "BDWebImageManager", 0));
    [SovereignSession install]; [SovereignCalm install]; [SovereignRecap install];
    [[SovereignLens shared] install]; [[SovereignLens shared] attachTo:sovRoot()];
    [SovereignSession shared].feed = sovRoot(); [SovereignSession shared].onScreen = YES;
    NSMutableArray *stays = [[SovereignRecap shared] valueForKey:@"_stays"];
    NSArray *who = @[@"noodle.nook", @"slowwoodwork", @"mapsandmore"];
    for (int i = 0; i < 3; i++) {
        SovStay *s = [SovStay new];
        s.item = @(i).stringValue; s.handle = who[i]; s.caption = @"The broth takes nine hours"; s.stay = 60 - i; s.length = 60; s.covers = @[[NSString stringWithFormat:@"https://x.test/%d", i * 3 + 1]];
        s.facts = @{@"item": s.item, @"handle": s.handle};
        [stays addObject:s];
    }
}
static void sovRest(SovSessionCover *card) { sovFront(); [[SovereignSession shared] rest:card]; }
static UIViewController *sovPoint(SovPoint *p, NSString *problem, BOOL wait) {
    sovFront();
    SovereignPoint.asker = ^(NSString *q, void (^done)(NSString *, NSString *)) {};
    UIViewController *root = sovRoot();
    [SovPointScreen presentFrom:root model:[NSObject new]];
    if (!wait) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [(SovPointScreen *)((UINavigationController *)root.presentedViewController).topViewController show:p problem:problem];
    });
    return nil;
}
static SovPoint *sovSample(void) {
    SovPoint *p = [SovPoint new];
    p.gist = @"The broth gets its depth from fish sauce and burnt onions, added in the last twenty minutes, not from the nine hours.";
    p.at = 102;
    p.quote = @"and right at the end two tablespoons of fish sauce, that is the whole secret";
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *x in @[@[@12, @"He roasts the bones"], @[@48, @"The onions go in black, on purpose"], @[@102, @"Fish sauce, at the very end"], @[@131, @"Two bowls side by side"]]) { SovPlace *m = [SovPlace new]; m.at = [x[0] doubleValue]; m.title = x[1]; [a addObject:m]; }
    p.moments = a;
    return p;
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
static SovBreathCard *sovBreath(void) { return [[SovBreathCard alloc] initWithWhy:@"This is the third time you\u2019ve opened your feed this hour" turned:4 asked:9]; }
SCREEN(SovWowBreath) { sovRest(sovBreath()); return nil; } @end
SCREEN(SovWowBreathAsk) { SovBreathCard *c = sovBreath(); sovRest(c); [c finish]; return nil; } @end
SCREEN(SovWowGoodCall) { SovBreathCard *c = sovBreath(); sovRest(c); [c finish]; [c p_turn]; return nil; } @end
SCREEN(SovWowPicked) { sovFront(); [[SovereignSession shared] rest:[[SovCalmCard alloc] initWithPicked:10 of:84]]; return nil; } @end
SCREEN(SovWowLast) { sovFront(); [[SovereignSession shared] rest:[[SovCalmCard alloc] initWithWhy:SovCalmDrained night:NO bedtime:@"45"]]; return nil; } @end
SCREEN(SovWowNight) {
    sovFront();
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:12 minutes:0]; for (int i = 0; i < 12; i++) [s count:@(i).stringValue commercial:NO tags:@[@"cooking"]];
    s.seconds = 640; s.ended = SovEndPlanned;
    [[SovereignSession shared] rest:[[SovSessionEndCard alloc] initWithState:s cutoff:nil reopens:nil]];
    return nil;
} @end
// Everything that can be on it at once.
SCREEN(SovWowFull) {
    sovFront(); [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_journal_later"];
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:30 minutes:0]; for (int i = 0; i < 30; i++) [s count:@(i).stringValue commercial:NO tags:nil];
    s.seconds = 640; s.blocked = 22; s.extensions = 1; s.ended = SovEndExtra;
    [[SovereignSession shared] rest:[[SovSessionEndCard alloc] initWithState:s cutoff:nil reopens:nil]];
    return nil;
} @end
SCREEN(SovWowPill) {
    sovFront();
    SovListenPill *pill = [SovListenPill buttonWithType:UIButtonTypeCustom];
    UIView *v = sovRoot().view; [v addSubview:pill];
    [NSLayoutConstraint activateConstraints:@[[pill.centerXAnchor constraintEqualToAnchor:v.centerXAnchor], [pill.topAnchor constraintEqualToAnchor:v.safeAreaLayoutGuide.topAnchor constant:52], [pill.widthAnchor constraintLessThanOrEqualToAnchor:v.widthAnchor constant:-128]]];
    [pill showText:@"3 of 10  Many people saved it" spoken:@"" symbol:@"sparkles"];
    return nil;
} @end
SCREEN(SovWowPointWait) { return sovPoint(nil, nil, YES); } @end
SCREEN(SovWowPoint) { return sovPoint(sovSample(), nil, NO); } @end
SCREEN(SovWowPointNo) { return sovPoint(nil, @"This video has no captions to read.", NO); } @end
SCREEN(SovWowPointLarge) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return sovPoint(sovSample(), nil, NO);
} @end
