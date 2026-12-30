#import "SovereignWeather.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignRoom.h"
#import "SovereignInspector.h"

static NSString *const kOn = @"sov_weather";
static const NSTimeInterval kEvery = 3 * 3600, kGood = 4 * 3600, kAgain = 15 * 60;   // ask again after, believe for, and try again after a failure

static double sovNumber(id d, NSString *key) { id n = [d isKindOfClass:NSDictionary.class] ? d[key] : nil; return [n isKindOfClass:NSNumber.class] ? [n doubleValue] : NAN; }
// In what this phone counts in, but without the letter: "72\u00B0". Asked to leave the letter out, the formatter also stops converting.
static NSString *sovDegrees(double celsius) {
    static NSMeasurementFormatter *f;
    if (!f) { f = [NSMeasurementFormatter new]; f.numberFormatter.maximumFractionDigits = 0; }
    f.locale = NSLocale.currentLocale;
    NSString *s = [f stringFromMeasurement:[[NSMeasurement alloc] initWithDoubleValue:celsius unit:NSUnitTemperature.celsius]];
    NSRange sign = [s rangeOfString:@"\u00B0"];
    if (sign.location == NSNotFound) return s;
    return [[[s substringToIndex:sign.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] stringByAppendingString:@"\u00B0"];
}

#pragma mark - What it is like out there

@implementation SovWeather

+ (instancetype)sky:(SovSky)sky celsius:(double)celsius line:(NSString *)line asked:(NSDate *)asked {
    SovWeather *w = [self new];
    w->_sky = sky; w->_celsius = celsius; w->_line = [line copy]; w->_asked = asked;
    return w;
}

// The codes are the WMO's: 0 to 3 is how much cloud, 45 on is fog, 51 on drizzle, 61 on rain, 71 on snow, 80 on showers, 95 on thunder.
+ (instancetype)from:(id)forecast air:(id)air at:(NSDate *)asked {
    id c = [forecast isKindOfClass:NSDictionary.class] ? forecast[@"current"] : nil, a = [air isKindOfClass:NSDictionary.class] ? air[@"current"] : nil;
    double t = sovNumber(c, @"temperature_2m"), code = sovNumber(c, @"weather_code"), day = sovNumber(c, @"is_day");
    if (isnan(t) || isnan(code) || isnan(day) || t < -90 || t > 65) return nil;
    double feels = sovNumber(c, @"apparent_temperature"), gusts = sovNumber(c, @"wind_gusts_10m"), wet = sovNumber(c, @"precipitation"), aqi = sovNumber(a, @"us_aqi");   // what is missing is NAN, and NAN is never more than anything
    if (isnan(feels)) feels = t;
    NSInteger k = (NSInteger)code;
    if (day < 0.5) return [self sky:SovSkyPlain celsius:t line:nil asked:asked];
    NSString *now = sovDegrees(t);
    if (k >= 95) return [self sky:SovSkyRough celsius:t line:@"There\u2019s a storm outside" asked:asked];
    if (k == 56 || k == 57 || k == 66 || k == 67) return [self sky:SovSkyRough celsius:t line:@"It\u2019s icy out" asked:asked];
    if (k == 75 || k == 86) return [self sky:SovSkyRough celsius:t line:@"It\u2019s snowing hard" asked:asked];
    if (aqi > 150) return [self sky:SovSkyRough celsius:t line:@"The air\u2019s bad today" asked:asked];
    if (feels > 36 || feels < -12) return [self sky:SovSkyRough celsius:t line:[NSString stringWithFormat:@"It\u2019s %@ out", now] asked:asked];
    if (gusts >= 70) return [self sky:SovSkyRough celsius:t line:@"It\u2019s really windy out" asked:asked];
    if (k >= 71 && k <= 77) return [self sky:SovSkyWet celsius:t line:@"It\u2019s snowing" asked:asked];
    if (k == 85) return [self sky:SovSkyWet celsius:t line:@"It\u2019s snowing" asked:asked];
    if (k >= 51 || wet > 0.2) return [self sky:SovSkyWet celsius:t line:@"It\u2019s raining" asked:asked];
    if (k >= 45) return [self sky:SovSkyWet celsius:t line:@"It\u2019s foggy out" asked:asked];
    BOOL clean = !(aqi > 100);
    NSString *line = [NSString stringWithFormat:@"It\u2019s %@ and %@", now, k == 0 ? @"sunny out" : k <= 2 ? @"mostly sunny out" : @"cloudy"];
    if (clean && k <= 2 && feels >= 13 && feels <= 30 && !(gusts >= 45)) return [self sky:SovSkyNice celsius:t line:line asked:asked];
    if (clean && k <= 3 && feels >= 4 && feels <= 33 && !(gusts >= 55)) return [self sky:SovSkyFair celsius:t line:line asked:asked];
    return [self sky:SovSkyPlain celsius:t line:nil asked:asked];
}

// Light out, with an hour of it left. The sun is only roughly right, so nothing is said about when it sets.
+ (instancetype)daylightAt:(NSDate *)when zone:(NSTimeZone *)zone {
    if (SovRoomSun(when, zone, NULL) < 3 || SovRoomSun([when dateByAddingTimeInterval:3600], zone, NULL) < 0) return nil;
    return [self sky:SovSkyFair celsius:NAN line:@"It\u2019s still light out" asked:when];
}

- (NSInteger)bend:(NSInteger)number {
    double by = _sky == SovSkyNice ? 0.6 : _sky == SovSkyFair ? 0.8 : _sky == SovSkyWet || _sky == SovSkyRough ? 1.4 : 1;
    return MAX(1, (NSInteger)lround(number * by));
}
- (NSString *)why {
    if (!_line || _sky == SovSkyPlain) return nil;
    return [_line stringByAppendingString:_sky == SovSkyNice ? @", so this one\u2019s shorter." : _sky == SovSkyFair ? @", so this one\u2019s a little shorter." : @", so this one\u2019s longer."];
}
@end

#pragma mark - Asking

@implementation SovereignWeather { SovWeather *_last; NSDate *_tried; BOOL _asking; NSInteger _turn; NSDictionary *_place; BOOL _read; }

+ (instancetype)shared { static SovereignWeather *me; static dispatch_once_t once; dispatch_once(&once, ^{ me = [self new]; }); return me; }
- (instancetype)init {
    if ((self = [super init])) {
        _clock = ^{ return [NSDate date]; };
        _fetch = ^(NSURL *url, void (^then)(id)) {
            NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
            c.HTTPAdditionalHeaders = @{@"User-Agent": @"Sovereign"};        // or it would say TikTok, and which phone
            c.HTTPShouldSetCookies = NO; c.timeoutIntervalForRequest = 12;
            NSURLSession *s = [NSURLSession sessionWithConfiguration:c];
            [[s dataTaskWithURL:url completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                BOOL ok = d.length && d.length < 400000 && [(NSHTTPURLResponse *)r statusCode] == 200;
                then(ok ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil);
            }] resume];
            [s finishTasksAndInvalidate];
        };
    }
    return self;
}
+ (BOOL)on { return [SovereignManager on:kOn]; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @NO}];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { [SovereignWeather.shared freshen]; }];
}

