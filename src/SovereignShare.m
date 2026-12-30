#import "SovereignShare.h"
#import "SovereignCore.h"
#import "SovereignLens.h"
#import "SovereignManager.h"
#import "SovereignSend.h"
#import "SovereignShot.h"

static NSString *const kMaps = @"sov_player_maps";
static NSString *const kMusic = @"sov_player_music";

#pragma mark - What a video carries

@implementation SovFind

- (instancetype)initWithName:(NSString *)name detail:(NSString *)detail app:(NSString *)app web:(NSString *)web {
    if ((self = [super init])) {
        _name = [name copy];
        _detail = [detail copy];
        _app = [NSURL URLWithString:app];
        _web = [NSURL URLWithString:web];
    }
    return self;
}
- (NSString *)text { return self.detail ? [NSString stringWithFormat:@"%@, %@", self.name, self.detail] : self.name; }

- (void)open {
    NSURL *web = self.web;
    [UIApplication.sharedApplication openURL:self.app options:@{} completionHandler:^(BOOL ok) {
        if (!ok) [UIApplication.sharedApplication openURL:web options:@{} completionHandler:nil];
    }];
}

// Only plain letters, digits and - . _ ~ go in as they are: a + or & in a name would split it.
static NSString *sovEscaped(NSString *text) {
    static NSCharacterSet *plain;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ plain = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"]; });
    return [text stringByAddingPercentEncodingWithAllowedCharacters:plain] ?: @"";
}

static NSString *sovWords(id obj, NSString *key) {
    NSString *s = [sovString(obj, key) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length ? s : nil;
}

#pragma mark A place

// AWEAwemeModel.poiData, a TTKPoiData: poiName, addressInfo (TTKPoiAddressInfo: cityName,
// address, latitude and longitude as text). TikTok's own place button reads the same. Older
// videos have it in the anchor instead (TTKPOIAnchorModel: poiName, cityName,
// formattedAddress). Names and classes are from the binary; none of the 13 videos of the
// first map had a place.
+ (instancetype)placeIn:(id)aweme {
    id poi = sovValue(aweme, @"poiData"), where = sovValue(poi, @"addressInfo");
    NSString *name = sovWords(poi, @"poiName"), *city = sovWords(where, @"cityName"), *street = sovWords(where, @"address");
    if (!name) {
        id anchor = sovValue(aweme, @"poiAnchorModel");
        name = sovWords(anchor, @"poiName");
        city = sovWords(anchor, @"cityName");
        street = sovWords(anchor, @"formattedAddress");
        where = nil;
    }
    if (!name) return nil;
    double (^number)(NSString *) = ^(NSString *key) {
        id v = where ? sovValue(where, key) : nil;
        double n = [v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 0;
        return isfinite(n) ? n : 0;
    };
    double lat = number(@"latitude"), lon = number(@"longitude");
    BOOL known = (lat || lon) && fabs(lat) <= 90 && fabs(lon) <= 180;
    NSString *near = city && [name rangeOfString:city options:NSCaseInsensitiveSearch].length ? nil : city;
    NSString *more = near ?: street;
    // With a point on the map the name is looked for around it, which finds the place itself
    // with its hours and reviews and not only a pin. Without one the town has to do.
    NSString *query = known ? [NSString stringWithFormat:@"q=%@&sll=%.6f,%.6f", sovEscaped(name), lat, lon]
                            : [@"q=" stringByAppendingString:sovEscaped(more ? [NSString stringWithFormat:@"%@, %@", name, more] : name)];
    return [[self alloc] initWithName:name detail:near app:[@"maps://?" stringByAppendingString:query] web:[@"https://maps.apple.com/?" stringByAppendingString:query]];
}

#pragma mark A song

// TikTok names a sound nobody named "original sound - handle", in the language of whoever
// posted it. The flags that look right are not: isOriginal and isOriginalSound were NO on all
// 13 videos of the first map, and most of those were exactly this.
static BOOL sovIsOnlyASound(NSString *title, NSString *owner) {
    NSString *t = title.lowercaseString;
    if (owner && [t hasSuffix:[@"- " stringByAppendingString:owner.lowercaseString]]) return YES;
    // The owner may have changed their handle since.
    for (NSString *words in @[@"original sound", @"original audio", @"sonido original", @"audio original", @"som original", @"áudio original",
                              @"son original", @"suono originale", @"audio originale", @"originalton", @"origineel geluid", @"oorspronkelijk geluid",
                              @"originalljud", @"original lyd", @"originallyd", @"alkuperäinen ääni", @"dźwięk oryginalny", @"oryginalny dźwięk",
                              @"původní zvuk", @"eredeti hang", @"sunet original", @"orijinal ses", @"πρωτότυπος ήχος", @"оригинальный звук",
                              @"оригінальний звук", @"الصوت الأصلي", @"मूल ध्वनि", @"suara asli", @"bunyi asal", @"nhạc nền", @"âm thanh gốc",
                              @"เสียงต้นฉบับ", @"オリジナル楽曲", @"오리지널 사운드", @"原聲", @"原声"]) {
        if ([t hasPrefix:words]) return YES;
    }
    return NO;
}

+ (instancetype)songIn:(id)aweme {
    id music = sovValue(aweme, @"music"), found = sovValue(music, @"matchedPGCSound");
    // A song TikTok recognised inside somebody's own sound.
    NSString *title = sovWords(found, @"title") ?: sovWords(music, @"matchedPGCTitle"), *by = nil;
    if (title) {
        by = sovWords(found, @"author") ?: sovWords(music, @"matchedPGCAuthor");
    } else {
        title = sovWords(music, @"musicName");
        NSString *owner = sovWords(music, @"ownerHandle");
        if (!title || sovIsOnlyASound(title, owner)) return nil;
        // For a sound somebody uploaded, authorName is whoever that was and not who sings.
        if (!owner || sovBool(music, @"isPGC")) by = sovWords(music, @"authorName");
    }
    if ([by caseInsensitiveCompare:title] == NSOrderedSame) by = nil;
    NSString *country = [[NSLocale.currentLocale objectForKey:NSLocaleCountryCode] lowercaseString];
    NSString *address = [NSString stringWithFormat:@"music.apple.com/%@search?term=%@", country.length == 2 ? [country stringByAppendingString:@"/"] : @"",
                         sovEscaped(by ? [NSString stringWithFormat:@"%@ %@", title, by] : title)];
    return [[self alloc] initWithName:title detail:by app:[@"music://" stringByAppendingString:address] web:[@"https://" stringByAppendingString:address]];
}
@end

#pragma mark - The menu entry

@implementation SovereignShare

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kMaps: @YES, kMusic: @YES}];
    [SovereignHub addAction:@"Send and open" symbol:@"square.and.arrow.up" order:25
                    visible:^BOOL { return [SovereignShare rowsFor:[SovereignHub currentModel]].count > 0; }
                    handler:^(id model, UIViewController *from) { [from presentViewController:[SovShareController sheetForModel:model] animated:YES completion:nil]; }];
    [SovereignRegistry addSection:@"Send and open" rows:[[[SovereignSend settingsRows] arrayByAddingObjectsFromArray:@[
        @{@"key": kMaps, @"title": @"Open the place in Maps", @"detail": @"Opens the place in Maps when a video says where it was filmed."},
        @{@"key": kMusic, @"title": @"Open the song in Apple Music", @"detail": @"Finds the song from a video in Apple Music. Original sounds only work if TikTok knows the song."},
    ]] arrayByAddingObjectsFromArray:[SovereignShot settingsRows]]];
    [SovereignShot install];
}

