#import "SovereignMeet.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignFeed.h"
#import "SovereignGlass.h"
#import "SovereignGood.h"
#import "SovereignGray.h"
#import "SovereignGuard.h"
#import "SovereignJournal.h"
#import "SovereignKeep.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignNote.h"
#import "SovereignPoint.h"
#import "SovereignSession.h"
#import "Settings/SovHomeScreen.h"
#import <objc/message.h>

static NSString *const kOn = @"sov_tips";            // the one switch for all of it
static NSString *const kMeet = @"sov_meet";          // ident: @{n: seen, u: not seen, at: when, was: the switch before "Ask me again"}. Gone: settled
static NSString *const kLog = @"sov_meetLog";        // from: the first day. at: the last line. day, today: lines that day. alone: seen and left, in a row.
                                                     // no: refused introductions in a row, week: how often that made a week. until, quiet: silent till then
static const NSTimeInterval kDay = 86400, kApart = 180, kLive = 30, kReads = 1.2, kStays = 7, kSeen = 5, kSays = 12;
static const NSTimeInterval kLong = 45 * 60, kLongTonight = 30 * 60, kSitting = 30 * 60;
// The best of Sovereign, so it does not wait to be found: among the first videos it shows itself and asks.
static NSString *const kIntro = @"Want help putting TikTok down? The longer you scroll, the more the color and sound fade, like this.";
static const NSInteger kIntroAt = 4;
static const NSInteger kBetween = 5, kFirst = 2, kStreak = 4, kPiece = 4;
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static NSNumber *sovDay(NSDate *d) { return @([NSCalendar.currentCalendar startOfDayForDate:d].timeIntervalSince1970); }

// A whole sentence of what SovereignFeed found out.
static NSString *sovMade(NSString *why) {
    if ([why hasPrefix:@"Tagged "]) return [NSString stringWithFormat:@"This video is t%@.", [why substringFromIndex:1]];
    if ([why isEqual:@"Labeled as AI"]) return @"This video is labeled as AI.";
    return [why isEqual:@"Made with AI"] ? @"This video was made with AI." : @"The creator says this video is AI.";
}

#pragma mark - What it can say

