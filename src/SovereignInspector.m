#import "SovereignInspector.h"
#import "SovereignManager.h"
#import <objc/runtime.h>

static NSMutableArray<NSString *> *sovLines(void) {
    static NSMutableArray *lines;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lines = [NSMutableArray array]; });
    return lines;
}

static NSString *sovLogPath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:@"sovereign-inspector.log"];
}

@implementation SovereignInspector

+ (void)log:(NSString *)line {
    if (!line.length) return;
    @synchronized (self) {
        NSMutableArray *lines = sovLines();
        [lines addObject:line];
        if (lines.count > 4000) [lines removeObjectsInRange:NSMakeRange(0, 1000)];
    }
    NSLog(@"[Sovereign] %@", line);
}

+ (void)logOnce:(NSString *)line {
    static NSMutableSet *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ seen = [NSMutableSet set]; });
    @synchronized (seen) {
        if ([seen containsObject:line]) return;
        [seen addObject:line];
    }
    [self log:line];
}

+ (NSString *)dump {
    @synchronized (self) {
        if (!sovLines().count) return @"(nothing captured yet)";
        return [sovLines() componentsJoinedByString:@"\n"];
    }
}

+ (void)clear {
    @synchronized (self) { [sovLines() removeAllObjects]; }
    [[NSFileManager defaultManager] removeItemAtPath:sovLogPath() error:nil];
}

#pragma mark - hierarchy capture

// Walk down from `view`, printing class names. Views that are invisible or
// zero-sized are skipped: they are never the thing the user is pointing at.
+ (void)p_walk:(UIView *)view depth:(NSInteger)depth into:(NSMutableString *)out count:(NSInteger *)count {
    if (!view || depth > 14 || *count > 400) return;
    if (view.hidden || view.alpha < 0.02) return;
    CGRect f = view.frame;
    if (f.size.width < 2 || f.size.height < 2) return;
    (*count)++;
    [out appendFormat:@"%*s%@  (%.0f,%.0f %.0fx%.0f)\n",
        (int)(depth * 2), "", NSStringFromClass([view class]),
        f.origin.x, f.origin.y, f.size.width, f.size.height];
    for (UIView *sub in view.subviews) {
        [self p_walk:sub depth:depth + 1 into:out count:count];
    }
}

// The responder chain names the element / controller that owns a view, which is
// what a hook actually needs to target.
+ (void)p_responders:(UIResponder *)responder into:(NSMutableString *)out {
    [out appendString:@"\nRESPONDER CHAIN (deepest view under your finger, upward):\n"];
    NSInteger i = 0;
    while (responder && i < 25) {
        [out appendFormat:@"  %2ld  %@\n", (long)i, NSStringFromClass([responder class])];
        responder = [responder nextResponder];
        i++;
    }
}

+ (void)p_captureAtPoint:(CGPoint)point inWindow:(UIWindow *)window {
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"\n===== Sovereign capture %@ =====\n", [NSDate date]];

    UIView *hit = [window hitTest:point withEvent:nil];
    if (hit) {
        [out appendFormat:@"TOUCHED: %@\n", NSStringFromClass([hit class])];
        [out appendString:@"\nSUPERVIEW CHAIN:\n"];
        UIView *v = hit;
        NSInteger i = 0;
        while (v && i < 25) {
            [out appendFormat:@"  %2ld  %@\n", (long)i, NSStringFromClass([v class])];
            v = v.superview;
            i++;
        }
        [self p_responders:hit into:out];
    }

    [out appendString:@"\nVISIBLE VIEW TREE:\n"];
    NSInteger count = 0;
    [self p_walk:window depth:0 into:out count:&count];
    [out appendFormat:@"(%ld views)\n", (long)count];

    [self log:out];
    [[UIPasteboard generalPasteboard] setString:[self dump]];

    NSString *msg = [NSString stringWithFormat:
        @"Captured %ld views and copied the whole log to the clipboard.\n\nPaste it wherever you need it.", (long)count];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Sovereign inspector"
                                                                  message:msg
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear log" style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *a) { [SovereignInspector clear]; }]];
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:alert animated:YES completion:nil];
}

#pragma mark - gesture

+ (void)p_handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    if (![SovereignManager on:@"sov_inspector"]) return;
    UIWindow *window = (UIWindow *)gesture.view;
    if (![window isKindOfClass:[UIWindow class]]) return;
    [self p_captureAtPoint:[gesture locationInView:window] inWindow:window];
}

+ (void)installGestureOnWindow:(UIWindow *)window {
    if (!window) return;
    static char kInstalled;
    if (objc_getAssociatedObject(window, &kInstalled)) return;
    objc_setAssociatedObject(window, &kInstalled, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(p_handleLongPress:)];
    // Two fingers so this never collides with TikTok's own long-press menus.
    gesture.numberOfTouchesRequired = 2;
    gesture.minimumPressDuration = 0.6;
    gesture.cancelsTouchesInView = NO;
    gesture.delaysTouchesBegan = NO;
    gesture.delaysTouchesEnded = NO;
    [window addGestureRecognizer:gesture];
}

@end
