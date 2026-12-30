#import "SovereignVoice.h"
#import "SovereignCore.h"
#import "SovereignHands.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSpoken.h"
#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>
#import <objc/message.h>

NSNotificationName const SovVoiceChangedNotification = @"SovVoiceChanged";
static NSString *const kVoice = @"sov_player_voice";

#pragma mark - Which words count

static const NSTimeInterval kSettle = 0.45;     // a word stands this long before it counts: "next" may become "next week"
static const NSTimeInterval kGap = 0.8;         // words further apart do not belong together
static const NSTimeInterval kAfresh = 0.8;      // after such a pause a recognizer may begin again at nothing

static NSArray<NSString *> *sovWords(NSString *text) {
    NSString *s = [[text ?: @"" lowercaseString] stringByReplacingOccurrencesOfString:@"\u2019" withString:@"'"];
    NSMutableCharacterSet *in = [NSCharacterSet.alphanumericCharacterSet mutableCopy];
    [in addCharactersInString:@"'"];
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *w in [s componentsSeparatedByCharactersInSet:in.invertedSet]) if (w.length) [words addObject:w];
    return words;
}

@implementation SovVoiceEar {
    NSArray<NSString *> *_words;
    NSMutableArray<NSNumber *> *_times;         // when each of them came
    NSUInteger _done;                           // so many have been judged
    NSTimeInterval _changed;
}
- (instancetype)init {
    if ((self = [super init])) { _words = @[]; _times = [NSMutableArray array]; }
    return self;
}
- (BOOL)quiet { return _done >= _words.count; }

- (void)heard:(NSString *)text at:(NSTimeInterval)now {
    NSArray<NSString *> *words = sovWords(text);
    NSUInteger same = 0;
    while (same < words.count && same < _words.count && [words[same] isEqualToString:_words[same]]) same++;
    if (same == words.count && same == _words.count) return;
    BOOL afresh = same == 0 && words.count <= _words.count && now - _changed > kAfresh;
    _done = afresh ? 0 : MIN(_done, words.count);
    [_times removeObjectsInRange:NSMakeRange(same, _times.count - same)];
    while (_times.count < words.count) [_times addObject:@(now)];
    _words = words;
    _changed = now;
}

- (SovHand)commandAt:(NSTimeInterval)now {
    NSMutableArray<NSString *> *alone = [NSMutableArray array];     // what the video did not say, the last few words of it
    NSTimeInterval last = -INFINITY;
    for (NSUInteger i = _done; i < _words.count; i++) {
        NSTimeInterval t = _times[i].doubleValue;
        if (self.spoken && self.spoken(_words[i], now - t)) continue;
        if (t - last > kGap) [alone removeAllObjects];
        [alone addObject:_words[i]];
        last = t;
    }
    SovHand hand = alone.count && now - last >= kSettle ? [SovVoiceEar commandIn:alone] : SovHandNone;
    if (hand || now - _changed >= kSettle) _done = _words.count;
    return hand;
}

+ (SovHand)commandIn:(NSArray<NSString *> *)words {
    static NSDictionary<NSString *, NSNumber *> *hands;
    static NSSet<NSString *> *polite;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hands = @{@"next": @(SovHandNext), @"back": @(SovHandBack), @"previous": @(SovHandBack), @"play": @(SovHandPlay),
                  @"pause": @(SovHandPause), @"paws": @(SovHandPause)};     // the same sound
        polite = [NSSet setWithArray:@[@"the", @"video", @"one", @"please", @"go", @"it", @"to", @"hey", @"ok", @"okay", @"now"]];
    });
    if (words.count > 4) return SovHandNone;
    SovHand hand = SovHandNone;
    for (NSString *w in words) {
        if ([polite containsObject:w]) continue;
        SovHand h = [hands[w] integerValue];
        if (!h || (hand && h != hand && h != SovHandPlay && hand != SovHandPlay)) return SovHandNone;
        if ((h == SovHandPause && hand == SovHandPlay) || (h == SovHandPlay && hand == SovHandPause)) return SovHandNone;
        if (!hand || h != SovHandPlay) hand = h;                            // "play the next one"
    }
    return hand;
}
@end

