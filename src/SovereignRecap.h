// What stayed with you: the videos of this sitting that you really watched, on the card that
// comes when the feed rests. A long evening of scrolling leaves something behind.
//
// Kept in memory only, until you have been away for half an hour.
#import <UIKit/UIKit.h>

@interface SovStay : NSObject
@property (nonatomic, copy) NSString *item, *handle, *caption;
@property (nonatomic, copy) NSArray<NSString *> *covers;     // addresses of its picture
@property (nonatomic, copy) NSDictionary *facts;             // +[SovereignJournal factsAbout:]
@property (nonatomic) double stay, length;                   // seconds
@property (nonatomic) BOOL liked;                            // or saved, while you watched it
@property (nonatomic, readonly) double worth;                // 0: it only went by
@end

@interface SovRecapStrip : UIStackView
@property (nonatomic) BOOL small;                            // for a card that is short of room
@end

@interface SovereignRecap : NSObject
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
- (NSArray<SovStay *> *)best:(NSUInteger)most;               // the best first; also the one on screen
- (SovRecapStrip *)strip;                                    // nil when fewer than two stayed
@property (nonatomic, copy) NSDate *(^clock)(void);          // replaced in tests
@end
