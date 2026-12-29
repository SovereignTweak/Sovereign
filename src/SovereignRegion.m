#import "SovereignRegion.h"
#import "SovereignManager.h"
#import <os/lock.h>

static NSString *const kOn = @"sov_regionOn", *const kPicked = @"sov_region";

#pragma mark - The countries

// Country, its mobile country code, and the network code of a large operator there (ITU E.212).
// Not here: where TikTok is forbidden, has left, or is another app (India, Hong Kong, China).
static const char *const kCountries[] = {
    "US 310 260", "CA 302 720", "MX 334 020", "GT 704 02", "SV 706 03", "HN 708 002", "NI 710 21", "CR 712 01", "PA 714 01", "DO 370 02",
    "JM 338 050", "TT 374 12", "CO 732 101", "EC 740 01", "PE 716 10", "BO 736 02", "CL 730 01", "AR 722 310", "UY 748 01", "PY 744 04", "BR 724 05",
    "GB 234 30", "IE 272 01", "FR 208 01", "DE 262 01", "ES 214 07", "PT 268 06", "IT 222 01", "NL 204 08", "BE 206 01", "LU 270 01", "CH 228 01",
    "AT 232 01", "DK 238 01", "SE 240 01", "NO 242 01", "FI 244 91", "IS 274 01", "PL 260 01", "CZ 230 01", "SK 231 01", "HU 216 30", "RO 226 10",
    "BG 284 01", "GR 202 01", "CY 280 01", "MT 278 21", "HR 219 01", "SI 293 41", "RS 220 03", "BA 218 90", "MK 294 01", "ME 297 02", "MD 259 01",
    "UA 255 03", "EE 248 01", "LV 247 01", "LT 246 01", "GE 282 02", "AM 283 05", "KZ 401 02", "TR 286 01",
    "IL 425 01", "AE 424 02", "SA 420 01", "QA 427 01", "KW 419 02", "BH 426 01", "OM 422 02", "IQ 418 20", "LB 415 01",
    "EG 602 02", "MA 604 01", "DZ 603 01", "TN 605 02", "NG 621 30", "GH 620 01", "KE 639 02", "TZ 640 04", "UG 641 10", "ZA 655 01", "CI 612 03", "CM 624 01",
    "JP 440 10", "KR 450 05", "TW 466 92", "SG 525 01", "MY 502 12", "ID 510 10", "TH 520 03", "VN 452 04", "PH 515 03", "KH 456 06", "LA 457 01",
    "BD 470 01", "PK 410 01", "LK 413 02", "NP 429 02", "AU 505 01", "NZ 530 05",
};

@implementation SovRegion

- (instancetype)initWithLine:(const char *)line {
    self = [super init];
    NSArray<NSString *> *part = [@(line) componentsSeparatedByString:@" "];
    _code = part[0]; _mcc = part[1]; _mnc = part[2];
    return self;
}

// Only asked for by the settings, so nothing of it is made ready at the start.
- (NSString *)name {
    static NSLocale *phone; static dispatch_once_t once;
    dispatch_once(&once, ^{ phone = [NSLocale localeWithLocaleIdentifier:NSLocale.preferredLanguages.firstObject ?: @"en"]; });
    return [phone displayNameForKey:NSLocaleCountryCode value:_code] ?: _code;
}
// A flag is the two letters again, in letters of their own that start at U+1F1E6.
- (NSString *)flag {
    UTF32Char letters[2] = { 0x1F1E6 + [_code characterAtIndex:0] - 'A', 0x1F1E6 + [_code characterAtIndex:1] - 'A' };
    return [[NSString alloc] initWithBytes:letters length:sizeof letters encoding:NSUTF32LittleEndianStringEncoding];
}

+ (NSDictionary<NSString *, SovRegion *> *)byCode {
    static NSDictionary *all; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (size_t i = 0; i < sizeof kCountries / sizeof *kCountries; i++) {
            SovRegion *r = [[SovRegion alloc] initWithLine:kCountries[i]];
            d[r.code] = r;
        }
        all = [d copy];
    });
    return all;
}
+ (NSArray<SovRegion *> *)all {
    static NSArray *all; static dispatch_once_t once;
    dispatch_once(&once, ^{
        all = [self.byCode.allValues sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedStandardCompare:)]]];
    });
    return all;
}
+ (instancetype)code:(NSString *)code { return [code isKindOfClass:[NSString class]] ? self.byCode[code] : nil; }

