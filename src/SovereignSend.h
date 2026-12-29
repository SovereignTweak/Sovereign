// Send the real video: a draft in Messages with the file in it, to one person you chose.
// You press send. Nothing here can, and Apple's screen lets no app do it for you.
#import <UIKit/UIKit.h>

// Which of TikTok's copies of a video to send.
@interface SovSendFile : NSObject
+ (instancetype)fileFor:(id)aweme;                    // nil for a photo post, a LIVE, or without an address
@property (nonatomic, readonly, strong) NSURL *url;   // nil: every copy is too big
@property (nonatomic, readonly) double bytes;         // of the copy above, or the smallest. 0 if TikTok did not say
@end

@interface SovereignSend : NSObject
+ (NSArray<NSDictionary *> *)settingsRows;            // for the Send and open section; also sets the default
+ (NSDictionary *)rowFor:(id)aweme;                   // for the sheet, or nil

// @{@"name", @"to"}. Not in the settings: those are TikTok's to read and end up in reports.
// A file of Sovereign's own, left out of backups.
+ (NSDictionary<NSString *, NSString *> *)person;
+ (void)setPerson:(NSDictionary<NSString *, NSString *> *)person;   // nil forgets them

+ (void)send:(id)aweme from:(UIViewController *)from;                // asks who first, if nobody is chosen
+ (BOOL)isMovie:(NSURL *)file;                        // and not an error page saved under that name
@end
