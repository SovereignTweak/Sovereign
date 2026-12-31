// A small phone that shows what an answer in the settings means. It stands still, and moves while it is the
// one that was picked: one moving picture at a time is enough. Everything is drawn, no files.
#import <UIKit/UIKit.h>

@interface SovHomePhone : UIView
- (instancetype)initWithArt:(NSString *)art;
@property (nonatomic, copy) NSString *art;
@property (nonatomic) BOOL moving;                   // does nothing with Reduce Motion on
+ (NSArray<NSString *> *)arts;
@end