@end

#pragma mark - The choice

@implementation SovereignRegion

static SovRegion *sovAtStart;

// TikTok works out where it is while it starts and keeps most of that until it is closed. So the
// country is the one that was picked by then: a new one in the middle would be true for half of it.
+ (void)install { sovAtStart = [self chosen]; }

// What is stored may come from an old version or a backup, so it can be anything. The last one found is
// kept, and only looked up again when the code is another.
+ (SovRegion *)picked {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:kPicked];
    NSString *code = [stored isKindOfClass:[NSDictionary class]] ? stored[@"code"] : nil;
    if (![code isKindOfClass:[NSString class]]) return nil;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static NSString *last; static SovRegion *found;
    os_unfair_lock_lock(&lock);
    if (![code isEqualToString:last]) { last = [code copy]; found = [SovRegion code:code]; }
    SovRegion *r = found;
    os_unfair_lock_unlock(&lock);
    return r;
}
+ (SovRegion *)chosen { return [SovereignManager on:kOn] ? [self picked] : nil; }

+ (void)choose:(SovRegion *)region {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if (region) [ud setObject:@{@"code": region.code} forKey:kPicked];
    else [ud removeObjectForKey:kPicked];
}
+ (NSString *)words {
    SovRegion *r = [self picked];
    return r ? [NSString stringWithFormat:@"%@ %@", r.flag, r.name] : @"Not set";
}

#pragma mark - What TikTok is told

+ (SovRegion *)here { return sovAtStart && [SovereignManager on:kOn] ? sovAtStart : nil; }

+ (NSString *)code:(NSString *)theirs { return [self here].code ?: theirs; }

// What goes with every request. The country of the phone's settings is read from iOS right where these
// are put together, so it can only be put right in the result. account_region stays: that is the account's.
+ (id)params:(id)theirs {
    SovRegion *here = [self here];
    if (!here || ![theirs isKindOfClass:[NSDictionary class]]) return theirs;
    NSMutableDictionary *ours = [theirs mutableCopy];
    for (NSString *key in @[@"sys_region", @"region", @"residence", @"current_region"]) {
        NSString *was = ours[key];
        if (![was isKindOfClass:[NSString class]]) continue;
        BOOL small = was.length && [was isEqualToString:was.lowercaseString];
        ours[key] = small ? here.code.lowercaseString : here.code;
    }
    return ours;
}

@end

#pragma mark - The list

@interface SovRegionPicker () <UISearchResultsUpdating>
@end
@implementation SovRegionPicker {
    UISearchController *_search;
    NSArray<SovRegion *> *_rows;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Region";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"country"];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"Search countries";
    if (@available(iOS 16.0, *)) self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    _rows = SovRegion.all;
}

- (NSString *)typed { return [_search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @""; }
- (void)updateSearchResultsForSearchController:(UISearchController *)s {
    NSString *typed = [self typed];
    _rows = !typed.length ? SovRegion.all : [SovRegion.all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SovRegion *r, NSDictionary *b) {
        return [r.name localizedStandardContainsString:typed] || [r.code isEqualToString:typed.uppercaseString];
    }]];
    [self.tableView reloadData];
}

// "TikTok's own" is above the countries, and out of the way while somebody searches for one.
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s ? _rows.count : [self typed].length ? 0 : 1; }
- (SovRegion *)at:(NSIndexPath *)p { return p.section ? _rows[p.row] : nil; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *cell = [t dequeueReusableCellWithIdentifier:@"country" forIndexPath:p];
    SovRegion *r = [self at:p], *picked = [SovereignRegion picked];
    UIListContentConfiguration *c = UIListContentConfiguration.cellConfiguration;
    c.text = r ? [NSString stringWithFormat:@"%@  %@", r.flag, r.name] : @"TikTok\u2019s own";
    cell.contentConfiguration = c;
    BOOL on = r == picked;
    cell.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.accessibilityLabel = r ? r.name : c.text;                 // without "flag of" before each
    cell.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    return cell;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [SovereignRegion choose:[self at:p]];
    [t reloadData];
    // Above the title, where it is seen from anywhere in the list.
    NSString *say = [SovereignRegion chosen] == [SovereignRegion here] ? nil : @"Takes effect the next time you open TikTok";
    self.navigationItem.prompt = say;
    if (say) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, say);
}
@end