+ (NSArray<NSDictionary *> *)rowsFor:(id)aweme {
    if (!sovIsVideo(aweme)) return @[];
    NSMutableArray *rows = [NSMutableArray array];
    NSDictionary *send = [SovereignSend rowFor:aweme];
    if (send) [rows addObject:send];
    void (^find)(SovFind *, NSString *, NSString *) = ^(SovFind *f, NSString *title, NSString *symbol) {
        if (f) [rows addObject:@{@"title": title, @"detail": f.text, @"symbol": symbol, @"act": ^(UIViewController *from) { [f open]; }}];
    };
    if ([SovereignManager on:kMaps]) find([SovFind placeIn:aweme], @"Open in Maps", @"mappin.and.ellipse");
    if ([SovereignManager on:kMusic]) find([SovFind songIn:aweme], @"Open in Apple Music", @"music.note");
    return rows;
}
@end

#pragma mark - The sheet

@implementation SovShareController {
    NSArray<NSDictionary *> *_rows;
}

+ (UIViewController *)sheetForModel:(id)aweme {
    SovShareController *me = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped];
    me->_rows = [SovereignShare rowsFor:aweme];         // what it says stays, whatever plays by then
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    sovHalfSheet(nav);
    return nav;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Send and open";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)_rows.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration;
    k.text = _rows[p.row][@"title"];
    k.secondaryAttributedText = sovWhole(_rows[p.row][@"detail"]);
    k.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    k.textToSecondaryTextVerticalPadding = 2;
    k.image = [UIImage systemImageNamed:_rows[p.row][@"symbol"]];
    c.contentConfiguration = k;
    c.accessibilityTraits = UIAccessibilityTraitButton;
    return c;
}
// Gone before anything else comes up, so the video is what you come back to.
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    void (^act)(UIViewController *) = _rows[p.row][@"act"];
    UIViewController *from = self.presentingViewController;
    [self dismissViewControllerAnimated:YES completion:^{ act(from); }];
}
@end
