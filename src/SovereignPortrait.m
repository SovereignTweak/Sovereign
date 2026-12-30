#import "SovereignPortrait.h"
#import "SovereignCore.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignRules.h"

static NSString *const kOn = @"sov_journalPortrait";
static const NSInteger kDays = 14;       // how far back it looks
static const NSInteger kRecent = 3;      // the last days that are held against the ones before
static const NSInteger kNeed = 30;       // videos before anything is said about the whole feed
static const NSInteger kNeedOne = 10;    // of one topic, before anything is said about that topic
static const NSInteger kNeedDay = 8;     // in one day, before the day gets a column
static const NSInteger kAgain = 3;       // videos by one creator before it counts as being sent again and again
static const NSInteger kNeedNobody = 100;// before it can say that nobody is
static const double kStay = 5;           // seconds. Under this is not staying
static const NSUInteger kTiles = 5;

#pragma mark - What is remembered

static NSString *tidy(NSString *s) {
    if (!s) return nil;
    s = [s stringByReplacingOccurrencesOfString:@"<[^>]+>" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    s = [s stringByReplacingOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return s.length ? s : nil;
}

// TikTok's own "Why this video", kept with its number for the kind of reason:
//   TTKRecReasonEntryModel -recType  q16@0:8   -desc  @16@0:8
// On all 13 videos of the first map, one or two each.
static NSArray<NSString *> *reasonsOf(id model) {
    id list = sovValue(sovValue(model, @"recReason"), @"recReasons");
    if (![list isKindOfClass:[NSArray class]]) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (id entry in (NSArray *)list) {
        NSString *words = tidy(sovString(entry, @"desc"));
        if (words) [out addObject:[NSString stringWithFormat:@"%ld\t%@", (long)sovInteger(entry, @"recType"), words]];
    }
    return out;
}

// AWEVideoMetaModel.json: TikTok's predictions for this video and this viewer, numbers as
// text, on all 13. Chances run from 0 to 1. The likes in its second copy are on another
// scale, so this one place is the only one read.
static NSNumber *chanceOf(id model, NSString *name) {
    NSDictionary *all = sovValue(sovValue(sovValue(model, @"video"), @"meta"), @"json");
    id v = [all isKindOfClass:[NSDictionary class]] ? all[name] : nil;
    if (![v isKindOfClass:[NSNumber class]] && !([v isKindOfClass:[NSString class]] && [v length])) return nil;
    double p = [v doubleValue];
    return isfinite(p) && p >= 0 && p <= 1 ? @(p) : nil;
}

@implementation SovereignPortrait

+ (BOOL)isOn { return [SovereignManager on:kOn] && [SovereignJournal isOn]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES}];
    void (^keep)(NSString *, NSString *, id (^)(id)) = ^(NSString *column, NSString *type, id (^from)(id)) {
        [SovereignJournal remember:column type:type from:^id(id model) { return [SovereignManager on:kOn] ? from(model) : nil; }];
    };
    keep(@"tt_why", @"TEXT", ^id(id m) { return reasonsOf(m); });
    keep(@"tt_finish", @"REAL", ^id(id m) { return chanceOf(m, @"rec_finish"); });
    keep(@"tt_comments", @"REAL", ^id(id m) { return chanceOf(m, @"rec_click_comment_model_score"); });
    keep(@"tt_like", @"REAL", ^id(id m) { return chanceOf(m, @"rec_like_model_score"); });
    keep(@"tt_followed", @"INTEGER", ^id(id m) { id who = sovValue(m, @"author"); return who ? @([SovereignRules isFollowed:who]) : nil; });
    [SovereignRegistry addSection:@"TikTok\u2019s view of you" rows:@[
        @{@"title": @"What TikTok thinks of you", @"detail": @"See which topics TikTok thinks you like, why it shows you things and what it expects you to do.",
          @"action": ^(UIViewController *from) { [SovPortraitScreen presentFrom:from]; }},
        @{@"key": kOn, @"title": @"Remember what TikTok expects", @"keep": @YES,
          @"detail": @"Saves TikTok\u2019s guesses about you with each video in your history. They never leave your phone."},
    ]];
}
@end

#pragma mark - Days

static NSCalendar *calendar(void) {
    static NSCalendar *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; });
    return c;
}
static NSInteger dayOf(NSDate *date) {
    NSDateComponents *p = [calendar() components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:date];
    return p.year * 10000 + p.month * 100 + p.day;
}
static NSDate *dateOf(NSInteger day) {
    NSDateComponents *p = [NSDateComponents new];
    p.year = day / 10000; p.month = day / 100 % 100; p.day = day % 100;
    return [calendar() dateFromComponents:p];
}
static NSInteger plusDays(NSInteger day, NSInteger n) {
    return dayOf([calendar() dateByAddingUnit:NSCalendarUnitDay value:n toDate:dateOf(day) options:0]);
}
static NSString *spell(NSInteger day, NSString *pattern) {   // main thread
    static NSDateFormatter *f;
    f = f ?: [NSDateFormatter new];
    [f setLocalizedDateFormatFromTemplate:pattern];
    return [f stringFromDate:dateOf(day)];
}

#pragma mark - The answer

@implementation SovPortraitTopic
@end
@implementation SovPortraitReason
@end
@implementation SovPortraitDay
@end
@implementation SovPortraitHope
@end
@implementation SovPortraitMiss
@end
@implementation SovPortraitCreator
@end

// One video on one day.
@interface SovSeen : NSObject {
@public
    NSInteger day, times;
    long long video;
    double seconds, length, guess, chance[3];   // finish, comments, like. -1: not given
    BOOL photo;
    NSInteger followed;                         // -1: not known, it was not kept yet
    NSString *handle, *uid;
    NSArray<NSString *> *topics;                // folded: "Funny" is already "Comedy"
    NSArray<NSArray *> *why;                    // @[@type, words]
}
@end
@implementation SovSeen
@end

// Guesses against what happened, summed over some of the videos.
@interface SovTally : NSObject {
@public
    NSInteger n, given[3];
    double expected, stayed, off, off2, chance[3];
}
@end
@implementation SovTally
- (void)add:(SovSeen *)s {
    for (int k = 0; k < 3; k++) if (s->chance[k] >= 0) { chance[k] += s->chance[k]; given[k]++; }
    if (s->guess <= 0) return;
    double guess = s->guess * MAX(1, s->times), d = s->seconds - guess;   // seen twice, expected twice
    n++; expected += guess; stayed += s->seconds; off += d; off2 += d * d;
}
// How many standard errors the average guess is away from what happened.
- (double)sure {
    if (n < 2) return 0;
    double spread = (off2 - off * off / n) / (n - 1);
    return spread > 1e-9 ? fabs(off / n) / sqrt(spread / n) : off != 0 ? INFINITY : 0;
}
@end

static NSString *text(id v) { return [v isKindOfClass:[NSString class]] && [v length] ? v : nil; }
static double number(id v) { return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : -1; }

// A creator's name in TikTok's sentence: "You are following …".
static NSString *without(NSString *name, NSString *words) {
    if (name.length < 2) return words;
    NSRange from = NSMakeRange(0, words.length), hit;
    while ((hit = [words rangeOfString:name options:NSCaseInsensitiveSearch range:from]).length) {
        NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet;
        BOOL whole = (hit.location == 0 || ![letters characterIsMember:[words characterAtIndex:hit.location - 1]])
                  && (NSMaxRange(hit) == words.length || ![letters characterIsMember:[words characterAtIndex:NSMaxRange(hit)]]);
        if (whole) words = [words stringByReplacingCharactersInRange:hit withString:@"\u2026"];
        NSUInteger next = hit.location + (whole ? 1 : hit.length);
        from = NSMakeRange(next, words.length - next);
    }
    return words;
}

// One sentence for all the wordings of one kind of reason. What differs is left out when
// it may be a name; "video" and "post" may not. nil: they have too little in common.
static NSString *oneWording(NSCountedSet<NSString *> *all) {
    NSArray<NSString *> *wordings = [all.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger x = [all countForObject:a], y = [all countForObject:b];
        return x == y ? [a compare:b] : x > y ? NSOrderedAscending : NSOrderedDescending;
    }];
    if (wordings.count < 2) return wordings.firstObject;
    NSMutableArray<NSArray<NSString *> *> *split = [NSMutableArray array];
    NSUInteger shortest = NSUIntegerMax;
    for (NSString *w in wordings) { [split addObject:[w componentsSeparatedByString:@" "]]; shortest = MIN(shortest, split.lastObject.count); }
    BOOL (^same)(NSUInteger, BOOL) = ^(NSUInteger i, BOOL end) {
        for (NSArray<NSString *> *w in split) if (![w[end ? w.count - 1 - i : i] isEqualToString:split[0][end ? split[0].count - 1 - i : i]]) return NO;
        return YES;
    };
    NSUInteger head = 0, tail = 0;
    while (head < shortest && same(head, NO)) head++;
    while (tail < shortest - head && same(tail, YES)) tail++;
    if (head + tail < 3) return nil;
    BOOL plain = YES;
    for (NSArray<NSString *> *w in split) for (NSString *middle in [w subarrayWithRange:NSMakeRange(head, w.count - head - tail)]) {
        if ([middle rangeOfString:@"^[a-z]+[,.]?$" options:NSRegularExpressionSearch].location == NSNotFound) plain = NO;
    }
    if (plain) return wordings.firstObject;
    NSArray *first = [split[0] subarrayWithRange:NSMakeRange(0, head)], *last = [split[0] subarrayWithRange:NSMakeRange(split[0].count - tail, tail)];
    return [[[first arrayByAddingObject:@"\u2026"] arrayByAddingObjectsFromArray:last] componentsJoinedByString:@" "];
}