@implementation SovQuestion
+ (instancetype)ident:(NSString *)ident key:(NSString *)key values:(NSArray<NSNumber *> *)v here:(BOOL)here text:(NSString *)text yes:(NSString *)yes no:(NSString *)no after:(NSString *)after kept:(NSString *)kept {
    SovQuestion *q = [self new];
    q->_ident = ident; q->_key = key; q->_text = text; q->_yes = yes; q->_no = no; q->_after = after; q->_kept = kept; q->_here = here;
    if (v) { q->_before = v[0].integerValue; q->_on = v[1].integerValue; q->_off = v[2].integerValue; }
    NSArray *look = @{@"live": @[@"dot.radiowaves.left.and.right", [UIColor colorWithRed:1 green:0.23 blue:0.42 alpha:1]],
                      @"lock": @[@"speaker.wave.2.fill", [UIColor colorWithRed:0.20 green:0.60 blue:1 alpha:1]],
                      @"glass": @[@"drop.fill", [UIColor colorWithRed:0.36 green:0.74 blue:0.95 alpha:1]],
                      @"fade": @[@"circle.lefthalf.filled", [UIColor colorWithRed:0.56 green:0.56 blue:0.62 alpha:1]],
                      @"last": @[@"moon.stars.fill", [UIColor colorWithRed:0.38 green:0.36 blue:0.90 alpha:1]],
                      @"photo": @[@"photo.on.rectangle", [UIColor colorWithRed:0.98 green:0.62 blue:0.16 alpha:1]],
                      @"ai": @[@"sparkles", [UIColor colorWithRed:0.66 green:0.38 blue:0.98 alpha:1]],
                      @"loop": @[@"repeat", [UIColor colorWithRed:0.18 green:0.74 blue:0.62 alpha:1]],
                      @"recipe": @[@"fork.knife", [UIColor colorWithRed:0.98 green:0.50 blue:0.20 alpha:1]],
                      @"point": @[@"scope", [UIColor colorWithRed:0.94 green:0.70 blue:0.14 alpha:1]],
                      @"good": @[@"star.fill", [UIColor colorWithRed:0.98 green:0.74 blue:0.18 alpha:1]]}[ident];
    q->_symbol = look[0]; q->_color = look[1];
    return q;
}
+ (NSArray<SovQuestion *> *)all {
    static NSArray *all; static dispatch_once_t once;
    dispatch_once(&once, ^{ all = @[                          // the first that fits is said
        //                                                  open, yes, no
        [self ident:@"live" key:@"sov_noLive" values:@[@0, @1, @0] here:YES text:@"Want to hide LIVEs from your feed?" yes:@"Hide LIVEs" no:@"Keep LIVEs"
              after:@"LIVEs are hidden, except from people you follow." kept:@"You\u2019ll keep seeing LIVEs."],
        [self ident:@"lock" key:@"sov_bg_speaker" values:@[@0, @1, @0] here:NO text:@"The sound stopped because you locked your phone. Want it to keep playing next time?" yes:@"Keep playing" no:@"No, stop it"
              after:@"The sound will keep playing when you lock your phone." kept:nil],
        [self ident:@"glass" key:@"sov_glassBar" values:@[@0, @1, @0] here:NO text:@"Sovereign turned on TikTok\u2019s new glass tab bar. Want to keep it?" yes:@"Keep it" no:@"Switch back"
              after:@"You\u2019re keeping the glass tab bar." kept:@"The old tab bar comes back the next time you open TikTok."],
        [self ident:@"fade" key:@"sov_calm_drain" values:@[@0, @1, @0] here:NO text:@"You\u2019ve been scrolling for %@ minutes. Want TikTok to fade like this the longer you scroll?" yes:@"Turn it on" no:@"No thanks"
              after:@"Your next 50 videos look normal. Then TikTok slowly fades, and after about 100 videos, your feed stops." kept:nil],
        [self ident:@"last" key:nil values:nil here:NO text:@"It\u2019s %@. Want this to be your last video tonight?" yes:@"Last video" no:@"Not yet" after:nil kept:nil],
        [self ident:@"photo" key:@"sov_drop_photos" values:@[@0, @1, @0] here:YES text:@"You keep skipping photo posts. Want to hide them?" yes:@"Hide them" no:@"Keep them"
              after:@"Photo posts are hidden." kept:@"You\u2019ll keep seeing photo posts."],
        [self ident:@"ai" key:@"sov_drop_ai" values:@[@0, @1, @0] here:YES text:@"%@ Want to hide AI videos?" yes:@"Hide AI" no:@"Keep them"
              after:@"AI videos are hidden, if they\u2019re labeled or tagged." kept:@"You\u2019ll keep seeing AI videos."],
        [self ident:@"loop" key:@"sov_moveOn" values:@[@3, @3, @0] here:NO text:@"That video played three times, so TikTok went to the next one. Want it to keep doing that?" yes:@"Yes" no:@"No, keep looping"
              after:@"After three plays, TikTok will go to the next video." kept:@"Videos will keep looping."],
        [self ident:@"recipe" key:nil values:nil here:YES text:@"This video has a recipe with %@\u00A0ingredients. Want to read it?" yes:@"Show recipe" no:@"No thanks" after:nil kept:nil],
        [self ident:@"point" key:nil values:nil here:YES text:@"This is a %@-minute video. Want the short version?" yes:@"Short version" no:@"No thanks" after:nil kept:nil],
        [self ident:@"good" key:nil values:nil here:NO text:@"You\u2019ve skipped %@ videos in a row. Want to see just ten good ones and then stop scrolling?" yes:@"Show me ten" no:@"No thanks" after:nil kept:nil],
    ]; });
    return all;
}
+ (instancetype)named:(NSString *)ident {
    for (SovQuestion *q in self.all) if ([q.ident isEqual:ident]) return q;
    return nil;
}
@end

#pragma mark - When

@implementation SovereignMeet {
    NSTimer *_timer;
    NSString *_item, *_about;                        // on screen, and what the line is about
    SovQuestion *_asking;
    NSDate *_since, *_askedOn, *_lookedAt, *_backAt, *_movedAt;
    NSInteger _videos, _askedAt, _photos;            // since TikTok was opened; and photo posts left in a hurry, in a row
    BOOL _locked, _wasPhoto, _sweeps;                // sweeps: LIVEs that were loaded before the answer
    double _sat;                                     // seconds in this sitting
    NSDictionary *_known; NSString *_factsOf; BOOL _stayed;
    __weak SovCalmLine *_line;
}

