// The pictures of a long video, on sheets drawn here, and what the screen does with a
// pretend video in a real window.
//   tests/shot.sh out SovSheetController SovSheetPanel SovSheetWide SovSheetFine SovSheetBroken SovSheetLargeText SovSheetChecks
#import "../src/SovereignSheet.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignSession.h"
#import <objc/runtime.h>

@interface SovSampleThumbs : NSObject
@property (nonatomic) NSInteger imgNum, imgXSize, imgYSize, imgXLen, imgYLen;
@property (nonatomic) float duration, interval;
@property (nonatomic, copy) NSArray *imgUrlList;
@end
@implementation SovSampleThumbs @end

@interface SovSampleVideo : NSObject
@property (nonatomic, copy) NSString *itemID, *userID, *customID;
@property (nonatomic, copy) NSArray *bigThumbsModels;
@property (nonatomic, readonly) id video, author;
@property (nonatomic) NSInteger fps;
@end
@implementation SovSampleVideo
- (id)video { return self; }
- (id)author { return self; }
- (id)valueForUndefinedKey:(NSString *)k { return nil; }
@end

@interface SovSamplePlayer : NSObject <SovFeedPlayer>
@property (nonatomic, strong) SovSampleVideo *model;
@property (nonatomic, strong) UIViewController *container;
@property (nonatomic) double duration, currentPlaybackTime, playbackRate;
@property (nonatomic) BOOL isPlaying;
@property (nonatomic) NSInteger seeks;
@end
@implementation SovSamplePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { self.currentPlaybackTime = t; self.seeks++; done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q { self.playbackRate = r; }
- (void)setVolumn:(double)v {}
- (UIImage *)currentFrameAsImage { return nil; }
- (id)bsModel { return self.model; }
- (id)speedControlService { return nil; }
@end

#pragma mark Sheets

// A little scene that changes through the video: a day, with someone walking through it.
static void drawPicture(CGContextRef c, CGRect r, double x) {
    CGContextSaveGState(c);
    CGContextClipToRect(c, r);
    double day = 0.5 - 0.5 * cos(x * 2 * M_PI), w = r.size.width, h = r.size.height, scene = floor(x * 7);
    UIColor *top = [UIColor colorWithHue:0.6 - 0.02 * scene saturation:0.7 brightness:0.25 + 0.6 * day alpha:1];
    UIColor *low = [UIColor colorWithHue:fmod(0.05 + scene * 0.13, 1) saturation:0.45 brightness:0.5 + 0.45 * day alpha:1];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColors(space, (__bridge CFArrayRef)@[(id)top.CGColor, (id)low.CGColor], NULL);
    CGContextDrawLinearGradient(c, g, r.origin, CGPointMake(r.origin.x, r.origin.y + h), 0);
    CGGradientRelease(g); CGColorSpaceRelease(space);
    void (^spot)(UIColor *, double, double, double, double) = ^(UIColor *color, double cx, double cy, double rx, double ry) {
        [color setFill];
        CGContextFillEllipseInRect(c, CGRectMake(r.origin.x + cx * w - rx * w, r.origin.y + cy * h - ry * w, 2 * rx * w, 2 * ry * w));
    };
    spot([UIColor colorWithWhite:1 alpha:0.9], 0.1 + 0.8 * x, 0.25 - 0.1 * day, 0.09, 0.09);
    spot([UIColor colorWithHue:0.33 saturation:0.4 brightness:0.2 + 0.3 * day alpha:1], 0.3, 1.1, 0.9, 0.55);
    double step = fmod(x * 40, 1), px = 0.25 + 0.5 * step;
    spot([UIColor colorWithRed:.95 green:.8 blue:.68 alpha:1], px, 0.52, 0.11, 0.12);
    spot([UIColor colorWithHue:fmod(scene * 0.29, 1) saturation:0.65 brightness:0.85 alpha:1], px, 0.52 + 0.4 * w / h, 0.17, 0.26);
    CGContextRestoreGState(c);
}

static NSMutableDictionary<NSString *, UIImage *(^)(void)> *sheets;
static NSInteger asks;

@interface SovSampleImages : NSObject @end
@implementation SovSampleImages
+ (instancetype)sharedManager { static id m; return m ?: (m = [self new]); }
- (id)requestImage:(NSURL *)url options:(NSInteger)o complete:(void (^)(id, UIImage *, NSData *, NSError *, NSInteger))done {
    asks++;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_global_queue(0, 0), ^{
        UIImage *(^draw)(void) = sheets[url.absoluteString];
        UIImage *i = draw ? draw() : nil;
        done(nil, i, nil, i ? nil : [NSError errorWithDomain:@"http" code:403 userInfo:nil], 0);
    });
    return nil;
}
@end

