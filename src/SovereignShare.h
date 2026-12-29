// Send and open: one entry in the Sovereign menu for getting a video, or something in
// it, out of TikTok.
//
//   SovereignSend       the video itself, in a Messages draft (a file of its own)
//   SovFind             the place or the song a video carries, and where to look it up
//   SovShareController  the sheet: only what this video has
//
// SovFind asks the internet nothing. It writes a search address from what TikTok already
// sent with the video, and iOS opens it.
#import <UIKit/UIKit.h>

@interface SovFind : NSObject
+ (instancetype)placeIn:(id)aweme;                    // nil when the video says no place
+ (instancetype)songIn:(id)aweme;                     // nil for an original sound, unless TikTok knows the song in it
@property (nonatomic, readonly, copy) NSString *name, *detail;    // "Irreversible Cashectomy", "BOLTCUTTER". detail may be nil
@property (nonatomic, readonly, copy) NSURL *app, *web;           // web: for a phone without the app
- (NSString *)text;                                   // both, in one line
- (void)open;
@end

@interface SovereignShare : NSObject
+ (void)install;                                      // switches, settings rows, the menu entry; from %ctor
// What the sheet has for this video: @{@"title", @"detail", @"symbol", @"act": ^(UIViewController *from)}
+ (NSArray<NSDictionary *> *)rowsFor:(id)aweme;
@end

@interface SovShareController : UITableViewController
+ (UIViewController *)sheetForModel:(id)aweme;        // ready to present
@end
