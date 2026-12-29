// Just the good ones: ten videos picked from about a hundred, and then it is over.
//
// While it is on, each page of For You that TikTok loads keeps only its best one or two.
// Every video is weighed by three things that come with it or are known on this phone:
//
//   what others did      how many saved, liked and shared it, for each time it was played
//   what you do          how long you stay with its maker and its topics, from the journal
//   what TikTok expects  its own guess of how long you will stay
//
// Something for sale is never picked. When the last one is over the feed rests.
#import <UIKit/UIKit.h>
@class SovereignReason;

// What you stay for, from the videos the journal remembers. Any thread once made.
@interface SovTaste : NSObject
// @[handle, topics with newlines between, length, seconds, times], the newest first.
+ (instancetype)tasteFrom:(NSArray<NSArray *> *)rows;
- (double)for:(NSString *)handle topics:(NSArray<NSString *> *)topics why:(NSString **)why;   // 0 to 1, 0.5: no idea
@property (nonatomic, readonly) NSInteger videos;
@end

@interface SovereignGood : NSObject
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;                                              // any thread
- (void)start:(NSInteger)videos;                         // main thread
- (void)stop;
- (void)feedAppeared:(UIViewController *)feed;
@property (nonatomic, readonly) NSInteger seen, wanted, looked;   // 3 of 10, out of 41
@property (nonatomic, strong) SovTaste *taste;

// 0 to 1, and what speaks for it most, in a few words. Below zero: never.
+ (double)worthOf:(id)model taste:(SovTaste *)taste why:(NSString **)why;
+ (double)othersThink:(id)statistics why:(NSString **)why;   // 0 to 1, -1: too few to say
+ (void)chooseFrom:(NSMutableArray *)page dropped:(NSMutableArray *)dropped;   // any thread
+ (SovereignReason *)reasonToSkip:(id)model;
@end
