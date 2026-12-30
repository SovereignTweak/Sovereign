#import "SovereignCopies.h"
#import "SovereignManager.h"

static NSString *const kOn = @"sov_copies";
static NSString *const kColumn = @"copyGroup";     // only when it is not the video's own number
static const NSUInteger kHalf = 10000;             // two of these are kept, see p_put

#pragma mark - Numbers

// The upper half of a TikTok number is when it was made, in seconds. "", "0" and
// anything else that is not such a number is 0.
static unsigned long long sovNumber(id v) {
    NSString *s = [v isKindOfClass:[NSString class]] ? v : [v isKindOfClass:[NSNumber class]] ? [v stringValue] : nil;
    if (!s.length || s.length > 19) return 0;
    unsigned long long n = 0;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return 0;
        n = n * 10 + (c - '0');
    }
    return n >> 32 > 1400000000ULL ? n : 0;
}
static NSDate *sovMade(unsigned long long n) { return [NSDate dateWithTimeIntervalSince1970:n >> 32]; }
static NSString *sovDay(NSDate *d) {
    return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterLongStyle timeStyle:NSDateFormatterNoStyle];
}

@interface SovereignCopies () {
    // group: the one of it you saw last. Under @synchronized (self).
    NSMutableDictionary<NSNumber *, NSNumber *> *_new, *_old;
    BOOL _asked;                                   // for what the history knows
    NSUInteger _round;                             // goes up when it is erased
    // Main thread: how it was before the video on screen, in case that is skipped.
    NSNumber *_group, *_before;
}
@end

@implementation SovereignCopies

+ (instancetype)shared {
    static SovereignCopies *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [self new]; });
    return c;
}

- (instancetype)init {
    if ((self = [super init])) {
        _new = [NSMutableDictionary dictionary];
        _old = [NSMutableDictionary dictionary];
    }
    return self;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @NO}];
    [SovereignJournal remember:kColumn type:@"TEXT" from:^id(id model) {
        unsigned long long group = [self groupOf:model];
        return group && group != sovNumber(sovString(model, @"itemID")) ? @(group).stringValue : nil;
    }];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self.shared selector:@selector(p_shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:self.shared selector:@selector(p_blocked:) name:SovVideoBlockedNotification object:nil];
    // After every module had its turn: the history learns its columns until it opens.
    dispatch_async(dispatch_get_main_queue(), ^{ if ([SovereignManager on:kOn]) [self.shared p_ask]; });
    // The first row moves here from the built-in list, so that the two sit together.
    [SovereignRegistry addSection:@"Repeats in your feed" rows:@[
        @{@"key": @"sov_dedupe", @"title": @"Skip videos you\u2019ve seen", @"detail": @"Sovereign remembers the last 4,000 videos you\u2019ve seen and keeps them out of For You.", @"was": @"dedupe skip already-seen"},
        @{@"key": kOn, @"title": @"Skip re-uploads of videos you\u2019ve seen", @"detail": @"Skips a video if someone else posted the same one and you\u2019ve already seen it.",
          @"note": @"This needs Remember videos. Without it, Sovereign forgets what you\u2019ve seen each time you close TikTok.", @"was": @"copies copy duplicate repost same video again"},
    ]];
}

+ (unsigned long long)groupOf:(id)model {
    if (!sovIsVideo(model) || sovBool(model, @"isAds") || sovIsLive(model)) return 0;
    unsigned long long item = sovNumber(sovString(model, @"itemID"));
    return item ? sovNumber(sovString(model, @"groupID")) ?: item : 0;
}

#pragma mark - Memory

// When one half is full it becomes the older half, and the one before it goes. So it
// never holds more than 20,000, and nothing is ever sorted or moved while you scroll.
- (void)p_put:(NSNumber *)item in:(NSNumber *)group {
    if (!item) { [_new removeObjectForKey:group]; [_old removeObjectForKey:group]; return; }
    _new[group] = item;
    if (_new.count < kHalf) return;
    _old = _new;
    _new = [NSMutableDictionary dictionary];
}

- (NSUInteger)count { @synchronized (self) { return _new.count + _old.count; } }

- (void)p_shown:(NSNotification *)n {      // also while the switch is off, or it would not know them later
    id model = n.userInfo[@"model"];
    unsigned long long group = [SovereignCopies groupOf:model];
    _group = group ? @(group) : nil;
    if (!group) return;
    if ([SovereignManager on:kOn]) [self p_ask];
    @synchronized (self) {
        _before = _new[_group] ?: _old[_group];
        [self p_put:@(sovNumber(sovString(model, @"itemID"))) in:_group];
    }
}

// Scrolled past the moment it came up: you have not seen that one.
- (void)p_blocked:(NSNotification *)n {
    if (!_group || ![n.userInfo[@"where"] isEqual:@"on screen"] || [SovereignCopies groupOf:n.userInfo[@"model"]] != _group.unsignedLongLongValue) return;
    @synchronized (self) { [self p_put:_before in:_group]; }
    _group = nil;
}