BOOL SovVoiceSpoken(NSArray<SovSaidLine *> *lines, NSString *word, double time) {
    for (NSUInteger i = 0; i < lines.count; i++) {
        double start = lines[i].start;
        if (start > time + 1.5) break;
        double next = i + 1 < lines.count ? lines[i + 1].start : INFINITY;
        NSArray<NSString *> *words = sovWords(lines[i].text);
        double end = MIN(next, start + MAX(1, words.count * 0.55));
        if (end < time - 6) continue;
        for (NSUInteger k = 0; k < words.count; k++) {
            if (![words[k] isEqualToString:word]) continue;
            double at = start + (end - start) * k / words.count;
            if (time > at - 1.2 && time < at + 3) return YES;                // the recognizer is a little behind
        }
    }
    return NO;
}

#pragma mark - The microphone

// Speech.framework, loaded when it is first needed: TikTok does not use it, and it would
// only make the app open more slowly. Written out here, as the SDK for this build lacks it.
@protocol SovTranscription <NSObject> - (NSString *)formattedString; @end
@protocol SovSpeechResult <NSObject> - (id<SovTranscription>)bestTranscription; - (BOOL)isFinal; @end
@protocol SovSpeechTask <NSObject> - (void)cancel; @end
@protocol SovSpeechRequest <NSObject>            // SFSpeechAudioBufferRecognitionRequest
@property (nonatomic) BOOL shouldReportPartialResults, requiresOnDeviceRecognition;
@property (nonatomic) NSInteger taskHint;
@property (nonatomic, copy) NSArray<NSString *> *contextualStrings;
- (void)appendAudioPCMBuffer:(AVAudioPCMBuffer *)buffer;
- (void)endAudio;
@end
@protocol SovRecognizer <NSObject>               // SFSpeechRecognizer
- (instancetype)initWithLocale:(NSLocale *)locale;
- (BOOL)isAvailable;
- (BOOL)supportsOnDeviceRecognition;
- (id<SovSpeechTask>)recognitionTaskWithRequest:(id)request resultHandler:(void (^)(id<SovSpeechResult> result, NSError *error))handler;
@end
static const NSInteger kAllowed = 3;             // SFSpeechRecognizerAuthorizationStatusAuthorized
static const NSInteger kShortAnswers = 3;        // SFSpeechRecognitionTaskHintConfirmation

@protocol SovEchoSession <NSObject>              // AVAudioSession, iOS 18.2 and later
- (BOOL)isEchoCancelledInputAvailable;
- (BOOL)setPrefersEchoCancelledInput:(BOOL)value error:(NSError **)error;
- (BOOL)isEchoCancelledInputEnabled;
@end

static Class sovRecognizerClass(void) {
    dlopen("/System/Library/Frameworks/Speech.framework/Speech", RTLD_LAZY);
    return NSClassFromString(@"SFSpeechRecognizer");
}
// English, and only if this phone can do it alone.
static id<SovRecognizer> sovRecognizer(void) {
    Class c = sovRecognizerClass();
    NSLocale *mine = NSLocale.currentLocale, *us = [NSLocale localeWithLocaleIdentifier:@"en-US"];
    for (NSLocale *l in [mine.languageCode isEqualToString:@"en"] ? @[mine, us] : @[us]) {
        id<SovRecognizer> r = [(id<SovRecognizer>)[c alloc] initWithLocale:l];
        if ([r respondsToSelector:@selector(supportsOnDeviceRecognition)] && [r supportsOnDeviceRecognition]) return r;
    }
    return nil;
}

// iOS closes an app that asks for the microphone or for speech without a line in its
// Info.plist that says why. It looks at the app that was really started. In LiveContainer
// that is not the one NSBundle.mainBundle talks about, so ask the kernel.
extern int proc_pidpath(int pid, void *buffer, uint32_t size);
static NSDictionary *sovStartedApp(void) {
    char path[4096] = {0};
    NSString *file = proc_pidpath(getpid(), path, sizeof path) > 0 ? @(path) : nil;
    return [NSBundle bundleWithPath:file.stringByDeletingLastPathComponent].infoDictionary;
}
static BOOL sovMayAsk(NSDictionary *info) {
    for (NSString *key in @[@"NSMicrophoneUsageDescription", @"NSSpeechRecognitionUsageDescription"]) {
        if (![info[key] isKindOfClass:[NSString class]] || ![info[key] length]) return NO;
    }
    return YES;
}