static SovSampleVideo *sampleVideo(NSString *item, NSInteger seconds, CGSize size, NSInteger missing) {
    if (!sheets) {
        sheets = [NSMutableDictionary dictionary];
        // TikTok's class of that name, which the simulator does not have.
        if (!NSClassFromString(@"BDWebImageManager")) objc_registerClassPair(objc_allocateClassPair(SovSampleImages.class, "BDWebImageManager", 0));
    }
    SovSampleVideo *v = [SovSampleVideo new];
    v.itemID = item; v.userID = @"7"; v.customID = @"noodle.nook"; v.fps = 30;
    if (!seconds) return v;
    SovSampleThumbs *t = [SovSampleThumbs new];
    t.imgNum = seconds; t.duration = seconds + 0.3; t.interval = 1; t.imgXLen = t.imgYLen = 5; t.imgXSize = size.width; t.imgYSize = size.height;
    NSMutableArray *urls = [NSMutableArray array];
    for (NSInteger s = 0; s * 25 < seconds; s++) {
        NSString *u = [NSString stringWithFormat:@"https://pictures.test/%@/%ld", item, (long)s];
        [urls addObject:u];
        if (missing == s) continue;
        sheets[u] = ^UIImage * {
            UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new];
            f.scale = 1; f.opaque = YES;
            return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size.width * 5, size.height * 5) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
                for (NSInteger i = 0; i < 25 && s * 25 + i < seconds; i++)
                    drawPicture(c.CGContext, CGRectMake(i % 5 * size.width, i / 5 * size.height, size.width, size.height), (s * 25 + i) / (double)seconds);
            }];
        };
    }
    t.imgUrlList = urls;
    v.bigThumbsModels = @[t];
    return v;
}

static SovSamplePlayer *showVideo(SovSampleVideo *v, double length, double at) {
    static SovSamplePlayer *p;   // the module holds it weakly
    p = [SovSamplePlayer new];
    p.model = v; p.duration = length; p.currentPlaybackTime = at; p.playbackRate = 1;
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_player": @YES, @"sov_player_keep": @YES}];
    [SovSheetController install];
    [[SovereignPlayer shared] playerDidShow:p];
    return p;
}

static const CGSize kTall = {136, 240}, kWide = {240, 136};

// The way you get there: the panel, then its button.
static UIViewController *panelWith(void (^then)(SovPlayerPanel *panel)) {
    SovPlayerPanel *panel = [SovPlayerPanel new];
    if (then) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ then(panel); });
    return panel;
}

@implementation SovSheetController (SovPreview)
+ (NSNumber *)sovTakes { return @2.6; }
+ (UIViewController *)sovPreview {
    showVideo(sampleVideo(@"tall", 235, kTall, -1), 235, 83);
    return panelWith(^(SovPlayerPanel *p) { [SovSheetController presentFrom:p]; });
}
@end

// Only the panel, with the button that opens it.
@interface SovSheetPanel : NSObject @end
@implementation SovSheetPanel
+ (UIViewController *)sovPreview { showVideo(sampleVideo(@"tall", 235, kTall, -1), 235, 83); return panelWith(nil); }
@end

@interface SovSheetWide : NSObject @end
@implementation SovSheetWide
+ (NSNumber *)sovTakes { return @2.6; }
+ (UIViewController *)sovPreview {
    showVideo(sampleVideo(@"wide", 612, kWide, -1), 612, 340);
    return panelWith(^(SovPlayerPanel *p) { [SovSheetController presentFrom:p]; });
}
@end

@interface SovSheetController (Checks)
- (void)p_setStep:(NSInteger)step around:(NSInteger)picture;
- (void)p_tick;
@end
static SovSheetController *picturesOn(UIViewController *panel) { return (SovSheetController *)panel.presentedViewController; }

