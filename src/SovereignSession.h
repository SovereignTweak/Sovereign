// The feed gets an end. You say how long before you start; when that is used up
// the feed rests behind a calm card, and everything else in the app carries on.
//
//   SovSessionState   one sitting: what was chosen, what has been used
//   SovSessionLog     how often you stopped where you planned, for Stats
//   SovereignSession  watches the For You feed and puts the cards on it
//
// The first two are plain logic and know nothing about TikTok or the screen.
#import "SovereignCore.h"

typedef NS_ENUM(NSInteger, SovPlan) {
    SovPlanNone,       // not asked yet
    SovPlanVideos,
    SovPlanMinutes,    // also what "five more minutes" turns any plan into
    SovPlanOpen,       // until I stop
};

typedef NS_ENUM(NSInteger, SovEnd) {
    SovEndNone,
    SovEndPlanned,     // the number you picked
    SovEndExtra,       // the five more minutes
    SovEndNight,       // the evening cutoff
    SovEndManual,      // "End the feed now"
};

typedef NS_ENUM(NSInteger, SovMoment) {
    SovMomentOpened,     // the feed came on screen
    SovMomentNextVideo,  // a video you had not seen in this sitting came up
    SovMomentTick,       // the middle of a video
};

extern const NSTimeInterval SovSessionGap;    // away this long, and the next visit is a new sitting
extern const NSTimeInterval SovSessionGrace;  // time is up mid-video: this long to finish it
extern const NSTimeInterval SovSessionExtra;  // one extension

#pragma mark - One sitting

@interface SovSessionState : NSObject
@property (nonatomic) SovPlan plan;
@property (nonatomic) SovEnd ended;
@property (nonatomic) BOOL rested;                     // "Done" was tapped
@property (nonatomic) NSInteger videos, limitVideos, extensions, commercial, blocked;
@property (nonatomic) NSTimeInterval seconds;          // time with the feed on screen
@property (nonatomic, strong) NSDate *lastSeen;        // when the feed was last on screen

+ (instancetype)stateFrom:(id)saved;                   // never nil
- (NSDictionary *)saved;
- (BOOL)isOverAt:(NSDate *)now;                        // long enough ago to start again

- (void)start:(SovPlan)plan videos:(NSInteger)videos minutes:(NSInteger)minutes;
- (void)extend;
- (NSTimeInterval)holdForExtension;                    // a little longer each time
- (SovEnd)dueAt:(SovMoment)moment night:(BOOL)night;

- (BOOL)hasSeen:(NSString *)itemID;
- (void)count:(NSString *)itemID commercial:(BOOL)commercial tags:(NSArray<NSString *> *)tags;
- (BOOL)uncount:(NSString *)itemID commercial:(BOOL)commercial;   // it was skipped, not watched

- (double)progress;                                    // 0 to 1, or -1 when there is no end
- (BOOL)isNearEnd;                                     // two videos or two minutes to go
- (NSString *)progressText;
- (NSString *)titleWithCutoff:(NSString *)cutoff;
- (NSString *)madeOf;                                  // one line about what the feed was, or nil
@end

NSArray<NSString *> *SovSessionTags(id model);         // hashtags, minus the ones everybody uses
BOOL SovSessionIsNight(NSInteger minuteOfDay, NSInteger cutoff);   // cutoff until 5:00

#pragma mark - Totals per day

// What only a session knows. Time, videos and hashtags are in the journal.
@interface SovSessionLog : NSObject
+ (instancetype)logFrom:(id)saved;
- (NSDictionary *)saved;
- (void)add:(NSString *)field on:(NSDate *)date;    // "planned": you set a limit, "passed": went past it, "extra": five more minutes
- (NSInteger)count:(NSString *)field from:(NSInteger)day to:(NSInteger)last;   // days are numbers like 20261227
@end

#pragma mark - On the feed

extern NSNotificationName const SovSessionCoverNotification;   // a card went up or came down; main thread

@class SovSessionCover;
@interface SovereignSession : NSObject
@property (nonatomic, copy) NSTimeInterval (^uptime)(void);      // replaced in tests
+ (instancetype)shared;
+ (void)install;                                 // defaults, settings rows, menu entry; from %ctor
- (void)feedAppeared:(UIViewController *)feed;   // the For You feed, not Following or Friends
- (void)feedLeft:(UIViewController *)feed;
- (BOOL)isHolding:(id)feed;                      // a card covers this feed: nothing plays or pulls under it
- (BOOL)isHoldingService:(id)playControl;        // the same, asked by the feed's play service
- (void)startNow;                                // ask now, whatever the switch says
- (NSDictionary<NSString *, NSNumber *> *)sessionsFrom:(NSInteger)day to:(NSInteger)last;   // planned, passed, extra
- (void)eraseLog;

// For SovereignCalm, which shares this place on the feed: one card at a time, whoever
// it is from. Session's own card waits until a guest is gone.
+ (NSInteger)cutoff;                             // minutes after midnight; also the bedtime
- (BOOL)hasCutoff;                               // the feed really stops then
@property (nonatomic, readonly, strong) SovSessionCover *cover;      // what lies over the feed now, or nil
@property (nonatomic, readonly) UIViewController *feedInFront;       // For You, while it is what is on screen
@property (nonatomic, readonly) BOOL isNearEnd, isExtended;          // the limit of this sitting; "five more minutes"
- (void)rest:(SovSessionCover *)guest;           // the feed stops behind this card
- (void)lift:(SovSessionCover *)guest;           // and goes on, unless Session has something to say
@end

#pragma mark - Screens

// Lies over the feed and keeps every drag from reaching it.
@interface SovSessionCover : UIView
@property (nonatomic, readonly) UILabel *ahead;   // "Next 8 videos: about 4 min", hidden until known
// The words around the middle, `lift` above it, and the buttons at the bottom, on one screen and clear of TikTok's
// tabs. While it is too tall, one after another of `spare` is called to take something out.
- (void)layWords:(UIStackView *)words buttons:(UIStackView *)buttons lift:(CGFloat)lift spare:(NSArray<dispatch_block_t> *)spare;
@end

@interface SovSessionAskCard : SovSessionCover
- (instancetype)initWithVideos:(NSInteger)videos minutes:(NSInteger)minutes last:(SovPlan)last;
- (instancetype)initWithVideos:(NSInteger)videos minutes:(NSInteger)minutes last:(SovPlan)last why:(NSString *)why;   // why the numbers are not the usual ones, or nil
@property (nonatomic, copy) void (^onPick)(SovPlan plan, BOOL remember);
@end

@interface SovSessionEndCard : SovSessionCover
- (instancetype)initWithState:(SovSessionState *)state cutoff:(NSString *)cutoff reopens:(NSString *)reopens;
@property (nonatomic, copy) dispatch_block_t onDone, onMore, onWeek;   // no onWeek, no link
- (void)rest;                                    // what stays after "Done"
@end

@interface SovSessionLine : UIView
- (void)show:(double)progress text:(NSString *)text animated:(BOOL)animated;
@end

@interface SovSessionController : UITableViewController
@end
