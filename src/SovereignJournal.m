#import "SovereignJournal.h"
#import "SovereignCopies.h"
#import "SovereignCore.h"
#import "SovereignFar.h"
#import "SovereignInspector.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignPortrait.h"
#import "SovereignRules.h"
#import "SovereignSession.h"
#import "SovereignSpoken.h"
#import "Settings/SovHomeUI.h"
#import "Settings/SovHomeAskScreen.h"
#import <objc/message.h>
#import <sqlite3.h>
#import <stdatomic.h>

static NSString *const kOn = @"sov_journal";
static NSString *const kDays = @"sov_journalDays";
static const NSInteger kPage = 60;

#pragma mark - Kinds

NSString *sovKindName(SovKind kind) {
    switch (kind) {
        case SovKindAd:        return @"Ads";
        case SovKindDisguised: return @"Disguised ads";
        case SovKindShop:      return @"Shop videos";
        case SovKindPitch:     return @"Sales pitches";
        case SovKindFilter:    return @"Your feed settings";
        case SovKindCopy:      return @"Re-uploads";
        default:               return @"Your rules";
    }
}

NSString *sovKindOne(SovKind kind) {
    switch (kind) {
        case SovKindAd:        return @"ad";
        case SovKindDisguised: return @"disguised ad";
        case SovKindShop:      return @"Shop video";
        case SovKindPitch:     return @"sales pitch";
        case SovKindFilter:    return @"by your feed settings";
        case SovKindCopy:      return @"re-upload";
        default:               return @"by your rules";
    }
}

NSString *sovKindSymbol(SovKind kind) {
    switch (kind) {
        case SovKindAd:        return @"megaphone.fill";
        case SovKindDisguised: return @"theatermasks.fill";
        case SovKindShop:      return @"bag.fill";
        case SovKindPitch:     return @"text.bubble.fill";
        case SovKindFilter:    return @"line.3.horizontal.decrease.circle.fill";
        case SovKindCopy:      return @"square.fill.on.square.fill";
        default:               return @"hand.thumbsdown.fill";
    }
}

UIColor *sovKindColor(SovKind kind) {
    switch (kind) {
        case SovKindAd:        return UIColor.systemRedColor;
        case SovKindDisguised: return UIColor.systemPurpleColor;
        case SovKindShop:      return UIColor.systemOrangeColor;
        case SovKindPitch:     return UIColor.systemYellowColor;
        case SovKindFilter:    return UIColor.systemTealColor;
        case SovKindCopy:      return UIColor.systemBrownColor;
        default:               return UIColor.systemBlueColor;
    }
}

// Same order as the verdict's headline.
SovKind sovKindOf(SovSignal s, NSString *rule, NSString *source) {
    if (rule.length && [source isEqual:@"feed.copy"]) return SovKindCopy;
    if (rule.length) return [source hasPrefix:@"feed."] ? SovKindFilter : SovKindRule;
    if (s & (SovSignalAd | SovSignalSoftAd)) return SovKindAd;
    if (s & SovSignalPseudoAd) return SovKindDisguised;
    if (s & SovSignalShop) return SovKindShop;
    if (s & SovSignalDisclosed) return SovKindDisguised;
    if (s & SovSignalLiveShop) return SovKindShop;
    if (s & SovSignalPromoText) return SovKindPitch;
    return SovKindRule;
}

#pragma mark - Days

// A day is the number yyyymmdd in local time, so ranges are plain comparisons.
static NSInteger sovDay(NSDate *date, NSInteger *hour) {
    time_t t = (time_t)date.timeIntervalSince1970;
    struct tm tm;
    localtime_r(&t, &tm);
    if (hour) *hour = tm.tm_hour;
    return (tm.tm_year + 1900) * 10000 + (tm.tm_mon + 1) * 100 + tm.tm_mday;
}

static NSCalendar *sovCalendar(void) {
    static NSCalendar *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        c.locale = NSLocale.currentLocale;
        c.firstWeekday = NSCalendar.currentCalendar.firstWeekday;
    });
    return c;
}

static NSDate *sovDate(NSInteger day) {
    NSDateComponents *p = [NSDateComponents new];
    p.year = day / 10000; p.month = day / 100 % 100; p.day = day % 100;
    return [sovCalendar() dateFromComponents:p];
}

static NSInteger sovDayPlus(NSInteger day, NSInteger n) {
    return sovDay([sovCalendar() dateByAddingUnit:NSCalendarUnitDay value:n toDate:sovDate(day) options:0], NULL);
}

static NSInteger sovWeekStart(NSInteger day) {
    NSDate *start = nil;
    [sovCalendar() rangeOfUnit:NSCalendarUnitWeekOfYear startDate:&start interval:NULL forDate:sovDate(day)];
    return sovDay(start, NULL);
}

static NSString *sovFormat(NSDate *date, NSString *pattern) {
    static NSMutableDictionary<NSString *, NSDateFormatter *> *made;   // main thread only
    made = made ?: [NSMutableDictionary dictionary];
    NSDateFormatter *f = made[pattern];
    if (!f) {
        f = made[pattern] = [NSDateFormatter new];
        f.calendar = sovCalendar();
        [f setLocalizedDateFormatFromTemplate:pattern];
    }
    return [f stringFromDate:date];
}

#pragma mark - Models

@implementation SovJournalEntry
- (NSString *)link {
    // TikTok resolves a video by its number; the name in the address is decoration.
    return [NSString stringWithFormat:@"https://www.tiktok.com/@%@/%@/%@", self.handle ?: @"", self.photo ? @"photo" : @"video", self.item];
}
@end
@implementation SovJournalTop
@end
@implementation SovJournalStats
@end

#pragma mark - SQLite

// One connection with its prepared statements. Used from one queue only.
@interface SovDB : NSObject {
@public
    sqlite3 *db;
    NSMutableDictionary<NSString *, NSValue *> *ready;
}
@end

@implementation SovDB
- (int)open:(NSString *)path {
    ready = [NSMutableDictionary dictionary];
    int rc = sqlite3_open_v2(path.fileSystemRepresentation, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, NULL);
    if (rc == SQLITE_OK) sqlite3_busy_timeout(db, 3000);
    return rc;
}
- (int)exec:(const char *)sql {
    return db ? sqlite3_exec(db, sql, NULL, NULL, NULL) : SQLITE_MISUSE;
}
- (int)run:(NSString *)sql with:(NSArray *)args each:(void (^)(sqlite3_stmt *s))row {
    if (!db) return SQLITE_MISUSE;
    sqlite3_stmt *s = [ready[sql] pointerValue];
    if (!s) {
        int rc = sqlite3_prepare_v2(db, sql.UTF8String, -1, &s, NULL);
        if (rc != SQLITE_OK) {
            [SovereignInspector logOnce:[NSString stringWithFormat:@"journal: %s in %@", sqlite3_errmsg(db), sql]];
            return rc;
        }
        ready[sql] = [NSValue valueWithPointer:s];
    }
    int i = 0;
    for (id a in args) {
        i++;
        if ([a isKindOfClass:[NSString class]]) sqlite3_bind_text(s, i, [a UTF8String], -1, SQLITE_TRANSIENT);
        else if (![a isKindOfClass:[NSNumber class]]) sqlite3_bind_null(s, i);
        else if (CFNumberIsFloatType((__bridge CFNumberRef)a)) sqlite3_bind_double(s, i, [a doubleValue]);
        else sqlite3_bind_int64(s, i, [a longLongValue]);
    }
    int rc;
    while ((rc = sqlite3_step(s)) == SQLITE_ROW) if (row) row(s);
    sqlite3_reset(s);
    sqlite3_clear_bindings(s);
    return rc == SQLITE_DONE ? SQLITE_OK : rc;
}
- (void)close {
    for (NSValue *v in ready.allValues) sqlite3_finalize(v.pointerValue);
    ready = nil;
    if (db) sqlite3_close_v2(db);
    db = NULL;
}
@end

static NSString *sovCol(sqlite3_stmt *s, int i) {
    const unsigned char *t = sqlite3_column_text(s, i);
    return t ? [NSString stringWithUTF8String:(const char *)t] : nil;
}

static BOOL sovBroken(int rc) {
    rc &= 0xff;
    return rc == SQLITE_CORRUPT || rc == SQLITE_NOTADB;
}

#pragma mark - Journal

static NSString *const kCols = @"id, item, uid, handle, name, caption, sound, tags, photo, signals, reasons, rule, kind, seconds, times, guess";

@interface SovereignJournal () {
    NSString *_dir;
    BOOL _wantFTS, _fts, _said;               // _said: what was said in videos has an index too
    dispatch_queue_t _writing, _reading;      // _writing may wait for _reading, never the other way round
    SovDB *_w, *_r;
    NSMutableArray<NSDictionary *> *_pending;  // _writing
    BOOL _flushSet;                            // _writing
    atomic_int _ask;                           // the newest search
    // The video on screen. Main thread.
    NSMutableDictionary *_cur;
    NSString *_curItem;
    CFTimeInterval _since;                     // 0 while the clock is stopped
    double _seconds;                           // on the clock, not yet written
    BOOL _written, _started;
    BOOL _covered;                             // its page is not in front
}
@end

// column: {type, from}. Filled while modules install, read-only once the journal opens.
static NSMutableDictionary<NSString *, NSDictionary *> *sovExtras(void) {
    static NSMutableDictionary *d; static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [NSMutableDictionary dictionary]; });
    return d;
}
static id sovStorable(id v) {
    if ([v isKindOfClass:[NSArray class]]) return [v count] ? [v componentsJoinedByString:@"\n"] : nil;
    return [v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]] ? v : nil;
}

@implementation SovereignJournal

+ (void)remember:(NSString *)column type:(NSString *)type from:(id (^)(id))from { sovExtras()[column] = @{@"type": type, @"from": [from ?: ^id(id m) { return nil; } copy]}; }

- (void)note:(NSDictionary<NSString *, id> *)values item:(NSString *)itemID {
    if (!itemID.length) return;
    NSDictionary *all = [values copy];
    dispatch_async(_writing, ^{
        [self p_flush];                        // the video itself may still be waiting
        if (!self->_w->db) return;
        for (NSString *c in all) {
            id v = sovStorable(all[c]);
            if (v && sovExtras()[c]) [self->_w run:[NSString stringWithFormat:@"UPDATE video SET %@=? WHERE item=?", c] with:@[v, itemID] each:nil];
        }
    });
}

+ (instancetype)shared {
    static SovereignJournal *j;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        j = [[self alloc] initWithFolder:[docs stringByAppendingPathComponent:@"Sovereign/journal"] fullText:YES];
    });
    return j;
}

+ (BOOL)isOn { return [SovereignManager on:kOn]; }

static NSArray *sovSpans(void) { return @[@[@"30 days", @30], @[@"90 days", @90], @[@"1 year", @365], @[@"Forever", @0]]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES, kDays: @365}];
    dispatch_async(dispatch_get_main_queue(), ^{ [[SovereignJournal shared] start]; });
    BOOL (^on)(void) = ^BOOL { return [SovereignJournal isOn]; };
    [SovereignHub addAction:@"Find a video" symbol:@"magnifyingglass" order:40 visible:on handler:^(id model, UIViewController *from) {
        [SovJournalFind presentFrom:from search:nil];
    }];
    [SovereignHub addAction:@"Stats" symbol:@"chart.bar" order:41 visible:on handler:^(id model, UIViewController *from) {
        [SovJournalFeed presentFrom:from];
    }];
    [SovereignRegistry addSection:@"Watch history" rows:@[
        @{@"key": kOn, @"title": @"Remember videos",
          @"detail": @"Keeps a private list of the videos you\u2019ve seen and the ones Sovereign blocked. The list never leaves your phone."},
        @{@"title": @"Find a video", @"detail": @"Search every video you\u2019ve seen.",
          @"action": ^(UIViewController *from) { [SovJournalFind presentFrom:from search:nil]; }},
        @{@"title": @"Stats", @"detail": @"See how much time you spent, how many ads you got, and your top creators and hashtags.",
          @"action": ^(UIViewController *from) { [SovJournalFeed presentFrom:from]; }},
        [SovereignFar row],
        @{@"title": @"Blocked videos", @"detail": @"See which videos were blocked and why, and watch them anyway if you want.",
          @"action": ^(UIViewController *from) { [SovJournalBlocked presentFrom:from]; }},
        @{@"title": @"Keep history for", @"detail": @"Sovereign deletes older videos from your history.", @"style": @"plain",
          @"value": ^NSString * {
              NSInteger days = [NSUserDefaults.standardUserDefaults integerForKey:kDays];
              for (NSArray *s in sovSpans()) if ([s[1] integerValue] == days) return s[0];
              return [NSString stringWithFormat:@"%ld days", (long)days];
          },
          @"action": ^(UIViewController *from) { [SovJournalKeeper chooseRetentionFrom:from]; }},
        @{@"title": @"Export history", @"detail": @"Saves your whole history as one JSON file.", @"style": @"plain",
          @"action": ^(UIViewController *from) { [SovJournalKeeper exportFrom:from]; }},
        @{@"title": @"Forget the last hour", @"detail": @"Removes every video from the past hour from your history.", @"style": @"destructive", @"action": ^(UIViewController *from) {
            __weak UIViewController *page = from;
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Forget the last hour?" message:@"You can\u2019t undo this." preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"Forget" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
                [SovereignJournal.shared forgetSince:[NSDate dateWithTimeIntervalSinceNow:-3600] under:0 then:^(NSInteger n) { if (page) sovJournalToast(n == 1 ? @"Removed 1 video from your history" : [NSString stringWithFormat:@"Removed %ld videos from your history", (long)n], page.view, nil); }];
            }]];
            [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            [from presentViewController:a animated:YES completion:nil];
        }},
        @{@"title": @"Erase history", @"detail": @"Deletes your whole history from this phone.", @"style": @"destructive",
          @"action": ^(UIViewController *from) { [SovJournalKeeper eraseFrom:from then:nil]; }},
    ]];
}

- (instancetype)initWithFolder:(NSString *)dir fullText:(BOOL)fts {
    if ((self = [super init])) {
        _dir = [dir copy];
        _wantFTS = fts;
        _pending = [NSMutableArray array];
        dispatch_queue_attr_t low = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0);
        dispatch_queue_attr_t high = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _writing = dispatch_queue_create("tweak.sovereign.journal.write", low);
        _reading = dispatch_queue_create("tweak.sovereign.journal.read", high);
        dispatch_async(_writing, ^{ [self p_open]; });
    }
    return self;
}