+ (instancetype)shared {
    static SovereignMeet *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _askedAt = kFirst - kBetween;
    _clock = ^{ return [NSDate date]; };
    _front = ^UIViewController *{ return [SovereignSession shared].feedInFront; };
    _feed = ^UIViewController *{ return [SovereignMeet p_isFree] ? [SovereignSession shared].feedInFront : nil; };
    __weak SovereignMeet *me = self;
    _say = ^(NSString *text, SovQuestion *q, void (^picked)(NSInteger)) {
        SovereignCalm *calm = [SovereignCalm shared];
        [calm say:text symbol:q.symbol color:q.color buttons:@[q.yes, q.no] for:kSays picked:picked];
        SovereignMeet *m = me; if (m) m->_line = calm.line;
    };
    _up = ^BOOL { SovereignMeet *m = me; return m && m->_line && [SovereignCalm shared].line == m->_line; };
    _hush = ^{ if (me.up()) [[SovereignCalm shared] hush]; };
    _next = ^{
        UIViewController *page = [SovereignSession shared].feedInFront;
        SEL next = NSSelectorFromString(@"scrollToNextVideo");
        if ([page respondsToSelector:next]) ((void (*)(id, SEL))objc_msgSend)(page, next);
    };
    _tell = ^(NSString *text, dispatch_block_t undo) { [[SovereignCalm shared] tell:text undo:undo]; };
    _open = ^(SovQuestion *q, id model) { [SovereignMeet p_open:q with:model]; };
    _facts = ^(id model, NSTimeInterval stay) { return [SovereignMeet factsAbout:model after:stay]; };
    return self;
}

// Nothing over the feed, nobody speaking, and none of the small pills under the tabs either.
+ (BOOL)p_isFree {
    if (![SovereignCalm shared].maySpeak || [SovereignGood on]) return NO;
    UIView *page = [SovereignSession shared].feedInFront.viewIfLoaded;
    if ([page isKindOfClass:UIScrollView.class] && page.superview) page = page.superview;
    for (UIView *v in page.subviews) if (v.alpha > 0.1 && ([v isKindOfClass:SovListenPill.class] || [v isKindOfClass:SovKeepPill.class])) return NO;
    return YES;
}

#pragma mark What is written down

+ (NSDictionary *)p_open { return [ud() dictionaryForKey:kMeet]; }
+ (BOOL)isOpen:(NSString *)ident { return ident && [self p_open][ident] != nil; }
+ (NSDictionary *)p_record:(NSString *)ident { id r = [self p_open][ident]; return [r isKindOfClass:NSDictionary.class] ? r : @{}; }
+ (void)p_note:(NSDictionary *)more about:(NSString *)ident {
    NSMutableDictionary *open = [[self p_open] mutableCopy], *r = [[self p_record:ident] mutableCopy];
    if (!open[ident]) return;
    [r addEntriesFromDictionary:more];
    open[ident] = r;
    [ud() setObject:open forKey:kMeet];
}
+ (void)p_close:(NSString *)ident {
    NSMutableDictionary *open = [[self p_open] mutableCopy];
    if (!open[ident]) return;
    [open removeObjectForKey:ident];
    [ud() setObject:open forKey:kMeet];
}
+ (void)p_openAll:(NSArray<NSString *> *)list {
    NSMutableDictionary *open = [[self p_open] mutableCopy] ?: [NSMutableDictionary dictionary];
    for (NSString *i in list) {
        // Without iOS 26 there is no glass to show, and an open question keeps the clock running.
        if ([i isEqual:@"glass"] && ![SovereignGlass offered]) continue;
        open[i] = @{};
    }
    [ud() setObject:open forKey:kMeet];
}
+ (NSMutableDictionary *)p_log { return [[ud() dictionaryForKey:kLog] mutableCopy] ?: [NSMutableDictionary dictionary]; }
+ (void)p_log:(NSDictionary *)more {
    NSMutableDictionary *log = [self p_log];
    [log addEntriesFromDictionary:more];
    [ud() setObject:log forKey:kLog];
}
+ (double)p_now { return [self shared].clock().timeIntervalSince1970; }

