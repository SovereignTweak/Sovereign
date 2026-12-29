// Pack for a flight, in every situation, against a shelf of cardboard.
//   SovPackAsk  SovPackAskLarge  SovPackOn  SovPackWaits  SovPackReady  SovPackAir  SovPackHome
#import "../src/SovereignCore.h"
#import "../src/SovereignPackScreen.h"
#import <objc/runtime.h>

@interface SovCardboard : NSObject <SovShelf> @property NSInteger net; @end
@implementation SovCardboard
- (NSString *)problem { return nil; }
- (NSInteger)network { return _net; }
- (double)room { return 134e9; }
- (double)put:(id)m { return 0; }
- (void)push:(NSInteger)n {}
- (BOOL)easy { return YES; }
- (void)rest {}
- (NSString *)packed:(id)m { return nil; }
- (void)cleared:(NSArray *)w {}
- (void)order {}
- (void)full:(NSArray *)m then:(void (^)(NSArray *))done { done(m); }
- (BOOL)has:(NSString *)i { return YES; }
- (double)there:(NSString *)i { return 0; }
- (BOOL)watched:(NSString *)i { return NO; }
- (void)take:(NSArray *)i {}
- (void)ask:(void (^)(NSArray *, NSString *))done {}
@end

static UIViewController *sovPack(double hours, NSInteger there, NSInteger watched, BOOL done, NSInteger net, double left, BOOL landed) {
    SovCardboard *shelf = [SovCardboard new]; shelf.net = net;
    SovereignPack *p = [[SovereignPack alloc] initWithFile:nil shelf:shelf];
    if (there) {
        SovPackTrip *t = [SovPackTrip new]; t.hours = hours; t.done = done;
        if (left) t.left = [NSDate dateWithTimeIntervalSinceNow:-left]; if (landed) t.landed = [NSDate date];
        for (NSInteger i = 0; i < there; i++) { SovPacked *v = [SovPacked new]; v.item = @(i).stringValue; v.stay = 32 + i % 9; v.length = 80; v.bytes = 4.1e6; v.state = SovPackedThere; v.watched = i < watched; [t.videos addObject:v]; }
        [p setValue:t forKey:@"_trip"];
        if (!done) { [p setValue:net == 1 ? nil : @"Waiting for Wi-Fi" forKey:@"_waiting"]; [p setValue:@(net == 1 ? 260 : -1) forKey:@"_secondsToGo"]; }
    }
    SovPackScreen *s = [SovPackScreen new]; s.pack = p; s.hours = hours;
    return sovNav(s);
}
#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovPackAsk) { return sovPack(5, 0, 0, NO, 1, 0, NO); } @end
SCREEN(SovPackAskLarge) {
    if (@available(iOS 17.0, *)) for (UIWindowScene *w in UIApplication.sharedApplication.connectedScenes) w.windows.firstObject.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return sovPack(5, 0, 0, NO, 1, 0, NO);
} @end
SCREEN(SovPackOn) { return sovPack(5, 312, 0, NO, 1, 0, NO); } @end
SCREEN(SovPackWaits) { return sovPack(5, 90, 0, NO, 2, 0, NO); } @end
SCREEN(SovPackReady) { return sovPack(5, 510, 0, YES, 1, 0, NO); } @end
SCREEN(SovPackAir) { return sovPack(5, 510, 212, YES, 0, 7600, NO); } @end
SCREEN(SovPackHome) { return sovPack(5, 510, 418, YES, 1, 18000, YES); } @end