- (NSString *)p_path { return [_dir stringByAppendingPathComponent:@"journal.db"]; }

#pragma mark Opening (writing queue)

- (int)p_schema {
    int rc = [_w exec:
        "PRAGMA auto_vacuum=INCREMENTAL;"
        "PRAGMA journal_mode=WAL;"
        "PRAGMA synchronous=NORMAL;"
        "CREATE TABLE IF NOT EXISTS video(id INTEGER PRIMARY KEY, item TEXT NOT NULL UNIQUE, uid TEXT, handle TEXT, name TEXT,"
        "  caption TEXT, sound TEXT, tags TEXT, photo INTEGER, length INTEGER, posted INTEGER, signals INTEGER, reasons TEXT,"
        "  rule TEXT, kind INTEGER, seen REAL, blocked REAL, seconds REAL NOT NULL DEFAULT 0, times INTEGER NOT NULL DEFAULT 0);"
        "CREATE INDEX IF NOT EXISTS video_seen ON video(seen) WHERE seen IS NOT NULL;"
        "CREATE INDEX IF NOT EXISTS video_blocked ON video(blocked) WHERE blocked IS NOT NULL;"
        // One row per video, day and outcome: the day's totals are a short range scan.
        "CREATE TABLE IF NOT EXISTS day(day INTEGER, video INTEGER, blocked INTEGER, elsewhere INTEGER, hour INTEGER, seconds REAL,"
        "  times INTEGER, signals INTEGER, kind INTEGER, PRIMARY KEY(day, video, blocked)) WITHOUT ROWID;"
        // Days that are no longer kept: how many and how long, for SovereignFar. No videos.
        "CREATE TABLE IF NOT EXISTS far(day INTEGER PRIMARY KEY, times INTEGER, seconds REAL);"
        "CREATE TABLE IF NOT EXISTS tag(id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE);"
        "CREATE TABLE IF NOT EXISTS video_tag(video INTEGER, tag INTEGER, PRIMARY KEY(video, tag)) WITHOUT ROWID;"
        "CREATE TRIGGER IF NOT EXISTS video_gone AFTER DELETE ON video BEGIN DELETE FROM video_tag WHERE video=old.id; END;"];
    if (rc != SQLITE_OK) return rc;
    // Added on 2026-12-27; a history from before does not have them.
    __block BOOL knows = NO;
    [_w run:@"PRAGMA table_info(video)" with:nil each:^(sqlite3_stmt *s) { if ([sovCol(s, 1) isEqualToString:@"guess"]) knows = YES; }];
    if (!knows) rc = [_w exec:"BEGIN; ALTER TABLE video ADD COLUMN guess REAL; ALTER TABLE video ADD COLUMN topics TEXT; COMMIT;"];
    if (rc != SQLITE_OK) return rc;
    NSMutableSet *there = [NSMutableSet set];
    [_w run:@"PRAGMA table_info(video)" with:nil each:^(sqlite3_stmt *s) { [there addObject:sovCol(s, 1) ?: @""]; }];
    for (NSString *c in sovExtras()) if (![there containsObject:c]) {
        rc = [_w exec:[NSString stringWithFormat:@"ALTER TABLE video ADD COLUMN %@ %@", c, sovExtras()[c][@"type"]].UTF8String];
        if (rc != SQLITE_OK) return rc;
    }
    __block BOOL had = NO;
    rc = [_w run:@"SELECT 1 FROM sqlite_master WHERE name='find'" with:nil each:^(sqlite3_stmt *s) { had = YES; }];
    if (rc != SQLITE_OK) return rc;
    _fts = _wantFTS && [_w exec:
        "CREATE VIRTUAL TABLE IF NOT EXISTS find USING fts5(handle, name, caption, sound, tags, content='video', content_rowid='id',"
        "  tokenize='unicode61 remove_diacritics 2', prefix='2 3');"
        "CREATE TRIGGER IF NOT EXISTS find_add AFTER INSERT ON video BEGIN INSERT INTO find(rowid, handle, name, caption, sound, tags)"
        "  VALUES(new.id, new.handle, new.name, new.caption, new.sound, new.tags); END;"
        "CREATE TRIGGER IF NOT EXISTS find_del AFTER DELETE ON video BEGIN INSERT INTO find(find, rowid, handle, name, caption, sound, tags)"
        "  VALUES('delete', old.id, old.handle, old.name, old.caption, old.sound, old.tags); END;"] == SQLITE_OK;
    // What was said arrives after the video itself, so it has an index of its own.
    _said = _fts && sovExtras()[@"said"] && [_w exec:
        "CREATE VIRTUAL TABLE IF NOT EXISTS find_said USING fts5(said, content='video', content_rowid='id', tokenize='unicode61 remove_diacritics 2');"
        "CREATE TRIGGER IF NOT EXISTS said_set AFTER UPDATE OF said ON video BEGIN"
        "  INSERT INTO find_said(find_said, rowid, said) SELECT 'delete', old.id, old.said WHERE old.said IS NOT NULL;"
        "  INSERT INTO find_said(rowid, said) SELECT new.id, new.said WHERE new.said IS NOT NULL; END;"
        "CREATE TRIGGER IF NOT EXISTS said_gone AFTER DELETE ON video WHEN old.said IS NOT NULL BEGIN"
        "  INSERT INTO find_said(find_said, rowid, said) VALUES('delete', old.id, old.said); END;"] == SQLITE_OK;
    if (_fts && !had) return [_w exec:"INSERT INTO find(find) VALUES('rebuild')"];
    return SQLITE_OK;
}

- (void)p_open {
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:_dir withIntermediateDirectories:YES attributes:nil error:nil];
    // "Kept only on this phone" has to hold for iCloud backups too.
    [[NSURL fileURLWithPath:_dir isDirectory:YES] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    _w = [SovDB new];
    int rc = [_w open:self.p_path];
    if (rc == SQLITE_OK) rc = [self p_schema];
    if (sovBroken(rc)) {
        // A damaged file would fail for ever. Start again.
        [SovereignInspector log:@"journal: the database was damaged and had to be started again"];
        [_w close];
        [self p_removeFiles];
        [_w open:self.p_path];
        [self p_schema];
    }
    dispatch_sync(_reading, ^{
        self->_r = [SovDB new];
        [self->_r open:self.p_path];
    });
}

- (void)p_removeFiles {
    for (NSString *tail in @[@"", @"-wal", @"-shm"]) {
        [NSFileManager.defaultManager removeItemAtPath:[self.p_path stringByAppendingString:tail] error:nil];
    }
}

- (void)p_closeBoth {
    dispatch_sync(_reading, ^{ [self->_r close]; });
    [_w close];
}

- (void)close:(void (^)(void))done {
    dispatch_async(_writing, ^{
        [self p_flush];
        [self p_closeBoth];
        if (done) dispatch_async(dispatch_get_main_queue(), done);
    });
}

#pragma mark Writing (writing queue)

- (int)p_store:(NSDictionary *)e {
    NSString *item = e[@"item"];
    BOOL blocked = [e[@"blocked"] boolValue];
    NSDate *when = e[@"at"] ?: [NSDate date];
    NSNumber *at = @(when.timeIntervalSince1970);
    NSNumber *seconds = @([e[@"seconds"] doubleValue]), *times = blocked ? @0 : (e[@"times"] ?: @1);
    NSNumber *signals = e[@"signals"] ?: @0;
    id none = [NSNull null];
    id kind = blocked ? @(sovKindOf(signals.unsignedIntegerValue, e[@"rule"], e[@"source"])) : none;
    __block long long row = 0;
    void (^take)(sqlite3_stmt *) = ^(sqlite3_stmt *s) { row = sqlite3_column_int64(s, 0); };
    int rc = [_w run:@"SELECT id FROM video WHERE item=?" with:@[item] each:take];
    if (rc != SQLITE_OK) return rc;
    if (!row) {
        NSArray *tags = e[@"tags"];
        rc = [_w run:@"INSERT INTO video(item, uid, handle, name, caption, sound, tags, photo, length, posted) VALUES(?,?,?,?,?,?,?,?,?,?)"
                with:@[item, e[@"uid"] ?: none, e[@"handle"] ?: none, e[@"name"] ?: none, e[@"caption"] ?: none, e[@"sound"] ?: none,
                       tags.count ? [tags componentsJoinedByString:@" "] : none, e[@"photo"] ?: @0, e[@"length"] ?: none, e[@"posted"] ?: none]
                each:nil];
        if (rc != SQLITE_OK) return rc;
        [_w run:@"SELECT id FROM video WHERE item=?" with:@[item] each:take];
        for (NSString *t in tags) {
            [_w run:@"INSERT OR IGNORE INTO tag(name) VALUES(?)" with:@[t] each:nil];
            [_w run:@"INSERT OR IGNORE INTO video_tag(video, tag) SELECT ?, id FROM tag WHERE name=?" with:@[@(row), t] each:nil];
        }
    }
    id why = [e[@"reasons"] count] ? [e[@"reasons"] componentsJoinedByString:@"\n"] : none, about = [e[@"topics"] count] ? [e[@"topics"] componentsJoinedByString:@"\n"] : none;
    if (blocked) {
        rc = [_w run:@"UPDATE video SET blocked=?, kind=?, rule=?, signals=?, reasons=?, guess=ifnull(?,guess), topics=ifnull(?,topics) WHERE id=?"
                with:@[at, kind, e[@"rule"] ?: none, signals, why, e[@"guess"] ?: none, about, @(row)] each:nil];
    } else {
        rc = [_w run:@"UPDATE video SET seen=max(ifnull(seen,0),?), seconds=seconds+?, times=times+?, signals=?, reasons=?, guess=ifnull(?,guess), topics=ifnull(?,topics) WHERE id=?"
                with:@[at, seconds, times, signals, why, e[@"guess"] ?: none, about, @(row)] each:nil];
    }
    if (rc != SQLITE_OK) return rc;
    [e[@"extras"] enumerateKeysAndObjectsUsingBlock:^(NSString *c, id v, BOOL *stop) {
        [self->_w run:[NSString stringWithFormat:@"UPDATE video SET %@=? WHERE id=?", c] with:@[v, @(row)] each:nil];
    }];
    NSInteger hour = 0;
    NSInteger day = sovDay(when, &hour);
    return [_w run:@"INSERT INTO day(day, video, blocked, elsewhere, hour, seconds, times, signals, kind) VALUES(?,?,?,?,?,?,?,?,?)"
                   " ON CONFLICT(day, video, blocked) DO UPDATE SET seconds=seconds+excluded.seconds, times=times+excluded.times,"
                   " elsewhere=min(elsewhere, excluded.elsewhere), signals=excluded.signals, kind=excluded.kind"
              with:@[@(day), @(row), @(blocked), e[@"elsewhere"] ?: @0, @(hour), seconds, times, signals, kind] each:nil];
}

- (void)p_flush {
    _flushSet = NO;
    if (!_pending.count || !_w->db) return;
    NSArray *batch = _pending;
    _pending = [NSMutableArray array];
    int rc = [_w exec:"BEGIN IMMEDIATE"];
    for (NSDictionary *e in batch) {
        if (rc != SQLITE_OK) break;
        rc = [self p_store:e];
    }
    if (rc == SQLITE_OK) rc = [_w exec:"COMMIT"];
    if (rc == SQLITE_OK) return;
    [_w exec:"ROLLBACK"];
    [SovereignInspector logOnce:[NSString stringWithFormat:@"journal: could not write (%d)", rc]];
    if (sovBroken(rc)) {
        [self p_closeBoth];
        [self p_removeFiles];
        [self p_open];
    }
}

- (void)write:(NSDictionary *)event {
    if (![event[@"item"] length]) return;
    NSDictionary *e = [event copy];
    dispatch_async(_writing, ^{
        [self->_pending addObject:e];
        if (self->_pending.count >= 200) { [self p_flush]; return; }
        if (self->_flushSet) return;
        self->_flushSet = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), self->_writing, ^{ [self p_flush]; });
    });
}

#pragma mark Recording (main thread)

- (void)start {
    if (_started) return;
    _started = YES;
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:self selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:self selector:@selector(p_leaving) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:self selector:@selector(p_back) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self dropOlderThan:[NSUserDefaults.standardUserDefaults integerForKey:kDays] then:nil];
}

static NSString *sovClip(NSString *s, NSUInteger max) {
    if (s.length <= max) return s;
    return [s substringToIndex:[s rangeOfComposedCharacterSequenceAtIndex:max].location];
}

+ (NSMutableDictionary *)factsAbout:(id)m {
    Class aweme = NSClassFromString(@"AWEAwemeModel");
    if (aweme && ![m isKindOfClass:aweme]) return nil;
    NSString *item = sovString(m, @"itemID");
    if (!item) return nil;
    NSMutableDictionary *f = [@{@"item": item} mutableCopy];
    id author = sovValue(m, @"author"), music = sovValue(m, @"music");
    f[@"uid"] = sovString(author, @"userID");
    f[@"handle"] = sovString(author, @"customID");
    f[@"name"] = sovString(author, @"nickname");
    // Photo posts keep their headline apart from the caption.
    NSString *caption = sovString(m, @"descriptionString"), *title = sovString(m, @"title");
    if (title && caption && ![caption containsString:title]) caption = [NSString stringWithFormat:@"%@\n%@", title, caption];
    f[@"caption"] = sovClip(caption ?: title, 1500);
    NSString *song = sovString(music, @"musicName"), *by = sovString(music, @"authorName");
    f[@"sound"] = sovClip(song && by && ![song containsString:by] ? [NSString stringWithFormat:@"%@ - %@", song, by] : song, 200);
    f[@"photo"] = @(sovValue(m, @"photoAlbum") != nil);
    NSInteger ms = sovInteger(sovValue(m, @"video"), @"duration"), posted = sovInteger(m, @"createTime");
    if (ms > 0) f[@"length"] = @((ms + 500) / 1000);
    if (posted > 0) f[@"posted"] = @(posted);
    NSMutableOrderedSet *tags = [NSMutableOrderedSet orderedSet];
    id extras = sovValue(m, @"textExtras");
    if ([extras isKindOfClass:[NSArray class]]) for (id x in (NSArray *)extras) {
        NSString *t = sovString(x, @"hashtagName").lowercaseString;
        if (t && ![t containsString:@" "]) [tags addObject:t];
        if (tags.count >= 30) break;
    }
    if (tags.count) f[@"tags"] = tags.array;
    SovereignVerdict *v = [SovereignVerdict verdictForModel:m];
    f[@"signals"] = @(v.signals);
    f[@"reasons"] = v.reasons;
    double guess = [SovereignReceipts expectedStayForModel:m];
    if (guess > 0) f[@"guess"] = @(guess);
    f[@"topics"] = [SovereignReceipts topicsForModel:m];
    NSMutableDictionary *more = [NSMutableDictionary dictionary];
    for (NSString *c in sovExtras()) more[c] = sovStorable(((id (^)(id))sovExtras()[c][@"from"])(m));
    if (more.count) f[@"extras"] = more;
    return f;
}

