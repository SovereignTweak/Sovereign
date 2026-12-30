#import "SovereignFar.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignGuard.h"
#import "SovereignJournal.h"
#import "SovereignManager.h"
#import "SovereignMeet.h"

static NSString *const kLine = @"sov_farLine", *const kTold = @"sov_farTold", *const kWay = @"sov_farWay", *const kPage = @"sov_farPage";
static const double kFilm = 24 * 0.019;              // metres a second: 24 pictures, four holes each, 4.75 mm from hole to hole (SMPTE 139)
static const double kOff = 0.015;                    // how wrong a comparison may be. Two percent is the promise
static const NSTimeInterval kApart = 600;            // between two lines on the feed
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }

#pragma mark - Real things

typedef struct {
    __unsafe_unretained NSString *ident, *name, *a, *many, *note, *line;     // a: with its article, or where a route begins; many: more of them, or where it ends
    double metres; SovFarKind kind; int fun; double lat, lon, toLat, toLon;
} SovFarRow;

// Looked up on 2026-12-28 at what is named behind each. Not looked up: the pool (50 m by its rules). Not one number: the
// giraffe, males are 16 to 18 feet, and the Moon, 5 % nearer or farther than its average in a month. City to city is the shortest way over the ground
// between the two city halls or main squares (far_test.m computes it from the coordinates). None of it is a road.
static const SovFarRow kThings[] = {
    {@"dollar", @"Dollar bill", @"a dollar bill", @"dollar bills", @"end to end", nil, 0.15596, SovFarLong, 5},                                                    // 6.14 in: uscurrency.gov
    {@"shark", @"IKEA shark", @"an IKEA shark", @"IKEA sharks", @"nose to tail", @"Your thumb has scrolled the length of an IKEA shark.", 1.0, SovFarLong, 9},          // BLÅHAJ, 100 cm: ikea.com
    {@"shaq", @"Shaquille O\u2019Neal", @"Shaquille O\u2019Neal", @"Shaquille O\u2019Neals", @"standing up", @"Your thumb has scrolled farther than Shaquille O\u2019Neal is tall.", 2.16, SovFarTall, 9},   // 7 ft 1: nba.com
    {@"hoop", @"Basketball hoop", @"a basketball hoop", @"basketball hoops", @"floor to rim", @"Your thumb has scrolled as high as a basketball hoop. It could dunk.", 3.048, SovFarTall, 3},   // 10 ft: NBA rule 1
    {@"giraffe", @"Giraffe", @"a giraffe", @"giraffes", @"a tall one", @"Your thumb has scrolled farther than a giraffe is tall.", 5.5, SovFarTall, 12},                            // 18 ft for a tall male: pbs.org
    {@"trex", @"T. rex", @"a T. rex", @"T. rexes", @"Sue, in Chicago", @"Your thumb has scrolled the length of a whole T. rex.", 12.34, SovFarLong, 10},                      // 40.5 ft: fieldmuseum.org
    {@"bowling", @"Bowling lane", @"a bowling lane", @"bowling lanes", @"foul line to head pin", @"Your thumb has scrolled the length of a bowling lane. Strike!", 18.288, SovFarLong, 5},     // 60 ft: USBC
    {@"whale", @"Blue whale", @"a blue whale", @"blue whales", @"the one in New York", @"Your thumb has scrolled the length of a blue whale.", 28.65, SovFarLong, 11},           // 94 ft: amnh.org
    {@"pool", @"Olympic pool", @"an Olympic pool", @"Olympic pools", @"one length", @"Your thumb has scrolled the length of an Olympic pool, and it stayed dry.", 50, SovFarLong, 3},     // World Aquatics
    {@"jumbo", @"Jumbo jet", @"a jumbo jet", @"jumbo jets", @"nose to tail", @"Your thumb has scrolled the length of a jumbo jet.", 70.66, SovFarLong, 6},         // 231 ft 10 in: skybrary.aero
    {@"liberty", @"Statue of Liberty", @"the Statue of Liberty", @"Statues of Liberty", @"ground to torch", @"Your thumb has scrolled as high as the Statue of Liberty\u2019s torch.", 92.99, SovFarTall, 8},   // 305 ft 1 in: nps.gov
    {@"saturn", @"Saturn V", @"the Saturn V", @"Saturn V rockets", @"the Moon rocket", @"Your thumb has scrolled farther than the Moon rocket was tall.", 110.6, SovFarTall, 6},             // 363 ft: NASA, by way of space.com
    {@"pyramid", @"Great Pyramid", @"the Great Pyramid", @"Great Pyramids", @"what is left of it", @"Your thumb has scrolled as high as the Great Pyramid.", 138.5, SovFarTall, 6},                         // 138.5 m today, 146.6 when new: Wikipedia
    {@"titanic", @"Titanic", @"the Titanic", @"Titanics", @"bow to stern", @"Your thumb has scrolled the length of the Titanic.", 269.06, SovFarLong, 10},              // 882 ft 9 in: Encyclopedia Titanica
    {@"eiffel", @"Eiffel Tower", @"the Eiffel Tower", @"Eiffel Towers", @"with the antenna", @"Your thumb has scrolled as high as the Eiffel Tower, and there was no line.", 330, SovFarTall, 8},    // toureiffel.paris, since 2022
    {@"empire", @"Empire State Building", @"the Empire State Building", @"Empire State Buildings", @"with the antenna", @"Your thumb has scrolled as high as the Empire State Building. So did King Kong.", 443.2, SovFarTall, 6},   // 1,454 ft: esbnyc.com
    {@"wtc", @"One World Trade Center", @"One World Trade Center", @"One World Trade Centers", @"with the spire", @"Your thumb has scrolled as high as One World Trade Center.", 541.3, SovFarTall, 3},         // 1,776 ft: mymodernmet.com, globalnews.ca
    {@"burj", @"Burj Khalifa", @"the Burj Khalifa", @"Burj Khalifas", @"all 163 floors", @"Your thumb has scrolled up all 163 floors of the Burj Khalifa.", 828, SovFarTall, 7},                         // Guinness
    {@"washington", @"Mount Washington", @"Mount Washington", @"Mount Washingtons", @"above the sea", @"This thumb climbed Mt. Washington.", 1916.7, SovFarTall, 5},  // 6,288 ft: USGS, on New Hampshire's own sign
    {@"gate", @"Golden Gate Bridge", @"the Golden Gate Bridge", @"Golden Gate Bridges", @"end to end", @"Your thumb has scrolled the length of the Golden Gate Bridge.", 2737, SovFarLong, 7},      // 8,981 ft: goldengate.org
    {@"fuji", @"Mount Fuji", @"Mount Fuji", @"Mount Fujis", @"above the sea", @"Your thumb has scrolled as high as Mount Fuji.", 3776, SovFarTall, 5},                          // jma.go.jp
    {@"everest", @"Mount Everest", @"Mount Everest", @"Mount Everests", @"above the sea", @"Your thumb has scrolled as high as Mount Everest. It\u2019s all downhill from here.", 8848.86, SovFarTall, 9},                 // Nepal and China, 2020
    {@"mariana", @"Mariana Trench", @"the Mariana Trench", @"Mariana Trenches", @"all the way down", @"Your thumb has scrolled as deep as the Mariana Trench.", 10935, SovFarDeep, 9},               // Greenaway and others, 2021
    {@"half", @"Half marathon", @"a half marathon", @"half marathons", @"start to finish", @"Your thumb has scrolled a half marathon.", 21097.5, SovFarLong, 4},          // half of the marathon
    {@"marathon", @"Marathon", @"a marathon", @"marathons", @"start to finish", @"As movie film, your videos would be as long as a marathon.", 42195, SovFarLong, 8},                  // World Athletics
    {@"tunnel", @"Channel Tunnel", @"the Channel Tunnel", @"Channel Tunnels", @"England to France", @"As movie film, your videos would reach all the way under the English Channel.", 50450, SovFarLong, 5},    // eurostar.com, ice.org.uk
    {@"baltimore", @"Baltimore to Washington", @"Baltimore", @"Washington", nil, @"As movie film, your videos would reach from Baltimore to Washington.", 56200, SovFarRoute, 7, 39.2904, -76.6122, 38.9072, -77.0369},
    {@"space", @"Space", @"to space", @"times the way to space", @"the K\u00E1rm\u00E1n line", @"As movie film, your videos would reach space.", 100000, SovFarGo, 9},          // 100 km: FAI
    {@"philly", @"Philadelphia to New York", @"Philadelphia", @"New York", nil, @"As movie film, your videos would reach from Philadelphia to New York.", 129600, SovFarRoute, 7, 39.9526, -75.1652, 40.7128, -74.0060},
    {@"sandiego", @"San Diego to Los Angeles", @"San Diego", @"Los Angeles", nil, @"As movie film, your videos would reach from San Diego to Los Angeles.", 179400, SovFarRoute, 8, 32.7157, -117.1611, 34.0522, -118.2437},
    {@"dc", @"New York to Washington", @"New York", @"Washington", nil, @"As movie film, your videos would reach from New York to Washington.", 327900, SovFarRoute, 6, 40.7128, -74.0060, 38.9072, -77.0369},
    {@"california", @"San Francisco to Los Angeles", @"San Francisco", @"Los Angeles", nil, @"As movie film, your videos would reach from San Francisco to Los Angeles.", 559000, SovFarRoute, 6, 37.7749, -122.4194, 34.0522, -118.2437},
    {@"chicago", @"New York to Chicago", @"New York", @"Chicago", nil, @"As movie film, your videos would reach from New York to Chicago.", 1147200, SovFarRoute, 6, 40.7128, -74.0060, 41.8781, -87.6298},
    {@"miami", @"Boston to Miami", @"Boston", @"Miami", nil, @"As movie film, your videos would reach from Boston to Miami.", 2022000, SovFarRoute, 7, 42.3601, -71.0589, 25.7617, -80.1918},
    {@"coast", @"New York to Los Angeles", @"New York", @"Los Angeles", @"coast to coast", @"As movie film, your videos would reach from coast to coast.", 3944400, SovFarRoute, 9, 40.7128, -74.0060, 34.0522, -118.2437},
    {@"london", @"New York to London", @"New York", @"London", @"over the Atlantic", @"As movie film, your videos would reach across the Atlantic.", 5585200, SovFarRoute, 8, 40.7128, -74.0060, 51.5074, -0.1278},
    {@"earth", @"Through the Earth", @"through the Earth", @"times through the Earth", @"and out the other side", @"As movie film, your videos would reach through the Earth and out the other side.", 12742000, SovFarGo, 9},   // twice the mean radius: NASA Earth fact sheet
    {@"sydney", @"New York to Sydney", @"New York", @"Sydney", nil, @"As movie film, your videos would reach from New York to Sydney.", 15988000, SovFarRoute, 6, 40.7128, -74.0060, -33.8688, 151.2093},
    {@"wall", @"Great Wall of China", @"the Great Wall of China", @"Great Walls of China", @"all of it", @"As movie film, your videos would be as long as the Great Wall of China.", 21196180, SovFarLong, 8},   // China's heritage survey, 2012
    {@"satellite", @"TV satellite", @"to a TV satellite", @"times the way to a TV satellite", @"where they hang still", @"As movie film, your videos would reach the TV satellites.", 35786000, SovFarGo, 6},   // geostationary height; far_test.m computes it
    {@"world", @"Around the world", @"around the world", @"times around the world", @"at the equator", @"As movie film, your videos would reach around the world.", 40075000, SovFarGo, 12},      // space.com; far_test.m computes it
    {@"moon", @"The Moon", @"to the Moon", @"times to the Moon", @"on average", @"As movie film, your videos would reach the Moon.", 384400000, SovFarGo, 12},                   // nasa.gov
    {@"home", @"To the Moon and back", @"to the Moon and back", @"times to the Moon and back", @"home again", @"As movie film, your videos would reach the Moon and back.", 768800000, SovFarGo, 12},
};
enum { kCount = sizeof kThings / sizeof *kThings };

