// One line, once in a while, when a feature would help right now: "A long one. Want the point?"
//
// Tours at the start do not teach (NN/g tested it), and a good feature that nobody finds is
// not there. So: nothing on the first day, then at most one a day, each at most twice, never
// for what somebody already uses. Two "No thanks" in a row, and it never speaks again.
#import <UIKit/UIKit.h>

@interface SovereignTips : NSObject
+ (instancetype)shared;
+ (void)install;
+ (void)used:(NSString *)what;                       // @"point", @"people", @"good", @"last": known, no need to tell
- (void)shown:(id)model;                             // a video came up in For You; main thread

// Which one fits, or nil. facts: @"seconds" long, @"point" @YES if there is one to get to,
// @"comments", @"today" videos, @"late" @YES near the bedtime.
- (NSString *)tipFor:(NSDictionary *)facts;
- (void)said:(NSString *)what;                       // it was shown
- (void)answered:(BOOL)yes;
@property (nonatomic, copy) NSDate *(^clock)(void);  // replaced in tests
@end
