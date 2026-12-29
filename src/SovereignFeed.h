// The feed filters with a switch of their own: length, photo posts, videos you have
// seen, and the word, creator and hashtag lists from before there were rules.
#import "SovereignCore.h"

@interface SovereignFeed : NSObject
// Why this video is dropped, or nil. Sources: feed.photo, feed.short, feed.long,
// feed.word, feed.creator, feed.hashtag. Any thread.
+ (SovereignReason *)reasonToDrop:(id)model;
+ (NSString *)whyAI:(id)model;                       // "Labeled as AI", or nil
// feed.seen, or feed.copy (SovereignCopies). Only for pages that are being loaded: once a video is on screen it
// has been seen, so asking then would skip every one of them.
+ (SovereignReason *)reasonAlreadySeen:(id)model;
@end
