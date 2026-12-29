// And after that? One small nice thing on the card when the feed rests.
//
// A card that only says stop leaves somebody alone with an empty hand. This gives the hand
// something, once, in one line, and asks for nothing back.
//
// What it may not do is hurt. Nobody knows here who has lost a mother, has no friends, cannot
// walk, should not eat or hates the job. So none of its own lines is about family, friends, looks,
// food, exercise, work, money or faith, none says "should" or "finally", and none counts what was
// wasted. tests/after_test.m reads every line for that. What is personal is
// written by the person: "Your own ideas" come up every other time, word for word.
#import <UIKit/UIKit.h>

@interface SovIdea : NSObject
@property (nonatomic, copy, readonly) NSString *text, *symbol;
@property (nonatomic, readonly) BOOL own;                    // somebody wrote it themself
@end

@interface SovereignAfter : NSObject                         // main thread
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
+ (NSArray<NSDictionary *> *)rows;                           // its settings, for the section of SovereignCalm
- (SovIdea *)idea;                                           // the next one; none twice before the others had their turn
- (NSArray<SovIdea *> *)ideasAt:(NSDate *)now;               // all that fit this hour, from the light outside too
+ (NSArray<SovIdea *> *)all;                                 // every line of ours that never changes, at any hour
@property (nonatomic, copy) NSArray<NSString *> *own;        // up to twenty, kept
@property (nonatomic, copy) NSDate *(^clock)(void);          // these two are replaced in tests
@property (nonatomic, copy) NSUInteger (^dice)(NSUInteger below);
@end

// The line for a card. A tap brings another one.
@interface SovAfterLine : UIControl
+ (instancetype)line;                                        // nil while it is switched off
@property (nonatomic, readonly) NSString *text;
@end

@interface SovAfterScreen : UITableViewController            // "Your own ideas"
+ (void)presentFrom:(UIViewController *)from;
- (void)add:(NSString *)text;
@end