// TikTok watches changes to the audio session and can refuse them. This is its own way of
// saying that one is meant.  +[TTKAudioSessionBypass performAllowed:]  v24@0:8@?16
static void sovAllowed(dispatch_block_t go) {
    Class c = NSClassFromString(@"TTKAudioSessionBypass");
    SEL s = NSSelectorFromString(@"performAllowed:");
    if ([c respondsToSelector:s]) ((void (*)(id, SEL, dispatch_block_t))objc_msgSend)(c, s, go); else go();
}

@interface SovVoiceMic ()
@property (atomic, strong) id<SovSpeechRequest> request;      // the audio thread reads it
@end

@implementation SovVoiceMic {
    dispatch_queue_t _queue;
    NSUInteger _life;                            // main thread: old news is dropped
    // On _queue:
    AVAudioEngine *_engine;
    id<SovRecognizer> _recognizer;
    id<SovSpeechTask> _task;
    NSUInteger _round;
    NSInteger _hasty;                            // recognitions in a row that ended at once
    NSTimeInterval _started;
    AVAudioSessionCategory _category;            // TikTok's
    AVAudioSessionMode _mode;
    AVAudioSessionCategoryOptions _options;
    NSArray *_watching;
}
- (instancetype)init {
    if ((self = [super init])) _queue = dispatch_queue_create("tweak.sovereign.voice", DISPATCH_QUEUE_SERIAL);
    return self;
}

+ (BOOL)speakerOnly {
    NSArray<AVAudioSessionPortDescription *> *outputs = AVAudioSession.sharedInstance.currentRoute.outputs;
    for (AVAudioSessionPortDescription *p in outputs) if (![p.portType isEqualToString:AVAudioSessionPortBuiltInSpeaker]) return NO;
    return outputs.count > 0;
}

+ (void)ask:(void (^)(NSString *))done {
    void (^say)(NSString *) = ^(NSString *problem) { dispatch_async(dispatch_get_main_queue(), ^{ done(problem); }); };
    NSDictionary *app = sovStartedApp();
    if (!sovMayAsk(app)) { say(@"This copy of TikTok can\u2019t ask to use your microphone. If it tried, iOS would close TikTok."); return; }
    NSString *name = app[@"CFBundleDisplayName"] ?: app[@"CFBundleName"] ?: @"TikTok";
    Class c = sovRecognizerClass();
    SEL request = NSSelectorFromString(@"requestAuthorization:");
    if (![c respondsToSelector:request]) { say(@"This iPhone has no speech recognition."); return; }
    ((void (*)(id, SEL, void (^)(NSInteger)))objc_msgSend)(c, request, ^(NSInteger status) {
        if (status != kAllowed) { say([NSString stringWithFormat:@"Speech recognition is off for %@ in iOS Settings.", name]); return; }
        if (!sovRecognizer()) { say(@"This iPhone can\u2019t recognize English on its own yet, and Sovereign won\u2019t send audio to a server. Turning on Dictation in iOS Settings, under General, Keyboard, might download what\u2019s missing."); return; }
        void (^heard)(BOOL) = ^(BOOL granted) { say(granted ? nil : [NSString stringWithFormat:@"The microphone is off for %@ in iOS Settings.", name]); };
        Class newer = NSClassFromString(@"AVAudioApplication");               // iOS 17
        SEL ask = NSSelectorFromString(@"requestRecordPermissionWithCompletionHandler:");
        if ([newer respondsToSelector:ask]) ((void (*)(id, SEL, void (^)(BOOL)))objc_msgSend)(newer, ask, heard);
        else [AVAudioSession.sharedInstance requestRecordPermission:heard];
    });
}

- (void)p_tell:(SovMicNews)what text:(NSString *)text life:(NSUInteger)life {
    dispatch_async(dispatch_get_main_queue(), ^{ if (life == self->_life && self.news) self.news(what, text); });
}