// TikTok sends near-synonyms together (Comedy, Funny, Memes). A topic that comes with a
// more common one three times out of four is counted as that one.
static NSDictionary<NSString *, NSString *> *foldTopics(NSArray<NSArray<NSString *> *> *lists, NSCountedSet **counts) {
    NSCountedSet *each = [NSCountedSet set];
    NSMutableDictionary<NSString *, NSCountedSet *> *beside = [NSMutableDictionary dictionary];   // what comes with each
    NSMutableOrderedSet<NSString *> *met = [NSMutableOrderedSet orderedSet];   // equally common: the one TikTok names first
    for (NSArray<NSString *> *l in lists) for (NSString *a in l) {
        [each addObject:a];
        [met addObject:a];
        NSCountedSet *others = beside[a] ?: (beside[a] = [NSCountedSet set]);
        for (NSString *b in l) if (![a isEqualToString:b]) [others addObject:b];
    }
    NSArray<NSString *> *sorted = [met.array sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [@([each countForObject:b]) compare:@([each countForObject:a])];
    }];
    NSMutableArray<NSString *> *heads = [NSMutableArray array];
    NSMutableDictionary *into = [NSMutableDictionary dictionary];
    for (NSString *t in sorted) {
        for (NSString *h in heads) if ([beside[t] countForObject:h] >= 0.75 * [each countForObject:t]) { into[t] = h; break; }
        if (!into[t]) { into[t] = t; [heads addObject:t]; }
    }
    *counts = each;
    return into;
}

static NSString *percent(double share) {
    double p = share * 100;
    return p <= 0 ? @"0%" : p < 1 ? @"under 1%" : [NSString stringWithFormat:@"%ld%%", lround(p)];
}
static NSString *chanceText(double p) {
    p *= 100;
    return p < 0.1 ? @"under 0.1%" : [NSString stringWithFormat:p < 9.95 ? @"%.1f%%" : @"%.0f%%", p];
}

@implementation SovPortrait

+ (void)readFrom:(SovereignJournal *)journal then:(void (^)(SovPortrait *))done {
    NSInteger today = dayOf([NSDate date]);
    [journal checkpoint];
    [journal ask:@"SELECT d.day, d.video, d.seconds, d.times, v.handle, v.uid, v.name, v.length, v.photo, v.guess, v.topics, v.tt_why, v.tt_finish, v.tt_comments, v.tt_like, v.tt_followed"
                  " FROM day d CROSS JOIN video v ON v.id=d.video WHERE d.day BETWEEN ? AND ? AND d.blocked=0 AND d.elsewhere=0 ORDER BY d.day"
            with:@[@(plusDays(today, 1 - kDays)), @(today)] then:^(NSArray<NSArray *> *rows) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            SovPortrait *p = [self portraitOf:rows today:today];
            dispatch_async(dispatch_get_main_queue(), ^{ done(p); });
        });
    }];
}

