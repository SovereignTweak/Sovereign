// Sample data for Send and open, and the card after a screenshot.
//   SovShareSheet  SovShareSheetLarge  SovShareSheetNew  SovShareSheetTooBig
//   SovShotShown  SovShotLarge  SovShotWide  SovShotCopied
#import "../src/SovereignSend.h"
#import "../src/SovereignShare.h"
#import "../src/SovereignShot.h"

static NSDictionary *sovShareVideo(double bytes) {
    return @{@"itemID": @"7719000000000000014", @"descriptionString": @"the broth takes two days",
        @"author": @{@"customID": @"noodle.nook"}, @"shareURL": @"https://www.tiktok.com/@noodle.nook/video/7719000000000000014?u_code=e3",
        @"video": @{@"h264URL": @{@"originURLList": @[@"https://v.example/video_mp4/1"], @"sizeByte": @(bytes)}},
        @"poiData": @{@"poiName": @"Menya Hosaki", @"addressInfo": @{@"cityName": @"Washington", @"latitude": @"38.94", @"longitude": @"-77.02"}},
        @"music": @{@"musicName": @"original sound - noodle.nook", @"ownerHandle": @"noodle.nook",
                    @"matchedPGCSound": @{@"title": @"Midnight City", @"author": @"M83"}}};
}
static UIWindow *sovShareWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject;
    return nil;
}
static void sovShareLarge(void) {
    if (@available(iOS 17.0, *)) sovShareWindow().traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
static UIViewController *sovShareSheet(NSString *name, double bytes) {
    [SovereignShare install];
    [SovereignSend setPerson:name ? @{@"name": name, @"to": @"+1 555 0100"} : nil];
    return [SovShareController sheetForModel:sovShareVideo(bytes)];
}
SCREEN(SovShareSheet) { return sovShareSheet(@"Robin", 12300000); } @end
SCREEN(SovShareSheetLarge) { sovShareLarge(); return sovShareSheet(@"Robin", 12300000); } @end
SCREEN(SovShareSheetNew) { return sovShareSheet(nil, 12300000); } @end
SCREEN(SovShareSheetTooBig) { return sovShareSheet(@"Robin", 143000000); } @end

static SovShotCard *sovShot(CGSize size) {
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = 1;
    UIImage *frame = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIColor colorWithRed:.55 green:.33 blue:.30 alpha:1] setFill];
        [c fillRect:CGRectMake(0, 0, size.width, size.height)];
        [[UIColor colorWithRed:.95 green:.75 blue:.35 alpha:1] setFill];
        CGFloat d = MIN(size.width, size.height) * 0.6;
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake((size.width - d) / 2, (size.height - d) / 2, d, d)] fill];
    }];
    SovShotCard *card = [SovShotCard cardWith:frame link:@"https://www.tiktok.com/@noodle.nook/video/7719000000000000014"];
    card.inFront = ^{ return NO; };                 // stays for the picture
    [card showIn:sovShareWindow()];
    return card;
}
SCREEN(SovShotShown) { sovShot(CGSizeMake(1080, 1920)); return nil; } @end
SCREEN(SovShotLarge) { sovShareLarge(); sovShot(CGSizeMake(1080, 1920)); return nil; } @end
SCREEN(SovShotWide) { sovShot(CGSizeMake(1920, 1080)); return nil; } @end
SCREEN(SovShotCopied) { [sovShot(CGSizeMake(1080, 1920)).linkButton sendActionsForControlEvents:UIControlEventTouchUpInside]; return nil; } @end