- (void)open {
    NSUInteger life = ++_life;
    dispatch_async(_queue, ^{
        NSString *wrong = [self q_open:life];
        if (!wrong) { [self q_listen:life]; return; }
        [self q_close];
        [self p_tell:SovMicFailed text:wrong life:life];
    });
}
- (void)close {
    _life++;
    dispatch_async(_queue, ^{ [self q_close]; });
}
- (void)startAgain {
    NSUInteger life = _life;
    dispatch_async(_queue, ^{ if (self->_engine) [self q_listen:life]; });
}

- (NSString *)q_open:(NSUInteger)life {
    if (_engine) return nil;
    _recognizer = sovRecognizer();
    if (![_recognizer isAvailable]) return @"the recognizer is not available";
    AVAudioSession *s = AVAudioSession.sharedInstance;
    _category = s.category; _mode = s.mode; _options = s.categoryOptions;
    __block NSError *refused = nil;
    sovAllowed(^{
        NSError *error = nil;
        // The speaker, not the earpiece. Bluetooth only for playing: with its microphone
        // the sound would drop to that of a phone call.
        AVAudioSessionCategoryOptions options = AVAudioSessionCategoryOptionDefaultToSpeaker | AVAudioSessionCategoryOptionAllowBluetoothA2DP | AVAudioSessionCategoryOptionAllowAirPlay;
        if (![s setCategory:AVAudioSessionCategoryPlayAndRecord mode:AVAudioSessionModeDefault options:options error:&error]) { refused = error; return; }
        [s setAllowHapticsAndSystemSoundsDuringRecording:YES error:nil];
        // Takes the video out of what the microphone hears and leaves the speaker alone. The
        // other way, a voice chat mode, makes everything sound like a call: not worth it.
        id<SovEchoSession> echo = (id)s;
        if ([echo respondsToSelector:@selector(isEchoCancelledInputAvailable)] && [echo isEchoCancelledInputAvailable]) [echo setPrefersEchoCancelledInput:YES error:nil];
        if (![s setActive:YES error:&error]) refused = error;
    });
    if (refused || ![s.category isEqualToString:AVAudioSessionCategoryPlayAndRecord]) return [NSString stringWithFormat:@"audio session: %@", refused ?: @"refused"];
    _engine = [AVAudioEngine new];
    NSString *wrong = [self q_startEngine];
    if (wrong) return wrong;

    __weak SovVoiceMic *weakSelf = self;
    BOOL clean = [s respondsToSelector:@selector(isEchoCancelledInputEnabled)] && [(id<SovEchoSession>)s isEchoCancelledInputEnabled];
    [SovereignInspector logOnce:[NSString stringWithFormat:@"voice: open. Before it, session %@ %@ %lu. Echo cancelled: %@", _category, _mode, (unsigned long)_options, clean ? @"yes" : @"no"]];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    _watching = @[
        [nc addObserverForName:AVAudioEngineConfigurationChangeNotification object:_engine queue:nil usingBlock:^(NSNotification *n) { [weakSelf p_engineStopped:n.object life:life]; }],
        [nc addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            if (![AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayAndRecord]) [weakSelf p_tell:SovMicTaken text:nil life:life];
        }],
        [nc addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            if ([n.userInfo[AVAudioSessionInterruptionTypeKey] integerValue] == AVAudioSessionInterruptionTypeBegan) [weakSelf p_tell:SovMicTaken text:nil life:life];
        }],
        [nc addObserverForName:AVAudioSessionMediaServicesWereResetNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [weakSelf p_tell:SovMicFailed text:@"iOS restarted its audio" life:life]; }],
    ];
    return nil;
}

- (NSString *)q_startEngine {
    __weak SovVoiceMic *weakSelf = self;
    @try {
        AVAudioInputNode *input = _engine.inputNode;
        AVAudioFormat *format = [input outputFormatForBus:0];
        if (format.sampleRate <= 0 || !format.channelCount) return @"no microphone";
        [input removeTapOnBus:0];
        [input installTapOnBus:0 bufferSize:2048 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) { [weakSelf.request appendAudioPCMBuffer:buffer]; }];
        [_engine prepare];
        NSError *error = nil;
        return [_engine startAndReturnError:&error] ? nil : [NSString stringWithFormat:@"audio engine: %@", error];
    } @catch (NSException *e) { return [NSString stringWithFormat:@"audio engine: %@", e.reason]; }
}

