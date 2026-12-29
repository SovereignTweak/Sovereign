// Sovereign guard: if TikTok dies while opening twice in a row, the next start
// happens with every Sovereign hook standing aside, and says so on screen.
//
// Hooks are installed before anything can be checked, so "off" is enforced where
// they all look: -[NSUserDefaults boolForKey:] answers NO for Sovereign's keys.
#import <UIKit/UIKit.h>

extern NSNotificationName const SovGuardChangedNotification;   // main thread

@interface SovereignGuard : NSObject
+ (void)startBegan;                         // from SovereignGuard.x
+ (BOOL)isOff;
+ (BOOL)turnedItselfOff;                    // two failed starts, as opposed to the user's own choice
+ (void)turnOff;                            // the user's choice; nothing is lost
+ (void)turnOn;

+ (NSDictionary *)lastGoodSettings;         // nil before the first good start. What differs is the first suspect

// The bookkeeping, without the app around it.
//   open: a start that has not proven itself yet    failed: how many in a row died
//   off: @"itself" or @"you"                        good: settings at the last good start
+ (NSDictionary *)stateAtLaunch:(NSDictionary *)last;
+ (NSDictionary *)state:(NSDictionary *)state survivedWith:(NSDictionary *)settings;
+ (NSDictionary *)stateLeftEarly:(NSDictionary *)state;
+ (BOOL)coversKey:(NSString *)key;
+ (void)useFolder:(NSString *)folder;       // as if TikTok started with this folder; for tests and previews
@end

// What appears over TikTok after the guard stepped in.
@interface SovGuardNotice : UIView
+ (void)showIn:(UIWindow *)window;
@end
