// Sovereign portrait: "What TikTok thinks of you".
//
//   SovereignPortrait   what is remembered for it, its switch and its rows
//   SovPortrait         the answer: topics, reasons, expectations, and where they fail
//   SovPortraitScreen   the screen, opened from Stats
//   SovPortraitPoster   the picture that Share makes. Never a creator or a friend in it
//
// Every number is either TikTok's own (it sends its topics, reasons and guesses along
// with each video) or counted on this phone. Pink is TikTok's, blue is counted.
#import <UIKit/UIKit.h>

@class SovereignJournal;

@interface SovereignPortrait : NSObject
+ (void)install;          // from %ctor, before the journal opens
+ (BOOL)isOn;             // its own switch, and "Remember videos"
@end

@interface SovPortraitTopic : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<NSString *> *with;   // topics that nearly always come with it, counted as one
@property (nonatomic, assign) NSInteger count;           // videos that carry it
@property (nonatomic, assign) double share;              // of the feed, 0 to 1. A video with two topics counts half for each
@property (nonatomic, assign) double was, now;           // share before movedSince and from then on. -1: not enough to say
@property (nonatomic, assign) BOOL moved;                // the difference is more than chance
@end

@interface SovPortraitReason : NSObject
@property (nonatomic, assign) NSInteger type;            // TikTok's number for the kind of reason
@property (nonatomic, copy) NSString *text;              // its words, a creator's name replaced by "…"
@property (nonatomic, assign) NSInteger count;
@property (nonatomic, assign) BOOL nameless;             // known not to hold anyone's name: may go in a picture
@end

@interface SovPortraitDay : NSObject
@property (nonatomic, assign) NSInteger day, count;      // 20261227, videos with a topic
@property (nonatomic, copy) NSArray<NSNumber *> *shares; // in the order of topics; nil when there were too few
@end

// Where TikTok expects most of you.
@interface SovPortraitHope : NSObject
@property (nonatomic, copy) NSString *what, *topic, *value;   // "You watch to the end", "Comedy", "31%"
@property (nonatomic, assign) NSInteger count;                // over so many videos
@end

// The guess that is furthest off.
@interface SovPortraitMiss : NSObject
@property (nonatomic, copy) NSString *text;              // a topic, or a reason in TikTok's words
@property (nonatomic, assign) BOOL reason, nameless;
@property (nonatomic, assign) NSInteger count;
@property (nonatomic, assign) double expected, stayed;   // seconds on each video
@end

@interface SovPortraitCreator : NSObject
@property (nonatomic, copy) NSString *handle, *uid;
@property (nonatomic, assign) NSInteger count;
@property (nonatomic, assign) double seconds;            // on each
@end

@interface SovPortrait : NSObject
@property (nonatomic, assign) NSInteger videos, first, last;             // in For You, and the days they are from
// Topics. Empty until there are enough.
@property (nonatomic, copy) NSArray<SovPortraitTopic *> *topics;         // largest first
@property (nonatomic, assign) NSInteger tagged, untagged;                // videos with a topic, and without
@property (nonatomic, assign) NSInteger large;                           // how many of them get a tile of their own
@property (nonatomic, copy) NSArray<SovPortraitDay *> *days;             // empty with fewer than two days to compare
@property (nonatomic, assign) NSInteger movedSince, before, after;       // the day (0: too early to say), and the videos on each side
// Reasons.
@property (nonatomic, copy) NSArray<SovPortraitReason *> *reasons;       // most common first
@property (nonatomic, assign) NSInteger explained;                       // videos that came with one
// What it expects. -1: not known.
@property (nonatomic, assign) NSInteger guessed;                         // videos with a guess of how long
@property (nonatomic, assign) double expected, stayed;                   // seconds on each
@property (nonatomic, assign) NSInteger chances, timed;                  // videos with a chance of comments and likes; not photos, with one to finish
@property (nonatomic, assign) double finish, finished, comments, like;   // 0 to 1. finished: counted here
@property (nonatomic, copy) NSArray<SovPortraitHope *> *hopes;
// Where it fails.
@property (nonatomic, strong) SovPortraitMiss *miss;                     // nil: nothing stands out, or too early
@property (nonatomic, assign) BOOL comparable;                           // some topic or reason has enough videos
@property (nonatomic, copy) NSArray<SovPortraitCreator *> *pushed;       // sent again and again, left every time
@property (nonatomic, assign) BOOL nobody;                                // and enough videos to say that nobody is
@property (nonatomic, copy) NSArray<NSArray *> *waiting;                 // @[what, videos so far, videos needed], or @[what, the day it can be said]

@property (nonatomic, readonly) BOOL ready;              // there is something to show
@property (nonatomic, readonly) NSString *headline;      // "Mostly Comedy", or nil
@property (nonatomic, readonly) double rest;             // the share without a tile of its own

// rows: one per video and day, as -p_rows asks for them. today: 20261227.
+ (instancetype)portraitOf:(NSArray<NSArray *> *)rows today:(NSInteger)today;
+ (void)readFrom:(SovereignJournal *)journal then:(void (^)(SovPortrait *))done;   // main thread
@end

@interface SovPortraitScreen : UIViewController
+ (void)presentFrom:(UIViewController *)from;
@end

@interface SovPortraitPoster : UIView
+ (UIImage *)pictureOf:(SovPortrait *)portrait;          // 1080 x 1920
@end
