// The session screens with sample data. The cards belong on the feed, so those
// put themselves there and return nothing to present.
#import "../src/SovereignSession.h"

static SovSessionState *sovSample(SovEnd ended, NSInteger extensions) {
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:10 minutes:15];
    for (int i = 0; i < 10; i++) {
        [s count:[NSString stringWithFormat:@"%d", i] commercial:i % 4 == 1 tags:i % 2 ? @[@"cooking", @"ramen"] : @[@"f1"]];
    }
    [s count:@"x" commercial:NO tags:@[@"cooking"]];
    s.videos = 10;
    s.seconds = 734;
    s.blocked = 4;
    s.extensions = extensions;
    s.ended = ended;
    return s;
}
static UIView *sovPage(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController.view;
    }
    return nil;
}
static void sovPut(UIView *card) {
    UIView *page = sovPage();
    card.frame = page.bounds;
    [page addSubview:card];
}

@implementation SovSessionAskCard (SovPreview)
+ (UIViewController *)sovPreview { sovPut([[self alloc] initWithVideos:10 minutes:15 last:SovPlanVideos]); return nil; }
@end

@implementation SovSessionEndCard (SovPreview)
+ (UIViewController *)sovPreview {
    SovSessionEndCard *c = [[self alloc] initWithState:sovSample(SovEndPlanned, 0) cutoff:@"11:00 PM" reopens:@"5:00 AM"];
    c.onWeek = ^{};
    sovPut(c);
    return nil;
}
@end

@interface SovSessionEndCard (SovPreviewDeclared)
+ (UIViewController *)sovPreview;
@end

@interface SovSessionEndCardNight : NSObject @end
@implementation SovSessionEndCardNight
+ (UIViewController *)sovPreview {
    sovPut([[SovSessionEndCard alloc] initWithState:sovSample(SovEndNight, 2) cutoff:@"11:00 PM" reopens:@"5:00 AM"]);
    return nil;
}
@end

@interface SovSessionEndCardRested : NSObject @end
@implementation SovSessionEndCardRested
+ (UIViewController *)sovPreview {
    SovSessionState *s = sovSample(SovEndPlanned, 1);
    s.rested = YES;
    sovPut([[SovSessionEndCard alloc] initWithState:s cutoff:@"11:00 PM" reopens:@"5:00 AM"]);
    return nil;
}
@end

// The largest text size: nothing may be cut off or land under TikTok's tabs.
@interface SovSessionEndCardLarge : NSObject @end
@implementation SovSessionEndCardLarge
+ (UIViewController *)sovPreview {
    if (@available(iOS 17.0, *)) sovPage().window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
    return [SovSessionEndCard sovPreview];
}
@end

@implementation SovSessionLine (SovPreview)
+ (UIViewController *)sovPreview {
    UIView *page = sovPage();
    SovSessionLine *line = [[SovSessionLine alloc] initWithFrame:CGRectMake(16, page.window.safeAreaInsets.top - 3, page.bounds.size.width - 32, 2)];
    [page addSubview:line];
    [line show:0.6 text:@"6 of 10 videos" animated:NO];
    return nil;
}
@end

// Six videos into a session of ten.
@implementation SovSessionController (SovPreview)
+ (void)sovPrepare {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    for (NSString *k in @[@"sov_session", @"sov_session_manual", @"sov_session_videos", @"sov_session_cutoff"]) [d removeObjectForKey:k];
    [d registerDefaults:@{@"sov_session_videos": @10, @"sov_session_minutes": @15, @"sov_session_cutoff": @1380}];
}
+ (UIViewController *)sovPreview {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_session"];
    SovSessionState *s = [SovSessionState new];
    [s start:SovPlanVideos videos:10 minutes:15];
    s.videos = 6;
    s.seconds = 252;
    s.lastSeen = [NSDate date];
    [[SovereignSession shared] setValue:s forKey:@"state"];
    return [[UINavigationController alloc] initWithRootViewController:[self new]];
}
@end

// With nothing running, which is how most people will first see it.
@interface SovSessionIdle : NSObject @end
@implementation SovSessionIdle
+ (void)sovPrepare { [SovSessionController performSelector:@selector(sovPrepare)]; }
+ (UIViewController *)sovPreview { return [[UINavigationController alloc] initWithRootViewController:[SovSessionController new]]; }
@end

// With the weather: the numbers are bent, and the card says why.
#import "../src/SovereignWeather.h"
@interface SovSessionAskSunny : SovSessionAskCard @end
@implementation SovSessionAskSunny
+ (UIViewController *)sovPreview { sovPut([[SovSessionAskCard alloc] initWithVideos:6 minutes:9 last:SovPlanVideos why:@"It\u2019s 72\u00B0 and sunny out, so this one\u2019s shorter."]); return nil; }
@end
@interface SovWeatherCity : UIViewController @end
@implementation SovWeatherCity
+ (UIViewController *)sovPreview {
    SovereignWeather.shared.fetch = ^(NSURL *u, void (^then)(id)) { then(@{@"results": @[@{@"name": @"Portland", @"admin1": @"Oregon", @"country": @"United States", @"country_code": @"US", @"latitude": @45.5, @"longitude": @-122.7}, @{@"name": @"Portland", @"admin1": @"Maine", @"country": @"United States", @"country_code": @"US", @"latitude": @43.7, @"longitude": @-70.3}, @{@"name": @"Portland", @"admin1": @"Victoria", @"country": @"Australia", @"country_code": @"AU", @"latitude": @-38.3, @"longitude": @141.6}]}); };
    SovWeatherPlaceScreen *s = [[SovWeatherPlaceScreen alloc] initWithStyle:UITableViewStyleInsetGrouped]; [s loadViewIfNeeded];
    UITextField *f = [s valueForKey:@"_name"]; f.text = @"Portland"; [s performSelector:NSSelectorFromString(@"p_look")];
    return [[UINavigationController alloc] initWithRootViewController:s];
}
@end