- (void)p_stopClock {
    if (_since > 0) _seconds += MAX(0, CACurrentMediaTime() - _since);
    _since = 0;
}

// Writes the time so far. The first time also counts the view.
- (void)p_save {
    if (!_cur) return;
    BOOL running = _since > 0;
    [self p_stopClock];
    if (running) _since = CACurrentMediaTime();
    if (_written && _seconds <= 0) return;
    _cur[@"seconds"] = @(_seconds);
    _cur[@"times"] = _written ? @0 : @1;
    [self write:_cur];
    _written = YES;
    _seconds = 0;
}

- (void)p_drop {
    _cur = nil; _curItem = nil; _since = 0; _seconds = 0; _written = _covered = NO;
}

- (void)p_end {
    [self p_stopClock];
    [self p_save];
    [self p_drop];
}

- (void)shown:(id)model elsewhere:(BOOL)elsewhere {
    if (![SovereignJournal isOn]) { [self p_drop]; return; }
    NSString *item = sovString(model, @"itemID");
    if (!sovIsVideo(model) || sovBool(model, @"isUserRecommendBigCard")) return;   // a card, or a page of suggested accounts
    if (![item isEqualToString:_curItem]) {
        [self p_end];
        _cur = [SovereignJournal factsAbout:model];
        if (!_cur) return;
        _curItem = item;
        _cur[@"at"] = [NSDate date];
        _cur[@"elsewhere"] = @(elsewhere);
    }
    _covered = NO;
    if (_since <= 0 && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground) _since = CACurrentMediaTime();
}

- (void)ended:(id)model {
    NSString *item = _cur ? sovString(model, @"itemID") : nil;
    if (item && [item isEqualToString:_curItem]) [self p_end];
}

- (void)covered:(id)model {
    NSString *item = _cur ? sovString(model, @"itemID") : nil;
    if (!item || ![item isEqualToString:_curItem]) return;
    [self p_stopClock];
    _covered = YES;
}

- (void)resumed:(id)model {
    if (![SovereignJournal isOn] || !_cur || ![sovString(model, @"itemID") isEqualToString:_curItem]) return;
    _covered = NO;
    if (_since <= 0) _since = CACurrentMediaTime();
}

- (void)checkpoint {
    [self p_save];
    dispatch_async(_writing, ^{ [self p_flush]; });
}

- (void)p_leaving { [self p_stopClock]; [self checkpoint]; }
- (void)p_back { if (_cur && !_covered && _since <= 0) _since = CACurrentMediaTime(); }
- (void)p_shown:(NSNotification *)n { [self shown:n.userInfo[@"model"] elsewhere:![n.userInfo[@"forYou"] boolValue]]; }

- (void)p_blocked:(NSNotification *)n {
    if (![SovereignJournal isOn] || !sovIsVideo(n.userInfo[@"model"])) return;   // not a card
    NSMutableDictionary *f = [SovereignJournal factsAbout:n.userInfo[@"model"]];
    if (!f) return;
    // Caught on screen and scrolled past at once: that is a block, not a view.
    if (!_written && [f[@"item"] isEqual:_curItem]) [self p_drop];
    f[@"at"] = [NSDate date];
    f[@"blocked"] = @YES;
    f[@"rule"] = n.userInfo[@"rule"];
    f[@"source"] = n.userInfo[@"source"];
    [self write:f];
}

#pragma mark Asking

// Someone is waiting for this one: the writing queue hurries until it is done.
- (void)p_hurry:(void (^)(void))work {
    dispatch_async(_writing, dispatch_block_create_with_qos_class(DISPATCH_BLOCK_ENFORCE_QOS_CLASS, QOS_CLASS_USER_INITIATED, 0, work));
}

// Waits for what is already recorded, then asks on the reading queue.
- (void)p_ask:(id (^)(SovDB *db))question then:(void (^)(id))done {
    [self p_hurry:^{
        [self p_flush];
        dispatch_async(self->_reading, ^{
            id answer = question(self->_r);
            dispatch_async(dispatch_get_main_queue(), ^{ done(answer); });
        });
    }];
}

static SovJournalEntry *sovEntry(sqlite3_stmt *s) {
    SovJournalEntry *e = [SovJournalEntry new];
    e.row = sqlite3_column_int64(s, 0);
    e.item = sovCol(s, 1); e.uid = sovCol(s, 2); e.handle = sovCol(s, 3); e.name = sovCol(s, 4);
    e.caption = sovCol(s, 5); e.sound = sovCol(s, 6);
    e.tags = [sovCol(s, 7) componentsSeparatedByString:@" "];
    e.photo = sqlite3_column_int(s, 8) != 0;
    e.signals = (SovSignal)sqlite3_column_int64(s, 9);
    e.reasons = [sovCol(s, 10) componentsSeparatedByString:@"\n"];
    e.rule = sovCol(s, 11);
    e.kind = sqlite3_column_int(s, 12);
    e.seconds = sqlite3_column_double(s, 13);
    e.times = sqlite3_column_int(s, 14);
    e.guess = sqlite3_column_double(s, 15);
    e.date = [NSDate dateWithTimeIntervalSince1970:sqlite3_column_double(s, 16)];
    return e;
}

// Scripts written without spaces come out of the index as one long word, and
// emoji not at all. Those words are looked up by scanning instead.
static BOOL sovIndexed(NSString *word) {
    if ([word rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location == NSNotFound) return NO;
    for (NSUInteger i = 0; i < word.length; i++) {
        unichar c = [word characterAtIndex:i];
        if ((c >= 0x0E00 && c <= 0x0EFF) || (c >= 0x1000 && c <= 0x109F) || (c >= 0x1780 && c <= 0x17FF) ||
            (c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF)) return NO;
    }
    return YES;
}

+ (NSArray<NSString *> *)wordsIn:(NSString *)text {
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *w in [[text stringByReplacingOccurrencesOfString:@"\"" withString:@" "] componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
        NSString *bare = [w hasPrefix:@"@"] || [w hasPrefix:@"#"] ? [w substringFromIndex:1] : w;
        if (bare.length) [words addObject:w];
        if (words.count == 8) break;
    }
    return words;
}

static int sovStale(void *ctx) { return ((__bridge NSNumber *(^)(void))ctx)().intValue; }

- (void)find:(NSString *)text before:(NSDate *)date then:(void (^)(NSArray<SovJournalEntry *> *))done {
    int ask = atomic_fetch_add(&_ask, 1) + 1;
    BOOL fts = _wantFTS;
    double before = date ? date.timeIntervalSince1970 : 1e12;
    NSArray *words = [SovereignJournal wordsIn:text ?: @""];
    __weak SovereignJournal *weak = self;
    [self p_hurry:^{
        [self p_flush];
        BOOL indexed = fts && self->_fts, said = sovExtras()[@"said"] && [SovereignSpoken isOn], heard = said && self->_said;
        dispatch_async(self->_reading, ^{
            if (atomic_load(&self->_ask) != ask) return;
            NSMutableArray *match = [NSMutableArray array], *args = [NSMutableArray array];
            NSMutableString *scan = [NSMutableString string];
            for (NSString *w in words) {
                BOOL at = [w hasPrefix:@"@"], hash = [w hasPrefix:@"#"];
                NSString *bare = at || hash ? [w substringFromIndex:1] : w;
                if (indexed && sovIndexed(bare)) {
                    [match addObject:[NSString stringWithFormat:@"%@\"%@\"*", at ? @"handle : " : hash ? @"tags : " : @"", bare]];
                    continue;
                }
                NSString *safe = bare;
                for (NSString *c in @[@"\\", @"%", @"_"]) safe = [safe stringByReplacingOccurrencesOfString:c withString:[@"\\" stringByAppendingString:c]];
                [scan appendString:at ? @" AND handle LIKE ? ESCAPE '\\'" : hash ? @" AND ' ' || tags LIKE ? ESCAPE '\\'"
                    : said ? @" AND ifnull(caption,'') || ' ' || ifnull(handle,'') || ' ' || ifnull(name,'') || ' ' || ifnull(sound,'') || ' ' || ifnull(tags,'') || ' ' || ifnull(said,'') LIKE ? ESCAPE '\\'"
                    : @" AND ifnull(caption,'') || ' ' || ifnull(handle,'') || ' ' || ifnull(name,'') || ' ' || ifnull(sound,'') || ' ' || ifnull(tags,'') LIKE ? ESCAPE '\\'"];
                [args addObject:[NSString stringWithFormat:hash ? @"%% %@%%" : at ? @"%@%%" : @"%%%@%%", safe]];
            }
            NSString *sql, *cols = said ? [kCols stringByAppendingString:@", seen, said, said_at"] : [kCols stringByAppendingString:@", seen"];
            if (match.count) {
                // Every word has to be in one place or the other: written, or said.
                NSString *hits = @"SELECT rowid AS r FROM find WHERE find MATCH ?";
                NSArray *terms = @[[match componentsJoinedByString:@" AND "]];
                if (heard) {
                    NSMutableArray *each = [NSMutableArray array], *all = [NSMutableArray array];
                    for (NSString *m in match) {
                        BOOL plain = [m hasPrefix:@"\""] && m.length > 4;     // not @ or #, nor a single letter
                        [each addObject:plain ? @"SELECT r FROM (SELECT rowid AS r FROM find WHERE find MATCH ? UNION SELECT rowid FROM find_said WHERE find_said MATCH ?)" : hits];
                        [all addObjectsFromArray:plain ? @[m, m] : @[m]];
                    }
                    hits = [each componentsJoinedByString:@" INTERSECT "];
                    terms = all;
                }
                // Sort on the date alone, then fetch the 60 rows that made it.
                sql = [NSString stringWithFormat:@"SELECT %@ FROM video WHERE id IN (SELECT v.id FROM (%@) f CROSS JOIN video v ON v.id=f.r"
                       " WHERE v.seen < ?%@ ORDER BY v.seen DESC LIMIT %ld) ORDER BY seen DESC", cols, hits,
                       [[[scan stringByReplacingOccurrencesOfString:@"AND handle" withString:@"AND v.handle"]
                         stringByReplacingOccurrencesOfString:@"|| tags LIKE" withString:@"|| v.tags LIKE"]
                         stringByReplacingOccurrencesOfString:@"ifnull(" withString:@"ifnull(v."], (long)kPage];
                [args insertObject:@(before) atIndex:0];
                [args insertObjects:terms atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, terms.count)]];
            } else {
                sql = [NSString stringWithFormat:@"SELECT %@ FROM video WHERE seen < ?%@ ORDER BY seen DESC LIMIT %ld", cols, scan, (long)kPage];
                [args insertObject:@(before) atIndex:0];
            }
            NSNumber *(^stale)(void) = ^{
                SovereignJournal *j = weak;
                return @(!j || atomic_load(&j->_ask) != ask);
            };
            SovDB *db = self->_r;
            NSMutableArray *found = [NSMutableArray array];
            if (db->db) sqlite3_progress_handler(db->db, 5000, sovStale, (__bridge void *)stale);
            [db run:sql with:args each:^(sqlite3_stmt *s) {
                SovJournalEntry *e = sovEntry(s);
                if (said && words.count) e.said = [SovereignSpoken quote:sovCol(s, 17) at:sovCol(s, 18) words:words
                    shown:[@[e.caption ?: @"", e.handle ?: @"", e.name ?: @"", e.sound ?: @"", [e.tags componentsJoinedByString:@" "] ?: @""] componentsJoinedByString:@" "]];
                [found addObject:e];
            }];
            if (db->db) sqlite3_progress_handler(db->db, 0, NULL, NULL);
            if (stale().boolValue) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!stale().boolValue) done(found);
            });
        });
    }];
}

- (void)blockedOfKind:(NSInteger)kind before:(NSDate *)date then:(void (^)(NSArray<SovJournalEntry *> *))done {
    NSNumber *before = @(date ? date.timeIntervalSince1970 : 1e12);
    [self p_ask:^id(SovDB *db) {
        NSMutableArray *found = [NSMutableArray array];
        [db run:[NSString stringWithFormat:@"SELECT %@, blocked FROM video WHERE blocked < ? AND (?=-1 OR kind=?) ORDER BY blocked DESC LIMIT %ld", kCols, (long)kPage]
           with:@[before, @(kind), @(kind)] each:^(sqlite3_stmt *s) { [found addObject:sovEntry(s)]; }];
        return found;
    } then:done];
}

- (void)ask:(NSString *)sql with:(NSArray *)values then:(void (^)(NSArray<NSArray *> *))done {
    [self p_ask:^id(SovDB *db) {
        NSMutableArray *rows = [NSMutableArray array];
        [db run:sql with:values each:^(sqlite3_stmt *s) {
            NSMutableArray *r = [NSMutableArray array];
            for (int i = 0; i < sqlite3_column_count(s); i++) {
                int t = sqlite3_column_type(s, i);
                [r addObject:t == SQLITE_INTEGER ? @(sqlite3_column_int64(s, i)) : t == SQLITE_FLOAT ? @(sqlite3_column_double(s, i)) : t == SQLITE_NULL ? NSNull.null : sovCol(s, i) ?: NSNull.null];
            }
            [rows addObject:r];
        }];
        return rows;
    } then:done];
}

- (void)daysFrom:(NSInteger)day to:(NSInteger)last then:(void (^)(NSDictionary<NSNumber *, NSNumber *> *))done {
    [self p_ask:^id(SovDB *db) {
        NSMutableDictionary *days = [NSMutableDictionary dictionary];
        [db run:@"SELECT day, sum(seconds) FROM day WHERE day BETWEEN ? AND ? AND blocked=0 GROUP BY day" with:@[@(day), @(last)]
           each:^(sqlite3_stmt *s) { days[@(sqlite3_column_int64(s, 0))] = @(sqlite3_column_double(s, 1)); }];
        return days;
    } then:done];
}

