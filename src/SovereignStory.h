// Stories: watching one without its owner knowing, the same for a visit to a profile, and a
// place for the save button in the story viewer.
#import <UIKit/UIKit.h>

extern NSString *const SovQuietStories;         // "Being seen" in Privacy
extern NSString *const SovQuietProfiles;

@interface SovereignStory : NSObject
// Is this a play that must not be reported? Only of a story, never of a video.
+ (BOOL)keepsPlay:(id)aweme;
// The one story report that Swift sends by itself, known by its address.
+ (BOOL)keepsPost:(NSString *)url;
// TikTok waits for an answer before it calls a story seen: it gets a good one.
+ (void)answer:(id)completion;
// The server never heard of it, so it would light the ring again at the next start.
+ (void)sawQuietly:(NSString *)story;
+ (BOOL)didSeeQuietly:(NSString *)story;
// A person's stories come as one video that holds them all. The one on screen, or the video itself.
+ (id)storyIn:(id)model;
// raise: as the viewer comes up. Later on a panel of TikTok's may lie over it, and should.
+ (void)placeButtonIn:(UIViewController *)viewer raise:(BOOL)raise;
+ (void)storyChanged;                           // other stories have other buttons up there
@end
