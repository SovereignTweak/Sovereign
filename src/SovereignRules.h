// Sovereign rules: "less like this" that holds, because this phone enforces it.
//
//   SovRule         one thing you muted: a creator, sound, hashtag, word, topic, or
//                   videos like one you were shown. Treated as immutable once added.
//   SovereignRules  the store. Matching is safe on any thread; everything that
//                   changes the rules is main thread only.
//
// Rules only touch For You: they feed SovereignFeedFilter, which only For You uses.
#import <UIKit/UIKit.h>
#import "SovereignCore.h"

typedef NS_ENUM(NSInteger, SovRuleKind) {
    SovRuleCreator, SovRuleHashtag, SovRuleWord, SovRuleSound, SovRuleSimilar, SovRuleTopic,
};
typedef NS_ENUM(NSInteger, SovRuleSpan) { SovRuleDay, SovRuleWeek, SovRuleForGood };

NSTimeInterval sovRuleExpiry(SovRuleSpan span, NSTimeInterval now);         // 0 = for good
NSString *sovRuleUntil(NSTimeInterval expires, NSTimeInterval now);         // "until Friday", nil if for good
BOOL sovRuleQuietAt(time_t when, NSInteger start, NSInteger end, NSInteger days);  // minutes, minutes, bit 0 = Sunday
extern NSTimeInterval (*SovRulesClock)(void);                                // tests: what time it is. NULL: the real one

@interface SovRule : NSObject <NSCopying>
@property (nonatomic, copy) NSString *ruleID;
@property (nonatomic) SovRuleKind kind;
@property (nonatomic, copy) NSString *value;          // what is compared: folded handle, tag or words; a sound or video id
@property (nonatomic, copy) NSString *label;          // what is shown: "@noodle.nook", "#ramen"
@property (nonatomic, copy) NSString *detail;         // second line, may be nil: display name, artist
@property (nonatomic, copy) NSString *userID;         // creators: survives a changed handle. May be nil
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *terms;   // similar: "ramen" 2 as a hashtag, "hack" 1, "sound:id" 1.5
@property (nonatomic) NSTimeInterval expires;         // seconds since 1970, 0 = for good
@property (nonatomic) NSTimeInterval created;
@property (nonatomic) BOOL quietOnly;                 // only during quiet hours
@property (nonatomic) BOOL timed;                     // only at its own hours, by the clock on the wall:
@property (nonatomic) NSInteger starts, ends, days;   // as for sovRuleQuietAt
@property (nonatomic) NSInteger every;                // topics: at most one in this many videos. 0 = none at all
@property (nonatomic, readonly) NSString *key;        // kind + value: two rules with the same key are the same rule
- (BOOL)endedAt:(NSTimeInterval)now;
- (BOOL)appliesAt:(NSTimeInterval)now quiet:(BOOL)quiet;   // not ended, and this is one of its hours
- (NSString *)termList:(NSUInteger)max;               // similar: "#noodles, the sound, ramen and more"
+ (instancetype)kind:(SovRuleKind)kind value:(NSString *)value label:(NSString *)label;
+ (instancetype)ruleFromText:(NSString *)typed;       // "@name", "#tag" or words. nil if there is nothing to match
+ (instancetype)topic:(NSString *)name;               // "Current Affairs", as TikTok writes it
- (NSDictionary *)json;
+ (instancetype)ruleFromJSON:(id)json;                // nil unless every field makes sense
@end

// What a file holds, checked but not applied yet.
@interface SovRulesImport : NSObject
@property (nonatomic, copy) NSArray<SovRule *> *fresh;
@property (nonatomic) NSUInteger known, unreadable;
@property (nonatomic, copy) NSDictionary *filters;    // nil if the file has none
@end

NSString *sovRuleHours(SovRule *rule);                // "22:00 to 07:00, weekdays", nil if it has no hours

extern NSNotificationName const SovRulesChangedNotification;   // main thread

@interface SovereignRules : NSObject
+ (instancetype)shared;
+ (void)install;                                      // defaults, settings rows, the menu action, -start; from %ctor
+ (void)registerDefaults;
- (void)start;                                        // load, listen, feed the filter. Idempotent

// Any thread.
// source: the rule's ruleID, or "old", "new" or "language" for a filter.
- (SovereignReason *)hitForModel:(id)model;
// The word rule that something said in a video matches, and the line it is in.
- (SovRule *)ruleForSpoken:(NSArray<NSString *> *)lines line:(NSUInteger *)line model:(id)model;
+ (BOOL)isFollowed:(id)author;                        // following or friends

// Main thread.
@property (nonatomic, readonly, copy) NSArray<SovRule *> *rules;   
- (SovRule *)ruleLike:(SovRule *)rule;                // the one with the same key
- (void)add:(NSArray<SovRule *> *)rules saying:(NSString *)what;    // replaces same-key rules
- (void)remove:(NSArray<SovRule *> *)rules saying:(NSString *)what;
- (void)replace:(SovRule *)rule with:(SovRule *)edited;             // no undo entry: the editor is its own undo
- (NSString *)undoTitle;                              // "Deleted #fitcheck", nil if there is nothing to undo
- (void)undo;
- (NSInteger)blockedBy:(NSString *)source;
- (NSTimeInterval)lastBlockedBy:(NSString *)source;
- (NSInteger)blockedInAll;
- (void)recentlyJudged:(NSInteger *)judged blocked:(NSInteger *)blocked;   // of the last 100 videos

// What the sheet offers for a video, and the hashtags it left out as too common.
+ (NSArray<SovRule *> *)suggestionsForModel:(id)model;
+ (NSArray<NSString *> *)commonHashtagsForModel:(id)model;

- (NSData *)exportData;
- (SovRulesImport *)readImport:(NSData *)data error:(NSString **)problem;
+ (void)applyFilters:(NSDictionary *)filters;
+ (NSArray<SovRule *> *)rulesFromOldLists;            // the older keyword, creator and hashtag lists
- (void)moveOldLists;                                 // makes them rules and empties them; undo puts them back

- (void)flush;                                        // wait until everything is on disk
@end

// The "Less like this" sheet and the rules screen, each in its own navigation controller.
@interface SovereignRulesUI : NSObject
+ (void)showLessLikeThis:(id)model from:(UIViewController *)from;
+ (void)showRulesFrom:(UIViewController *)from;
@end