@interface SovFarThing () { @public const SovFarRow *row; } @end
@implementation SovFarThing
+ (NSArray<SovFarThing *> *)all {
    static NSArray *all; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *list = [NSMutableArray array];
        for (int i = 0; i < kCount; i++) { SovFarThing *t = [self new]; t->row = kThings + i; [list addObject:t]; }
        all = [list copy];
    });
    return all;
}
+ (SovFarThing *)named:(NSString *)ident { for (SovFarThing *t in [self all]) if ([t.ident isEqual:ident]) return t; return nil; }
- (NSString *)ident { return row->ident; }
- (NSString *)name { return row->name; }
- (NSString *)note { return row->note ?: @"in a straight line"; }
- (NSString *)line { return row->line; }
- (double)metres { return row->metres; }
- (SovFarKind)kind { return row->kind; }
- (SovFarWay)way { return row->metres < 25000 ? SovFarThumb : SovFarFilm; }
- (CGPoint)from { return CGPointMake(row->lon, row->lat); }
- (CGPoint)to { return CGPointMake(row->toLon, row->toLat); }

// "Halfway " and "42% of the way " go in front of this.
- (NSString *)p_way {
    switch (row->kind) {
        case SovFarTall:  return [@"up " stringByAppendingString:row->a];
        case SovFarDeep:  return [@"down " stringByAppendingString:row->a];
        case SovFarLong:  return [@"along " stringByAppendingString:row->a];
        case SovFarRoute: return [NSString stringWithFormat:@"from %@ to %@", row->a, row->many];
        case SovFarGo:    return row->a;
    }
}
- (NSString *)p_one {
    switch (row->kind) {
        case SovFarTall:  return [@"The height of " stringByAppendingString:row->a];
        case SovFarDeep:  return [@"The depth of " stringByAppendingString:row->a];
        case SovFarLong:  return [@"The length of " stringByAppendingString:row->a];
        case SovFarRoute: return [@"All the way " stringByAppendingString:self.p_way];
        case SovFarGo:    return [[row->ident isEqual:@"world"] ? @"Once " : @"All the way " stringByAppendingString:row->a];
    }
}
// "36 feet short of " goes in front of this.
- (NSString *)p_goal {
    switch (row->kind) {
        case SovFarTall:  return [@"the top of " stringByAppendingString:row->a];
        case SovFarDeep:  return [@"the bottom of " stringByAppendingString:row->a];
        case SovFarLong:  return row->a;
        case SovFarRoute: return [NSString stringWithFormat:@"%@, from %@", row->many, row->a];
        case SovFarGo:    return @{@"space": @"space", @"earth": @"the other side of the Earth", @"satellite": @"a TV satellite", @"world": @"a lap of the world", @"moon": @"the Moon", @"home": @"home, by way of the Moon"}[row->ident];
    }
}
@end