// iOS stops the engine when the hardware changes under it, another sample rate say. If the
// session is still ours that is all it was.
- (void)p_engineStopped:(id)engine life:(NSUInteger)life {
    dispatch_async(_queue, ^{
        if (!self->_engine || engine != self->_engine) return;
        if ([AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayAndRecord] && ![self q_startEngine]) [self q_listen:life];
        else [self p_tell:SovMicTaken text:nil life:life];
    });
}

- (void)q_quiet {
    _round++;
    [_task cancel];
    _task = nil;
    [self.request endAudio];
    self.request = nil;
}

- (void)q_listen:(NSUInteger)life {
    [self q_quiet];
    id<SovSpeechRequest> r = [NSClassFromString(@"SFSpeechAudioBufferRecognitionRequest") new];
    r.shouldReportPartialResults = YES;
    r.requiresOnDeviceRecognition = YES;
    r.taskHint = kShortAnswers;
    r.contextualStrings = @[@"next", @"back", @"pause", @"play"];
    // iOS only keeps to that if the recognizer can do it, so both, every time.
    if (!r.requiresOnDeviceRecognition || ![_recognizer supportsOnDeviceRecognition]) { [self q_failed:@"not on this phone alone" life:life]; return; }
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    _hasty = now - _started < 1 ? _hasty + 1 : 0;
    _started = now;
    if (_hasty > 5) { [self q_failed:@"it keeps ending" life:life]; return; }
    NSUInteger round = _round;
    self.request = r;
    [self p_tell:SovMicStarted text:nil life:life];
    dispatch_queue_t queue = _queue;
    _task = [_recognizer recognitionTaskWithRequest:r resultHandler:^(id<SovSpeechResult> result, NSError *error) {
        NSString *text = [result.bestTranscription.formattedString copy];
        BOOL over = result.isFinal;
        dispatch_async(queue, ^{
            if (round != self->_round) return;               // one that was cancelled
            if (error && !([error.domain isEqualToString:@"kAFAssistantErrorDomain"] && error.code == 1110)) {     // 1110: nobody spoke
                [self q_failed:[NSString stringWithFormat:@"recognizer: %@ %ld", error.domain, (long)error.code] life:life];
                return;
            }
            if (text.length) [self p_tell:SovMicWords text:text life:life];
            if (error || over) [self q_listen:life];
        });
    }];
}
- (void)q_failed:(NSString *)why life:(NSUInteger)life {
    [self q_close];
    [self p_tell:SovMicFailed text:why life:life];
}

- (void)q_close {
    [self q_quiet];
    for (id w in _watching) [NSNotificationCenter.defaultCenter removeObserver:w];
    _watching = nil;
    _recognizer = nil;
    if (_engine) {
        @try { [_engine.inputNode removeTapOnBus:0]; } @catch (NSException *e) {}
        [_engine stop];
        _engine = nil;
    }
    if (!_category) return;
    AVAudioSession *s = AVAudioSession.sharedInstance;
    AVAudioSessionCategory category = _category;
    _category = nil;
    if (![s.category isEqualToString:AVAudioSessionCategoryPlayAndRecord] || [category isEqualToString:AVAudioSessionCategoryPlayAndRecord]) return;
    sovAllowed(^{
        if ([s respondsToSelector:@selector(setPrefersEchoCancelledInput:error:)]) [(id<SovEchoSession>)s setPrefersEchoCancelledInput:NO error:nil];
        if (![s setCategory:category mode:self->_mode options:self->_options error:nil]) [s setCategory:AVAudioSessionCategoryPlayback error:nil];
    });
}
@end

#pragma mark - The whole

static const NSTimeInterval kLong = 50;          // iOS wants recognition in pieces of about a minute
static const NSInteger kTaken = 3;               // how often TikTok may take the session back

