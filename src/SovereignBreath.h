// Take a breath: for the times TikTok is open again before you have decided to open it.
//
// Coming straight back for the third time in an hour, it asks for one slow breath before the
// feed, and then whether you still want to. Made after "one sec", which was measured: people
// turned back in more than a third of the cases, and tried less often after some weeks
// (Gr\u00FCning, Riedel and Lorenz-Spreen, PNAS 2023).
#import "SovereignSession.h"

typedef NS_ENUM(NSInteger, SovBreathWhen) { SovBreathOff, SovBreathReflex, SovBreathAlways };   // as stored

@interface SovereignBreath : NSObject
+ (instancetype)shared;
+ (void)install;
- (void)left;                                    // TikTok goes away
- (void)opened;                                  // and is in front again, or for the first time
- (void)coming;                                  // about to be in front again
- (void)forgive;                                 // the next time does not count: Sovereign did it itself
@property (nonatomic, readonly) NSInteger today; // times it was opened
@property (nonatomic, copy) NSDate *(^clock)(void);                  // these are replaced
@property (nonatomic, copy) BOOL (^mayShow)(void);                   // in tests: For You is in front, and free
@property (nonatomic, copy) void (^show)(NSString *why);
@property (nonatomic, copy) BOOL (^playing)(void);                   // a video plays at this moment
@end

@interface SovBreathCard : SovSessionCover
- (instancetype)initWithWhy:(NSString *)why turned:(NSInteger)turned asked:(NSInteger)asked;
@property (nonatomic, copy) dispatch_block_t onOpen, onTurn;         // the feed after all; not now
- (void)finish;                                  // skips to the question
@property (nonatomic, readonly) BOOL asking;
@end