+ (NSArray<NSDictionary *> *)rows {
    return @[
        @{@"key": kOn, @"title": @"Follow the weather", @"yours": @YES, @"was": @"dynamic limits rain sun sunny outside nice day forecast daylight",
          @"detail": @"Your scrolling sessions get shorter when the weather\u2019s nice and longer when it rains. If you don\u2019t pick a city, Sovereign goes by daylight."},
        @{@"title": @"Your city", @"needs": kOn, @"was": @"weather location place forecast",
          @"detail": @"Pick any city. Open-Meteo, the weather service, gets the city\u2019s rough location, not yours.",
          @"value": ^NSString * { return [SovereignWeather.shared.place[@"name"] componentsSeparatedByString:@","].firstObject; },
          @"action": ^(UIViewController *from) { [SovWeatherPlaceScreen presentFrom:from done:^{ if ([from respondsToSelector:@selector(rebuild)]) ((void (*)(id, SEL))[(id)from methodForSelector:@selector(rebuild)])(from, @selector(rebuild)); }]; }},
    ];
}

- (SovWeather *)now {
    if (![SovereignWeather on]) return nil;
    NSDate *t = self.clock(); double age = _last ? [t timeIntervalSinceDate:_last.asked] : INFINITY;
    if (self.place && age >= 0 && age < kGood) {
        // It was day when we asked. The sun may be gone since.
        if (_last.line && age > 1800 && SovRoomSun(t, SovereignRoom.zone, NULL) < -4) return nil;
        return _last;
    }
    return [SovWeather daylightAt:t zone:SovereignRoom.zone];
}
- (NSInteger)bend:(NSInteger)number { SovWeather *w = self.now; return w ? [w bend:number] : number; }