+ (instancetype)portraitOf:(NSArray<NSArray *> *)rows today:(NSInteger)today {
    SovPortrait *p = [self new];
    p->_expected = p->_stayed = p->_finish = p->_finished = p->_comments = p->_like = -1;
    p->_topics = @[]; p->_days = @[]; p->_reasons = @[]; p->_hopes = @[]; p->_pushed = @[]; p->_waiting = @[];
    NSMutableArray<SovSeen *> *seen = [NSMutableArray arrayWithCapacity:rows.count];
    const NSInteger earliest = plusDays(today, 1 - kDays);
    for (NSArray *r in rows) {
        if (r.count < 16 || number(r[0]) < earliest || number(r[0]) > today) continue;
        SovSeen *s = [SovSeen new];
        s->day = (NSInteger)number(r[0]); s->video = [r[1] isKindOfClass:[NSNumber class]] ? [r[1] longLongValue] : 0;
        s->seconds = MAX(0, number(r[2])); s->times = MAX(1, (NSInteger)number(r[3]));
        s->handle = text(r[4]); s->uid = text(r[5]);
        s->length = number(r[7]); s->photo = number(r[8]) > 0; s->guess = number(r[9]);
        NSMutableOrderedSet *topics = [NSMutableOrderedSet orderedSet];
        for (NSString *t in [text(r[10]) componentsSeparatedByString:@"\n"]) if (t.length) [topics addObject:t];
        s->topics = topics.array;
        NSMutableArray *why = [NSMutableArray array];
        for (NSString *line in [text(r[11]) componentsSeparatedByString:@"\n"]) {
            NSRange tab = [line rangeOfString:@"\t"];
            if (!tab.length) continue;
            NSString *words = without(s->handle, without(text(r[6]), [line substringFromIndex:NSMaxRange(tab)]));
            if (words.length) [why addObject:@[@([line substringToIndex:tab.location].integerValue), words]];
        }
        s->why = why;
        for (int k = 0; k < 3; k++) s->chance[k] = number(r[12 + k]);
        s->followed = (NSInteger)number(r[15]);
        [seen addObject:s];
    }
    p.videos = seen.count;
    p.last = today;
    p.first = seen.count ? seen.firstObject->day : 0;
    NSMutableArray *waiting = [NSMutableArray array];
    void (^wait)(NSString *, NSInteger, NSInteger) = ^(NSString *what, NSInteger have, NSInteger need) { [waiting addObject:@[what, @(have), @(need)]]; };

    // --- topics ---
    NSCountedSet *raw = nil;
    NSDictionary<NSString *, NSString *> *into = foldTopics([seen valueForKey:@"topics"], &raw);
    NSMutableDictionary<NSString *, SovTally *> *byTopic = [NSMutableDictionary dictionary], *byReason = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SovPortraitTopic *> *topics = [NSMutableDictionary dictionary];
    // shares, summed: all of it, before, recently, and by day
    NSMutableDictionary<NSString *, NSNumber *> *all = [NSMutableDictionary dictionary], *before = [NSMutableDictionary dictionary], *after = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSMutableDictionary<NSString *, NSNumber *> *> *daily = [NSMutableDictionary dictionary];
    NSCountedSet<NSNumber *> *perDay = [NSCountedSet set];
    NSInteger recent = plusDays(today, 1 - kRecent), nBefore = 0, nAfter = 0, began = 0;
    for (SovSeen *s in seen) {
        NSMutableOrderedSet<NSString *> *own = [NSMutableOrderedSet orderedSet];
        for (NSString *t in s->topics) [own addObject:into[t]];
        s->topics = own.array;
        if (!own.count) continue;
        p.tagged++;
        if (!began) began = s->day;
        if (s->day < recent) nBefore++; else nAfter++;
        [perDay addObject:@(s->day)];
        NSMutableDictionary *here = daily[@(s->day)] ?: (daily[@(s->day)] = [NSMutableDictionary dictionary]);
        for (NSString *t in own) {
            SovPortraitTopic *x = topics[t] ?: (topics[t] = [SovPortraitTopic new]);
            x.name = t; x.count++;
            for (NSMutableDictionary *sum in @[all, s->day < recent ? before : after, here]) sum[t] = @([sum[t] doubleValue] + 1.0 / own.count);
        }
    }
    p.untagged = p.videos - p.tagged;
    if (p.tagged < kNeed) wait(@"What TikTok fills your feed with", p.tagged, kNeed);
    else {
        BOOL compares = nBefore >= kNeed && nAfter >= kNeed;
        for (SovPortraitTopic *t in topics.allValues) {
            t.share = [all[t.name] doubleValue] / p.tagged;
            t.was = compares ? [before[t.name] doubleValue] / nBefore : -1;
            t.now = compares ? [after[t.name] doubleValue] / nAfter : -1;
            double chance = sqrt(t.share * (1 - t.share) * (1.0 / MAX(1, nBefore) + 1.0 / MAX(1, nAfter)));
            t.moved = compares && fabs(t.now - t.was) >= 0.05 && fabs(t.now - t.was) >= 2.5 * chance;
            NSMutableArray *with = [NSMutableArray array];
            for (NSString *n in into) if ([into[n] isEqualToString:t.name] && ![n isEqualToString:t.name] && [raw countForObject:n] >= 3) [with addObject:n];
            t.with = [with sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                NSUInteger x = [raw countForObject:a], y = [raw countForObject:b];
                return x == y ? [a compare:b] : x > y ? NSOrderedAscending : NSOrderedDescending;
            }];
        }
        p.topics = [topics.allValues sortedArrayUsingComparator:^NSComparisonResult(SovPortraitTopic *a, SovPortraitTopic *b) {
            return a.share == b.share ? [a.name compare:b.name] : a.share > b.share ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (SovPortraitTopic *t in p.topics) if (p.large < (NSInteger)kTiles && (t.share >= 0.06 || !p.large)) p.large++;
        // "Everything else" that is a single topic is that topic.
        if (p.large == (NSInteger)p.topics.count - 1 && p.large < (NSInteger)kTiles) p.large++;
        if (compares) { p.movedSince = recent; p.before = nBefore; p.after = nAfter; }
        else if (!nBefore) [waiting addObject:@[@"How your topics change over time", @(plusDays(began, kRecent))]];
        else wait(@"How your topics change over time", MIN(nBefore, nAfter), kNeed);
        NSMutableArray *days = [NSMutableArray array];
        NSInteger full = 0;
        for (NSInteger d = p.first; d <= today; d = plusDays(d, 1)) {
            SovPortraitDay *x = [SovPortraitDay new];
            x.day = d; x.count = [perDay countForObject:@(d)];
            if (x.count >= kNeedDay) {
                NSMutableArray *shares = [NSMutableArray array];
                for (SovPortraitTopic *t in p.topics) [shares addObject:@([daily[@(d)][t.name] doubleValue] / x.count)];
                x.shares = shares;
                full++;
            }
            [days addObject:x];
        }
        if (full >= 2) p.days = days;
    }

    // --- reasons ---
    NSMutableDictionary<NSNumber *, NSCountedSet<NSString *> *> *wordings = [NSMutableDictionary dictionary];
    for (SovSeen *s in seen) for (NSArray *w in s->why) {
        NSCountedSet *c = wordings[w[0]] ?: (wordings[w[0]] = [NSCountedSet set]);
        [c addObject:w[1]];
    }
    NSMutableDictionary<NSNumber *, NSString *> *sentence = [NSMutableDictionary dictionary];
    for (NSNumber *type in wordings) sentence[type] = oneWording(wordings[type]);
    NSMutableDictionary<NSString *, SovPortraitReason *> *reasons = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableSet *> *senders = [NSMutableDictionary dictionary];
    for (SovSeen *s in seen) {
        NSMutableSet *mine = [NSMutableSet set];
        for (NSArray *w in s->why) {
            NSString *words = sentence[w[0]] ?: w[1], *key = [NSString stringWithFormat:@"%@ %@", w[0], words];
            if ([mine containsObject:key]) continue;
            [mine addObject:key];
            SovPortraitReason *r = reasons[key] ?: (reasons[key] = [SovPortraitReason new]);
            r.type = [w[0] integerValue]; r.text = words; r.count++;
            NSMutableSet *by = senders[key] ?: (senders[key] = [NSMutableSet set]);
            [by addObject:s->handle ?: @(s->video)];
            [byReason[key] ?: (byReason[key] = [SovTally new]) add:s];
        }
        if (mine.count) p.explained++;
    }
    // The four kinds that were read on the phone hold no name but the creator's, which is
    // taken out above. Three creators with the same words confirm it. Others stay private.
    for (NSString *key in reasons) reasons[key].nameless = reasons[key].type >= 3 && reasons[key].type <= 6 && senders[key].count >= 3 && ![reasons[key].text containsString:@"@"];
    if (p.explained < kNeed) wait(@"Why TikTok says it shows you videos", p.explained, kNeed);
    else p.reasons = [reasons.allValues sortedArrayUsingComparator:^NSComparisonResult(SovPortraitReason *a, SovPortraitReason *b) {
        return a.count == b.count ? [a.text compare:b.text] : a.count > b.count ? NSOrderedAscending : NSOrderedDescending;
    }];

    // --- what it expects ---
    SovTally *whole = [SovTally new];
    NSInteger ends = 0, whether = 0;
    double hoped = 0;
    for (SovSeen *s in seen) {
        [whole add:s];
        for (NSString *t in s->topics) [byTopic[t] ?: (byTopic[t] = [SovTally new]) add:s];
        if (s->photo || s->length <= 0 || s->chance[0] < 0) continue;
        whether++; hoped += s->chance[0];
        ends += s->seconds / s->times >= MAX(1, s->length - 1);
    }
    p.guessed = whole->n;
    if (whole->n < kNeed) wait(@"What TikTok expects you to do", whole->n, kNeed);
    else { p.expected = whole->expected / whole->n; p.stayed = whole->stayed / whole->n; }
    p.chances = MIN(whole->given[1], whole->given[2]);
    p.timed = whether;
    if (whether >= kNeed) { p.finish = hoped / whether; p.finished = (double)ends / whether; }
    if (whole->given[1] >= kNeed) p.comments = whole->chance[1] / whole->given[1];
    if (whole->given[2] >= kNeed) p.like = whole->chance[2] / whole->given[2];
    if (whole->n >= kNeed && p.chances < kNeed) wait(@"How likely you are to like or comment", p.chances, kNeed);

    NSMutableArray *hopes = [NSMutableArray array];
    NSArray *what = @[@"You\u2019ll watch to the end", @"You\u2019ll open the comments", @"You\u2019ll like it"];
    for (int k = 0; k < 3; k++) {
        NSString *best = nil;
        NSInteger rivals = 0;
        for (NSString *t in byTopic) {
            SovTally *x = byTopic[t], *y = best ? byTopic[best] : nil;
            if (x->given[k] < kNeedOne) continue;
            rivals++;
            if (!y || x->chance[k] / x->given[k] > y->chance[k] / y->given[k]) best = t;
        }
        if (rivals < 2 || whole->given[k] < kNeed) continue;
        SovPortraitHope *h = [SovPortraitHope new];
        h.what = what[k]; h.topic = best; h.count = byTopic[best]->given[k]; h.value = chanceText(byTopic[best]->chance[k] / byTopic[best]->given[k]);
        [hopes addObject:h];
    }
    NSString *longest = nil;
    NSInteger rivals = 0;
    for (NSString *t in byTopic) {
        SovTally *x = byTopic[t], *y = longest ? byTopic[longest] : nil;
        if (x->n < kNeedOne) continue;
        rivals++;
        if (!y || x->expected / x->n > y->expected / y->n) longest = t;
    }
    if (rivals > 1 && whole->n >= kNeed) {
        SovPortraitHope *h = [SovPortraitHope new];
        h.what = @"What you watch the longest"; h.topic = longest; h.count = byTopic[longest]->n; h.value = sovDuration(byTopic[longest]->expected / byTopic[longest]->n);
        [hopes insertObject:h atIndex:0];
    }
    p.hopes = hopes;

    // --- where it fails ---
    // The largest gap that is not just a few odd videos: at least a quarter off, and more
    // than two and a half standard errors.
    __block double furthest = log(1.25);
    __block NSInteger most = 0;
    void (^judge)(SovTally *, NSString *, SovPortraitReason *) = ^(SovTally *x, NSString *name, SovPortraitReason *reason) {
        most = MAX(most, x->n);
        if (x->n < kNeedOne) return;
        p.comparable = YES;
        double gap = fabs(log(MAX(0.1, x->stayed) / x->expected));
        if (gap <= furthest || [x sure] < 2.5) return;
        furthest = gap;
        SovPortraitMiss *m = [SovPortraitMiss new];
        m.text = name; m.reason = reason != nil; m.nameless = !reason || reason.nameless;
        m.count = x->n; m.expected = x->expected / x->n; m.stayed = x->stayed / x->n;
        p.miss = m;
    };
    if (whole->n >= kNeed) {
        for (NSString *t in [byTopic.allKeys sortedArrayUsingSelector:@selector(compare:)]) judge(byTopic[t], t, nil);
        for (NSString *key in [byReason.allKeys sortedArrayUsingSelector:@selector(compare:)]) judge(byReason[key], reasons[key].text, reasons[key]);
        if (!p.comparable) wait(@"What TikTok gets the most wrong about you", most, kNeedOne);
    }

    NSMutableDictionary<NSString *, NSMutableDictionary<NSNumber *, NSNumber *> *> *times = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SovSeen *> *who = [NSMutableDictionary dictionary];
    NSMutableSet *stayed = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSNumber *> *follows = [NSMutableDictionary dictionary];
    NSInteger known = 0;
    for (SovSeen *s in seen) {
        known += s->followed >= 0;
        NSString *key = s->uid ?: s->handle;
        if (!key || !s->handle) continue;
        who[key] = s;                                            // the newest: a handle can change
        if (s->followed >= 0) follows[key] = @(s->followed);
        NSMutableDictionary *mine = times[key] ?: (times[key] = [NSMutableDictionary dictionary]);
        double sum = [mine[@(s->video)] doubleValue] + s->seconds;
        mine[@(s->video)] = @(sum);
        // Watched to the end is staying, however short it is.
        if (sum >= kStay || (s->length > 0 && !s->photo && sum >= s->length)) [stayed addObject:key];
    }
    NSMutableArray<SovPortraitCreator *> *pushed = [NSMutableArray array];
    BOOL unsure = NO;
    for (NSString *key in times) {
        if (times[key].count < kAgain || [stayed containsObject:key]) continue;
        if (!follows[key]) unsure = YES;
        if (!follows[key] || follows[key].integerValue) continue;
        SovPortraitCreator *c = [SovPortraitCreator new];
        c.handle = who[key]->handle; c.uid = who[key]->uid; c.count = times[key].count;
        c.seconds = [[times[key].allValues valueForKeyPath:@"@sum.doubleValue"] doubleValue] / c.count;
        [pushed addObject:c];
    }
    [pushed sortUsingComparator:^NSComparisonResult(SovPortraitCreator *a, SovPortraitCreator *b) {
        return a.count != b.count ? (a.count > b.count ? NSOrderedAscending : NSOrderedDescending) : a.seconds != b.seconds ? (a.seconds < b.seconds ? NSOrderedAscending : NSOrderedDescending) : [a.handle compare:b.handle];
    }];
    p.pushed = pushed;
    p.nobody = !pushed.count && known >= kNeedNobody && !unsure;
    if (!pushed.count && known < kNeedNobody) wait(@"Creators TikTok keeps sending you", known, kNeedNobody);
    p.waiting = waiting;
    return p;
}

- (BOOL)ready { return self.topics.count || self.reasons.count || self.expected >= 0; }
- (double)rest {
    double rest = 0;
    for (NSUInteger i = self.large; i < self.topics.count; i++) rest += self.topics[i].share;
    return rest;
}
- (NSString *)headline {
    if (!self.topics.count) return nil;
    SovPortraitTopic *a = self.topics[0], *b = self.topics.count > 1 ? self.topics[1] : nil;
    if (a.share >= 0.5) return [@"Mostly " stringByAppendingString:a.name];
    if (b.share >= 0.6 * a.share) return [NSString stringWithFormat:@"%@ and %@", a.name, b.name];
    return [a.name stringByAppendingString:@", more than anything"];
}
@end

#pragma mark - Pieces

// Stats draws these: a card, a card with a title, a row. They use nothing of the screen.
@interface SovJournalFeed (Pieces)
- (UIView *)p_card:(UIView *)inside;
- (UIView *)p_card:(NSString *)title note:(NSString *)note rows:(NSArray<UIView *> *)rows;
- (UIView *)p_row:(NSString *)name value:(NSString *)value symbol:(NSString *)symbol color:(UIColor *)color share:(double)share tap:(void (^)(void))tap;
@end
static SovJournalFeed *kit(void) {
    static SovJournalFeed *k;
    return k = k ?: [SovJournalFeed new];
}

static UIColor *hex(uint32_t c) { return [UIColor colorWithRed:(c >> 16 & 255) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1]; }
static UIColor *shade(uint32_t light, uint32_t dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) { return hex(t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light); }];
}
static UIColor *theirs(void) { return shade(0xD6337C, 0xE8609B); }    // TikTok's number
static UIColor *counted(void) { return shade(0x257DE0, 0x338CED); }   // counted here