+ (void)begin {
    [self p_openAll:[[SovQuestion all] valueForKey:@"ident"]];
    for (SovQuestion *q in [SovQuestion all]) if (q.key) [ud() setInteger:q.before forKey:q.key];
    [self p_log:@{@"from": @([self p_now])}];
}
+ (void)beginNew {
    NSMutableArray *list = [NSMutableArray arrayWithArray:@[@"last", @"recipe", @"point", @"good"]];
    for (NSString *i in @[@"ai", @"photo", @"fade"]) if (![ud() boolForKey:[SovQuestion named:i].key]) [list addObject:i];
    [self p_openAll:list];
    [self p_log:@{@"from": @([self p_now])}];
}
// What the switches are now is kept with each question and comes back if there is no answer.
+ (void)again {
    for (SovQuestion *q in [SovQuestion all]) {
        [self p_openAll:@[q.ident]];
        if (!q.key || ![self isOpen:q.ident]) continue;
        [self p_note:@{@"was": @([ud() integerForKey:q.key])} about:q.ident];
        [ud() setInteger:q.before forKey:q.key];
    }
    [ud() setObject:@{@"from": @([self p_now])} forKey:kLog];
    [ud() setBool:YES forKey:kOn];
    [[self shared] p_run];
}
+ (void)settled:(NSString *)key { for (SovQuestion *q in [SovQuestion all]) if (q.key && (!key || [q.key isEqual:key])) [self p_close:q.ident]; }
+ (void)used:(NSString *)ident { [self p_close:ident]; }

+ (BOOL)mayChat { return fabs([self p_now] - [[self p_log][@"at"] doubleValue]) >= kApart; }
+ (void)stopAsking {
    [ud() setBool:NO forKey:kOn];
    [self shared].tell(@"Sovereign won\u2019t ask you things anymore.", ^{ [ud() setBool:YES forKey:kOn]; });
}
- (BOOL)askedLately { return _askedOn && [SovereignManager on:kOn] && fabs([self.clock() timeIntervalSinceDate:_askedOn]) < 600; }
+ (void)chatted { [self p_log:@{@"at": @([self p_now])}]; }

// From the third day on there is one start with the glass bar, and then the question.
+ (void)launched {
    if (![self isOpen:@"glass"] || ![ud() boolForKey:kOn]) return;
    if ([ud() boolForKey:@"sov_glassBar"]) return;
    if ([self p_now] - [[self p_log][@"from"] doubleValue] < 2 * kDay || UIAccessibilityIsReduceTransparencyEnabled()) return;
    [self p_note:@{@"on": @YES} about:@"glass"];
    [ud() setBool:YES forKey:@"sov_glassBar"];
}

+ (void)install {
    [ud() registerDefaults:@{kOn: @YES}];
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
    [c addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { [[self shared] p_run]; }];
    [c addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { [[self shared] p_back]; }];
    [SovereignRegistry addSection:@"Sovereign crown" rows:@[
        @{@"key": kOn, @"title": @"Ask me questions while I scroll", @"keep": @YES, @"was": @"tips hints discover onboarding suggest features questions",
          @"detail": @"Like \u201CWant to hide LIVEs from your feed?\u201D when a LIVE comes up. Up to five questions on your first day, then two a day. Once you answer one, it won\u2019t come back."},
    ]];
}
- (void)p_back { _backAt = _locked ? self.clock() : nil; _locked = NO; }
- (void)stoppedByLock { _locked = YES; }
- (void)looped { _movedAt = self.clock(); }
- (NSString *)askingAbout { return _asking.ident; }

- (void)p_run {
    if (_timer || !([SovereignMeet p_open].count || _sweeps || _asking)) return;
    _timer = [NSTimer timerWithTimeInterval:1 target:self selector:@selector(look) userInfo:nil repeats:YES];
    _timer.tolerance = 0.3;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSDefaultRunLoopMode];
}

#pragma mark Once a second

