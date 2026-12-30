#import "SovereignKeep.h"
#import "SovereignAdvance.h"
#import "SovereignInspector.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"
#import "Settings/SovHomeUI.h"
#import <UserNotifications/UserNotifications.h>
#import <objc/message.h>

static NSString *const kBack = @"sov_journal_back";
static NSString *const kLater = @"sov_journal_later";
static NSString *const kRemind = @"sov_journal_remind";

static const NSUInteger kPile = 500;               // videos in the file
static const NSUInteger kWatched = 20;
static const NSUInteger kTrail = 10;
static const NSUInteger kInARow = 20;              // asked of TikTok at once
static const NSUInteger kBackTo = 8;
static const NSTimeInterval kOffer = 8;            // how long the pill stays
static const NSTimeInterval kCardStays = 20;
static const NSTimeInterval kAsked = 15;           // a refresh this soon after a pull is that pull
static const NSTimeInterval kReopened = 60 * 60;   // TikTok started again this soon, and you were not done
static const NSTimeInterval kAway = 10 * 60;       // gone this long is a new visit

NSNotificationName const SovKeepChangedNotification = @"SovKeepChanged";

@interface SovJournalKeeper (SovKeep)
+ (void)p_go:(NSString *)address web:(NSString *)web from:(UIViewController *)from;
@end
@interface SovereignAdvance (SovKeep)
- (void)p_next:(UIViewController *)page;           // to the next video, unless something wants to stay
@end

static NSString *sovItem(id model) { return sovString(model, @"itemID"); }
// A LIVE is over by the time you come back, and a card is not a video.
static BOOL sovCanKeep(id model) { return model && sovIsVideo(model) && !sovIsLive(model); }

#pragma mark - One video

@implementation SovKept

+ (instancetype)keptFrom:(NSDictionary *)f {
    NSString *(^text)(NSString *) = ^NSString *(NSString *k) { return [f[k] isKindOfClass:[NSString class]] && [f[k] length] ? f[k] : nil; };
    NSDate *(^date)(NSString *) = ^NSDate *(NSString *k) { return [f[k] isKindOfClass:[NSDate class]] ? f[k] : nil; };
    double (^number)(NSString *) = ^double(NSString *k) { return [f[k] isKindOfClass:[NSNumber class]] ? [f[k] doubleValue] : 0; };
    if (!text(@"item")) return nil;
    SovKept *v = [self new];
    v.item = text(@"item"); v.uid = text(@"uid"); v.handle = text(@"handle"); v.name = text(@"name");
    v.caption = text(@"caption"); v.sound = text(@"sound");
    v.photo = number(@"photo") != 0;
    v.length = number(@"length");
    v.signals = (SovSignal)number(@"signals");
    v.saved = date(@"saved"); v.due = date(@"due"); v.watched = date(@"watched");
    v.told = number(@"told") != 0;
    v.date = v.saved ?: v.due ?: v.watched;
    return v;
}

- (NSDictionary *)facts {
    NSMutableDictionary *f = [@{@"item": self.item, @"photo": @(self.photo), @"length": @(self.length), @"signals": @(self.signals), @"told": @(self.told)} mutableCopy];
    f[@"uid"] = self.uid; f[@"handle"] = self.handle; f[@"name"] = self.name; f[@"caption"] = self.caption; f[@"sound"] = self.sound;
    f[@"saved"] = self.saved; f[@"due"] = self.due; f[@"watched"] = self.watched;
    return f;
}
@end

#pragma mark - The file

@implementation SovKeepStore {
    NSString *_path;
    NSMutableDictionary<NSString *, SovKept *> *_all;
    dispatch_queue_t _queue;
}

- (instancetype)initWithFile:(NSString *)path {
    if (!(self = [super init])) return nil;
    _path = [path copy];
    _all = [NSMutableDictionary dictionary];
    _queue = dispatch_queue_create("tweak.sovereign.keep", DISPATCH_QUEUE_SERIAL);
    NSData *d = path ? [NSData dataWithContentsOfFile:path] : nil;    // a few kilobytes, once
    id saved = d ? [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:nil] : nil;
    if ([saved isKindOfClass:[NSArray class]]) for (id f in (NSArray *)saved) {
        SovKept *v = [f isKindOfClass:[NSDictionary class]] ? [SovKept keptFrom:f] : nil;
        if (v) _all[v.item] = v;
    }
    return self;
}

