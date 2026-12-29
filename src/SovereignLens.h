// Sovereign lens: the one button on the For You feed, and "About this video".
//
//   SovereignReceipts  what TikTok's own data says about one video
//   SovereignAbout...    the half-height sheet that shows them
//   SovereignLens      the button that opens the menu of SovereignHub.actions
#import "SovereignCore.h"

#pragma mark - Receipts

@interface SovereignReceipts : NSObject
// nil for a nil model. Main thread.
+ (instancetype)receiptsForModel:(id)model now:(NSDate *)now;
@property (nonatomic, readonly) SovSignal signals;
@property (nonatomic, readonly, copy) NSString *headline;                 // the verdict's
@property (nonatomic, readonly, copy) NSString *byline;                   // "@name, posted 2 weeks ago"
@property (nonatomic, readonly, copy) NSString *link;
@property (nonatomic, readonly, copy) NSArray<NSString *> *evidence;      // paid or selling
@property (nonatomic, readonly, copy) NSArray<SovereignBoost *> *boosts;  // almost always empty
@property (nonatomic, readonly, strong) NSDate *now;
@property (nonatomic, readonly) long long views;                          // -1 if not given
@property (nonatomic, readonly, copy) NSArray<NSString *> *tiktokSays;    // its own reasons for showing it
@property (nonatomic, readonly, copy) NSArray<NSArray<NSString *> *> *facts;   // @[label, value]
@property (nonatomic, readonly, copy) NSArray<NSArray<NSString *> *> *guess;   // what TikTok expects of you, @[label, value]
@property (nonatomic, copy) NSArray<NSArray *> *copies;                    // the same video to TikTok; see SovereignCopies.h
@property (nonatomic, readonly, copy) NSArray<NSArray *> *made;           // how it was made, the same kind of rows
- (NSString *)noSign;                                                     // what a clean video was checked for
- (NSString *)text;                                                       // for the clipboard
+ (NSString *)shortGuessForModel:(id)model;                               // "31 s", or nil
+ (double)expectedStayForModel:(id)model;                                 // seconds, -1 if TikTok did not say
+ (NSArray<NSString *> *)topicsForModel:(id)model;                        // TikTok's, may be empty
@end

@interface SovereignAboutViewController : UITableViewController
+ (UIViewController *)sheetForModel:(id)model;   // ready to present
@end

// Dark and nearly solid, for a sheet that covers half of a video.
void sovHalfSheet(UIViewController *vc);

// Text that is never broken with a hyphen, for names: "@noo-dle.nook" is somebody else.
NSAttributedString *sovWhole(NSString *text);

#pragma mark - The button

// Where the 44 pt button goes. `y` is measured from the safe area top. Keeps
// clear of the top tabs, the caption (left), the button rail (right), and
// anything in `taken`.
CGRect SovLensFrame(CGSize size, UIEdgeInsets safe, BOOL right, CGFloat y, NSArray<NSValue *> *taken);

@interface SovereignLens : NSObject   // main thread only, except install
+ (instancetype)shared;
- (void)install;                                  // once, from %ctor
- (void)feedAppeared:(UIViewController *)feed;    // ignored unless it is For You
- (void)attachTo:(UIViewController *)feed;
- (void)topTabsChanged:(UIView *)tabs;
- (void)commentsShowing:(BOOL)showing;
- (void)playbackChanged;
- (void)resetPosition;
- (void)openMenu;
@end
