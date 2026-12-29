// A stand-in for TikTok in the simulator: a fake For You page with the tweak's
// own screens on top, so they can be looked at without a phone.
// SOV_SCREEN names a class with +(UIViewController *)sovPreview; it is presented
// as a sheet. Leave it empty to see the bare feed with whatever overlays the
// modules add to it.
#import <UIKit/UIKit.h>
#import "../../src/SovereignCore.h"
#import "../../src/SovereignManager.h"

@interface NSObject (SovPreview)
+ (UIViewController *)sovPreview;
+ (void)sovPrepare;             // optional: runs before anything is shown
+ (NSNumber *)sovTakes;         // optional: seconds until it is ready to be looked at, 0.9 if not given
@end

@interface FakeFeed : UIViewController @end
@implementation FakeFeed
- (void)viewDidLoad {
    [super viewDidLoad];
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = UIScreen.mainScreen.bounds;
    g.colors = @[(id)[UIColor colorWithRed:.16 green:.24 blue:.36 alpha:1].CGColor, (id)[UIColor colorWithRed:.55 green:.33 blue:.30 alpha:1].CGColor];
    [self.view.layer addSublayer:g];
    CGFloat w = g.frame.size.width, h = g.frame.size.height;
    UILabel *(^text)(NSString *, CGRect, UIFont *) = ^(NSString *s, CGRect f, UIFont *font) {
        UILabel *l = [[UILabel alloc] initWithFrame:f];
        l.text = s; l.font = font; l.textColor = UIColor.whiteColor; l.numberOfLines = 0;
        [self.view addSubview:l];
        return l;
    };
    text(@"Following    For You", CGRectMake(0, 62, w, 30), [UIFont boldSystemFontOfSize:17]).textAlignment = NSTextAlignmentCenter;
    text(@"noodle.nook", CGRectMake(14, h - 190, w - 100, 22), [UIFont boldSystemFontOfSize:17]);
    text(@"Buldak PRICING MISTAKE?? run don't walk before they fix it", CGRectMake(14, h - 168, w - 100, 44), [UIFont systemFontOfSize:15]);
    NSArray *side = @[@"heart.fill", @"ellipsis.message.fill", @"bookmark.fill", @"arrowshape.turn.up.right.fill"];
    for (NSUInteger i = 0; i < side.count; i++) {
        UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:side[i]]];
        v.tintColor = UIColor.whiteColor; v.contentMode = UIViewContentModeScaleAspectFit;
        v.frame = CGRectMake(w - 52, h - 420 + i * 66, 36, 36);
        [self.view addSubview:v];
    }
    text(@"Home      Friends      +      Inbox      Profile", CGRectMake(0, h - 72, w, 30), [UIFont systemFontOfSize:14]).textAlignment = NSTextAlignmentCenter;
}
@end

@interface Host : UIResponder <UIApplicationDelegate, UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation Host
- (UISceneConfiguration *)application:(UIApplication *)a configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    UISceneConfiguration *c = [UISceneConfiguration configurationWithName:nil sessionRole:s.role];
    c.delegateClass = Host.class;
    return c;
}
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    [SovereignManager registerDefaults];
    NSDictionary *env = NSProcessInfo.processInfo.environment;
    Class cls = NSClassFromString(env[@"SOV_SCREEN"] ?: @"");
    if ([cls respondsToSelector:@selector(sovPrepare)]) [cls sovPrepare];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [FakeFeed new];
    if ([env[@"SOV_STYLE"] isEqual:@"light"]) self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    else self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self.window makeKeyAndVisible];
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = [cls respondsToSelector:@selector(sovPreview)] ? [cls sovPreview] : nil;
        if (vc) [self.window.rootViewController presentViewController:vc animated:NO completion:nil];
        // Tells shot.sh the screen is up and has had time to settle.
        double takes = [cls respondsToSelector:@selector(sovTakes)] ? [cls sovTakes].doubleValue : 0.9;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(takes * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [@"1" writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/ready"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        });
    });
}
@end

int main(int argc, char **argv) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, @"Host"); } }