#pragma mark - Words

NSLocale *(^SovFarLocale)(void) = ^{ return NSLocale.currentLocale; };
NSLocale *SovFarEnglish(void) { return [NSLocale localeWithLocaleIdentifier:[@"en_" stringByAppendingString:SovFarLocale().countryCode ?: @"US"]]; }

static NSString *sovNumber(double n, int digits) {
    static NSNumberFormatter *f;
    f = f ?: [NSNumberFormatter new];
    f.locale = SovFarEnglish();
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.minimumFractionDigits = 0; f.maximumFractionDigits = digits;
    return [f stringFromNumber:@(n)];
}
static NSString *sovCapital(NSString *s) { return s.length ? [[s substringToIndex:1].localizedUppercaseString stringByAppendingString:[s substringFromIndex:1]] : s; }

// The amount and its unit, and what it comes to in metres once it is rounded.
static double sovMeasure(double metres, double *amount, int *digits, NSUnitLength **unit) {
    NSString *system = [SovFarLocale() objectForKey:NSLocaleMeasurementSystem];
    BOOL feet = [system isEqual:@"U.S."], miles = feet || [system isEqual:@"U.K."];       // in Britain a walk is in metres and a drive in miles
    double size = 1;
    if (metres >= (miles ? 1609.344 : 1000)) { size = miles ? 1609.344 : 1000; *unit = miles ? NSUnitLength.miles : NSUnitLength.kilometers; }
    else if (feet) { BOOL small = metres < 0.3; size = small ? 0.0254 : 0.3048; *unit = small ? NSUnitLength.inches : NSUnitLength.feet; }
    else { BOOL small = metres < 1; size = small ? 0.01 : 1; *unit = small ? NSUnitLength.centimeters : NSUnitLength.meters; }
    double n = metres / size;
    *digits = n < 10 ? 1 : 0;
    if (size > 1 && n >= 10 && n < 100) *digits = 1;
    double step = pow(10, -*digits);
    *amount = round(n / step) * step;
    return *amount * size;
}
NSString *SovFarLength(double metres, BOOL words) {
    static NSMeasurementFormatter *f;
    f = f ?: [NSMeasurementFormatter new];
    f.locale = SovFarEnglish();
    f.unitOptions = NSMeasurementFormatterUnitOptionsProvidedUnit;
    f.unitStyle = words ? NSFormattingUnitStyleLong : NSFormattingUnitStyleMedium;
    double amount; int digits; NSUnitLength *unit;
    sovMeasure(MAX(metres, 0), &amount, &digits, &unit);
    NSNumberFormatter *n = [NSNumberFormatter new];              // a new one: the formatter does not notice when its own is changed
    n.locale = f.locale; n.numberStyle = NSNumberFormatterDecimalStyle; n.maximumFractionDigits = digits;
    f.numberFormatter = n;
    return [f stringFromMeasurement:[[NSMeasurement alloc] initWithDoubleValue:amount unit:unit]];
}

