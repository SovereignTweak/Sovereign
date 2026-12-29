// Fetching files, the card that says so, the lock, and settings from before. tests/run.sh files
#import "../src/SovereignFiles.h"
#import "../src/SovereignHUD.h"
#import "../src/SovereignLock.h"
#import "../src/SovereignManager.h"
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void until(BOOL (^ready)(void)) { NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5]; while (!ready() && end.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]]; }
void SovMoveSettings(void);
NSDictionary *SovOldNames(void);

// A server that knows /ok/<letters>, /page and nothing else.
@interface FakeServer : NSURLProtocol @end
@implementation FakeServer
+ (BOOL)canInitWithRequest:(NSURLRequest *)r { return [r.URL.host isEqual:@"files.test"]; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r { return r; }
- (void)startLoading {
    NSString *path = self.request.URL.path;
    BOOL ok = [path hasPrefix:@"/ok/"], page = [path isEqual:@"/page"];
    NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:ok || page ? 200 : 404 HTTPVersion:@"HTTP/1.1" headerFields:@{@"Content-Type": page ? @"text/html" : @"video/mp4"}];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((path.length % 5) * 0.03 * NSEC_PER_SEC)), dispatch_get_global_queue(0, 0), ^{
        [self.client URLProtocol:self didReceiveResponse:r cacheStoragePolicy:NSURLCacheStorageNotAllowed];
        [self.client URLProtocol:self didLoadData:[path dataUsingEncoding:NSUTF8StringEncoding]];
        [self.client URLProtocolDidFinishLoading:self];
    });
}
- (void)stopLoading {}
@end
@interface NSURLSessionConfiguration (Fake) @end
@implementation NSURLSessionConfiguration (Fake)
- (NSArray *)protocolClasses { return @[[FakeServer class]]; }
@end
static NSURL *at(NSString *path) { return [NSURL URLWithString:[@"https://files.test" stringByAppendingString:path]]; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    printf("-- fetching\n");
    __block NSArray<NSURL *> *got = nil; __block int calls = 0; __block double last = -1;
    [SovDownload get:@[at(@"/ok/abcdef"), at(@"/gone"), at(@"/ok/b"), at(@"/page")] extension:@"mp4" part:^(double p) { last = p; } done:^(NSArray *f) { got = f; calls++; }];
    until(^{ return (BOOL)(calls > 0); });
    NSString *(^in)(NSURL *) = ^(NSURL *u) { return [NSString stringWithContentsOfURL:u encoding:NSUTF8StringEncoding error:nil]; };
    check(got.count == 2 && [in(got[0]) isEqual:@"/ok/abcdef"] && [in(got[1]) isEqual:@"/ok/b"] && [got[0].pathExtension isEqual:@"mp4"], @"what came, in the order it was asked for, without the missing one and the error page");
    calls = 0; got = @[]; [SovDownload get:@[at(@"/gone")] extension:@"mp4" part:nil done:^(NSArray *f) { got = f; calls++; }]; until(^{ return (BOOL)(calls > 0); });
    check(!got && calls == 1, @"nothing came: nil, once");
    calls = 0; [SovDownload get:@[] extension:@"mp4" part:nil done:^(NSArray *f) { got = f; calls++; }]; until(^{ return (BOOL)(calls > 0); }); check(!got && calls == 1, @"nothing asked for: the same");
    calls = 0; [[SovDownload get:@[at(@"/ok/abcd")] extension:@"mp4" part:nil done:^(NSArray *f) { calls++; }] cancel]; [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]]; check(!calls, @"called off is called off");
    __weak SovDownload *weak = nil;
    @autoreleasepool { calls = 0; SovDownload *d = [SovDownload get:@[at(@"/ok/x")] extension:@"mp4" part:^(double p) {} done:^(NSArray *f) { calls++; }]; weak = d; d = nil; until(^{ return (BOOL)(calls > 0); }); }
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]]; check(!weak, @"it lets go of itself when it is done");
    NSURL *docs = [NSURL fileURLWithPath:[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"mine.mp4"]];
    [NSFileManager.defaultManager createDirectoryAtURL:docs.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [@"x" writeToURL:docs atomically:YES encoding:NSUTF8StringEncoding error:nil];
    calls = 0; [SovDownload get:@[at(@"/ok/y")] extension:@"jpeg" part:nil done:^(NSArray *f) { got = f; calls++; }]; until(^{ return (BOOL)(calls > 0); });
    [SovereignFiles tidy]; until(^{ return (BOOL)![got[0] checkResourceIsReachableAndReturnError:nil]; });
    check(![got[0] checkResourceIsReachableAndReturnError:nil] && [docs checkResourceIsReachableAndReturnError:nil], @"the next launch clears our own files, and never somebody else's");

    printf("-- the card\n");
    UIView *room = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 402, 874)];
    SovHUD *h = [SovHUD in:room text:@"Saving"];
    check(h.superview == room && !h.userInteractionEnabled, @"it is there, and in nobody's way");
    __block int taps = 0; h.onTap = ^{ taps++; }; check(h.userInteractionEnabled, @"unless it listens");
    h.part = 0.42; h.part = NAN; h.part = 7; check(h.part == 1, @"never more than all of it");
    [h goAfter:0.3]; [h goAfter:0]; until(^{ return (BOOL)!h.superview; }); check(!h.superview && ![SovHUD in:nil text:@"x"], @"and it goes");

    printf("-- the lock\n");
    [ud setBool:YES forKey:@"sov_lock"];
    SovereignLock *l = [SovereignLock shared]; [SovereignLock install];
    __block void (^answer)(BOOL) = nil; __block int asked = 0; l.ask = ^(void (^a)(BOOL)) { asked++; answer = a; };
    void (^post)(NSString *) = ^(NSString *n) { [NSNotificationCenter.defaultCenter postNotificationName:n object:nil]; };
    post(UIApplicationDidBecomeActiveNotification); check(l.isLocked && asked == 1, @"a start is locked, and asks by itself");
    post(UIApplicationWillResignActiveNotification); post(UIApplicationDidBecomeActiveNotification); check(asked == 1, @"Face ID coming and going does not ask again");
    answer(NO); check(l.isLocked, @"no is no"); [l unlock]; answer(YES); check(!l.isLocked && asked == 2, @"yes opens it");
    post(UIApplicationWillResignActiveNotification); check(l.isLocked, @"hidden in the app switcher"); post(UIApplicationDidBecomeActiveNotification); check(!l.isLocked && asked == 2, @"after a banner it opens without asking");
    post(UIApplicationWillResignActiveNotification); post(UIApplicationDidEnterBackgroundNotification); post(UIApplicationDidBecomeActiveNotification); check(l.isLocked && asked == 3, @"after a while away it asks"); answer(YES);
    [ud setBool:NO forKey:@"sov_lock"]; post(UIApplicationWillResignActiveNotification); post(UIApplicationDidBecomeActiveNotification); check(!l.isLocked && asked == 3, @"off is off");

    printf("-- settings from before\n");
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [ud setBool:YES forKey:@"padlock"]; [ud setBool:NO forKey:@"hide_ads"]; [ud setBool:YES forKey:@"stop_play"]; [ud setBool:NO forKey:@"sov_loopKiller"]; [ud setObject:@{@"code": @"JP"} forKey:@"region"]; [ud setBool:YES forKey:@"like_confirm"]; [ud setBool:NO forKey:@"sov_askLike"];
    SovMoveSettings();
    check([ud boolForKey:@"sov_lock"] && [ud objectForKey:@"sov_ads"] && ![ud boolForKey:@"sov_ads"] && [[ud dictionaryForKey:@"sov_region"][@"code"] isEqual:@"JP"], @"yes, no and a country come along");
    check([ud boolForKey:@"sov_loopKiller"] && ![ud boolForKey:@"sov_askLike"], @"two names of one switch: either is enough. Else the newer one wins");
    check([ud boolForKey:@"padlock"] && [ud boolForKey:@"sov_hadBefore"], @"the old ones stay for whoever goes back, and it is known that somebody was here");
    [ud setBool:YES forKey:@"hide_ads"]; SovMoveSettings(); check(![ud boolForKey:@"sov_ads"], @"done once");
    NSSet *new = [NSSet setWithArray:SovOldNames().allValues]; BOOL ours = YES; for (NSString *k in new) ours &= [k hasPrefix:@"sov_"]; check(ours && new.count == SovOldNames().count, @"every old name has one of its own");
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
