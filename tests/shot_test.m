// Clean screenshots: when the card is offered, what it holds, and how long it stays.
//   tests/run.sh shot            SOV_OUT=/some/folder also draws the card there
#import "../src/SovereignShot.h"
#import "../src/SovereignShare.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *shareURL; @property id photoAlbum, video, music, poiData, poiAnchorModel, cellRoom; @property NSInteger awemeType; @property AWEUserModel *author;)

// A view that says it is in a window, or not. There is no app here to have one.
@interface ShownView : UIView @property (nonatomic, strong) id somewhere; @end
@implementation ShownView - (UIWindow *)window { return self.somewhere; } @end

@interface FakePlayer : NSObject <SovFeedPlayer>
@property (strong) AWEAwemeModel *model;
@property (strong) UIImage *frame;
@property (strong) UIViewController *container;
@property int asked;
@end
@implementation FakePlayer
- (BOOL)play { return YES; } - (BOOL)pause { return YES; } - (BOOL)isPlaying { return YES; }
- (double)duration { return 10; } - (double)currentPlaybackTime { return 1; } - (double)playbackRate { return 1; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done {} - (void)setVolumn:(double)v {}
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (id)bsModel { return nil; } - (id)speedControlService { return nil; }
- (UIImage *)currentFrameAsImage { self.asked++; return self.frame; }
@end

static int failed, saves;
static BOOL works = YES;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static UIImage *picture(CGFloat w, CGFloat h) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), YES, 1);
    [[UIColor colorWithRed:.55 green:.33 blue:.30 alpha:1] setFill];
    UIRectFill(CGRectMake(0, 0, w, h));
    [[UIColor colorWithRed:.95 green:.75 blue:.35 alpha:1] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(w * .2, h * .35, w * .6, w * .6)] fill];
    UIImage *i = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return i;
}
static NSMutableArray<UILabel *> *labels(UIView *v, NSMutableArray *into) {
    if ([v isKindOfClass:[UILabel class]]) [into addObject:v];
    for (UIView *s in v.subviews) labels(s, into);
    return into;
}
static BOOL says(UIView *v, NSString *text) {
    for (UILabel *l in labels(v, [NSMutableArray array])) if ([l.text containsString:text]) return YES;
    return NO;
}
// Laid out as on a screen this wide. The blur does not draw here, so it gets a plain colour.
static UIView *laidOut(SovShotCard *card, CGFloat width) {
    UIView *screen = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 240)];
    screen.backgroundColor = [UIColor colorWithRed:.16 green:.24 blue:.36 alpha:1];
    card.backgroundColor = [UIColor colorWithWhite:.13 alpha:1];
    [screen addSubview:card];
    [NSLayoutConstraint activateConstraints:@[[card.topAnchor constraintEqualToAnchor:screen.topAnchor constant:20],
        [card.leadingAnchor constraintEqualToAnchor:screen.leadingAnchor constant:12], [card.trailingAnchor constraintEqualToAnchor:screen.trailingAnchor constant:-12]]];
    [screen layoutIfNeeded];
    return screen;
}
static void draw(UIView *v, NSString *name) {
    NSString *out = NSProcessInfo.processInfo.environment[@"SOV_OUT"];
    if (!out) return;
    UIGraphicsBeginImageContextWithOptions(v.bounds.size, YES, 3);
    [v.layer renderInContext:UIGraphicsGetCurrentContext()];
    [UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext()) writeToFile:[out stringByAppendingPathComponent:name] atomically:YES];
    UIGraphicsEndImageContext();
}