static NSString *sovDate(NSDate *d, NSString *pattern) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = SovFarEnglish();
    f.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    [f setLocalizedDateFormatFromTemplate:pattern];
    return [f stringFromDate:d];
}
static double sovTwo(double n) { double p = pow(10, floor(log10(n)) - 1); return round(n / p) * p; }       // 58,317: 58,000

NSString *SovFarWhen(double days, NSDate *now) {
    if (!(days < 4e14)) return @"not at this pace";
    NSCalendar *c = NSCalendar.currentCalendar;
    double years = days / 365.2425;
    if (years >= 7000) return [NSString stringWithFormat:@"in %@ years", sovNumber(sovTwo(years), 0)];
    NSDate *then = [now dateByAddingTimeInterval:MAX(days, 0) * 86400];
    NSInteger nights = [c components:NSCalendarUnitDay fromDate:[c startOfDayForDate:now] toDate:[c startOfDayForDate:then] options:0].day;
    if (nights <= 0) return @"today";
    if (nights == 1) return @"tomorrow";
    if (nights < 14) return [NSString stringWithFormat:@"in %ld days", (long)nights];
    if (nights < 300) return [@"around " stringByAppendingString:sovDate(then, @"dMMMM")];
    if (years < 4) return [@"in " stringByAppendingString:sovDate(then, @"MMMMyyyy")];
    NSInteger year = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] component:NSCalendarUnitYear fromDate:then];
    return [NSString stringWithFormat:years < 300 ? @"in %ld" : @"in the year %ld", (long)year];
}

