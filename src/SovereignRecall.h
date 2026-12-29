// "Which one did you just see?" Once in a sitting of 25 videos or more, and at most once a
// day: three pictures, and only one of them was among the last ten videos. Who knows it goes
// on. Who does not sees that the videos are starting to blur, and can stop there.
//
// How little of a long scroll stays has been measured, that asking helps has not, and it stands
// in the way. So it is off until somebody wants it.
#import "SovereignSession.h"

@interface SovRecallPick : NSObject                 // one picture
@property (nonatomic, copy) NSString *item, *handle, *caption;
@property (nonatomic, copy) NSArray<NSString *> *covers;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) double stay;                  // seconds it was on screen
@property (nonatomic) BOOL seen;                    // the one
+ (instancetype)from:(id)model;                     // nil for a LIVE, and for what has no picture
@end

@interface SovRecallCard : SovSessionCover
- (instancetype)initWithPicks:(NSArray<SovRecallPick *> *)picks;
- (void)answer:(NSInteger)index;                    // -1: not sure
- (void)skip;
@property (nonatomic, readonly) BOOL blurred;       // they did not know
@property (nonatomic, readonly, copy) NSString *title, *text;
@property (nonatomic, copy) dispatch_block_t onOn, onEnough;
@end

@interface SovereignRecall : NSObject               // main thread
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
@property (nonatomic, readonly) NSInteger videos;   // new ones this sitting
@property (nonatomic, readonly) NSArray<SovRecallPick *> *ready;           // the three, once their pictures are there
// Replaced in tests.
@property (nonatomic, copy) NSDate *(^clock)(void);
@property (nonatomic, copy) BOOL (^mayAsk)(void);                          // For You is in front, free, and somebody is there
@property (nonatomic, copy) NSArray *(^ahead)(void);                       // what TikTok has loaded behind the video on screen
@property (nonatomic, copy) void (^load)(NSArray<NSString *> *covers, void (^done)(UIImage *));
@property (nonatomic, copy) void (^show)(SovRecallCard *card);
@end
