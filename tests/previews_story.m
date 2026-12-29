// The save button in a story, with its menu open.   SovStorySave  SovStoryPhoto
#import "../src/SovereignStory.h"
#import "../src/SovereignSave.h"
#import "../src/SovereignCore.h"

@interface SovStoryModel : NSObject
@property NSString *itemID, *descriptionString;
@property BOOL isStory;
@property id video, photoAlbum, music, currentPlayingStory;
@end
@implementation SovStoryModel @end

@interface SovStoryPage : UIViewController
@property id currentAwemeContext;
@end
@implementation SovStoryPage
- (void)viewDidLoad {
    [super viewDidLoad];
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = UIScreen.mainScreen.bounds;
    g.colors = @[(id)[UIColor colorWithRed:.12 green:.30 blue:.33 alpha:1].CGColor, (id)[UIColor colorWithRed:.72 green:.46 blue:.28 alpha:1].CGColor];
    [self.view.layer addSublayer:g];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, top = self.view.safeAreaInsets.top;
    if (self.view.subviews.count || !top) return;
    for (int i = 0; i < 3; i++) {
        UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(12 + i * (w - 24) / 3, top + 8, (w - 24) / 3 - 4, 2)];
        bar.backgroundColor = [UIColor colorWithWhite:1 alpha:i ? .4 : 1];
        [self.view addSubview:bar];
    }
    UIImageView *face = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];
    face.tintColor = UIColor.whiteColor; face.frame = CGRectMake(12, top + 20, 38, 38);
    [self.view addSubview:face];
    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(60, top + 28, 200, 22)];
    name.text = @"noodle.nook  2h"; name.textColor = UIColor.whiteColor; name.font = [UIFont boldSystemFontOfSize:15];
    [self.view addSubview:name];
    for (NSArray *a in @[@[@"xmark", @(w - 48)], @[@"ellipsis", @(w - 92)]]) {
        UIButton *b = [UIButton systemButtonWithImage:[UIImage systemImageNamed:a[0]] target:nil action:nil];
        b.tintColor = UIColor.whiteColor; b.frame = CGRectMake([a[1] doubleValue], top + 18, 40, 40);
        [self.view addSubview:b];
    }
    [SovereignStory placeButtonIn:self raise:YES];
}
@end

static UIViewController *sovShow(BOOL photo) {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_saveButton"];
    NSDictionary *url = @{@"originURLList": @[@"https://example.com/video_mp4/1"]}, *jpeg = @{@"originURLList": @[@"https://example.com/1.jpeg"]};
    SovStoryModel *all = SovStoryModel.new, *one = SovStoryModel.new;
    one.itemID = @"7001"; one.isStory = YES; one.descriptionString = @"hello"; one.video = @{@"playURL": url}; one.music = @{@"playURL": url};
    if (photo) one.photoAlbum = @{@"photos": @[@{@"originPhotoURL": jpeg}]};
    all.isStory = YES; all.currentPlayingStory = one;
    SovStoryPage *p = SovStoryPage.new;
    p.currentAwemeContext = all; p.modalPresentationStyle = UIModalPresentationFullScreen;
    UIViewController *root = nil;
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) root = s.windows.firstObject.rootViewController;
    [root presentViewController:p animated:NO completion:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [[SovereignSave buttonIn:p.view] performSelector:@selector(performPrimaryAction)]; });
    }];
    return nil;
}
@interface SovStorySave : NSObject @end
@implementation SovStorySave
+ (UIViewController *)sovPreview { return sovShow(NO); }
+ (NSNumber *)sovTakes { return @2; }
@end
@interface SovStoryPhoto : NSObject @end
@implementation SovStoryPhoto
+ (UIViewController *)sovPreview { return sovShow(YES); }
+ (NSNumber *)sovTakes { return @2; }
@end
