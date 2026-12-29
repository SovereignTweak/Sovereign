// Pictures: a long video laid out as small pictures, to find a moment and go there.
//
// TikTok sends long videos with sheets of small pictures, for the preview over its
// own progress bar. This reads the same sheets, through TikTok's own image library
// and its cache, and only while the screen is open.
#import <UIKit/UIKit.h>

// How the pictures of one video are laid out. Read once, so it keeps nothing of TikTok's.
@interface SovSheet : NSObject
// nil unless the video comes with sheets that make sense.
+ (instancetype)sheetForModel:(id)aweme;
@property (nonatomic, readonly) NSInteger count;             // pictures in the whole video
@property (nonatomic, readonly) double interval;             // seconds from one to the next
@property (nonatomic, readonly) CGSize pictureSize;          // pixels
@property (nonatomic, readonly) CGSize sheetSize;            // a full sheet, pixels
@property (nonatomic, readonly) NSInteger perSheet;
@property (nonatomic, readonly, copy) NSArray<NSString *> *addresses;   // one per sheet, in order
- (double)timeOf:(NSInteger)picture;
- (NSInteger)pictureAt:(double)time;                         // the last one at or before it
// Where a picture is on its sheet, in pixels of an image that came out this size.
// CGRectNull when the size does not fit the layout: better none than the wrong one.
- (CGRect)cropOf:(NSInteger)picture inImageOfSize:(CGSize)size;
// Ways to show it, from every picture to only a few: 1 is all of them, 5 is every fifth.
@property (nonatomic, readonly, copy) NSArray<NSNumber *> *steps;
@property (nonatomic, readonly) NSInteger firstStep;         // index in steps: the whole video on about one screen
@end

// Gets the sheets and cuts pictures out of them. Main thread; the cutting is not.
// It holds at most two whole sheets. A picture lives as long as whoever shows it.
// One picture from TikTok's own image library, which looks in its cache first. nil: none of the
// addresses gave one. Main thread.
void SovLoadPicture(NSArray<NSString *> *addresses, void (^done)(UIImage *picture));

@interface SovSheetLoader : NSObject
- (instancetype)initWithSheet:(SovSheet *)sheet;
- (void)picture:(NSInteger)n for:(id)who then:(void (^)(UIImage *picture))done;   // one asker per picture; the last one counts
- (void)forget:(NSInteger)n for:(id)who;                     // scrolled away before it came
- (void)retry;                                               // ask again for the sheets that did not come
- (void)close;                                               // stops everything and lets go of it
@property (nonatomic, readonly) BOOL failed;                 // a sheet did not come, or could not be read
@property (nonatomic, copy) void (^onChange)(void);          // failed changed
+ (BOOL)available;                                           // TikTok's image library is where it was
@end

NSString *SovMomentText(double seconds, double step);        // "3:05", or "0:02.5" when they are that close

@interface SovSheetController : UIViewController
+ (void)install;                                             // the switch's default
+ (BOOL)canShow:(id)aweme;                                   // whether to offer it at all
+ (void)presentFrom:(UIViewController *)from;                // for the video in SovereignPlayer
@end
