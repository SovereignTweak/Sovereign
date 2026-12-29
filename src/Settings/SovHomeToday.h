// What Sovereign blocked today: a count by kind and the last items with the
// reason for each. Kept in a small file on this phone, cleared at midnight.
#import <Foundation/Foundation.h>

@interface SovHomeToday : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSInteger total;
@property (nonatomic, readonly) NSArray<NSDictionary *> *kinds;    // @{@"title", @"count", @"kind": a SovKind}, biggest first
@property (nonatomic, readonly) NSArray<NSDictionary *> *items;    // newest first: who, text, why, when, kind
@property (nonatomic, readonly) NSInteger videosWatched;

- (void)note:(NSDictionary *)blocked;                              // userInfo of SovVideoBlockedNotification
- (instancetype)initWithFile:(NSString *)path;                     // for tests and previews
- (void)flush;                                                     // wait until it is on disk
@end
