#import "SovereignTraces.h"
#import <dlfcn.h>
#import <objc/runtime.h>

static NSSet<NSString *> *sovNames(void) {
    static NSSet *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableSet *s = [NSMutableSet set];
        Dl_info me;
        unsigned n = 0;
        const char **names = dladdr((void *)&sovNames, &me) ? objc_copyClassNamesForImage(me.dli_fname, &n) : NULL;
        for (unsigned i = 0; i < n; i++) [s addObject:@(names[i])];
        free(names);
        all = [s copy];
    });
    return all;
}

BOOL SovIsOurs(id object) {
    // iOS and TikTok put subclasses of their own in front of a class while the app runs.
    for (Class c = object ? object_getClass(object) : Nil; c; c = class_getSuperclass(c)) if ([sovNames() containsObject:@(class_getName(c))]) return YES;
    return NO;
}

static BOOL sovText(NSString *t) {
    // Nearly every text ends here.
    if (t.length < 6 || !([t containsString:@"Sov"])) return NO;
    static NSCharacterSet *between;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *word = [NSMutableCharacterSet characterSetWithCharactersInString:@"_"];
        [word formUnionWithCharacterSet:NSCharacterSet.alphanumericCharacterSet];
        between = word.invertedSet;
    });
    if ([t containsString:@"Sovereign.dylib"] || [t containsString:@"SovereignMain.dylib"] || [t containsString:@"SovereignLive.dylib"] || [t containsString:@"/Sovereign/"]) return YES;
    for (NSString *word in [t componentsSeparatedByCharactersInSet:between]) if (word.length > 5 && [sovNames() containsObject:word]) return YES;
    return NO;
}
static BOOL sovAny(id v, int depth) {
    if ([v isKindOfClass:[NSString class]]) return sovText(v);
    if (depth <= 0) return NO;
    if ([v isKindOfClass:[NSDictionary class]]) v = [(NSDictionary *)v allValues];
    else if ([v isKindOfClass:[NSArray class]]) v = [(NSArray *)v copy];
    else return NO;
    for (id x in (NSArray *)v) if (sovAny(x, depth - 1)) return YES;
    return NO;
}
BOOL SovNamesUs(id value) {
    @try { return sovAny(value, 5); }        // TikTok may change a list while it is read
    @catch (NSException *e) { return NO; }
}

BOOL SovIsSigning(NSString *name, NSString *type) {
    return [type isEqual:@"mobileprovision"] || [name hasSuffix:@".mobileprovision"];
}