- (void)firstDay:(void (^)(NSDate *))done {
    [self p_ask:^id(SovDB *db) {
        __block NSInteger first = 0;
        [db run:@"SELECT min(day) FROM day" with:nil each:^(sqlite3_stmt *s) { first = (NSInteger)sqlite3_column_int64(s, 0); }];
        return first ? sovDate(first) : nil;
    } then:done];
}

- (void)statsFrom:(NSInteger)day to:(NSInteger)last then:(void (^)(SovJournalStats *))done {
    [self p_ask:^id(SovDB *db) {
        SovJournalStats *a = [SovJournalStats new];
        NSArray *span = @[@(day), @(last)];
        [db run:@"SELECT count(*), sum(seconds), sum(seconds < 3), sum(times) FROM day WHERE day BETWEEN ? AND ? AND blocked=0" with:span each:^(sqlite3_stmt *s) {
            a.videos = sqlite3_column_int(s, 0); a.seconds = sqlite3_column_double(s, 1); a.skipped = sqlite3_column_int(s, 2); a.moves = sqlite3_column_int(s, 3);
        }];
        [db run:@"SELECT hour, sum(seconds) FROM day WHERE day BETWEEN ? AND ? AND blocked=0 GROUP BY hour" with:span each:^(sqlite3_stmt *s) {
            int h = sqlite3_column_int(s, 0);
            if (h >= 0 && h < 24) a->hours[h] = sqlite3_column_double(s, 1);
        }];
        [db run:@"SELECT kind, count(*) FROM day WHERE day BETWEEN ? AND ? AND blocked=1 GROUP BY kind" with:span each:^(sqlite3_stmt *s) {
            int k = sqlite3_column_int(s, 0);
            if (k >= 0 && k < SovKindCount) a->blockedBy[k] = sqlite3_column_int(s, 1);
            a.blocked += sqlite3_column_int(s, 1);
        }];
        // A video that was blocked and later watched the same day arrived once.
        [db run:@"SELECT g, count(*) FROM (SELECT max(signals) g FROM day WHERE day BETWEEN ? AND ? GROUP BY day, video HAVING min(elsewhere)=0) GROUP BY g"
           with:span each:^(sqlite3_stmt *s) {
            SovSignal g = (SovSignal)sqlite3_column_int64(s, 0);
            NSInteger n = sqlite3_column_int(s, 1);
            a.arrived += n;
            if (g & ~SovSignalNeutral) a.commercial += n;
            else if (g & SovSignalHeated) a.boosted += n;
        }];
        NSMutableArray *(^tops)(NSString *) = ^(NSString *sql) {
            NSMutableArray *list = [NSMutableArray array];
            [db run:sql with:span each:^(sqlite3_stmt *s) {
                SovJournalTop *t = [SovJournalTop new];
                t.name = sovCol(s, 0) ?: @""; t.count = sqlite3_column_int(s, 1); t.seconds = sqlite3_column_double(s, 2);
                [list addObject:t];
            }];
            return list;
        };
        a.creators = tops(@"SELECT v.handle, count(*), sum(d.seconds) t FROM day d CROSS JOIN video v ON v.id=d.video"
                           " WHERE d.day BETWEEN ? AND ? AND d.blocked=0 AND v.handle IS NOT NULL GROUP BY v.handle ORDER BY t DESC LIMIT 5");
        // #fyp and friends are on nearly everything and say nothing.
        a.hashtags = tops(@"SELECT (SELECT name FROM tag WHERE id=g), n, t FROM (SELECT x.tag g, count(*) n, sum(d.seconds) t"
                           " FROM day d CROSS JOIN video_tag x ON x.video=d.video WHERE d.day BETWEEN ? AND ? AND d.blocked=0"
                           " AND x.tag NOT IN (SELECT id FROM tag WHERE name IN ('fyp','foryou','foryoupage','fy','fypage','fypシ','fypシ゚','fypシ゚viral','fypp','viral','viralvideo','trending','trend','xyzbca','tiktok','parati','pourtoi','4u'))"
                           " GROUP BY x.tag ORDER BY n DESC, t DESC LIMIT 5)");
        // Seen twice in a day is expected twice.
        NSMutableDictionary<NSString *, SovJournalTop *> *topics = [NSMutableDictionary dictionary];
        [db run:@"SELECT v.topics, count(*), sum(v.guess*max(1,d.times)), sum(d.seconds), sum(d.seconds > v.guess*max(1,d.times)) FROM day d CROSS JOIN video v ON v.id=d.video"
                 " WHERE d.day BETWEEN ? AND ? AND d.blocked=0 AND d.elsewhere=0 AND v.guess>0 GROUP BY v.topics" with:span each:^(sqlite3_stmt *s) {
            int n = sqlite3_column_int(s, 1);
            double guess = sqlite3_column_double(s, 2), stayed = sqlite3_column_double(s, 3);
            a.guessed += n; a.expected += guess; a.stayed += stayed; a.longer += sqlite3_column_int(s, 4);
            for (NSString *name in [sovCol(s, 0) componentsSeparatedByString:@"\n"]) {
                SovJournalTop *t = topics[name] ?: (topics[name] = [SovJournalTop new]);
                t.name = name; t.count += n; t.guess += guess; t.seconds += stayed;
            }
        }];
        a.topics = [[topics.allValues filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovJournalTop *t, id b) { return t.count >= 5; }]]
                    sortedArrayUsingComparator:^NSComparisonResult(SovJournalTop *x, SovJournalTop *y) { return [@(y.seconds / y.guess) compare:@(x.seconds / x.guess)]; }];
        return a;
    } then:done];
}

#pragma mark Housekeeping

- (void)forget:(SovJournalEntry *)entry {
    if ([entry.item isEqualToString:_curItem]) [self p_drop];
    [[SovereignCopies shared] forget:entry.item ?: @""];
    NSArray *row = @[@(entry.row)];
    dispatch_async(_writing, ^{
        [self p_flush];
        [self->_w exec:"BEGIN IMMEDIATE"];
        [self->_w run:@"DELETE FROM day WHERE video=?" with:row each:nil];
        [self->_w run:@"DELETE FROM video WHERE id=?" with:row each:nil];
        [self->_w exec:"COMMIT"];
    });
}

- (void)forgetSince:(NSDate *)date under:(double)seconds then:(void (^)(NSInteger))done {
    [self p_drop];
    NSNumber *from = @(date.timeIntervalSince1970), *most = @(seconds > 0 ? seconds : 1e12);
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:date];
    NSNumber *day = @(c.year * 10000 + c.month * 100 + c.day);
    dispatch_async(_writing, ^{
        [self p_flush];
        NSString *which = @"((seen >= ?1 AND seconds < ?2) OR (seen IS NULL AND blocked >= ?1))";
        __block NSInteger n = 0;
        [self->_w exec:"BEGIN IMMEDIATE"];
        [self->_w run:[@"SELECT COUNT(*) FROM video WHERE " stringByAppendingString:which] with:@[from, most] each:^(sqlite3_stmt *s) { n = sqlite3_column_int(s, 0); }];
        [self->_w run:[NSString stringWithFormat:@"DELETE FROM day WHERE day >= ?3 AND video IN (SELECT id FROM video WHERE %@)", which] with:@[from, most, day] each:nil];
        [self->_w run:[NSString stringWithFormat:@"DELETE FROM video WHERE %@ AND NOT EXISTS (SELECT 1 FROM day WHERE day.video = video.id)", which] with:@[from, most] each:nil];
        [self->_w exec:"COMMIT"];
        if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(n); });
    });
}

- (void)eraseAll:(void (^)(void))done {
    [self p_drop];
    [[SovereignCopies shared] forget:nil];
    dispatch_async(_writing, ^{
        [self->_pending removeAllObjects];
        [self p_closeBoth];
        [self p_removeFiles];
        [self p_open];
        if (done) dispatch_async(dispatch_get_main_queue(), done);
    });
}

- (void)dropOlderThan:(NSInteger)days then:(void (^)(void))done {
    dispatch_async(_writing, ^{
        if (days > 0) {
            [self p_flush];
            NSInteger cut = sovDayPlus(sovDay([NSDate date], NULL), -days);
            [self->_w exec:"BEGIN IMMEDIATE"];
            [self->_w run:@"INSERT OR IGNORE INTO far SELECT day, total(times), total(seconds) FROM day WHERE day < ? AND blocked=0 GROUP BY day" with:@[@(cut)] each:nil];
            [self->_w run:@"DELETE FROM day WHERE day < ?" with:@[@(cut)] each:nil];
            // Nothing dropped from the days: spare the phone a walk through every video.
            if (self->_w->db && sqlite3_changes(self->_w->db)) {
                [self->_w run:@"DELETE FROM video WHERE max(ifnull(seen,0), ifnull(blocked,0)) < ?" with:@[@(sovDate(cut).timeIntervalSince1970)] each:nil];
            }
            [self->_w exec:"COMMIT"];
            [self->_w exec:"PRAGMA incremental_vacuum(2000)"];
        }
        if (done) dispatch_async(dispatch_get_main_queue(), done);
    });
}

static NSArray<NSString *> *sovSignalNames(SovSignal s) {
    NSArray *names = @[@"ad", @"soft ad", @"paid placement treated like a normal video", @"shop", @"disclosure label", @"sales pitch", @"boosted by TikTok"];
    NSMutableArray *on = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) if (s & (1u << i)) [on addObject:names[i]];
    return on;
}

- (void)exportJSON:(void (^)(NSURL *))done {
    [self checkpoint];
    [self p_ask:^id(SovDB *db) {
        // A stream, line by line: hundreds of thousands of rows never sit in memory.
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"sovereign-journal.json"];
        FILE *f = fopen(path.fileSystemRepresentation, "w");
        if (!f) return nil;
        __block BOOL first = YES;
        void (^line)(NSDictionary *) = ^(NSDictionary *d) {
            NSData *json = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
            if (!json) return;
            fputs(first ? "\n" : ",\n", f);
            fwrite(json.bytes, 1, json.length, f);
            first = NO;
        };
        NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
        NSString *(^stamp)(sqlite3_stmt *, int) = ^NSString *(sqlite3_stmt *s, int i) {
            double t = sqlite3_column_double(s, i);
            return t > 0 ? [iso stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]] : nil;
        };
        fprintf(f, "{\"exported\":\"%s\",\"videos\":[", [iso stringFromDate:[NSDate date]].UTF8String);
        BOOL said = sovExtras()[@"said"] != nil;
        int rc = [db run:[NSString stringWithFormat:@"SELECT %@, 0, length, posted, seen, blocked%@ FROM video ORDER BY id", kCols, said ? @", said" : @""] with:nil each:^(sqlite3_stmt *s) { @autoreleasepool {
            SovJournalEntry *e = sovEntry(s);
            NSMutableDictionary *d = [@{@"id": e.item, @"link": e.link, @"photos": @(e.photo), @"secondsOnScreen": @(round(e.seconds * 10) / 10), @"timesSeen": @(e.times)} mutableCopy];
            d[@"creator"] = e.handle; d[@"creatorName"] = e.name; d[@"caption"] = e.caption; d[@"sound"] = e.sound;
            if (e.tags.count) d[@"hashtags"] = e.tags;
            if (sqlite3_column_int(s, 17)) d[@"lengthSeconds"] = @(sqlite3_column_int(s, 17));
            d[@"posted"] = stamp(s, 18); d[@"lastSeen"] = stamp(s, 19); d[@"lastBlocked"] = stamp(s, 20);
            if (e.guess > 0) d[@"secondsTikTokExpected"] = @(round(e.guess * 10) / 10);
            if (e.signals) { d[@"signals"] = sovSignalNames(e.signals); d[@"evidence"] = e.reasons; }
            if (said) d[@"said"] = sovCol(s, 21);
            if (d[@"lastBlocked"]) d[@"blockedAs"] = e.rule ?: sovKindName(e.kind);
            line(d);
        } }];
        fputs("\n],\"days\":[", f);
        first = YES;
        if (rc == SQLITE_OK) rc = [db run:@"SELECT d.day, v.item, d.blocked, d.elsewhere, d.hour, d.seconds, d.times FROM day d CROSS JOIN video v ON v.id=d.video" with:nil each:^(sqlite3_stmt *s) { @autoreleasepool {
            NSInteger day = (NSInteger)sqlite3_column_int64(s, 0);
            NSMutableDictionary *d = [@{@"day": [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)(day / 10000), (long)(day / 100 % 100), (long)(day % 100)],
                                        @"id": sovCol(s, 1) ?: @"", @"hour": @(sqlite3_column_int(s, 4))} mutableCopy];
            if (sqlite3_column_int(s, 2)) d[@"blocked"] = @YES;
            else {
                d[@"seconds"] = @(round(sqlite3_column_double(s, 5) * 10) / 10);
                d[@"times"] = @(sqlite3_column_int(s, 6));
                if (sqlite3_column_int(s, 3)) d[@"outsideForYou"] = @YES;
            }
            line(d);
        } }];
        fputs("\n]}\n", f);
        BOOL ok = !ferror(f) && rc == SQLITE_OK;
        return fclose(f) == 0 && ok ? [NSURL fileURLWithPath:path] : nil;
    } then:done];
}

@end

#pragma mark - Words and colours

static NSString *sovTimeSpoken(double seconds) {
    static NSDateComponentsFormatter *f;
    f = f ?: [NSDateComponentsFormatter new];
    f.unitsStyle = NSDateComponentsFormatterUnitsStyleFull;
    f.allowedUnits = seconds < 600 ? NSCalendarUnitMinute | NSCalendarUnitSecond : NSCalendarUnitHour | NSCalendarUnitMinute;
    return [f stringFromTimeInterval:seconds];
}

static NSString *sovCount(NSInteger n) {
    return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle];
}

static NSString *sovVideos(NSInteger n) {
    return [NSString stringWithFormat:@"%@ %@", sovCount(n), n == 1 ? @"video" : @"videos"];
}

static NSString *sovPercent(NSInteger part, NSInteger whole) {
    if (!whole || !part) return @"0%";
    double p = 100.0 * part / whole;
    return p < 1 ? @"under 1%" : [NSString stringWithFormat:@"%ld%%", lround(p)];
}