- (void)freshen {
    NSDictionary *p = self.place; NSDate *t = self.clock();
    if (!p || _asking || ![SovereignWeather on]) return;
    if (_last && fabs([t timeIntervalSinceDate:_last.asked]) < kEvery) return;
    if (_tried && fabs([t timeIntervalSinceDate:_tried]) < kAgain) return;
    _asking = YES; _tried = t; NSInteger turn = ++_turn;
    NSString *where = [NSString stringWithFormat:@"latitude=%.1f&longitude=%.1f&current=", [p[@"lat"] doubleValue], [p[@"lon"] doubleValue]];
    NSURL *sky = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.open-meteo.com/v1/forecast?%@temperature_2m,apparent_temperature,precipitation,weather_code,is_day,wind_gusts_10m", where]];
    NSURL *air = [NSURL URLWithString:[NSString stringWithFormat:@"https://air-quality-api.open-meteo.com/v1/air-quality?%@us_aqi", where]];
    void (^fetch)(NSURL *, void (^)(id)) = self.fetch;
    fetch(sky, ^(id f) { fetch(air, ^(id a) { dispatch_async(dispatch_get_main_queue(), ^{
        if (turn != self->_turn) return;      // another city since
        self->_asking = NO;
        SovWeather *w = [SovWeather from:f air:a at:t];
        [SovereignInspector log:[@"weather: " stringByAppendingString:w ? w.line ?: @"nothing to say" : @"no answer"]];
        if (w) { self->_last = w; self->_tried = nil; }
    }); }); });
}

#pragma mark Where

static NSURL *sovPlaceFile(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"Sovereign/weather/place.plist"]];
}
- (NSDictionary *)place {
    if (!_read) { NSDictionary *d = [NSDictionary dictionaryWithContentsOfURL:sovPlaceFile() error:nil]; _place = sovString(d, @"name") && !isnan(sovNumber(d, @"lat")) && !isnan(sovNumber(d, @"lon")) ? d : nil; _read = YES; }
    return _place;
}
- (void)setPlace:(NSDictionary *)place {
    NSURL *file = sovPlaceFile(), *folder = file.URLByDeletingLastPathComponent;
    _place = [place copy]; _read = YES; _last = nil; _tried = nil; _asking = NO; _turn++;
    if (!place) { [NSFileManager.defaultManager removeItemAtURL:file error:nil]; return; }
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [folder setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    [place writeToURL:file error:nil];
    [self freshen];
}

- (void)find:(NSString *)name then:(void (^)(NSArray<NSDictionary *> *, NSString *))then {
    name = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (name.length < 2) { then(@[], nil); return; }
    NSURLComponents *u = [NSURLComponents componentsWithString:@"https://geocoding-api.open-meteo.com/v1/search"];
    u.queryItems = @[[NSURLQueryItem queryItemWithName:@"name" value:name], [NSURLQueryItem queryItemWithName:@"count" value:@"8"], [NSURLQueryItem queryItemWithName:@"language" value:@"en"], [NSURLQueryItem queryItemWithName:@"format" value:@"json"]];
    self.fetch(u.URL, ^(id json) {
        NSMutableArray *out = [NSMutableArray array]; NSMutableSet *had = [NSMutableSet set];
        id all = [json isKindOfClass:NSDictionary.class] ? json[@"results"] : nil;
        if ([all isKindOfClass:NSArray.class]) for (id r in all) {
            NSString *city = [r isKindOfClass:NSDictionary.class] ? sovString(r, @"name") : nil; double lat = sovNumber(r, @"latitude"), lon = sovNumber(r, @"longitude");
            if (!city || isnan(lat) || isnan(lon)) continue;
            NSString *kind = sovString(r, @"feature_code");      // PPL...: a place where people live. The rest is zoos and airports
            if (kind && ![kind hasPrefix:@"PPL"]) continue;
            NSString *more = sovString(r, @"admin1"), *land = sovString(r, @"country"); BOOL home = [sovString(r, @"country_code") isEqual:@"US"];
            NSString *full = [[@[city, home && more ? more : land ?: more ?: @""] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@", "];
            if (!home && more && land) full = [NSString stringWithFormat:@"%@, %@, %@", city, more, land];
            if ([had containsObject:full]) continue;
            [had addObject:full];
            [out addObject:@{@"name": full, @"lat": @(round(lat * 10) / 10), @"lon": @(round(lon * 10) / 10)}];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ then(out, json ? (out.count ? nil : @"Couldn\u2019t find a city with that name.") : @"Couldn\u2019t look up that city. Are you online?"); });
    });
}
@end

#pragma mark - Which city

@interface SovWeatherPlaceScreen () <UITextFieldDelegate>
@end
@implementation SovWeatherPlaceScreen { UITextField *_name; NSArray<NSDictionary *> *_found; NSString *_problem; NSInteger _turn; dispatch_block_t _then; }
+ (void)presentFrom:(UIViewController *)from done:(dispatch_block_t)done {
    SovWeatherPlaceScreen *me = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped]; me->_then = [done copy];
    UINavigationController *nav = sovNav(me);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    [from presentViewController:nav animated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Your city";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(p_close)];
    _name = [UITextField new]; _name.placeholder = @"Chicago"; _name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody]; _name.adjustsFontForContentSizeCategory = YES;
    _name.returnKeyType = UIReturnKeySearch; _name.autocorrectionType = UITextAutocorrectionTypeNo; _name.textContentType = UITextContentTypeAddressCity; _name.delegate = self;
    _name.clearButtonMode = UITextFieldViewModeWhileEditing; _name.accessibilityLabel = @"City"; _name.translatesAutoresizingMaskIntoConstraints = NO;
    [_name addTarget:self action:@selector(p_typed) forControlEvents:UIControlEventEditingChanged];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; if (!SovereignWeather.shared.place) [_name becomeFirstResponder]; }
- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; if (_then) _then(); }
- (void)p_typed {      // looks after a short pause, not at every letter
    NSInteger turn = ++_turn;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (turn == self->_turn) [self p_look]; });
}
- (void)p_look {
    NSInteger turn = ++_turn;
    [SovereignWeather.shared find:_name.text ?: @"" then:^(NSArray<NSDictionary *> *places, NSString *problem) {
        if (turn != self->_turn) return;
        self->_found = places; self->_problem = problem;
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationNone];
    }];
}
- (BOOL)textFieldShouldReturn:(UITextField *)f { [f resignFirstResponder]; [self p_look]; return NO; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? 1 : s == 1 ? _found.count : SovereignWeather.shared.place != nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 1) return _problem;
    if (s == 2) return @"Weather from Open-Meteo.com (CC BY 4.0). While this is on, Sovereign asks for the weather there every three hours or so. Open-Meteo sees the city\u2019s rough coordinates and your IP address, and nothing about you or TikTok.";
    NSString *now = SovereignWeather.shared.place[@"name"];
    return now ? [NSString stringWithFormat:@"Now: %@", now] : nil;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundConfiguration = UIBackgroundConfiguration.listGroupedCellConfiguration;
    if (p.section) {
        UIListContentConfiguration *w = [UIListContentConfiguration cellConfiguration];
        w.text = p.section == 1 ? _found[p.row][@"name"] : @"Forget this city";
        if (p.section == 2) w.textProperties.color = UIColor.systemRedColor;
        c.contentConfiguration = w; c.accessibilityTraits = UIAccessibilityTraitButton;
        return c;
    }
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    [c.contentView addSubview:_name];
    UILayoutGuide *m = c.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[[_name.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [_name.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [_name.topAnchor constraintEqualToAnchor:c.contentView.topAnchor], [_name.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor], [_name.heightAnchor constraintGreaterThanOrEqualToConstant:48]]];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (!p.section) return;
    SovereignWeather.shared.place = p.section == 1 ? _found[p.row] : nil;
    if (p.section == 1) { [self p_close]; return; }
    [t reloadData]; if (_then) _then();
}
@end
