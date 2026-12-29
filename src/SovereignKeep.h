// Sovereign keep: come back to a video.
//
//   SovKeepStore    "Watch later" and reminders, in one small file on the phone
//   SovKeepTrail    what was on screen, and whether the feed has lost it
//   SovKeepTimes    "Tonight", "Tomorrow morning", "Saturday"
//   SovereignKeep   the offer on the feed, the menu, playing a list in a row
//   SovKeepList     the one screen for all three
//
// TikTok is told nothing about any of it: no like, no favorite, no request of our own.
// A video is opened with TikTok's own address for it, and that is when it learns that
// you watch it.
#import "SovereignJournal.h"

// A video you want to come back to. An entry like any in History, with dates.
@interface SovKept : SovJournalEntry
@property (nonatomic, strong) NSDate *saved;      // in Watch later since then, or nil
@property (nonatomic, strong) NSDate *due;        // the reminder, or nil
@property (nonatomic, strong) NSDate *watched;    // left the lists because you watched it, or nil
@property (nonatomic, assign) BOOL told;          // its reminder was shown and put away
@property (nonatomic, assign) double length;      // seconds, 0 if unknown
+ (instancetype)keptFrom:(NSDictionary *)facts;   // +[SovereignJournal factsAbout:]; nil if there is no ID
@end

#pragma mark - The file

@interface SovKeepStore : NSObject                // main thread; written on a queue of its own
- (instancetype)initWithFile:(NSString *)path;    // nil: in memory only
@property (nonatomic, readonly) NSArray<SovKept *> *later;       // newest first
@property (nonatomic, readonly) NSArray<SovKept *> *reminders;   // soonest first
@property (nonatomic, readonly) NSArray<SovKept *> *watched;     // the last twenty, latest first
- (SovKept *)entry:(NSString *)item;
- (NSArray<SovKept *> *)dueAt:(NSDate *)now;      // longest overdue first

- (void)save:(SovKept *)video at:(NSDate *)now;   // to Watch later, or back into it
- (void)unsave:(NSString *)item;
- (void)remind:(SovKept *)video at:(NSDate *)due;
- (void)unremind:(NSString *)item;
- (void)tell:(NSString *)item;                    // the reminder was put away: it stays in the list, quietly
- (void)watched:(NSString *)item at:(NSDate *)now;   // out of Watch later; a reminder still to come stays
- (void)forget:(NSString *)item;                  // everywhere
- (void)wait;                                     // until it is on disk; tests
@end
extern NSNotificationName const SovKeepChangedNotification;

#pragma mark - What was on screen

@interface SovKeepTrail : NSObject
// A video of For You is on screen, and `list` is what the feed holds now. YES: every video
// that was seen in it before this one is gone.
- (BOOL)shown:(id)model list:(NSArray *)list;
@property (nonatomic, readonly) BOOL alone;       // only one had been seen: it may just have been taken out
- (void)drop:(NSString *)item;                    // it was skipped, not watched
- (void)clear;
@property (nonatomic, readonly) NSArray *models;  // newest first, without the one on screen
@end

#pragma mark - Times

@interface SovKeepTimes : NSObject
// @[title, NSDate], the ones that make sense now. At least an hour ahead.
+ (NSArray<NSArray *> *)choicesAt:(NSDate *)now;
+ (NSString *)textFor:(NSDate *)date now:(NSDate *)now;    // "Today, 8:00 PM", "Sat, Jan 2, 10:00 AM"
+ (NSString *)inText:(NSDate *)date now:(NSDate *)now;     // the same inside a sentence: "today, 8:00 PM"
+ (NSString *)dayFor:(NSDate *)date now:(NSDate *)now;     // "Today", "Tomorrow", "Saturday, January 2"
+ (NSString *)shortDayFor:(NSDate *)date now:(NSDate *)now;   // "Today", "Dec 23"
@end

#pragma mark - The feature

@interface SovereignKeep : NSObject
+ (instancetype)shared;
+ (void)install;                                  // defaults, settings rows, the menu; from %ctor
@property (nonatomic, strong) SovKeepStore *store;
@property (nonatomic, readonly) SovKeepTrail *trail;

// From the hooks. Main thread.
- (void)feedAppeared:(UIViewController *)feed;    // ignored unless it is For You
- (void)refreshAsked;                             // you pulled the feed down, or tapped Home
- (void)full:(id)model page:(UIViewController *)page;   // a video or photo post fills the screen, anywhere
- (void)gone:(id)model;                           // it left the screen
- (void)looped:(UIViewController *)page;          // the video on that page ended and starts again

// What the menu and the screens do.
- (BOOL)save:(id)model;                           // YES: it is in Watch later now, NO: it was taken out
- (void)remind:(SovKept *)video at:(NSDate *)due from:(UIViewController *)from;
- (void)unremind:(NSString *)item;
- (void)play:(NSArray<SovJournalEntry *> *)videos inARow:(BOOL)inARow from:(UIViewController *)from;
- (void)recent:(void (^)(NSArray<SovJournalEntry *> *videos))done;   // newest first, without the one on screen
- (void)goBackFrom:(UIViewController *)from;
- (NSArray<UIMenuElement *> *)timesFor:(SovKept *)video from:(UIViewController *)from;   // the reminder menu

+ (NSString *)addressFor:(NSArray<SovJournalEntry *> *)videos;       // TikTok's own, for one video or a list
- (NSArray *)inOrder:(NSArray *)models for:(NSArray<NSString *> *)asked;    // our list as it was asked for, not as the server sent it; others untouched

@property (nonatomic, copy) NSDate *(^clock)(void);                  // these four are
@property (nonatomic, copy) UIWindow *(^window)(UIView *view);
@property (nonatomic, copy) id (^center)(void);                      // UNUserNotificationCenter
@property (nonatomic, copy) void (^open)(NSString *address, NSString *web, UIViewController *from);   // replaced in tests
@end

#pragma mark - Screens

typedef NS_ENUM(NSInteger, SovKeepTab) { SovKeepTabSeen, SovKeepTabLater, SovKeepTabReminders };

@interface SovKeepList : UITableViewController
+ (void)presentFrom:(UIViewController *)from tab:(SovKeepTab)tab;
- (instancetype)initWithTab:(SovKeepTab)tab;
@end

// "Go back to @name", for a few seconds after the feed has jumped.
@interface SovKeepPill : UIButton
- (instancetype)initWithText:(NSString *)text;
@end

// A reminder whose time has come, over whatever is on screen.
@interface SovKeepCard : UIView
- (instancetype)initWithVideos:(NSArray<SovKept *> *)videos;
@property (nonatomic, copy) dispatch_block_t onPlay, onOther, onClose;   // other: an hour later, or the list
@end

// The day and time of a reminder.
@interface SovKeepPicker : UIViewController
+ (UIViewController *)sheetAt:(NSDate *)start from:(NSDate *)earliest then:(void (^)(NSDate *))done;
@end
