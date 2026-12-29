// Listen on the fake feed, and what the next videos cost on the session screens.
//   SovListenOn  SovListenTimed  SovListenEnding  SovListenLarge  SovListenSheet
//   SovAheadAsk  SovAheadAskLarge  SovAheadEnd  SovAheadSettings
#import "../src/SovereignListen.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignLens.h"
#import <objc/message.h>

// Stands in for the For You page: answers what SovereignAhead asks.
@interface SovListenFeed : UIViewController @property (nonatomic, strong) NSArray *dataSource; @end
@interface SovListenVideo : NSObject @property (nonatomic, strong) NSString *itemID; @property (nonatomic, strong) NSDictionary *json; @end
@implementation SovListenVideo
- (id)valueForUndefinedKey:(NSString *)k { return [k isEqual:@"video"] || [k isEqual:@"meta"] ? self : nil; }
@end
@implementation SovListenFeed
- (id)valueForUndefinedKey:(NSString *)k { return [k isEqual:@"dataController"] ? self : [k isEqual:@"currentAweme"] ? self.dataSource.firstObject : nil; }
+ (instancetype)new {
    SovListenFeed *f = [super new];
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < 9; i++) {
        SovListenVideo *v = [SovListenVideo new];
        v.itemID = [NSString stringWithFormat:@"751483000000000000%d", i];
        v.json = @{@"rec_staytime": @(21.4 + i * 2.1).stringValue};
        [a addObject:v];
    }
    f.dataSource = a;
    return f;
}
@end

@interface SovereignListen (Preview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic, readwrite) BOOL ending;
- (void)draw;
@end
@interface SovereignSession (Preview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic, strong) SovSessionState *state;
@property (nonatomic) BOOL onScreen;
- (void)coverWith:(SovSessionCover *)card;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static void sovListening(NSInteger minutes) {
    [SovereignListen install];
    [[SovereignLens shared] install];
    [[SovereignLens shared] attachTo:sovRoot()];
    [SovereignListen shared].feed = sovRoot();
    [[SovereignListen shared] startFor:minutes];
}
static void sovLarge(void) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovListenOn) { sovListening(0); return nil; } @end
SCREEN(SovListenTimed) { sovListening(30); return nil; } @end
SCREEN(SovListenEnding) { sovListening(0); [SovereignListen shared].ending = YES; [[SovereignListen shared] draw]; return nil; } @end
SCREEN(SovListenLarge) { sovLarge(); sovListening(30); return nil; } @end
SCREEN(SovListenSheet) { return [SovListenChoices sheet]; } @end

static SovListenFeed *sovFeed;     // the session only keeps a weak hold of it
static void sovCard(SovSessionCover *card, SovSessionState *state) {
    [SovereignSession install];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_session"];
    sovFeed = [SovListenFeed new];
    [sovRoot() addChildViewController:sovFeed];
    sovFeed.view.frame = sovRoot().view.bounds;
    sovFeed.view.backgroundColor = UIColor.clearColor;
    [sovRoot().view addSubview:sovFeed.view];
    SovereignSession *s = [SovereignSession shared];
    s.state = state;
    s.feed = sovFeed;
    s.onScreen = YES;
    if (card) [s coverWith:card];
}
SCREEN(SovAheadAsk) { sovCard([[SovSessionAskCard alloc] initWithVideos:10 minutes:15 last:SovPlanVideos], [SovSessionState new]); return nil; } @end
SCREEN(SovAheadAskLarge) { sovLarge(); return [SovAheadAsk sovPreview]; } @end
SCREEN(SovAheadEnd) {
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:10 minutes:15];
    for (int i = 0; i < 10; i++) [s count:@(i).stringValue commercial:i == 3 tags:i % 2 ? @[@"cooking"] : @[@"f1"]];
    s.seconds = 734; s.ended = SovEndPlanned;
    SovSessionEndCard *c = [[SovSessionEndCard alloc] initWithState:s cutoff:@"11:00 PM" reopens:@"5:00 AM"];
    c.onWeek = ^{};
    sovCard(c, s);
    return nil;
} @end
SCREEN(SovAheadSettings) {
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:10 minutes:15];
    for (int i = 0; i < 4; i++) [s count:@(i).stringValue commercial:NO tags:@[]];
    s.seconds = 131; s.lastSeen = [NSDate date];
    sovCard(nil, s);
    return [[UINavigationController alloc] initWithRootViewController:[SovSessionController new]];
} @end