@interface SovSheetFine : NSObject @end
@implementation SovSheetFine
+ (NSNumber *)sovTakes { return @3.2; }
+ (UIViewController *)sovPreview {
    showVideo(sampleVideo(@"tall", 235, kTall, -1), 235, 83);
    return panelWith(^(SovPlayerPanel *p) {
        [SovSheetController presentFrom:p];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [picturesOn(p) p_setStep:0 around:-1]; });
    });
}
@end

@interface SovSheetBroken : NSObject @end
@implementation SovSheetBroken
+ (NSNumber *)sovTakes { return @2.6; }
+ (UIViewController *)sovPreview {
    showVideo(sampleVideo(@"broken", 235, kTall, 2), 235, 83);
    return panelWith(^(SovPlayerPanel *p) { [SovSheetController presentFrom:p]; });
}
@end

@interface SovSheetLargeText : NSObject @end
@implementation SovSheetLargeText
+ (NSNumber *)sovTakes { return @3; }
+ (UIViewController *)sovPreview {
    showVideo(sampleVideo(@"broken", 235, kTall, 2), 235, 83);
    return panelWith(^(SovPlayerPanel *p) {
        [SovSheetController presentFrom:p];
        picturesOn(p).view.minimumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    });
}
@end

#pragma mark Checks

@interface SovSheetChecks : NSObject @end
@implementation SovSheetChecks
static NSMutableString *said;
static void ok(BOOL yes, NSString *what) { [said appendFormat:@"%@  %@\n", yes ? @"ok" : @"FAIL", what]; }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
// shot.sh looks after ten seconds at the latest, so no longer than needed.
static BOOL within(double most, BOOL (^so)(void)) {
    for (double t = 0; t < most && !so(); t += 0.05) @autoreleasepool { spin(0.05); }
    return so();
}

+ (NSNumber *)sovTakes { return @9.5; }
+ (UIViewController *)sovPreview {
    [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:NO block:^(NSTimer *t) { [self run]; }];
    return nil;
}

static UICollectionView *grid(UIViewController *c) {
    for (UIView *v in c.view.subviews) if ([v isKindOfClass:[UICollectionView class]]) return (UICollectionView *)v;
    return nil;
}
static NSInteger marked(UICollectionView *g) {
    NSInteger found = -1;
    for (UICollectionViewCell *c in g.visibleCells) {
        if (!(c.accessibilityTraits & UIAccessibilityTraitSelected)) continue;
        if (found >= 0) return -2;
        found = [g indexPathForCell:c].item;
    }
    return found;
}
static NSInteger blank(UICollectionView *g) {
    NSInteger n = 0;
    for (UICollectionViewCell *c in g.visibleCells) n += ![[c valueForKey:@"picture"] image];
    return n;
}
static BOOL inSight(UICollectionView *g, NSInteger i) {
    return CGRectIntersectsRect(g.bounds, [g layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0]].frame);
}