// One blue, from strong to faint: the more of the feed, the further from the background.
// Five steps that can be told apart on a card in both modes; the last is everything else.
static UIColor *tileColor(NSInteger i) {
    static const uint32_t light[] = {0x0F4A96, 0x1B64BE, 0x257DE0, 0x519CED, 0x84B9F3, 0xD1D1D6}, dark[] = {0xB6D5F8, 0x84B9F3, 0x519CED, 0x257DE0, 0x1B64BE, 0x48484A};
    return shade(light[MIN(i, 5)], dark[MIN(i, 5)]);
}
static UIColor *tileInk(NSInteger i) {
    static const uint32_t light[] = {0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0x0B0B0B, 0x0B0B0B, 0x0B0B0B}, dark[] = {0x0B0B0B, 0x0B0B0B, 0x0B0B0B, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF};
    return shade(light[MIN(i, 5)], dark[MIN(i, 5)]);
}

static BOOL huge(UITraitCollection *t) { return UIContentSizeCategoryIsAccessibilityCategory(t.preferredContentSizeCategory); }

static UILabel *say(NSString *words, UIFontTextStyle style, UIColor *color, UIFontWeight weight) {
    UILabel *l = [UILabel new];
    CGFloat size = [UIFont preferredFontForTextStyle:style compatibleWithTraitCollection:[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge]].pointSize;
    l.font = weight == UIFontWeightRegular ? [UIFont preferredFontForTextStyle:style] : [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight]];
    l.adjustsFontForContentSizeCategory = YES;
    l.textColor = color;
    l.numberOfLines = 0;
    l.attributedText = sovWhole(words);
    return l;
}
static UILabel *small(NSString *words) { return say(words, UIFontTextStyleFootnote, UIColor.secondaryLabelColor, UIFontWeightRegular); }

static UIStackView *stack(UILayoutConstraintAxis axis, CGFloat gap, NSArray<UIView *> *views) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = gap;
    return s;
}

static UIView *dot(UIColor *color) {
    UIView *d = [UIView new];
    d.backgroundColor = color;
    d.layer.cornerRadius = 5;
    [d.widthAnchor constraintEqualToConstant:10].active = YES;
    [d.heightAnchor constraintEqualToConstant:10].active = YES;
    return d;
}

static NSString *videosText(NSInteger n) {
    return [NSString stringWithFormat:@"%@ %@", [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle], n == 1 ? @"video" : @"videos"];
}
static NSString *listed(NSArray<NSString *> *names) {   // "Funny, Memes and Pranks"
    if (names.count < 2) return names.firstObject ?: @"";
    return [NSString stringWithFormat:@"%@ and %@", [[names subarrayWithRange:NSMakeRange(0, names.count - 1)] componentsJoinedByString:@", "], names.lastObject];
}
static NSString *quoted(NSString *words) { return [NSString stringWithFormat:@"\u201C%@\u201D", words]; }
static NSString *since(SovPortrait *p) {
    return p.first <= plusDays(p.last, 1 - kDays) ? [NSString stringWithFormat:@"In the last %ld days", (long)kDays] : p.first == p.last ? @"Today" : [@"Since " stringByAppendingString:spell(p.first, @"dMMMM")];
}

// Bars of the same measure under one title: TikTok's guess, and what was counted.
@interface SovPortraitBars : UIView
@end
@implementation SovPortraitBars
// each: @[color, length 0 to 1, @"23s", @"expected"]
+ (UIView *)title:(NSString *)title bars:(NSArray<NSArray *> *)bars {
    UIStackView *all = stack(UILayoutConstraintAxisVertical, 4, @[]);
    NSMutableArray *spoken = [NSMutableArray array];
    if (title) {
        UILabel *l = say(title, UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightRegular);
        [all addArrangedSubview:l];
        [all setCustomSpacing:5 afterView:l];
        [spoken addObject:title];
    }
    for (NSArray *b in bars) {
        UIView *line = [UIView new], *bar = [UIView new];
        bar.backgroundColor = b[0];
        bar.layer.cornerRadius = 4;
        bar.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;
        UILabel *value = say(nil, UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightRegular);
        UIFont *strong = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]];
        NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:b[2] attributes:@{NSFontAttributeName: strong, NSForegroundColorAttributeName: UIColor.labelColor}];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:b[3]] attributes:@{NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline], NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
        value.attributedText = s;
        for (UIView *v in @[bar, value]) { v.translatesAutoresizingMaskIntoConstraints = NO; [line addSubview:v]; }
        NSLayoutConstraint *share = [bar.widthAnchor constraintEqualToAnchor:line.widthAnchor multiplier:MAX(0.001, MIN(1, [b[1] doubleValue]) * 0.6)];   // the rest is for the words
        share.priority = 999;
        [NSLayoutConstraint activateConstraints:@[
            [bar.leadingAnchor constraintEqualToAnchor:line.leadingAnchor],
            [bar.centerYAnchor constraintEqualToAnchor:line.centerYAnchor],
            [bar.heightAnchor constraintEqualToConstant:14],
            share, [bar.widthAnchor constraintGreaterThanOrEqualToConstant:4],
            [value.leadingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:8],
            [value.trailingAnchor constraintLessThanOrEqualToAnchor:line.trailingAnchor],
            [value.topAnchor constraintEqualToAnchor:line.topAnchor], [value.bottomAnchor constraintEqualToAnchor:line.bottomAnchor],
            [line.heightAnchor constraintGreaterThanOrEqualToConstant:20],
        ]];
        [all addArrangedSubview:line];
        [spoken addObject:[NSString stringWithFormat:@"%@ %@", b[2], b[3]]];
    }
    all.isAccessibilityElement = YES;
    all.accessibilityLabel = [spoken componentsJoinedByString:@", "];
    return all;
}
@end

static NSArray *stayBars(double expected, double stayed) {
    double most = MAX(1, MAX(expected, stayed));
    return @[@[theirs(), @(expected / most), sovDuration(expected), @"expected"], @[counted(), @(stayed / most), sovDuration(stayed), @"counted"]];
}

#pragma mark - The map of topics

// One rectangle cut into the topics, each as large as its share. Squarified: rows are
// filled for as long as that makes the pieces more square.
static NSArray<NSValue *> *cut(NSArray<NSNumber *> *shares, CGRect r) {
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    double sum = [[shares valueForKeyPath:@"@sum.doubleValue"] doubleValue], scale = sum > 0 ? r.size.width * r.size.height / sum : 0;
    NSUInteger i = 0;
    while (i < shares.count) {
        CGFloat side = MIN(r.size.width, r.size.height);
        double row = 0, worst = INFINITY, largest = 0, least = INFINITY;
        NSUInteger end = i;
        for (; end < shares.count; end++) {
            double a = shares[end].doubleValue * scale;
            if (a <= 0) continue;                    // not there today: no room, but its place in line
            double s = row + a, hi = MAX(largest, a), lo = MIN(least, a);
            double ratio = MAX(side * side * hi / (s * s), s * s / (side * side * lo));
            if (ratio > worst) break;
            row = s; largest = hi; least = lo; worst = ratio;
        }
        BOOL wide = r.size.width >= r.size.height;   // the row stands at the left, or lies on top
        CGFloat thick = side > 0 ? row / side : 0, at = 0;
        for (; i < end; i++) {
            CGFloat along = thick > 0 ? shares[i].doubleValue * scale / thick : 0;
            [out addObject:@(wide ? CGRectMake(r.origin.x, r.origin.y + at, along > 0 ? thick : 0, along) : CGRectMake(r.origin.x + at, r.origin.y, along, along > 0 ? thick : 0))];
            at += along;
        }
        if (wide) { r.origin.x += thick; r.size.width -= thick; } else { r.origin.y += thick; r.size.height -= thick; }
    }
    return out;
}

