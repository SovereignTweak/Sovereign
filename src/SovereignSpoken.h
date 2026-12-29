// Sovereign spoken: what is said in a video, as text.
//
//   sovReadCaptions   a caption file as lines with times
//   SovereignSpoken   gets the captions of the video on screen, keeps the text with
//                     the journal, and lets a muted word count when it is said
//   SovSaidScreen     "What was said"
//
// TikTok sends an address for the captions with almost every video, and loads some of
// the files itself. If there is no whole copy on the phone, the file is asked for once,
// from that address and no other: no cookies, no headers of ours, no redirects, at most
// 256 KB and a few seconds. Only for the video on screen, and with muted words also for
// the next one.
#import <UIKit/UIKit.h>
#import "SovereignCore.h"
@class SovereignJournal;

@interface SovSaidLine : NSObject
@property (nonatomic, readonly) double start;            // seconds
@property (nonatomic, readonly) double end;              // when the last word is over, by the file; 0 if not known
@property (nonatomic, readonly, copy) NSString *text;
+ (instancetype)at:(double)start text:(NSString *)text;
@end

// WebVTT or SubRip. Short pieces that belong together become one line. Empty if there
// is nothing to read in it. Any thread.
NSArray<SovSaidLine *> *sovReadCaptions(NSData *file);
// The best of TikTok's list (TTKCaptionModel): in the video's own language, not a translation.
id sovPickCaptions(id cla);
NSString *sovClock(double seconds);                      // "0:07", "1:02:03"

typedef NS_ENUM(NSInteger, SovSaid) {
    SovSaidWaiting,       // on its way
    SovSaidReady,
    SovSaidNothing,       // no captions, or no words in them
    SovSaidRunOut,        // the address no longer works, by its own date
    SovSaidFailed,        // no answer, or not what it should be
};

@interface SovSaidVideo : NSObject
@property (nonatomic, copy) NSString *item;
@property (nonatomic) SovSaid state;
@property (atomic, copy) NSArray<SovSaidLine *> *lines;   // rules read it on other threads
@property (nonatomic) BOOL byMachine;                    // TikTok's speech recognition wrote it
@end

extern NSTimeInterval SovSpokenLook;                     // on screen this long before anything is read; shorter in tests
@interface SovereignSpoken : NSObject
+ (instancetype)shared;
+ (void)install;                                         // from %ctor, before the journal opens
+ (BOOL)isOn;
- (NSString *)takeAlong:(id)model;                       // its captions, for when there is no network. Their number, or nil
+ (void)leaveBehind:(NSArray<NSString *> *)numbers;      // not needed any more

// Main thread.
- (void)shown:(id)model on:(UIViewController *)page;     // a video is full screen
- (void)read:(id)model again:(BOOL)again then:(void (^)(SovSaidVideo *video))done;   // again: also if it failed before
- (void)remembered:(NSString *)item then:(void (^)(NSArray<SovSaidLine *> *lines))done;   // from the journal, or nil

// Any thread. Why a video goes, if a muted word is known to be said in it.
- (SovereignReason *)hitForModel:(id)model;

// For "Find a video": the line a search is about, as "Said at 0:12: ...". nil when
// everything in `words` is already in `shown`.
+ (NSString *)quote:(NSString *)said at:(NSString *)times words:(NSArray<NSString *> *)words shown:(NSString *)shown;

// Replaced in tests.
@property (nonatomic, strong) SovereignJournal *journal;
@property (nonatomic, copy) NSTimeInterval (^clock)(void);
@property (nonatomic, copy) NSData *(^cached)(NSString *key);                     // a file TikTok already has
@property (nonatomic, copy) void (^load)(NSURL *url, void (^done)(NSData *file)); // nil: no file
@end

@interface SovSaidScreen : UITableViewController
+ (void)presentFrom:(UIViewController *)from model:(id)model;       // the video on screen
+ (void)presentFrom:(UIViewController *)from item:(NSString *)item; // one from History
@end
