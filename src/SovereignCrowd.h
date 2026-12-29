// What people say: the comments, without opening them.
//
// TikTok loads the first twenty comments of many videos by itself, long before anybody
// opens them. Read on their way in, they often settle it: made by AI, staged, stolen,
// simply wrong. When enough of them agree, one small line on the video says so.
//
//   SovCrowd         what a list of comments agrees on
//   SovereignCrowd   listens for them, shows the line, and has the iPhone's own language
//                    model put the comments into a sentence when somebody asks
//
// The line costs TikTok nothing: it only uses what came anyway. "What people say" in the
// menu asks for the comments, the way opening them would.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SovCrowdKind) {
    SovCrowdNothing,
    SovCrowdAI,            // "this is AI"
    SovCrowdStaged,        // "so scripted"
    SovCrowdBait,          // "rage bait"
    SovCrowdSells,         // "this is an ad"
    SovCrowdWrong,         // "this is false"
    SovCrowdStolen,        // "give credit", "stolen"
    SovCrowdWarns,         // "do not try this"
    SovCrowdKinds,
};

@interface SovSaying : NSObject                     // one comment
@property (nonatomic, copy) NSString *text, *who;
@property (nonatomic) NSInteger likes;
@property (nonatomic) SovCrowdKind kind;
@end

@interface SovCrowd : NSObject
// comments: AWECommentModel, in TikTok's order. caption: what the maker wrote.
+ (instancetype)from:(NSArray *)comments caption:(NSString *)caption;
// What a comment says about the video itself; -1 times the kind when it says it is not so.
+ (NSInteger)kindOf:(NSString *)text;
@property (nonatomic, readonly, copy) NSArray<SovSaying *> *all;      // with words, the most liked first
@property (nonatomic, readonly) SovCrowdKind kind;                    // what enough of them agree on
@property (nonatomic, readonly) NSInteger agree;                      // so many of them
@property (nonatomic, readonly, copy) NSString *line;                 // "People say it's AI", or nil
- (NSArray<SovSaying *> *)best:(NSUInteger)most;                      // worth quoting; who agrees with the line first
- (NSString *)question;                                               // for the model
+ (NSString *)sayFrom:(NSString *)answer useful:(NSInteger *)number;   // its sentence, and which comment helps most, from 1. 0: none
@end

@interface SovereignCrowd : NSObject
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
// From the hook, on any thread.
+ (void)loaded:(id)response for:(id)request;
- (void)feedAppeared:(UIViewController *)feed;                        // main thread, these too
- (void)shown:(id)model;
- (SovCrowd *)known:(NSString *)item;
- (void)ask:(id)model then:(void (^)(SovCrowd *crowd, NSString *problem))done;    // main thread
// Asks TikTok. Replaced in tests. offset 0, 20, ...
@property (nonatomic, copy) void (^fetch)(id model, NSUInteger offset, void (^done)(NSArray *comments));
@end

@interface SovCrowdScreen : UIViewController
+ (void)presentFrom:(UIViewController *)from model:(id)model;
@end
