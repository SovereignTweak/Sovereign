// There is no app in a test, so no window either: a view that says it is in one. Whatever
// UIKit asks that window which a plain view does not know is answered with nothing. Buttons
// need an app to send their taps, so tests call what a tap would.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
@interface GlassPane : UIView @property (nonatomic, weak) UIViewController *rootViewController; @end
@implementation GlassPane
- (NSMethodSignature *)methodSignatureForSelector:(SEL)s { return [super methodSignatureForSelector:s] ?: [NSMethodSignature signatureWithObjCTypes:"@@:"]; }
- (void)forwardInvocation:(NSInvocation *)i { void *none = NULL; if (i.methodSignature.methodReturnLength == sizeof none) [i setReturnValue:&none]; }
@end
@interface Glass : UIView @end
@implementation Glass
// A blur asks for the app as it enters or leaves a window.
+ (void)load { method_setImplementation(class_getInstanceMethod([UIVisualEffectView class], @selector(willMoveToWindow:)), imp_implementationWithBlock(^(id me, id w) {})); }
- (UIWindow *)window { static GlassPane *w; if (!w) w = [[GlassPane alloc] initWithFrame:CGRectMake(0, 0, 390, 844)]; return (id)w; }
@end
