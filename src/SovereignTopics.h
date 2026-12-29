// Sovereign topics: what TikTok says a video is about ("Comedy", "Current Affairs"),
// as something to make rules on. The rules themselves are SovRules of the kind
// SovRuleTopic and live with the others in SovereignRules.
//
//   SovSpacing           "less": at most one in so many videos, in feed order
//   SovTopicsSeen        which topics this phone has seen, and how often
//   SovTopicsController  the list to choose from
//
// About one video in four has no topics. Nothing here ever touches those.
#import "SovereignRules.h"

// One spelling for comparing: "Science & Education" is "science and education".
NSString *sovTopicKey(NSString *name);
NSArray<NSString *> *sovTopicKeys(id model);      // any thread; kept on the model

// "At most 1 in 5", "Never two in a row", or nil if the rule mutes.
NSString *sovTopicLimit(SovRule *rule);
NSArray<NSNumber *> *sovTopicLimits(SovRule *rule);   // the ones to choose from, and its own

// Everything a topic can be set to, for a button. Makes the change itself, then says
// what the rule is now (nil: none). A new rule lasts for span.
UIMenu *sovTopicMenu(SovRule *topic, SovRuleSpan span, void (^then)(SovRule *now));

// Remembers what went into For You and what was on screen, in order.
@interface SovSpacing : NSObject
// What to leave out of a page, by index, and the rule that says so. Never all of it: when
// there is nothing else, one is let through. Any thread.
//   rules  the ones in force now
//   spare  videos that are never left out. They do count as one
//   fresh  the page replaces what was not watched yet
- (NSDictionary<NSNumber *, SovRule *> *)pick:(NSArray *)page fresh:(BOOL)fresh rules:(NSArray<SovRule *> *)rules spare:(BOOL (^)(id model))spare;
// This video is on screen. If it came in under other rules, or never was in a page:
// the rule that says it came too soon. After three in a row the next one plays, and
// one you go back to plays too. Main thread.
- (SovRule *)shown:(id)model rules:(NSArray<SovRule *> *)rules spare:(BOOL (^)(id model))spare;
- (void)gone:(id)model;                           // something else skipped it: it does not count
@end

@interface SovTopicCount : NSObject
@property (nonatomic, copy) NSString *name, *key;
@property (nonatomic) NSInteger videos;
@end

@interface SovTopicsSeen : NSObject
@property (nonatomic, copy) NSArray<SovTopicCount *> *topics;   // most seen first
@property (nonatomic) NSInteger videos, tagged;                 // all of them, and those with a topic
- (double)share:(NSSet<NSString *> *)keys;                      // of all videos, those with at least one of these
+ (instancetype)from:(NSArray<NSArray *> *)rows;                // @[topics with newlines between, count]
+ (void)load:(void (^)(SovTopicsSeen *seen))done;               // the last 30 days of the journal
@end

@interface SovTopicsController : UITableViewController
- (instancetype)initWithSeen:(SovTopicsSeen *)seen;             // nil: ask the journal
@end
