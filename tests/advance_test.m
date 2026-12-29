// When the feed moves on by itself.
#import "../src/SovereignAdvance.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

// A feed page that can be looked at, with and without comments open.
@interface TestModel : NSObject @property NSString *itemID; @property id photoAlbum, cellRoom; @property NSInteger awemeType; @end
@implementation TestModel @end
@interface AWENewFeedTableViewController : UIViewController
@property TestModel *currentAweme; @property BOOL comments; @property int moved;
@end
@implementation AWENewFeedTableViewController
- (void)scrollToNextVideo { self.moved++; }
- (BOOL)isCommentPanelShowing { return self.comments; }
@end
static void settle(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]]; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setInteger:3 forKey:@"sov_moveOn"]; [ud setBool:NO forKey:@"sov_nextByItself"];
    SovereignAdvance *a = [SovereignAdvance new];
    __block NSTimeInterval now = 1000;
    a.clock = ^{ return now; };

    check(![a played:@"1" atMost:3] && ![a played:@"1" atMost:3], @"two plays are fine");
    check([a played:@"1" atMost:3], @"the third moves on");
    check(![a played:@"1" atMost:3], @"and if it could not move, it waits again");
    check(![a played:@"2" atMost:3] && ![a played:@"3" atMost:3] && ![a played:@"3" atMost:3], @"another video starts from zero");
    [a touched];
    check(![a played:@"3" atMost:3] && ![a played:@"3" atMost:3] && [a played:@"3" atMost:3], @"a touch starts the count again");
    check([a played:@"4" atMost:1], @"at most once moves on at the end");
    check(![a played:@"4" atMost:0] && ![a played:nil atMost:1], @"off, or nothing on screen, never moves");

    check(![a stillOn:@"p"], @"a photo post has only just come up");
    now += 59; check(![a stillOn:@"p"], @"59 seconds is not long");
    now += 2;  check([a stillOn:@"p"], @"a minute is");
    now += 40; [a touched]; now += 40; check(![a stillOn:@"p"], @"unless you touched it");
    now += 40; check(![a stillOn:@"q"] , @"a new post starts from zero");
    check(![a stillOn:nil], @"and an ordinary video is not timed");

    AWENewFeedTableViewController *page = [AWENewFeedTableViewController new];
    page.currentAweme = [TestModel new]; page.currentAweme.itemID = @"77";
    // A real window needs a real app, so the look at the screen is stood in for.
    a.free = ^(UIViewController *p) { return (BOOL)![(id)p isCommentPanelShowing]; };
    for (int i = 0; i < 2; i++) [a looped:page];
    settle(); check(page.moved == 0, @"the feed stays for two plays");
    [a looped:page]; settle(); check(page.moved == 1, @"and moves after the third");
    page.comments = YES;
    for (int i = 0; i < 3; i++) [a looped:page];
    settle(); check(page.moved == 1, @"not while you read the comments");
    page.comments = NO;
    [ud setBool:YES forKey:@"sov_nextByItself"];
    [a looped:page]; settle(); check(page.moved == 2, @"Go to the next video moves at the first end");
    [ud setBool:NO forKey:@"sov_nextByItself"]; [ud setInteger:0 forKey:@"sov_moveOn"];
    for (int i = 0; i < 9; i++) [a looped:page];
    settle(); check(page.moved == 2, @"with both off it repeats for ever");
    [a looped:[UIViewController new]]; [a looped:nil];

    // The slow look, for a photo post and a LIVE.
    [ud setInteger:3 forKey:@"sov_moveOn"];
    [a onPage:page];
    SEL look = NSSelectorFromString(@"p_look");
    void (^glance)(void) = ^{ ((void (*)(id, SEL))[a methodForSelector:look])(a, look); settle(); };
    page.moved = 0; page.currentAweme.itemID = @"88";
    glance(); now += 90; glance(); check(page.moved == 0, @"a video is left to its own end");
    page.currentAweme.awemeType = 101; page.currentAweme.itemID = @"89";
    glance(); now += 30; glance(); check(page.moved == 0, @"a LIVE gets a minute");
    now += 31; glance(); check(page.moved == 1, @"and then the feed moves on");
    page.currentAweme.awemeType = 0; page.currentAweme.photoAlbum = @1; page.currentAweme.itemID = @"90";
    glance(); now += 61; page.comments = YES; glance(); check(page.moved == 1, @"not from a photo post while you read its comments");
    page.comments = NO; glance(); now += 61; glance(); check(page.moved == 2, @"but a minute after you close them");
    [ud removeObjectForKey:@"sov_moveOn"]; [ud removeObjectForKey:@"sov_nextByItself"];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
