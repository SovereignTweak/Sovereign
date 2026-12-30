// One voice: when it speaks, what an answer does, and that silence changes nothing. tests/run.sh meet
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignMeet.h"
#import "../src/SovereignSave.h"
#import "../src/Settings/SovHomeCatalog.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(Who, @property NSString *userID; @property NSInteger followStatus;)
MODEL(Label, @property NSInteger aigcLabelType; @property BOOL createByAI;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property Who *author; @property NSInteger awemeType; @property id cellRoom, photoAlbum, i18nAnchors, aigcInfoModel;)
@interface AWEHotListDataController : NSObject @end @implementation AWEHotListDataController @end
@interface Page : UIViewController @property (strong) id dataController, currentAweme; @end @implementation Page @end

static NSDate *now; static BOOL there = YES, line; static int moved; static double upFor = 12;
static NSMutableArray *asked, *told, *opened; static void (^pick)(NSInteger), (^undo)(void); static NSDate *since; static NSMutableDictionary *facts;
static Page *page; static SovereignMeet *m; static NSString *text;
static void tick(double s) { for (double t = 0; t < s; t += 1) { now = [now dateByAddingTimeInterval:MIN(1, s - t)]; if (line && [now timeIntervalSinceDate:since] >= upFor) line = NO; [m look]; } }
static AWEAwemeModel *video(void) { static long long n = 7514830000000000000; AWEAwemeModel *v = [AWEAwemeModel new]; v.itemID = @(n++).stringValue; v.author = [Who new]; return v; }
static AWEAwemeModel *live(NSInteger follows) { AWEAwemeModel *v = video(); v.awemeType = 101; v.author.followStatus = follows; return v; }
static AWEAwemeModel *photo(void) { AWEAwemeModel *v = video(); v.photoAlbum = @"x"; return v; }
static void see(AWEAwemeModel *v, double s) { page.currentAweme = v; [m look]; tick(s); }
static void some(int n) { for (int i = 0; i < n; i++) see(video(), 15); }
static void later(double hours) { now = [now dateByAddingTimeInterval:hours * 3600]; }
static void answer(NSInteger i) { void (^p)(NSInteger) = pick; pick = nil; line = NO; if (p) p(i); }
static void fresh(NSArray *only) {
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    if (line) line = NO;
    [m setValue:@0 forKey:@"videos"]; [m setValue:@(-3) forKey:@"askedAt"];
    [m setValue:nil forKey:@"asking"]; [m setValue:nil forKey:@"about"]; [m setValue:@0 forKey:@"sat"]; [m setValue:@NO forKey:@"sweeps"]; [m setValue:@0 forKey:@"photos"]; [m setValue:nil forKey:@"backAt"]; [m setValue:nil forKey:@"movedAt"];
    [SovereignMeet begin];
    if (only) { NSMutableDictionary *open = [NSMutableDictionary dictionary]; for (NSString *i in only) open[i] = @{}; [ud() setObject:open forKey:@"sov_meet"]; }
    [asked removeAllObjects]; [told removeAllObjects]; [opened removeAllObjects]; [facts removeAllObjects]; moved = 0; undo = nil; pick = nil;
}
static void through(int n, NSInteger with, AWEAwemeModel *(^make)(void)) { for (int i = 0; i < n; i++) { page.currentAweme = make ? make() : video(); [m look]; for (int t = 0; t < 15; t++) { tick(1); if (line) { tick(2); answer(with); } } } }
static BOOL are(NSArray *want) { return [asked isEqual:want]; }