@interface SovPortraitTile : UIView
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, copy) NSString *name, *value;
@property (nonatomic, assign) BOOL plain;
@end
@implementation SovPortraitTile
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _label = [UILabel new];
        _label.numberOfLines = 0;
        [self addSubview:_label];
        self.layer.cornerRadius = 3;
        self.clipsToBounds = YES;
    }
    return self;
}
- (BOOL)named { return [self.label.text hasPrefix:self.name]; }
// The largest size at which name and share both fit, without breaking a word: one under
// the other, or else in one run. Failing that the share alone, failing that nothing: "All
// topics" has them all.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat edge = self.bounds.size.width < 90 ? 6 : 9, room = self.bounds.size.width - 2 * edge, high = self.bounds.size.height - 2 * (edge - 2);
    CGFloat more = self.plain ? 1 : MIN(1.35, [UIFontMetrics.defaultMetrics scaledValueForValue:100 compatibleWithTraitCollection:self.traitCollection] / 100);
    NSString *longest = @"";
    for (NSString *w in [self.name componentsSeparatedByString:@" "]) if (w.length > longest.length) longest = w;
    self.label.attributedText = nil;
    for (int form = 0; form < 3; form++) for (NSNumber *n in @[@30, @26, @23, @20, @17, @15, @13, @11.5]) {
        CGFloat size = n.doubleValue * more;
        BOOL alone = form == 2;
        if (size < 11 || (form && size > 17)) continue;
        UIFont *bold = [UIFont systemFontOfSize:size weight:UIFontWeightBold], *light = [UIFont systemFontOfSize:MAX(11, size * 0.8) weight:UIFontWeightMedium];
        if (!alone && [longest sizeWithAttributes:@{NSFontAttributeName: bold}].width > room) continue;
        if ([self.value sizeWithAttributes:@{NSFontAttributeName: light}].width > room) continue;
        NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:alone ? @"" : [self.name stringByAppendingString:form ? @" " : @"\n"] attributes:@{NSFontAttributeName: bold}];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:self.value ?: @"" attributes:@{NSFontAttributeName: light}]];
        CGSize need = [s boundingRectWithSize:CGSizeMake(MAX(1, room), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size;
        if (need.height > high || need.width > room) continue;
        self.label.attributedText = s;
        self.label.frame = CGRectMake(edge, edge - 2, room, ceil(need.height));
        return;
    }
}
@end

@interface SovPortraitMap : UIView
@property (nonatomic, assign) BOOL plain;    // for a picture: dark, and in one size, whatever the phone is set to
@property (nonatomic, copy) NSArray<NSNumber *> *shares;
@end
@implementation SovPortraitMap {
    NSArray<SovPortraitTile *> *_tiles;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 10;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitImage;
    }
    return self;
}
// names: the topics with a tile of their own, then "Everything else".
- (void)setNames:(NSArray<NSString *> *)names {
    for (UIView *t in _tiles) [t removeFromSuperview];
    NSMutableArray *made = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        SovPortraitTile *t = [SovPortraitTile new];
        t.name = names[i];
        t.plain = self.plain;
        NSInteger color = [names[i] isEqualToString:@"Everything else"] ? 5 : (NSInteger)i;
        UITraitCollection *dark = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        t.backgroundColor = self.plain ? [tileColor(color) resolvedColorWithTraitCollection:dark] : tileColor(color);
        t.label.textColor = self.plain ? [tileInk(color) resolvedColorWithTraitCollection:dark] : tileInk(color);
        [self addSubview:t];
        [made addObject:t];
    }
    _tiles = made;
}
- (void)setShares:(NSArray<NSNumber *> *)shares {
    _shares = [shares copy];
    long left = 100;
    NSMutableArray *spoken = [NSMutableArray array];
    for (NSUInteger i = 0; i < _tiles.count && i < shares.count; i++) {
        BOOL last = [_tiles[i].name isEqualToString:@"Everything else"];
        // The last share is what the others leave of 100, so they add up.
        _tiles[i].value = last ? [NSString stringWithFormat:@"%ld%%", MAX(1, left)] : percent(shares[i].doubleValue);
        left -= lround(shares[i].doubleValue * 100);
        if (shares[i].doubleValue > 0) [spoken addObject:[NSString stringWithFormat:@"%@ %@", _tiles[i].name, _tiles[i].value]];
        [_tiles[i] setNeedsLayout];
    }
    self.accessibilityLabel = [spoken componentsJoinedByString:@", "];
    [self setNeedsLayout];
}
- (BOOL)named {   // every topic has its name on it
    for (SovPortraitTile *t in _tiles) { [t layoutIfNeeded]; if (!t.named) return NO; }
    return YES;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    // Cut as if it were narrower and then stretched: words need wide pieces.
    const CGFloat stretch = 1.7;
    CGRect whole = CGRectInset(self.bounds, -1, -1);
    NSArray<NSValue *> *rects = cut(self.shares, CGRectMake(0, 0, whole.size.width / stretch, whole.size.height));
    for (NSUInteger i = 0; i < _tiles.count && i < rects.count; i++) {
        CGRect r = rects[i].CGRectValue;
        r = CGRectMake(whole.origin.x + r.origin.x * stretch, whole.origin.y + r.origin.y, r.size.width * stretch, r.size.height);
        _tiles[i].frame = r.size.width > 2 && r.size.height > 2 ? CGRectInset(r, 1, 1) : CGRectMake(CGRectGetMidX(r), CGRectGetMidY(r), 0, 0);
        _tiles[i].alpha = _tiles[i].frame.size.width > 0;
    }
}
@end

#pragma mark - Day by day

@interface SovPortraitColumn : UIAccessibilityElement
@property (nonatomic, copy) void (^tap)(void);
@end
@implementation SovPortraitColumn
- (BOOL)accessibilityActivate { if (self.tap) self.tap(); return self.tap != nil; }
@end

// One column a day, all of the same height, cut into the same topics as the map. Tap or
// drag to see one day; a second tap goes back.
@interface SovPortraitDays : UIControl
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *columns;   // empty: too few videos that day
@property (nonatomic, copy) NSArray<NSString *> *labels, *names;
@property (nonatomic, assign) BOOL gray;                               // the last piece is everything else
@property (nonatomic, assign) NSInteger picked;                        // -1: none
@property (nonatomic, copy) void (^onPick)(NSInteger);
@end
@implementation SovPortraitDays {
    NSInteger _first;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _picked = -1;
        [self.heightAnchor constraintEqualToConstant:104].active = YES;
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self setNeedsDisplay]; }
- (void)setPicked:(NSInteger)p { _picked = p; [self setNeedsDisplay]; [self setNeedsLayout]; }
- (CGFloat)p_slot { return self.bounds.size.width / MAX(1, self.columns.count); }
- (void)drawRect:(CGRect)r {
    CGFloat slot = [self p_slot], width = MIN(30, floor(slot * 0.72)), high = self.bounds.size.height - 20;
    UIFont *font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2] scaledFontForFont:[UIFont systemFontOfSize:11] maximumPointSize:14];
    for (NSUInteger i = 0; i < self.columns.count; i++) {
        NSArray<NSNumber *> *c = self.columns[i];
        CGFloat x = slot * i + (slot - width) / 2;
        BOOL on = self.picked == (NSInteger)i, faint = self.picked >= 0 && !on;
        if (!c.count) {
            [UIColor.tertiarySystemFillColor setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, high - 4, width, 4) cornerRadius:2] fill];
        }
        CGContextSaveGState(UIGraphicsGetCurrentContext());
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, 0, width, high) cornerRadius:4] addClip];
        CGFloat bottom = high;                                   // the largest topic stands on the ground
        for (NSUInteger k = 0; k < c.count; k++) {
            CGFloat h = high * c[k].doubleValue;
            if (h <= 0) continue;
            UIColor *color = tileColor(self.gray && k == c.count - 1 ? 5 : (NSInteger)k);
            [faint ? [color colorWithAlphaComponent:0.35] : color setFill];
            CGFloat gap = bottom - h > 0.5 ? MIN(2, h / 2) : 0;
            UIRectFill(CGRectMake(x, bottom - h + gap, width, h - gap));
            bottom -= h;
        }
        CGContextRestoreGState(UIGraphicsGetCurrentContext());
        NSString *label = i < self.labels.count ? self.labels[i] : @"";
        NSDictionary *ink = @{NSFontAttributeName: on ? [UIFont systemFontOfSize:font.pointSize weight:UIFontWeightBold] : font, NSForegroundColorAttributeName: on ? UIColor.labelColor : UIColor.secondaryLabelColor};
        CGFloat w = [label sizeWithAttributes:ink].width;
        [label drawAtPoint:CGPointMake(slot * i + (slot - w) / 2, high + 4) withAttributes:ink];
    }
}
- (NSInteger)p_index:(UITouch *)t {
    NSInteger n = self.columns.count;
    return n ? MAX(0, MIN(n - 1, (NSInteger)([t locationInView:self].x / [self p_slot]))) : -1;
}
- (void)p_pick:(NSInteger)i {
    if (i == self.picked || (i >= 0 && !self.columns[i].count)) return;
    self.picked = i;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onPick) self.onPick(i);
}
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    _first = self.picked;
    [self p_pick:[self p_index:t]];
    return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e { [self p_pick:[self p_index:t]]; return YES; }
- (void)endTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    if (t && _first == self.picked && [self p_index:t] == _first) [self p_pick:-1];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {   // the page still scrolls
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self];
    return fabs(v.y) > fabs(v.x);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    NSMutableArray *all = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.columns.count && i < self.names.count; i++) {
        SovPortraitColumn *c = [[SovPortraitColumn alloc] initWithAccessibilityContainer:self];
        BOOL some = self.columns[i].count > 0;
        c.accessibilityLabel = some ? self.names[i] : [self.names[i] stringByAppendingString:@", too few videos"];
        c.accessibilityTraits = some ? UIAccessibilityTraitButton | (self.picked == (NSInteger)i ? UIAccessibilityTraitSelected : 0) : UIAccessibilityTraitStaticText;
        c.accessibilityFrameInContainerSpace = CGRectMake([self p_slot] * i, 0, [self p_slot], self.bounds.size.height);
        __weak SovPortraitDays *weak = self;
        if (some) c.tap = ^{ [weak p_pick:weak.picked == (NSInteger)i ? -1 : (NSInteger)i]; };
        [all addObject:c];
    }
    self.accessibilityElements = all;
}
@end

