// Posts TikTok treats as the same video, against stand-ins for its model classes
// (real property names and types, see re/).
//   tests/run.sh copies
#import "../src/SovereignCopies.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWEMusicExtraModel, @property NSNumber *extractItemId;)
MODEL(AWEMusicModel, @property NSString *musicName, *authorName; @property AWEMusicExtraModel *extraModel;)
MODEL(TTKCreationInfo, @property NSArray *usedFunctions;)
MODEL(TTKAIGCInfoModel, @property NSInteger aigcLabelType; @property BOOL createByAI;)
MODEL(AWEAwemeModel, @property NSString *itemID, *groupID, *descriptionString; @property BOOL isAds; @property NSInteger awemeType, contentOriginalType;
      @property id cellRoom; @property AWEUserModel *author; @property AWEMusicModel *music; @property NSNumber *createTime;
      @property TTKCreationInfo *creationInfo; @property TTKAIGCInfoModel *aigcInfoModel;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static BOOL wait_(BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done() && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    return done();
}
// A TikTok number made n seconds after 1 December 2026.
static NSString *number(long long n) { return @((unsigned long long)(1796083200 + n) << 32 | 7).stringValue; }
static AWEAwemeModel *video(NSString *item, NSString *group) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = item; m.groupID = group;
    m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook"; m.author.userID = @"1";
    return m;
}
static NSArray *page(NSArray *list) { return [SovereignFeedFilter filter:list where:@"t"]; }
static NSArray<SovJournalEntry *> *seen(id model) {
    __block NSArray *answer = nil;
    [SovereignCopies seenCopiesOf:model then:^(NSArray *a) { answer = a; }];
    wait_(^{ return (BOOL)(answer != nil); });
    return answer;
}
static NSString *say(NSArray<NSArray *> *rows) {
    NSMutableArray *lines = [NSMutableArray array];
    for (NSArray *r in rows) [lines addObject:[NSString stringWithFormat:@"%@: %@%@", r[0], r[1], r.count > 2 ? @" >" : @""]];
    return [lines componentsJoinedByString:@" | "];
}

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignJournal install]; [[SovereignLens shared] install]; [SovereignCopies install];
    SovereignJournal *j = SovereignJournal.shared;
    SovereignCopies *c = SovereignCopies.shared;
    NSString *old = number(0), *copy = number(864000), *copy2 = number(950400), *other = number(900000);

    // --- what counts as a group ---
    check([SovereignCopies groupOf:video(copy, old)] == strtoull(old.UTF8String, NULL, 10), @"a copy belongs to the group it names");
    for (NSString *g in @[@"", @"0", @"12", @"-1", @"7a", @"99999999999999999999999"]) {
        if ([SovereignCopies groupOf:video(copy, g)] != strtoull(copy.UTF8String, NULL, 10)) check(NO, [@"an odd group is no group: " stringByAppendingString:g]);
    }
    check([SovereignCopies groupOf:video(copy, nil)] == strtoull(copy.UTF8String, NULL, 10), @"without a group, or with \"\" or \"0\", a post is on its own");
    AWEAwemeModel *live = video(copy, old), *ad = video(copy, old), *room = video(copy, old);
    live.awemeType = 101; room.cellRoom = @"room"; ad.isAds = YES;
    check(![SovereignCopies groupOf:live] && ![SovereignCopies groupOf:room] && ![SovereignCopies groupOf:ad], @"LIVEs and ads are left out");
    check(![SovereignCopies groupOf:nil] && ![SovereignCopies groupOf:video(nil, old)] && ![SovereignCopies groupOf:video(@"0", old)] &&
          ![SovereignCopies groupOf:video(@"card_4990237444_1798383758", old)] && ![SovereignCopies groupOf:video(@"5B1C-DRAFT", old)], @"so are cards, drafts and nothing at all");
    AWEAwemeModel *odd = video(copy, nil); odd.groupID = (id)@[@"x"];
    check([SovereignCopies groupOf:odd] == strtoull(copy.UTF8String, NULL, 10), @"a group of another class does no harm");

    // --- the filter ---
    AWEAwemeModel *a = video(old, old), *b = video(copy, old), *b2 = video(copy2, old), *x = video(other, other);
    [SovereignBus postShown:a];
    check(page(@[b, x]).count == 2 && c.count == 1, @"off: every copy comes through, but it knows what you saw");
    [c forget:nil];
    [ud setBool:YES forKey:@"sov_copies"];
    __block NSDictionary *last = nil;
    [NSNotificationCenter.defaultCenter addObserverForName:SovVideoBlockedNotification object:nil queue:nil usingBlock:^(NSNotification *n) { last = n.userInfo; }];
    [SovereignBus postShown:a];
    check([page(@[b, x]) isEqual:@[x]], @"on: a copy of one you saw is left out");
    check([last[@"rule"] isEqual:@"TikTok says you\u2019ve already seen this video"] && [last[@"source"] isEqual:@"feed.copy"], @"with a reason of its own");
    check(sovKindOf(0, last[@"rule"], last[@"source"]) == SovKindCopy && sovKindOf(0, @"You\u2019ve already seen this video", @"feed.seen") == SovKindFilter, @"and a count of its own");
    check([page(@[a, x]) isEqual:(@[a, x])], @"a video is never a copy of itself");
    check(![SovereignFeedFilter ruleBlocking:b], @"the one on screen is not skipped for it");
    [SovereignBus postShown:b forYou:NO];   // opened on purpose, say
    check([page(@[b, x]) isEqual:(@[b, x])], @"going back to the one you just left works");
    check([page(@[b2, x]) isEqual:@[x]] && [page(@[a, x]) isEqual:@[x]], @"other copies stay out");
    check(page(@[video(number(5), @"0"), video(number(6), @"0"), video(number(7), @""), video(number(8), nil)]).count == 4, @"posts without a group are not copies of each other");
    [ud setBool:YES forKey:@"sov_dedupe"];
    [SovereignManager markSeenAwemeId:b2.itemID];
    page(@[b2, x]);
    check([last[@"source"] isEqual:@"feed.seen"], @"the same video again is still \"You have seen it\"");
    [ud setBool:NO forKey:@"sov_dedupe"];

    // --- skipped on screen is not seen ---
    AWEAwemeModel *p = video(number(100), number(100)), *q = video(number(172800), number(100));
    [SovereignBus postShown:p];
    [SovereignBus postBlocked:p reason:[SovereignReason text:@"You muted @noodle.nook" source:@"R1"] where:@"on screen"];
    check(page(@[q, x]).count == 2, @"a video that was scrolled past at once does not count as seen");
    [SovereignBus postShown:p];
    [SovereignBus postBlocked:p reason:[SovereignReason text:@"You\u2019ve already seen this video" source:@"feed.seen"] where:@"For You load more"];
    check([page(@[q, x]) isEqual:@[x]], @"one that only turned up again in a page still does");
    [SovereignBus postShown:p]; [SovereignBus postShown:q];
    [SovereignBus postBlocked:q reason:[SovereignReason text:@"You muted @noodle.nook" source:@"R1"] where:@"on screen"];
    check([page(@[q, x]) isEqual:@[x]] && page(@[p, x]).count == 2, @"and what was known before stays known");

    // --- memory ---
    [c forget:p.itemID];
    check(page(@[q, x]).count == 2 && [page(@[b2, x]) isEqual:@[x]], @"forgetting one video forgets only that");
    [c forget:nil];
    check(!c.count && page(@[b2, x]).count == 2, @"erasing the history empties it");
    for (int i = 0; i < 27000; i++) @autoreleasepool { [NSNotificationCenter.defaultCenter postNotificationName:SovVideoShownNotification object:nil userInfo:@{@"model": video(number(1000 + i), number(1000 + i)), @"forYou": @YES}]; }
    NSString *newest = number(1000 + 26999);
    check(c.count <= 20000 && c.count >= 10000, [NSString stringWithFormat:@"after 27,000 videos it holds %lu", (unsigned long)c.count]);
    check(page(@[video(number(5000000), newest), x]).count == 1 && page(@[video(number(5000000), number(1001)), x]).count == 2, @"the newest, not the oldest");
    CFTimeInterval t = CACurrentMediaTime();
    for (int i = 0; i < 20000; i++) @autoreleasepool { [c reasonToDrop:b2]; }
    double each = (CACurrentMediaTime() - t) / 20000 * 1e6;
    check(each < 60, [NSString stringWithFormat:@"asking about one video takes %.1f microseconds", each]);
    dispatch_apply(4000, dispatch_get_global_queue(0, 0), ^(size_t i) {
        [c reasonToDrop:b2];
        if (i % 500 == 0) [c forget:number(1000 + i)];
    });
    check(YES, @"asked from many threads at once");

    // --- across days: what the history remembers ---
    __block BOOL ready = NO;
    [j eraseAll:^{ ready = YES; }];
    wait_(^{ return ready; });
    check(!c.count, @"Erase history erases this too");
    double now = NSDate.date.timeIntervalSince1970;
    void (^wrote)(NSString *, NSString *, NSString *, double, BOOL) = ^(NSString *item, NSString *group, NSString *who, double daysAgo, BOOL blocked) {
        NSMutableDictionary *e = [@{@"item": item, @"at": [NSDate dateWithTimeIntervalSince1970:now - daysAgo * 86400], @"seconds": @5} mutableCopy];
        e[@"handle"] = who;
        if (group) e[@"extras"] = @{@"copyGroup": group};
        if (blocked) { e[@"blocked"] = @YES; e[@"rule"] = @"x"; }
        [j write:e];
    };
    wrote(old, nil, @"first.poster", 7, NO);
    wrote(copy, old, @"second", 2, NO);
    wrote(number(700000), old, @"never.seen", 1, YES);
    wrote(other, nil, @"unrelated", 3, NO);
    NSArray<SovJournalEntry *> *found = seen(b2);
    check([[found valueForKey:@"handle"] isEqual:(@[@"second", @"first.poster"])], [@"copies you saw, newest first: " stringByAppendingString:[[found valueForKey:@"handle"] componentsJoinedByString:@" "]]);
    check([[seen(b) valueForKey:@"handle"] isEqual:@[@"first.poster"]], @"never the video itself");
    check(!seen(x).count && !seen(live).count && !seen(nil).count, @"none for one on its own, a LIVE or nothing");
    [ud setBool:NO forKey:@"sov_journal"];
    check(!seen(b2).count, @"nor with Remember videos off");
    [ud setBool:YES forKey:@"sov_journal"];

    SovereignCopies *fresh = [SovereignCopies new];   // as after a restart
    [fresh reasonToDrop:b2];
    check(wait_(^{ return (BOOL)(fresh.count == 2); }), [NSString stringWithFormat:@"after a restart it knows %lu groups from the history", (unsigned long)fresh.count]);
    check([fresh reasonToDrop:b2] && [fresh reasonToDrop:a] && ![fresh reasonToDrop:b] && ![fresh reasonToDrop:x], @"with the last one seen of each");
    check(![fresh reasonToDrop:video(number(5000000), number(700000))], @"and not the ones that were blocked");

    // The journal itself keeps the group, for real videos on their way through.
    SovJournalEntry *gone = [SovJournalEntry new]; gone.item = @"none";
    AWEAwemeModel *w = video(number(960000), old);
    check([[SovereignJournal factsAbout:w][@"extras"][@"copyGroup"] isEqual:old] && ![SovereignJournal factsAbout:a][@"extras"][@"copyGroup"], @"a group is remembered when it is not the video's own number");
    [j shown:w elsewhere:NO]; [j ended:w];
    check([seen(b2).firstObject.item isEqual:w.itemID], @"and found again");

    // --- the words ---
    NSDate *today = [NSDate dateWithTimeIntervalSince1970:now];
    SovJournalEntry *(^was)(NSString *, NSString *, double) = ^(NSString *item, NSString *who, double days) {
        SovJournalEntry *e = [SovJournalEntry new];
        e.item = item; e.handle = who; e.date = [today dateByAddingTimeInterval:-days * 86400];
        return e;
    };
    NSArray *rows = [SovereignCopies copiesOf:b2 seen:@[] now:today];
    check(rows.count == 1 && [rows[0][0] isEqual:@"An older post"] && [rows[0][1] containsString:@"2026"] && [((SovJournalEntry *)rows[0][2]).item isEqual:old], say(rows));
    rows = [SovereignCopies copiesOf:b2 seen:@[was(copy, @"second", 2), was(old, @"first.poster", 7)] now:today];
    check(rows.count == 2 && [rows[0][0] isEqual:@"An older post, seen last week"] && [rows[1][0] isEqual:@"A post you saw 2 days ago"] && [rows[1][1] isEqual:@"@second"], say(rows));
    rows = [SovereignCopies copiesOf:b2 seen:@[was(@"1", @"a", 1), was(@"2", @"b", 2), was(@"3", nil, 3), was(@"4", @"d", 4), was(@"5", @"e", 5)] now:today];
    check(rows.count == 5 && [rows[3][1] isEqual:@"Open"] && [rows[4] isEqual:(@[@"Other posts you saw", @"2"])], say(rows));
    check(![SovereignCopies copiesOf:a seen:@[] now:today].count && ![SovereignCopies copiesOf:video(number(900), number(0)) seen:@[] now:today].count, @"a video on its own, or minutes younger, has nothing to say");
    check([SovereignCopies copiesOf:video(number(0), number(864000)) seen:@[] now:today].count == 0, @"nor has the older one of the two");
    check(![SovereignCopies copiesOf:nil seen:nil now:today].count, @"nor has nothing");

    // --- how it was made ---
    check(![SovereignCopies howItWasMade:a].count && ![SovereignCopies howItWasMade:nil].count, @"nothing said, nothing shown");
    AWEAwemeModel *m = video(copy, copy);
    m.creationInfo = [TTKCreationInfo new]; m.aigcInfoModel = [TTKAIGCInfoModel new];
    m.music = [AWEMusicModel new]; m.music.extraModel = [AWEMusicExtraModel new];
    m.contentOriginalType = 2; m.creationInfo.usedFunctions = @[@"filter", @"subtitle", @"beautify_used", @"editor_pro", @"high_quality_upload", @7];
    m.music.extraModel.extractItemId = @(copy.longLongValue);
    rows = [SovereignCopies howItWasMade:m];
    check([say(rows) isEqual:@"Source: Filmed in TikTok | Tools: TikTok\u2019s editor, filter, beauty tool, captions | Sound: TikTok\u2019s own"], say(rows));
    m.contentOriginalType = 1; m.aigcInfoModel.aigcLabelType = 1; m.creationInfo.usedFunctions = @[@"ai_livephoto", @"something_new"];
    m.music.extraModel.extractItemId = @(old.longLongValue);
    rows = [SovereignCopies howItWasMade:m];
    check([say(rows) hasPrefix:@"Source: Uploaded | AI-generated: The creator says so | AI tools: Moving photo | Sound: From a video of "] && [((SovJournalEntry *)rows.lastObject[2]).item isEqual:old], say(rows));
    m.aigcInfoModel.aigcLabelType = 2;
    check([say([SovereignCopies howItWasMade:m]) containsString:@"AI-generated: Labeled automatically"], @"an automatic label says so");
    m.aigcInfoModel.aigcLabelType = 9; m.contentOriginalType = 9; m.creationInfo.usedFunctions = (id)@"filter"; m.music.extraModel.extractItemId = @0;
    check(![SovereignCopies howItWasMade:m].count, @"values that mean nothing to us are left out");

    // --- About this video, and the switch ---
    m = video(copy2, old);
    __block SovereignReceipts *r = [SovereignReceipts receiptsForModel:m now:today];
    check([r.text containsString:@"TikTok treats this as the same video as\nAn older post: "], @"the copied text has it");
    UINavigationController *nav = (id)[SovereignAboutViewController sheetForModel:m];
    SovereignAboutViewController *vc = (id)nav.viewControllers.firstObject;
    [vc loadViewIfNeeded];
    check(wait_(^{ return (BOOL)([[vc valueForKey:@"receipts"] copies].count == 3); }), @"the sheet fills in what the history knows");
    NSIndexPath *first = [NSIndexPath indexPathForRow:0 inSection:2];
    UITableViewCell *cell = [vc tableView:vc.tableView cellForRowAtIndexPath:first];
    check([[vc tableView:vc.tableView titleForHeaderInSection:2] isEqual:@"TikTok treats this as the same video as"] && cell.accessoryType == UITableViewCellAccessoryDisclosureIndicator && cell.accessibilityTraits == UIAccessibilityTraitButton, @"under its own heading, and its rows can be tapped");
    check([vc tableView:vc.tableView shouldHighlightRowAtIndexPath:first] && ![vc tableView:vc.tableView shouldHighlightRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]], @"the other rows cannot");
    NSString *all = r.text.lowercaseString;
    check(![all containsString:@"stolen"] && ![all containsString:@"copy"], @"it accuses nobody");
    check([[SovHomeCatalog rowForKey:@"sov_copies"][@"title"] isEqual:@"Skip re-uploads of videos you\u2019ve seen"], @"the switch has a row");

    // --- how long About waits with a long history ---
    NSInteger n = NSProcessInfo.processInfo.environment[@"SOV_BIG"].integerValue ?: 20000;
    NSString *filler = [@"" stringByPaddingToLength:180 withString:@"words about noodles and cats " startingAtIndex:0];
    for (NSInteger i = 0; i < n; i++) @autoreleasepool {
        [j write:@{@"item": number(2000000 + i), @"at": [NSDate dateWithTimeIntervalSince1970:now - i * 60], @"seconds": @3, @"handle": @"filler", @"caption": filler, @"extras": i % 3 ? @{} : @{@"copyGroup": number(i)}}];
        if (i % 5000 == 0) seen(b2);
    }
    seen(b2);
    t = CACurrentMediaTime();
    seen(b2);
    double ms = (CACurrentMediaTime() - t) * 1000;
    check(ms < 300, [NSString stringWithFormat:@"%.0f ms to find the copies among %ld videos", ms, (long)n]);
    fresh = [SovereignCopies new];
    t = CACurrentMediaTime();
    [fresh reasonToDrop:b2];
    double here = (CACurrentMediaTime() - t) * 1000;
    wait_(^{ return (BOOL)(fresh.count > 0); });
    check(fresh.count <= 10000 && here < 5, [NSString stringWithFormat:@"%lu groups read back in %.0f ms, %.2f of them in the way", (unsigned long)fresh.count, (CACurrentMediaTime() - t) * 1000, here]);

    ready = NO;
    [j close:^{ ready = YES; }];
    wait_(^{ return ready; });
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
