// Sovereign parts: "Part 2" in a caption, and which post is the next one.
// Plain logic. It knows captions and dates, not TikTok's network or the screen;
// SovereignNextPart does the asking and the button.
#import <Foundation/Foundation.h>

// What a caption says about its place in a series.
@interface SovPart : NSObject
@property (nonatomic, readonly, copy) NSString *word;       // "Part", "Episode", "Chapter", "Day": for the button
@property (nonatomic, readonly) NSInteger number;           // of this video
@property (nonatomic, readonly) NSInteger total;            // "2 of 5". 0 if it does not say
@property (nonatomic, readonly) NSInteger season;           // "S2 E3". 0 if it does not say
@property (nonatomic, readonly) BOOL teaser;                // it only names the next one: "follow for part 2"
@property (nonatomic, readonly, copy) NSOrderedSet<NSString *> *words;   // the rest of the caption, folded
@property (nonatomic, readonly, copy) NSSet<NSString *> *tags;           // hashtags, minus the ones everybody uses

+ (instancetype)in:(NSString *)caption;                     // nil: no number in a series
+ (instancetype)plain:(NSString *)caption;                  // only the words and tags; number 0
- (NSInteger)next;                                          // 0 after the last one
- (NSString *)nameOf:(NSInteger)number;                     // "Part 3"
// How much two captions are about the same thing, 0 to 1. -1: they cannot be one series.
- (double)likeness:(SovPart *)other;
@end

// A post that could be the one looked for.
@interface SovPartMatch : NSObject
@property (nonatomic, readonly, strong) id model;           // the AWEAwemeModel
@property (nonatomic, readonly) double score;               // 0 to 1
@property (nonatomic, readonly) BOOL sure;                  // good enough to open without asking
@property (nonatomic, readonly) BOOL numbered;              // it says the number itself
@end

@interface SovPartFinder : NSObject
// The posts among `posts` that could be number `wanted` of the series `model` is in,
// best first. Only posts of the same person count.
+ (NSArray<SovPartMatch *> *)find:(NSInteger)wanted of:(id)model in:(NSArray *)posts;
@end
