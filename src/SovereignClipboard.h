// Hide what you copied: TikTok finds the clipboard empty.
//
// +[UIPasteboard generalPasteboard] hands out an object of a private class that answers most
// questions itself, so a hook on UIPasteboard alone changes nothing (seen on 2026-12-28).
// This one goes to every class that has an answer of its own.
#import <UIKit/UIKit.h>

@interface SovereignClipboard : NSObject
+ (void)install;                                              // from %ctor
@property (class, nonatomic) NSString *watched;               // the name of the one that is hidden; for the tests
@end