- (void)look {
    if (![SovereignMeet p_open].count && !_sweeps && !_asking) { [_timer invalidate]; _timer = nil; return; }
    if (SovereignGuard.isOff) return;
    NSDate *now = self.clock();
    UIViewController *front = self.front();
    BOOL there = front && [sovValue(front, @"dataController") isKindOfClass:NSClassFromString(@"AWEHotListDataController")];
    double gap = _lookedAt ? [now timeIntervalSinceDate:_lookedAt] : 0;
    if (gap > kSitting || gap < 0) _sat = 0; else if (there && gap < 5) _sat += gap;
    if (there || gap > kSitting) _lookedAt = now;
    // A LIVE never says that it is on screen, so everything is looked up here.
    id model = there ? sovValue(front, @"currentAweme") : nil;
    NSString *item = sovString(model, @"itemID");
    if (item && ![item isEqual:_item]) {
        if (_wasPhoto && _since) _photos = [now timeIntervalSinceDate:_since] < 3 ? _photos + 1 : 0;
        _wasPhoto = !sovIsLive(model) && sovValue(model, @"photoAlbum") != nil;
        _item = item; _since = now; _videos++;
        if (_asking && _about && ![_about isEqual:item]) self.hush();
    }
    if (_asking && !self.up()) [self p_left:now];
    if (!item || _asking) return;
    BOOL stranger = sovIsLive(model) && sovInteger(sovValue(model, @"author"), @"followStatus") <= 0;
    if (_sweeps && stranger && [SovereignManager on:@"sov_noLive"]) { self.next(); return; }
    if ([now timeIntervalSinceDate:_since] < kReads || ![SovereignManager on:kOn] || !self.feed()) return;
    NSString *text = nil;
    SovQuestion *q = [self p_fits:model stranger:stranger now:now text:&text];
    if (q) [self p_ask:q text:text model:model];
}

// Asked twice about each video: when it has settled, and when somebody has stayed.
+ (NSDictionary *)factsAbout:(id)model after:(NSTimeInterval)stay {
    SovereignCalm *calm = [SovereignCalm shared];
    BOOL stays = stay >= kStays;
    SovIngredients *r = stays && [self isOpen:@"recipe"] ? sovIngredients(sovString(model, @"descriptionString"), nil) : nil;
    NSArray *pieces = [r.list filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT SELF ENDSWITH ':'"]];
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:[self shared].clock()];
    NSInteger left = ([SovereignSession cutoff] - c.hour * 60 - c.minute + 1440) % 1440;
    return @{@"pieces": @(pieces.count), @"point": @(stays && [self isOpen:@"point"] && sovInteger(sovValue(model, @"video"), @"duration") >= 90000 && [SovereignPoint suits:model] && [SovereignPoint canAsk]),
             @"skips": @(calm.skippedInARow), @"many": @(calm.manySkips), @"late": @(left > 1440 - 240 || left == 0)};
}

