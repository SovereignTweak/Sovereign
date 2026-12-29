// A small dark card in the middle of the screen: a few words, and a ring while something is on its way.
#import <UIKit/UIKit.h>

@interface SovHUD : UIView
+ (instancetype)in:(UIView *)view text:(NSString *)text;          // comes up at once
@property (nonatomic, copy) NSString *text, *detail;
@property (nonatomic) double part;                                // 0 to 1. Below 0, as at first: no ring
@property (nonatomic, copy) dispatch_block_t onTap;               // touched, anywhere. nil: touches go through to what is behind
- (void)goAfter:(NSTimeInterval)seconds;                          // 0: now
@end
