// Get to the point: what the model is asked, and what is made of its answer. tests/run.sh point
#import "../src/SovereignPoint.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSpoken.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignJournal.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEVideoMetaModel, @property NSString *volumeInfo;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property AWEVideoMetaModel *meta; @property id cla;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEVideoModel *video; @property id photoAlbum, live;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(id a, id b) { check(a == b || [a isEqual:b], [NSString stringWithFormat:@"%@%@", b, a == b || [a isEqual:b] ? @"" : [NSString stringWithFormat:@"  but got %@", a]]); }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSArray<SovSaidLine *> *lines(int n, double each) {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < n; i++) [a addObject:[SovSaidLine at:i * each text:[NSString stringWithFormat:@"this is what line %d says about the soup", i + 1]]];
    return a;
}
static AWEAwemeModel *video(double seconds, double speech) {
    static long long n = 7514830000000000000;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(n++).stringValue;
    m.descriptionString = @"You won't believe what goes in here";
    m.video = [AWEVideoModel new];
    m.video.duration = @(seconds * 1000);
    m.video.meta = [AWEVideoMetaModel new];
    m.video.meta.volumeInfo = [NSString stringWithFormat:@"{\"Metrics\":{\"AEDInfo\":{\"SpeechRatio\":%g}}}", speech];
    return m;
}
// The captions come from here.
static NSArray<SovSaidLine *> *said;
static void fakeRead(id self, SEL _cmd, id model, BOOL again, void (^done)(SovSaidVideo *)) {
    SovSaidVideo *v = [SovSaidVideo new];
    v.item = [model valueForKey:@"itemID"]; v.state = said ? SovSaidReady : SovSaidNothing; v.lines = said;
    dispatch_async(dispatch_get_main_queue(), ^{ done(v); });
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    NSArray *few = lines(20, 5);

    // --- what is asked ---
    NSArray *cut = [SovPoint partsOf:few], *t = [SovPoint textsFor:cut];
    check(cut.count == 8 && t.count == 1 && [t[0] hasPrefix:@"1: this is"] && [t[0] containsString:@"\n8: "] && [[cut valueForKeyPath:@"@unionOfArrays.self"] count] == 20, @"in eight parts, nothing left out");
    check([SovPoint partsOf:lines(3, 1)].count == 3 && [SovPoint partsOf:@[]].count == 0, @"three at least, none of nothing");
    NSArray *big = [SovPoint partsOf:lines(900, 1)]; t = [SovPoint textsFor:big];
    check(t.count == 4 && big.count == 36 && [t[1] hasPrefix:@"10: "] && [t[0] length] <= 9000, @"a long one takes four questions, numbered through");

    // --- what is made of an answer ---
    NSMutableArray *soup = [NSMutableArray array];
    NSArray *talk = @[@"everybody asks how the broth gets so dark", @"I roast four pounds of beef bones", @"but honestly that is not it", @"it simmers for nine hours", @"you take two onions and you burn them black", @"right at the end two tablespoons of fish sauce go in", @"that is the whole secret", @"burnt onion and fish sauce", @"now taste that oh my god"];
    for (NSUInteger k = 0; k < talk.count; k++) [soup addObject:[SovSaidLine at:k * 10 text:talk[k]]];
    NSArray *p3 = [SovPoint partsOf:soup];
    SovPoint *p = [SovPoint pointFrom:@"1 | He roasts the bones\n2 | It simmers, the onions burn\n3 | Fish sauce goes in\nGIST: Burnt onions and fish sauce make the broth dark." parts:p3];
    same(p.gist, @"Burnt onions and fish sauce make the broth dark.");
    check(p.moments.count == 3 && p.moments[0].at == 0 && p.moments[1].at == ((SovSaidLine *)p3[1][0]).start, @"the parts become seconds");
    check(p.at == 70, [NSString stringWithFormat:@"and it jumps to where that is said: %.0f s", p.at]);
    check([p.quote containsString:@"burnt onion and fish sauce"], p.quote);
    NSMutableArray *myth = [NSMutableArray array];
    for (NSString *x in @[@"my grandma always said if you crack your knuckles you'll get arthritis", @"so is it true", @"a doctor wanted to know", @"so for sixty years he cracked the knuckles of his left hand", @"and never the right one", @"about thirty six thousand times", @"and at the end he checked both hands", @"no arthritis in either one", @"the sound is just gas bubbles", @"so crack away, sorry grandma"]) [myth addObject:[SovSaidLine at:myth.count * 5 text:x]];
    check([SovPoint lineFor:@"Cracking knuckles does not cause arthritis." in:myth] == 7, @"it goes to the answer, not to where it is asked");
    p = [SovPoint pointFrom:@"**1** | no\n- Part 2 \u2013 It simmers\n* [3]: Fish sauce\n\n**GIST:** \"Fish sauce.\"" parts:p3];
    check([p.gist isEqual:@"Fish sauce."] && p.moments.count >= 2, @"with stars, dashes and brackets: the same");
    p = [SovPoint pointFrom:@"1 | He roasts  \n2 | It simmers  \n3 | Fish sauce  \n\nThe video shows that burnt onions and fish sauce make it dark." parts:p3];
    same(p.gist, @"Burnt onions and fish sauce make it dark.");
    p = [SovPoint pointFrom:@"0 | nothing\n44 | nothing\n2 | something\n2 | the same\nGIST: Zebras xylophone." parts:p3];
    check(p.at == -1 && p.moments.count == 1, @"parts that are not there are left out, and a sentence about nothing leads nowhere");
    check(![SovPoint pointFrom:@"I'm sorry, I can't help with that." parts:p3] && ![SovPoint pointFrom:nil parts:p3] && ![SovPoint pointFrom:@"" parts:@[]], @"no answer is no answer");
    p = [SovPoint pointFrom:[@"GIST: " stringByPaddingToLength:900 withString:@"word " startingAtIndex:0] parts:p3];
    check(p.gist.length < 245, @"it does not go on for ever");

    // --- which videos ---
    check([SovereignPoint suits:video(60, 0.9)] && ![SovereignPoint suits:video(20, 0.9)] && ![SovereignPoint suits:video(60, 0.1)], @"long ones with talking");

    // --- the whole way ---
    Method m = class_getInstanceMethod([SovereignSpoken class], @selector(read:again:then:));
    method_setImplementation(m, (IMP)fakeRead);
    __block int asked = 0; __block NSString *last = nil, *reply = @"1 | Garlic\n2 | Sauce\nGIST: Fish sauce.";
    SovereignPoint.asker = ^(NSString *prompt, void (^done)(NSString *, NSString *)) {
        asked++; last = prompt;
        NSString *r = reply;
        dispatch_async(dispatch_get_main_queue(), ^{ done(r, r ? nil : @"May contain sensitive content"); });
    };
    check([SovereignPoint canAsk], @"the model is there");
    said = few;
    AWEAwemeModel *v = video(100, 0.9);
    __block SovPoint *got = nil; __block NSString *why = nil; __block int told = 0;
    void (^take)(SovPoint *, NSString *) = ^(SovPoint *x, NSString *y) { got = x; why = y; told++; };
    for (int i = 0; i < 40; i++) { [SovereignPoint find:i ? video(100, 0.9) : v then:take]; pump(0.02); }
    check(told == 40 && got && !why && asked == 40, @"forty in a row, each answered once");
    check([last containsString:@"You won't believe"] && [last containsString:@"line 20 says"], @"the maker's title and all lines are in the question");
    [SovereignPoint find:v then:take];
    check(told == 41 && asked == 40, @"known already: at once, and not asked again");
    reply = nil;
    [SovereignPoint find:video(100, 0.9) then:take]; pump(0.05);
    check(!got && [why containsString:@"talk about this one"], why);
    said = nil;
    [SovereignPoint find:video(100, 0.9) then:take]; pump(0.05);
    check(!got && [why containsString:@"no captions"], why);
    said = lines(600, 1); reply = @"3 | a\n12 | b\n21 | c\n30 | d\nGIST: Part."; asked = 0;
    [SovereignPoint find:video(600, 0.9) then:take]; pump(0.2);
    check(asked == 4 && got.moments.count > 3, [NSString stringWithFormat:@"a long one is asked in parts and joined (%d, %lu moments)", asked, (unsigned long)got.moments.count]);
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed;
} }