+ (void)run {
    said = [NSMutableString string];
    UIWindow *w = nil;
    for (UIWindowScene *s in UIApplication.sharedApplication.connectedScenes) w = s.windows.firstObject;
    UIViewController *feed = w.rootViewController;
    SovereignPlayer *player = [SovereignPlayer shared];
    UIButton *(^button)(void) = ^{ return (UIButton *)[feed.presentedViewController valueForKey:@"pictures"]; };

    SovSamplePlayer *p = showVideo(sampleVideo(@"plain", 0, kTall, -1), 40, 3);
    [SovPlayerPanel presentFrom:feed model:p.model];
    spin(0.6);
    UIViewController *panel = feed.presentedViewController;
    ok(button() && button().hidden, @"no button on a video without pictures");
    [SovSheetController presentFrom:panel];
    ok(!panel.presentedViewController, @"and no way in");
    p = showVideo(sampleVideo(@"tall", 235, kTall, -1), 235, 83);
    ok(!button().hidden, @"it is there when you swipe to one that has them");
    [p play];

    asks = 0;
    [button() sendActionsForControlEvents:UIControlEventTouchUpInside];
    spin(0.6);
    __weak SovSheetController *c;
    @autoreleasepool {
    c = picturesOn(panel);
    UICollectionView *g = grid(c);
    ok([c isKindOfClass:[SovSheetController class]] && [g numberOfItemsInSection:0] == 24, @"235 seconds open as 24 pictures");
    ok(marked(g) == 8 && inSight(g, 8), @"the one playing is marked and in sight");
    ok(within(1.5, ^BOOL { return blank(g) == 0; }) && asks <= 10, @"every place in sight has its picture");
    ok(p.isPlaying, @"the video plays on");
    // The video above it can still be touched, through both sheets.
    UIView *hit = [w hitTest:CGPointMake(w.bounds.size.width / 2, 120) withEvent:nil];
    ok(hit && (hit == feed.view || [hit isDescendantOfView:feed.view]), @"the video above can still be touched");

    [g.delegate collectionView:g didSelectItemAtIndexPath:[NSIndexPath indexPathForItem:12 inSection:0]];
    ok(fabs(p.currentPlaybackTime - 120.04) < 0.001 && p.isPlaying && marked(g) == 12, @"a tap goes there, plays on, and moves the mark");
    p.currentPlaybackTime = 131;
    spin(0.3);
    ok(marked(g) == 13, @"the mark follows the video");
    p.currentPlaybackTime = 60; [player markStart]; p.currentPlaybackTime = 70; [player markEnd];
    [g.delegate collectionView:g didSelectItemAtIndexPath:[NSIndexPath indexPathForItem:20 inSection:0]];
    spin(0.1);
    ok(!player.looping && p.currentPlaybackTime > 199, @"a tap after a loop leaves the loop");
    [p pause];
    [g.delegate collectionView:g didSelectItemAtIndexPath:[NSIndexPath indexPathForItem:3 inSection:0]];
    ok(!p.isPlaying && fabs(p.currentPlaybackTime - 30.04) < 0.001, @"a paused video stays paused");

    [c p_setStep:0 around:-1];
    ok([g numberOfItemsInSection:0] == 235 && marked(g) == 30 && inSight(g, 30), @"every second: the same moment stays in sight");
    ok(within(1, ^BOOL { return blank(g) == 0; }) && g.visibleCells.count < 40, @"and only what is in sight is drawn");
    [g setContentOffset:CGPointMake(0, g.contentSize.height - g.bounds.size.height) animated:NO];
    [g layoutIfNeeded];
    ok(inSight(g, 234) && within(1, ^BOOL { return blank(g) == 0; }), @"down to the last picture");
    [c p_setStep:4 around:200];
    ok([g numberOfItemsInSection:0] == 16 && within(1, ^BOOL { return blank(g) == 0; }), @"every 15 seconds: 16");
    [c p_setStep:99 around:-1];
    ok([g numberOfItemsInSection:0] == 8, @"no further than there is");

    p = showVideo(sampleVideo(@"wide", 612, kWide, -1), 612, 340);
    spin(0.4);
    ok(picturesOn(panel) == c && [g numberOfItemsInSection:0] == 21 && marked(g) == 11 && within(1.5, ^BOOL { return blank(g) == 0; }), @"swipe to another long video: its pictures");
    p = showVideo(sampleVideo(@"plain2", 0, kTall, -1), 40, 3);
    ok(within(2.6, ^BOOL { return !panel.presentedViewController; }) && feed.presentedViewController == panel, @"swipe to one without: back to Playback");
    }
    ok(within(0.5, ^BOOL { return !c; }), @"and the pictures are gone from memory");

    p = showVideo(sampleVideo(@"tall", 235, kTall, -1), 235, 83);
    [SovSheetController presentFrom:panel];
    spin(0.6);
    @autoreleasepool { c = picturesOn(panel); ok(c != nil, @"open again"); }
    [panel performSelector:@selector(p_close)];
    ok(within(1.2, ^BOOL { return !feed.presentedViewController && !c; }) && !player.onTick, @"closing Playback takes Pictures with it");

    NSLog(@"%@", said);
    UITextView *t = [[UITextView alloc] initWithFrame:w.bounds];
    t.text = [@"\n\n\n" stringByAppendingString:said];
    t.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    [w addSubview:t];
}
@end
