// The sheet of "Pack for a flight": how long, the packing, the check before takeoff, and after landing.
#import <UIKit/UIKit.h>
#import "SovereignPack.h"

@interface SovPackSky : UIView                                // a plane on its way, under the sky of this hour
@property (nonatomic) double share;                          // of the way, 0 to 1
@property (nonatomic, copy) NSString *start, *end;           // under the two ends
- (void)go:(double)share;                                    // flies there
@property (nonatomic, readonly) CGPoint plane;
@end

@interface SovPackCheck : NSObject
@property (nonatomic, copy) NSString *text, *more;
@property (nonatomic) BOOL good;
// battery: 0 to 1, -1 unknown. ends: when the app's signature runs out, or nil.
+ (NSArray<SovPackCheck *> *)checksFor:(SovPackTrip *)trip battery:(double)battery charging:(BOOL)charging ends:(NSDate *)ends now:(NSDate *)now;
+ (NSDate *)signatureEnds;                                   // of this app, or of the one it runs in
+ (NSDate *)endIn:(NSData *)profile;                         // an embedded.mobileprovision
@end

NSString *SovPackTime(double seconds);                       // "3 h 10", "45 min"
NSString *SovPackBytes(double bytes);                        // "2.1 GB"

@interface SovPackScreen : UIViewController
+ (void)presentFrom:(UIViewController *)from;
@property (nonatomic, strong) SovereignPack *pack;           // replaced in tests and pictures
@property (nonatomic, readonly) SovPackSky *sky;
@property (nonatomic) double hours;
- (void)show;
@property (nonatomic, readonly) NSArray<NSString *> *words;  // everything it says, for tests
@end
