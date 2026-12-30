#import "SovereignPace.h"
#import "SovereignInspector.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"

static NSString *const kGaps = @"sov_player_gaps";
static NSString *const kTalk = @"sov_player_talk";
static NSString *const kWords = @"sov_player_words";

const double SovQuietRate = 2.2;                // not a speed TikTok has in a menu, so it can be told apart
static const double kMostTalk = 1.5;
static const double kAfter = 0.35;              // seconds of the video that stay normal after the last word: it rings on
static const double kBefore = 0.7;              // and before the next one. The engine is a moment late
static const double kShortest = 1.2;            // less than this between the two is not worth a change
static const double kWorth = 1;                 // seconds saved in a whole video, or it is left alone

#pragma mark - What TikTok measured

// AWEVideoMetaModel.volumeInfo is JSON as text: {"Metrics": {"AEDInfo": {"SpeechRatio":
// 0.82, "MusicRatio": 0.91, "SingingRatio": 0, ..}}}. On 12 of the 13 videos of the first map.
SovSound sovSoundOf(id model) {
    NSData *d = [sovString(sovValue(sovValue(model, @"video"), @"meta"), @"volumeInfo") dataUsingEncoding:NSUTF8StringEncoding];
    id v = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    for (NSString *key in @[@"Metrics", @"AEDInfo"]) v = [v isKindOfClass:[NSDictionary class]] ? v[key] : nil;
    double (^part)(NSString *) = ^double(NSString *key) {
        id n = [v isKindOfClass:[NSDictionary class]] ? v[key] : nil;
        double x = [n isKindOfClass:[NSNumber class]] || ([n isKindOfClass:[NSString class]] && [n length]) ? [n doubleValue] : -1;
        return isfinite(x) && x >= 0 && x <= 1 ? x : -1;
    };
    return (SovSound){part(@"SpeechRatio"), part(@"MusicRatio"), part(@"SingingRatio")};
}

static BOOL sovAboutMusic(NSArray<NSString *> *topics) {
    for (NSString *t in topics) if ([t rangeOfString:@"\\b(music|danc|sing|lip.?sync|karaoke|concert)" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].length) return YES;
    return NO;
}

#pragma mark - How fast they talk

double SovTalkRate(double words, double wanted) {
    if (words <= 0) return 1;
    // Steps of 0.05, less a little: 1.23, 1.28. TikTok's own menu has none of those, so a
    // speed somebody chose there is never taken for this one.
    double r = round(MIN(kMostTalk, wanted / words) * 20) / 20 - 0.02;
    return r < 1.07 ? 1 : r;
}

// Words, for writing with an alphabet and spaces. -1 for any other: a word there is not
// the same amount of talking. Long words count for more than one.
static double sovWordsIn(NSString *text) {
    static NSRegularExpression *known;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ known = [NSRegularExpression regularExpressionWithPattern:@"[\\p{Latin}\\p{Greek}\\p{Cyrillic}]" options:0 error:nil]; });
    NSUInteger letters = 0;
    for (NSUInteger i = 0; i < text.length; i++) letters += [NSCharacterSet.letterCharacterSet characterIsMember:[text characterAtIndex:i]];
    NSUInteger ours = [known numberOfMatchesInString:text options:0 range:NSMakeRange(0, text.length)];
    if (!letters || ours < letters * 0.9) return -1;
    __block NSUInteger words = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString *s, NSRange r, NSRange e, BOOL *stop) { words++; }];
    return MAX(words, letters / 5.0);
}

// "[music]", "(laughs)" and notes are not talking.
static BOOL sovIsSign(NSString *s) { return [s rangeOfString:@"^[\\[(*][^\\])*]*[\\])*]$" options:NSRegularExpressionSearch].length || [s containsString:@"\u266A"]; }
static BOOL sovIsTune(NSString *s) { return [s containsString:@"\u266A"] || (sovIsSign(s) && [s rangeOfString:@"music|sing|song" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].length); }

#pragma mark - One video

@interface SovPace ()
@property (nonatomic, readwrite, copy) NSArray<NSArray<NSNumber *> *> *quiet;
@property (nonatomic, readwrite) double saved, words;
@property (nonatomic, readwrite, copy) NSString *why;
@end

@implementation SovPace