- (void)p_changed {
    // Leaves with its last reason to be here.
    for (SovKept *v in _all.allValues) if (!v.saved && !v.due && !v.watched) [_all removeObjectForKey:v.item];
    NSArray<SovKept *> *old = [self p_where:^BOOL(SovKept *v) { return v.watched && !v.saved && !v.due; } by:@"watched" up:NO];
    for (NSUInteger i = kWatched; i < old.count; i++) [_all removeObjectForKey:old[i].item];
    NSArray<SovKept *> *pile = self.later;
    for (NSUInteger i = kPile; i < pile.count; i++) if (!pile[i].due) [_all removeObjectForKey:pile[i].item];
    for (SovKept *v in _all.allValues) v.date = v.saved ?: v.due ?: v.watched;
    if (_path) {
        NSMutableArray *facts = [NSMutableArray array];
        for (SovKept *v in _all.allValues) [facts addObject:v.facts];
        NSString *path = _path;
        dispatch_async(_queue, ^{
            [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
            NSData *d = [NSPropertyListSerialization dataWithPropertyList:facts format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
            if (![d writeToFile:path options:NSDataWritingAtomic error:nil]) [SovereignInspector logOnce:@"keep: could not write the list"];
            // "Only on this phone" has to hold for iCloud backups too.
            [[NSURL fileURLWithPath:path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
        });
    }
    [NSNotificationCenter.defaultCenter postNotificationName:SovKeepChangedNotification object:self];
}
- (void)wait { dispatch_sync(_queue, ^{}); }

- (NSArray<SovKept *> *)p_where:(BOOL (^)(SovKept *))test by:(NSString *)key up:(BOOL)up {
    NSMutableArray *a = [NSMutableArray array];
    for (SovKept *v in _all.allValues) if (test(v)) [a addObject:v];
    [a sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:key ascending:up], [NSSortDescriptor sortDescriptorWithKey:@"item" ascending:up]]];
    return a;
}
- (NSArray<SovKept *> *)later { return [self p_where:^BOOL(SovKept *v) { return v.saved != nil; } by:@"saved" up:NO]; }
- (NSArray<SovKept *> *)reminders { return [self p_where:^BOOL(SovKept *v) { return v.due != nil; } by:@"due" up:YES]; }
- (NSArray<SovKept *> *)watched { return [self p_where:^BOOL(SovKept *v) { return v.watched && !v.saved && !v.due; } by:@"watched" up:NO]; }
- (NSArray<SovKept *> *)dueAt:(NSDate *)now { return [self p_where:^BOOL(SovKept *v) { return v.due && [v.due compare:now] != NSOrderedDescending; } by:@"due" up:YES]; }
- (SovKept *)entry:(NSString *)item { return item ? _all[item] : nil; }

// The one in the file, or this one put there.
- (SovKept *)p_mine:(SovKept *)v {
    SovKept *mine = _all[v.item];
    if (!mine) mine = _all[v.item] = v;
    return mine;
}
- (void)save:(SovKept *)video at:(NSDate *)now {
    if (!video.item) return;
    SovKept *v = [self p_mine:video];
    v.saved = now;
    v.watched = nil;
    [self p_changed];
}
- (void)unsave:(NSString *)item {
    SovKept *v = [self entry:item];
    if (!v.saved) return;
    v.saved = nil;
    [self p_changed];
}
- (void)remind:(SovKept *)video at:(NSDate *)due {
    if (!video.item || !due) return;
    SovKept *v = [self p_mine:video];
    v.due = due;
    v.told = NO;
    v.watched = nil;
    [self p_changed];
}
- (void)unremind:(NSString *)item {
    SovKept *v = [self entry:item];
    if (!v.due) return;
    v.due = nil;
    [self p_changed];
}
- (void)tell:(NSString *)item {
    SovKept *v = [self entry:item];
    if (!v.due || v.told) return;
    v.told = YES;
    [self p_changed];
}
- (void)watched:(NSString *)item at:(NSDate *)now {
    SovKept *v = [self entry:item];
    if (!v.saved && !(v.due && [v.due compare:now] != NSOrderedDescending)) return;
    v.saved = nil;
    if ([v.due compare:now] != NSOrderedDescending) v.due = nil;
    v.watched = now;
    [self p_changed];
}
- (void)forget:(NSString *)item {
    if (![self entry:item]) return;
    [_all removeObjectForKey:item];
    [self p_changed];
}
@end

#pragma mark - What was on screen

@interface SovKeepTrail ()
@property (nonatomic, readonly) NSArray<NSArray *> *pairs;     // @[model, NSDate], newest first, all of them
@end
@implementation SovKeepTrail {
    NSMutableArray<NSArray *> *_all;       // @[model, NSDate], newest last. Kept so that they can be named after the feed dropped them
    NSUInteger _here;                      // how many of the last ones came from the list the feed holds now
}
@synthesize alone = _alone;
- (instancetype)init {
    if ((self = [super init])) _all = [NSMutableArray array];
    return self;
}

- (BOOL)shown:(id)model list:(NSArray *)list {
    NSString *item = sovItem(model);
    if (!item) return NO;
    id before = _here ? _all.lastObject[0] : nil;
    if ([sovItem(before) isEqualToString:item]) return NO;          // TikTok says it again when you come back
    // Almost always the one before is still there, and that takes no time to see.
    BOOL lost = NO;
    if (before && list.count && [list indexOfObjectIdenticalTo:before] == NSNotFound) {
        NSMutableSet *now = [NSMutableSet set];
        for (id m in list) { NSString *i = sovItem(m); if (i) [now addObject:i]; }
        // "Not interested" takes one video out. When the feed starts over, all of them are gone.
        lost = [now containsObject:item];
        for (NSUInteger i = _all.count - _here; i < _all.count && lost; i++) if ([now containsObject:sovItem(_all[i][0])]) lost = NO;
        if (lost) { _alone = _here == 1; _here = 0; }
    }
    for (NSUInteger i = 0; i < _all.count; i++) if ([sovItem(_all[i][0]) isEqualToString:item]) {
        if (i >= _all.count - _here) _here--;
        [_all removeObjectAtIndex:i];
        break;
    }
    [_all addObject:@[model, [NSDate date]]];
    _here = MIN(_here + 1, kTrail);
    if (_all.count > kTrail) [_all removeObjectAtIndex:0];
    return lost;
}
- (void)drop:(NSString *)item {
    for (NSUInteger i = 0; i < _all.count; i++) if ([sovItem(_all[i][0]) isEqualToString:item]) {
        if (i >= _all.count - _here) _here--;
        [_all removeObjectAtIndex:i];
        return;
    }
}
- (void)clear { [_all removeAllObjects]; _here = 0; }
- (NSArray<NSArray *> *)pairs {
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *p in _all.reverseObjectEnumerator) [a addObject:p];
    return a;
}
- (NSArray *)models {
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *p in self.pairs) [a addObject:p[0]];
    if (a.count) [a removeObjectAtIndex:0];
    return a;
}
@end

#pragma mark - Times

@implementation SovKeepTimes

static NSString *sovSay(NSDate *d, NSString *pattern) {
    NSDateFormatter *f = [NSDateFormatter new];
    [f setLocalizedDateFormatFromTemplate:pattern];
    return [f stringFromDate:d];
}
static NSInteger sovDaysTo(NSDate *d, NSDate *now) {
    NSCalendar *c = NSCalendar.currentCalendar;
    return [c components:NSCalendarUnitDay fromDate:[c startOfDayForDate:now] toDate:[c startOfDayForDate:d] options:0].day;
}