#pragma mark - The screen

@interface SovPortraitScreen ()
@property (nonatomic, strong) UIStackView *page;
@property (nonatomic, strong) UIBarButtonItem *share;
@property (nonatomic, strong) SovPortrait *portrait;
@end

@implementation SovPortraitScreen

+ (void)presentFrom:(UIViewController *)from {
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    SovPortraitScreen *s = [SovPortraitScreen new];
    __weak UIViewController *weak = s;
    s.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    [from presentViewController:sovNav(s) animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"What TikTok thinks of you";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    __weak SovPortraitScreen *weak = self;
    self.share = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"] style:UIBarButtonItemStylePlain target:self action:@selector(sharePicture)];
    self.share.accessibilityLabel = @"Share as a picture";
    self.share.enabled = NO;
    self.navigationItem.rightBarButtonItem = self.share;

    self.page = stack(UILayoutConstraintAxisVertical, 16, @[]);
    self.page.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    [scroll addSubview:self.page];
    NSLayoutConstraint *wide = [self.page.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32];
    wide.priority = 999;   // gives way only to the limit for wide screens
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor], [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.page.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12],
        [self.page.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [self.page.centerXAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.centerXAnchor],
        [self.page.leadingAnchor constraintGreaterThanOrEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [self.page.widthAnchor constraintLessThanOrEqualToConstant:640],
        wide,
    ]];
    [SovPortrait readFrom:SovereignJournal.shared then:^(SovPortrait *p) { [weak show:p]; }];
}

- (void)sharePicture {
    UIImage *picture = [SovPortraitPoster pictureOf:self.portrait];
    if (!picture) return;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[picture] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = self.share;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)show:(SovPortrait *)p {
    self.portrait = p;
    self.share.enabled = p.ready;
    for (UIView *v in self.page.arrangedSubviews) [v removeFromSuperview];
    if (!p.ready) { [self showNothing:p]; return; }
    void (^add)(UIView *) = ^(UIView *v) { if (v) [self.page addArrangedSubview:v]; };
    add([self hero:p]);
    if (p.topics.count) add([self topics:p]);
    if (p.reasons.count) add([self reasons:p]);
    if (p.expected >= 0) add([self expects:p]);
    if (p.miss || p.comparable) add([self miss:p]);
    if (p.pushed.count || p.nobody) add([self pushed:p]);
    if (p.waiting.count) add([self waiting:p]);
    UILabel *foot = small(@"TikTok sends topics, reasons and guesses with every video. It doesn\u2019t say how it comes up with them. Everything on this screen stays on your phone.");
    foot.textAlignment = NSTextAlignmentCenter;
    add(foot);
}

- (void)showNothing:(SovPortrait *)p {
    NSInteger most = 0;
    for (NSArray *w in p.waiting) if ([w[2 < w.count ? 2 : 1] integerValue] == kNeed) most = MAX(most, [w[1] integerValue]);
    BOOL on = [SovereignPortrait isOn];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:on ? @"person.crop.square" : @"eye.slash" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleLargeTitle]]];
    icon.tintColor = UIColor.tertiaryLabelColor;
    UILabel *title = say(!on ? @"History is off" : [videosText(kNeed - most) stringByAppendingString:@" to go"], UIFontTextStyleHeadline, UIColor.labelColor, UIFontWeightSemibold);
    UILabel *words = say(!on ? ([SovereignJournal isOn] ? @"Turn on \u201CRemember what TikTok expects\u201D in Sovereign settings to see what TikTok thinks of you." : @"Turn on \u201CRemember videos\u201D in Sovereign settings to see what TikTok thinks of you.")
                                : [NSString stringWithFormat:@"TikTok sends its topics, reasons and expectations with every video. Watch %ld in For You and you\u2019ll see something here.", (long)kNeed],
                         UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, UIFontWeightRegular);
    title.textAlignment = words.textAlignment = NSTextAlignmentCenter;
    UIStackView *all = stack(UILayoutConstraintAxisVertical, 8, @[icon, title, words]);
    if (on) {
        UIProgressView *bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        bar.progress = (double)most / kNeed;
        bar.progressTintColor = counted();
        [bar.widthAnchor constraintEqualToConstant:200].active = YES;
        bar.accessibilityLabel = [NSString stringWithFormat:@"%ld of %@", (long)most, videosText(kNeed)];
        [all addArrangedSubview:bar];
        [all setCustomSpacing:20 afterView:words];
    }
    all.alignment = UIStackViewAlignmentCenter;
    all.layoutMargins = UIEdgeInsetsMake(130, 16, 0, 16);
    all.layoutMarginsRelativeArrangement = YES;
    [self.page addArrangedSubview:all];
}

- (UIView *)hero:(SovPortrait *)p {
    UIStackView *s = stack(UILayoutConstraintAxisVertical, 4, @[]);
    if (p.headline) {
        UILabel *big = say(p.headline, UIFontTextStyleLargeTitle, UIColor.labelColor, UIFontWeightBold);
        big.accessibilityTraits |= UIAccessibilityTraitHeader;
        [s addArrangedSubview:big];
    }
    UILabel *when = say([NSString stringWithFormat:@"%@, %@ in For You.", since(p), videosText(p.videos)], UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, UIFontWeightRegular);
    [s addArrangedSubview:when];
    [s setCustomSpacing:12 afterView:when];
    UIStackView *(^key)(UIColor *, NSString *) = ^(UIColor *color, NSString *words) {
        UIStackView *k = stack(UILayoutConstraintAxisHorizontal, 7, @[dot(color), small(words)]);
        k.alignment = UIStackViewAlignmentCenter;
        return k;
    };
    UIStackView *keys = stack(huge(self.traitCollection) ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal, huge(self.traitCollection) ? 4 : 18, @[key(theirs(), @"TikTok\u2019s own number"), key(counted(), @"Counted on your phone"), [UIView new]]);
    [s addArrangedSubview:keys];
    s.layoutMargins = UIEdgeInsetsMake(4, 4, 0, 4);
    s.layoutMarginsRelativeArrangement = YES;
    return s;
}