static UIColor *sovColor(uint32_t light, uint32_t dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        uint32_t c = t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
        return [UIColor colorWithRed:(c >> 16 & 255) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1];
    }];
}
// Told apart by people with any colour vision, on both backgrounds.
static UIColor *sovBlue(void) { return sovColor(0x257DE0, 0x338CED); }      // time
static UIColor *sovOrange(void) { return sovColor(0xF47230, 0xE76624); }    // selling
static UIColor *sovPink(void) { return sovColor(0xD6337C, 0xE8609B); }      // boosted by TikTok

static UILabel *sovLabel(NSString *text, UIFontTextStyle style, UIColor *color, BOOL bold) {
    UILabel *l = [UILabel new];
    UIFont *font = [UIFont preferredFontForTextStyle:style];
    if (bold) font = [UIFont fontWithDescriptor:[font.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold] size:0];
    l.font = bold ? [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:[UIFont preferredFontForTextStyle:style compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]].pointSize weight:UIFontWeightSemibold]] : font;
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    l.text = text;
    return l;
}

static UIStackView *sovStack(UILayoutConstraintAxis axis, CGFloat gap, NSArray<UIView *> *views) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = gap;
    return s;
}

static void sovPin(UIView *v, UIView *to, UIEdgeInsets in) {
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [to addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:to.topAnchor constant:in.top],
        [v.leadingAnchor constraintEqualToAnchor:to.leadingAnchor constant:in.left],
        [v.trailingAnchor constraintEqualToAnchor:to.trailingAnchor constant:-in.right],
        [v.bottomAnchor constraintEqualToAnchor:to.bottomAnchor constant:-in.bottom],
    ]];
}

static UIViewController *sovTop(UIViewController *from) {
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    return from;
}

static void sovSheet(UIViewController *root, UIViewController *from) {
    __weak UIViewController *weak = root;
    root.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:
        [UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    [sovTop(from) presentViewController:sovNav(root) animated:YES completion:nil];
}

static void sovSay(NSString *title, NSString *message, UIViewController *from) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [sovTop(from) presentViewController:a animated:YES completion:nil];
}

static UIAlertController *sovChoices(NSString *title, NSString *message, UIView *near) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = near;
    a.popoverPresentationController.sourceRect = near.bounds;
    return a;
}

const CGFloat SovToastRoom = 80;

void sovJournalToast(NSString *text, UIView *in, void (^undo)(void)) {
    static __weak UIView *last;
    [last removeFromSuperview];
    UIView *box = [UIView new];   // solid, and a shade above the list it lies on
    box.backgroundColor = UIColor.tertiarySystemBackgroundColor;
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.shadowOpacity = 0.35;
    box.layer.shadowRadius = 14;
    box.layer.shadowOffset = CGSizeMake(0, 4);
    UILabel *label = sovLabel(text, UIFontTextStyleSubheadline, UIColor.labelColor, NO);
    UIStackView *row = sovStack(UILayoutConstraintAxisHorizontal, 12, @[label]);
    row.alignment = UIStackViewAlignmentCenter;
    __weak UIView *weak = box;
    if (undo) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"Undo" image:nil identifier:nil handler:^(UIAction *a) {
            undo();
            [weak removeFromSuperview];
        }]];
        b.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [b setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [b setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [row addArrangedSubview:b];
    }
    sovPin(row, box, UIEdgeInsetsMake(6, 16, 6, 16));
    box.translatesAutoresizingMaskIntoConstraints = NO;
    [in addSubview:box];
    [NSLayoutConstraint activateConstraints:@[
        [box.leadingAnchor constraintEqualToAnchor:in.safeAreaLayoutGuide.leadingAnchor constant:16],
        [box.trailingAnchor constraintEqualToAnchor:in.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [box.bottomAnchor constraintEqualToAnchor:in.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    last = box;
    box.userInteractionEnabled = undo != nil;   // otherwise it is only something to read
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (undo ? 6 : 2) * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [weak removeFromSuperview]; });
}

#pragma mark - Housekeeping dialogs

@implementation SovJournalKeeper

// TikTok's own in-app address for a video. Its notices, comments and profile
// banner open videos exactly like this:
//   +[AWERouter transferToURLString:]  B24@0:8@16   (48.3.0)
//   -[TTKCommentInteractionController transferToAwemeWithItemID:enterFrom:logExtra:]
+ (void)p_go:(NSString *)address web:(NSString *)web from:(UIViewController *)from {
    Class router = NSClassFromString(@"AWERouter");
    SEL go = NSSelectorFromString(@"transferToURLString:"), can = NSSelectorFromString(@"canOpenURLString:");
    UIViewController *root = from.view.window.rootViewController ?: from;
    BOOL (*ask)(id, SEL, id) = (BOOL (*)(id, SEL, id))objc_msgSend;
    void (^sorry)(void) = ^{
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"TikTok didn\u2019t open the video" message:@"The video may have been deleted or made private. You can copy its link instead." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Copy link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = web; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [sovTop(root) presentViewController:a animated:YES completion:nil];
    };
    if (![router respondsToSelector:go]) { sorry(); return; }
    // Close everything first, or the video would open inside this sheet.
    void (^jump)(void) = ^{
        if (ask(router, go, address)) return;
        if ([router respondsToSelector:can] && ask(router, can, address)) return;   // on its way, just not yet
        sorry();
    };
    if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:jump];
    else jump();
}

+ (void)open:(SovJournalEntry *)e from:(UIViewController *)from {
    NSString *item = [e.item stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    [self p_go:[@"aweme://aweme/detail/" stringByAppendingString:item] web:e.link from:from];
}

+ (void)openCreator:(SovJournalEntry *)e from:(UIViewController *)from {
    NSString *uid = [e.uid stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    [self p_go:[@"aweme://user/profile/" stringByAppendingString:uid] web:[@"https://www.tiktok.com/@" stringByAppendingString:e.handle ?: @""] from:from];
}

+ (void)chooseRetentionFrom:(UIViewController *)from {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSInteger now = [ud integerForKey:kDays];
    UIAlertController *a = sovChoices(@"Keep history for", @"Sovereign deletes videos older than this from your history.", from.view);
    for (NSArray *c in sovSpans()) {
        NSInteger days = [c[1] integerValue];
        NSString *title = days == now ? [c[0] stringByAppendingString:@" (now)"] : c[0];
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [ud setInteger:days forKey:kDays];
            [SovereignJournal.shared dropOlderThan:days then:nil];
            if ([from isKindOfClass:[SovHomeList class]]) [(SovHomeList *)from rebuild];   // the row shows the choice
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [sovTop(from) presentViewController:a animated:YES completion:nil];
}

+ (void)exportFrom:(UIViewController *)from {
    [SovereignJournal.shared exportJSON:^(NSURL *file) {
        if (!file) { sovSay(@"Couldn\u2019t save the file", @"Your phone might be out of space.", from); return; }
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
        share.popoverPresentationController.sourceView = from.view;
        share.completionWithItemsHandler = ^(UIActivityType t, BOOL sent, NSArray *back, NSError *err) {
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        };
        [sovTop(from) presentViewController:share animated:YES completion:nil];
    }];
}

+ (void)eraseFrom:(UIViewController *)from then:(void (^)(void))done {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Erase your whole history?" message:@"This deletes your watch history, your stats and your list of blocked videos from this phone. You can\u2019t undo it." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Erase" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [SovereignSession.shared eraseLog];   // Stats shows those too
        [SovereignJournal.shared eraseAll:^{
            sovJournalToast(@"History erased", from.view, nil);
            if (done) done();
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [sovTop(from) presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - A video in a list

@interface SovJournalCell ()
@property (nonatomic, strong) UIStackView *head;
@end

@implementation SovJournalCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse])) {
        _who = sovLabel(nil, UIFontTextStyleSubheadline, UIColor.labelColor, YES);
        _when = sovLabel(nil, UIFontTextStyleFootnote, UIColor.secondaryLabelColor, NO);
        _caption = sovLabel(nil, UIFontTextStyleSubheadline, UIColor.labelColor, NO);
        _more = sovLabel(nil, UIFontTextStyleFootnote, UIColor.secondaryLabelColor, NO);
        _caption.numberOfLines = 2;
        _more.numberOfLines = 2;
        _who.numberOfLines = 1;
        [_when setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_when setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        _mark = [UIImageView new];
        _mark.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
        _mark.contentMode = UIViewContentModeScaleAspectFit;
        [_mark setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_mark setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        _head = sovStack(UILayoutConstraintAxisHorizontal, 8, @[_who, _when]);
        _head.alignment = UIStackViewAlignmentFirstBaseline;
        UIStackView *foot = sovStack(UILayoutConstraintAxisHorizontal, 5, @[_mark, _more]);
        foot.alignment = UIStackViewAlignmentTop;
        UIStackView *all = sovStack(UILayoutConstraintAxisVertical, 3, @[_head, _caption, foot]);
        all.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:all];
        UILayoutGuide *in = self.contentView.layoutMarginsGuide;   // lines up with the day headings
        [NSLayoutConstraint activateConstraints:@[
            [all.leadingAnchor constraintEqualToAnchor:in.leadingAnchor], [all.trailingAnchor constraintEqualToAnchor:in.trailingAnchor],
            [all.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10], [all.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-11]]];
        [self p_fit];
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self p_fit]; }
- (void)p_fit {
    BOOL big = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _head.axis = big ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _head.alignment = big ? UIStackViewAlignmentLeading : UIStackViewAlignmentFirstBaseline;
    _caption.numberOfLines = big ? 4 : 2;
}

- (void)show:(SovJournalEntry *)e blocked:(BOOL)blocked words:(NSArray<NSString *> *)words {
    NSString *who = e.handle ? [@"@" stringByAppendingString:e.handle] : e.name ?: @"Unknown creator";
    self.who.text = who;
    self.when.text = [NSDateFormatter localizedStringFromDate:e.date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
    NSString *caption = [e.caption stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    self.caption.textColor = caption ? UIColor.labelColor : UIColor.secondaryLabelColor;
    self.caption.text = caption ?: @"No caption";
    NSString *more;
    if (blocked) {
        more = e.rule ?: e.reasons.firstObject ?: sovKindName(e.kind);
        self.mark.image = [UIImage systemImageNamed:sovKindSymbol(e.kind)];
        self.mark.tintColor = sovKindColor(e.kind);
    } else {
        NSMutableArray *bits = [NSMutableArray arrayWithObject:[sovDuration(MAX(1, e.seconds)) stringByAppendingString:@" on screen"]];
        if (e.guess > 0 && e.times == 1) [bits addObject:[@"TikTok expected " stringByAppendingString:sovDuration(MAX(1, e.guess))]];
        if (e.times > 1) [bits addObject:[NSString stringWithFormat:@"seen %@ times", sovCount(e.times)]];
        if (e.sound) [bits addObject:e.sound];
        more = [bits componentsJoinedByString:@" \u00b7 "];
        BOOL sells = (e.signals & ~SovSignalNeutral) != 0, pushed = (e.signals & SovSignalHeated) != 0;
        self.mark.image = sells ? [UIImage systemImageNamed:sovKindSymbol(sovKindOf(e.signals, nil, nil))] : pushed ? [UIImage systemImageNamed:@"flame.fill"]
                        : e.photo ? [UIImage systemImageNamed:@"photo.on.rectangle"] : nil;
        self.mark.tintColor = sells ? sovKindColor(sovKindOf(e.signals, nil, nil)) : pushed ? sovPink() : UIColor.secondaryLabelColor;
        if (e.said) {        // why it was found
            more = e.said;
            self.mark.image = [UIImage systemImageNamed:@"captions.bubble"];
            self.mark.tintColor = UIColor.secondaryLabelColor;
        }
    }
    self.mark.hidden = self.mark.image == nil;
    self.more.text = more;
    [self p_lift:words in:self.who];
    [self p_lift:words in:self.caption];
    [self p_lift:words in:self.more];
    self.accessibilityLabel = [@[who, caption ?: @"No caption", more, self.when.text] componentsJoinedByString:@", "];
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.isAccessibilityElement = YES;
}

// What you typed, in the tint colour.
- (void)p_lift:(NSArray<NSString *> *)words in:(UILabel *)label {
    if (!words.count || !label.text) return;
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:label.text attributes:@{NSFontAttributeName: label.font, NSForegroundColorAttributeName: label.textColor}];
    for (NSString *w in words) {
        NSRange from = NSMakeRange(0, s.length), hit;
        NSString *bare = [w hasPrefix:@"@"] ? [w substringFromIndex:1] : w;
        while ((hit = [s.string rangeOfString:bare options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch range:from]).length) {
            [s addAttributes:@{NSForegroundColorAttributeName: sovBlue(), NSFontAttributeName: [UIFont systemFontOfSize:label.font.pointSize weight:UIFontWeightSemibold]} range:hit];
            from = NSMakeRange(NSMaxRange(hit), s.length - NSMaxRange(hit));
        }
    }
    label.attributedText = s;
}
@end

// Entries under a heading per day. Shared by the two lists.
@interface SovJournalDay : NSObject
@property (nonatomic, assign) NSInteger day;
@property (nonatomic, strong) NSMutableArray<SovJournalEntry *> *entries;
@property (nonatomic, readonly) NSString *title;
@end
@implementation SovJournalDay
- (NSString *)title {
    NSInteger today = sovDay([NSDate date], NULL);
    if (self.day == today) return @"Today";
    if (self.day == sovDayPlus(today, -1)) return @"Yesterday";
    return sovFormat(sovDate(self.day), self.day / 10000 == today / 10000 ? @"EEEEdMMMM" : @"EEEEdMMMMyyyy");
}
+ (void)add:(NSArray<SovJournalEntry *> *)entries to:(NSMutableArray<SovJournalDay *> *)days {
    for (SovJournalEntry *e in entries) {
        NSInteger day = sovDay(e.date, NULL);
        if (days.lastObject.day != day) {
            SovJournalDay *d = [SovJournalDay new];
            d.day = day;
            d.entries = [NSMutableArray array];
            [days addObject:d];
        }
        [days.lastObject.entries addObject:e];
    }
}
@end

// Shown behind an empty list.
static UIView *sovEmpty(NSString *symbol, NSString *title, NSString *text, NSString *button, void (^tap)(void)) {
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleLargeTitle]]];
    icon.tintColor = UIColor.tertiaryLabelColor;
    UILabel *a = sovLabel(title, UIFontTextStyleHeadline, UIColor.labelColor, NO), *b = sovLabel(text, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, NO);
    a.textAlignment = b.textAlignment = NSTextAlignmentCenter;
    UIStackView *stack = sovStack(UILayoutConstraintAxisVertical, 8, @[icon, a, b]);
    stack.alignment = UIStackViewAlignmentCenter;
    if (button) {
        UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:button image:nil identifier:nil handler:^(UIAction *x) { tap(); }]];
        go.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [go.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [stack addArrangedSubview:go];
    }
    UIView *box = [UIView new];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:box.safeAreaLayoutGuide.centerYAnchor constant:-40],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:box.widthAnchor constant:-64],
    ]];
    return box;
}

