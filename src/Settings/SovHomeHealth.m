#import "../SovereignNews.h"
#import "SovHomeHealth.h"
#import "SovHomeCatalog.h"
#import "../SovereignInspector.h"
#import <objc/runtime.h>

NSString *const SovBuiltFor = @"48.3.0";

@implementation SovHealthItem
- (SovHealthState)state { return self.found == self.total ? SovHealthGood : self.found ? SovHealthPart : SovHealthGone; }
@end

// Values Sovereign reads from TikTok's videos, by what goes blind without them.
static NSArray *reads(void) {
    return @[
        @[@"Telling ads apart", @[@"AWEAwemeModel isAds", @"AWEAwemeModel isSoftAds", @"AWEAwemeModel originAdInfo", @"AWEAwemeModel commerceModel",
                                  @"AWEAwemeCommerceModel isPseudoAd", @"AWEAwemeCommerceModel bcLabelTestText", @"AWEAwemeCommerceModel brandedContentType"]],
        @[@"Telling Shop videos apart", @[@"AWEAwemeModel i18nAnchors", @"AWEAwemeModel i18nAnchorsExtras", @"AWEI18nAnchorModel type", @"AWEI18nAnchorModel schema",
                                          @"AWEI18nAnchorModel url", @"AWEI18nAnchorModel deepLink", @"AWEI18nAnchorsExtrasModel isEcVideo", @"AWEI18nAnchorsExtrasModel productCount"]],
        @[@"Reading captions and creators", @[@"AWEAwemeModel itemID", @"AWEAwemeModel descriptionString", @"AWEAwemeModel author", @"AWEAwemeModel textExtras",
                                              @"AWEAwemeModel music", @"AWEAwemeModel video", @"AWEUserModel customID", @"AWEUserModel nickname", @"AWEAwemeTextExtraModel hashtagName"]],
    ];
}

// What a hook without a switch is for.
static NSString *purpose(NSString *file, NSString *cls, NSString *sel) {
    if ([@[@"TTKSettingsBaseCellPlugin", @"AWESettingsNormalSectionViewModel"] containsObject:cls]) return @"The Sovereign row in TikTok's settings";
    if ([file isEqual:@"SovereignAdShield.x"]) return @"Filtering For You";
    if ([file isEqual:@"SovereignDiag.x"]) return @"Screen inspector and recorder";
    if ([cls isEqual:@"AppDelegate"]) return @"Starting with TikTok";
    NSDictionary *plain = @{@"SovereignTraces.x": @"Keeping Sovereign out of TikTok\u2019s logs", @"SovereignScreen.x": @"Knowing what\u2019s on screen", @"SovereignRegion.x": @"Change region",
        @"SovereignProfiles.x": @"Profiles and names", @"SovereignAsk.x": @"Asking first", @"SovereignPlaying.x": @"Playing", @"SovereignLock.x": @"App lock",
        @"SovereignPictures.x": @"Saving stickers and photos from messages"};
    if (plain[file]) return plain[file];
    NSString *name = [[file stringByReplacingOccurrencesOfString:@"Sovereign" withString:@""] stringByDeletingPathExtension];
    return name.length ? name : file;
}

@implementation SovHomeHealth

+ (NSArray<NSString *> *)hooks {
    static const char *const list[] = {
#include "SovHomeHooks.h"
    };
    NSMutableArray *out = [NSMutableArray array];
    for (size_t i = 0; i < sizeof list / sizeof *list; i++) [out addObject:@(list[i])];
    return out;
}

+ (instancetype)check { return [self checkHooks:[self hooks] log:[SovereignInspector dump]]; }

