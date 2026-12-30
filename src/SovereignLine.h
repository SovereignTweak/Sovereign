// What Sovereign says on the feed: one glass card over the caption, beside TikTok's buttons.
//
// A colored symbol says what it is about before anybody reads. One sentence, two answers. When one
// is tapped the card itself turns into the result ("No more LIVEs", with Undo) and then goes, so
// nothing else has to appear. Without buttons it is a small capsule under the tabs.
#import <UIKit/UIKit.h>

UIVisualEffect *SovCardGlass(void);                      // the material all cards on the feed are made of
@interface SovLineIcon : UIView                          // a white symbol on its color, 38 points
- (void)symbol:(NSString *)name color:(UIColor *)color;
- (void)pop;
@end

@interface SovCalmLine : UIView
- (instancetype)initWithText:(NSString *)text buttons:(NSArray<NSString *> *)titles picked:(void (^)(NSInteger index))picked;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, copy) NSString *symbol;            // set before it is shown
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, readonly) BOOL low;                // it has buttons
@property (nonatomic, readonly) BOOL became;             // it is the result by now
- (void)pick:(NSInteger)index;                           // -1: put away without an answer
- (void)lead:(UIView *)picture tap:(dispatch_block_t)tap;    // a small picture in front of the words, for a line without buttons
- (void)become:(NSString *)text good:(BOOL)good undo:(dispatch_block_t)undo;
- (void)showOn:(UIView *)page;
- (void)leave;
@end
