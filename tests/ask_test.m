// The question before a like and a follow: stand-ins, nobody is liked. tests/run.sh ask
#import "../src/SovereignAsk.h"
#import "../src/SovereignManager.h"
#import <UIKit/UIKit.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID; @property NSInteger followStatus;)
MODEL(AWEAwemeModel, @property BOOL userDigged; @property id photoAlbum;)
MODEL(AWECommentModel, @property BOOL userDigged, userBuried;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void set(NSString *k, BOOL v) { [NSUserDefaults.standardUserDefaults setBool:v forKey:k]; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

static NSDictionary *alert;
@interface AWEUIAlertView : UIView @end
@implementation AWEUIAlertView
+ (void)showAlertWithTitle:(NSString *)t description:(NSString *)d image:(id)i actionButtonTitle:(NSString *)y cancelButtonTitle:(NSString *)n actionBlock:(dispatch_block_t)go cancelBlock:(dispatch_block_t)no {
    alert = @{@"title": t, @"text": d, @"yes": y, @"no": n, @"go": [go copy]};
}
@end

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    NSArray *keys = @[@"sov_askLike", @"sov_askFollow", @"sov_askCommentLike", @"sov_askCommentDislike"];
    AWEAwemeModel *v = [AWEAwemeModel new]; AWEUserModel *u = [AWEUserModel new]; u.customID = @"noodle.nook"; AWECommentModel *c = [AWECommentModel new];
    __block int done = 0;
    dispatch_block_t go = ^{ done++; };
    NSArray<dispatch_block_t> *all = @[^{ [SovereignAsk like:v go:go]; }, ^{ [SovereignAsk follow:u go:go]; }, ^{ [SovereignAsk comment:c dislike:NO go:go]; }, ^{ [SovereignAsk comment:c dislike:YES go:go]; }];
    NSArray *titles = @[@"Like this video?", @"Follow @noodle.nook?", @"Like this comment?", @"Dislike this comment?"], *yes = @[@"Like", @"Follow", @"Like", @"Dislike"];

    for (NSString *k in keys) set(k, NO);
    for (dispatch_block_t b in all) b();
    check(done == 4 && !alert, @"off: at once, all four");

    for (NSUInteger i = 0; i < 4; i++) {
        for (NSString *k in keys) set(k, NO);
        set(keys[i], YES); done = 0; alert = nil; pump(0.65);
        for (NSUInteger j = 0; j < 4; j++) if (j != i) all[j]();
        check(done == 3 && !alert, [keys[i] stringByAppendingString:@" asks about nothing else"]);
        all[i]();
        check(done == 3 && [alert[@"title"] isEqual:titles[i]] && [alert[@"yes"] isEqual:yes[i]] && [alert[@"text"] isEqual:@"You told Sovereign to ask you first."], titles[i]);
        ((dispatch_block_t)alert[@"go"])();
        check(done == 4, @"a yes does it, once");
    }

    for (NSString *k in keys) set(k, YES);
    v.userDigged = YES; u.followStatus = 1; c.userDigged = c.userBuried = YES; done = 0; alert = nil; pump(0.65);
    for (dispatch_block_t b in all) b();
    check(done == 4 && !alert, @"taking one back is never asked");
    u.followStatus = 4; all[1](); check(done == 5 && !alert, @"nor is a request to a private account");
    v.userDigged = NO; done = 0;
    all[0](); NSDictionary *first = alert; alert = nil; all[0](); all[0]();
    check(done == 0 && first && !alert, @"four taps in a row are one question");
    pump(0.65); v.photoAlbum = @{}; all[0](); check([alert[@"title"] isEqual:@"Like this post?"], @"photos are a post");
    u.followStatus = 0; u.customID = nil; pump(0.65); all[1](); check([alert[@"title"] isEqual:@"Follow this account?"], @"without a handle");
    printf("%s\n", failed ? "FAILED" : "all good");
    return failed != 0;
}}
