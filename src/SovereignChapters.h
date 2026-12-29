// Chapters: places to stop in a feed that has none.
//
// Each page of For You that TikTok loads is put in small groups by what TikTok says the
// videos are about, before it goes into the feed. Between two groups there is a title page:
// what that was, what comes next, how many videos and about how long. One ordinary swipe
// goes on. People called lists and "you are all caught up" the ends they liked (Chirp, CHI 2022).
//
//   SovChapter         four to eight videos about the same, or about two things
//   SovereignChapters  makes them, and knows when one begins
//   SovChapterCard     the title page
//
// Only videos that are not in the feed yet change places, and none is ever left out. A LIVE,
// a card and anything that sells keep the place TikTok gave them.
#import "SovereignSession.h"
@protocol SovFeedPlayer;

// What a video is about, as one of a few plain subjects: "comedy", "news". nil: TikTok did not
// say, or not in a word that reads well.
NSString *SovChapterSubject(NSArray<NSString *> *topics);
NSString *SovChapterName(NSArray<NSString *> *subjects);         // "the news", "comedy and food"
NSString *SovChapterSymbol(NSArray<NSString *> *subjects);
NSString *SovChapterLength(NSInteger videos, double seconds);    // "6 videos, about 3 min". 0 s: only the first half

@interface SovChapter : NSObject
@property (nonatomic, copy) NSArray<NSString *> *subjects;       // one or two
@property (nonatomic, readonly) NSMutableArray<NSString *> *items;
@property (nonatomic) BOOL begun;                                // on screen already: it does not grow, and has no page any more
@end

@interface SovereignChapters : NSObject
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
// The same videos, in groups. fresh: they go in front of or replace what is there. Any thread.
- (NSArray *)arrange:(NSArray *)page fresh:(BOOL)fresh;
- (SovChapter *)chapterOf:(NSString *)item;
// From the hooks. Main thread.
- (void)willShow:(id<SovFeedPlayer>)player;                      // a video is about to scroll in
- (void)gone:(id<SovFeedPlayer>)player;
@property (nonatomic, copy) BOOL (^mayShow)(void);               // replaced in tests
@end

@interface SovChapterCard : SovSessionCover
- (instancetype)initWithSubjects:(NSArray<NSString *> *)subjects after:(NSArray<NSString *> *)before videos:(NSInteger)videos seconds:(double)seconds;
@property (nonatomic, readonly, copy) NSString *before, *title, *text;
@property (nonatomic, copy) dispatch_block_t onTouch, onGo, onBack, onStop;   // touch: about to move
- (void)go;                                                      // away upwards, as a swipe does
- (void)moved:(CGFloat)by speed:(CGFloat)speed ended:(BOOL)ended;
@end
