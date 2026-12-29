// Sovereign sent: the videos somebody sent you in a chat, one after another.
//
// In a chat with two or more videos you have not seen, a small pill plays them, oldest
// first. It uses the list TikTok makes for its own player when you tap a video in a chat,
// and takes two things from each entry: the video's number and who sent it. The messages
// themselves are not opened, copied or kept, and nothing is sent, liked or marked.
#import <UIKit/UIKit.h>

@interface SovereignSent : NSObject
+ (instancetype)shared;
+ (void)install;                                  // defaults
+ (NSDictionary *)row;                            // its settings row
- (void)chatAppeared:(id)component;               // AWEIMChatRoomFeedPlayerComponent, one per chat

// Which of them to play, oldest first. shared: @[number, sender] each, the newest first.
+ (NSArray<NSString *> *)pick:(NSArray<NSArray<NSString *> *> *)shared notFrom:(NSString *)me seen:(NSSet<NSString *> *)seen;
- (void)offer:(NSArray<NSString *> *)videos on:(UIViewController *)chat below:(CGFloat)y;    // the pill
@end