- (SovereignReason *)reasonToDrop:(id)model {
    if (![SovereignManager on:kOn]) return nil;
    unsigned long long group = [SovereignCopies groupOf:model];
    if (!group) return nil;
    [self p_ask];
    NSNumber *last;
    @synchronized (self) { last = _new[@(group)] ?: _old[@(group)]; }
    if (!last || last.unsignedLongLongValue == sovNumber(sovString(model, @"itemID"))) return nil;
    return [SovereignReason text:@"TikTok says you\u2019ve already seen this video" source:@"feed.copy"];
}

// What the history remembers, once. Until it has answered a copy can come through.
- (void)p_ask {
    if (![SovereignJournal isOn]) return;
    NSUInteger round;
    @synchronized (self) {
        if (_asked) return;
        _asked = YES;
        round = _round;
    }
    NSString *sql = [NSString stringWithFormat:@"SELECT item, %@ FROM video WHERE seen IS NOT NULL ORDER BY seen DESC LIMIT %lu", kColumn, (unsigned long)kHalf];
    [SovereignJournal.shared ask:sql with:nil then:^(NSArray<NSArray *> *rows) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            NSMutableDictionary *old = [NSMutableDictionary dictionaryWithCapacity:rows.count];
            for (NSArray *r in rows) {
                unsigned long long item = sovNumber(r[0]), group = sovNumber(r[1]) ?: item;
                if (item && !old[@(group)]) old[@(group)] = @(item);
            }
            @synchronized (self) { if (round == self->_round && !self->_old.count) self->_old = old; }
        });
    }];
}

- (void)forget:(NSString *)itemID {
    @synchronized (self) {
        if (!itemID) {
            _round++;
            [_new removeAllObjects];
            [_old removeAllObjects];
            return;
        }
        NSNumber *item = @(sovNumber(itemID));
        [_new removeObjectsForKeys:[_new allKeysForObject:item]];
        [_old removeObjectsForKeys:[_old allKeysForObject:item]];
    }
}

#pragma mark - About this video

+ (void)seenCopiesOf:(id)model then:(void (^)(NSArray<SovJournalEntry *> *))done {
    unsigned long long group = [self groupOf:model];
    if (!group || ![SovereignJournal isOn]) { done(@[]); return; }
    // The plus signs keep it from walking the index on "seen", row by row.
    NSString *sql = [NSString stringWithFormat:@"SELECT item, handle, name, photo, seen FROM video WHERE (%@=?1 OR item=?1) AND item<>?2 AND +seen IS NOT NULL ORDER BY +seen DESC LIMIT 50", kColumn];
    [SovereignJournal.shared ask:sql with:@[@(group).stringValue, sovString(model, @"itemID")] then:^(NSArray<NSArray *> *rows) {
        NSMutableArray *seen = [NSMutableArray array];
        for (NSArray *r in rows) {
            SovJournalEntry *e = [SovJournalEntry new];
            e.item = r[0];
            e.handle = r[1] == NSNull.null ? nil : r[1];
            e.name = r[2] == NSNull.null ? nil : r[2];
            e.photo = r[3] != NSNull.null && [r[3] boolValue];
            e.date = [NSDate dateWithTimeIntervalSince1970:[r[4] doubleValue]];
            [seen addObject:e];
        }
        done(seen);
    }];
}

+ (NSArray<NSArray *> *)copiesOf:(id)model seen:(NSArray<SovJournalEntry *> *)seen now:(NSDate *)now {
    NSMutableArray *rows = [NSMutableArray array];
    unsigned long long group = [self groupOf:model], item = sovNumber(sovString(model, @"itemID"));
    NSRelativeDateTimeFormatter *ago = [NSRelativeDateTimeFormatter new];
    ago.dateTimeStyle = NSRelativeDateTimeFormatterStyleNamed;
    // The group has the number of an older post. Less than a day apart, its date says nothing.
    if (group && group != item && [sovMade(item) timeIntervalSinceDate:sovMade(group)] > 86400) {
        SovJournalEntry *first = [SovJournalEntry new];
        first.item = @(group).stringValue;
        NSString *label = @"An older post";
        for (SovJournalEntry *e in seen) if ([e.item isEqual:first.item]) {
            first = e;
            label = [@"An older post, seen " stringByAppendingString:[ago localizedStringForDate:e.date relativeToDate:now]];
        }
        [rows addObject:@[label, sovDay(sovMade(group)), first]];
    }
    NSUInteger more = 0, shown = 0;
    for (SovJournalEntry *e in seen) {
        if (rows.count && [rows[0][2] isEqual:e]) continue;
        if (shown == 3) { more++; continue; }
        shown++;
        [rows addObject:@[[@"A post you saw " stringByAppendingString:[ago localizedStringForDate:e.date relativeToDate:now]],
                          e.handle ? [@"@" stringByAppendingString:e.handle] : e.name ?: @"Open", e]];
    }
    if (more) [rows addObject:@[@"Other posts you saw", @(more).stringValue]];
    return rows;
}

