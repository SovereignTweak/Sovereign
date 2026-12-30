// The save button on a video, and its menu: the video, its photos, its sound, a
// link or the caption. The fetching is in SovereignFiles.
#import <UIKit/UIKit.h>

@interface SovereignSave : NSObject
// cell: one of TikTok's full-screen cells. The menu is put together as it opens,
// from the video its viewController shows then.
+ (void)addButtonTo:(UIView *)cell;
// Anywhere else: model says what is on screen, asked as the menu opens.
+ (void)addButtonTo:(UIView *)view model:(id (^)(void))model;
+ (UIButton *)buttonIn:(UIView *)view;
+ (NSArray<NSValue *> *)buttonsOn:(UIView *)page but:(UIView *)ours;    // TikTok's own, in the coordinates of the page
+ (NSArray<UIMenuElement *> *)menuFor:(id)model;    // @[Save, Copy]
+ (NSURL *)bestURL:(id)urlModel;                    // AWEURLModel: the one that is a plain file
// The same download, handed over instead of kept: a file that is gone at the next launch,
// or nil. Says itself that it did not work.
+ (void)fetch:(NSURL *)url extension:(NSString *)extension then:(void (^)(NSURL *file))done;
+ (NSString *)nameFor:(id)model;                    // "@noodle.nook 2026-12-28", for Files and the share sheet
+ (NSArray<NSURL *> *)name:(NSArray<NSURL *> *)files as:(NSString *)name;    // moved to that name; never over another file
+ (UIViewController *)top;                          // whatever is on top right now
@end
