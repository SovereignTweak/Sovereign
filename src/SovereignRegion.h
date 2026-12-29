// Which country TikTok thinks it is in.
#import <UIKit/UIKit.h>

@interface SovRegion : NSObject                                   // a country
@property (nonatomic, readonly, copy) NSString *code, *name, *flag, *mcc, *mnc;   // "JP", "Japan" in the phone's language, its flag, "440", "10"
+ (NSArray<SovRegion *> *)all;                                    // by name
+ (instancetype)code:(NSString *)code;                            // nil: not one of them
@end

@interface SovereignRegion : NSObject
+ (void)install;
+ (SovRegion *)chosen;                                            // nil: the switch is off or nothing was picked. Any thread, and quick
+ (void)choose:(SovRegion *)region;                               // nil: forget it
+ (NSString *)words;                                              // "Japan" with its flag, or "Not set", for the settings
@end

@interface SovRegionPicker : UITableViewController                // with a search field
@end
