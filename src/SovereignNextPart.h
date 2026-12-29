// Sovereign next part: "Part 1" on screen, and one tap to part 2.
//
// When a caption says which part of a series it is, a small pill sits at the top of the
// video. It looks in the playlist the video is in, then in the posts around it, then in
// what came after. SovereignParts decides what fits, SovereignPosts does the asking.
#import <UIKit/UIKit.h>
#import "SovereignParts.h"

@interface SovPartSearch : NSObject
// found: the one that fits. maybe: some that could, best first, when none is certain.
// looked: how many posts were compared. problem: words for the screen if TikTok did not answer.
// Main thread. first: look backwards, for the beginning of the series.
+ (void)find:(NSInteger)wanted of:(id)model
       while:(BOOL (^)(void))still                      // NO: stop asking, and never answer
        then:(void (^)(id found, NSArray<SovPartMatch *> *maybe, NSInteger looked, NSString *problem))done;
+ (void)find:(NSInteger)wanted of:(id)model
        then:(void (^)(id found, NSArray<SovPartMatch *> *maybe, NSInteger looked, NSString *problem))done;
@end

@interface SovereignNextPart : NSObject
+ (instancetype)shared;
+ (void)install;                                        // defaults and the menu action
+ (NSDictionary *)row;                                  // its settings row
- (void)shown:(UIViewController *)page;                 // a video fills the screen; page: an AWEAwemeBaseViewController
- (void)gone:(UIViewController *)page;
- (void)show:(id)model part:(SovPart *)part on:(UIViewController *)page;      // the pill
- (void)look:(NSInteger)wanted from:(UIViewController *)from;
@end

@interface SovPartPill : UIButton
- (void)showText:(NSString *)text spoken:(NSString *)spoken busy:(BOOL)busy;
@end

// "Which one is part 2?"
@interface SovPartChoices : UITableViewController
+ (UIViewController *)sheetFor:(NSString *)name of:(id)model among:(NSArray<SovPartMatch *> *)maybe picked:(void (^)(id model))picked;
@end
