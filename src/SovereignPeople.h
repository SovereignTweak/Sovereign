// Sovereign people: the few creators you care about, and only what they posted since you
// last looked. Oldest first, each once, then it is over.
//
//   SovereignPeople    who, and up to where you have watched. In Documents/Sovereign/people.json
//   SovPeopleScreen    "My people": look for new videos, then play them
//   SovPeoplePicker    choose somebody: who is on screen, or anybody in your watch history
#import <UIKit/UIKit.h>

@interface SovPerson : NSObject
@property (nonatomic, copy) NSString *uid, *secUid, *handle, *name;
@property (nonatomic) double until;                       // you have seen what was posted up to here
// From the last look, not kept.
@property (nonatomic, copy) NSArray *fresh;               // nil: not looked yet
@property (nonatomic) BOOL more;                          // there was more than one page of it
@property (nonatomic, copy) NSString *problem;
+ (instancetype)personFrom:(id)model;                     // the creator of a video. nil if TikTok does not say
@property (nonatomic, readonly) NSString *title;          // "Noodle Nook", or the handle
@end

extern const NSInteger SovPeopleMost;                     // each of them is one question to TikTok

@interface SovereignPeople : NSObject
+ (instancetype)shared;
+ (void)install;                                          // defaults and the menu action
+ (NSArray<NSDictionary *> *)rows;                        // its settings rows
- (instancetype)initWithFile:(NSString *)path;

@property (nonatomic, readonly, copy) NSArray<SovPerson *> *people;       // by name
- (BOOL)has:(NSString *)uid;
- (BOOL)add:(SovPerson *)person;                          // NO: already there, or the list is full
- (void)remove:(SovPerson *)person;
- (void)watchedAll;                                       // start again from now

// One person after the other. step: who comes next and how many are done.
- (void)look:(void (^)(SovPerson *next, NSInteger done))step then:(void (^)(void))done;
- (void)stopLooking;
@property (nonatomic, readonly) BOOL looking;
- (NSArray *)videos;                                      // everything found, oldest first
- (double)seconds;                                        // how long those are
- (void)watched:(id)model;                                // it came up: from now on it is not new
- (BOOL)play:(UIViewController *)from;                    // NO: nothing to play, or this TikTok has no such page

@property (nonatomic, copy) NSDate *(^clock)(void);       // replaced in tests
@end

@interface SovPeopleScreen : UITableViewController
+ (void)presentFrom:(UIViewController *)from;
@end

@interface SovPeoplePicker : UITableViewController
@property (nonatomic, copy) void (^picked)(SovPerson *person);
@end