#pragma mark - A true comparison

@implementation SovFarSaying
+ (SovFarSaying *)p_say:(NSString *)text about:(SovFarThing *)t is:(double)metres claims:(double)claimed {
    if (fabs(claimed / metres - 1) > kOff) return nil;      // it would sound better than it is
    SovFarSaying *s = [self new];
    s->_text = sovCapital(text); s->_thing = t; s->_ratio = claimed / t.metres; s->_claimed = claimed;
    return s;
}

// The one that is best said of this thing, and how good it is.
+ (SovFarSaying *)p_of:(SovFarThing *)t metres:(double)m score:(double *)score {
    const SovFarRow *row = t->row;
    double r = m / row->metres, gap = fabs(m - row->metres), amount; int digits; NSUnitLength *unit;
    double gapSaid = gap > 0 ? sovMeasure(gap, &amount, &digits, &unit) : 0;
    SovFarSaying *best = nil, *s;
    *score = -1;
    #define TRY(points, words, claim) if ((points) > *score && (s = [self p_say:(words) about:t is:m claims:(claim)])) { best = s; *score = (points); }
    BOOL route = row->kind == SovFarRoute, go = row->kind == SovFarGo, crowd = row->metres < 60 && ![@[@"shaq", @"hoop", @"bowling", @"pool"] containsObject:row->ident];
    if (fabs(r - 1) < 0.008) TRY(100, [t p_one], row->metres);
    if (r >= 0.9 && r < 1) TRY(r > 0.955 ? 92 : 77, ([NSString stringWithFormat:@"%@ short of %@", SovFarLength(gap, YES), [t p_goal]]), row->metres - gapSaid);
    if (fabs(r - 0.5) < 0.005) TRY(86, [@"halfway " stringByAppendingString:[t p_way]], row->metres / 2);
    if (route && fabs(r / 2 - 1) < 0.01) TRY(90, ([NSString stringWithFormat:@"%@ to %@ and back", row->a, row->many]), row->metres * 2);
    if (route && fabs(r / 1.5 - 1) < 0.01) TRY(84, ([NSString stringWithFormat:@"%@ to %@, and halfway back", row->a, row->many]), row->metres * 1.5);
    if (r > 1 && r < 1.25) {
        NSString *all = route || go ? [t p_one] : row->a;
        TRY(r < 1.06 ? 76 : 62, ([NSString stringWithFormat:@"%@, and %@ more", all, SovFarLength(gap, YES)]), row->metres + gapSaid);
    }
    NSString *many = route ? [@"times " stringByAppendingString:[t p_way]] : row->many;
    if (r >= 1.5 && r < 9.95) {
        if (go) TRY(78, [@"twice " stringByAppendingString:row->a], 2 * row->metres);
        TRY(78, ([NSString stringWithFormat:@"%@ %@", sovNumber(round(r), 0), many]), round(r) * row->metres);
        TRY(go && row->metres > 4e7 ? 72 : go ? 60 : 66, ([NSString stringWithFormat:@"%@ %@", sovNumber(round(r * 10) / 10, 1), many]), round(r * 10) / 10 * row->metres);
    }
    if (r >= 9.95 && (go || (crowd && r < 20000))) {
        double n = r < 100 ? round(r) : sovTwo(r);
        if (fabs(n / r - 1) > 0.012) n = round(r / pow(10, MAX(floor(log10(r)) - 2, 0))) * pow(10, MAX(floor(log10(r)) - 2, 0));
        TRY(go ? 50 : n >= 100 && n <= 300 ? 67 : 58,       // a crowd that can still be drawn
             ([NSString stringWithFormat:@"%@ %@", sovNumber(n, 0), many]), n * row->metres);
    }
    double part = round(r * 100);
    if (r < 0.92 && part >= 12) TRY(row->kind == SovFarLong ? 38 : 45, row->kind == SovFarLong ? ([NSString stringWithFormat:@"%.0f%% of %@", part, row->a]) : ([NSString stringWithFormat:@"%.0f%% of the way %@", part, [t p_way]]), part / 100 * row->metres);
    if (r > 1 && r < 5 && !route && !go) TRY(20, ([NSString stringWithFormat:@"%@ %@", sovNumber(round(r * 100) / 100, 2), many]), round(r * 100) / 100 * row->metres);
    #undef TRY
    if (best) *score += row->fun;
    return best;
}