// AWEAwemeModel.creationInfo.usedFunctions (creation_used_functions). TikTok's app
// writes this list when a video is posted, and each word below was read out of the
// code that adds it, together with what it asks first (48.3.0):
//   -[AWERecordInformationRepoModel acc_publishRequestParams:]   beautify_used, if the record of the beauty panel says so
//   -[ACCRepoAdvanceEditorModel p_creationUseFunctionsForAweme]  editor_pro, text, subtitle, text_reading
//   +[AWEStickerRequestTracker publishRequestParams:]            hasTextAdded, textReadingAssets, hasAISticker, hasAIMeme
//   -[AWERepoTrackModel acc_publishRequestParams:]               prop, effect, filter, info_sticker, capture_green_screen, speed_change
//   +[AWEVoiceChangerRequestTracker publishRequestParams:]       voice_effect
//   +[AWEMusicRequestTracker publishRequestParams:]              noise_reducer, if isAudioEnhancerStateOn
//   -[AWERepoAIGCModel ...] text2image, -[AWERepoAILivePhotoModel ...] ai_livephoto
//   -[ACCRepoImageAlbumInfoModel ...]                            isCollageImage, isAICoverImage, usedCaptionTextGenerate, usedCaptionTextPolish
// Other words exist. They are about settings, or it is not clear what they mean.
static NSArray<NSArray<NSString *> *> *sovTools(void) {
    return @[@[@"editor_pro", @"TikTok\u2019s editor"], @[@"filter", @"filter"], @[@"beautify_used", @"beauty tool"], @[@"prop", @"camera effect"],
             @[@"effect", @"editing effect"], @[@"capture_green_screen", @"green screen"], @[@"speed_change", @"changed speed"], @[@"text", @"text"],
             @[@"subtitle", @"captions"], @[@"text_reading", @"text to speech"], @[@"info_sticker", @"stickers"], @[@"voice_effect", @"voice effect"],
             @[@"noise_reducer", @"noise reduction"], @[@"has_photo_collage", @"photo collage"]];
}
static NSArray<NSArray<NSString *> *> *sovAITools(void) {
    return @[@[@"text2image", @"image from words"], @[@"ai_livephoto", @"moving photo"], @[@"ai_sticker", @"sticker"], @[@"ai_meme", @"meme"],
             @[@"ai_photo_cover", @"cover"], @[@"ai_caption_text_generate", @"caption"], @[@"ai_caption_text_polish", @"caption, polished"]];
}
static NSString *sovNamed(NSArray *used, NSArray<NSArray<NSString *> *> *names) {
    NSMutableArray *found = [NSMutableArray array];
    for (NSArray<NSString *> *n in names) if ([used containsObject:n[0]]) [found addObject:n[1]];
    NSString *s = [found componentsJoinedByString:@", "];
    return s.length ? [[s substringToIndex:1].uppercaseString stringByAppendingString:[s substringFromIndex:1]] : nil;
}

+ (NSArray<NSArray *> *)howItWasMade:(id)model {
    NSMutableArray *rows = [NSMutableArray array];
    void (^add)(NSString *, NSString *) = ^(NSString *label, NSString *value) { if (value) [rows addObject:@[label, value]]; };
    // ContentOriginalType in TikTok's own description of the message: Undefined, Upload, Shoot, UploadAndShoot.
    NSInteger from = sovInteger(model, @"contentOriginalType");
    if (from >= 1 && from <= 3) add(@"Source", @[@"Uploaded", @"Filmed in TikTok", @"Filmed in TikTok and uploaded"][from - 1]);

    // AigcLabelType, from the same place: Unknown, Manual, Auto.
    NSInteger label = sovInteger(sovValue(model, @"aigcInfoModel"), @"aigcLabelType");
    if (label == 1 || label == 2) add(@"AI-generated", label == 1 ? @"The creator says so" : @"Labeled automatically");

    id used = sovValue(sovValue(model, @"creationInfo"), @"usedFunctions");
    if ([used isKindOfClass:[NSArray class]]) {
        add(@"AI tools", sovNamed(used, sovAITools()));
        add(@"Tools", sovNamed(used, sovTools()));
    }

    // The video a sound was taken from. music.isOriginalSound looks like the thing to
    // ask, but it was NO on 13 of 13 videos, two of them called "original sound".
    unsigned long long source = sovNumber(sovValue(sovValue(sovValue(model, @"music"), @"extraModel"), @"extractItemId"));
    unsigned long long item = sovNumber(sovString(model, @"itemID"));
    if (source && source == item) add(@"Sound", @"TikTok\u2019s own");
    else if (source && item) {
        SovJournalEntry *e = [SovJournalEntry new];
        e.item = @(source).stringValue;
        [rows addObject:@[@"Sound", [@"From a video of " stringByAppendingString:sovDay(sovMade(source))], e]];
    }
    return rows;
}

@end
