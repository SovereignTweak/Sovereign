// Pure black: TikTok's dark grays become black, for screens that switch black pixels off.
//
// TikTok asks for its colors by name, and every screen asks in the same place: "the first
// color of a page", "the second color of a sheet". Only those names are changed, and only
// where the answer is a dark gray, so light mode stays as it is without asking which one is
// on. The first color becomes black. The second and third, which cards and fields lie in,
// stay a shade above it. Text, lines and everything with a color in it are not touched.
#import <UIKit/UIKit.h>

@interface SovereignBlack : NSObject
+ (void)install;                                                  // default and settings row; from %ctor
+ (BOOL)on;
+ (UIColor *)color:(UIColor *)theirs named:(NSString *)name;      // theirs, or one that is black where theirs is dark gray
@end

// 1 the ground, 2 what lies on it, 3 what lies on that. 0: not a surface, leave it alone.
NSInteger SovBlackLayer(NSString *name);
UIColor *SovBlackened(UIColor *plain, NSInteger layer);           // of a color that is already for one appearance
