// Sovereign journal: a private memory of the feed, in SQLite on the phone.
//
//   SovereignJournal       records what was on screen and what was blocked, and
//                          answers questions about it
//   SovJournalFind         "Find a video": search everything you have seen
//   SovJournalFeed         "Stats": time, ads, creators, hashtags, sessions
//   SovJournalBlocked      what was blocked, why, and how to get it back
//
// Everything is in Documents/Sovereign/journal, which is left out of backups.
// Nothing leaves the phone unless you export it.
#import <UIKit/UIKit.h>
#import "SovereignCore.h"

// Why a video was blocked, one kind for each switch that can do it. Used wherever
// blocked videos are counted. Stored in the database: add at the end only.
typedef NS_ENUM(NSInteger, SovKind) {
    SovKindAd = 0,
    SovKindDisguised, // filed as a normal video, or carrying a paid label
    SovKindShop,
    SovKindPitch,
    SovKindRule,      // something you muted, or a filter on the Rules screen
    SovKindFilter,    // length, photo posts, already seen (source "feed....")
    SovKindCopy,      // TikTok treats it as a video you have seen (source "feed.copy")
    SovKindCount,
};
extern NSString *sovKindName(SovKind kind);       // "Disguised ads"
extern NSString *sovKindOne(SovKind kind);        // "disguised ad"
extern NSString *sovKindSymbol(SovKind kind);
extern UIColor *sovKindColor(SovKind kind);
extern SovKind sovKindOf(SovSignal signals, NSString *rule, NSString *source);   // the last two from the blocked event, or nil

// A line at the bottom of a view, with a way back if undo is given.
extern void sovJournalToast(NSString *text, UIView *in, void (^undo)(void));
extern const CGFloat SovToastRoom;                // what a list keeps free for it

// One video, as remembered.
@interface SovJournalEntry : NSObject
@property (nonatomic, assign) long long row;
@property (nonatomic, copy) NSString *item, *uid, *handle, *name, *caption, *sound, *rule;
@property (nonatomic, copy) NSArray<NSString *> *tags, *reasons;
@property (nonatomic, assign) BOOL photo;
@property (nonatomic, strong) NSDate *date;       // last seen, or last blocked
@property (nonatomic, assign) double seconds;
@property (nonatomic, assign) NSInteger times;
@property (nonatomic, assign) double guess;       // seconds TikTok expected, 0 if it did not say
@property (nonatomic, assign) SovSignal signals;
@property (nonatomic, assign) SovKind kind;       // blocked entries only
@property (nonatomic, copy) NSString *said;        // the line a search found: "Said at 0:12: ..." (SovereignSpoken)
@property (nonatomic, readonly) NSString *link;   // https://www.tiktok.com/...
@end

// A name with an amount next to it: a creator, a hashtag.
@interface SovJournalTop : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) double seconds;
@property (nonatomic, assign) NSInteger count;
@property (nonatomic, assign) double guess;       // topics: seconds TikTok expected
@end

// One of them in a list, and what a list says when it is empty.
@interface SovJournalCell : UITableViewCell
@property (nonatomic, strong) UILabel *who, *when, *caption, *more;
@property (nonatomic, strong) UIImageView *mark;
- (void)show:(SovJournalEntry *)e blocked:(BOOL)blocked words:(NSArray<NSString *> *)words;
@end
extern UIView *sovJournalEmpty(NSString *symbol, NSString *title, NSString *text);

// Everything the Stats screen says about a stretch of days.
@interface SovJournalStats : NSObject {
@public
    NSInteger blockedBy[SovKindCount];
    double hours[24];                  // seconds on screen, by hour of the day
}
@property (nonatomic, assign) double seconds;
@property (nonatomic, assign) NSInteger videos;       // seen
@property (nonatomic, assign) NSInteger moves;        // the same, one that came back counted again
@property (nonatomic, assign) NSInteger skipped;      // left within three seconds
@property (nonatomic, assign) NSInteger blocked;
@property (nonatomic, assign) NSInteger arrived;      // sent by the feed: seen there or blocked
@property (nonatomic, assign) NSInteger commercial;   // of those, selling something
@property (nonatomic, assign) NSInteger boosted;      // of the rest, pushed by TikTok staff
@property (nonatomic, copy) NSArray<SovJournalTop *> *creators, *hashtags;
// TikTok's guess for the videos in For You that came with one, and what you did.
@property (nonatomic, assign) NSInteger guessed, longer;      // longer: stayed longer than it expected
@property (nonatomic, assign) double expected, stayed;        // seconds
@property (nonatomic, copy) NSArray<SovJournalTop *> *topics; // seen five times or more, most underrated first
@end