UIView *sovJournalEmpty(NSString *symbol, NSString *title, NSString *text) { return sovEmpty(symbol, title, text, nil, nil); }

#pragma mark - Find a video

@interface SovJournalFind () <UISearchResultsUpdating>
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) NSMutableArray<SovJournalDay *> *days;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) BOOL ended, asking;
@end

@implementation SovJournalFind

+ (void)presentFrom:(UIViewController *)from search:(NSString *)text {
    SovJournalFind *f = [SovJournalFind new];
    f.text = text;
    sovSheet(f, from);
}

- (instancetype)init { return [super initWithStyle:UITableViewStylePlain]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Find a video";
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.hidesNavigationBarDuringPresentation = NO;
    self.search.searchBar.placeholder = [SovereignSpoken isOn] ? @"Words, @creator, #hashtag or sound" : @"Caption, @creator, #hashtag or sound";
    self.search.searchBar.smartQuotesType = UITextSmartQuotesTypeNo;   // don't, as it is written
    self.search.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.search.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.search.searchBar.text = self.text;
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    [self.tableView registerClass:SovJournalCell.class forCellReuseIdentifier:@"v"];
    [SovereignJournal.shared checkpoint];
    [self p_load:YES];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *text = sc.searchBar.text ?: @"";
    if ([text isEqualToString:self.text ?: @""]) return;
    self.text = text;
    [self p_load:YES];
}

- (void)p_load:(BOOL)fresh {
    if (!fresh && (self.ended || self.asking)) return;
    self.asking = YES;
    __weak SovJournalFind *weak = self;
    [SovereignJournal.shared find:self.text before:fresh ? nil : self.days.lastObject.entries.lastObject.date then:^(NSArray<SovJournalEntry *> *found) {
        SovJournalFind *me = weak;
        if (!me) return;
        me.asking = NO;
        me.ended = found.count < kPage;
        if (fresh || !me.days) me.days = [NSMutableArray array];
        [SovJournalDay add:found to:me.days];
        [me.tableView reloadData];
        if (fresh) me.tableView.contentOffset = CGPointMake(0, -me.tableView.adjustedContentInset.top);
        [me p_showEmpty];
    }];
}

- (void)p_showEmpty {
    if (self.days.count) { self.tableView.backgroundView = nil; self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine; return; }
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    __weak SovJournalFind *weak = self;
    if (self.text.length) {
        self.tableView.backgroundView = sovEmpty(@"magnifyingglass", @"No videos found", [NSString stringWithFormat:@"Nothing you\u2019ve seen matches \"%@\".", self.text], nil, nil);
    } else if (![SovereignJournal isOn]) {
        self.tableView.backgroundView = sovEmpty(@"eye.slash", @"History is off", @"Turn this on to search the videos you\u2019ve seen.", @"Remember videos", ^{
            [NSUserDefaults.standardUserDefaults setBool:YES forKey:kOn];
            [weak p_showEmpty];
        });
    } else {
        self.tableView.backgroundView = sovEmpty(@"film.stack", @"Nothing here yet", @"Every video you watch from now on shows up here. Your history stays on your phone.", nil, nil);
    }
}

- (SovJournalEntry *)p_at:(NSIndexPath *)p {
    if (p.section >= (NSInteger)self.days.count || p.row >= (NSInteger)self.days[p.section].entries.count) return nil;
    return self.days[p.section].entries[p.row];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.days.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.days[s].entries.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.days[s].title; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovJournalCell *c = [t dequeueReusableCellWithIdentifier:@"v" forIndexPath:p];
    [c show:[self p_at:p] blocked:NO words:[SovereignJournal wordsIn:self.text ?: @""]];
    return c;
}

- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p {
    if (p.section == (NSInteger)self.days.count - 1 && p.row > (NSInteger)self.days[p.section].entries.count - 12) [self p_load:NO];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    SovJournalEntry *e = [self p_at:p];
    if (e) [SovJournalKeeper open:e from:self];
}

- (void)p_forget:(SovJournalEntry *)e {
    [SovereignJournal.shared forget:e];
    for (NSUInteger s = 0; s < self.days.count; s++) {
        NSUInteger r = [self.days[s].entries indexOfObjectIdenticalTo:e];
        if (r == NSNotFound) continue;
        [self.days[s].entries removeObjectAtIndex:r];
        if (self.days[s].entries.count) {
            [self.tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:r inSection:s]] withRowAnimation:UITableViewRowAnimationAutomatic];
        } else {
            [self.days removeObjectAtIndex:s];
            [self.tableView deleteSections:[NSIndexSet indexSetWithIndex:s] withRowAnimation:UITableViewRowAnimationAutomatic];
        }
        break;
    }
    [self p_showEmpty];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)p {
    SovJournalEntry *e = [self p_at:p];
    if (!e) return nil;
    return [UISwipeActionsConfiguration configurationWithActions:@[[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Forget" handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [self p_forget:e];
        done(YES);
    }]]];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)t contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)p point:(CGPoint)at {
    SovJournalEntry *e = [self p_at:p];
    if (!e) return nil;
    __weak SovJournalFind *weak = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        NSMutableArray *items = [NSMutableArray array];
        [items addObject:[UIAction actionWithTitle:@"Play in TikTok" image:[UIImage systemImageNamed:@"play"] identifier:nil handler:^(UIAction *a) { [SovJournalKeeper open:e from:weak]; }]];
        if (e.said) [items addObject:[UIAction actionWithTitle:@"What was said" image:[UIImage systemImageNamed:@"captions.bubble"] identifier:nil handler:^(UIAction *a) { [SovSaidScreen presentFrom:weak item:e.item]; }]];
        if (e.handle) [items addObject:[UIAction actionWithTitle:[@"All from @" stringByAppendingString:e.handle] image:[UIImage systemImageNamed:@"magnifyingglass"] identifier:nil handler:^(UIAction *a) {
            weak.text = weak.search.searchBar.text = [@"@" stringByAppendingString:e.handle];
            [weak p_load:YES];
        }]];
        if (e.uid) [items addObject:[UIAction actionWithTitle:@"Open profile" image:[UIImage systemImageNamed:@"person.crop.circle"] identifier:nil handler:^(UIAction *a) { [SovJournalKeeper openCreator:e from:weak]; }]];
        [items addObject:[UIAction actionWithTitle:@"Copy link" image:[UIImage systemImageNamed:@"link"] identifier:nil handler:^(UIAction *a) { UIPasteboard.generalPasteboard.string = e.link; }]];
        UIAction *forget = [UIAction actionWithTitle:@"Forget" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *a) { [weak p_forget:e]; }];
        forget.attributes = UIMenuElementAttributesDestructive;
        [items addObject:forget];
        return [UIMenu menuWithTitle:@"" children:items];
    }];
}
@end

#pragma mark - Blocked

@interface SovJournalBlocked ()
@property (nonatomic, strong) NSMutableArray<SovJournalDay *> *days;
@property (nonatomic, assign) BOOL ended, asking;
@property (nonatomic, assign) NSInteger round;
@end

@implementation SovJournalBlocked

+ (void)presentFrom:(UIViewController *)from { sovSheet([SovJournalBlocked new], from); }

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _kind = -1;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    [self.tableView registerClass:SovJournalCell.class forCellReuseIdentifier:@"v"];
    [self p_filter];
}

- (void)p_filter {
    self.title = self.kind < 0 ? @"Blocked" : sovKindName(self.kind);
    __weak SovJournalBlocked *weak = self;
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger k = -1; k < SovKindCount; k++) {
        UIAction *a = [UIAction actionWithTitle:k < 0 ? @"Everything" : sovKindName(k) image:[UIImage systemImageNamed:k < 0 ? @"tray.full" : sovKindSymbol(k)] identifier:nil handler:^(UIAction *x) {
            weak.kind = k;
            [weak p_filter];
        }];
        a.state = k == self.kind ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:a];
    }
    UIBarButtonItem *filter = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:self.kind < 0 ? @"line.3.horizontal.decrease.circle" : @"line.3.horizontal.decrease.circle.fill"]
                                                                menu:[UIMenu menuWithTitle:@"" children:items]];
    filter.accessibilityLabel = @"Filter by reason";
    UIBarButtonItem *done = nil;
    for (UIBarButtonItem *b in self.navigationItem.rightBarButtonItems) if (!b.menu) done = b;
    self.navigationItem.rightBarButtonItems = done ? @[done, filter] : @[filter];
    [self p_load:YES];
}

- (void)p_load:(BOOL)fresh {
    if (!fresh && (self.ended || self.asking)) return;
    self.asking = YES;
    NSInteger round = fresh ? ++self.round : self.round;
    __weak SovJournalBlocked *weak = self;
    [SovereignJournal.shared blockedOfKind:self.kind before:fresh ? nil : self.days.lastObject.entries.lastObject.date then:^(NSArray<SovJournalEntry *> *found) {
        SovJournalBlocked *me = weak;
        if (!me || me.round != round) return;
        me.asking = NO;
        me.ended = found.count < kPage;
        if (fresh || !me.days) me.days = [NSMutableArray array];
        [SovJournalDay add:found to:me.days];
        me.tableView.separatorStyle = me.days.count ? UITableViewCellSeparatorStyleSingleLine : UITableViewCellSeparatorStyleNone;
        me.tableView.backgroundView = me.days.count ? nil : ![SovereignJournal isOn]
            ? sovEmpty(@"eye.slash", @"History is off", @"Turn on \"Remember videos\" in Sovereign settings to keep this list.", nil, nil)
            : sovEmpty(@"checkmark.circle", @"No videos blocked yet", @"Ads and anything else Sovereign blocks show up here, with the reason.", nil, nil);
        [me.tableView reloadData];
    }];
}

- (SovJournalEntry *)p_at:(NSIndexPath *)p {
    if (p.section >= (NSInteger)self.days.count || p.row >= (NSInteger)self.days[p.section].entries.count) return nil;
    return self.days[p.section].entries[p.row];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.days.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.days[s].entries.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.days[s].title; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovJournalCell *c = [t dequeueReusableCellWithIdentifier:@"v" forIndexPath:p];
    [c show:[self p_at:p] blocked:YES words:nil];
    return c;
}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p {
    if (p.section == (NSInteger)self.days.count - 1 && p.row > (NSInteger)self.days[p.section].entries.count - 12) [self p_load:NO];
}

