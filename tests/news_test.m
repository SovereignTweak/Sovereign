// Is there a newer Sovereign? tests/run.sh news
#import "../src/SovereignNews.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import "../src/Settings/SovHomeUI.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(NSString *got, NSString *want) { BOOL ok = got == want || [got isEqual:want]; check(ok, ok ? want ?: @"nothing" : [NSString stringWithFormat:@"%@, not %@", got, want]); }
static void settle(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]]; }
static NSDate *now;
static void pass(double hours) { now = [now dateByAddingTimeInterval:hours * 3600]; }
// A server that does everything wrong, for the part that really goes online.
#import <spawn.h>
#import <crt_externs.h>
static NSString *const kServer = @"import http.server as h, sys\nclass S(h.BaseHTTPRequestHandler):\n def log_message(s,*a): pass\n def do_GET(s):\n  p=s.path[1:]; ua=s.headers.get('User-Agent',''); body={'good':b'{\"tag_name\":\"9.9\"}','agent':('{\"tag_name\":\"%s\"}'%ua).encode(),'login':b'<html>Sign in to Wi-Fi</html>','half':b'{\"tag_name\":\"9.','empty':b'','huge':b'{\"a\":\"'+b'x'*900000+b'\"}'}.get(p,b'{\"tag_name\":\"9.9\"}')\n  s.send_response(int(p) if p.isdigit() else 200); s.send_header('Content-Length',str(len(body))); s.end_headers(); s.wfile.write(body)\nv=h.HTTPServer(('127.0.0.1',0),S); print(v.server_port,flush=True); v.serve_forever()";
static id answer, file; static int asked; static NSURL *where, *second;

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults]; [SovereignNews install]; [[SovereignLens shared] install];
    SovereignNews *n = SovereignNews.shared;
    now = [NSDate dateWithTimeIntervalSince1970:1798600000];
    n.clock = ^{ return now; };
    n.fetch = ^(NSURL *u, void (^then)(id)) { BOOL two = [u.lastPathComponent isEqual:@"news.json"]; id a = two ? file : answer; if (two) second = u; else { asked++; where = u; } dispatch_async(dispatch_get_global_queue(0, 0), ^{ then(a); }); };

    printf("-- which is newer\n");
    for (NSArray *x in @[@[@"1.0.2", @"1.0.1"], @[@"1.10", @"1.9"], @[@"v2", @"1.9.9"], @[@"1.0.1", @"1.0"], @[@"1.1", @"1.0.9"]])
        check([SovereignNews is:x[0] newerThan:x[1]] && ![SovereignNews is:x[1] newerThan:x[0]], [x componentsJoinedByString:@" is newer than "]);
    check(![SovereignNews is:@"1.0" newerThan:@"1.0.0"] && ![SovereignNews is:@"1.0.0" newerThan:@"1.0"], @"1.0 and 1.0.0 are the same");
    for (NSString *odd in @[@"1.1-beta", @"nightly", @"", @"1..2", @"1.0.2 <b>", @"99999999999999999999"]) check(![SovereignNews is:odd newerThan:@"1.0"], [NSString stringWithFormat:@"\"%@\" is not a version", odd]);
    check(![SovereignNews is:nil newerThan:@"1.0"] && ![SovereignNews is:(id)@7 newerThan:@"1.0"], @"nor is nothing, or a number");
    NSString *control = [NSString stringWithContentsOfFile:@"control" encoding:NSUTF8StringEncoding error:nil];
    check([control containsString:[NSString stringWithFormat:@"\nVersion: %@\n", SovVersion]], [NSString stringWithFormat:@"control says %@ too", SovVersion]);

    printf("-- asking\n");
    check([SovereignNews on] && !n.newer && !n.unseen && !n.asked, @"on from the start, and nothing to say");
    [n freshen]; settle();
    check(asked == 1 && !n.newer && !n.asked, @"no answer, no news");
    same(where.absoluteString, @"https://api.github.com/repos/SovereignTweak/Sovereign/releases/latest");
    same(second.absoluteString, @"https://raw.githubusercontent.com/SovereignTweak/Sovereign/main/news.json");
    [n freshen]; pass(0.9); [n freshen]; settle(); check(asked == 1, @"not again within the hour");
    pass(0.2); answer = @{@"tag_name": [@"v" stringByAppendingString:SovVersion], @"body": @"This one."}; [n freshen]; settle();
    check(asked == 2 && !n.newer && !n.line && [n.asked isEqual:now], @"then again: this is the newest");
    pass(23); [n freshen]; settle(); check(asked == 2, @"once a day");
    for (id odd in @[@[], @"x", @{}, @{@"tag_name": @5}, @{@"tag_name": @"v9.0-beta"}, @{@"tag_name": NSNull.null, @"body": NSNull.null}]) { pass(25); answer = odd; [n freshen]; settle(); if (n.newer) check(NO, [NSString stringWithFormat:@"believed %@", odd]); }
    check(asked == 8 && !n.newer, @"strange answers are no news");

    printf("-- when it goes wrong\n");
    int pipes[2]; pipe(pipes); posix_spawn_file_actions_t act; posix_spawn_file_actions_init(&act); posix_spawn_file_actions_adddup2(&act, pipes[1], 1);
    char *const args[] = {"python3", "-I", "-c", (char *)kServer.UTF8String, NULL}; pid_t server = 0; posix_spawnp(&server, "python3", &act, NULL, args, *_NSGetEnviron());
    char port[16] = {0}; read(pipes[0], port, 15);
    void (^fake)(NSURL *, void (^)(id)) = n.fetch, (^online)(NSURL *, void (^)(id)) = [SovereignNews new].fetch;
    id (^get)(NSString *) = ^id(NSString *path) {
        __block id got = nil; __block BOOL done = NO; online([NSURL URLWithString:path], ^(id j) { got = j; done = YES; });
        for (int i = 0; i < 300 && !done; i++) settle();
        return done ? got ?: @"nothing" : @"no answer at all";
    };
    NSString *base = [NSString stringWithFormat:@"http://127.0.0.1:%d/", atoi(port)];
    same(get([base stringByAppendingString:@"good"])[@"tag_name"], @"9.9"); same(get([base stringByAppendingString:@"agent"])[@"tag_name"], @"Sovereign");
    for (NSString *bad in @[@"login", @"half", @"empty", @"huge", @"403", @"404", @"451", @"500"]) check([get([base stringByAppendingString:bad]) isEqual:@"nothing"], [bad stringByAppendingString:@": nothing, and no harm"]);
    kill(server, SIGKILL);
    check([get([base stringByAppendingString:@"good"]) isEqual:@"nothing"], @"nobody there: nothing"); check([get(@"https://nowhere.invalid/x") isEqual:@"nothing"], @"no such place: nothing");
    n.fetch = fake;
    for (id junk in @[@"x", @5, @[@1], @{@"latest": @5, @"asked": @"x", @"found": @1, @"seen": @[], @"told": @"x", @"read": @{}, @"line": @2}, @{@"latest": @"9.9", @"told": @[@1, @{@"id": @4}], @"read": @5}]) {
        [ud setObject:junk forKey:@"sov_newsState"]; NSString *say = nil;
        @try { [n newer]; [n line]; [n asked]; [n unseen]; [n announcement]; [n seen]; [[SovereignLens shared] performSelector:NSSelectorFromString(@"menu")]; answer = nil; file = nil; [n look:nil]; settle(); } @catch (NSException *e) { say = e.reason; }
        check(!say, [NSString stringWithFormat:@"a broken memory does no harm%@", say ? [@": " stringByAppendingString:say] : @""]);
    }
    [ud setObject:@{} forKey:@"sov_newsState"]; __block BOOL answered = YES;
    n.fetch = ^(NSURL *u, void (^then)(id)) { then([[NSObject alloc] init]); }; [n look:^(BOOL ok) { answered = ok; }]; settle(); check(!answered && !n.newer, @"whoever asked hears that there was no answer");
    n.clock = ^NSDate *{ return nil; }; n.fetch = ^(NSURL *u, void (^then)(id)) { then(@{@"tag_name": @"9.9"}); }; answered = YES; [n look:^(BOOL ok) { answered = ok; }]; settle();
    check(!answered && ![ud objectForKey:@"sov_newsState"], @"if something breaks after all, TikTok goes on and nothing is kept");
    n.clock = ^{ return now; }; n.fetch = fake;

    printf("-- there is one\n");
    pass(25); answer = @{@"tag_name": @"v9.0.2", @"html_url": @"https://evil.test", @"body": @"## Sovereign 9.0.2\r\n\r\n- **Fixes** the end card, see [the list](https://x.test/a). `Really`.\r\nMore"};
    __block int told = 0; [NSNotificationCenter.defaultCenter addObserverForName:SovNewsNotification object:nil queue:nil usingBlock:^(NSNotification *x) { told++; }];
    [n freshen]; settle();
    same(n.newer, @"9.0.2"); same(n.line, @"Fixes the end card, see the list. Really.");
    check(n.unseen && told == 1, @"the crown gets its badge");
    NSArray *(^top)(void) = ^{ UIMenu *m = [[SovereignLens shared] performSelector:NSSelectorFromString(@"menu")]; NSMutableArray *t = [NSMutableArray array]; for (UIMenu *g in m.children) [t addObject:g.children.firstObject.title ?: @""]; return t; };
    same(top().firstObject, @"Sovereign 9.0.2 is available");
    [n seen]; check(!n.unseen && n.newer, @"the menu was open: no badge any more"); same(top().lastObject, @"Sovereign 9.0.2 is available"); check(top().count == 3, @"but still there, at the end");
    pass(25); [n freshen]; settle(); check(!n.unseen, @"the same one again is not news");
    pass(25); answer = @{@"tag_name": @"9.1", @"body": [@"" stringByPaddingToLength:400 withString:@"word " startingAtIndex:0]}; [n freshen]; settle();
    check(n.unseen && n.line.length <= 110 && [n.line hasSuffix:@"word\u2026"], @"the next one is, with a line that is not too long");
    pass(71); check(n.unseen, @"three days"); pass(2); check(!n.unseen && n.newer, @"and then the badge goes by itself");
    pass(25); answer = @{@"tag_name": @"9.2", @"body": NSNull.null}; [n freshen]; settle(); check(n.unseen && !n.line, @"without notes there is no line");

    printf("-- in the settings\n");
    check([SovHomeCatalog rowForKey:@"sov_news"] != nil, @"there is a switch");
    check(![SovHomeCatalog snapshot][@"sov_newsState"], @"what it found stays out of a backup");
    SovHomeAboutScreen *about = [SovHomeAboutScreen new];
    NSArray *rows = [[(id)about performSelector:@selector(build)] valueForKeyPath:@"@unionOfArrays.rows"];
    check([[rows valueForKey:@"title"] containsObject:@"Sovereign 9.2 is available"], @"About says so");
    [ud removeObjectForKey:@"sov_newsState"]; rows = [[(id)about performSelector:@selector(build)] valueForKeyPath:@"@unionOfArrays.rows"];
    check([[rows valueForKey:@"title"] containsObject:@"Look for a new version"], @"or offers to look");
    [ud setBool:NO forKey:@"sov_news"]; int before = asked; pass(100); [n freshen]; settle(); check(asked == before, @"switched off, nobody is asked");
    __block int said = 0; answer = @{@"tag_name": @"9.3"}; [n look:^(BOOL ok) { said = ok ? 1 : 2; }]; settle();
    check(asked == before + 1 && said == 1 && n.newer && !n.unseen && top().count == 2, @"unless you look yourself, and then only About says it");

    printf("-- announcements\n");
    [ud removeObjectForKey:@"sov_news"]; [ud removeObjectForKey:@"sov_newsState"];
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd";
    NSString *(^day)(int) = ^(int d) { return [f stringFromDate:[now dateByAddingTimeInterval:d * 86400.0]]; };
    void (^tell)(NSArray *) = ^(NSArray *all) { file = all ? @{@"announcements": all} : nil; answer = @{@"tag_name": SovVersion}; [n look:nil]; settle(); };
    NSDictionary *(^with)(NSDictionary *) = ^(NSDictionary *more) { NSMutableDictionary *d = [@{@"id": @"a", @"title": @"Don\u2019t update TikTok yet", @"text": @"Version 49 breaks a few things.", @"until": day(10)} mutableCopy]; [d addEntriesFromDictionary:more]; return d; };
    tell(@[with(@{})]);
    same(n.announcement.title, @"Don\u2019t update TikTok yet"); check(n.unseen && !n.newer, @"it gets the badge too"); same(top().firstObject, @"Don\u2019t update TikTok yet");
    [n seen]; check(!n.unseen && n.announcement && top().count == 3, @"the badge goes when the menu was open, the line stays");
    tell(nil); check(n.announcement != nil, @"no answer takes nothing back");
    tell(@[]); check(!n.announcement && top().count == 2, @"an empty list does");
    tell(@[with(@{})]); [n read:n.announcement from:[UIViewController new]]; check(!n.announcement && !n.unseen, @"read once, it is gone"); tell(@[with(@{})]); check(!n.announcement, @"for good");
    tell(@[with(@{}), with(@{@"id": @"b", @"title": @"Another"})]); same(n.announcement.title, @"Another");
    for (NSDictionary *odd in @[@{@"until": day(-2)}, @{@"until": day(90)}, @{@"until": @"soon"}, @{@"until": @5}, @{@"until": NSNull.null}, @{@"title": @""}, @{@"title": @7}, @{@"upTo": @"0.9"}, @{@"upTo": @"all"}, @{@"title": [@"" stringByPaddingToLength:80 withString:@"x" startingAtIndex:0]}]) {
        NSMutableDictionary *d = [with(@{@"id": @"c"}) mutableCopy]; [d addEntriesFromDictionary:odd]; tell(@[d]); check(!n.announcement, [@"left out: " stringByAppendingString:[[odd.description componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@""]]);
    }
    for (id odd in @[@"x", @{}, @{@"announcements": @"x"}, @{@"announcements": @[@1, @"y", @[]]}]) { file = odd; [n look:nil]; settle(); }
    check(!n.announcement, @"nor does a strange file say anything");
    tell(@[with(@{@"id": @"d", @"upTo": SovVersion, @"link": @"https://github.com/SovereignTweak/Sovereign/issues/1"})]); check(n.announcement.link != nil, @"for this version and older ones, with a link to us");
    for (NSString *bad in @[@"https://evil.test/x", @"https://github.com/SovereignTweak/Sovereign.evil.test", @"https://github.com/other/x", @"javascript:alert(1)"]) { tell(@[with(@{@"id": @"e", @"link": bad})]); check(n.announcement && !n.announcement.link, [@"no link to " stringByAppendingString:bad]); }
    pass(24 * 12); check(!n.announcement, @"and after its last day it is gone without asking");
    [ud setBool:NO forKey:@"sov_news"]; now = [NSDate dateWithTimeIntervalSince1970:1798600000]; tell(@[with(@{@"id": @"g"})]); check(!n.unseen && top().count == 2, @"switched off, nothing shows");
    NSData *ours = [NSData dataWithContentsOfFile:@"release/public/news.json"] ?: [NSData dataWithContentsOfFile:@"news.json"];
    NSDictionary *real = ours ? [NSJSONSerialization JSONObjectWithData:ours options:0 error:nil] : nil;
    check([real[@"announcements"] isKindOfClass:NSArray.class], @"our own file can be read");
    n.clock = ^{ return [NSDate date]; };
    for (NSDictionary *d in real[@"announcements"]) { [ud removeObjectForKey:@"sov_newsState"]; now = NSDate.date; tell(@[d]); check(n.announcement != nil, [@"and says: " stringByAppendingString:[d[@"title"] description]]); }

    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