+ (NSArray<NSArray *> *)choicesAt:(NSDate *)now {
    NSCalendar *c = NSCalendar.currentCalendar;
    NSDate *(^at)(NSInteger, NSInteger) = ^(NSInteger days, NSInteger hour) {
        return [c dateBySettingHour:hour minute:0 second:0 ofDate:[c dateByAddingUnit:NSCalendarUnitDay value:days toDate:now options:0] options:0];
    };
    NSDate *soonest = [now dateByAddingTimeInterval:60 * 60];
    BOOL (^fits)(NSDate *) = ^BOOL(NSDate *d) { return d && [d compare:soonest] != NSOrderedAscending; };
    NSMutableArray *a = [NSMutableArray array];
    // At one in the morning, "tomorrow morning" is the one that comes next.
    BOOL late = [c component:NSCalendarUnitHour fromDate:now] < 5;
    if (late) [a addObject:@[@"This morning", at(0, 8)]];
    for (NSNumber *hour in @[@20, @22]) if (fits(at(0, hour.integerValue))) { [a addObject:@[@"Tonight", at(0, hour.integerValue)]]; break; }
    if (!late) [a addObject:@[@"Tomorrow morning", at(1, 8)]];
    NSDateComponents *saturday = [NSDateComponents new];
    saturday.weekday = 7; saturday.hour = 10;
    NSDate *d = [c nextDateAfterDate:now matchingComponents:saturday options:NSCalendarMatchNextTime];
    if (d && sovDaysTo(d, now) == 0) d = [c nextDateAfterDate:d matchingComponents:saturday options:NSCalendarMatchNextTime];
    if (d) [a addObject:@[sovDaysTo(d, now) > 6 ? @"Next Saturday" : @"Saturday", d]];
    return a;
}

+ (NSString *)dayFor:(NSDate *)d now:(NSDate *)now {
    switch (sovDaysTo(d, now)) {
        case -1: return @"Yesterday";
        case 0: return @"Today";
        case 1: return @"Tomorrow";
        default: return sovSay(d, [NSCalendar.currentCalendar isDate:d equalToDate:now toUnitGranularity:NSCalendarUnitYear] || labs(sovDaysTo(d, now)) < 60 ? @"EEEEdMMMM" : @"EEEEdMMMMyyyy");
    }
}
+ (NSString *)shortDayFor:(NSDate *)d now:(NSDate *)now { return labs(sovDaysTo(d, now)) < 2 ? [self dayFor:d now:now] : sovSay(d, @"dMMM"); }
+ (NSString *)inText:(NSDate *)d now:(NSDate *)now {
    NSString *t = [self textFor:d now:now];
    return labs(sovDaysTo(d, now)) < 2 ? [[t substringToIndex:1].lowercaseString stringByAppendingString:[t substringFromIndex:1]] : t;
}
+ (NSString *)textFor:(NSDate *)d now:(NSDate *)now {
    NSInteger days = sovDaysTo(d, now);
    NSString *time = [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
    return [NSString stringWithFormat:@"%@, %@", labs(days) < 2 ? [self dayFor:d now:now] : sovSay(d, @"EEEdMMM"), time];
}
@end

#pragma mark - The feature

@interface SovereignKeep ()
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic, strong) SovKeepPill *pill;
@property (nonatomic, strong) SovKeepCard *card;
@property (nonatomic, strong) NSDate *asked, *left;                  // the last pull or tap on Home; when TikTok stopped being in front
@property (nonatomic) BOOL begun, offering;                          // offering: something is waiting for a session card to go
@property (nonatomic, strong) NSTimer *next;                         // the next reminder, while TikTok is open
@property (nonatomic, strong) NSMutableSet<NSString *> *offered;     // reminders that had their card in this visit
@property (nonatomic) BOOL notices;                                  // iOS showed or may show our notifications, when last asked
// The video on screen, wherever it is.
@property (nonatomic, copy) NSString *item, *savedHere;
@property (nonatomic, weak) UIViewController *page, *savedPage;
@property (nonatomic, strong) NSDate *since;                         // nil while TikTok is not in front
@property (nonatomic) double stayed, needed;
@property (nonatomic) BOOL counts;                                   // it was in a list before it came up
// What was opened last.
@property (nonatomic, copy) NSArray<NSString *> *list;
@property (nonatomic) BOOL inARow;
@property (nonatomic, weak) UIViewController *listPage;
@property (nonatomic, strong) NSDate *opened;
@end

@implementation SovereignKeep

+ (instancetype)shared {
    static SovereignKeep *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ k = [self new]; });
    return k;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _trail = [SovKeepTrail new];
    _offered = [NSMutableSet set];
    _clock = ^{ return [NSDate date]; };
    // By name: nothing here has to be linked for it, and a test has none.
    _center = ^id { @try { return [NSClassFromString(@"UNUserNotificationCenter") currentNotificationCenter]; } @catch (NSException *e) { return nil; } };
    _window = ^(UIView *v) { return v.window; };
    _open = ^(NSString *address, NSString *web, UIViewController *from) { [SovJournalKeeper p_go:address web:web from:from]; };
    return self;
}
- (SovKeepStore *)store {
    if (!_store) {
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        _store = [[SovKeepStore alloc] initWithFile:[docs stringByAppendingPathComponent:@"Sovereign/keep.plist"]];
    }
    return _store;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kBack: @YES, kLater: @YES, kRemind: @YES}];
    SovereignKeep *me = [self shared];
    void (^list)(UIViewController *) = ^(UIViewController *from) {
        BOOL later = [SovereignManager on:kLater], remind = [SovereignManager on:kRemind];
        BOOL due = remind && ([me.store dueAt:me.clock()].count || !later);
        [SovKeepList presentFrom:from tab:due ? SovKeepTabReminders : later ? SovKeepTabLater : SovKeepTabSeen];
    };
    BOOL (^any)(void) = ^BOOL { return [SovereignManager on:kBack] || [SovereignManager on:kLater] || [SovereignManager on:kRemind]; };
    [SovereignHub addMenu:@"Come back to this video" symbol:@"arrow.uturn.backward.circle" order:25 visible:any
                    items:^NSArray *(id model, UIViewController *(^from)(void)) { return [me itemsFor:model from:from list:list]; }
                  handler:^(id model, UIViewController *from) { list(from); }];
    [SovereignRegistry addSection:@"Come back to this video" rows:@[
        @{@"key": kBack, @"title": @"Go back after a refresh", @"detail": @"If TikTok refreshes your feed on its own, you can tap once to go back to the video you were watching."},
        @{@"key": kLater, @"title": @"Watch later", @"detail": @"In the Sovereign menu. Saves videos to a private list on your phone that TikTok doesn\u2019t know about."},
        @{@"key": kRemind, @"title": @"Remind me about a video", @"detail": @"In the Sovereign menu. Reminds you about a video tonight, or whenever you want."},
        @{@"title": @"Your lists", @"detail": @"See your Watch later list, your reminders and the videos you just watched.", @"action": list},
        @{@"title": @"Notifications", @"detail": @"If notifications are off, you\u2019ll see your reminders the next time you open TikTok.", @"style": @"plain",
          @"value": ^NSString * { return me.notices ? @"On" : @"Off"; },
          @"action": ^(UIViewController *from) { [me explainFrom:from]; }},
    ]];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(covered) name:SovSessionCoverNotification object:nil];
    [nc addObserver:me selector:@selector(willResign) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:me selector:@selector(didActivate) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:me selector:@selector(p_arm) name:SovKeepChangedNotification object:nil];
}