+ (NSArray<SovFarSaying *> *)about:(double)metres {
    if (!(metres > 0) || !isfinite(metres)) return @[];
    NSMutableArray *found = [NSMutableArray array];
    for (SovFarThing *t in [SovFarThing all]) {
        double score;
        SovFarSaying *s = [self p_of:t metres:metres score:&score];
        if (s) [found addObject:@[@(score), s]];
    }
    [found sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
    NSMutableArray *list = [NSMutableArray array];
    for (NSArray *f in found) [list addObject:f[1]];
    return list;
}
@end

#pragma mark - The history

static NSDate *sovDay(NSInteger day) {
    NSDateComponents *p = [NSDateComponents new];
    p.year = day / 10000; p.month = day / 100 % 100; p.day = day % 100;
    return [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] dateFromComponents:p];
}

@implementation SovFarStory {
    NSArray<NSArray<NSNumber *> *> *_days;
    double _page, _total[2], _pace[2];
}
- (instancetype)initWithDays:(NSArray<NSArray<NSNumber *> *> *)rows page:(double)page now:(NSDate *)now {
    if (!(self = [super init])) return nil;
    _days = [rows copy]; _page = page;
    if (!rows.count) return self;
    _since = sovDay(rows[0][0].integerValue);
    // Lately: the last four weeks, or since the beginning. Today is not over, so it only counts when there is little else.
    double lately[2] = {0, 0}, today[2] = {0, 0};
    NSCalendar *c = NSCalendar.currentCalendar;
    NSDate *start = [c startOfDayForDate:now];
    for (NSArray<NSNumber *> *d in rows) {
        double add[2] = {[self p_of:d by:SovFarThumb], [self p_of:d by:SovFarFilm]};
        NSInteger ago = [c components:NSCalendarUnitDay fromDate:sovDay(d[0].integerValue) toDate:start options:0].day;
        _videos += d[1].integerValue;
        for (int w = 0; w < 2; w++) { _total[w] += add[w]; if (ago <= 0) today[w] += add[w]; else if (ago <= 28) lately[w] += add[w]; }
    }
    NSInteger full = MIN(MAX([c components:NSCalendarUnitDay fromDate:_since toDate:start options:0].day, 0), 28);
    for (int w = 0; w < 2; w++) _pace[w] = full >= 3 ? lately[w] / full : (lately[w] + today[w]) / (full + 1);
    return self;
}
- (double)p_of:(NSArray<NSNumber *> *)d by:(SovFarWay)way { return way == SovFarThumb ? d[1].doubleValue * _page : [SovereignFar film:d[2].doubleValue]; }
- (double)metres:(SovFarWay)way { return _total[way]; }
- (double)pace:(SovFarWay)way { return _pace[way]; }
- (NSDate *)passed:(SovFarThing *)thing by:(SovFarWay)way {
    if (_total[way] < thing.metres) return nil;
    double sum = 0;
    for (NSArray<NSNumber *> *d in _days) if ((sum += [self p_of:d by:way]) >= thing.metres) return sovDay(d[0].integerValue);
    return sovDay(_days.lastObject[0].integerValue);
}
- (double)daysTo:(SovFarThing *)thing by:(SovFarWay)way { return _pace[way] > 0 ? MAX(thing.metres - _total[way], 0) / _pace[way] : INFINITY; }
- (SovFarThing *)next:(SovFarWay)way { for (SovFarThing *t in [SovFarThing all]) if (t.metres > _total[way]) return t; return nil; }
@end