// The switches that would block this video right now, in the verdict's order.
+ (NSArray<NSArray<NSString *> *> *)switchesFor:(SovJournalEntry *)e {
    NSMutableArray *on = [NSMutableArray array];
    void (^add)(SovSignal, NSString *, NSString *) = ^(SovSignal s, NSString *key, NSString *what) {
        if ((e.signals & s) && [SovereignManager on:key]) [on addObject:@[key, what]];
    };
    add(SovSignalAd | SovSignalSoftAd, @"sov_ads", @"ads");
    add(SovSignalPseudoAd | SovSignalDisclosed, @"sov_dropDisguised", @"disguised ads");
    add(SovSignalShop, @"sov_skipShopVideos", @"Shop videos");
    add(SovSignalLiveShop, @"sov_dropLiveShop", @"LIVE shopping");
    add(SovSignalPromoText, @"sov_dropPromoText", @"sales pitches");
    return on;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    SovJournalEntry *e = [self p_at:p];
    if (!e) return;
    BOOL yours = e.kind == SovKindRule || e.kind == SovKindFilter || e.kind == SovKindCopy;
    NSString *why = yours ? e.rule ?: @"One of your rules" : [e.reasons componentsJoinedByString:@"\n"];
    UIAlertController *a = sovChoices(yours ? @"You blocked this" : @"Why it was blocked", why, [t cellForRowAtIndexPath:p] ?: t);
    [a addAction:[UIAlertAction actionWithTitle:@"Watch this video anyway" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [SovJournalKeeper open:e from:self]; }]];
    if (e.kind == SovKindRule) [a addAction:[UIAlertAction actionWithTitle:@"Change your rules" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [SovereignRulesUI showRulesFrom:self];
    }]];
    if (e.kind == SovKindFilter || e.kind == SovKindCopy) [a addAction:[UIAlertAction actionWithTitle:@"Open feed settings" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self.navigationController pushViewController:[[SovHomeAskScreen alloc] initWithPage:@"Your feed"] animated:YES];
    }]];
    if (!yours) for (NSArray<NSString *> *s in [SovJournalBlocked switchesFor:e]) {
        [a addAction:[UIAlertAction actionWithTitle:[@"Stop blocking " stringByAppendingString:s[1]] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
            [NSUserDefaults.standardUserDefaults setBool:NO forKey:s[0]];
            NSString *what = [[s[1] substringToIndex:1].uppercaseString stringByAppendingString:[s[1] substringFromIndex:1]];
            sovJournalToast([what stringByAppendingString:@" will show up in your feed again."], self.navigationController.view ?: self.view, ^{
                [NSUserDefaults.standardUserDefaults setBool:YES forKey:s[0]];
            });
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - Charts

// What VoiceOver touches: one per bar.
@interface SovJournalBar : UIAccessibilityElement
@property (nonatomic, copy) void (^tap)(void);
@end
@implementation SovJournalBar
- (BOOL)accessibilityActivate { if (self.tap) self.tap(); return self.tap != nil; }
@end

// Columns over time, one measure. Tap or drag to pick one.
@interface SovJournalBars : UIControl
@property (nonatomic, copy) NSArray<NSNumber *> *values;      // seconds
@property (nonatomic, copy) NSArray<NSString *> *labels;      // under the bars, "" to leave one out
@property (nonatomic, copy) NSArray<NSString *> *names;       // for VoiceOver: "Tuesday 23 December"
@property (nonatomic, assign) NSInteger picked;               // -1: none
@property (nonatomic, assign) BOOL still;                     // cannot be picked
@property (nonatomic, copy) void (^onPick)(NSInteger);
@end

@implementation SovJournalBars {
    NSInteger _first;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _picked = -1;
        [self.heightAnchor constraintEqualToConstant:168].active = YES;
        [self setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self setNeedsDisplay]; }

- (UIFont *)p_font { return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2] scaledFontForFont:[UIFont systemFontOfSize:11] maximumPointSize:15]; }
// As much room at the right as the two times there need: "1h 30m" is wider than "3h".
- (CGRect)p_plot {
    CGFloat most = 33;
    for (int i = 1; i <= 2; i++) most = MAX(most, ceil([sovDuration([self p_top] * i / 2) sizeWithAttributes:@{NSFontAttributeName: [self p_font]}].width));
    return CGRectMake(0, 8, self.bounds.size.width - 5 - most, self.bounds.size.height - 8 - 22);
}

// The top of the scale: the first round time above the tallest bar.
- (double)p_top {
    double max = [[self.values valueForKeyPath:@"@max.doubleValue"] doubleValue];
    for (NSNumber *m in @[@2, @4, @10, @20, @30, @60, @120, @180, @240, @360, @480, @720, @1440]) if (max <= m.doubleValue * 60) return m.doubleValue * 60;
    return ceil(max / 36000) * 36000;
}

- (void)setValues:(NSArray<NSNumber *> *)v { _values = [v copy]; self.accessibilityElements = nil; [self setNeedsDisplay]; [self setNeedsLayout]; }
- (void)setPicked:(NSInteger)p { _picked = p; [self setNeedsDisplay]; [self setNeedsLayout]; }

- (void)drawRect:(CGRect)r {
    CGRect plot = [self p_plot];
    double top = [self p_top];
    NSDictionary *ink = @{NSFontAttributeName: [self p_font], NSForegroundColorAttributeName: UIColor.secondaryLabelColor};
    for (int i = 0; i <= 2; i++) {
        CGFloat y = round(CGRectGetMinY(plot) + plot.size.height * i / 2.0);
        [i == 2 ? UIColor.separatorColor : [UIColor.separatorColor colorWithAlphaComponent:0.25] setFill];
        UIRectFill(CGRectMake(0, y, plot.size.width, 1.0 / UIScreen.mainScreen.scale));
        if (i < 2) [sovDuration(top * (2 - i) / 2) drawAtPoint:CGPointMake(plot.size.width + 5, y - 7) withAttributes:ink];
    }
    NSUInteger n = self.values.count;
    if (!n) return;
    CGFloat slot = plot.size.width / n, width = MIN(24, floor(slot * 0.66));
    for (NSUInteger i = 0; i < n; i++) {
        double v = self.values[i].doubleValue;
        CGFloat x = slot * i + (slot - width) / 2;
        if (v > 0) {
            CGFloat h = MAX(2, plot.size.height * v / top), round = MIN(4, MIN(h, width / 2));
            UIColor *c = self.picked < 0 || self.picked == (NSInteger)i ? sovBlue() : [sovBlue() colorWithAlphaComponent:0.35];
            [c setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, CGRectGetMaxY(plot) - h, width, h) byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight
                                         cornerRadii:CGSizeMake(round, round)] fill];
        }
        NSString *label = i < self.labels.count ? self.labels[i] : @"";
        if (!label.length) continue;
        BOOL on = self.picked == (NSInteger)i;
        NSDictionary *a = on ? @{NSFontAttributeName: [UIFont systemFontOfSize:[self p_font].pointSize weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.labelColor} : ink;
        CGFloat w = [label sizeWithAttributes:a].width;
        [label drawAtPoint:CGPointMake(MAX(0, MIN(slot * i + (slot - w) / 2, self.bounds.size.width - w)), CGRectGetMaxY(plot) + 6) withAttributes:a];
    }
}

- (NSInteger)p_index:(UITouch *)t {
    NSInteger n = self.values.count;
    CGFloat w = [self p_plot].size.width;
    return n && w > 0 ? MAX(0, MIN(n - 1, (NSInteger)([t locationInView:self].x / (w / n)))) : -1;
}
- (void)p_pick:(NSInteger)i {
    if (self.still || i == self.picked) return;
    self.picked = i;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onPick) self.onPick(i);
}
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    if (self.still) return NO;
    _first = self.picked;
    [self p_pick:[self p_index:t]];
    return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e { [self p_pick:[self p_index:t]]; return YES; }
- (void)endTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    // A second tap on the same bar goes back to the whole stretch.
    if (t && _first == self.picked && [self p_index:t] == _first) [self p_pick:-1];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self];
    return self.still || fabs(v.y) > fabs(v.x);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat slot = [self p_plot].size.width / MAX(1, self.values.count);
    NSMutableArray *all = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.values.count && i < self.names.count; i++) {
        SovJournalBar *b = [[SovJournalBar alloc] initWithAccessibilityContainer:self];
        b.accessibilityLabel = self.names[i];
        b.accessibilityValue = self.values[i].doubleValue > 0 ? sovTimeSpoken(self.values[i].doubleValue) : @"Nothing";
        b.accessibilityTraits = self.still ? UIAccessibilityTraitStaticText : UIAccessibilityTraitButton | (self.picked == (NSInteger)i ? UIAccessibilityTraitSelected : 0);
        b.accessibilityFrameInContainerSpace = CGRectMake(slot * i, 0, slot, self.bounds.size.height);
        __weak SovJournalBars *weak = self;
        b.tap = ^{ [weak p_pick:weak.picked == (NSInteger)i ? -1 : (NSInteger)i]; };
        [all addObject:b];
    }
    self.accessibilityElements = all;
}
@end

// One whole, cut into its parts.
@interface SovJournalSplit : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *parts;
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@end
@implementation SovJournalSplit
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        [self.heightAnchor constraintEqualToConstant:16].active = YES;
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)r {
    double sum = [[self.parts valueForKeyPath:@"@sum.doubleValue"] doubleValue];
    if (sum <= 0) return;
    [[UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:4] addClip];
    NSInteger shown = 0;
    for (NSNumber *n in self.parts) shown += n.doubleValue > 0;
    CGFloat room = self.bounds.size.width - 2 * (shown - 1) - 3 * shown, x = 0;
    for (NSUInteger i = 0; i < self.parts.count; i++) {
        if (self.parts[i].doubleValue <= 0) continue;
        CGFloat w = 3 + room * self.parts[i].doubleValue / sum;   // never too thin to see
        [self.colors[i] setFill];
        UIRectFill(CGRectMake(x, 0, w, self.bounds.size.height));
        x += w + 2;
    }
}
@end

#pragma mark - Stats

@interface SovJournalFeed ()
@property (nonatomic, strong) UIStackView *page, *below;
@property (nonatomic, strong) UIView *time;           // the card with the chart
@property (nonatomic, strong) UISegmentedControl *scale;
@property (nonatomic, strong) UILabel *span, *big, *small;
@property (nonatomic, strong) UIButton *back, *forward;
@property (nonatomic, strong) SovJournalBars *bars;
@property (nonatomic, assign) NSInteger pages, first, last, start, round;   // start: the first day remembered
@end

@implementation SovJournalFeed

+ (void)presentFrom:(UIViewController *)from { sovSheet([SovJournalFeed new], from); }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Stats";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[self p_menu]];
    self.navigationItem.leftBarButtonItem.accessibilityLabel = @"History options";
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;

    __weak SovJournalFeed *weak = self;
    self.scale = [[UISegmentedControl alloc] initWithItems:@[@"By day", @"By week"]];
    self.scale.selectedSegmentIndex = 0;
    [self.scale addAction:[UIAction actionWithHandler:^(UIAction *a) { weak.pages = 0; [weak p_turn]; }] forControlEvents:UIControlEventValueChanged];

    UIButton *(^arrow)(NSString *, NSString *, NSInteger) = ^(NSString *symbol, NSString *say, NSInteger by) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *a) {
            weak.pages += by;
            [weak p_turn];
        }]];
        b.accessibilityLabel = say;
        [b.widthAnchor constraintEqualToConstant:44].active = YES;
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        return b;
    };
    self.back = arrow(@"chevron.left", @"Earlier", 1);
    self.forward = arrow(@"chevron.right", @"Later", -1);
    self.span = sovLabel(@"", UIFontTextStyleHeadline, UIColor.labelColor, NO);
    self.span.textAlignment = NSTextAlignmentCenter;
    UIStackView *turn = sovStack(UILayoutConstraintAxisHorizontal, 0, @[self.back, self.span, self.forward]);
    turn.alignment = UIStackViewAlignmentCenter;

    self.big = sovLabel(@" ", UIFontTextStyleLargeTitle, UIColor.labelColor, YES);
    self.small = sovLabel(@" ", UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, NO);
    self.bars = [SovJournalBars new];
    self.bars.onPick = ^(NSInteger i) { [weak p_show]; };
    UIStackView *head = sovStack(UILayoutConstraintAxisVertical, 2, @[turn, self.big, self.small, self.bars]);
    [head setCustomSpacing:14 afterView:self.small];

    self.below = sovStack(UILayoutConstraintAxisVertical, 16, @[]);
    self.time = [self p_card:head];
    self.scale.hidden = self.time.hidden = YES;   // until it is known that there is something to show
    self.page = sovStack(UILayoutConstraintAxisVertical, 16, @[self.scale, self.time, self.below]);
    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = YES;
    sovPin(scroll, self.view, UIEdgeInsetsZero);
    self.page.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:self.page];
    NSLayoutConstraint *wide = [self.page.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32];
    wide.priority = 999;   // gives way only to the limit for wide screens
    [NSLayoutConstraint activateConstraints:@[
        [self.page.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12],
        [self.page.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [self.page.centerXAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.centerXAnchor],
        [self.page.leadingAnchor constraintGreaterThanOrEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [self.page.widthAnchor constraintLessThanOrEqualToConstant:640],
        wide,
    ]];
    [self p_restart];
}

- (void)p_restart {
    __weak SovJournalFeed *weak = self;
    [SovereignJournal.shared checkpoint];
    [SovereignJournal.shared firstDay:^(NSDate *date) {
        weak.start = date ? sovDay(date, NULL) : 0;
        weak.pages = 0;
        [weak p_turn];
    }];
}

- (UIMenu *)p_menu {
    __weak SovJournalFeed *weak = self;
    UIAction *(^item)(NSString *, NSString *, void (^)(void)) = ^(NSString *title, NSString *symbol, void (^go)(void)) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *a) { go(); }];
    };
    UIAction *erase = item(@"Erase my whole history", @"trash", ^{ [SovJournalKeeper eraseFrom:weak then:^{ [weak p_restart]; }]; });
    erase.attributes = UIMenuElementAttributesDestructive;
    return [UIMenu menuWithTitle:@"" children:@[
        item(@"Find a video", @"magnifyingglass", ^{ [weak p_find:nil]; }),
        item(@"Keep history for", @"clock.arrow.circlepath", ^{ [SovJournalKeeper chooseRetentionFrom:weak]; }),
        item(@"Export as JSON", @"square.and.arrow.up", ^{ [SovJournalKeeper exportFrom:weak]; }),
        erase]];
}

- (void)p_find:(NSString *)text {
    SovJournalFind *f = [SovJournalFind new];
    f.text = text;
    [self.navigationController pushViewController:f animated:YES];
}

- (UIView *)p_card:(UIView *)inside {
    UIView *card = [UIView new];
    card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    card.layer.cornerRadius = 12;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    sovPin(inside, card, UIEdgeInsetsMake(12, 16, 14, 16));
    return card;
}

// Moves to another seven days, or another eight weeks. Days end with today, so
// the screen is never nearly empty on the first day of a week.
- (void)p_turn {
    BOOL weeks = self.scale.selectedSegmentIndex == 1;
    NSInteger today = sovDay([NSDate date], NULL), this = sovWeekStart(today), count = weeks ? 8 : 7;
    self.first = weeks ? sovDayPlus(this, -7 * (8 * self.pages + 7)) : sovDayPlus(today, -7 * self.pages - 6);
    self.last = sovDayPlus(self.first, weeks ? 55 : 6);
    self.forward.enabled = self.pages > 0;
    self.back.enabled = self.start && self.start < self.first;
    NSInteger from = self.first, round = ++self.round;
    __weak SovJournalFeed *weak = self;
    [SovereignJournal.shared daysFrom:self.first to:self.last then:^(NSDictionary<NSNumber *, NSNumber *> *days) {
        SovJournalFeed *me = weak;
        if (!me || me.round != round) return;
        NSMutableArray *values = [NSMutableArray array], *labels = [NSMutableArray array], *names = [NSMutableArray array];
        for (NSInteger i = 0; i < count; i++) {
            NSInteger day = sovDayPlus(from, weeks ? 7 * i : i);
            double sum = 0;
            for (NSInteger k = 0; k < (weeks ? 7 : 1); k++) sum += days[@(sovDayPlus(day, k))].doubleValue;
            NSDate *date = sovDate(day);
            [values addObject:@(sum)];
            [labels addObject:sovFormat(date, weeks ? @"dMMM" : @"EEE")];
            [names addObject:weeks ? [@"Week of " stringByAppendingString:sovFormat(date, @"dMMMM")] : sovFormat(date, @"EEEEdMMMM")];
        }
        if (weeks) for (NSUInteger i = 0; i < labels.count; i += 2) labels[i] = @"";   // no room for all eight
        me.bars.labels = labels;
        me.bars.names = names;
        me.bars.picked = -1;
        me.bars.values = values;
        [me p_show];
    }];
}

// Fills in everything below for the bar that is picked, or for all of them.
- (void)p_show {
    BOOL weeks = self.scale.selectedSegmentIndex == 1;
    NSInteger pick = self.bars.picked, today = sovDay([NSDate date], NULL);
    NSInteger from = pick < 0 ? self.first : sovDayPlus(self.first, weeks ? 7 * pick : pick);
    NSInteger to = pick < 0 ? self.last : weeks ? sovDayPlus(from, 6) : from;
    if (pick >= 0) self.span.text = self.bars.names[pick];
    else if (self.pages == 0) self.span.text = weeks ? @"Last 8 weeks" : @"Last 7 days";
    else self.span.text = [NSString stringWithFormat:@"%@ to %@", sovFormat(sovDate(from), @"dMMM"), sovFormat(sovDate(to), @"dMMM")];

    // Averages only over days that have happened and were remembered.
    NSInteger a = MAX(from, self.start), b = MIN(to, today), counted = 0;
    if (self.start && a <= b) counted = [sovCalendar() components:NSCalendarUnitDay fromDate:sovDate(a) toDate:sovDate(b) options:0].day + 1;
    NSInteger round = ++self.round;
    __weak SovJournalFeed *weak = self;
    [SovereignJournal.shared statsFrom:from to:to then:^(SovJournalStats *s) {
        if (weak.round == round) [weak p_fill:s days:counted from:from to:to];
    }];
}