#pragma mark The menu

- (NSArray<UIMenuElement *> *)itemsFor:(id)model from:(UIViewController *(^)(void))from list:(void (^)(UIViewController *))list {
    NSMutableArray *items = [NSMutableArray array];
    UIAction *(^add)(NSString *, NSString *, NSString *, void (^)(UIViewController *)) = ^(NSString *title, NSString *under, NSString *symbol, void (^tap)(UIViewController *)) {
        UIAction *a = [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *x) {
            UIViewController *vc = from();
            if (vc) tap(vc);
        }];
        a.subtitle = under;
        [items addObject:a];
        return a;
    };
    if ([SovereignManager on:kBack] && (self.trail.models.count || [SovereignJournal isOn])) {
        NSString *who = sovString(sovValue(self.trail.models.firstObject, @"author"), @"customID");
        add(@"Go back to the last video", who ? [@"To @" stringByAppendingString:who] : @"Back to what you were watching", @"arrow.uturn.backward", ^(UIViewController *vc) { [self goBackFrom:vc]; });
    }
    SovKept *mine = [self.store entry:sovItem(model)];
    if (sovCanKeep(model) && [SovereignManager on:kLater]) {
        add(mine.saved ? @"Remove from Watch later" : @"Watch later", nil, mine.saved ? @"minus.circle" : @"clock", ^(UIViewController *vc) {
            sovJournalToast([self save:model] ? @"Saved to Watch later" : @"Removed from Watch later", vc.view, nil);
        });
    }
    if (sovCanKeep(model) && [SovereignManager on:kRemind]) {
        SovKept *v = mine ?: [SovKept keptFrom:[SovereignJournal factsAbout:model]];
        UIMenu *times = [UIMenu menuWithTitle:@"Remind me" image:[UIImage systemImageNamed:mine.due ? @"bell.fill" : @"bell"] identifier:nil options:0 children:[self timesFor:v fromLater:from]];
        times.subtitle = mine.due ? [SovKeepTimes textFor:mine.due now:self.clock()] : nil;
        if (v) [items addObject:times];
    }
    NSMutableArray *what = [NSMutableArray array];
    NSUInteger later = [SovereignManager on:kLater] ? self.store.later.count : 0, bells = [SovereignManager on:kRemind] ? self.store.reminders.count : 0;
    if (later) [what addObject:[NSString stringWithFormat:@"%lu videos to watch", (unsigned long)later]];
    if (bells) [what addObject:[NSString stringWithFormat:@"%lu %@", (unsigned long)bells, bells == 1 ? @"reminder" : @"reminders"]];
    add(@"Your lists", what.count ? [what componentsJoinedByString:@", "] : nil, @"list.bullet", list);
    return items;
}

- (NSArray<UIMenuElement *> *)timesFor:(SovKept *)video from:(UIViewController *)from {
    __weak UIViewController *weak = from;
    return [self timesFor:video fromLater:^{ return weak; }];
}
- (NSArray<UIMenuElement *> *)timesFor:(SovKept *)video fromLater:(UIViewController *(^)(void))from {
    if (!video) return @[];
    NSDate *now = self.clock();
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *c in [SovKeepTimes choicesAt:now]) {
        UIAction *x = [UIAction actionWithTitle:c[0] image:nil identifier:nil handler:^(UIAction *y) { [self remind:video at:c[1] from:from()]; }];
        x.subtitle = [SovKeepTimes textFor:c[1] now:now];
        [a addObject:x];
    }
    [a addObject:[UIAction actionWithTitle:@"Choose a time" image:[UIImage systemImageNamed:@"calendar"] identifier:nil handler:^(UIAction *y) {
        UIViewController *vc = from();
        NSDate *start = [video.due compare:self.clock()] == NSOrderedDescending ? video.due : [self.clock() dateByAddingTimeInterval:60 * 60];
        [vc presentViewController:[SovKeepPicker sheetAt:start from:self.clock() then:^(NSDate *d) { [self remind:video at:d from:vc]; }] animated:YES completion:nil];
    }]];
    if ([self.store entry:video.item].due) {
        UIAction *off = [UIAction actionWithTitle:@"Remove the reminder" image:[UIImage systemImageNamed:@"bell.slash"] identifier:nil handler:^(UIAction *y) { [self unremind:video.item]; }];
        off.attributes = UIMenuElementAttributesDestructive;
        [a addObject:off];
    }
    return a;
}

#pragma mark Watch later

