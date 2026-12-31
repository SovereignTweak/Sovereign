// The settings as questions: every switch they name is there, every answer can be picked and is then the one
// that is picked, and what comes out is what the switches say. tests/run.sh pages
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignPeople.h"
#import "../src/Settings/SovHomeAsk.h"
#import "../src/Settings/SovHomeAskScreen.h"
#import "../src/Settings/SovHomePhone.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static void wipe(void) { [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName]; }
static NSDictionary *question(NSString *page, NSString *start) { for (NSDictionary *q in [SovHomeAsk questionsFor:page]) if ([q[@"ask"] hasPrefix:start]) return q; return nil; }
static NSDictionary *pick(NSString *page, NSString *start, NSString *title) {
    NSDictionary *q = question(page, start);
    for (NSDictionary *a in [q[@"answers"] ?: @[] arrayByAddingObjectsFromArray:q[@"tiles"] ?: @[]]) if ([a[@"title"] isEqual:title]) return a;
    check(NO, [@"no such answer: " stringByAppendingString:title]); return nil;
}
static NSString *now(NSString *page, NSString *start) { return [[[SovHomeAsk chosen:question(page, start)] valueForKey:@"title"] componentsJoinedByString:@"+"]; }
@interface SovHomeAskScreen (Test) - (void)refresh; - (void)pick:(NSDictionary *)a; - (void)flip:(NSDictionary *)t on:(BOOL)on; @end