@interface SovereignVoice ()
@property (nonatomic, readwrite) BOOL open;
@property (nonatomic, readwrite, copy) NSString *problem;
@end

@implementation SovereignVoice {
    __weak UIViewController *_feed;
    BOOL _listening, _allowed, _asking, _stopped, _told;
    BOOL _micOn, _fresh;                         // the microphone was asked for; its words are about now
    NSInteger _taken;
    NSTimeInterval _since, _noteUntil;
    NSString *_words, *_item;
    NSArray<SovSaidLine *> *_lines;
    SovVoiceEar *_ear;
    NSTimer *_timer;
}

+ (instancetype)shared {
    static SovereignVoice *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _ask = ^(void (^done)(NSString *)) { [SovVoiceMic ask:done]; };
    _speaker = ^BOOL { return [SovVoiceMic speakerOnly]; };
    _active = ^BOOL { return UIApplication.sharedApplication.applicationState == UIApplicationStateActive; };
    _clock = ^{ return NSProcessInfo.processInfo.systemUptime; };
    _act = ^BOOL(SovHand what, UIViewController *feed) {
        SovereignHands *hands = [SovereignHands shared];
        if (what == SovHandNext || what == SovHandBack) return [hands move:what == SovHandNext ? 1 : -1 on:feed];
        return [hands play:what == SovHandPlay on:feed];
    };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(p_leave) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:self selector:@selector(p_update) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:self selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:self selector:@selector(p_route) name:AVAudioSessionRouteChangeNotification object:nil];
    return self;
}

+ (BOOL)on { return [SovereignManager on:kVoice]; }
+ (NSDictionary *)row {
    return @{@"key": kVoice, @"title": @"Voice commands", @"yours": @YES, @"needs": @"sov_player_listen", @"was": @"voice control microphone speech hands free say",
             @"detail": @"While Listen is on, you can say \u201Cnext\u201D, \u201Cback\u201D, \u201Cpause\u201D or \u201Cplay\u201D.",
             @"note": @"Your phone\u2019s mic is on while Listen plays through the speaker. Your phone understands the words by itself. Nothing is recorded or sent."};
}

- (void)turnOn:(BOOL)on then:(void (^)(NSString *))done {
    if (!on) {
        [NSUserDefaults.standardUserDefaults setBool:NO forKey:kVoice];
        self.problem = nil;
        [self p_update];
        done(nil);
        return;
    }
    self.ask(^(NSString *problem) {
        self->_allowed = !problem;
        self.problem = problem;
        if (!problem) [NSUserDefaults.standardUserDefaults setBool:YES forKey:kVoice];
        done(problem);
        [self p_update];
    });
}

#pragma mark When it is open

- (void)listening:(BOOL)listening on:(UIViewController *)feed {
    _feed = feed;
    if (listening != _listening) { _stopped = _told = NO; _taken = 0; }
    _listening = listening;
    [self p_update];
}

- (BOOL)p_wanted {
    return _listening && !_stopped && [SovereignVoice on] && self.active() && [[SovereignHands shared] inFront:_feed] && self.speaker();
}

- (void)p_update {
    if (![self p_wanted]) { [self p_close]; return; }
    if (_micOn || _asking) return;
    if (!_allowed) {
        _asking = YES;
        self.ask(^(NSString *problem) {
            self->_asking = NO;
            self->_allowed = !problem;
            if (problem && self->_listening) [self p_stop:problem]; else [self p_update];
        });
        return;
    }
    _micOn = YES;
    self.problem = nil;
    __weak SovereignVoice *weakSelf = self;
    self.mic = self.mic ?: [SovVoiceMic new];
    self.mic.news = ^(SovMicNews what, NSString *text) { [weakSelf p_news:what text:text]; };
    [self.mic open];
    [self p_captionsOf:sovValue(_feed, @"currentAweme")];
    _timer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) { [weakSelf look]; }];
    _timer.tolerance = 0.03;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)p_close {
    if (!_micOn) return;
    _micOn = _fresh = NO;
    [_timer invalidate];
    _timer = nil;
    _ear = nil;
    _lines = nil;
    _words = nil;
    self.open = NO;
    [self.mic close];
    [self p_changed];
}