#pragma mark - Counting

@implementation SovereignFar {
    NSString *_item;
    NSDate *_since;                                  // the video on screen came up
    double _guess[2];                                // about how far it is by now; the history knows
    BOOL _known, _asking, _measured;
}

+ (instancetype)shared {
    static SovereignFar *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _clock = ^{ return [NSDate date]; };
    _read = ^(void (^done)(SovFarStory *)) { [SovereignFar story:done]; };
    _mayTalk = ^BOOL { return [SovereignCalm shared].isFree && [SovereignMeet mayChat]; };
    _talk = ^(SovFarThing *t) {
        SovereignCalm *calm = [SovereignCalm shared];
        [calm say:t.line buttons:@[] for:6 picked:nil];
        [SovereignMeet chatted];
        SovFarPicture *picture = [SovFarPicture of:t ratio:1];
        [picture.widthAnchor constraintEqualToConstant:52].active = YES;
        [picture.heightAnchor constraintEqualToConstant:44].active = YES;
        [calm.line lead:picture tap:^{
            UIViewController *feed = [SovereignSession shared].feedInFront;
            if (feed) [SovFarScreen presentFrom:feed];
        }];
    };
    return self;
}

+ (BOOL)isOn { return [SovereignJournal isOn]; }
+ (double)film:(double)seconds { return MAX(seconds, 0) * kFilm; }
+ (SovFarWay)way { return [ud() integerForKey:kWay] == SovFarFilm ? SovFarFilm : SovFarThumb; }
+ (void)setWay:(SovFarWay)way { [ud() setInteger:way forKey:kWay]; }

// Points are drawn at `scale` pixels each (nativeScale: also on the phones that draw smaller than they count).
+ (double)pageOf:(double)points scale:(double)scale pixels:(CGSize)pixels pad:(BOOL)pad {
    double narrow = MIN(pixels.width, pixels.height), high = MAX(pixels.width, pixels.height);
    double ppi = pad ? (narrow == 1488 || (narrow == 1536 && scale < 2) ? 326 : 264)      // iPad mini, and the others
               : narrow == 1080 && high == 2340 ? 476                                    // the minis
               : narrow == 1080 && high == 1920 ? 401                                    // the old Plus ones
               : scale <= 2.01 ? 326 : 460;
    return points * scale / ppi * 0.0254;
}
+ (double)page {
    UIScreen *s = UIScreen.mainScreen;
    CGSize size = s.nativeBounds.size;
    double scale = s.nativeScale > 0 ? s.nativeScale : 3, points = MAX(size.width, size.height) / scale, seen = [ud() doubleForKey:kPage];
    // The list of videos ends where TikTok's bar with the tabs begins: 873 of 956 points.
    if (seen < points * 0.7 || seen > points) seen = points - 49 - (points >= 780 ? 34 : 0);
    return [self pageOf:seen scale:scale pixels:size pad:UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad];
}
// The list of videos itself, once each time TikTok opens.
- (void)p_measure {
    UIView *page = [SovereignSession shared].feedInFront.viewIfLoaded;
    CGSize screen = UIScreen.mainScreen.bounds.size;
    if (!page || screen.width > screen.height) return;
    NSMutableArray<UIView *> *look = [NSMutableArray arrayWithObject:page];
    for (NSUInteger i = 0; i < look.count && i < 60; i++) {
        UIView *v = look[i];
        double high = v.bounds.size.height;
        if ([v isKindOfClass:UITableView.class] && fabs(v.bounds.size.width - screen.width) < 1 && high > screen.height * 0.7 && high <= screen.height) {
            if (fabs([ud() doubleForKey:kPage] - high) > 0.5) [ud() setDouble:high forKey:kPage];
            _measured = YES;
            return;
        }
        [look addObjectsFromArray:v.subviews];
    }
}