- (UIView *)topics:(SovPortrait *)p {
    NSMutableArray *names = [NSMutableArray array];
    for (NSInteger i = 0; i < p.large; i++) [names addObject:p.topics[i].name];
    BOOL more = p.rest > 0;
    if (more) [names addObject:@"Everything else"];
    NSArray<NSNumber *> *(^pieces)(NSArray<NSNumber *> *) = ^(NSArray<NSNumber *> *shares) {
        NSMutableArray *out = [[shares subarrayWithRange:NSMakeRange(0, p.large)] mutableCopy];
        if (more) [out addObject:[[shares subarrayWithRange:NSMakeRange(p.large, shares.count - p.large)] valueForKeyPath:@"@sum.doubleValue"]];
        return out;
    };
    NSArray<NSNumber *> *whole = pieces([p.topics valueForKey:@"share"]);
    NSString *note = [NSString stringWithFormat:@"TikTok\u2019s topics on %@, counted here.", videosText(p.tagged)];
    UILabel *said = say(note, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, UIFontWeightRegular);
    UILabel *head = say(@"What TikTok fills your feed with", UIFontTextStyleHeadline, UIColor.labelColor, UIFontWeightRegular);
    head.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *s = stack(UILayoutConstraintAxisVertical, 14, @[head, said]);
    [s setCustomSpacing:2 afterView:head];
    [s setCustomSpacing:12 afterView:said];

    BOOL big = huge(self.traitCollection);   // the words of a map cannot grow that far
    SovPortraitMap *map = nil;
    if (!big) {
        map = [SovPortraitMap new];
        [map setNames:names];
        map.shares = whole;
        [map.heightAnchor constraintEqualToConstant:p.topics.count > 1 ? 236 : 110].active = YES;
        [s addArrangedSubview:map];
    }
    if (map && p.days.count) {
        SovPortraitDays *days = [SovPortraitDays new];
        NSMutableArray *columns = [NSMutableArray array], *labels = [NSMutableArray array], *spoken = [NSMutableArray array];
        for (SovPortraitDay *d in p.days) {
            [columns addObject:d.shares ? pieces(d.shares) : @[]];
            [labels addObject:spell(d.day, p.days.count > 8 ? @"EEEEE" : @"EEE")];
            [spoken addObject:spell(d.day, @"EEEEdMMMM")];
        }
        days.gray = more; days.columns = columns; days.labels = labels; days.names = spoken;
        __weak SovPortraitMap *weakMap = map;
        __weak UILabel *weakSaid = said;
        days.onPick = ^(NSInteger i) {
            weakMap.shares = i < 0 ? whole : columns[i];
            weakSaid.attributedText = sovWhole(i < 0 ? note : [NSString stringWithFormat:@"%@: %@ with a topic.", spoken[i], videosText(p.days[i].count)]);
            if (UIAccessibilityIsReduceMotionEnabled()) return;
            [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{ [weakMap layoutIfNeeded]; } completion:nil];
        };
        [s addArrangedSubview:days];
    }

    if (p.movedSince) {
        NSArray<SovPortraitTopic *> *moved = [[p.topics filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"moved == YES"]] sortedArrayUsingComparator:^NSComparisonResult(SovPortraitTopic *a, SovPortraitTopic *b) {
            return [@(fabs(b.now - b.was)) compare:@(fabs(a.now - a.was))];
        }];
        UIStackView *lines = stack(UILayoutConstraintAxisVertical, 6, @[]);
        for (SovPortraitTopic *t in [moved subarrayWithRange:NSMakeRange(0, MIN(3, moved.count))]) {
            UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:t.now > t.was ? @"arrow.up.right" : @"arrow.down.right" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleSubheadline]]];
            arrow.tintColor = UIColor.secondaryLabelColor;
            [arrow setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [arrow setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            UIStackView *line = stack(UILayoutConstraintAxisHorizontal, 8, @[arrow, say([NSString stringWithFormat:@"%@ went from %@ to %@ since %@.", t.name, percent(t.was), percent(t.now), spell(p.movedSince, @"EEEE")], UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightRegular)]);
            line.alignment = UIStackViewAlignmentFirstBaseline;
            [lines addArrangedSubview:line];
        }
        if (!moved.count) [lines addArrangedSubview:say([NSString stringWithFormat:@"Your mix of topics hasn\u2019t really changed since %@.", spell(p.movedSince, @"EEEE")], UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightRegular)];
        [lines addArrangedSubview:small([NSString stringWithFormat:@"%@ since then, compared to %@ before.", videosText(p.after), videosText(p.before)])];
        [s addArrangedSubview:lines];
    }

    NSMutableArray *fine = [NSMutableArray array];
    NSMutableArray *folded = [NSMutableArray array];
    for (SovPortraitTopic *t in [p.topics subarrayWithRange:NSMakeRange(0, p.large)]) if (t.with.count)
        [folded addObject:[NSString stringWithFormat:@"%@ with %@", listed([t.with subarrayWithRange:NSMakeRange(0, MIN(3, t.with.count))]), t.name]];
    if (folded.count) [fine addObject:[NSString stringWithFormat:@"TikTok mostly sends %@, so they count as one.", [folded componentsJoinedByString:@", and "]]];
    [fine addObject:@"If a video has two topics, it counts half for each."];
    if (p.untagged) [fine addObject:[NSString stringWithFormat:@"%@ came without a topic.", videosText(p.untagged)]];

    UIStackView *list = stack(UILayoutConstraintAxisVertical, 0, @[]);
    for (SovPortraitTopic *t in p.topics) [list addArrangedSubview:[kit() p_row:t.name value:percent(t.share) symbol:nil color:nil share:t.share / p.topics[0].share tap:nil]];
    list.hidden = !big;
    [s addArrangedSubview:list];
    if (!big && p.topics.count > 1) {
        UIButton *open = [UIButton buttonWithType:UIButtonTypeSystem];
        open.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        open.titleLabel.adjustsFontForContentSizeCategory = YES;
        open.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        [open.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        NSString *all = [NSString stringWithFormat:p.topics.count == 2 ? @"Both topics" : @"All %ld topics", (long)p.topics.count];
        [open setTitle:all forState:UIControlStateNormal];
        __weak UIButton *weakOpen = open;
        __weak UIStackView *weakList = list, *weakAll = s;
        [open addAction:[UIAction actionWithHandler:^(UIAction *a) {
            void (^turn)(void) = ^{ weakList.hidden = !weakList.hidden; [weakAll.window layoutIfNeeded]; };
            if (UIAccessibilityIsReduceMotionEnabled()) turn(); else [UIView animateWithDuration:0.25 animations:turn];
            [weakOpen setTitle:weakList.hidden ? all : @"Fewer" forState:UIControlStateNormal];
        }] forControlEvents:UIControlEventTouchUpInside];
        [s addArrangedSubview:open];
        [s setCustomSpacing:0 afterView:open];
    }
    [s addArrangedSubview:small([fine componentsJoinedByString:@" "])];
    return [kit() p_card:s];
}

- (UIView *)reasons:(SovPortrait *)p {
    NSMutableArray *rows = [NSMutableArray array];
    for (SovPortraitReason *r in [p.reasons subarrayWithRange:NSMakeRange(0, MIN(5, p.reasons.count))])
        [rows addObject:[kit() p_row:quoted(r.text) value:percent((double)r.count / p.explained) symbol:nil color:nil share:(double)r.count / p.explained tap:nil]];
    return [kit() p_card:@"Why TikTok says it shows you videos" note:[NSString stringWithFormat:@"TikTok\u2019s own words. Counted on %@, one or two reasons each.", videosText(p.explained)] rows:rows];
}

