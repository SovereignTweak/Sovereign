// Pictures from comments and messages. TikTok can save most of them itself, but its server
// decides who gets the button:
//
//   Comments   "Save photo", under the three dots of a photo and when you hold it or its comment
//   Messages   the download button on a photo or video
//   Stickers   TikTok only keeps those in its own list, so the panel of one gets an arrow
//
// What is meant to vanish from a chat stays TikTok's: no button, nothing.
#import <UIKit/UIKit.h>

@interface SovereignPictures : NSObject                       // main thread, except asking and the files
// A comment's menu asks. context: a TTKCommentListRowActionContext
+ (BOOL)savesPhotoOf:(id)context;

// A message, with TikTok's own rules for one that may leave the chat. No answer is a no.
+ (BOOL)maySave:(id)message;
+ (BOOL)asking;                                               // right now, on this thread: TikTok answers as if its server had said yes
+ (void)controls:(id)component model:(id)aweme;               // a TTKFeedDetailDMMediaTopRightControlsViewComponent

// The panel that opens when you tap a sticker, in a comment or a chat.
+ (void)stickerPanel:(UIViewController *)panel;
+ (void)saveStickerIn:(UIViewController *)panel;

// GIF: Photos plays no other moving picture. nil if it does not move, or cannot be read.
+ (NSData *)gifFrom:(NSData *)data;
+ (NSURL *)fileFrom:(NSData *)data or:(UIImage *)shown;       // a GIF, or the picture as it is, or as PNG
@end