// How fast the talking itself is: pauses longer than a second are between lines, not in them.
+ (double)p_wordsAMinute:(NSArray<SovSaidLine *> *)lines {
    double seconds = 0;
    NSMutableArray *text = [NSMutableArray array];
    for (SovSaidLine *l in lines) {
        if (l.end <= l.start || sovIsSign(l.text)) continue;
        seconds += l.end - l.start;
        [text addObject:l.text];
    }
    double words = sovWordsIn([text componentsJoinedByString:@" "]);
    if (words < 25 || seconds < 8) return 0;               // too little to judge by
    double rate = words * 60 / seconds;
    return rate >= 70 && rate <= 330 ? rate : 0;           // nobody talks like that: the times are off
}

+ (instancetype)paceOf:(NSArray<SovSaidLine *> *)lines length:(double)length sound:(SovSound)sound topics:(NSArray<NSString *> *)topics {
    SovPace *me = [self new];
    me.quiet = @[];
    double spoken = 0, silent = 0, last = 0;
    BOOL tune = NO, timed = lines.count > 0;
    NSMutableArray *gaps = [NSMutableArray array];
    void (^gap)(double, double) = ^(double from, double to) {
        if (to - from >= kShortest) [gaps addObject:@[@(from), @(to)]];
    };
    for (SovSaidLine *l in lines) {
        tune |= sovIsTune(l.text);
        timed &= l.end > 0;
        if (sovIsSign(l.text) || l.end <= l.start) continue;
        if (l.start > last) silent += l.start - last;
        gap(last > 0 ? last + kAfter : 0, l.start - kBefore);
        spoken += MAX(0, l.end - MAX(last, l.start));
        last = MAX(last, l.end);
    }
    if (length > last) { silent += length - last; gap(last + kAfter, length - 0.3); }

    NSString *found = [NSString stringWithFormat:@"speech %.2f, music %.2f, singing %.2f, words over %.0f of %.0f s", sound.speech, sound.music, sound.singing, spoken, length];
    NSString *(^no)(NSString *) = ^(NSString *reason) { return [NSString stringWithFormat:@"left alone, %@ (%@)", reason, found]; };
    if (!timed) { me.why = no(@"no times"); return me; }
    if (length < 5 || spoken <= 0) { me.why = no(@"nothing to go by"); return me; }
    // Without TikTok's measurement a song with its words as captions looks like talking.
    if (sound.speech < 0) { me.why = no(@"the sound was not measured"); return me; }
    if (tune || sound.singing > 0.15 || sovAboutMusic(topics)) { me.why = no(@"music"); return me; }

    if (sound.speech >= 0.7) me.words = [self p_wordsAMinute:lines];

    // The words have to fill most of it, and TikTok has to agree: if it heard much more
    // talking than was written down, somebody is speaking in those gaps.
    NSString *skip = nil;
    if (sound.speech < 0.6 || spoken < length * 0.5) skip = @"not mostly talking";
    else if (sound.music > 0.3) skip = @"music under it";
    else if (silent / length > 1 - sound.speech + 0.25) skip = @"more talking than captions";
    double saved = 0;
    for (NSArray<NSNumber *> *g in gaps) saved += (g[1].doubleValue - g[0].doubleValue) * (1 - 1 / SovQuietRate);
    if (!skip && saved < kWorth) skip = @"hardly any";
    if (!skip) { me.quiet = gaps; me.saved = saved; }
    me.why = [NSString stringWithFormat:@"%.0f words a minute, dead air: %@ (%@)", me.words, skip ?: [NSString stringWithFormat:@"%lu, worth %.1f s", (unsigned long)gaps.count, saved], found];
    return me;
}
@end

#pragma mark - The video on screen

@interface SovereignPace ()
@property (nonatomic, strong, readwrite) SovPace *pace;
@property (nonatomic, copy) NSString *item;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation SovereignPace

+ (instancetype)shared {
    static SovereignPace *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

static double sovWanted(void) {
    double n = [NSUserDefaults.standardUserDefaults doubleForKey:kWords];
    return n >= 100 && n <= 300 ? n : 180;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kGaps: @NO, kTalk: @NO, kWords: @180}];
    [NSNotificationCenter.defaultCenter addObserver:[self shared] selector:@selector(shown) name:SovPlayerShownNotification object:nil];
    [SovereignRegistry addSection:@"Talking speed" rows:@[
        @{@"key": kGaps, @"title": @"Speed up the quiet parts", @"needs": @"sov_spoken", @"yields": @"sov_oneSpeed", @"skip": @"Changes how fast videos play", @"keep": @YES,
          @"detail": @"Plays a video faster while nobody\u2019s talking. Only works in videos with a lot of talking and no music."},
        @{@"key": kTalk, @"title": @"Speed up slow talkers", @"needs": @"sov_spoken", @"yields": @"sov_oneSpeed", @"skip": @"Changes how fast videos play", @"keep": @YES,
          @"detail": @"Plays videos up to 1.5x faster when someone talks slowly. If you picked a speed yourself, Sovereign uses that."},
        @{@"key": kWords, @"title": @"Words a minute", @"needs": kTalk, @"default": @180,
          @"choices": @[@[@"160, calm", @160], @[@"180", @180], @[@"200", @200], @[@"220, fast", @220]]},
    ]];
}

