// Limits that follow the weather, for people who are trying to cut back: a nice day gives you a shorter session, a rainy one a longer one.
// The number you picked is only bent, never replaced, and the card says why. Off until you turn it on.
//
// Without a city it goes by daylight alone, which needs no network (SovRoomSun). With a city it asks
// Open-Meteo (open-meteo.com) for the weather there, at most every three hours and only while this is on.
// They get rounded coordinates of the city, never where the phone is, and as with any request, an IP address.
// At night nothing is bent, and rough weather never sends anybody outside.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SovSky) {
    SovSkyPlain,     // nothing to say: night, or dry but not inviting
    SovSkyNice,      // less, clearly
    SovSkyFair,      // a little less
    SovSkyWet,       // more: rain, snow, fog
    SovSkyRough,     // more, too: a storm, ice, great heat or cold, bad air
};

@interface SovWeather : NSObject
@property (nonatomic, readonly) SovSky sky;
@property (nonatomic, readonly) double celsius;              // NAN when it is only the daylight
@property (nonatomic, readonly, copy) NSString *line;        // "It’s 72° and sunny out", or nil when nothing is bent
@property (nonatomic, readonly, strong) NSDate *asked;
+ (instancetype)from:(id)forecast air:(id)air at:(NSDate *)asked;     // Open-Meteo's answers; nil when the first makes no sense
+ (instancetype)daylightAt:(NSDate *)when zone:(NSTimeZone *)zone;    // the sun alone
- (NSInteger)bend:(NSInteger)number;                         // 10 becomes 6, 8, 10 or 14
- (NSString *)why;                                           // "It’s 72° and sunny out, so this one’s shorter.", or nil
@end

@interface SovereignWeather : NSObject
+ (instancetype)shared;
+ (void)install;
+ (NSArray<NSDictionary *> *)rows;                           // for the Session section
+ (BOOL)on;
@property (nonatomic, readonly) SovWeather *now;             // nil when off or when there is nothing to go by
- (NSInteger)bend:(NSInteger)number;                         // the same number when there is nothing to go by
- (void)freshen;                                             // asks again if it is time to
// @{@"name": @"Chicago, Illinois", @"lat", @"lon"}. In a file of our own, left out of backups. nil forgets it, and the weather with it.
@property (nonatomic, copy) NSDictionary *place;
- (void)find:(NSString *)name then:(void (^)(NSArray<NSDictionary *> *places, NSString *problem))then;   // main queue

@property (nonatomic, copy) NSDate *(^clock)(void);          // in tests
@property (nonatomic, copy) void (^fetch)(NSURL *url, void (^then)(id json));   // in tests; then may come on any queue
@end

// Picks the city.
@interface SovWeatherPlaceScreen : UITableViewController
+ (void)presentFrom:(UIViewController *)from done:(dispatch_block_t)done;
@end