// The first thing that fits what is on screen now, or nil.
- (SovQuestion *)p_fits:(id)model stranger:(BOOL)stranger now:(NSDate *)now text:(NSString **)text {
    NSDictionary *log = [SovereignMeet p_log];
    double t = now.timeIntervalSince1970, last = fabs(t - [log[@"at"] doubleValue]), stay = [now timeIntervalSinceDate:_since];
    if (t < [log[@"until"] doubleValue] || last < kLive) return nil;
    BOOL first = t - [log[@"from"] doubleValue] < kDay, live = sovIsLive(model);
    NSInteger today = [log[@"day"] isEqual:sovDay(now)] ? [log[@"today"] integerValue] : 0;
    // One about what is in front of you may come sooner than the others.
    BOOL slow = last < kApart || _videos - _askedAt < kBetween || today >= (first ? 5 : 2);
    BOOL intro = !live && [SovereignMeet isOpen:@"fade"] && ![[SovereignMeet p_record:@"fade"][@"n"] integerValue] && [[SovereignMeet p_record:@"fade"][@"u"] integerValue] < 2
        && _videos >= kIntroAt && stay >= 3 && ![SovereignManager on:@"sov_session"];
    if (slow && !(stranger && today < 6) && !intro) return nil;
    BOOL stays = stay >= kStays;
    if (!live && (![_factsOf isEqual:_item] || (stays && !_stayed))) { _known = self.facts(model, stay); _factsOf = _item; _stayed = stays; }
    NSDictionary *f = live ? @{} : _known;
    NSInteger minutes = (NSInteger)(_sat / 60);
    NSString *made = live ? nil : [SovereignFeed whyAI:model];
    for (SovQuestion *q in [SovQuestion all]) {
        NSString *i = q.ident;
        if (![SovereignMeet isOpen:i] || (slow && ![i isEqual:@"live"] && !(intro && [i isEqual:@"fade"]))) continue;
        NSDictionary *r = [SovereignMeet p_record:i];
        // Chosen somewhere else meanwhile.
        if (q.key && ![r[@"on"] boolValue] && [ud() integerForKey:q.key] != q.before) { [SovereignMeet p_close:i]; continue; }
        if (!q.key && ![i isEqual:@"last"] && t < [log[@"quiet"] doubleValue]) continue;
        // Seen before: not again within the hour, and what is not about this video not before tomorrow.
        if ([r[@"n"] integerValue] && fabs(t - [r[@"at"] doubleValue]) < (q.here ? 3600 : 20 * 3600)) continue;
        NSString *about = @"";
        if ([i isEqual:@"live"]) { if (!stranger) continue; }
        else if (live) continue;
        else if ([i isEqual:@"lock"]) { if (!_backAt || [now timeIntervalSinceDate:_backAt] > 120) continue; }
        else if ([i isEqual:@"glass"]) { if (![r[@"on"] boolValue] || stay < 3) continue; }
        else if ([i isEqual:@"fade"]) {
            if (intro) { if (text) *text = kIntro; return q; }
            if (_sat < ([f[@"late"] boolValue] ? kLongTonight : kLong) || [SovereignManager on:@"sov_session"]) continue;
            about = @(minutes).stringValue;
        } else if ([i isEqual:@"last"]) {
            if (![f[@"late"] boolValue] || _sat < 15 * 60) continue;
            about = [NSDateFormatter localizedStringFromDate:now dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        } else if ([i isEqual:@"photo"]) { if (!_wasPhoto || _photos < kStreak) continue; }
        else if ([i isEqual:@"ai"]) { if (!made) continue; about = sovMade(made); }
        else if ([i isEqual:@"loop"]) { if (!_movedAt || [now timeIntervalSinceDate:_movedAt] > 30) continue; }
        else if ([i isEqual:@"recipe"]) { if ([f[@"pieces"] integerValue] < kPiece) continue; about = [f[@"pieces"] stringValue]; }
        else if ([i isEqual:@"point"]) { if (![f[@"point"] boolValue]) continue; about = @(MAX(lround(sovInteger(sovValue(model, @"video"), @"duration") / 60000.0), 2)).stringValue; }
        else if ([i isEqual:@"good"]) { if ([f[@"skips"] integerValue] < MAX([f[@"many"] integerValue], 6) || [SovereignManager on:@"sov_calm_dull"]) continue; about = [f[@"skips"] stringValue]; }
        if (text) *text = [q.text containsString:@"%@"] ? [q.text stringByReplacingOccurrencesOfString:@"%@" withString:about] : q.text;
        return q;
    }
    return nil;
}

- (void)p_ask:(SovQuestion *)q text:(NSString *)text model:(id)model {
    NSDate *now = self.clock();
    NSDictionary *log = [SovereignMeet p_log];
    NSNumber *day = sovDay(now);
    [SovereignMeet p_log:@{@"at": @(now.timeIntervalSince1970), @"day": day, @"today": @(([log[@"day"] isEqual:day] ? [log[@"today"] integerValue] : 0) + 1)}];
    _asking = q; _askedAt = _videos; _askedOn = now; _photos = 0; _backAt = _movedAt = nil;
    _about = q.here ? sovString(model, @"itemID") : nil;
    // What it asks about happens while it asks.
    if ([q.ident isEqual:@"fade"]) { [SovereignGray set:0.85 for:@"meet" over:3]; [[SovereignCalm shared] previewSound:YES]; }
    [self p_run];                                               // it also notices when the card is gone
    __weak SovereignMeet *me = self;
    self.say(text, q, ^(NSInteger i) { [me p_answer:q with:i model:model]; });
}

- (void)p_over { if ([_asking.ident isEqual:@"fade"]) { [SovereignGray set:0 for:@"meet" over:1.2]; [[SovereignCalm shared] previewSound:NO]; } _asking = nil; _about = nil; }

// It is gone without an answer.
- (void)p_left:(NSDate *)now {
    SovQuestion *q = _asking;
    BOOL seen = [now timeIntervalSinceDate:_askedOn] >= kSeen;
    [self p_over];
    NSDictionary *r = [SovereignMeet p_record:q.ident];
    NSInteger n = [r[@"n"] integerValue] + seen, u = [r[@"u"] integerValue] + !seen;
    [SovereignMeet p_note:@{@"n": @(n), @"u": @(u), @"at": @(now.timeIntervalSince1970)} about:q.ident];
    if (!seen && u < 4) return;
    NSInteger alone = seen ? [[SovereignMeet p_log][@"alone"] integerValue] + 1 : 0;
    [SovereignMeet p_log:@{@"alone": @(alone % 2), @"until": alone >= 2 ? @([[NSCalendar currentCalendar] startOfDayForDate:[now dateByAddingTimeInterval:kDay]].timeIntervalSince1970) : [SovereignMeet p_log][@"until"] ?: @0}];
    BOOL trial = [r[@"on"] boolValue];
    if (n < 2 && u < 4 && !trial) return;
    // Twice, and never an answer.
    [SovereignMeet p_close:q.ident];
    if (!q.key) return;
    if (r[@"was"]) { [ud() setInteger:[r[@"was"] integerValue] forKey:q.key]; return; }
    if ([q.ident isEqual:@"live"] && n >= 2) {
        [ud() setInteger:q.on forKey:q.key];
        _sweeps = YES;
        self.tell(@"LIVEs are hidden from your feed now, except from people you follow.", ^{ [ud() setInteger:q.off forKey:q.key]; });
    } else if ([q.ident isEqual:@"loop"] || trial) [ud() setInteger:q.off forKey:q.key];                // it was only being shown
}

- (void)p_answer:(SovQuestion *)q with:(NSInteger)i model:(id)model {
    NSDate *now = self.clock();
    BOOL mine = _about && [_about isEqual:sovString(sovValue(self.front(), @"currentAweme"), @"itemID")];
    [self p_over];
    if (i < 0) { _askedOn = now; _asking = q; [self p_left:[now dateByAddingTimeInterval:kSeen]]; return; }      // put away: seen, and no answer
    BOOL yes = i == 0;
    NSDictionary *r = [SovereignMeet p_record:q.ident], *log = [SovereignMeet p_log];
    [SovereignMeet p_log:@{@"alone": @0}];
    if ([q.ident isEqual:@"last"] && !yes) {                    // "Not yet" is for tonight
        NSInteger n = [r[@"n"] integerValue] + 1;
        [SovereignMeet p_note:@{@"n": @(n), @"at": @(now.timeIntervalSince1970)} about:q.ident];
        if (n >= 3) [SovereignMeet p_close:q.ident];
        return;
    }
    [SovereignMeet p_close:q.ident];
    if (!q.key) {
        NSInteger no = yes ? 0 : [log[@"no"] integerValue] + 1, week = [log[@"week"] integerValue];
        if (no >= 2) {
            no = 0;
            [SovereignMeet p_log:@{@"quiet": @(now.timeIntervalSince1970 + 7 * kDay), @"week": @(week + 1)}];
            if (week >= 1) for (SovQuestion *o in [SovQuestion all]) if (!o.key) [SovereignMeet p_close:o.ident];
        }
        [SovereignMeet p_log:@{@"no": @(no)}];
        if (yes) self.open(q, model);
        return;
    }
    BOOL filtered = [ud() boolForKey:@"sov_feed_filter"];
    [ud() setInteger:yes ? q.on : q.off forKey:q.key];
    if (yes && [q.ident isEqual:@"photo"]) [ud() setBool:YES forKey:@"sov_feed_filter"];                  // the switch above it
    if (yes && [q.ident isEqual:@"live"]) _sweeps = YES;
    NSString *say = yes ? q.after : q.kept;
    if (say) self.tell(say, yes ? ^{
        [ud() setInteger:q.off forKey:q.key];
        if ([q.ident isEqual:@"photo"] && !filtered) [ud() setBool:NO forKey:@"sov_feed_filter"];
    } : nil);
    if (yes && q.here && mine) self.next();
}

+ (void)p_open:(SovQuestion *)q with:(id)model {
    UIViewController *page = [SovereignSession shared].feedInFront;
    if (!page) return;
    if ([q.ident isEqual:@"point"]) [SovPointScreen presentFrom:page model:model];
    else if ([q.ident isEqual:@"good"]) [[SovereignGood shared] start:10];
    else if ([q.ident isEqual:@"last"]) [[SovereignCalm shared] lastOne:model];
    else if ([q.ident isEqual:@"recipe"]) [page presentViewController:sovNav([[SovNoteScreen alloc] initWithNote:[SovNote noteFor:model lines:nil]]) animated:YES completion:nil];
}
@end
