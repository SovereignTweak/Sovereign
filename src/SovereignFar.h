// How far you scrolled, in metres, and what that is as long as.
//
//   Thumb   every video that came up moved the feed by one page. The page in points and the
//           density of the screen say how long that is.
//   Film    the time you watched, as 35 mm cinema film.
//
// Everything is counted from the history (SovereignJournal), so there is a number at once,
// and nothing at all while the history is off.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SovFarWay) { SovFarThumb, SovFarFilm };

typedef NS_ENUM(NSInteger, SovFarKind) {
    SovFarTall,        // up the Eiffel Tower
    SovFarDeep,        // down the Mariana Trench
    SovFarLong,        // a blue whale, nose to tail
    SovFarRoute,       // from one city to another, in a straight line
    SovFarGo,          // around the world, to the Moon
};

#pragma mark - Real things

@interface SovFarThing : NSObject
@property (nonatomic, readonly, copy) NSString *ident, *name, *note;   // note: what of it was measured
@property (nonatomic, readonly) double metres;
@property (nonatomic, readonly) SovFarKind kind;
@property (nonatomic, readonly) SovFarWay way;                         // who tells of it on the feed: near things the thumb, far ones the film
@property (nonatomic, readonly, copy) NSString *line;                  // what the feed says when it is passed; nil: nothing
@property (nonatomic, readonly) CGPoint from, to;                      // routes: x east, y north, in degrees
+ (NSArray<SovFarThing *> *)all;                                       // the nearest first
+ (SovFarThing *)named:(NSString *)ident;
@end

// One comparison that is true: "2.7 Titanics".
@interface SovFarSaying : NSObject
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly, strong) SovFarThing *thing;
@property (nonatomic, readonly) double ratio;                          // how many of them the words say, for the drawing
@property (nonatomic, readonly) double claimed;                        // metres, taking the words literally. Never more than 2 % off
+ (NSArray<SovFarSaying *> *)about:(double)metres;                     // the best first, one for each thing; empty for nothing
@end

#pragma mark - Words

NSString *SovFarLength(double metres, BOOL words);                     // "2,372 ft", or "2,372 feet". As the phone is set
NSString *SovFarWhen(double days, NSDate *now);                        // "tomorrow", "in 9 days", "in 2174", "in 58,000 years". INFINITY: never
extern NSLocale *(^SovFarLocale)(void);                                // replaced in tests
NSLocale *SovFarEnglish(void);                                         // the words here are English, the units and dates where you are

#pragma mark - The history

@interface SovFarStory : NSObject
// rows: day like 20261227, videos, seconds; the oldest first
- (instancetype)initWithDays:(NSArray<NSArray<NSNumber *> *> *)rows page:(double)page now:(NSDate *)now;
@property (nonatomic, readonly) NSInteger videos;
@property (nonatomic, readonly, strong) NSDate *since;                 // nil when there is nothing
- (double)metres:(SovFarWay)way;
- (double)pace:(SovFarWay)way;                                         // metres a day, lately
- (NSDate *)passed:(SovFarThing *)thing by:(SovFarWay)way;             // the day; nil if not yet
- (double)daysTo:(SovFarThing *)thing by:(SovFarWay)way;               // INFINITY at a pace of nothing
- (SovFarThing *)next:(SovFarWay)way;                                  // nil after the last one
@end

@interface SovereignFar : NSObject   // main thread
+ (instancetype)shared;
+ (void)install;                                                       // from the %ctor of SovereignJournal.x
+ (BOOL)isOn;                                                          // there is a history
+ (NSDictionary *)row;                                                 // the one switch, for the settings of the history
+ (double)page;                                                        // one video, in metres, on this phone
+ (double)pageOf:(double)points scale:(double)scale pixels:(CGSize)pixels pad:(BOOL)pad;
+ (double)film:(double)seconds;                                        // metres
+ (void)story:(void (^)(SovFarStory *story))done;
+ (NSString *)recapFor:(NSInteger)videos;                              // "What stayed with you from 118 feet of videos"; nil while off
@property (class, nonatomic) SovFarWay way;                            // the one looked at last

- (void)shown:(id)model;                                               // a video came up
@property (nonatomic, copy) NSDate *(^clock)(void);                    // these four are replaced in tests
@property (nonatomic, copy) void (^read)(void (^)(SovFarStory *));
@property (nonatomic, copy) BOOL (^mayTalk)(void);
@property (nonatomic, copy) void (^talk)(SovFarThing *thing);
@end

#pragma mark - What it looks like (SovereignFarScreen.m)

// Draws so many of a thing next to each other, the last one only as far as it goes. The rest is a shadow.
void SovFarDraw(SovFarThing *thing, double ratio, CGRect box, UIColor *shadow);

@interface SovFarPicture : UIView
+ (instancetype)of:(SovFarThing *)thing ratio:(double)ratio;
@property (nonatomic, strong) UIColor *shadow;                         // what is not reached yet
- (void)show:(SovFarThing *)thing ratio:(double)ratio;
@end

// For Stats: one number, one line, one drawing. nil when there is nothing to say.
@interface SovFarCard : UIControl
+ (instancetype)cardFor:(NSInteger)videos seconds:(double)seconds tap:(void (^)(void))tap;
@end

@interface SovFarScreen : UIViewController
+ (void)presentFrom:(UIViewController *)from;
- (instancetype)initWithStory:(SovFarStory *)story;                    // nil: it asks the history itself
+ (UIImage *)pictureOf:(SovFarStory *)story way:(SovFarWay)way saying:(SovFarSaying *)saying;      // to send to a friend
@end
