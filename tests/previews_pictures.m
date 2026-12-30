// The panel of a sticker with our arrow, as a comment and a chat open it.
//   SovStickerPanel   SovStickerPill (a button of TikTok's is where the arrow would be)
#import "../src/SovereignPictures.h"

@interface SovStickerSheet : UIViewController
@property BOOL pill;
@end
@implementation SovStickerSheet
static UIImage *sovDrawnSticker(CGFloat side) {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [@"\U0001F35C" drawAtPoint:CGPointMake(side * 0.06, 0) withAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:side * 0.8]}];
    }];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    CGFloat w = UIScreen.mainScreen.bounds.size.width;
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(60, 16, w - 120, 24)];
    title.text = @"Sticker"; title.font = [UIFont boldSystemFontOfSize:17]; title.textAlignment = NSTextAlignmentCenter;
    UIButton *close = [UIButton systemButtonWithImage:[UIImage systemImageNamed:@"xmark"] target:nil action:nil], *report = [UIButton systemButtonWithImage:[UIImage systemImageNamed:@"flag"] target:nil action:nil];
    close.frame = CGRectMake(8, 8, 40, 40); report.frame = CGRectMake(w - 48, 8, 40, 40);
    close.tintColor = report.tintColor = UIColor.labelColor;
    UIScrollView *all = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 52, w, 500)];
    UIImageView *sticker = [[UIImageView alloc] initWithImage:sovDrawnSticker(160)];
    sticker.frame = CGRectMake((w - 160) / 2, 20, 160, 160);
    UILabel *by = [[UILabel alloc] initWithFrame:CGRectMake(0, 188, w, 20)];
    by.text = @"by noodle.nook"; by.font = [UIFont systemFontOfSize:14]; by.textColor = UIColor.secondaryLabelColor; by.textAlignment = NSTextAlignmentCenter;
    [all addSubview:sticker]; [all addSubview:by];
    NSArray *words = @[@"Save sticker", @"Send to friends"];
    for (int i = 0; i < 2; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(16 + i * (w - 24) / 2, 228, (w - 40) / 2, 48); b.layer.cornerRadius = 10;
        [b setTitle:words[i] forState:UIControlStateNormal]; b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        b.backgroundColor = i ? [UIColor colorWithRed:.996 green:.173 blue:.333 alpha:1] : UIColor.secondarySystemFillColor;
        [b setTitleColor:i ? UIColor.whiteColor : UIColor.labelColor forState:UIControlStateNormal];
        [all addSubview:b];
    }
    if (self.pill) {
        UIButton *remix = [UIButton buttonWithType:UIButtonTypeSystem];
        remix.frame = CGRectMake(w - 92, 146, 80, 32); remix.layer.cornerRadius = 16; remix.backgroundColor = UIColor.secondarySystemFillColor;
        [remix setTitle:@"Remix" forState:UIControlStateNormal]; [remix setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        [all addSubview:remix];
    }
    for (UIView *v in @[title, close, report, all]) [self.view addSubview:v];
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [SovereignPictures stickerPanel:self]; }
@end

static UIViewController *sovShow(BOOL pill) {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_saveButton"];
    SovStickerSheet *p = SovStickerSheet.new;
    p.pill = pill;
    p.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent];
    UIViewController *root = nil;
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) root = s.windows.firstObject.rootViewController;
    [root presentViewController:p animated:NO completion:nil];
    return nil;
}
@interface SovStickerPanel : NSObject @end
@implementation SovStickerPanel
+ (UIViewController *)sovPreview { return sovShow(NO); }
+ (NSNumber *)sovTakes { return @1; }
@end
@interface SovStickerPill : NSObject @end
@implementation SovStickerPill
+ (UIViewController *)sovPreview { return sovShow(YES); }
+ (NSNumber *)sovTakes { return @1; }
@end