int main(void) { @autoreleasepool {
    wipe();
    [SovereignManager registerDefaults];
    for (NSString *name in @[@"SovereignSession", @"SovereignCalm", @"SovereignJournal", @"SovereignKeep", @"SovereignRules", @"SovereignPlayer", @"SovereignLens", @"SovereignPack", @"SovereignMeet", @"SovereignAfter", @"SovereignBreath", @"SovereignChapters",
                             @"SovereignTidy", @"SovereignCopies", @"SovereignPoint", @"SovereignPace", @"SovereignSpoken", @"SovereignMoments", @"SovereignLinks", @"SovereignLog", @"SovereignUseful", @"SovereignSocial", @"SovereignCrowd",
                             @"SovereignTranslate", @"SovereignPortrait", @"SovereignPeople", @"SovereignExperiments", @"SovereignBlack", @"SovereignListen", @"SovereignShare", @"SovereignRecorder", @"SovereignGood", @"SovereignRecall", @"SovereignNews", @"SovereignHands"]) {
        Class c = NSClassFromString(name);
        if ([c respondsToSelector:@selector(install)]) [c performSelector:@selector(install)];
        else if ([c respondsToSelector:@selector(shared)] && [[c performSelector:@selector(shared)] respondsToSelector:@selector(install)]) [[c performSelector:@selector(shared)] performSelector:@selector(install)];
        else check(NO, [name stringByAppendingString:@" cannot be installed"]);
    }
    [ud() registerDefaults:@{@"sov_moveOn": @3}];
    [SovereignRegistry addSection:@"Beyond the feed" rows:[SovereignPeople rows]];       // SovereignCreators.x does it
    NSArray *pages = [[SovHomeCatalog groups] valueForKey:@"title"];
    check(pages.count == 10 && ![pages containsObject:@"Testing"], [NSString stringWithFormat:@"every row has a page: %@", [pages componentsJoinedByString:@", "]]);

    printf("-- everything that is named is there\n");
    NSUInteger asked = 0, answers = 0;
    NSMutableSet *arts = [NSMutableSet set];
    for (NSString *page in pages) {
        NSArray *all = [SovHomeAsk questionsFor:page];
        check(all.count > 0, [page stringByAppendingString:@" asks something"]);
        for (NSDictionary *q in all) {
            asked++;
            check([q[@"ask"] hasSuffix:@"?"], q[@"ask"]);
            NSArray *list = [q[@"answers"] ?: @[] arrayByAddingObjectsFromArray:q[@"tiles"] ?: @[]];
            NSMutableArray *rows = [q[@"rows"] ?: @[] mutableCopy];
            for (NSDictionary *a in list) {
                answers++;
                for (NSString *part in @[@"set", @"unset", @"if"]) for (NSString *k in a[part]) {
                    BOOL known = [SovHomeCatalog rowForKey:k] || [k isEqual:@"sov_journalDays"] || [k hasPrefix:@"sov_glass"];
                    if (!known) check(NO, [NSString stringWithFormat:@"%@: no switch is called %@", a[@"title"], k]);
                }
                if ([q[@"kind"] isEqual:@"phones"]) { if (![[SovHomePhone arts] containsObject:a[@"art"] ?: @""]) check(NO, [@"no picture for " stringByAppendingString:a[@"title"]]); [arts addObject:a[@"art"] ?: @""]; }
                else if (!a[@"symbol"] && q[@"tiles"]) check(NO, [@"no symbol for " stringByAppendingString:a[@"title"]]);
                if (a[@"symbol"] && ![UIImage systemImageNamed:a[@"symbol"]]) check(NO, [NSString stringWithFormat:@"%@: iOS has no symbol %@", a[@"title"], a[@"symbol"]]);
                [rows addObjectsFromArray:a[@"then"] ?: @[]];
            }
            for (id r in rows) {
                NSString *n = [r isKindOfClass:NSDictionary.class] ? r[@"row"] : r;
                if (!([n hasPrefix:@"sov_"] ? [SovHomeCatalog rowForKey:n] : [SovHomeCatalog rowTitled:n])) check(NO, [NSString stringWithFormat:@"%@: no row is called %@", q[@"ask"], n]);
            }
        }
    }
    NSMutableSet *spare = [NSMutableSet setWithArray:[SovHomePhone arts]]; [spare minusSet:arts]; [spare minusSet:[NSSet setWithArray:@[@"glass", @"plain", @"fadewater", @"fadeshrink", @"fadesound"]]];
    check(!spare.count, [NSString stringWithFormat:@"%lu questions, %lu answers, %lu pictures, none to spare %@", (unsigned long)asked, (unsigned long)answers, (unsigned long)arts.count, [spare.allObjects componentsJoinedByString:@" "]]);

    printf("-- somebody new has an answer to everything\n");
    for (NSString *page in pages) for (NSDictionary *q in [SovHomeAsk questionsFor:page]) if (q[@"answers"] && [q[@"answers"] count]) {
        NSArray *c = [SovHomeAsk chosen:q];
        if (c.count != 1) check(NO, [NSString stringWithFormat:@"%@ has %lu answers", q[@"ask"], (unsigned long)c.count]);
    }
    check([now(@"Ads and shopping", @"What should") isEqual:@"Block them all"] && [now(@"Ads and shopping", @"Do you use") isEqual:@"No"] && [now(@"Calm", @"How should") isEqual:@"It doesn\u2019t end"] && [now(@"Playing and saving", @"What happens when a video") isEqual:@"It repeats a few times"]
        && [now(@"Playing and saving", @"What happens when you lock") isEqual:@"It plays in my headphones"] && [now(@"Comments and profiles", @"Which") isEqual:@"The useful ones"] && [now(@"History", @"How long") isEqual:@"A year"], @"and they are the ones Sovereign starts with");

    printf("-- any answer, after any other\n");
    for (NSString *page in pages) for (NSDictionary *q in [SovHomeAsk questionsFor:page]) for (NSDictionary *from in q[@"answers"]) for (NSDictionary *to in q[@"answers"]) {
        [SovHomeAsk choose:from]; [SovHomeAsk choose:to];
        NSArray *c = [SovHomeAsk chosen:q];
        if (c.count != 1 || ![[c.firstObject objectForKey:@"title"] isEqual:to[@"title"]]) check(NO, [NSString stringWithFormat:@"%@ \"%@\", then \"%@\": %@", q[@"ask"], from[@"title"], to[@"title"], [[c valueForKey:@"title"] componentsJoinedByString:@"+"]]);
    }
    for (NSString *page in pages) for (NSDictionary *q in [SovHomeAsk questionsFor:page]) for (NSDictionary *t in q[@"tiles"]) {
        [SovHomeAsk put:t on:YES]; BOOL on = [SovHomeAsk isChosen:t]; [SovHomeAsk put:t on:NO];
        if (!on || [SovHomeAsk isChosen:t]) check(NO, [@"on and off again: " stringByAppendingString:t[@"title"]]);
    }
    check(YES, @"each is then the only one that is picked, and every tile goes on and off");
    check(![SovHomeCatalog conflicts].count, @"and no answer sets two switches against each other");

    printf("-- what it comes to\n");
    wipe();
    [SovHomeAsk choose:pick(@"Calm", @"How should", @"It slowly fades")];
    check([ud() boolForKey:@"sov_calm_drain"] && ![ud() boolForKey:@"sov_session"] && [[SovHomeAsk summaryFor:@"Calm"] isEqual:@"TikTok fades after 50 videos"], [SovHomeAsk summaryFor:@"Calm"]);
    [SovHomeAsk choose:pick(@"Calm", @"What should", @"My feed stops")];
    check([[SovHomeAsk summaryFor:@"Calm"] hasPrefix:@"TikTok fades after 50 videos \u00B7 Stops at 11:00"], [SovHomeAsk summaryFor:@"Calm"]);
    [ud() setBool:YES forKey:@"sov_session"];
    check([now(@"Calm", @"How should") isEqual:@"It slowly fades+I pick a limit"], @"both, set one by one, are both shown");
    [SovHomeAsk choose:pick(@"Calm", @"How should", @"I pick a limit")];
    check([now(@"Calm", @"How should") isEqual:@"I pick a limit"] && ![ud() boolForKey:@"sov_calm_drain"], @"and a tap keeps only that");
    check([[SovHomeAsk summaryFor:@"Your feed"] isEqual:@"No repeats"] || [[SovHomeAsk summaryFor:@"Your feed"] hasPrefix:@"No "] || ![SovHomeAsk summaryFor:@"Your feed"], [SovHomeAsk summaryFor:@"Your feed"] ?: @"nothing to say about the feed");
    [ud() setBool:YES forKey:@"sov_noLive"]; [ud() setBool:YES forKey:@"sov_dedupe"]; [SovHomeAsk put:pick(@"Your feed", @"What don", @"Photo posts") on:YES];
    check([[SovHomeAsk summaryFor:@"Your feed"] hasPrefix:@"No LIVEs, repeats, photo posts or "], [SovHomeAsk summaryFor:@"Your feed"]);
    [SovHomeAsk choose:pick(@"Your feed", @"How long", @"Under a minute")]; [SovHomeAsk put:pick(@"Your feed", @"What don", @"Photo posts") on:NO];
    check([now(@"Your feed", @"How long") isEqual:@"Under a minute"], @"photo posts are back, and the length stays");
    [ud() setObject:@30 forKey:@"sov_min_dur"]; check([SovHomeAsk chosen:question(@"Your feed", @"How long")].count == 0, @"a length of your own is none of the answers");
    [ud() setBool:NO forKey:@"sov_dropDisguised"]; check([SovHomeAsk chosen:question(@"Ads and shopping", @"What should")].count == 0, @"nor is a mix of ads");

    printf("-- the page\n");
    wipe();
    SovHomeAskScreen *s = [[SovHomeAskScreen alloc] initWithPage:@"Calm"]; [s loadViewIfNeeded];
    NSString *(^rows)(NSUInteger) = ^(NSUInteger i) { return [[s.sections[i][@"rows"] valueForKey:@"title"] componentsJoinedByString:@", "]; };
    check([rows(0) isEqual:@"How should your feed end?"], rows(0));
    [s pick:pick(@"Calm", @"How should", @"It slowly fades")];
    check([rows(0) isEqual:@"How should your feed end?, Start fading after, Fade the picture, How the picture fades, Fade the sound"], rows(0));
    [ud() setBool:NO forKey:@"sov_calm_color"]; [s refresh]; check(![rows(0) containsString:@"How the picture"], @"without the picture, how it fades is not asked");
    NSString *(^art)(void) = ^{ return (NSString *)pick(@"Calm", @"How should", @"It slowly fades")[@"art"]; };
    check([art() isEqual:@"fadesound"], art()); [ud() setBool:YES forKey:@"sov_calm_color"]; [ud() setInteger:3 forKey:@"sov_calm_drainHow"]; check([art() isEqual:@"fadeshrink"], @"the picture fades the way the videos will"); [ud() setInteger:0 forKey:@"sov_calm_drainHow"];
    [s pick:pick(@"Calm", @"How should", @"I pick a limit")]; check([rows(0) isEqual:@"How should your feed end?, Your limits, Follow the weather"], rows(0));
    [s pick:pick(@"Calm", @"What should", @"My feed stops")]; [ud() setBool:YES forKey:@"sov_calm_fade"]; [s refresh];
    check([rows(1) isEqual:@"What should happen at night?, Bedtime, How long the bedtime fade takes"], rows(1));
    check([[s.sections.lastObject[@"rows"][0] objectForKey:@"title"] isEqual:@"Every setting"], @"and every switch is one tap away");
    s = [[SovHomeAskScreen alloc] initWithPage:@"History"]; [s loadViewIfNeeded];
    [s pick:pick(@"History", @"How long", @"30 days")]; check([ud() integerForKey:@"sov_journalDays"] == 365, @"a shorter history asks before anything is deleted");
    [s pick:pick(@"History", @"How long", @"Forever")]; check([ud() integerForKey:@"sov_journalDays"] == 0, @"a longer one does not");

    printf("-- search\n");
    NSArray *(^found)(NSString *) = ^(NSString *t) { return [[SovHomeAsk search:t] valueForKey:@"ask"]; };
    check([found(@"feed stops") containsObject:@"How should your feed end?"] && [found(@"typing") isEqual:@[@"What shouldn\u2019t other people see?"]] && !found(@"zzzz").count && !found(@"").count, @"finds the question by its answers");
    printf(failed ? "%d FAILED\n" : "all good\n", failed); return failed != 0;
} }
