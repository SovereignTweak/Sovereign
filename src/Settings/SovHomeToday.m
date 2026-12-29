#import "SovHomeToday.h"
#import "../SovereignCore.h"
#import "../SovereignJournal.h"
#import "../SovereignManager.h"

static const NSUInteger kKept = 200;

@implementation SovHomeToday {
    NSString *_path;
    NSString *_day;
    NSMutableDictionary<NSString *, NSNumber *> *_counts;
    NSMutableArray<NSDictionary *> *_items;   // oldest first
    NSMutableSet<NSString *> *_seen;
    dispatch_queue_t _disk;
    BOOL _waiting;
}

+ (void)load {
    // Counting starts with the app, not with the first look at the settings.
    [[NSNotificationCenter defaultCenter] addObserverForName:SovVideoBlockedNotification object:nil queue:nil
                                                  usingBlock:^(NSNotification *n) { [[self shared] note:n.userInfo]; }];
}

+ (instancetype)shared {
    static SovHomeToday *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject
                         stringByAppendingPathComponent:@"Sovereign"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        s = [[self alloc] initWithFile:[dir stringByAppendingPathComponent:@"today.plist"]];
    });
    return s;
}

- (instancetype)initWithFile:(NSString *)path {
    self = [super init];
    _path = path;
    _disk = dispatch_queue_create("tweak.sovereign.today", DISPATCH_QUEUE_SERIAL);
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:path];
    _day = saved[@"day"];
    _counts = [saved[@"counts"] mutableCopy] ?: [NSMutableDictionary dictionary];
    _items = [saved[@"items"] mutableCopy] ?: [NSMutableArray array];
    _seen = [NSMutableSet setWithArray:saved[@"seen"] ?: @[]];
    [self p_roll];
    return self;
}

- (void)p_roll {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd"; });
    NSString *today = [f stringFromDate:[NSDate date]];
    if ([_day isEqualToString:today]) return;
    _day = today;
    [_counts removeAllObjects];
    [_items removeAllObjects];
    [_seen removeAllObjects];
}

- (void)note:(NSDictionary *)blocked {
    [self p_roll];
    id model = blocked[@"model"];
    SovereignVerdict *verdict = blocked[@"verdict"];
    // One video can be reported twice: from the page it came in, and on screen.
    NSString *itemID = sovString(model, @"itemID");
    if (itemID) {
        if (!sovIsVideo(model)) return;      // a card
        if ([_seen containsObject:itemID]) return;
        [_seen addObject:itemID];
    }
    NSString *kind = @(sovKindOf(verdict.signals, blocked[@"rule"], blocked[@"source"])).stringValue;   // a plist wants text for a key
    _counts[kind] = @([_counts[kind] integerValue] + 1);
    NSString *handle = sovString(sovValue(model, @"author"), @"customID");
    NSString *text = sovString(model, @"descriptionString") ?: @"";
    if (text.length > 160) text = [text substringWithRange:[text rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 160)]];
    [_items addObject:@{@"who": handle ? [@"@" stringByAppendingString:handle] : @"Someone", @"text": text, @"kind": kind, @"when": [NSDate date],
                        @"why": blocked[@"rule"] ?: verdict.reasons.firstObject ?: @""}];
    if (_items.count > kKept) [_items removeObjectAtIndex:0];
    [self p_saveSoon];
}

- (NSDictionary *)p_all {
    return @{@"day": _day, @"counts": [_counts copy], @"items": [_items copy], @"seen": _seen.allObjects};
}
- (void)p_saveSoon {
    if (_waiting) return;
    _waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_waiting = NO;
        [self p_save];
    });
}
- (void)p_save {
    NSDictionary *all = [self p_all];
    NSString *path = _path;
    dispatch_async(_disk, ^{
        [[NSPropertyListSerialization dataWithPropertyList:all format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil] writeToFile:path atomically:YES];
    });
}
- (void)flush {
    [self p_save];
    dispatch_sync(_disk, ^{});
}

- (NSInteger)total {
    // The sum of what is shown below it, so the two always agree.
    return [[[self kinds] valueForKeyPath:@"@sum.count"] integerValue];
}
- (NSArray<NSDictionary *> *)kinds {
    [self p_roll];
    NSMutableArray *out = [NSMutableArray array];
    for (SovKind k = 0; k < SovKindCount; k++) {
        NSInteger n = [_counts[@(k).stringValue] integerValue];
        if (!n) continue;
        NSString *title = sovKindOne(k);
        if (n > 1 && ![title hasPrefix:@"by "]) title = [title hasSuffix:@"pitch"] ? [title stringByAppendingString:@"es"] : [title stringByAppendingString:@"s"];
        [out addObject:@{@"kind": @(k), @"count": @(n), @"title": title}];
    }
    [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"count"] compare:a[@"count"]]; }];
    return out;
}
- (NSArray<NSDictionary *> *)items { [self p_roll]; return _items.reverseObjectEnumerator.allObjects; }
- (NSInteger)videosWatched { return [SovereignManager videosToday]; }
@end
