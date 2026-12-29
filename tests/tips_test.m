// Tips: rarely, in time, and never again when somebody does not want them. tests/run.sh tips
#import "../src/SovereignTips.h"
#import "../src/SovereignSave.h"
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignTips install];
    SovereignTips *t = [SovereignTips shared];
    __block NSDate *now = [NSDate dateWithTimeIntervalSince1970:1798000000];
    t.clock = ^{ return now; };
    void (^days)(double) = ^(double d) { now = [now dateByAddingTimeInterval:d * 86400]; };
    NSDictionary *longOne = @{@"seconds": @240, @"point": @YES, @"comments": @9000, @"today": @20, @"late": @NO};
    check(![t tipFor:longOne], @"nothing on the first day");
    days(1.1); check([[t tipFor:longOne] isEqual:@"point"], @"then the point of a long one");
    [t said:@"point"]; check(![t tipFor:longOne], @"one a day");
    [t answered:YES]; [SovereignTips used:@"point"];
    days(1.1); check([[t tipFor:longOne] isEqual:@"people"], @"what somebody uses is not told again");
    check([[t tipFor:@{@"today": @20, @"late": @YES}] isEqual:@"last"] && [[t tipFor:@{@"today": @80}] isEqual:@"good"] && ![t tipFor:@{@"today": @5}], @"late, after many, and otherwise nothing");
    [t said:@"people"]; days(1.1); [t said:@"people"]; days(1.1);
    check(![t tipFor:longOne], @"twice is enough for each");
    [t answered:NO]; check([[t tipFor:@{@"today": @80}] isEqual:@"good"], @"one no is a no");
    [t answered:NO]; check(![t tipFor:@{@"today": @80}] && ![NSUserDefaults.standardUserDefaults boolForKey:@"sov_tips"], @"two are the end of it");

    NSURL *dir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *(^file)(NSString *) = ^(NSString *n) { NSURL *u = [dir URLByAppendingPathComponent:n]; [@"x" writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:nil]; return u; };
    NSArray *a = [SovereignSave name:@[file(@"1.mp4")] as:@"@noodle.nook 2026-12-28"], *b = [SovereignSave name:@[file(@"2.mp4")] as:@"@noodle.nook 2026-12-28"];
    check([[a[0] lastPathComponent] isEqual:@"@noodle.nook 2026-12-28.mp4"] && [[b[0] lastPathComponent] isEqual:@"@noodle.nook 2026-12-28 2.mp4"], @"a saved file says whose it is and from when, and never replaces another");
    a = [SovereignSave name:@[file(@"3.jpeg"), file(@"4.jpeg")] as:@"@a 2026-01-01"];
    check([[a[1] lastPathComponent] isEqual:@"@a 2026-01-01 2.jpeg"] && [a[0] checkResourceIsReachableAndReturnError:nil], [@"photos are counted: " stringByAppendingString:[[a valueForKey:@"lastPathComponent"] componentsJoinedByString:@", "]]);
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
