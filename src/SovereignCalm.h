// Sovereign calm: knowing when to stop.
//
//   This is my last one     when it ends, the feed rests
//   You fell asleep here    nobody touches the phone at night: it goes quiet, and later says where you were
//   Fade out at bedtime     screen and sound go down slowly, then the feed rests
//   Nothing good is coming  one line after many skips in a row, many by your own habits
//   End on a good one       near a limit or late, right after a video you liked
//   A slower feed           after bedtime each new video takes a little longer to come
//
// One voice for all of them. There are only two ways it speaks, a line near the top of the
// feed and a card over it, and never both: the card takes the place of Session's cards
// (-[SovereignSession rest:]), and a line only appears where there is no card. All six use
// one time, the bedtime, which is also the "Stop at" of Session.
#import "SovereignLine.h"
#import "SovereignSession.h"
@protocol SovFeedPlayer;

typedef NS_ENUM(NSInteger, SovCalmWhy) {
    SovCalmNone,
    SovCalmLast,        // "This is my last one"
    SovCalmDull,        // stopped when nothing good was coming
    SovCalmGood,        // stopped on a good one
    SovCalmBedtime,     // it got dark
    SovCalmAsleep,
    SovCalmDrained,     // the color was gone, and then some
    SovCalmPicked,      // the last of "Just the good ones"
    SovCalmOnly,        // "Messages only"
    SovCalmChapter,     // "Stop here" between two chapters
    SovCalmLeft,        // by themselves: a tap on the sky, or "That is enough for now"
};

// How gray the feed is after this many videos, if the color lasts for `lasts`: it drains
// over as many again. After five gray ones the feed rests.
double SovCalmDrain(NSInteger videos, NSInteger lasts);
NSInteger SovCalmDrainEnd(NSInteger lasts, NSInteger returned);        // the last video before the feed stops
double SovCalmWater(NSInteger videos, NSInteger lasts);           // how high the water stands instead
NSInteger SovCalmAfter(NSInteger videos, NSTimeInterval away);    // what is left of the count after a break
// Not every video drains the same. What one of `length` seconds (0: it has none) that was on
// screen for `stay` seconds counts more or less than one video, in fifths of a video.
NSInteger SovCalmFifths(NSTimeInterval stay, double length);
extern const NSTimeInterval SovSkip;                 // left sooner than this was only looked at

// 0 to 1: `since` seconds into something that takes `over` seconds.
double SovCalmLevel(NSTimeInterval since, NSTimeInterval over);
// How many skips in a row are many for somebody who skipped `skipped` of the last `seen`
// videos: so many that chance alone does it once in a hundred times. 6 to 20.
NSInteger SovCalmMany(NSInteger skipped, NSInteger seen);
// Seconds the nth new video after bedtime takes to come: 0.3, a little more each time, never above 4.
NSTimeInterval SovCalmWait(NSInteger nth);

@class SovCalmCard;

// Where you fell asleep: the last video a finger was there for. Kept on the phone for a
// day, or until you have seen it.
@interface SovCalmSleep : NSObject
@property (nonatomic, copy) NSString *item, *uid, *handle, *caption;
@property (nonatomic) BOOL photo;
@property (nonatomic, strong) NSDate *from, *to;      // the last touch, and when it went quiet
@property (nonatomic) NSInteger videos;               // that came after it
+ (instancetype)sleepFrom:(id)saved;                  // nil if it makes no sense
- (NSDictionary *)saved;
- (NSString *)text;
@end

@interface SovereignCalm : NSObject   // main thread
+ (instancetype)shared;
+ (void)install;                              // defaults, settings rows, menu actions; from %ctor

- (void)lastOne:(id)model;                    // the feed rests when this video has ended, or when you leave it
- (void)notLastOne;
- (void)rest:(SovCalmWhy)why;                 // the feed stops behind a card, now or when For You is back
- (void)onlyMessagesToday;                    // For You rests until five in the morning
@property (nonatomic, readonly) BOOL isLast;

