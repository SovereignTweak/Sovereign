#import "SovereignClipboard.h"
#import "SovereignManager.h"
#import <objc/runtime.h>

static NSString *sovWatched;

static BOOL sovHidden(UIPasteboard *board) {
    return [SovereignManager on:@"sov_pasteboardBlock"] && [board.name isEqualToString:sovWatched ?: UIPasteboardNameGeneral];
}

@implementation SovereignClipboard
+ (NSString *)watched { return sovWatched; }
+ (void)setWatched:(NSString *)name { sovWatched = [name copy]; }

// The answer of this class to that question, with "nothing" in front of it.
static void sovPut(Class c, SEL ask, id (^answer)(IMP theirs)) {
    unsigned n = 0;
    Method *own = class_copyMethodList(c, &n);
    for (unsigned i = 0; i < n; i++) if (method_getName(own[i]) == ask) {
        method_setImplementation(own[i], imp_implementationWithBlock(answer(method_getImplementation(own[i]))));
        break;
    }
    free(own);
}

+ (void)install {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *lists = @[@"strings", @"URLs", @"images", @"colors", @"items", @"itemProviders", @"pasteboardTypes"];
        for (NSString *name in @[@"_UIConcretePasteboard", @"_UIConcretePasteboardCF", @"UIPasteboard"]) {        // iOS, the Mac, what both share
            Class c = NSClassFromString(name);
            if (!c) continue;
            for (NSString *q in [lists arrayByAddingObjectsFromArray:@[@"string", @"URL", @"image", @"color"]]) {
                id none = [lists containsObject:q] ? @[] : nil;
                SEL s = NSSelectorFromString(q);
                sovPut(c, s, ^id(IMP theirs) { return ^id(UIPasteboard *b) { return sovHidden(b) ? none : ((id (*)(id, SEL))theirs)(b, s); }; });
            }
            for (NSString *q in @[@"dataForPasteboardType:", @"valueForPasteboardType:"]) {
                SEL s = NSSelectorFromString(q);
                sovPut(c, s, ^id(IMP theirs) { return ^id(UIPasteboard *b, id type) { return sovHidden(b) ? nil : ((id (*)(id, SEL, id))theirs)(b, s, type); }; });
            }
            for (NSString *q in @[@"dataForPasteboardType:inItemSet:", @"valuesForPasteboardType:inItemSet:"]) {
                SEL s = NSSelectorFromString(q);
                sovPut(c, s, ^id(IMP theirs) { return ^id(UIPasteboard *b, id type, id set) { return sovHidden(b) ? nil : ((id (*)(id, SEL, id, id))theirs)(b, s, type, set); }; });
            }
            for (NSString *q in @[@"hasStrings", @"hasURLs", @"hasImages", @"hasColors"]) {
                SEL s = NSSelectorFromString(q);
                sovPut(c, s, ^id(IMP theirs) { return ^BOOL(UIPasteboard *b) { return !sovHidden(b) && ((BOOL (*)(id, SEL))theirs)(b, s); }; });
            }
            SEL has = @selector(containsPasteboardTypes:), many = @selector(numberOfItems);
            sovPut(c, has, ^id(IMP theirs) { return ^BOOL(UIPasteboard *b, id types) { return !sovHidden(b) && ((BOOL (*)(id, SEL, id))theirs)(b, has, types); }; });
            sovPut(c, many, ^id(IMP theirs) { return ^NSInteger(UIPasteboard *b) { return sovHidden(b) ? 0 : ((NSInteger (*)(id, SEL))theirs)(b, many); }; });
        }
    });
}
@end