- (BOOL)save:(id)model {
    NSString *item = sovItem(model);
    if ([self.store entry:item].saved) { [self.store unsave:item]; return NO; }
    // It is on screen now. Seeing the rest of it is not coming back to it.
    if ([item isEqualToString:self.item]) { self.savedHere = item; self.savedPage = self.page; self.counts = NO; }
    [self.store save:[SovKept keptFrom:[SovereignJournal factsAbout:model]] at:self.clock()];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    return [self.store entry:item].saved != nil;
}

- (void)full:(id)model page:(UIViewController *)page {
    NSString *item = sovItem(model);
    if (!item || [item isEqualToString:self.item]) return;
    [self p_leave];
    if (![SovereignManager on:kBack] && ![SovereignManager on:kLater] && ![SovereignManager on:kRemind]) return;
    if (page == self.savedPage) {
        if (![item isEqualToString:self.savedHere]) self.savedHere = nil;      // moved on: from here it counts
    }
    self.item = item;
    self.page = page;
    self.stayed = 0;
    self.since = self.clock();
    SovKept *mine = [self.store entry:item];
    self.counts = (mine.saved || mine.due) && ![item isEqualToString:self.savedHere];
    id album = sovValue(model, @"photoAlbum"), pictures = sovValue(album, @"photos");
    BOOL photo = album != nil;
    double length = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0;
    self.needed = photo ? 4 : length > 0 ? length * 0.8 : 10;
    if (!self.listPage && [self.list containsObject:item] && [self.clock() timeIntervalSinceDate:self.opened] < 30) self.listPage = page;
    if (photo && self.inARow && page == self.listPage) {
        double each = 3 * ([pictures isKindOfClass:[NSArray class]] ? [pictures count] : 4);
        [self p_afterPhotos:item seconds:MIN(MAX(each, 8), 60) touches:SovereignAdvance.shared.touches];
    } else if (self.inARow && page == self.listPage && ([SovereignManager on:@"sov_loopKiller"] || [SovereignManager on:@"sov_loopKiller"])) [self p_watchForEnd:item];
}

- (void)gone:(id)model { if ([sovItem(model) isEqualToString:self.item]) [self p_leave]; }

- (void)p_pause { if (self.since) self.stayed += MAX(0, [self.clock() timeIntervalSinceDate:self.since]); self.since = nil; }
- (void)p_leave {
    [self p_pause];
    if (self.item && self.stayed >= self.needed) [self p_seen];
    self.item = nil;
    self.counts = NO;
}
- (void)p_seen {
    if (!self.counts) return;
    self.counts = NO;
    [self.store watched:self.item at:self.clock()];
    if (![self.store entry:self.item].due) [self p_unschedule:@[self.item]];
}

#pragma mark Playing a list

+ (NSString *)addressFor:(NSArray<SovJournalEntry *> *)videos {
    NSMutableArray *ids = [NSMutableArray array];
    for (SovJournalEntry *v in videos) {
        NSString *i = [v.item stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
        if (i.length && ![ids containsObject:i]) [ids addObject:i];
    }
    if (!ids.count) return nil;
    if (ids.count == 1) return [@"aweme://aweme/detail/" stringByAppendingString:ids[0]];
    return [NSString stringWithFormat:@"aweme://aweme/detaillist?id=%@&ids=%@", ids[0], [ids componentsJoinedByString:@","]];
}

- (NSArray *)inOrder:(NSArray *)models for:(NSArray<NSString *> *)asked {
    NSArray *items = self.list;
    if (items.count < 2 || ![models isKindOfClass:[NSArray class]] || ![asked isKindOfClass:[NSArray class]] || ![asked isEqualToArray:items]) return models;
    NSMutableArray *a = [models mutableCopy];
    [a sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id x, id y) {
        NSUInteger i = [items indexOfObject:sovItem(x) ?: @""], j = [items indexOfObject:sovItem(y) ?: @""];
        return i < j ? NSOrderedAscending : i > j ? NSOrderedDescending : NSOrderedSame;
    }];
    return a;
}

- (void)play:(NSArray<SovJournalEntry *> *)videos inARow:(BOOL)inARow from:(UIViewController *)from {
    if (videos.count > kInARow) videos = [videos subarrayWithRange:NSMakeRange(0, kInARow)];
    NSString *address = [SovereignKeep addressFor:videos];
    if (!address) return;
    self.list = [videos valueForKey:@"item"];
    self.inARow = inARow;
    self.listPage = nil;
    self.opened = self.clock();
    self.open(address, videos.firstObject.link, from);
}

- (void)looped:(UIViewController *)page {
    if (!page || page != self.page) return;
    [self p_seen];
    if (self.inARow && page == self.listPage) [self p_nextOn:page];
}
- (void)p_nextOn:(UIViewController *)page {
    if (![self.item isEqualToString:self.list.lastObject]) { [[SovereignAdvance shared] p_next:page]; return; }
    self.inARow = NO;
    sovJournalToast(@"That was the last video", page.view, nil);
}
// With repeating switched off a video stops at its end, and TikTok says nothing about it.
- (void)p_watchForEnd:(NSString *)item {
    __weak SovereignKeep *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        SovereignKeep *me = weak;
        UIViewController *page = me.listPage;
        if (!page || !me.inARow || page != me.page || ![me.item isEqualToString:item]) return;
        SovereignPlayer *p = SovereignPlayer.shared;
        if (p.duration > 0 && p.time >= p.duration - 0.5 && ![p.player isPlaying]) [me looped:page];
        [me p_watchForEnd:item];
    });
}
// A photo post has no end. A touch means that somebody is looking at it.
- (void)p_afterPhotos:(NSString *)item seconds:(double)seconds touches:(NSUInteger)touches {
    __weak SovereignKeep *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SovereignKeep *me = weak;
        UIViewController *page = me.listPage;
        if (!page || !me.inARow || page != me.page || ![me.item isEqualToString:item]) return;
        NSUInteger now = SovereignAdvance.shared.touches;
        if (now != touches || !me.since) [me p_afterPhotos:item seconds:seconds touches:now];
        else [me p_nextOn:page];
    });
}

#pragma mark Going back