// From SovereignSession.
- (void)feedOpened;                           // For You is in front. Before Session looks at it
- (void)feedClosed;
// What is different on purpose right now: @{@"title": what and why, @"rows": @[@[words, symbol, what it does], ..]}. For the
// crown's menu, so that nobody has to wonder whether their sound or their screen is broken.
- (NSArray<NSDictionary *> *)rightNow;
- (NSString *)fadeAhead;                      // what the fade will do to somebody who sets no limit, for the card that asks. nil: it is off
- (void)previewSound:(BOOL)on;
- (void)startOver;                            // the fading feed was just turned on: it counts from here
- (BOOL)holdsNight;                           // the cutoff waits: it is still getting dark
- (void)forget;                               // where you fell asleep

// From the hooks.
- (void)willShow:(id<SovFeedPlayer>)player;   // a video is about to scroll in
- (void)gone:(id<SovFeedPlayer>)player;       // and has scrolled out
- (void)looped:(id<SovFeedPlayer>)player;     // a video ended and starts again

- (void)tick;                                 // the timer's body: every few seconds, faster while it gets dark
@property (nonatomic, readonly) double depth; // how dark it is, 0 to 1

@property (nonatomic, readonly) SovCalmLine *line;    // what is said right now, or nil
- (void)say:(NSString *)text buttons:(NSArray<NSString *> *)titles for:(NSTimeInterval)seconds picked:(void (^)(NSInteger index))picked;   // nobody else may be speaking
- (void)say:(NSString *)text symbol:(NSString *)symbol color:(UIColor *)color buttons:(NSArray<NSString *> *)titles for:(NSTimeInterval)seconds picked:(void (^)(NSInteger index))picked;
- (void)tell:(NSString *)text undo:(dispatch_block_t)undo;   // what came of an answer. The card that asked turns into it
@property (nonatomic, readonly) BOOL maySpeak;        // like isFree, but an answer to "stop here?" does not count: that was about stopping
@property (nonatomic, readonly) NSInteger skippedInARow, manySkips;
- (void)hush;                                         // takes it away again
@property (nonatomic, readonly) BOOL isFree;          // the feed is in front, nobody is speaking, and nothing lies over it
@property (nonatomic, readonly) SovCalmCard *card;
@property (nonatomic, copy) NSDate *(^clock)(void);   // replaced in tests
@end

#pragma mark - What it looks like

// When the night starts, for Session and for everything here.
@interface SovCalmBedtimeSheet : UIViewController
+ (UIViewController *)sheetThen:(dispatch_block_t)changed;     // ready to present
@end

// Lies over one video that is not there yet. Touches go through it, so the feed can always
// be moved on or back, and it takes itself away even if nobody does.
@interface SovCalmVeil : UIView
+ (instancetype)over:(UIViewController *)cell player:(id<SovFeedPlayer>)player item:(NSString *)item;   // no sound from it either
+ (SovCalmVeil *)on:(UIViewController *)cell;
@property (nonatomic, readonly, copy) NSString *item;
- (void)liftAfter:(NSTimeInterval)seconds;       // the video starts where it was at this moment
- (void)lift;
@end

// The feed at rest: a few words, and one quiet way back in.
@interface SovCalmCard : SovSessionCover
- (instancetype)initWithWhy:(SovCalmWhy)why night:(BOOL)night bedtime:(NSString *)time;
- (instancetype)initWithPicked:(NSInteger)seen of:(NSInteger)looked;
// Black at first, with nothing to read. here: that video is still the one on screen.
- (instancetype)initWithSleep:(SovCalmSleep *)sleep picture:(UIImage *)picture here:(BOOL)here;
- (void)wake;                                    // now the words
@property (nonatomic, readonly) BOOL isDark;
@property (nonatomic, readonly) SovCalmWhy why;
@property (nonatomic, readonly, copy) NSString *title, *text;
@property (nonatomic, copy) dispatch_block_t onMore;                      // set later, for the picked ones
@property (nonatomic, copy) dispatch_block_t onBack, onThere, onStir;     // stir: touched while it was black
@end
