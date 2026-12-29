// One question before a like, a follow, or a like or dislike on a comment. Never before
// taking one back. The hooks, and what was read in TikTok for each, are in SovereignAsk.x.
#import <Foundation/Foundation.h>

@interface SovereignAsk : NSObject
// go: what TikTok would have done. At once if key is off or it only takes something back,
// otherwise after a yes. A no does nothing at all.
+ (void)key:(NSString *)key back:(BOOL)back ask:(NSString *)question yes:(NSString *)yes go:(dispatch_block_t)go;

+ (void)like:(id)video go:(dispatch_block_t)go;                        // AWEAwemeModel
+ (void)follow:(id)person go:(dispatch_block_t)go;                     // AWEUserModel
+ (void)comment:(id)comment dislike:(BOOL)dislike go:(dispatch_block_t)go;   // AWECommentModel
@end