- (UIView *)p_figure:(NSString *)value name:(NSString *)name {
    UIStackView *s = sovStack(UILayoutConstraintAxisVertical, 1, @[sovLabel(value, UIFontTextStyleTitle3, UIColor.labelColor, YES), sovLabel(name, UIFontTextStyleFootnote, UIColor.secondaryLabelColor, NO)]);
    s.isAccessibilityElement = YES;
    s.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", name, value];
    return s;
}

- (UIView *)p_card:(NSString *)title note:(NSString *)note rows:(NSArray<UIView *> *)rows {
    UILabel *head = sovLabel(title, UIFontTextStyleHeadline, UIColor.labelColor, NO);
    head.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *s = sovStack(UILayoutConstraintAxisVertical, 0, @[head]);
    [s setCustomSpacing:8 afterView:head];
    if (note) {
        UILabel *n = sovLabel(note, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, NO);
        [s setCustomSpacing:2 afterView:head];
        [s addArrangedSubview:n];
        [s setCustomSpacing:12 afterView:n];
    }
    for (UIView *r in rows) [s addArrangedSubview:r];
    return [self p_card:s];
}

// Name, amount, and a bar when there is something to compare it with.
- (UIView *)p_row:(NSString *)name value:(NSString *)value symbol:(NSString *)symbol color:(UIColor *)color share:(double)share tap:(void (^)(void))tap {
    UILabel *l = sovLabel(name, UIFontTextStyleBody, UIColor.labelColor, NO), *v = sovLabel(value, UIFontTextStyleBody, UIColor.secondaryLabelColor, NO);
    [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *line = sovStack(UILayoutConstraintAxisHorizontal, 8, @[l, v]);
    line.alignment = UIStackViewAlignmentCenter;
    if (symbol) {
        UIImageView *i = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody]]];
        i.tintColor = color ?: UIColor.secondaryLabelColor;
        i.contentMode = UIViewContentModeCenter;
        [i.widthAnchor constraintGreaterThanOrEqualToConstant:34].active = YES;
        [i setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [line insertArrangedSubview:i atIndex:0];
    }
    if (tap) {
        UIImageView *c = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote scale:UIImageSymbolScaleSmall]]];
        c.tintColor = UIColor.tertiaryLabelColor;
        [c setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [line addArrangedSubview:c];
    }
    UIStackView *all = sovStack(UILayoutConstraintAxisVertical, 5, @[line]);
    if (share >= 0) {
        UIView *track = [UIView new], *fill = [UIView new];
        fill.backgroundColor = sovBlue();
        fill.layer.cornerRadius = track.layer.cornerRadius = 2;
        fill.translatesAutoresizingMaskIntoConstraints = NO;
        [track addSubview:fill];
        [NSLayoutConstraint activateConstraints:@[
            [track.heightAnchor constraintEqualToConstant:4], [fill.heightAnchor constraintEqualToConstant:4],
            [fill.leadingAnchor constraintEqualToAnchor:track.leadingAnchor], [fill.topAnchor constraintEqualToAnchor:track.topAnchor],
            [fill.widthAnchor constraintEqualToAnchor:track.widthAnchor multiplier:MAX(0.01, MIN(1, share))],
        ]];
        [all addArrangedSubview:track];
    }
    all.userInteractionEnabled = NO;
    UIControl *box = [UIControl new];
    sovPin(all, box, UIEdgeInsetsMake(share >= 0 ? 7 : 9, 0, share >= 0 ? 7 : 9, 0));
    [box.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    if (tap) [box addAction:[UIAction actionWithHandler:^(UIAction *a) { tap(); }] forControlEvents:UIControlEventTouchUpInside];
    box.isAccessibilityElement = YES;
    box.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", name, value];
    box.accessibilityTraits = tap ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    return box;
}

- (UIView *)p_key:(UIColor *)color name:(NSString *)name value:(NSString *)value {
    UIView *dot = [UIView new];
    dot.backgroundColor = color;
    dot.layer.cornerRadius = 3;
    [dot.widthAnchor constraintEqualToConstant:12].active = YES;
    [dot.heightAnchor constraintEqualToConstant:12].active = YES;
    UILabel *v = sovLabel(value, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, NO);
    [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *s = sovStack(UILayoutConstraintAxisHorizontal, 8, @[dot, sovLabel(name, UIFontTextStyleSubheadline, UIColor.labelColor, NO), v]);
    s.alignment = UIStackViewAlignmentCenter;
    s.isAccessibilityElement = YES;
    s.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", name, value];
    return s;
}

- (void)p_fill:(SovJournalStats *)s days:(NSInteger)days from:(NSInteger)from to:(NSInteger)to {
    __weak SovJournalFeed *weak = self;
    self.big.text = sovDuration(s.seconds);
    self.big.accessibilityLabel = [sovTimeSpoken(s.seconds) stringByAppendingString:@" on videos"];
    self.small.text = days > 1 ? [NSString stringWithFormat:@"on videos, %@ a day", sovDuration(s.seconds / days)] : @"on videos";
    for (UIView *v in self.below.arrangedSubviews) [v removeFromSuperview];

    self.scale.hidden = self.time.hidden = !self.start;
    if (!self.start) {
        UIView *none = sovEmpty(@"chart.bar", @"Nothing here yet", [SovereignJournal isOn] ? @"Watch a few videos, then come back here. Your stats stay on your phone."
                                                                                           : @"Turn on \"Remember videos\" in Sovereign settings to see what your feed is made of.", nil, nil);
        [none.heightAnchor constraintEqualToConstant:420].active = YES;
        [self.below addArrangedSubview:none];
        return;
    }

    UIView *far = [SovFarCard cardFor:s.moves seconds:s.seconds tap:^{ [weak.navigationController pushViewController:[SovFarScreen new] animated:YES]; }];
    if (far) [self.below addArrangedSubview:far];

    if ([SovereignPortrait isOn]) [self.below addArrangedSubview:[self p_card:[self p_row:@"What TikTok thinks of you" value:@"" symbol:@"person.crop.square" color:sovPink() share:-1 tap:^{
        [weak.navigationController pushViewController:[SovPortraitScreen new] animated:YES];
    }]]];

    UIStackView *figures = sovStack(UILayoutConstraintAxisHorizontal, 12, @[
        [self p_figure:sovCount(s.videos) name:s.videos == 1 ? @"video seen" : @"videos seen"],
        [self p_figure:sovDuration(s.videos ? s.seconds / s.videos : 0) name:@"on each"],
        [self p_figure:sovPercent(s.skipped, s.videos) name:@"left within 3 seconds"]]);
    figures.distribution = UIStackViewDistributionFillEqually;
    figures.alignment = UIStackViewAlignmentTop;
    if (UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) figures.axis = UILayoutConstraintAxisVertical;
    [self.below addArrangedSubview:[self p_card:figures]];

    if (s.arrived) {
        NSInteger rest = s.arrived - s.commercial - s.boosted;
        // The last share is what the first two leave of 100, so the three add up.
        long left = 100 - lround(100.0 * s.commercial / s.arrived) - lround(100.0 * s.boosted / s.arrived);
        SovJournalSplit *split = [SovJournalSplit new];
        split.parts = @[@(s.commercial), @(s.boosted), @(rest)];
        split.colors = @[sovOrange(), sovPink(), UIColor.systemGray3Color];
        UIStackView *keys = sovStack(UILayoutConstraintAxisVertical, 8, @[split, [self p_key:sovOrange() name:@"Videos selling something" value:sovPercent(s.commercial, s.arrived)]]);
        // TikTok sends its boost record to few accounts, so most people never have one.
        if (s.boosted) [keys addArrangedSubview:[self p_key:sovPink() name:@"Boosted by TikTok" value:sovPercent(s.boosted, s.arrived)]];
        [keys addArrangedSubview:[self p_key:UIColor.systemGray3Color name:@"Everything else" value:[NSString stringWithFormat:@"%ld%%", MAX(0, left)]]];
        [keys setCustomSpacing:12 afterView:split];
        [self.below addArrangedSubview:[self p_card:@"What TikTok sent you" note:[NSString stringWithFormat:@"TikTok sent %@ to For You, counting the ones Sovereign blocked.", sovVideos(s.arrived)] rows:@[keys]]];
    }

    if (s.guessed) {
        NSMutableArray *rows = [NSMutableArray arrayWithObjects:
            [self p_row:@"TikTok expected you to watch for" value:[sovDuration(s.expected / s.guessed) stringByAppendingString:@" on each"] symbol:nil color:nil share:-1 tap:nil],
            [self p_row:@"You watched for" value:[sovDuration(s.stayed / s.guessed) stringByAppendingString:@" on each"] symbol:nil color:nil share:-1 tap:nil],
            [self p_row:@"You watched longer than TikTok expected" value:sovPercent(s.longer, s.guessed) symbol:nil color:nil share:-1 tap:nil], nil];
        // Where it is most wrong, either way: at most three of each.
        NSArray<SovJournalTop *> *t = s.topics;
        for (NSUInteger i = 0; i < t.count; i++) {
            BOOL more = t[i].seconds > t[i].guess;
            if (more ? i >= 3 : i + 3 < t.count) continue;
            [rows addObject:[self p_row:t[i].name value:[NSString stringWithFormat:@"%@, not %@", sovDuration(t[i].seconds / t[i].count), sovDuration(t[i].guess / t[i].count)]
                                 symbol:more ? @"arrow.up.right" : @"arrow.down.right" color:more ? UIColor.systemGreenColor : sovOrange() share:-1 tap:nil]];
        }
        [self.below addArrangedSubview:[self p_card:@"TikTok\u2019s guesses compared to what you did" note:[NSString stringWithFormat:@"For %@ in For You, TikTok guessed how long you\u2019d watch.", sovVideos(s.guessed)] rows:rows]];
    }

    NSMutableArray *kinds = [NSMutableArray array];
    NSInteger most = 1;
    for (int k = 0; k < SovKindCount; k++) most = MAX(most, s->blockedBy[k]);
    for (int k = 0; k < SovKindCount; k++) {
        if (!s->blockedBy[k]) continue;
        [kinds addObject:[self p_row:sovKindName(k) value:sovCount(s->blockedBy[k]) symbol:sovKindSymbol(k) color:sovKindColor(k) share:(double)s->blockedBy[k] / most tap:^{
            SovJournalBlocked *b = [SovJournalBlocked new];
            b.kind = k;
            [weak.navigationController pushViewController:b animated:YES];
        }]];
    }
    [self.below addArrangedSubview:[self p_card:@"Blocked" note:s.blocked ? [NSString stringWithFormat:@"Sovereign blocked %@.", sovVideos(s.blocked)] : @"Sovereign didn\u2019t block any videos during this time." rows:kinds]];

    NSDictionary<NSString *, NSNumber *> *sessions = [SovereignSession.shared sessionsFrom:from to:to];
    NSInteger planned = sessions[@"planned"].integerValue, extra = sessions[@"extra"].integerValue;
    if (planned) {
        NSMutableArray *rows = [NSMutableArray arrayWithObject:[self p_row:@"Stopped scrolling when you planned to" value:[NSString stringWithFormat:@"%ld of %ld", (long)MAX(0, planned - sessions[@"passed"].integerValue), (long)planned] symbol:nil color:nil share:-1 tap:nil]];
        if (extra) [rows addObject:[self p_row:@"Five more minutes" value:extra == 1 ? @"once" : [NSString stringWithFormat:@"%@ times", sovCount(extra)] symbol:nil color:nil share:-1 tap:nil]];
        [self.below addArrangedSubview:[self p_card:@"Sessions" note:nil rows:rows]];
    }

    if (s.seconds > 0) {
        SovJournalBars *hours = [SovJournalBars new];
        NSMutableArray *v = [NSMutableArray array], *l = [NSMutableArray array], *n = [NSMutableArray array];
        for (int h = 0; h < 24; h++) {
            NSString *clock = sovFormat([sovCalendar() dateBySettingHour:h minute:0 second:0 ofDate:sovDate(20260115) options:0], @"j");
            [v addObject:@(s->hours[h])];
            [l addObject:h % 6 == 0 ? clock : @""];
            [n addObject:clock];
        }
        hours.still = YES;
        hours.labels = l; hours.names = n; hours.values = v;
        [self.below addArrangedSubview:[self p_card:@"When you watched" note:nil rows:@[hours]]];
    }

    NSMutableArray *people = [NSMutableArray array], *tags = [NSMutableArray array];
    double longest = MAX(1, s.creators.firstObject.seconds), widest = MAX(1, s.hashtags.firstObject.count);
    for (SovJournalTop *t in s.creators) {
        NSString *name = [@"@" stringByAppendingString:t.name];
        [people addObject:[self p_row:name value:sovDuration(t.seconds) symbol:nil color:nil share:t.seconds / longest tap:^{ [weak p_find:name]; }]];
    }
    for (SovJournalTop *t in s.hashtags) {
        NSString *name = [@"#" stringByAppendingString:t.name];
        [tags addObject:[self p_row:name value:sovCount(t.count) symbol:nil color:nil share:t.count / widest tap:^{ [weak p_find:name]; }]];
    }
    if (people.count) [self.below addArrangedSubview:[self p_card:@"Most watched creators" note:nil rows:people]];
    if (tags.count) [self.below addArrangedSubview:[self p_card:@"Most seen hashtags" note:@"Sorted by number of videos. #fyp and similar tags aren\u2019t included." rows:tags]];

    UILabel *foot = sovLabel([NSString stringWithFormat:@"Counted since %@. Your stats stay on your phone.", sovFormat(sovDate(self.start), @"dMMMMyyyy")], UIFontTextStyleFootnote, UIColor.secondaryLabelColor, NO);
    foot.textAlignment = NSTextAlignmentCenter;
    [self.below addArrangedSubview:foot];
}
@end
