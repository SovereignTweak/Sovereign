// Voice commands: which words count, when the microphone is open, and that everything
// closes. No sound is involved: the microphone here only counts. tests/run.sh voice
#import "../src/SovereignVoice.h"
#import <AVFoundation/AVFoundation.h>
#import "../src/SovereignCore.h"
#import "../src/SovereignHands.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSpoken.h"
#import "../src/Settings/SovHomeCatalog.h"

@interface AWEAwemeModel : NSObject @property NSString *itemID; @end
@implementation AWEAwemeModel @end
@interface AWENewFeedTableViewController : UIViewController @property (strong) AWEAwemeModel *currentAweme; @end
@implementation AWENewFeedTableViewController @end
@interface FakePlayer : NSObject @property BOOL isPlaying; @property (strong) AWEAwemeModel *model; @property double currentPlaybackTime, duration, playbackRate; @end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v {}
@end
@interface FakeMic : SovVoiceMic @property int opened, closed, again; @end
@implementation FakeMic
- (void)open { self.opened++; }
- (void)close { self.closed++; }
- (void)startAgain { self.again++; }
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void settle(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]]; }
static NSString *name(SovHand h) { return @[@"-", @"next", @"back", @"pause", @"play"][h]; }

// "0 next" : at 0 s the recognizer has understood "next". Then ask until `until`.
static NSString *hear(SovVoiceEar *ear, NSArray<NSString *> *said, double until) {
    NSMutableArray *got = [NSMutableArray array];
    NSUInteger i = 0;
    for (double t = 0; t <= until + 1e-6; t += 0.05) {
        while (i < said.count && said[i].doubleValue <= t + 1e-6) { NSRange r = [said[i] rangeOfString:@" "]; [ear heard:[said[i] substringFromIndex:NSMaxRange(r)] at:t]; i++; }
        SovHand h = [ear commandAt:t];
        if (h) [got addObject:name(h)];
    }
    return got.count ? [got componentsJoinedByString:@" "] : @"-";
}
static void hears(NSArray *said, NSString *want, NSString *what) {
    NSString *got = hear([SovVoiceEar new], said, 4);
    check([got isEqual:want], [got isEqual:want] ? what : [NSString stringWithFormat:@"%@: wanted %@, got %@", what, want, got]);
}
static NSArray<SovSaidLine *> *captions(void) {
    return @[[SovSaidLine at:0 text:@"Hi, today we make bread."], [SovSaidLine at:4 text:@"The next step is to let it rest, then go back and play with the dough"], [SovSaidLine at:14 text:@"Next!"]];
}