- (void)feedAppeared:(UIViewController *)feed {
    Class forYou = NSClassFromString(@"AWEHotListDataController");
    if (!forYou || ![sovValue(feed, @"dataController") isKindOfClass:forYou]) return;
    self.feed = feed;
    [self p_lookSoon];
}
- (void)refreshAsked { self.asked = self.clock(); }

- (void)blocked:(NSNotification *)n {
    if ([n.userInfo[@"where"] isEqual:@"on screen"]) [self.trail drop:sovItem(n.userInfo[@"model"]) ?: @""];
}

- (void)shown:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    if (![n.userInfo[@"forYou"] boolValue] || !sovCanKeep(model)) return;
    if (![SovereignManager on:kBack]) { [self.trail clear]; return; }
    UIViewController *feed = self.feed;
    id list = sovValue(sovValue(feed, @"dataController"), @"dataSource");
    BOOL lost = [self.trail shown:model list:[list isKindOfClass:[NSArray class]] ? [list copy] : nil];
    BOOL first = !self.begun;
    self.begun = YES;
    BOOL asked = self.asked && [self.clock() timeIntervalSinceDate:self.asked] < kAsked;
    // The only video you had seen is gone, and you touched something: you may have sent it away.
    BOOL sent = self.trail.alone && NSProcessInfo.processInfo.systemUptime - SovereignAdvance.shared.touchedAt < 3;
    if (lost && !asked && !sent) [self p_offer];
    else if (first) [self p_reopened:model];
}

// TikTok was closed, by you or by iOS, and starts with something new.
- (void)p_reopened:(id)model {
    if (![SovereignJournal isOn]) return;
    NSString *item = sovItem(model);
    [self p_fromJournal:^(NSArray<SovJournalEntry *> *seen) {
        SovJournalEntry *last = seen.firstObject;
        if (!last || [last.item isEqualToString:item] || [self.clock() timeIntervalSinceDate:last.date] > kReopened) return;
        [self p_offer];
    } but:nil];
}

- (void)p_fromJournal:(void (^)(NSArray<SovJournalEntry *> *))done but:(NSString *)item {
    if (![SovereignJournal isOn]) { done(@[]); return; }
    NSString *sql = @"SELECT item, uid, handle, name, caption, sound, photo, signals, seconds, times, guess, seen FROM video WHERE seen IS NOT NULL ORDER BY seen DESC LIMIT 40";
    [SovereignJournal.shared ask:sql with:@[] then:^(NSArray<NSArray *> *rows) {
        NSMutableArray *a = [NSMutableArray array];
        for (NSArray *r in rows) {
            NSString *(^text)(int) = ^NSString *(int i) { return [r[i] isKindOfClass:[NSString class]] ? r[i] : nil; };
            double (^number)(int) = ^double(int i) { return [r[i] isKindOfClass:[NSNumber class]] ? [r[i] doubleValue] : 0; };
            if (!text(0) || [text(0) isEqualToString:item]) continue;
            SovJournalEntry *e = [SovJournalEntry new];
            e.item = text(0); e.uid = text(1); e.handle = text(2); e.name = text(3); e.caption = text(4); e.sound = text(5);
            e.photo = number(6) != 0; e.signals = (SovSignal)number(7); e.seconds = number(8); e.times = number(9); e.guess = number(10);
            e.date = [NSDate dateWithTimeIntervalSince1970:number(11)];
            [a addObject:e];
        }
        done(a);
    }];
}

- (void)recent:(void (^)(NSArray<SovJournalEntry *> *))done {
    if ([SovereignJournal isOn]) { [self p_fromJournal:done but:sovItem([SovereignHub currentModel])]; return; }
    done([self p_fromTrail]);
}
- (NSArray<SovJournalEntry *> *)p_fromTrail {
    NSMutableArray *a = [NSMutableArray array];
    NSArray *pairs = self.trail.pairs;
    for (NSUInteger i = 1; i < pairs.count; i++) {
        SovKept *v = [SovKept keptFrom:[SovereignJournal factsAbout:pairs[i][0]]];
        v.date = pairs[i][1];
        if (v) [a addObject:v];
    }
    return a;
}

// What For You showed, then what History knows from before that.
- (void)p_before:(void (^)(NSArray<SovJournalEntry *> *))done {
    NSMutableArray<SovJournalEntry *> *all = [[self p_fromTrail] mutableCopy];
    if (all.count >= kBackTo) { done([all subarrayWithRange:NSMakeRange(0, kBackTo)]); return; }
    [self p_fromJournal:^(NSArray<SovJournalEntry *> *seen) {
        NSSet *have = [NSSet setWithArray:[all valueForKey:@"item"]];
        for (SovJournalEntry *e in seen) if (all.count < kBackTo && ![have containsObject:e.item]) [all addObject:e];
        done(all);
    } but:sovItem([SovereignHub currentModel])];
}

- (void)goBackFrom:(UIViewController *)from {
    [self p_dropPill];
    [self p_before:^(NSArray<SovJournalEntry *> *videos) {
        if (videos.count) [self play:videos inARow:NO from:from];
        else sovJournalToast(@"There\u2019s nothing before this one", from.view, nil);
    }];
}

- (void)covered { if (self.offering) [self p_offer]; }