@interface SovereignJournal : NSObject
+ (instancetype)shared;
+ (void)install;                                       // defaults, settings rows, menu actions; from %ctor
+ (BOOL)isOn;                                          // the sov_journal switch
- (instancetype)initWithFolder:(NSString *)dir fullText:(BOOL)fts;   // fts NO: act as if FTS5 were missing

#pragma mark Recording (main thread)
- (void)start;                                         // idempotent
- (void)shown:(id)model elsewhere:(BOOL)elsewhere;           // elsewhere: not in For You
- (void)ended:(id)model;                               // it left the screen
- (void)covered:(id)model;                             // its page went away; the clock stops
- (void)resumed:(id)model;                             // its page is back; starts nothing new
- (void)checkpoint;                                    // write what is known so far

// One line of history. at: NSDate, blocked: @YES or the seconds and times on screen.
+ (NSMutableDictionary *)factsAbout:(id)model;
- (void)write:(NSDictionary *)event;

#pragma mark For other modules
// Remember one more thing about every video, in a column of its own. Call it before
// the journal opens (from +install). `from` runs on the main thread and may return nil;
// an NSString, NSNumber or NSArray of strings (stored with a newline between them).
// The latest value that is not nil stays. type: "TEXT", "INTEGER" or "REAL".
+ (void)remember:(NSString *)column type:(NSString *)type from:(id (^)(id model))from;
// Something found out later about a video that is already in there. Known columns only.
- (void)note:(NSDictionary<NSString *, id> *)values item:(NSString *)itemID;
// Any question. A row is an array of NSString, NSNumber or NSNull. Tables: video, day,
// tag, video_tag, as in -p_schema.
- (void)ask:(NSString *)sql with:(NSArray *)values then:(void (^)(NSArray<NSArray *> *rows))done;

#pragma mark Asking (answers on the main thread)
// Newest first, 60 at a time. "@name" and "#tag" look only there. A new search
// cancels the one before it. date: only older than this, or nil.
- (void)find:(NSString *)text before:(NSDate *)date then:(void (^)(NSArray<SovJournalEntry *> *))done;
- (void)blockedOfKind:(NSInteger)kind before:(NSDate *)date then:(void (^)(NSArray<SovJournalEntry *> *))done;   // -1: all
// Days are numbers like 20261227.
- (void)statsFrom:(NSInteger)day to:(NSInteger)last then:(void (^)(SovJournalStats *))done;
- (void)daysFrom:(NSInteger)day to:(NSInteger)last then:(void (^)(NSDictionary<NSNumber *, NSNumber *> *seconds))done;
- (void)firstDay:(void (^)(NSDate *))done;             // nil when empty

#pragma mark Housekeeping
- (void)forget:(SovJournalEntry *)entry;
// What came up since then, shown or blocked. under: only what was on for less than so many
// seconds, 0 for all. A video that was seen on another day as well keeps that. Main thread, how many went.
- (void)forgetSince:(NSDate *)date under:(double)seconds then:(void (^)(NSInteger count))done;
- (void)eraseAll:(void (^)(void))done;
- (void)dropOlderThan:(NSInteger)days then:(void (^)(void))done;   // 0: keep everything
- (void)exportJSON:(void (^)(NSURL *file))done;        // nil if it could not be written
- (void)close:(void (^)(void))done;
@end

@interface SovJournalFind : UITableViewController
+ (void)presentFrom:(UIViewController *)from search:(NSString *)text;
@end

@interface SovJournalFeed : UIViewController   // Stats
+ (void)presentFrom:(UIViewController *)from;
@end

@interface SovJournalBlocked : UITableViewController
@property (nonatomic, assign) NSInteger kind;          // -1: all
+ (void)presentFrom:(UIViewController *)from;
@end

// The three housekeeping dialogs, shared by the settings rows and the menu.
@interface SovJournalKeeper : NSObject
+ (void)chooseRetentionFrom:(UIViewController *)from;
+ (void)exportFrom:(UIViewController *)from;
+ (void)eraseFrom:(UIViewController *)from then:(void (^)(void))done;
+ (void)open:(SovJournalEntry *)entry from:(UIViewController *)from;   // closes Sovereign, plays it in TikTok
+ (void)openCreator:(SovJournalEntry *)entry from:(UIViewController *)from;
@end
