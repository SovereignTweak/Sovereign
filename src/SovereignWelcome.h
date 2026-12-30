// The first minute with Sovereign, and what is on before anybody chose anything.
//
// Hardly anyone changes a setting (in one count of Word users, fewer than one in twenty), so what
// is on from the start is what Sovereign is. One line on the feed says what is already done, and a
// ring shows where everything else is. Whatever people differ about, SovereignMeet asks when it
// comes up. The three cards, with "Want help stopping?", are in About for whoever wants them.
//
// Who had Sovereign before sees none of it, and nothing changes for them: what used to be on
// stays on. "Show the welcome again" is in About.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SovWelcomeEnd) { SovWelcomeNothing, SovWelcomeColor, SovWelcomeWater };

@interface SovereignWelcome : NSObject
+ (void)launched;                                // from %ctor, before anything reads a setting
+ (void)install;
+ (void)showFrom:(UIViewController *)from;       // again, from About
+ (void)choose:(SovWelcomeEnd)end;               // what the answer switches on
+ (NSDictionary *)defaults;                      // what is on from the start, where that changed with 2.0. Each module registers its own
+ (NSDictionary *)before;                        // and what it was before
+ (NSDictionary *)changed;                       // the same for 1.1
+ (NSDictionary *)unchanged;
+ (NSDictionary *)offer;                         // after an update: what would be different with today's defaults. nil: nothing, or seen
+ (void)offered;
@end

@interface SovWelcomeScreen : UIViewController
@property (nonatomic, copy) NSArray<NSNumber *> *pages;       // 0 what is done, 1 the question, 2 the crown. 0 and 2 unless set
@property (nonatomic, readonly) NSInteger page;
@property (nonatomic, readonly) SovWelcomeEnd end;
@property (nonatomic, copy) void (^done)(SovWelcomeEnd end, BOOL skipped);
@property (nonatomic, copy) void (^preview)(SovWelcomeEnd end);      // nothing: as it was
- (void)next;
- (void)pick:(SovWelcomeEnd)end;
- (void)skip;
@end