- (void)p_offer {
    UIViewController *feed = self.feed;
    self.offering = [SovereignSession.shared isHolding:feed];        // "How long this time?" first
    UIView *host = feed.viewIfLoaded;
    if ([host isKindOfClass:[UIScrollView class]]) host = host.superview;
    if (self.offering || !host || !self.window(host) || ![SovereignManager on:kBack]) return;
    [self p_before:^(NSArray<SovJournalEntry *> *videos) {
        UIWindow *w = self.window(host);
        if (!videos.count || !w) return;
        [self.pill removeFromSuperview];
        NSString *who = videos.firstObject.handle;
        SovKeepPill *pill = self.pill = [[SovKeepPill alloc] initWithText:who ? [@"Go back to @" stringByAppendingString:who] : @"Go back to the video you were watching"];
        [pill addAction:[UIAction actionWithHandler:^(UIAction *a) { [self goBackFrom:feed]; }] forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:pill];
        // Under TikTok's tabs, where Listen has its own.
        CGFloat above = [host convertPoint:CGPointZero toView:nil].y;
        [NSLayoutConstraint activateConstraints:@[
            [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:host.topAnchor constant:w.safeAreaInsets.top + ([SovereignListen on] ? 98 : 52) - (above > 0 && above < 150 ? above : 0)],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-128],
        ]];
        pill.alpha = 0;
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ pill.alpha = 1; } completion:nil];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, pill.accessibilityLabel);
        __weak SovKeepPill *weak = pill;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (UIAccessibilityIsVoiceOverRunning() ? 3 : 1) * kOffer * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (weak && weak == self.pill) [self p_dropPill]; });
    }];
}
- (void)p_dropPill {
    UIView *pill = self.pill;
    self.pill = nil;
    pill.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{ pill.alpha = 0; } completion:^(BOOL done) { [pill removeFromSuperview]; }];
}

#pragma mark Reminders

static NSString *sovNotice(NSString *item) { return [@"sov.keep." stringByAppendingString:item]; }

- (void)remind:(SovKept *)video at:(NSDate *)due from:(UIViewController *)from {
    if (!video || !due) return;
    [self.store remind:video at:due];
    if ([video.item isEqualToString:self.item]) { self.savedHere = video.item; self.savedPage = self.page; self.counts = NO; }
    [self.offered removeObject:video.item];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    NSString *when = [SovKeepTimes inText:due now:self.clock()];
    __weak UIView *view = from.view;
    [self p_allowed:YES then:^(BOOL allowed) {
        void (^say)(BOOL) = ^(BOOL notice) {
            // Without a notification it still comes, but not before TikTok is open.
            NSString *text = notice ? [NSString stringWithFormat:@"Reminder set for %@", when] : [NSString stringWithFormat:@"You\u2019ll see the video when you open TikTok after %@", when];
            if (view && self.window(view)) sovJournalToast(text, view, nil);
        };
        if (allowed) [self p_schedule:[self.store entry:video.item] then:say]; else say(NO);
    }];
}
- (void)unremind:(NSString *)item {
    [self.store unremind:item];
    [self p_unschedule:@[item]];
}

// In LiveContainer a notification is LiveContainer's own, and only with this setting of its
// on (TweakLoader/Notification.m there). A tap opens LiveContainer: TikTok if it is still
// running, else its list of apps. The card waits either way.
- (void)explainFrom:(UIViewController *)from {
    [self p_allowed:YES then:^(BOOL allowed) {
        BOOL guest = getenv("LC_HOME_PATH") != NULL;
        NSString *text = allowed ? (guest ? @"Reminders show up as notifications from LiveContainer. If tapping one opens LiveContainer instead of TikTok, open TikTok from there and the reminder will be waiting." : @"Reminders show up as notifications, even when TikTok is closed.")
            : guest ? @"iOS does not show notifications from TikTok here. In LiveContainer, hold TikTok, open its settings and turn on \"Fix Local Notifications\". Until then, reminders come up when you open TikTok."
            : @"Turn on notifications for TikTok in the Settings app. Until then, you\u2019ll see your reminders when you open TikTok.";
        UIAlertController *a = [UIAlertController alertControllerWithTitle:allowed ? @"Notifications are on" : @"Notifications are off" message:text preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [from presentViewController:a animated:YES completion:nil];
        if ([from isKindOfClass:[SovHomeList class]]) [(SovHomeList *)from rebuild];
    }];
}

// May iOS show a notification from this app? Answers on the main thread, once. Inside
// LiveContainer that depends on "Fix Local Notifications" for TikTok, so a no, an error
// and silence are all ordinary answers.
- (void)p_allowed:(BOOL)ask then:(void (^)(BOOL))done {
    UNUserNotificationCenter *center = self.center();
    __block BOOL answered = NO;
    void (^answer)(BOOL) = ^(BOOL yes) { dispatch_async(dispatch_get_main_queue(), ^{ if (answered) return; answered = YES; self.notices = yes; if (done) done(yes); }); };
    if (!center) { answer(NO); return; }
    __block BOOL waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (waiting) answer(NO); });
    [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *s) {
        dispatch_async(dispatch_get_main_queue(), ^{
            waiting = NO;                                                  // from here a person may be reading a question
            if (s.authorizationStatus != UNAuthorizationStatusNotDetermined || !ask) { answer(s.authorizationStatus >= UNAuthorizationStatusAuthorized); return; }
            [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge completionHandler:^(BOOL granted, NSError *e) {
                if (e) [SovereignInspector logOnce:[NSString stringWithFormat:@"keep: iOS gives no notifications here (%@ %ld)", e.domain, (long)e.code]];
                answer(granted);
            }];
        });
    }];
}

- (void)p_schedule:(SovKept *)v then:(void (^)(BOOL))done {
    UNUserNotificationCenter *center = self.center();
    if (!v.due || !center) { if (done) done(NO); return; }
    UNMutableNotificationContent *c = [NSClassFromString(@"UNMutableNotificationContent") new];
    c.title = @"You wanted to watch this video";
    NSString *who = v.handle ? [@"@" stringByAppendingString:v.handle] : v.name, *caption = [v.caption stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    c.body = who && caption ? [NSString stringWithFormat:@"%@: %@", who, caption] : who ?: caption ?: @"A video you saved";
    c.sound = [NSClassFromString(@"UNNotificationSound") defaultSound];
    NSDateComponents *at = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:v.due];
    id when = [NSClassFromString(@"UNCalendarNotificationTrigger") triggerWithDateMatchingComponents:at repeats:NO];
    id request = [NSClassFromString(@"UNNotificationRequest") requestWithIdentifier:sovNotice(v.item) content:c trigger:when];
    [center addNotificationRequest:request withCompletionHandler:^(NSError *e) {
        if (e) [SovereignInspector logOnce:[NSString stringWithFormat:@"keep: iOS did not take a notification (%@ %ld)", e.domain, (long)e.code]];
        if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(e == nil); });
    }];
}
- (void)p_unschedule:(NSArray<NSString *> *)items {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *i in items) [ids addObject:sovNotice(i)];
    UNUserNotificationCenter *center = self.center();
    [center removePendingNotificationRequestsWithIdentifiers:ids];
    [center removeDeliveredNotificationsWithIdentifiers:ids];
}