int main(void) { @autoreleasepool {
    [SovereignManager registerDefaults]; [ud() registerDefaults:@{@"sov_moveOn": @3, @"sov_bg_speaker": @NO, @"sov_tips": @YES, @"sov_calm_drainAfter": @50, @"sov_journal": @YES}];
    m = [SovereignMeet shared]; page = [Page new]; page.dataController = [AWEHotListDataController new]; now = [NSDate dateWithTimeIntervalSince1970:1798710000];
    asked = [NSMutableArray array]; told = [NSMutableArray array]; opened = [NSMutableArray array]; facts = [NSMutableDictionary dictionary];
    m.clock = ^{ return now; }; m.front = ^UIViewController *{ return page; }; m.feed = ^UIViewController *{ return there ? page : nil; };
    m.next = ^{ moved++; }; m.up = ^{ return line; }; m.hush = ^{ line = NO; }; m.tell = ^(NSString *t, dispatch_block_t u) { [told addObject:t]; undo = u; };
    m.say = ^(NSString *t, SovQuestion *q, void (^p)(NSInteger)) { [asked addObject:q.ident]; text = t; pick = p; line = YES; since = now; };
    m.open = ^(SovQuestion *q, id v) { [opened addObject:q.ident]; };
    m.facts = ^(id v, NSTimeInterval stay) { NSMutableDictionary *f = [facts mutableCopy]; if (stay < 7) [f removeObjectsForKeys:@[@"pieces", @"point"]]; return (NSDictionary *)f; };
    for (SovQuestion *q in [SovQuestion all]) check(q.text.length < 100 && q.yes.length <= 14 && q.no.length <= 16 && (!q.key || q.after.length), [@"quick to read: " stringByAppendingString:q.text]);

    printf("-- a LIVE\n");
    see(live(0), 5); check(!asked.count, @"nobody who has it already is asked");
    fresh(nil); check(![SovereignManager on:@"sov_noLive"] && [ud() integerForKey:@"sov_moveOn"] == 3, @"open: LIVEs are there, and what it shows by doing is on");
    some(2); see(live(0), 0.9); check(!asked.count, @"not while it only goes by"); see(live(1), 5); check(!asked.count, @"not about somebody you follow");
    there = NO; see(live(0), 5); check(!asked.count, @"not while something else is there"); there = YES;
    see(live(0), 3); check(are(@[@"live"]) && [text isEqual:@"Want to hide LIVEs from your feed?"], @"about the next one"); answer(0);
    check([SovereignManager on:@"sov_noLive"] && moved == 1 && told.count == 1 && ![SovereignMeet isOpen:@"live"], @"yes: they are gone, this one first");
    see(live(0), 1); check(moved > 1, @"one that was loaded before is passed by"); int was = moved; see(live(1), 2); check(moved == was, @"but not somebody you follow");
    undo(); check(![SovereignManager on:@"sov_noLive"], @"with a way back");

    printf("-- silence\n");
    fresh(@[@"live"]); some(3);
    for (int i = 0; i < 3; i++) { see(live(0), 2); some(3); } check(asked.count == 3 && [SovereignMeet isOpen:@"live"] && ![SovereignManager on:@"sov_noLive"], @"swiped away at once is not seen, and decides nothing");
    fresh(@[@"live"]); some(3); see(live(0), 20); check(asked.count == 1, @"seen and left"); some(5); see(live(0), 20); check(asked.count == 1, @"not again within the hour");
    later(1); some(3); see(live(0), 20); check(asked.count == 2 && [SovereignManager on:@"sov_noLive"] && [told.lastObject containsString:@"hidden from your feed now"], @"twice: out they go, and it says so"); undo(); check(![SovereignManager on:@"sov_noLive"], @"with a way back");
    fresh(@[@"ai"]); AWEAwemeModel *(^made)(void) = ^{ AWEAwemeModel *v = video(); Label *l = [Label new]; l.aigcLabelType = 2; v.aigcInfoModel = l; return v; };
    some(6); see(made(), 20); check(are(@[@"ai"]) && [text isEqual:@"This video is labeled as AI. Want to hide AI videos?"], text); later(25); some(6); see(made(), 20);
    check(asked.count == 2 && ![ud() boolForKey:@"sov_drop_ai"] && ![SovereignMeet isOpen:@"ai"] && !told.count, @"AI: twice without an answer, and it stays as TikTok has it");
    fresh(@[@"loop"]); some(6); [m looped]; see(video(), 20); check(are(@[@"loop"]) && [ud() integerForKey:@"sov_moveOn"] == 3, @"it moved on, and asks whether to keep doing that"); later(25); some(6); [m looped]; see(video(), 20);
    check(![ud() integerForKey:@"sov_moveOn"] && ![SovereignMeet isOpen:@"loop"], @"nobody said yes: videos loop, as in TikTok");
    fresh(@[@"ai", @"point", @"recipe"]); some(6); see(made(), 20); some(13); facts[@"point"] = @YES; see(video(), 20); facts[@"point"] = @NO; check(asked.count == 2, @"two that were seen and left"); facts[@"pieces"] = @9; some(30); check(asked.count == 2, @"quiet until tomorrow"); later(24); some(8); check(asked.count > 2, @"then again");

    printf("-- a late finger\n");
    fresh(@[@"live"]); some(3); see(live(0), 3); void (^late)(NSInteger) = pick; page.currentAweme = video(); late(0); check([SovereignManager on:@"sov_noLive"] && !moved, @"a tap after the swipe does not skip the wrong video");

    printf("-- one at a time\n");
    fresh(@[@"live", @"recipe"]); some(3); see(live(0), 3); answer(1); check(![SovereignManager on:@"sov_noLive"] && ![SovereignMeet isOpen:@"live"] && [told.lastObject containsString:@"keep seeing LIVEs"], @"no is an answer, too, and it is heard");
    facts[@"pieces"] = @9; see(video(), 20); some(5); check(asked.count == 1, @"three minutes in between"); some(8); check(asked.count == 2 && [asked.lastObject isEqual:@"recipe"], @"then the next");
    fresh(nil); facts[@"late"] = @YES; facts[@"pieces"] = @9; facts[@"point"] = @YES; facts[@"skips"] = @9; facts[@"many"] = @8; NSInteger most = 0; through(200, 0, made); most = asked.count; printf("      %s\n", [asked componentsJoinedByString:@" "].UTF8String); check(most == 5, [NSString stringWithFormat:@"five on the first day, not %ld", (long)most]);
    later(24); [asked removeAllObjects]; facts[@"skips"] = @9; [ud() setObject:@{@"recipe": @{}, @"point": @{}, @"good": @{}} forKey:@"sov_meet"]; through(100, 0, nil); check(asked.count == 2, @"two a day after that");

    printf("-- the others\n");
    fresh(@[@"photo"]); some(6); for (int i = 0; i < 4; i++) see(photo(), 1.5); check(!asked.count, @"four photo posts left in a hurry"); see(photo(), 3); check(are(@[@"photo"]), @"and on the fifth it asks"); answer(0);
    check([ud() boolForKey:@"sov_drop_photos"] && [ud() boolForKey:@"sov_feed_filter"] && moved == 1, @"they are gone, and the switch above is on"); undo(); check(![ud() boolForKey:@"sov_drop_photos"] && ![ud() boolForKey:@"sov_feed_filter"], @"both go back");
    fresh(@[@"lock"]); some(6); [m stoppedByLock]; [m performSelector:NSSelectorFromString(@"p_back")]; see(video(), 3); check(are(@[@"lock"]), @"back after locking"); answer(0); check([ud() boolForKey:@"sov_bg_speaker"], @"the sound stays on next time");
    fresh(@[@"lock"]); some(6); [m stoppedByLock]; [m performSelector:NSSelectorFromString(@"p_back")]; there = NO; see(video(), 130); there = YES; some(3); check(!asked.count, @"two minutes later it is old news");
    fresh(@[@"fade"]); some(3); check(!asked.count, @"a few videos first"); some(4); check(are(@[@"fade"]) && [text hasPrefix:@"Want help putting TikTok down?"], text); [ud() setObject:@{@"fade": @{@"n": @1, @"at": @(now.timeIntervalSince1970 - 90000)}} forKey:@"sov_meet"]; [asked removeAllObjects]; [m setValue:@0 forKey:@"sat"];
    for (int i = 0; i < 170; i++) see(video(), 15); check(!asked.count, @"no answer: not again before somebody has scrolled for long"); for (int i = 0; i < 20; i++) see(video(), 15); check(asked.count == 1 && [text containsString:@"for 45 minutes"], text);
    fresh(@[@"fade"]); page.currentAweme = video(); through(8, 0, nil); check([ud() boolForKey:@"sov_calm_drain"] && [ud() integerForKey:@"sov_calm_drainAfter"] == 50 && [told.lastObject containsString:@"100 videos"], @"yes: fifty as they are, fifty to fade, and it says so");
    fresh(@[@"fade"]); [ud() setObject:@{@"fade": @{@"n": @1, @"at": @0}} forKey:@"sov_meet"]; facts[@"late"] = @YES; for (int i = 0; i < 125; i++) see(video(), 15); check(are(@[@"fade"]), @"at night half an hour is long");
    fresh(@[@"last"]); facts[@"late"] = @YES; some(70); check(asked.count == 1 && [text hasPrefix:@"It\u2019s "], text); answer(1); check([SovereignMeet isOpen:@"last"], @"not yet is for tonight"); some(70); check(asked.count == 1, @"once a night"); later(24); some(70); check(asked.count == 2, @"and again the next");
    fresh(@[@"recipe"]); facts[@"pieces"] = @9; some(6); see(video(), 5); [asked removeAllObjects]; fresh(@[@"recipe"]); facts[@"pieces"] = @9; some(5); check([asked isEqual:@[@"recipe"]] && [text containsString:@"9\u00A0ingredients"], text); answer(0); check([opened isEqual:@[@"recipe"]], @"and there it is");

    printf("-- no thanks\n");
    fresh(@[@"recipe", @"point", @"good"]); facts[@"pieces"] = @9; facts[@"point"] = @YES; facts[@"skips"] = @9; facts[@"many"] = @8;
    through(80, 1, nil); printf("      %s\n", [asked componentsJoinedByString:@" "].UTF8String); check(asked.count == 2, @"two times no, and there are no introductions"); later(3 * 24); some(40); check(asked.count == 2, @"for a week"); later(5 * 24); through(40, 1, nil); check(asked.count == 3, @"then what is left");

    printf("-- what somebody chose\n");
    fresh(nil); [SovHomeCatalog set:YES row:[SovHomeCatalog rowForKey:@"sov_noLive"]]; [SovHomeCatalog set:NO row:[SovHomeCatalog rowForKey:@"sov_noLive"]]; check(![SovereignMeet isOpen:@"live"] && [SovereignMeet isOpen:@"ai"], @"on and off by hand is a choice, too");
    [SovereignMeet settled:nil]; check(![SovereignMeet isOpen:@"ai"] && [SovereignMeet isOpen:@"recipe"], @"a preset or a backup settles every switch"); [SovereignMeet used:@"recipe"]; check(![SovereignMeet isOpen:@"recipe"], @"what somebody found is not introduced");
    fresh(@[@"live"]); [ud() setBool:NO forKey:@"sov_tips"]; some(6); see(live(0), 5); check(!asked.count, @"off is off");
    fresh(@[]); [ud() setBool:YES forKey:@"sov_noLive"]; [ud() setBool:YES forKey:@"sov_drop_ai"]; [SovereignMeet again]; check(![ud() boolForKey:@"sov_noLive"] && [SovereignMeet isOpen:@"live"], @"ask me again: LIVEs come up");
    NSDictionary *all = [ud() dictionaryForKey:@"sov_meet"]; [ud() setObject:@{@"live": all[@"live"]} forKey:@"sov_meet"];
    [asked removeAllObjects]; some(4); see(live(0), 20); later(2); some(4); see(live(0), 20); check([ud() boolForKey:@"sov_noLive"] && !told.count, @"without an answer it is what it was before");

    printf("-- the glass bar\n");
    fresh(nil);
    if ([SovereignMeet isOpen:@"glass"]) {
        [SovereignMeet launched]; check(![ud() boolForKey:@"sov_glassBar"], @"not on the first day"); later(50); [SovereignMeet launched]; check([ud() boolForKey:@"sov_glassBar"], @"on the third it is there");
        NSDictionary *open = [ud() dictionaryForKey:@"sov_meet"]; [ud() setObject:@{@"glass": open[@"glass"]} forKey:@"sov_meet"]; some(6); check(are(@[@"glass"]), @"and it asks"); check(![ud() boolForKey:@"sov_glassBar"] && ![SovereignMeet isOpen:@"glass"], @"nobody said keep it: gone at the next start");
    } else printf("      (no glass before iOS 26: not open)\n");

    printf("-- somebody who has 1.0\n");
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName]; [SovereignMeet beginNew];
    check([SovereignMeet isOpen:@"ai"] && [SovereignMeet isOpen:@"fade"] && [SovereignMeet isOpen:@"point"] && ![SovereignMeet isOpen:@"live"] && ![SovereignMeet isOpen:@"glass"] && ![SovereignMeet isOpen:@"loop"] && [SovereignManager on:@"sov_noLive"], @"only what moves no switch");

    NSURL *dir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]]; [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *(^file)(NSString *) = ^(NSString *n) { NSURL *u = [dir URLByAppendingPathComponent:n]; [@"x" writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:nil]; return u; };
    NSArray *a = [SovereignSave name:@[file(@"1.mp4")] as:@"@noodle.nook 2026-12-28"], *b = [SovereignSave name:@[file(@"2.mp4")] as:@"@noodle.nook 2026-12-28"];
    check([[a[0] lastPathComponent] isEqual:@"@noodle.nook 2026-12-28.mp4"] && [[b[0] lastPathComponent] isEqual:@"@noodle.nook 2026-12-28 2.mp4"], @"a saved file says whose it is and from when");
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
