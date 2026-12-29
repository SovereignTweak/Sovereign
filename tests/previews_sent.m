// The button in a chat.
//   SovSentOffer
#import "../src/SovereignSent.h"

// A chat, so that the button can be seen where it goes.
@interface SovFakeChat : UIViewController @end
@implementation SovFakeChat
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    CGFloat w = UIScreen.mainScreen.bounds.size.width;
    UILabel *bar = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, w, 56)];
    bar.text = @"Aunt Vera"; bar.textAlignment = NSTextAlignmentCenter; bar.font = [UIFont boldSystemFontOfSize:17];
    [self.view addSubview:bar];
    for (int i = 0; i < 3; i++) {
        UIView *b = [[UIView alloc] initWithFrame:CGRectMake(i == 1 ? w - 176 : 16, 80 + i * 210, 160, 190)];
        b.backgroundColor = UIColor.secondarySystemBackgroundColor;
        b.layer.cornerRadius = 18;
        [self.view addSubview:b];
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [SovereignSent.shared offer:@[@"1", @"2", @"3", @"4", @"5"] on:self below:56];
}
@end
@interface SovSentOffer : NSObject @end
@implementation SovSentOffer
+ (UIViewController *)sovPreview { return [SovFakeChat new]; }
@end