int main(void) { @autoreleasepool {
    [SovereignManager registerDefaults];
    [SovereignShare install];
    method_setImplementation(class_getClassMethod([SovereignPlayer class], @selector(saveImage:then:)), imp_implementationWithBlock(^(id me, UIImage *i, void (^done)(BOOL, NSString *)) {
        saves++;
        done(works, works ? @"Saved to Photos" : @"Allow TikTok to use Photos in the Settings app");
    }));

    check(![SovereignShot cardNow], @"nothing on screen, no card");
    FakePlayer *p = [FakePlayer new];
    p.model = [AWEAwemeModel new];
    p.model.itemID = @"7719000000000000014"; p.model.author = [AWEUserModel new]; p.model.author.customID = @"noodle.nook";
    p.model.shareURL = @"https://www.tiktok.com/@noodle.nook/video/7719000000000000014?u_code=e3&_d=f5";
    p.frame = picture(1080, 1920);
    p.container = [UIViewController new];
    ShownView *view = [ShownView new];
    p.container.view = view;
    [[SovereignPlayer shared] playerDidShow:p];
    check([SovereignPlayer shared].player == p && ![SovereignShot cardNow] && !p.asked, @"a video that is not in a window, on a page behind this one, is not asked for a picture");
    view.somewhere = NSObject.new;
    SovShotCard *card = [SovereignShot cardNow];
    check(card && p.asked == 1, @"a video on screen: one picture, one card");
    check(says(card, @"Clean screenshot") && says(card, @"1080 \u00d7 1920"), @"it says how large the picture is");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_player_shot"];
    check(![SovereignShot cardNow] && p.asked == 1, @"switched off, the player is not even asked");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_player_shot"];
    p.frame = nil;
    check(![SovereignShot cardNow], @"no picture, no card");
    p.frame = (id)@"text";
    check(![SovereignShot cardNow], @"nor for something else in its place");

    for (NSNumber *w in @[@375, @402, @440]) {
        UIView *screen = laidOut(card, w.doubleValue);
        CGFloat h = card.bounds.size.height;
        BOOL fits = card.saveButton.bounds.size.height >= 44 && card.linkButton.bounds.size.height >= 44 && h > 100 && h < 150;
        for (UILabel *l in labels(card, [NSMutableArray array])) {
            CGRect r = [l convertRect:l.bounds toView:card];
            if (!CGRectContainsRect(CGRectInset(card.bounds, -0.5, -0.5), r)) fits = NO;
        }
        for (UIButton *b in @[card.saveButton, card.linkButton]) if ([b systemLayoutSizeFittingSize:UILayoutFittingCompressedSize].width > b.bounds.size.width + 1) fits = NO;
        check(fits, [NSString stringWithFormat:@"fits a screen %@ wide, %.0f high, buttons %.0f and %.0f wide", w, h, card.saveButton.bounds.size.width, card.linkButton.bounds.size.width]);
        draw(screen, [NSString stringWithFormat:@"card-%@.png", w]);
        [card removeFromSuperview];
    }
    UIView *screen = laidOut([SovShotCard cardWith:picture(1920, 1080) link:@"x"], 402);
    draw(screen, @"card-wide.png");
    check(screen.subviews.firstObject.bounds.size.height < 150, @"a video on its side fits too");

    // --- what the buttons do ------------------------------------------------------
    card = [SovShotCard cardWith:picture(720, 1280) link:@"https://www.tiktok.com/@noodle.nook/video/7719000000000000014"];
    __block BOOL front = NO;
    card.inFront = ^{ return front; };
    for (int i = 0; i < 100; i++) [card tick];
    check(card.left == 8, @"behind iOS's own screenshot screen no time passes");
    front = YES;
    for (int i = 0; i < 4; i++) [card tick];
    check(card.left == 6, @"in front it does");
    works = NO;
    [card.saveButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(saves == 1 && says(card, @"Allow TikTok to use Photos in the Settings app") && card.saveButton.enabled && card.left == 8, @"not allowed: it says what to do, and can be tried again");
    works = YES;
    [card.saveButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(saves == 2 && says(card, @"Saved to Photos") && !card.saveButton.enabled && card.left == 3, @"saved, once, and it leaves soon");
    check([card.saveButton.configuration.title isEqual:@"Saved"], @"the button says so");
    check([SovShotCard cardWith:picture(720, 1280) link:nil].linkButton.hidden, @"no link, no button for it");

    BOOL placed = NO;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:@"Playing and saving"]) placed = [[g.rows valueForKey:@"key"] containsObject:@"sov_player_shot"];
    check(placed, @"its switch is under Playing and saving");

    printf("\n%s\n", failed ? "FAILED" : "all passed");
    return failed != 0;
} }
