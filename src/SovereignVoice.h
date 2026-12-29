// Sovereign voice: say "next", "back", "pause" or "play" while Listen is on.
//
// The phone itself recognizes the words. If it cannot, this stays off: no sound ever goes
// to a server. The microphone is open only while Listen is on, For You is what you look at
// and the sound comes from the phone's own speaker. With headphones it stays closed, since
// it would ruin their sound; squeeze those instead (SovereignHands).
//
//   SovVoiceEar      words in, commands out. Knows nothing about sound
//   SovVoiceMic      the microphone, the recognizer and the audio session
//   SovereignVoice   when it is open, and what a command does
#import <UIKit/UIKit.h>
@class SovSaidLine;

typedef NS_ENUM(NSInteger, SovHand) { SovHandNone, SovHandNext, SovHandBack, SovHandPause, SovHandPlay };

#pragma mark - Which words count

// The recognizer sends everything it has understood so far, again and again, and may still
// change its mind. A command is one on its own: a word that stands alone for a moment,
// with nothing around it that the video did not say.
@interface SovVoiceEar : NSObject
- (void)heard:(NSString *)text at:(NSTimeInterval)now;   // all of it since the recognizer was started
- (SovHand)commandAt:(NSTimeInterval)now;                // ask ten times a second. Each command comes once
@property (nonatomic, readonly) BOOL quiet;              // no word is still waiting for an answer
// Is the video saying this word, or was it, `ago` seconds back? nil: no captions
@property (nonatomic, copy) BOOL (^spoken)(NSString *word, NSTimeInterval ago);
+ (SovHand)commandIn:(NSArray<NSString *> *)words;
@end

// Whether the captions have `word` around `time`, in seconds of the video. They only say when
// a line starts, so a word's own time is worked out from its place in the line.
BOOL SovVoiceSpoken(NSArray<SovSaidLine *> *lines, NSString *word, double time);

#pragma mark - The microphone

typedef NS_ENUM(NSInteger, SovMicNews) {
    SovMicWords,        // text: everything since the last start
    SovMicStarted,      // from here on the text starts at nothing
    SovMicTaken,        // TikTok took the audio session back, or it was set up anew
    SovMicFailed,       // text: what went wrong, for the log
};

// All of its work is on a queue of its own; news comes on the main thread.
@interface SovVoiceMic : NSObject
@property (nonatomic, copy) void (^news)(SovMicNews what, NSString *text);
- (void)open;
- (void)close;          // and the audio session goes back to how TikTok had it
- (void)startAgain;     // a fresh recognition, the microphone stays open
+ (BOOL)speakerOnly;    // the sound comes from the phone's own speaker
// Asks iOS for what is missing. Main thread; problem: why it cannot be, in words for the screen, or nil
+ (void)ask:(void (^)(NSString *problem))done;
@end

#pragma mark - The whole

extern NSNotificationName const SovVoiceChangedNotification;     // main thread: `open` or `note` changed

// Main thread.
@interface SovereignVoice : NSObject
+ (instancetype)shared;
+ (BOOL)on;                                      // the switch. Off until you turn it on
+ (NSDictionary *)row;                           // its settings row, for the Listen section
- (void)listening:(BOOL)listening on:(UIViewController *)feed;    // Listen calls this whenever it likes
- (void)turnOn:(BOOL)on then:(void (^)(NSString *problem))done;   // from a switch: asks first
@property (nonatomic, readonly) BOOL open;       // it hears you now
@property (nonatomic, readonly, copy) NSString *note;             // a few words for the pill, for a moment
@property (nonatomic, readonly, copy) NSString *problem;          // why it is not open although it should be, or nil

// Replaced in tests.
@property (nonatomic, strong) SovVoiceMic *mic;
@property (nonatomic, copy) void (^ask)(void (^done)(NSString *problem));
@property (nonatomic, copy) BOOL (^speaker)(void);
@property (nonatomic, copy) BOOL (^active)(void);                 // TikTok is in front
@property (nonatomic, copy) NSTimeInterval (^clock)(void);
@property (nonatomic, copy) BOOL (^act)(SovHand what, UIViewController *feed);
- (void)look;                                    // what its timer does
@end
