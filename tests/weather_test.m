// Limits that follow the weather. tests/run.sh weather
#import "../src/SovereignWeather.h"
#import "../src/SovereignSession.h"
#import "../src/SovereignRoom.h"
#import "../src/SovereignAfter.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void turn(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSDictionary *sky(double c, double feels, int code, int day, double gusts, double wet) {
    return @{@"current": @{@"temperature_2m": @(c), @"apparent_temperature": @(feels), @"weather_code": @(code), @"is_day": @(day), @"wind_gusts_10m": @(gusts), @"precipitation": @(wet)}};
}
static NSDictionary *air(int aqi) { return @{@"current": @{@"us_aqi": @(aqi)}}; }
static NSDate *at(int month, int day, int hour) {
    NSDateComponents *c = [NSDateComponents new]; c.year = 2027; c.month = month; c.day = day; c.hour = hour; c.timeZone = [NSTimeZone timeZoneWithName:@"America/Chicago"];
    return [NSCalendar.currentCalendar dateFromComponents:c];
}
static NSString *text(UIView *v) { NSMutableString *s = [NSMutableString string]; if ([v isKindOfClass:UILabel.class]) [s appendFormat:@"%@\n", [(UILabel *)v text]]; if ([v isKindOfClass:UIButton.class]) [s appendFormat:@"%@\n", [(UIButton *)v configuration].title ?: [(UIButton *)v configuration].attributedTitle.string]; for (UIView *w in v.subviews) [s appendString:text(w)]; return s; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setVolatileDomain:@{@"AppleLocale": @"en_US"} forName:NSArgumentDomain];
    [ud removeObjectForKey:@"sov_weather"];
    [SovereignWeather install];
    SovereignWeather *W = SovereignWeather.shared;
    __block NSDate *now = at(6, 15, 13); W.clock = ^{ return now; };
    SovereignRoom.zone = [NSTimeZone timeZoneWithName:@"America/Chicago"];
    NSMutableArray<NSURL *> *asked = [NSMutableArray array]; __block id skyNow = sky(22, 22, 0, 1, 15, 0), airNow = air(40); __block BOOL dead = NO;
    W.fetch = ^(NSURL *u, void (^then)(id)) { [asked addObject:u]; then(dead ? nil : [u.host hasPrefix:@"air"] ? airNow : [u.host hasPrefix:@"geo"] ? skyNow : skyNow); };

    printf("-- what it makes of the day\n");
    struct { NSDictionary *s, *a; SovSky sky; int ten; const char *what; } days[] = {
        {sky(22, 22, 0, 1, 15, 0), air(40), SovSkyNice, 6, "sunny and 72"}, {sky(22, 22, 2, 1, 15, 0), nil, SovSkyNice, 6, "partly cloudy, no word on the air"},
        {sky(9, 7, 3, 1, 15, 0), air(40), SovSkyFair, 8, "cloudy and cool"}, {sky(22, 22, 0, 1, 50, 0), air(40), SovSkyFair, 8, "sunny with wind"},
        {sky(12, 11, 61, 1, 15, 1), air(40), SovSkyWet, 14, "rain"}, {sky(12, 11, 3, 1, 15, 0.6), air(40), SovSkyWet, 14, "rain the code doesn't know about yet"},
        {sky(-1, -4, 73, 1, 15, .4), air(40), SovSkyWet, 14, "snow"}, {sky(8, 8, 45, 1, 5, 0), air(40), SovSkyWet, 14, "fog"},
        {sky(24, 24, 95, 1, 30, 4), air(40), SovSkyRough, 14, "a storm"}, {sky(24, 24, 0, 1, 10, 0), air(180), SovSkyRough, 14, "sunny, but smoke"},
        {sky(38, 41, 0, 1, 10, 0), air(40), SovSkyRough, 14, "sunny, but 100"}, {sky(-18, -25, 0, 1, 10, 0), air(40), SovSkyRough, 14, "sunny, but freezing"},
        {sky(20, 20, 1, 1, 80, 0), air(40), SovSkyRough, 14, "a gale"}, {sky(24, 24, 0, 1, 10, 0), air(120), SovSkyPlain, 10, "sunny with so-so air"},
        {sky(20, 20, 0, 0, 10, 0), air(40), SovSkyPlain, 10, "a clear night"}, {sky(12, 12, 61, 0, 10, 2), air(40), SovSkyPlain, 10, "a rainy night"},
        {sky(-3, -7, 0, 1, 10, 0), air(40), SovSkyPlain, 10, "cold and sunny"},
    };
    for (size_t i = 0; i < sizeof days / sizeof *days; i++) {
        SovWeather *w = [SovWeather from:days[i].s air:days[i].a at:now];
        check(w.sky == days[i].sky && [w bend:10] == days[i].ten && (w.why != nil) == (days[i].ten != 10), [NSString stringWithFormat:@"%s: ten is %ld. %@", days[i].what, (long)[w bend:10], w.why ?: @"-"]);
        if ([w.why containsString:@"!"] || [w.why containsString:@"\u2014"] || w.why.length > 60) check(NO, w.why);
    }
    check([[SovWeather from:days[0].s air:nil at:now].why isEqual:@"It\u2019s 72\u00B0 and sunny out, so this one\u2019s shorter."], @"in this phone's degrees");
    check(![SovWeather from:nil air:nil at:now] && ![SovWeather from:@{} air:nil at:now] && ![SovWeather from:@[] air:nil at:now] && ![SovWeather from:@{@"current": @{@"temperature_2m": NSNull.null}} air:nil at:now]
          && ![SovWeather from:sky(900, 900, 0, 1, 0, 0) air:nil at:now], @"nonsense is no weather");
    SovWeather *nice = [SovWeather from:days[0].s air:nil at:now];
    check([nice bend:15] == 9 && [nice bend:5] == 3 && [nice bend:1] == 1 && [nice bend:100] == 60, @"never down to nothing");

    printf("-- off, or no city: nobody is asked anything\n");
    W.place = nil; [W freshen]; turn(.05);
    check(!W.now && [W bend:10] == 10, @"off: the number stays");
    W.place = @{@"name": @"Chicago, Illinois", @"lat": @41.9, @"lon": @-87.7}; [W freshen]; turn(.05);
    check(!asked.count, @"off with a city: no request");
    W.place = nil; [ud setBool:YES forKey:@"sov_weather"]; [W freshen]; turn(.05);
    check(!asked.count && W.now.sky == SovSkyFair && [W bend:10] == 8, [NSString stringWithFormat:@"no city, one in the afternoon in June: %@", W.now.why]);
    now = at(6, 15, 23); check(!W.now && [W bend:10] == 10, @"no city, at night: the number stays");
    now = at(12, 20, 16); check(!W.now, @"no city, December, minutes before sunset: the number stays");
    check(!asked.count, @"and still no request");

    printf("-- with a city\n");
    now = at(6, 15, 13); W.place = @{@"name": @"Chicago, Illinois", @"lat": @41.8781136, @"lon": @-87.6297982}; turn(.1);
    check(asked.count == 2 && W.now.sky == SovSkyNice && [W bend:10] == 6, [NSString stringWithFormat:@"picked, asked, bent: %@", W.now.why]);
    NSString *all = [[asked valueForKey:@"absoluteString"] componentsJoinedByString:@" "];
    check([all containsString:@"latitude=41.9&longitude=-87.6&"] && ![all containsString:@"41.87"] && ![all containsString:@"Chicago"], @"only rounded coordinates go out");
    check([asked[0].scheme isEqual:@"https"] && [asked[0].host isEqual:@"api.open-meteo.com"] && [asked[1].host isEqual:@"air-quality-api.open-meteo.com"], @"to Open-Meteo and nobody else");
    for (int i = 0; i < 20; i++) { now = [now dateByAddingTimeInterval:300]; [W freshen]; } turn(.05);
    check(asked.count == 2, @"twenty looks within two hours: no second request");
    now = at(6, 15, 17); skyNow = sky(18, 18, 63, 1, 20, 3); check(W.now != nil, @"four hours old, just about good"); [W freshen]; turn(.1);
    check(asked.count == 4 && [W bend:10] == 14, [NSString stringWithFormat:@"asked again after three hours: %@", W.now.why]);
    now = at(6, 15, 20); check(W.now.sky == SovSkyWet, @"eight in June: still day");
    now = at(6, 15, 22); check(!W.now, @"after dark: not from an answer given by day");
    now = at(6, 16, 10); dead = YES; [W freshen]; turn(.1); NSUInteger n = asked.count; [W freshen]; turn(.05);
    check(asked.count == n && W.now.sky == SovSkyFair && isnan(W.now.celsius), @"no network: daylight, and no hammering");
    now = [now dateByAddingTimeInterval:16 * 60]; dead = NO; [W freshen]; turn(.1);
    check(W.now.sky == SovSkyWet, @"sixteen minutes later: tried again");
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject; NSURL *folder = [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"Sovereign/weather"]]; NSNumber *out = nil;
    [folder getResourceValue:&out forKey:NSURLIsExcludedFromBackupKey error:nil];
    BOOL told = NO; for (id v in ud.dictionaryRepresentation.allValues) told |= [[v description] containsString:@"Chicago"];
    check(!told && out.boolValue, @"the city is in no setting TikTok could read, and in no backup");
    W.place = nil; check(![NSFileManager.defaultManager fileExistsAtPath:[folder.path stringByAppendingPathComponent:@"place.plist"]] && isnan(W.now.celsius), @"forgotten means gone");

    printf("-- finding a city\n");
    __block NSArray *found; __block NSString *problem;
    skyNow = @{@"results": @[@{@"name": @"Portland", @"feature_code": @"PPLA2", @"admin1": @"Oregon", @"country": @"United States", @"country_code": @"US", @"latitude": @45.52345, @"longitude": @-122.67621},
        @{@"name": @"Portland", @"admin1": @"Maine", @"country": @"United States", @"country_code": @"US", @"latitude": @43.65737, @"longitude": @-70.2589},
        @{@"name": @"Portland", @"admin1": @"Victoria", @"country": @"Australia", @"country_code": @"AU", @"latitude": @-38.34, @"longitude": @141.6}, @{@"name": @"Portland Zoo", @"feature_code": @"ZOO", @"country": @"United States", @"country_code": @"US", @"latitude": @45.5, @"longitude": @-122.7}, @{@"name": @"Nowhere"}, @"what"]};
    [W find:@" Portland " then:^(NSArray *p, NSString *e) { found = p; problem = e; }]; turn(.1);
    check(found.count == 3 && [found[0][@"name"] isEqual:@"Portland, Oregon"] && [found[2][@"name"] isEqual:@"Portland, Victoria, Australia"] && [found[0][@"lat"] doubleValue] == 45.5, [[found valueForKey:@"name"] componentsJoinedByString:@" / "]);
    check([asked.lastObject.query containsString:@"name=Portland&"], @"asked for the name alone");
    skyNow = @{}; [W find:@"Zzzzx" then:^(NSArray *p, NSString *e) { found = p; problem = e; }]; turn(.1); check(!found.count && problem, problem);
    dead = YES; [W find:@"Boston" then:^(NSArray *p, NSString *e) { found = p; problem = e; }]; turn(.1); check(!found.count && [problem containsString:@"online"], problem); dead = NO;
    n = asked.count; [W find:@"B" then:^(NSArray *p, NSString *e) { problem = e; }]; turn(.05); check(asked.count == n && !problem, @"one letter asks nobody");

    printf("-- on the cards\n");
    NSString *card = text([[SovSessionAskCard alloc] initWithVideos:6 minutes:9 last:SovPlanVideos why:nice.why]), *usual = text([[SovSessionAskCard alloc] initWithVideos:10 minutes:15 last:SovPlanVideos]);
    check([card containsString:nice.why] && [card containsString:@"6 videos"] && [card containsString:@"9 minutes"], @"the card says six, and why");
    check(![usual containsString:@"so this one"], @"and nothing on a usual day");
    skyNow = sky(22, 22, 0, 1, 15, 0); now = at(6, 15, 13); W.place = @{@"name": @"Chicago, Illinois", @"lat": @41.9, @"lon": @-87.6}; turn(.1);
    BOOL window = NO; for (SovIdea *i in [SovereignAfter.shared ideasAt:now]) window |= [i.text isEqual:@"It\u2019s 72\u00B0 and sunny out. Got a window?"];
    check(window, @"the last card may mention it");
    skyNow = sky(24, 24, 95, 1, 30, 4); W.place = @{@"name": @"Miami, Florida", @"lat": @25.8, @"lon": @-80.2}; turn(.1); window = NO;
    for (SovIdea *i in [SovereignAfter.shared ideasAt:now]) window |= [i.text containsString:@"Got a window?"] && [i.symbol isEqual:@"sun.max"];
    check(!window && [W bend:10] == 14, @"but not in a storm");
    W.place = nil; [ud removeObjectForKey:@"sov_weather"];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed); return failed ? 1 : 0;
} }