int main(void) { @autoreleasepool {
    // --- which words -------------------------------------------------------------------
    hears(@[@"0 Next"], @"next", @"next");
    hears(@[@"0 back"], @"back", @"back");
    hears(@[@"0 Pause."], @"pause", @"pause, with whatever punctuation");
    hears(@[@"0 play"], @"play", @"play");
    hears(@[@"0 next", @"0.2 next video", @"0.4 next video please"], @"next", @"politely");
    hears(@[@"0 play", @"0.2 play the", @"0.3 play the next", @"0.5 play the next one"], @"next", @"play the next one");
    hears(@[@"0 go", @"0.2 go back"], @"back", @"go back");
    hears(@[@"0 next", @"0.3 next week"], @"-", @"next week is not next");
    hears(@[@"0 what's", @"0.2 what's next"], @"-", @"nor is what's next");
    hears(@[@"0 pause", @"0.2 pause play"], @"-", @"two that do not go together are neither");
    hears(@[@"0 okay"], @"-", @"being polite is not a command");
    hears(@[@"0 necks", @"0.2 next"], @"next", @"it may change its mind");
    hears(@[@"0 next", @"0.2 text"], @"-", @"either way");
    hears(@[@"0 next", @"0.5 next", @"1 Next", @"1.5 next."], @"next", @"once, however often it is repeated to us");
    hears(@[@"0 next", @"2 next next"], @"next next", @"twice if it is said twice");
    hears(@[@"0 so", @"0.2 so I", @"0.4 so I told", @"0.6 so I told him", @"2 so I told him next"], @"next", @"after a silence, a word on its own");
    hears(@[@"0 so I told him", @"2 next"], @"next", @"also when the recognizer began at nothing without saying so");
    hears(@[@"0 so I told him", @"0.3 I told him"], @"-", @"a correction is not a new sentence");
    hears(@[@"0 one two three four next"], @"-", @"not at the end of a sentence");
    hears(@[@"0 "], @"-", @"nothing is nothing");
    SovVoiceEar *ear = [SovVoiceEar new];
    [ear heard:nil at:0];
    check(ear.quiet && ![ear commandAt:1], @"also as nil");
    [ear heard:@"next" at:1];
    check(!ear.quiet && ![ear commandAt:1.3] && !ear.quiet, @"it waits before it answers");
    check([ear commandAt:1.5] == SovHandNext && ear.quiet && ![ear commandAt:1.6], @"and answers once");

    // --- what the video says ---------------------------------------------------------------
    NSArray *lines = captions();
    check(SovVoiceSpoken(lines, @"next", 5) && SovVoiceSpoken(lines, @"next", 6.5), @"\"next\" in the captions, now or a moment ago");
    check(!SovVoiceSpoken(lines, @"next", 1) && !SovVoiceSpoken(lines, @"next", 10), @"not long before or after");
    check(SovVoiceSpoken(lines, @"next", 14.5) && !SovVoiceSpoken(lines, @"next", 20), @"a one word line");
    check(!SovVoiceSpoken(lines, @"pause", 5) && !SovVoiceSpoken(nil, @"next", 5) && !SovVoiceSpoken(@[], @"next", 5), @"other words, or no captions");
    __block double at = 0;                       // where the video is when the test starts
    BOOL (^spoken)(NSString *, NSTimeInterval) = ^BOOL(NSString *w, NSTimeInterval ago) { return NO; };
    NSString *(^with)(double, NSArray *) = ^(double start, NSArray *said) {
        // `ago` is taken from the moment of asking, so follow the clock of hear().
        SovVoiceEar *e = [SovVoiceEar new];
        __block double now = 0;
        e.spoken = ^BOOL(NSString *w, NSTimeInterval ago) { return SovVoiceSpoken(lines, w, start + now - ago); };
        NSMutableArray *got = [NSMutableArray array];
        NSUInteger i = 0;
        for (now = 0; now <= 4; now += 0.05) {
            while (i < said.count && [said[i] doubleValue] <= now + 1e-6) { NSRange r = [said[i] rangeOfString:@" "]; [e heard:[said[i] substringFromIndex:NSMaxRange(r)] at:now]; i++; }
            SovHand h = [e commandAt:now];
            if (h) [got addObject:name(h)];
        }
        return got.count ? [got componentsJoinedByString:@" "] : @"-";
    };
    check([with(4.3, @[@"0 the", @"0.2 the next", @"0.4 the next step"]) isEqual:@"-"], @"the video saying \"the next step\" does nothing");
    check([with(14.2, @[@"0 next"]) isEqual:@"-"], @"nor the video saying only \"Next!\"");
    check([with(4.3, @[@"0 the next", @"0.2 the next step", @"0.4 the next step pause", @"0.8 the next step pause is", @"1.2 the next step pause is to"]) isEqual:@"pause"], @"you, in the middle of what the video says");
    check([with(20, @[@"0 next"]) isEqual:@"next"], @"\"next\" when the video is not saying it");

    // --- when it is open -------------------------------------------------------------------------
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    check(![SovereignVoice on], @"off until you turn it on");

    AWENewFeedTableViewController *feed = [AWENewFeedTableViewController new];
    feed.currentAweme = [AWEAwemeModel new];
    feed.currentAweme.itemID = @"7514830000000000001";
    __block BOOL front = YES, speaker = YES, active = YES;
    __block NSString *refusal = nil;
    __block int asked = 0;
    __block double now = 100;
    __block NSMutableArray *acted = [NSMutableArray array];
    [SovereignHands shared].clear = ^(UIViewController *p) { return front; };
    SovereignVoice *V = [SovereignVoice shared];
    FakeMic *mic = [FakeMic new];
    V.mic = mic;
    V.ask = ^(void (^done)(NSString *)) { asked++; done(refusal); };
    V.speaker = ^{ return speaker; };
    V.active = ^{ return active; };
    V.clock = ^{ return now; };
    V.act = ^(SovHand h, UIViewController *f) { [acted addObject:name(h)]; return (BOOL)(f == feed); };

    [V listening:YES on:feed];
    check(!mic.opened && !asked, @"off: Listen opens nothing and asks nothing");
    refusal = @"The microphone is off for TikTok in iOS Settings.";
    __block NSString *said = @"";
    [V turnOn:YES then:^(NSString *problem) { said = problem; }];
    check([said isEqual:refusal] && ![SovereignVoice on] && !mic.opened, @"refused: the switch stays off and says why");
    refusal = nil;
    [V listening:NO on:feed];
    [V turnOn:YES then:^(NSString *problem) { said = problem; }];
    check(!said && [SovereignVoice on] && !mic.opened, @"allowed: on, and closed until you listen");
    [V listening:YES on:feed];
    check(mic.opened == 1 && !V.open, @"Listen opens it");
    [V listening:YES on:feed]; [V listening:YES on:feed];
    check(mic.opened == 1, @"once");
    mic.news(SovMicStarted, nil); settle();
    check(V.open && [V.note isEqual:@"You can say \u201Cnext\u201D, \u201Cback\u201D, \u201Cpause\u201D or \u201Cplay\u201D"], @"open, and it says what to say");
    now += 7; check(!V.note, @"for a moment");
    void (^say)(NSString *) = ^(NSString *text) { mic.news(SovMicWords, text); [V look]; now += 0.5; [V look]; };
    say(@"next");
    check([acted isEqual:@[@"next"]] && [V.note isEqual:@"Next"] && mic.again == 1, @"next: done, shown, and the recognizer starts afresh");
    say(@"next video");
    check(acted.count == 1, @"what still comes from before does not count");
    mic.news(SovMicStarted, nil); say(@"pause");
    check([acted isEqual:(@[@"next", @"pause"])], @"then the next one does");
    mic.news(SovMicStarted, nil);
    int again = mic.again;
    now += 49; [V look]; check(mic.again == again, @"for 50 seconds it is left alone");
    now += 2; [V look]; check(mic.again == again + 1, @"then it is started again, as iOS wants");
    [V look]; check(mic.again == again + 1, @"once");
    mic.news(SovMicStarted, nil); now += 49.9; mic.news(SovMicWords, @"so"); now += 0.2; [V look];
    check(mic.again == again + 1, @"not in the middle of a word");
    now += 9; [V look]; check(mic.again == again + 2, @"but not for ever");
    mic.news(SovMicStarted, nil);

    speaker = NO;
    [NSNotificationCenter.defaultCenter postNotificationName:AVAudioSessionRouteChangeNotification object:nil]; settle();
    check(!V.open && mic.closed == 1, @"headphones: closed at once");
    [V listening:YES on:feed]; check(mic.opened == 1, @"and stays closed");
    speaker = YES; [V listening:YES on:feed]; check(mic.opened == 2, @"without them it opens again");
    mic.news(SovMicStarted, nil);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    check(!V.open && mic.closed == 2, @"TikTok leaves the screen: closed, before it is gone");
    active = NO; [V listening:YES on:feed]; check(mic.opened == 2, @"nothing opens in the background");
    active = YES; [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    check(mic.opened == 3, @"back in front it goes on, as Listen does");
    front = NO; [V listening:YES on:feed]; check(mic.closed == 3, @"closed while you look at something else");
    front = YES; [V listening:YES on:feed]; mic.news(SovMicStarted, nil);
    [V listening:NO on:feed]; check(mic.closed == 4 && !V.open, @"Listen ends: closed");
    mic.news(SovMicWords, @"next"); now += 1; [V look];
    check(acted.count == 2, @"and deaf");

    [V listening:YES on:feed]; mic.news(SovMicStarted, nil);
    mic.news(SovMicFailed, @"recognizer: kLSRErrorDomain 300"); settle();
    check(!V.open && V.problem.length && [V.note isEqual:@"Voice commands are off"], @"an error ends it, and says so");
    int opened = mic.opened;
    [V listening:YES on:feed]; check(mic.opened == opened, @"it does not try again by itself");
    [V listening:NO on:feed]; [V listening:YES on:feed];
    check(mic.opened == opened + 1 && !V.problem, @"but with the next Listen");
    for (int i = 0; i < 3; i++) { mic.news(SovMicStarted, nil); mic.news(SovMicTaken, nil); [V listening:YES on:feed]; }
    check(mic.opened == opened + 4, @"when TikTok takes the sound back it opens again");
    mic.news(SovMicTaken, nil); [V listening:YES on:feed];
    check(mic.opened == opened + 4 && V.problem.length, @"three times, then it gives in");
    [V listening:NO on:feed]; [V listening:YES on:feed]; mic.news(SovMicStarted, nil);
    int closed = mic.closed;
    [ud setBool:NO forKey:@"sov_player_voice"]; [V listening:YES on:feed];
    check(mic.closed == closed + 1, @"the switch closes it");
    [ud setBool:YES forKey:@"sov_player_voice"];
    [V listening:NO on:feed];

    // --- with Listen itself ------------------------------------------------------------------------
    [SovereignListen install];
    SovHomeRow *row = [SovHomeCatalog rowForKey:@"sov_player_voice"];
    check(row != nil, @"it has a row of its own");
    [ud setBool:NO forKey:@"sov_player_voice"];
    BOOL inPreset = NO;
    for (NSDictionary *p in [SovHomeCatalog presets]) for (SovHomeChange *c in [SovHomeCatalog changesTo:p[@"values"]]) if ([c.key isEqual:@"sov_player_voice"]) inPreset = YES;
    check(!inPreset, @"no preset opens a microphone");
    [ud setBool:YES forKey:@"sov_player_voice"];
    opened = mic.opened; closed = mic.closed;
    SovereignListen *L = [SovereignListen shared];
    [L setValue:feed forKey:@"feed"];
    [L startFor:0]; check(mic.opened == opened + 1, @"starting Listen opens it");
    [L stop]; check(mic.closed == closed + 1, @"stopping Listen closes it");

    // --- the real one, as far as it goes here: a program without the two lines in its Info.plist ------
    __block NSString *why = nil;
    [SovVoiceMic ask:^(NSString *problem) { why = problem; }];
    settle();
    check([why containsString:@"ask to use your microphone"], @"without the lines iOS wants, it does not even ask");
    printf(failed ? "\n%d failed\n" : "\nall ok\n", failed);
    return failed != 0;
} }
