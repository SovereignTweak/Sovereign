// The first minute with Sovereign, and what is on before anybody chose anything.
//
// Hardly anyone changes a setting (in one count of Word users, fewer than one in twenty), so what
// is on from the start is what Sovereign is. Three short cards over the feed: what is already
// done, one question, and where everything else is. The answer to the question shows itself on
// the feed behind the card before you say yes.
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
@end

@interface SovWelcomeScreen : UIViewController
@property (nonatomic, readonly) NSInteger page;
@property (nonatomic, readonly) SovWelcomeEnd end;
@property (nonatomic, copy) void (^done)(SovWelcomeEnd end, BOOL skipped);
@property (nonatomic, copy) void (^preview)(SovWelcomeEnd end);      // nothing: as it was
- (void)next;
- (void)pick:(SovWelcomeEnd)end;
- (void)skip;
@end