- (UIView *)expects:(SovPortrait *)p {
    NSMutableArray *rows = [NSMutableArray arrayWithObject:[SovPortraitBars title:@"How long you watch a video" bars:stayBars(p.expected, p.stayed)]];
    double most = MAX(0.01, MAX(p.finish, MAX(p.finished, MAX(p.comments, p.like))));   // one scale for all the chances
    if (p.finish >= 0) [rows addObject:[SovPortraitBars title:@"You\u2019ll watch to the end" bars:@[@[theirs(), @(p.finish / most), chanceText(p.finish), @"expected"], @[counted(), @(p.finished / most), percent(p.finished), @"counted"]]]];
    if (p.comments >= 0) [rows addObject:[SovPortraitBars title:@"You\u2019ll open the comments" bars:@[@[theirs(), @(p.comments / most), chanceText(p.comments), @"expected"]]]];
    if (p.like >= 0) [rows addObject:[SovPortraitBars title:@"You\u2019ll like it" bars:@[@[theirs(), @(p.like / most), chanceText(p.like), @"expected"]]]];
    if (p.hopes.count) {
        UILabel *head = say(@"What TikTok expects you to watch the longest", UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightSemibold);
        head.accessibilityTraits |= UIAccessibilityTraitHeader;
        UIStackView *list = stack(UILayoutConstraintAxisVertical, 7, @[head]);
        for (SovPortraitHope *h in p.hopes) {
            UILabel *a = say(h.what, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, UIFontWeightRegular), *b = say(nil, UIFontTextStyleSubheadline, UIColor.labelColor, UIFontWeightRegular);
            NSMutableAttributedString *both = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@, %@\n", h.topic, h.value] attributes:@{NSFontAttributeName: b.font, NSForegroundColorAttributeName: UIColor.labelColor}];
            [both appendAttributedString:[[NSAttributedString alloc] initWithString:[@"over " stringByAppendingString:videosText(h.count)] attributes:@{NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote], NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
            b.attributedText = both;
            BOOL tall = huge(self.traitCollection);
            if (!tall) { b.textAlignment = NSTextAlignmentRight; a.numberOfLines = 1; }
            [a setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [a setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            UIStackView *line = stack(tall ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal, tall ? 0 : 12, @[a, b]);
            line.alignment = tall ? UIStackViewAlignmentLeading : UIStackViewAlignmentFirstBaseline;
            line.isAccessibilityElement = YES;
            line.accessibilityLabel = [NSString stringWithFormat:@"%@: %@, %@, over %@", h.what, h.topic, h.value, videosText(h.count)];
            [list addArrangedSubview:line];
        }
        [rows addObject:list];
    }
    NSMutableArray *fine = [NSMutableArray array];
    if (p.finish >= 0) [fine addObject:[NSString stringWithFormat:@"Watched to the end means it was on screen at least as long as the video lasts, for %@ that aren\u2019t photos.", videosText(p.timed)]];
    if (p.chances >= kNeed && p.chances != p.guessed) [fine addObject:[NSString stringWithFormat:@"Comments and likes are from %@.", videosText(p.chances)]];
    if (fine.count) [rows addObject:small([fine componentsJoinedByString:@" "])];
    UIStackView *s = stack(UILayoutConstraintAxisVertical, 16, rows);
    return [kit() p_card:@"What TikTok expects you to do" note:[NSString stringWithFormat:@"TikTok\u2019s guess for each of %@, on average, and what you did.", videosText(p.guessed)] rows:@[s]];
}

- (UIView *)miss:(SovPortrait *)p {
    SovPortraitMiss *m = p.miss;
    if (!m) return [kit() p_card:@"What TikTok gets the most wrong about you" note:@"Nothing stands out. For every topic and reason with at least ten videos, TikTok\u2019s guess was pretty close, or it\u2019s too hard to tell." rows:@[]];
    UILabel *what = say(m.reason ? quoted(m.text) : m.text, m.reason ? UIFontTextStyleTitle3 : UIFontTextStyleTitle1, UIColor.labelColor, UIFontWeightBold);
    double times = m.stayed / m.expected;
    NSString *much = times > 1 ? [NSString stringWithFormat:times < 9.95 ? @"%.1f times as long as" : @"%.0f times as long as", times] : [NSString stringWithFormat:@"%@ of the time", percent(times)];
    NSString *words = m.reason ? [NSString stringWithFormat:@"When TikTok gives this reason, you watch %@ TikTok expects. Counted from %@.", much, videosText(m.count)]
                               : [NSString stringWithFormat:@"You watch %@ TikTok expects. Counted from %@.", much, videosText(m.count)];
    UIStackView *s = stack(UILayoutConstraintAxisVertical, 12, @[what, [SovPortraitBars title:nil bars:stayBars(m.expected, m.stayed)], say(words, UIFontTextStyleSubheadline, UIColor.secondaryLabelColor, UIFontWeightRegular)]);
    return [kit() p_card:@"What TikTok gets the most wrong about you" note:nil rows:@[s]];
}

- (UIView *)pushed:(SovPortrait *)p {
    if (!p.pushed.count) return [kit() p_card:@"Creators TikTok keeps sending you" note:[NSString stringWithFormat:@"There\u2019s nobody you always skip. You watched at least one video from every creator TikTok showed you %ld times or more.", (long)kAgain] rows:@[]];
    NSMutableArray *rows = [NSMutableArray array];
    __weak SovPortraitScreen *weak = self;
    for (SovPortraitCreator *c in [p.pushed subarrayWithRange:NSMakeRange(0, MIN(5, p.pushed.count))]) {
        BOOL muted = [[SovereignRules shared] ruleLike:[SovRule ruleFromText:[@"@" stringByAppendingString:c.handle]]] != nil;
        [rows addObject:[kit() p_row:[@"@" stringByAppendingString:c.handle] value:muted ? @"Muted" : [NSString stringWithFormat:@"%@, %@ each", videosText(c.count), sovDuration(c.seconds)]
                              symbol:nil color:nil share:-1 tap:^{ [weak choose:c muted:muted]; }]];
    }
    return [kit() p_card:@"Creators TikTok keeps sending you" note:[NSString stringWithFormat:@"TikTok showed you at least %ld videos from each of these creators. You left every video within %ld seconds, and you don\u2019t follow them.", (long)kAgain, (long)kStay] rows:rows];
}

- (void)choose:(SovPortraitCreator *)c muted:(BOOL)muted {
    NSString *name = [@"@" stringByAppendingString:c.handle];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 0, 0);
    [a addAction:[UIAlertAction actionWithTitle:@"Show the videos" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [SovJournalFind presentFrom:self search:name]; }]];
    if ([SovereignManager on:@"sov_rules"] && !muted) [a addAction:[UIAlertAction actionWithTitle:[@"Mute " stringByAppendingString:name] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        SovRule *r = [SovRule ruleFromText:name];
        if (!r) return;
        r.userID = c.uid;
        [[SovereignRules shared] add:@[r] saying:[@"Muted " stringByAppendingString:name]];
        [self show:self.portrait];
        sovJournalToast([NSString stringWithFormat:@"%@ is muted in For You.", name], self.view, ^{
            [[SovereignRules shared] remove:@[r] saying:nil];
            [self show:self.portrait];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

// What is not shown yet, and what it takes.
- (UIView *)waiting:(SovPortrait *)p {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *w in p.waiting) {
        NSString *value = w.count > 2 ? [NSString stringWithFormat:@"%@ of %@", w[1], videosText([w[2] integerValue])] : [@"from " stringByAppendingString:spell([w[1] integerValue], @"EEEE")];
        [rows addObject:[kit() p_row:w[0] value:value symbol:nil color:nil share:-1 tap:nil]];
    }
    return [kit() p_card:@"Sovereign is still counting" note:@"You\u2019ll see this once you\u2019ve watched enough videos." rows:rows];
}
@end

#pragma mark - The picture

@implementation SovPortraitPoster

// Always dark, always this size, whatever the phone is set to. In the first person: it is
// you who shows it. Creators never appear, and a reason only if it holds no name.
+ (UIView *)viewOf:(SovPortrait *)p {
    CGRect page = CGRectMake(0, 0, 360, 640);
    UIView *v = [[UIView alloc] initWithFrame:page];
    v.backgroundColor = hex(0x101114);
    const CGFloat side = 24, wide = page.size.width - 2 * side;
    UILabel *(^put)(NSAttributedString *, CGFloat) = ^(NSAttributedString *s, CGFloat y) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(side, y, wide, ceil([s boundingRectWithSize:CGSizeMake(wide, 900) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height) + 1)];
        l.numberOfLines = 0;
        l.attributedText = s;
        [v addSubview:l];
        return l;
    };
    NSAttributedString *(^ink)(NSString *, CGFloat, UIFontWeight, UIColor *) = ^(NSString *s, CGFloat size, UIFontWeight weight, UIColor *color) {
        return [[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:size weight:weight], NSForegroundColorAttributeName: color}];
    };
    UIColor *pale = hex(0x9C9CA3), *pink = hex(0xE8609B), *blue = hex(0x338CED);
    CGFloat top = CGRectGetMaxY(put(ink(@"What TikTok\nthinks of me", 34, UIFontWeightHeavy, UIColor.whiteColor), 30).frame) + 16;

    // From the bottom up, so that the map takes what is left.
    CGFloat floor = page.size.height - 24;
    NSString *days = p.first == p.last ? spell(p.last, @"dMMMMyyyy") : [NSString stringWithFormat:@"%@ to %@", spell(p.first, p.first / 10000 == p.last / 10000 ? @"dMMM" : @"dMMMyyyy"), spell(p.last, @"dMMMyyyy")];
    UILabel *foot = put(ink([NSString stringWithFormat:@"TikTok\u2019s topics, reasons and guesses, from %@, %@. My time is counted on my phone.", videosText(p.videos), days], 10.5, UIFontWeightRegular, pale), 0);
    foot.frame = CGRectOffset(foot.frame, 0, floor - foot.frame.size.height);
    floor = CGRectGetMinY(foot.frame) - 16;

    NSMutableArray<UIView *> *blocks = [NSMutableArray array];
    // A small heading, a line in large type, and up to two bars.
    void (^block)(NSString *, NSString *, CGFloat, NSArray<NSArray *> *) = ^(NSString *head, NSString *line, CGFloat size, NSArray<NSArray *> *bars) {
        UIView *b = [[UIView alloc] initWithFrame:CGRectMake(side, 0, wide, 0)];
        CGFloat y = 0;
        for (NSAttributedString *s in @[ink(head, 12, UIFontWeightSemibold, pale), line ? ink(line, size, UIFontWeightBold, UIColor.whiteColor) : NSNull.null]) {
            if ((id)s == NSNull.null) continue;
            UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, y, wide, ceil([s boundingRectWithSize:CGSizeMake(wide, 900) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height) + 1)];
            l.numberOfLines = 0;
            l.attributedText = s;
            [b addSubview:l];
            y = CGRectGetMaxY(l.frame) + 3;
        }
        for (NSArray *x in bars) {
            UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(-4, y + 4, 4 + MAX(3, wide * 0.55 * [x[1] doubleValue]), 12)];   // flat where it starts: the block cuts it off
            bar.backgroundColor = x[0];
            bar.layer.cornerRadius = 3.5;
            [b addSubview:bar];
            NSMutableAttributedString *s = [ink(x[2], 14, UIFontWeightSemibold, UIColor.whiteColor) mutableCopy];
            [s appendAttributedString:ink([@"  " stringByAppendingString:x[3]], 13, UIFontWeightRegular, pale)];
            UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(CGRectGetMaxX(bar.frame) + 7, y, wide - CGRectGetMaxX(bar.frame) - 7, 20)];
            l.attributedText = s;
            [b addSubview:l];
            y += 20;
        }
        b.frame = CGRectMake(side, 0, wide, y);
        b.clipsToBounds = YES;
        [blocks addObject:b];
    };
    NSArray *(^mine)(double, double) = ^(double expected, double stayed) {
        double longest = MAX(1, MAX(expected, stayed));
        return @[@[pink, @(expected / longest), sovDuration(expected), @"it expects"], @[blue, @(stayed / longest), sovDuration(stayed), @"I watch for"]];
    };
    SovPortraitReason *reason = nil;
    for (SovPortraitReason *r in p.reasons) if (r.nameless) { reason = r; break; }
    if (reason) block([NSString stringWithFormat:@"TikTok\u2019s reason for %@ of them", percent((double)reason.count / p.explained)], quoted(reason.text), 15, nil);
    if (p.expected >= 0) block(@"How long I watch a video", nil, 0, mine(p.expected, p.stayed));
    if (p.miss.nameless) block(@"What TikTok gets the most wrong about you", p.miss.reason ? quoted(p.miss.text) : p.miss.text, p.miss.reason ? 15 : 22, mine(p.miss.expected, p.miss.stayed));
    for (UIView *b in blocks.reverseObjectEnumerator) {
        b.frame = CGRectOffset(b.frame, 0, floor - b.frame.size.height);
        [v addSubview:b];
        floor = CGRectGetMinY(b.frame) - 16;
    }
    if (p.topics.count) {
        top = CGRectGetMaxY(put(ink(@"What TikTok fills my feed with", 12, UIFontWeightSemibold, pale), top - 4).frame) + 5;
        SovPortraitMap *map = [[SovPortraitMap alloc] initWithFrame:CGRectMake(side, top, wide, MAX(80, floor - top))];
        map.plain = YES;
        // There is no list to look a topic up in, so each piece has to carry its name.
        for (NSInteger n = p.large; n > 0; n--) {
            NSMutableArray *names = [NSMutableArray array], *shares = [NSMutableArray array];
            double rest = 1;
            for (NSInteger i = 0; i < n; i++) { [names addObject:p.topics[i].name]; [shares addObject:@(p.topics[i].share)]; rest -= p.topics[i].share; }
            if (n < (NSInteger)p.topics.count) { [names addObject:@"Everything else"]; [shares addObject:@(MAX(0, rest))]; }
            [map setNames:names];
            map.shares = shares;
            [map layoutIfNeeded];
            if (map.named) break;
        }
        [v addSubview:map];
    }
    return v;
}

+ (UIImage *)pictureOf:(SovPortrait *)p {
    if (!p.ready) return nil;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new];
    f.scale = 3;
    f.opaque = YES;
    UIView *v = [self viewOf:p];
    [v layoutIfNeeded];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:v.bounds.size format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) { [v.layer renderInContext:c.CGContext]; }];
}
@end