- (void)p_dropIfOff {
    NSArray *items = [SovereignManager on:kRemind] ? nil : [self.store.reminders valueForKey:@"item"];
    if (items.count) [self p_unschedule:items];      // iOS still has them from before it was switched off
}

- (void)willResign {
    [self p_pause];
    self.left = self.clock();
    [self p_dropIfOff];
    // Asked for again each time: whatever TikTok clears from iOS's list is back before it matters.
    NSMutableArray *ahead = [NSMutableArray array];
    if ([SovereignManager on:kRemind]) for (SovKept *v in self.store.reminders) if ([v.due compare:self.left] == NSOrderedDescending) [ahead addObject:v];
    if (ahead.count) [self p_allowed:NO then:^(BOOL yes) { if (yes) for (SovKept *v in ahead) if ([self.store entry:v.item].due) [self p_schedule:v then:nil]; }];
}
- (void)didActivate {
    if (self.item) self.since = self.clock();
    if (self.left && [self.clock() timeIntervalSinceDate:self.left] > kAway) [self.offered removeAllObjects];
    self.left = nil;
    if ([SovereignManager on:kRemind]) [self p_allowed:NO then:nil];
    [self p_dropIfOff];
    [self p_arm];
    [self p_lookSoon];
}

// While TikTok is open its own clock brings the reminder up, a moment before iOS would.
- (void)p_arm {
    [self.next invalidate];
    self.next = nil;
    NSDate *now = self.clock();
    for (SovKept *v in self.store.reminders) if ([v.due compare:now] == NSOrderedDescending) {
        NSTimer *t = self.next = [NSTimer timerWithTimeInterval:MAX(0.1, [v.due timeIntervalSinceDate:now] - 1) target:self selector:@selector(p_ring) userInfo:v.item repeats:NO];
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
        return;
    }
}
- (void)p_ring {
    if (self.next.userInfo && UIApplication.sharedApplication.applicationState == UIApplicationStateActive && [SovereignManager on:kRemind]) [self p_unschedule:@[self.next.userInfo]];
    [self performSelector:@selector(p_look) withObject:nil afterDelay:1.2];
    [self performSelector:@selector(p_arm) withObject:nil afterDelay:1.5];
}

- (void)p_lookSoon {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_look) object:nil];
    [self performSelector:@selector(p_look) withObject:nil afterDelay:1.2];
}

- (UIWindow *)p_window {
    UIView *feed = self.feed.viewIfLoaded;
    UIWindow *w = feed ? self.window(feed) : nil;
    if (w) return w;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow) return x;
    }
    return nil;
}

- (NSArray<SovKept *> *)p_ripe {
    NSMutableArray *a = [NSMutableArray array];
    if ([SovereignManager on:kRemind]) for (SovKept *v in [self.store dueAt:self.clock()]) if (!v.told && ![self.offered containsObject:v.item]) [a addObject:v];
    return a;
}

- (void)p_look {
    NSArray<SovKept *> *ripe = self.card ? nil : [self p_ripe];
    UIWindow *w = ripe.count ? [self p_window] : nil;
    if (!w || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    // Not over something you are doing, and never over the lock.
    if (w.rootViewController.presentedViewController) { [self performSelector:@selector(p_look) withObject:nil afterDelay:4]; return; }
    [self.offered addObjectsFromArray:[ripe valueForKey:@"item"]];
    [self p_unschedule:[ripe valueForKey:@"item"]];
    [self p_show:ripe in:w root:w.rootViewController];
}

- (void)p_show:(NSArray<SovKept *> *)ripe in:(UIView *)w root:(UIViewController *)root {
    SovKeepCard *card = self.card = [[SovKeepCard alloc] initWithVideos:ripe];
    __weak SovereignKeep *weak = self;
    void (^put)(void) = ^{ for (SovKept *v in ripe) [weak.store tell:v.item]; };      // it had its say
    // Each of these holds on to the card while it runs: the card owns them, and they take it away.
    card.onPlay = ^{ SovKeepCard *mine = weak.card; [weak p_dropCard]; put(); [weak play:ripe inARow:ripe.count > 1 from:root]; (void)mine; };
    card.onClose = ^{ SovKeepCard *mine = weak.card; [weak p_dropCard]; put(); (void)mine; };
    card.onOther = ^{
        SovKeepCard *mine = weak.card;
        [weak p_dropCard];
        if (ripe.count == 1) [weak remind:ripe[0] at:[weak.clock() dateByAddingTimeInterval:60 * 60] from:root];
        else { put(); [SovKeepList presentFrom:root tab:SovKeepTabReminders]; }
        (void)mine;
    };
    [w addSubview:card];
    NSLayoutConstraint *wide = [card.widthAnchor constraintEqualToAnchor:w.widthAnchor constant:-24];
    wide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:w.safeAreaLayoutGuide.topAnchor constant:6],
        [card.centerXAnchor constraintEqualToAnchor:w.centerXAnchor], wide, [card.widthAnchor constraintLessThanOrEqualToConstant:460]]];
    card.alpha = 0;
    if (!UIAccessibilityIsReduceMotionEnabled()) card.transform = CGAffineTransformMakeTranslation(0, -24);
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{ card.alpha = 1; card.transform = CGAffineTransformIdentity; } completion:nil];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, card);
    if (UIAccessibilityIsVoiceOverRunning()) return;
    __weak SovKeepCard *mine = card;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kCardStays * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (mine && mine == weak.card) [weak p_dropCard]; });
}
- (void)p_dropCard {
    UIView *card = self.card;
    self.card = nil;
    card.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{ card.alpha = 0; } completion:^(BOOL done) { [card removeFromSuperview]; }];
}
@end