// `far` has the days whose videos are no longer kept: only how many, and how long (SovereignJournal.m).
+ (void)story:(void (^)(SovFarStory *))done {
    [[SovereignJournal shared] ask:@"SELECT day, total(n), total(s) FROM (SELECT day, sum(times) n, sum(seconds) s FROM day WHERE blocked=0 GROUP BY day"
                                    " UNION ALL SELECT day, times, seconds FROM far) GROUP BY day ORDER BY day" with:@[] then:^(NSArray<NSArray *> *rows) {
        done([[SovFarStory alloc] initWithDays:rows page:[self page] now:[NSDate date]]);
    }];
}

+ (NSString *)recapFor:(NSInteger)videos {
    return [self isOn] && videos >= 10 ? [NSString stringWithFormat:@"What stayed with you from %@ of videos", SovFarLength(videos * [self page], YES)] : nil;
}

#pragma mark - The line on the feed

+ (NSDictionary *)row {
    return @{@"key": kLine, @"title": @"Tell me how far I\u2019ve scrolled", @"was": @"distance how far thumb scrolled metres miles giraffe eiffel tower moon landmark",
             @"detail": @"Shows a quick message when your thumb has scrolled as far as a giraffe is tall, then the Eiffel Tower, and so on."};
}
+ (void)install {
    [ud() registerDefaults:@{kLine: @YES}];
    [NSNotificationCenter.defaultCenter addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        [[self shared] shown:n.userInfo[@"model"]];
    }];
}

// Counts along, and asks the history only when something may have been passed.
- (void)shown:(id)model {
    if (![SovereignFar isOn] || ![SovereignManager on:kLine] || SovereignGuard.isOff) { _known = NO; _item = nil; return; }
    NSString *item = sovString(model, @"itemID");
    if (!item || [item isEqual:_item] || !sovIsVideo(model)) return;
    if (!_measured) [self p_measure];
    NSDate *now = self.clock();
    _guess[SovFarThumb] += [SovereignFar page];
    if (_item) _guess[SovFarFilm] += [SovereignFar film:MIN(MAX([now timeIntervalSinceDate:_since], 0), 600)];
    _item = item; _since = now;
    if (_asking || (_known && ![self p_passed:_guess].count)) return;
    NSDictionary *told = [ud() dictionaryForKey:kTold];
    NSTimeInterval ago = now.timeIntervalSince1970 - [told[@"at"] doubleValue];
    if (told && ((ago >= 0 && ago < kApart) || !self.mayTalk())) return;       // later, then
    _asking = YES;
    __weak SovereignFar *weak = self;
    self.read(^(SovFarStory *story) { [weak p_learn:story]; });
}

- (NSArray<SovFarThing *> *)p_passed:(const double *)metres {
    NSArray *told = [ud() dictionaryForKey:kTold][@"ids"];
    NSMutableArray *list = [NSMutableArray array];
    for (SovFarThing *t in [SovFarThing all]) if (t.metres <= metres[t.way] && ![told containsObject:t.ident]) [list addObject:t];
    return list;
}

- (void)p_learn:(SovFarStory *)story {
    _asking = NO;
    _known = YES;
    for (int w = 0; w < 2; w++) _guess[w] = [story metres:w];
    NSArray<SovFarThing *> *passed = [self p_passed:_guess];
    NSDictionary *told = [ud() dictionaryForKey:kTold];
    if (told && !passed.count) return;
    // What was passed before anybody counted is not news. Nor is what lies far behind.
    SovFarThing *news = nil;
    for (SovFarThing *t in told ? passed : @[]) if (t.line && _guess[t.way] < t.metres * 1.1 + [SovereignFar page] * (t.way == SovFarThumb ? 40 : 4000)) news = t;
    if (news && !self.mayTalk()) return;
    [ud() setObject:@{@"ids": [told[@"ids"] ?: @[] arrayByAddingObjectsFromArray:[passed valueForKey:@"ident"]],
                      @"at": news ? @(self.clock().timeIntervalSince1970) : told[@"at"] ?: @0} forKey:kTold];
    if (news) self.talk(news);
}
@end
