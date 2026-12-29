// Which country TikTok thinks it is in: the countries, the choice, and what is answered. tests/run.sh region
#import "../src/SovereignRegion.h"
#import "../src/SovereignManager.h"

@interface SovereignRegion (Answers)
+ (SovRegion *)here;
+ (NSString *)code:(NSString *)theirs;
+ (id)params:(id)theirs;
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL matches(NSString *s, NSString *pattern) { return s && [s rangeOfString:[NSString stringWithFormat:@"^(?:%@)$", pattern] options:NSRegularExpressionSearch].location == 0; }
static UITableViewCell *cell(SovRegionPicker *p, NSInteger section, NSInteger row) { return [p tableView:p.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:section]]; }

int main(void) { @autoreleasepool {
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];

    printf("-- the countries\n");
    NSArray<SovRegion *> *all = [SovRegion all];
    check(all.count >= 60 && all.count <= 110, [NSString stringWithFormat:@"%lu countries", (unsigned long)all.count]);
    NSMutableArray *bad = [NSMutableArray array];
    for (SovRegion *r in all)
        if (!matches(r.code, @"[A-Z]{2}") || !matches(r.mcc, @"[2-7][0-9]{2}") || !matches(r.mnc, @"[0-9]{2,3}") || r.name.length < 3 || [r.name isEqual:r.code] || r.flag.length != 4 || [SovRegion code:r.code] != r) [bad addObject:r.code ?: @"?"];
    check(!bad.count, [@"each has a code, a name, a flag and two numbers " stringByAppendingString:[bad componentsJoinedByString:@" "]]);
    for (NSString *key in @[@"code", @"name", @"flag", @"mcc"]) check([NSSet setWithArray:[all valueForKey:key]].count == all.count, [NSString stringWithFormat:@"no %@ twice", key]);
    BOOL sorted = YES;
    for (NSUInteger i = 1; i < all.count; i++) sorted = sorted && [all[i - 1].name localizedStandardCompare:all[i].name] == NSOrderedAscending;
    check(sorted, @"by name");
    NSDictionary *known = @{@"JP": @[@"\U0001F1EF\U0001F1F5", @"440", @"10"], @"US": @[@"\U0001F1FA\U0001F1F8", @"310", @"260"], @"GB": @[@"\U0001F1EC\U0001F1E7", @"234", @"30"],
                            @"BR": @[@"\U0001F1E7\U0001F1F7", @"724", @"05"], @"DE": @[@"\U0001F1E9\U0001F1EA", @"262", @"01"], @"CA": @[@"\U0001F1E8\U0001F1E6", @"302", @"720"]};
    for (NSString *code in known) {
        SovRegion *r = [SovRegion code:code];
        check([@[r.flag, r.mcc, r.mnc] isEqual:known[code]], [NSString stringWithFormat:@"%@ is %@ %@ %@-%@", code, r.flag, r.name, r.mcc, r.mnc]);
    }
    NSString *language = NSLocale.preferredLanguages.firstObject;
    if ([language hasPrefix:@"en"]) check([[SovRegion code:@"JP"].name isEqual:@"Japan"], @"in the phone's language");
    check(![SovRegion code:@"IN"] && ![SovRegion code:@"CN"] && ![SovRegion code:@"XX"] && ![SovRegion code:@""] && ![SovRegion code:nil] && ![SovRegion code:(id)@7], @"anything else is not one of them");

    printf("-- the choice\n");
    check(![SovereignRegion chosen] && [[SovereignRegion words] isEqual:@"Not set"], @"nothing at first");
    [SovereignRegion choose:[SovRegion code:@"JP"]];
    check([[ud() objectForKey:@"sov_region"] isEqual:@{@"code": @"JP"}], @"only the code is stored");
    check(![SovereignRegion chosen], @"picked, but the switch is off");
    [ud() setBool:YES forKey:@"sov_regionOn"];
    check([SovereignRegion chosen] == [SovRegion code:@"JP"], @"and on");
    check([[SovereignRegion words] isEqual:[NSString stringWithFormat:@"\U0001F1EF\U0001F1F5 %@", [SovRegion code:@"JP"].name]], [SovereignRegion words]);
    [ud() setObject:@{@"area": @"Brazil", @"name": @"Brazil", @"code": @"BR", @"mcc": @"999", @"mnc": @"00"} forKey:@"sov_region"];
    check([[SovereignRegion chosen].mcc isEqual:@"724"], @"of an older one only the code is read");
    for (id odd in @[@"JP", @7, @[@"JP"], @{}, @{@"code": @7}, @{@"code": @""}, @{@"code": @"jp"}, @{@"code": @"Japan"}, @{@"code": @[@"JP"]}, @{@"name": @"Japan"}, [NSData data]]) {
        [ud() setObject:odd forKey:@"sov_region"];
        check(![SovereignRegion chosen] && [[SovereignRegion words] isEqual:@"Not set"], [NSString stringWithFormat:@"nonsense is nothing: %@", [[odd description] stringByReplacingOccurrencesOfString:@"\n" withString:@""]]);
    }
    [SovereignRegion choose:[SovRegion code:@"KR"]];
    [SovereignRegion choose:nil];
    check(![SovereignRegion chosen] && ![ud() objectForKey:@"sov_region"], @"nil forgets it");

    printf("-- quick, from anywhere\n");
    [SovereignRegion choose:[SovRegion code:@"FR"]];
    CFTimeInterval t = CACurrentMediaTime();
    for (int i = 0; i < 100000; i++) @autoreleasepool { [SovereignRegion chosen]; }
    double each = (CACurrentMediaTime() - t) / 100000 * 1e6;
    check(each < 10, [NSString stringWithFormat:@"%.2f microseconds each", each]);
    __block int wrong = 0;
    dispatch_apply(4000, dispatch_get_global_queue(0, 0), ^(size_t i) {
        if (i % 40 == 0) [SovereignRegion choose:[SovRegion code:i % 80 ? @"FR" : @"IT"]];
        NSString *code = [SovereignRegion chosen].code;
        if (![code isEqual:@"FR"] && ![code isEqual:@"IT"]) __sync_fetch_and_add(&wrong, 1);
    });
    check(!wrong, @"asked by many while it changes");

    printf("-- what TikTok is told\n");
    NSDictionary *theirs = @{@"sys_region": @"US", @"region": @"us", @"residence": @"", @"current_region": @"US", @"account_region": @"US", @"language": @"en", @"mcc_mnc": @"310260"};
    [SovereignRegion choose:nil];
    [SovereignRegion install];
    check(![SovereignRegion here] && [SovereignRegion params:theirs] == theirs && [[SovereignRegion code:@"US"] isEqual:@"US"] && ![SovereignRegion code:nil], @"nothing picked: its own, the very same");
    [SovereignRegion choose:[SovRegion code:@"JP"]];
    check(![SovereignRegion here], @"picked now: not before the next start");
    [SovereignRegion install];
    check([[SovereignRegion here].code isEqual:@"JP"] && [[SovereignRegion code:@"US"] isEqual:@"JP"] && [[SovereignRegion code:nil] isEqual:@"JP"], @"from then on it is there");
    NSDictionary *want = @{@"sys_region": @"JP", @"region": @"jp", @"residence": @"JP", @"current_region": @"JP", @"account_region": @"US", @"language": @"en", @"mcc_mnc": @"310260"};
    id told = [SovereignRegion params:theirs];
    check([told isEqual:want] && [told respondsToSelector:@selector(setObject:forKey:)], @"requests say so, in letters as big as they were; the account's stays");
    check([[SovereignRegion params:@{@"aid": @"1233"}] isEqual:@{@"aid": @"1233"}] && ![SovereignRegion params:nil] && [[SovereignRegion params:@"x"] isEqual:@"x"], @"and nothing is added");
    [SovereignRegion choose:[SovRegion code:@"KR"]];
    check([[SovereignRegion here].code isEqual:@"JP"] && [[SovereignRegion chosen].code isEqual:@"KR"], @"another one waits for the next start");
    [ud() setBool:NO forKey:@"sov_regionOn"];
    check(![SovereignRegion here] && [SovereignRegion params:theirs] == theirs, @"off is off at once");
    [SovereignRegion install];
    [ud() setBool:YES forKey:@"sov_regionOn"];
    check(![SovereignRegion here], @"on again counts from the next start");

    printf("-- the list\n");
    [SovereignRegion choose:nil];
    SovRegionPicker *p = [SovRegionPicker new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:p];
    [p loadViewIfNeeded];
    NSUInteger japan = [all indexOfObject:[SovRegion code:@"JP"]];
    check([p numberOfSectionsInTableView:p.tableView] == 2 && [p tableView:p.tableView numberOfRowsInSection:0] == 1 && [p tableView:p.tableView numberOfRowsInSection:1] == (NSInteger)all.count, @"TikTok's own, then all of them");
    check(cell(p, 0, 0).accessoryType == UITableViewCellAccessoryCheckmark && cell(p, 1, japan).accessoryType == UITableViewCellAccessoryNone, @"TikTok's own is marked");
    check(!p.navigationItem.prompt, @"and nothing is said yet");
    [p tableView:p.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:japan inSection:1]];
    check([[SovereignRegion chosen].code isEqual:@"JP"] && cell(p, 1, japan).accessoryType == UITableViewCellAccessoryCheckmark && cell(p, 0, 0).accessoryType == UITableViewCellAccessoryNone, @"a tap picks one");
    check([cell(p, 1, japan).accessibilityLabel isEqual:[SovRegion code:@"JP"].name] && (cell(p, 1, japan).accessibilityTraits & UIAccessibilityTraitSelected), @"VoiceOver says its name, and that it is picked");
    check(p.navigationItem.prompt.length > 0, p.navigationItem.prompt ?: @"says when it counts");
    [p tableView:p.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    check(![SovereignRegion chosen] && !p.navigationItem.prompt, @"back to TikTok's own, as it is now: nothing to say");
    UISearchController *search = p.navigationItem.searchController;
    NSString *name = [SovRegion code:@"JP"].name;
    search.searchBar.text = [[name substringToIndex:MIN((NSUInteger)4, name.length)] lowercaseString];
    [search.searchResultsUpdater updateSearchResultsForSearchController:search];
    NSInteger found = [p tableView:p.tableView numberOfRowsInSection:1];
    check([p tableView:p.tableView numberOfRowsInSection:0] == 0 && found >= 1 && found < 5 && [cell(p, 1, 0).accessibilityLabel isEqual:name], @"searched by name");
    search.searchBar.text = @"zzzz";
    [search.searchResultsUpdater updateSearchResultsForSearchController:search];
    check([p tableView:p.tableView numberOfRowsInSection:1] == 0, @"or nothing");

    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