static BOOL sovWants(NSString *key) { return [SovereignManager on:key] && [SovereignSpoken isOn]; }

// Another video, or this one again after another screen.
- (void)shown {
    [self.timer invalidate];
    self.timer = nil;
    self.pace = nil;
    self.item = nil;
    id<SovFeedPlayer> player = SovereignPlayer.shared.player;
    id model = [player model];
    NSString *item = sovIsVideo(model) ? sovString(model, @"itemID") : nil;
    if (!item || !(sovWants(kGaps) || sovWants(kTalk))) return;
    self.item = item;
    __weak id weakModel = model;
    __weak SovereignPace *weak = self;
    self.timer = [NSTimer timerWithTimeInterval:SovSpokenLook repeats:NO block:^(NSTimer *t) { [weak p_read:weakModel]; }];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)p_read:(id)model {
    NSString *item = self.item;
    if (!model || !item) return;
    [SovereignSpoken.shared read:model again:NO then:^(SovSaidVideo *v) {
        double length = SovereignPlayer.shared.duration;
        if (![item isEqualToString:self.item] || ![v.item isEqualToString:item] || self.pace || v.state != SovSaidReady || ![self p_here]) return;
        self.pace = [SovPace paceOf:v.lines length:length sound:sovSoundOf(model) topics:[SovereignReceipts topicsForModel:model]];
        static int left = 60;
        if (left-- > 0) [SovereignInspector log:[@"pace: " stringByAppendingString:self.pace.why]];
        if (self.pace.quiet.count || SovTalkRate(self.pace.words, 220) > 1) [self p_again:[self look]];
    }];
}

- (BOOL)p_here { return self.item && [sovString([SovereignPlayer.shared.player model], @"itemID") isEqualToString:self.item]; }

- (void)p_again:(NSTimeInterval)seconds {
    [self.timer invalidate];
    self.timer = nil;
    if (seconds <= 0) return;
    __weak SovereignPace *weak = self;
    self.timer = [NSTimer timerWithTimeInterval:seconds repeats:NO block:^(NSTimer *t) { [weak p_again:[weak look]]; }];
    self.timer.tolerance = seconds * 0.1;
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (NSTimeInterval)look {
    SovereignPlayer *p = SovereignPlayer.shared;
    if (!self.pace || ![self p_here]) return 0;
    if (![p.player isPlaying] || p.rateIsYours) return 0.5;

    // Repeating a part, or stepping through it, is listening closely. Leave the time alone.
    double talk = !p.looping && sovWants(kTalk) ? SovTalkRate(self.pace.words, sovWanted()) : 1;
    double t = p.time, want = talk, next = 60;
    BOOL quiet = NO;
    if (sovWants(kGaps) && !p.looping && !p.onTick) {
        for (NSArray<NSNumber *> *g in self.pace.quiet) {
            if (t >= g[1].doubleValue - 0.02) continue;
            quiet = t >= g[0].doubleValue - 0.02;
            next = g[quiet ? 1 : 0].doubleValue - t;
            if (quiet) want = SovQuietRate;
            break;
        }
    }
    // Not in one jump. Slowly while somebody talks; at once when they are about to.
    double now = p.rate, most = quiet || now > want ? 0.65 : 0.2;
    if (fabs(want - now) > 0.011) {
        now = fabs(want - now) <= most ? want : now + copysign(most, want - now);
        [p paceAt:now];
    }
    double again = fabs(want - now) <= 0.011 ? (now > talk + 0.011 ? 0.1 : 0.5) : most > 0.5 ? 0.12 : 0.4;   // fast: look often, you may have moved the bar
    return MAX(0.02, MIN(again, next / now));
}

+ (NSString *)noteFor:(NSArray<SovSaidLine *> *)lines {
    double words = [SovPace p_wordsAMinute:lines];
    return words > 0 ? [NSString stringWithFormat:@"This person says about %.0f words a minute.", round(words / 10) * 10] : nil;
}
@end
