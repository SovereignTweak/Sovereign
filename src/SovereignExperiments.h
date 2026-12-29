// Sovereign experiments: the values TikTok's server set for this phone, and what
// it changed since you last looked. Reads only; changes nothing in TikTok.
//
// Where they are (48.3.0, read in the code; the map shows the getter running on the
// phone, but nobody has looked at what it returns there yet):
// +[AWEOnlineABTestManager sharedManager] -abTestData is the server's last answer,
// one dictionary, name to value. TikTok replaces it as a whole, and both the getter
// and the setter are atomic, so any thread may read it.
//
// Not -[AWEABTestManager currentActiveABTestData]. That one holds what TikTok has
// asked for so far in this run, with its own built-in values among them, so its
// names come and go with what you open: two readings 35 minutes apart differed in 509.
#import <UIKit/UIKit.h>
#import "Settings/SovHomeUI.h"

// One value. `before` and `parts` are only there in a list of changes.
@interface SovExperiment : NSObject
@property (nonatomic, readonly, copy) NSString *name;       // TikTok's: comment_suggested_search
@property (nonatomic, readonly, copy) NSString *title;      // Comment suggested search
@property (nonatomic, readonly) NSUInteger area;            // index in +areas
@property (nonatomic, readonly, strong) id value, before;   // cleaned; nil: the server does not send it
@property (nonatomic, readonly, copy) NSString *words, *wordsBefore;             // "On", "3h", "12 settings"
@property (nonatomic, readonly, copy) NSArray<NSArray<NSString *> *> *parts;     // @[path, was, is]: what differs inside. "" for not there
@property (nonatomic, readonly) NSUInteger partCount;       // of which `parts` holds the first ones
@end

// What one comparison found, or several taken together.
@interface SovExperimentChanges : NSObject
@property (nonatomic, readonly, strong) NSDate *when;                    // of a single comparison
@property (nonatomic, readonly, copy) NSString *version;                 // TikTok's new version, if it was updated in between
@property (nonatomic, readonly, copy) NSArray<SovExperiment *> *changed, *started, *stopped;
@property (nonatomic, readonly, copy) NSArray<SovExperiment *> *restless;   // differ nearly every time, so they say little
@property (nonatomic, readonly) NSUInteger count;                        // without the restless ones
@end

// Everything a visit to the screen needs. Never changes once made.
@interface SovExperimentLook : NSObject
@property (nonatomic, readonly, copy) NSArray<SovExperiment *> *all;     // by title; empty: nothing could be read
@property (nonatomic, readonly, strong) NSDate *since;                   // your last visit. nil on the first one
@property (nonatomic, readonly, strong) SovExperimentChanges *changes;   // since then
@property (nonatomic, readonly, copy) NSArray<SovExperimentChanges *> *days;   // each comparison that found something, newest first
- (SovExperiment *)named:(NSString *)name;
- (NSArray<SovExperiment *> *)inArea:(NSUInteger)area;
@end

@interface SovereignExperiments : NSObject
+ (instancetype)shared;
+ (void)install;                                                         // from %ctor: the rows, and the look once a day

// The callback runs on the main thread, everything else on a queue of its own.
- (void)look:(void (^)(SovExperimentLook *look))done;
- (void)find:(NSString *)text in:(NSArray<SovExperiment *> *)list then:(void (^)(NSArray<SovExperiment *> *found))done;

// For tests and previews: another folder, another source, another clock.
- (instancetype)initWithFolder:(NSString *)folder read:(NSDictionary *(^)(void))read;
@property (atomic, copy) NSDate *(^clock)(void);
@property (atomic, copy) NSString *(^version)(void);
- (void)compareIfDue;                                                    // at most once per calendar day
- (void)wait;                                                            // until the queue is empty

// The parts, on their own.
+ (NSArray<NSDictionary *> *)areas;                                      // @{@"title", @"symbol", @"color"}, what you can see first
+ (NSUInteger)areaOf:(NSString *)name;                                   // a guess from the words in the name
+ (NSString *)titleOf:(NSString *)name;
+ (id)clean:(id)value name:(NSString *)name;                             // accounts, keys and link signatures taken out
+ (NSString *)wordsFor:(id)value name:(NSString *)name;
+ (NSArray<NSArray<NSString *> *> *)inside:(id)value;                    // @[path, words], one per value in it
+ (NSString *)since:(NSDate *)date now:(NSDate *)now;                    // "since Tuesday"

// Flags whose code was read, with what they do in plain words.
+ (NSArray<NSDictionary *> *)known;                                      // @{@"name", @"title", @"words": ^NSString *(id value)}
+ (NSDictionary *)knownNamed:(NSString *)name;
+ (NSString *)whatOf:(NSString *)name value:(id)value;                   // nil if its code was not read
@end

#pragma mark - Screens

@interface SovExperimentsScreen : SovHomeList <UISearchResultsUpdating>
- (instancetype)initWithSource:(SovereignExperiments *)source;
@end
