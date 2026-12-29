// What TikTok logs: TikTok watching you, watched.
//
//   SovereignLog.x        the doors in TikTok's code, and nothing else
//   SovereignLog.m        counting. Entries live in memory, at most a thousand; what
//                         reaches the disk is how many, by kind, by day
//   SovereignLogWords.m   what an entry means in plain words, and what is hidden
//   SovereignLogScreens.m the screens
#import <UIKit/UIKit.h>

extern NSString *const SovLogOn;      // "sov_trackLog"

// What became of an entry, as seen and not as guessed.
typedef NS_ENUM(uint8_t, SovLogFate) {
    SovLogDropped,     // went no further, and it was not Sovereign: TikTok leaves some out itself
    SovLogPassedOn,    // handed to the part of TikTok that sends
    SovLogHeld,        // stopped by "Send only opening and closing"
    SovLogOurs,        // stopped because it named a screen of Sovereign
    SovLogUnknown,     // not seen to arrive, but nothing has been yet: this TikTok may send in a way we don't know
};

#pragma mark - The doors (any thread)

// One entry passes through about 15 methods that call each other. A door is put on the
// stack of the first one; the ones inside it with the same name are the same entry.
typedef struct SovLogDoor {
    struct SovLogDoor *outer;
    __unsafe_unretained id name;      // the caller's, for as long as the call lasts
    CFTypeRef said;
    SovLogFate fate;
} SovLogDoor;

BOOL SovLogEnter(SovLogDoor *door, id name);              // YES: this is a new one, so SovLogLeave must follow
void SovLogLeave(SovLogDoor *door, id params);
void SovLogMark(id name, id params, SovLogFate fate);     // from further inside: what became of it
void SovLogAsk(id task);                                  // a request goes out

#pragma mark - Counting

@interface SovLogVideo : NSObject                         // entries are kept with the video that was on screen
@property (nonatomic, readonly, copy) NSString *who;      // "@name", may be nil
@property (nonatomic, readonly, strong) NSDate *when;
@property (atomic, readonly) NSInteger count;
@end

@interface SovLogEntry : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSDictionary *said; // as TikTok wrote it: only words, numbers, lists. Show it through SovLogFacts
@property (nonatomic, readonly) NSTimeInterval when;      // since 2001
@property (nonatomic, readonly) SovLogFate fate;
@property (nonatomic, readonly, strong) SovLogVideo *video;   // nil before the first one
+ (instancetype)name:(NSString *)name said:(NSDictionary *)said when:(NSTimeInterval)when fate:(SovLogFate)fate video:(SovLogVideo *)video;
@end

@interface SovLogDay : NSObject <NSCopying>
@property (nonatomic, copy) NSString *day;                // "2026-12-27"
@property (nonatomic) NSInteger entries, held, dropped, videos, requests, batches;   // batches: requests that carry entries to TikTok
@property (nonatomic) NSInteger typical;                  // entries from one video to the next, the middle one of the day. 0: not known
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *kinds, *servers;   // today only
@end

@interface SovLogNow : NSObject
@property (nonatomic, readonly) NSArray<SovLogEntry *> *entries;    // newest first
@property (nonatomic, readonly) SovLogDay *today;
@property (nonatomic, readonly) NSArray<SovLogDay *> *days;         // before today, newest first
@end

@interface SovereignLog : NSObject
+ (instancetype)shared;
+ (void)install;                                          // the switch and the way in, under Privacy
+ (BOOL)isOn;
- (instancetype)initWithFile:(NSString *)path;            // tests and previews

- (void)note:(NSString *)name said:(NSDictionary *)said fate:(SovLogFate)fate when:(NSTimeInterval)when;
- (void)request:(NSString *)address when:(NSTimeInterval)when;
- (void)video:(NSString *)number who:(NSString *)who when:(NSTimeInterval)when;

@property (atomic, readonly) NSUInteger changes;          // goes up with everything above: cheap to look at
- (void)now:(void (^)(SovLogNow *now))then;               // on the main thread
- (SovLogNow *)nowAtOnce;                                 // waits. Tests and previews
- (void)forgetEntries;
- (void)forgetEverything;                                 // the counts too
- (void)flush;                                            // wait until it is on disk
@end

NSDictionary *SovLogCopy(id params);                      // words, numbers and lists; anything else as the name of its class

#pragma mark - Words

@interface SovLogKind : NSObject
@property (nonatomic, readonly, copy) NSString *name, *title, *line, *symbol;
@property (nonatomic, readonly) BOOL known;               // no: title is TikTok's own name, line is nil
@property (nonatomic, readonly) BOOL aboutYou;            // what you did, saw or are, not how the app runs
+ (instancetype)named:(NSString *)name;
+ (NSArray<SovLogKind *> *)all;                           // the ones with words
@end

NSString *SovLogReading(SovLogEntry *entry);              // one sentence made of what this entry says. nil if there is nothing safe to say
NSArray<NSArray<NSString *> *> *SovLogGuesses(NSDictionary *said);   // @[@"You skip it", @"47%"], from the scores inside

@interface SovLogFact : NSObject
@property (nonatomic, readonly, copy) NSString *path;     // "log_pb.impr_id"
@property (nonatomic, readonly, copy) NSString *value;    // "" when empty; what kind of thing it is when hidden
@property (nonatomic, readonly, copy) NSString *meaning;  // may be nil
@property (nonatomic, readonly) BOOL hidden, empty;       // empty: nothing, 0 or false
@end
NSArray<SovLogFact *> *SovLogFacts(NSDictionary *said);   // everything it said, in order of name
NSString *SovLogHides(NSString *key);                     // by the name alone: "an account", "a key" ..., or nil
NSString *SovLogText(SovLogEntry *entry);                 // to copy. Hidden stays hidden

NSArray<NSString *> *SovLogServer(NSString *host);        // @[title, line]: what a server is for
NSString *SovLogCount(NSInteger n);

#pragma mark - Screens

@interface SovLogScreen : UITableViewController           // the live list
- (instancetype)initWithLog:(SovereignLog *)log;
+ (void)presentFrom:(UIViewController *)from;
@end
@interface SovLogEntryScreen : UITableViewController
- (instancetype)initWithEntry:(SovLogEntry *)entry;
@end
@interface SovLogKindsScreen : UITableViewController
- (instancetype)initWithDay:(SovLogDay *)today;
@end
@interface SovLogServersScreen : UITableViewController
- (instancetype)initWithDay:(SovLogDay *)today;
@end
@interface SovLogDaysScreen : UITableViewController
- (instancetype)initWithNow:(SovLogNow *)now;
@end