- (void)p_stop:(NSString *)problem {
    _stopped = YES;                              // until Listen is started again
    self.problem = problem;
    [self p_close];
    [self p_say:@"Voice commands are off" for:4];
}

- (void)p_leave { [self p_close]; }              // applicationState still says active here
// Comes on any thread.
- (void)p_route { dispatch_async(dispatch_get_main_queue(), ^{ if (self->_micOn && !self.speaker()) [self p_close]; }); }

- (void)p_news:(SovMicNews)what text:(NSString *)text {
    if (!_micOn) return;
    switch (what) {
        case SovMicStarted: {
            _ear = [SovVoiceEar new];
            __weak SovereignVoice *weakSelf = self;
            _ear.spoken = ^BOOL(NSString *word, NSTimeInterval ago) { return [weakSelf p_videoSays:word ago:ago]; };
            _fresh = YES;
            _since = self.clock();
            if (self.open) break;
            self.open = YES;
            if (!_told) { _told = YES; [self p_say:@"You can say \u201Cnext\u201D, \u201Cback\u201D, \u201Cpause\u201D or \u201Cplay\u201D" for:6]; }
            [self p_changed];
            break;
        }
        case SovMicWords:
            if (_fresh) [_ear heard:text at:self.clock()];
            break;
        case SovMicTaken:
            [SovereignInspector logOnce:@"voice: the audio session was taken back"];
            if (++_taken > kTaken) [self p_stop:@"TikTok kept taking over your microphone. Start Listen again to retry."];
            else [self p_close];                 // Listen asks again within two seconds
            break;
        case SovMicFailed:
            [SovereignInspector log:[NSString stringWithFormat:@"voice: stopped, %@", text]];
            [self p_stop:@"Speech recognition stopped. Start Listen again to retry."];
            break;
    }
}

- (void)look {
    if (!_fresh) return;
    NSTimeInterval now = self.clock();
    SovHand hand = [_ear commandAt:now];
    if (hand) {
        _fresh = NO;                             // what still comes belongs to this command
        [self.mic startAgain];
        if (!self.act(hand, _feed)) return;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [self p_say:@[@"", @"Next", @"Back", @"Paused", @"Playing"][hand] for:1.5];
    } else if (now - _since > (_ear.quiet ? kLong : kLong + 8)) {
        _fresh = NO;
        [self.mic startAgain];
    }
}

#pragma mark What the video says

- (void)p_shown:(NSNotification *)n { if (_micOn) [self p_captionsOf:n.userInfo[@"model"]]; }
- (void)p_captionsOf:(id)model {
    NSString *item = _item = sovString(model, @"itemID");
    _lines = nil;
    if (!item || !sovIsVideo(model) || ![SovereignSpoken isOn]) return;
    // Not for one that is only flicked past, the way SovereignSpoken waits as well.
    __weak id weakModel = model;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        id model = weakModel;
        if (!model || !self->_micOn || ![item isEqualToString:self->_item]) return;
        [[SovereignSpoken shared] read:model again:NO then:^(SovSaidVideo *v) {
            if ([v.item isEqualToString:self->_item]) self->_lines = v.lines;
        }];
    });
}
- (BOOL)p_videoSays:(NSString *)word ago:(NSTimeInterval)ago {
    SovereignPlayer *p = [SovereignPlayer shared];
    if (!_lines.count || ![p.player isPlaying]) return NO;           // a still video says nothing
    double rate = [p.player playbackRate];
    return SovVoiceSpoken(_lines, word, p.time - ago * (rate > 0 ? rate : 1));
}

#pragma mark What the pill says

- (NSString *)note { return self.clock() < _noteUntil ? _words : nil; }
- (void)p_say:(NSString *)words for:(NSTimeInterval)seconds {
    _words = words;
    _noteUntil = self.clock() + seconds;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_changed) object:nil];
    [self performSelector:@selector(p_changed) withObject:nil afterDelay:seconds + 0.05];
    [self p_changed];
}
- (void)p_changed {
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:SovVoiceChangedNotification object:self]; });
}
@end