+ (instancetype)checkHooks:(NSArray<NSString *> *)hooks log:(NSString *)log {
    NSMutableDictionary<NSString *, SovHealthItem *> *byTitle = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];
    void (^add)(NSString *, BOOL, NSString *, BOOL) = ^(NSString *title, BOOL found, NSString *name, BOOL used) {
        SovHealthItem *it = byTitle[title];
        if (!it) {
            it = byTitle[title] = [SovHealthItem new];
            it.title = title;
            it.missing = @[];
            [order addObject:it];
        }
        it.total++;
        it.found += found;
        it.used |= used;
        if (!found) it.missing = [it.missing arrayByAddingObject:name];
    };
    for (NSString *line in hooks) {
        NSArray<NSString *> *f = [line componentsSeparatedByString:@"|"];
        if (f.count != 4 || f[2].length < 2) continue;
        Class cls = NSClassFromString(f[1]);
        SEL sel = NSSelectorFromString([f[2] substringFromIndex:1]);
        BOOL found = cls && ([f[2] hasPrefix:@"+"] ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel));
        NSString *name = [NSString stringWithFormat:@"%@ %@", f[1], f[2]];
        // Two switches can end up with one row (an old key and its replacement).
        NSMutableSet *titles = [NSMutableSet set];
        for (NSString *key in [f[3] componentsSeparatedByString:@","]) {
            NSString *title = key.length ? [SovHomeCatalog titleForKey:key] : nil;
            if (!title || [titles containsObject:title]) continue;
            [titles addObject:title];
            add(title, found, name, [SovHomeCatalog isOn:key]);
        }
        if (!titles.count) add(purpose(f[0], f[1], f[2]), found, name, YES);
    }
    for (NSArray *r in reads()) for (NSString *pair in r[1]) {
        NSArray *p = [pair componentsSeparatedByString:@" "];
        Class cls = NSClassFromString(p[0]);
        BOOL found = cls && (class_getInstanceMethod(cls, NSSelectorFromString(p[1])) || class_getProperty(cls, [p[1] UTF8String]));
        add(r[0], found, [NSString stringWithFormat:@"%@.%@", p[0], p[1]], YES);
    }
    [order sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SovHealthItem *a, SovHealthItem *b) {
        if (a.state != b.state) return a.state > b.state ? NSOrderedAscending : NSOrderedDescending;
        if (a.state != SovHealthGood && a.used != b.used) return a.used ? NSOrderedAscending : NSOrderedDescending;
        return [a.title localizedCaseInsensitiveCompare:b.title];
    }];

    SovHomeHealth *h = [self new];
    h.items = order;
    h.version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    NSMutableOrderedSet *unread = [NSMutableOrderedSet orderedSet];
    NSString *mark = @"no property: ";
    for (NSString *line in [log componentsSeparatedByString:@"\n"]) {
        if (![line hasPrefix:mark]) continue;
        NSString *name = [line substringFromIndex:mark.length];
        NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch];
        if (dot.length) [unread addObject:[NSString stringWithFormat:@"%@ on %@", [name substringFromIndex:dot.location + 1], [name substringToIndex:dot.location]]];
    }
    h.unread = unread.array;
    return h;
}

- (NSArray<SovHealthItem *> *)broken {
    return [self.items filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovHealthItem *i, id _) { return i.state != SovHealthGood; }]];
}

- (NSString *)verdict {
    NSInteger gone = 0, part = 0;
    for (SovHealthItem *i in self.items) { gone += i.state == SovHealthGone; part += i.state == SovHealthPart; }
    if (!gone && !part) return @"Everything Sovereign needs is here.";
    NSString *(^count)(NSInteger) = ^(NSInteger n) { return n == 1 ? @"1 feature" : [NSString stringWithFormat:@"%ld features", (long)n]; };
    if (!part) return [NSString stringWithFormat:@"%@ can't work in this TikTok.", count(gone)];
    if (!gone) return [NSString stringWithFormat:@"%@ may only partly work.", count(part)];
    return [NSString stringWithFormat:@"%@ can\u2019t work in this TikTok, and %@ may only partly work.", count(gone), count(part)];
}

- (NSString *)report {
    NSMutableString *s = [NSMutableString stringWithFormat:@"Sovereign %@, made for TikTok %@, running in %@\n%@\n", SovVersion, SovBuiltFor, self.version.length ? self.version : @"?", [self verdict]];
    for (SovHealthItem *i in self.broken) {
        [s appendFormat:@"\n%@: %ld of %ld\n", i.title, (long)i.found, (long)i.total];
        for (NSString *m in i.missing) [s appendFormat:@"  missing %@\n", m];
    }
    if (self.unread.count) [s appendFormat:@"\nRead but not there:\n  %@\n", [self.unread componentsJoinedByString:@"\n  "]];
    return s;
}
@end
