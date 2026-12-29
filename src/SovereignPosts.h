// Sovereign posts: the videos of one person, asked for the way TikTok does it.
//
// Four questions TikTok itself asks when you use a profile, sent through its own request
// class (AWENetworkService), which adds the address, the account and the signature:
//   GET /aweme/v1/aweme/post/                a page of a profile     -[AWEUserPostsDataManager loadMore:]
//   the same, reverse=true                   what came after a moment         -loadMorePrevious:
//   GET /aweme/v1/post/locate/               the posts around one of them     -getQuickLocatePosts:
//   GET /tiktok/v1/mix/videos/               a playlist   -[TikTokPlayListVideosDataController loadDataWithCaller:..]
// and one of AWEAwemeManager's: videos by their numbers.
//
// Only when you ask for something, one at a time with a pause between them, never more than
// a few dozen an hour, and an answer is used again for ten minutes. Main thread only.
#import <Foundation/Foundation.h>

// problem: nil, or words for the screen. next: what to pass as `before` for the page after
// this one, nil when there is none.
typedef void (^SovPostsDone)(NSArray *posts, id next, NSString *problem);

// Which of these videos you have seen, as far as the watch history knows. Main thread.
void sovSeenAmong(NSArray<NSString *> *items, void (^then)(NSSet<NSString *> *seen));

@interface SovereignPosts : NSObject
+ (instancetype)shared;
- (void)pageOf:(NSString *)uid before:(id)cursor then:(SovPostsDone)done;             // newest first; nil: from the top
- (void)of:(NSString *)uid after:(double)seconds then:(SovPostsDone)done;             // posted later than this, the closest first
- (void)around:(NSString *)item of:(NSString *)uid then:(SovPostsDone)done;
- (void)playlist:(NSString *)playlist of:(NSString *)uid from:(NSInteger)place then:(SovPostsDone)done;
- (void)videos:(NSArray<NSString *> *)items then:(SovPostsDone)done;                  // up to 20, in this order
- (void)stop;                      // forgets what still waits. Their answers never come
@property (nonatomic, readonly) BOOL busy;

// TikTok knows people by a number and by a long name; it wants both.
+ (void)knows:(NSString *)uid asLongName:(NSString *)secUid;

// Replaced in tests. path: "/aweme/v1/aweme/post/", or "ids" for videos by their numbers.
@property (nonatomic, copy) void (^send)(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *posts, id next, NSString *problem));
@property (nonatomic, copy) NSTimeInterval (^clock)(void);
@property (nonatomic) NSTimeInterval pause;
@end
