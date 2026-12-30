// One voice, and it speaks when there is something to speak about.
//
// A LIVE is on screen: "Want LIVEs out of your feed?" One tap, and that is how it is from then on.
// People really differ about a few things, so no default is right for those, and a list of
// questions at the start asks about what nobody has in front of them. What everybody hates (ads,
// Shop, repeats, tours) is just gone. And a feature that nobody finds is not there, so the good
// ones introduce themselves when they would help: "Long one. Want the short version?"
//
// Better than asking is showing: the picture fades while it asks whether it should, a video that
// played three times has moved on, the glass bar is there for one day. Then: keep that?
//
// The manners:
//   - Silence changes nothing. Nobody agreed to anything by watching a video. Only LIVEs go after
//     two questions that were seen, and that is said out loud, with a way back.
//   - A line counts as seen after five seconds. One that was swiped away at once was not.
//   - An answer is final. So is a choice made in Settings, by a preset or by a backup.
//   - Three minutes between any two lines, five on the first day, then two a day. Two that were
//     seen and left alone, and it is quiet until tomorrow. Two times "No thanks", and there are no
//     introductions for a week; two more, and there are none.
#import <UIKit/UIKit.h>

@interface SovQuestion : NSObject
@property (nonatomic, readonly, copy) NSString *ident, *key;           // key: the switch. nil: an introduction, yes opens it
@property (nonatomic, readonly, copy) NSString *yes, *no, *after, *kept;   // after, kept: what the line at the bottom says then
@property (nonatomic, readonly) NSInteger before, on, off;             // the switch while it is open, after yes, and after no
@property (nonatomic, readonly) BOOL here;                             // about the video on screen: goes when that goes
@property (nonatomic, readonly, copy) NSString *symbol;
@property (nonatomic, readonly) UIColor *color;
@property (nonatomic, readonly, copy) NSString *text;                  // with a number or a name for %@, if it has one
+ (NSArray<SovQuestion *> *)all;
+ (instancetype)named:(NSString *)ident;
@end

@interface SovereignMeet : NSObject                  // main thread
+ (instancetype)shared;
+ (void)install;
+ (void)begin;                                       // a new phone: everything is open. Before anything reads a setting
+ (void)beginNew;                                    // one that is set up: only what moves no switch
+ (void)launched;                                    // every start, before TikTok reads its flags: a day with the glass bar
+ (void)again;                                       // "Ask me again", in About. Without an answer it all goes back
+ (BOOL)isOpen:(NSString *)ident;
+ (void)settled:(NSString *)key;                     // somebody chose this in Settings. nil: a preset or a backup, which settles all of them
+ (void)used:(NSString *)ident;                      // found without us: nothing to introduce
+ (BOOL)mayChat;                                     // another line may come: the last one was a while ago
+ (void)chatted;
+ (void)stopAsking;                                  // "Don't ask me things", in the crown's menu
@property (nonatomic, readonly) BOOL askedLately;    // within ten minutes

- (void)looped;                                      // a video had its three plays, and the feed moved on
- (void)stoppedByLock;                               // the sound, on the phone's own speaker
- (void)look;                                        // once a second while something is open
- (NSString *)askingAbout;                           // what the line on screen is about, or nil

// Replaced in tests.
@property (nonatomic, copy) NSDate *(^clock)(void);
@property (nonatomic, copy) UIViewController *(^feed)(void);     // For You, if a line may come there now
@property (nonatomic, copy) UIViewController *(^front)(void);    // For You, whatever lies over it
@property (nonatomic, copy) void (^say)(NSString *text, SovQuestion *q, void (^picked)(NSInteger i));
@property (nonatomic, copy) BOOL (^up)(void);                    // that line is still there
@property (nonatomic, copy) void (^hush)(void);                  // take it away, and only it
@property (nonatomic, copy) void (^next)(void);
@property (nonatomic, copy) void (^tell)(NSString *text, dispatch_block_t undo);
@property (nonatomic, copy) void (^open)(SovQuestion *q, id model);
@property (nonatomic, copy) NSDictionary *(^facts)(id model, NSTimeInterval stay);    // what only TikTok or another part knows: see +factsAbout:after:
@end
