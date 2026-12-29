// The picture sheets, on sheets drawn here: every picture is filled with a colour that is
// its own number, so a wrong place, a shifted row or a line of the neighbour shows.
#import "../src/SovereignSheet.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignManager.h"
#import <stdatomic.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(TTKVideoBigThumbnailModel, @property NSInteger imgNum, imgXSize, imgYSize, imgXLen, imgYLen; @property float duration, interval; @property NSArray *imgUrlList;)
MODEL(AWEVideoModel, @property id bigThumbsModels;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property AWEVideoModel *video;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
// Waits for something to become true; the machine may be busy.
static BOOL until(BOOL (^so)(void)) {
    for (int i = 0; i < 1000 && !so(); i++) @autoreleasepool { settle(0.01); }
    return so();
}

#pragma mark - Sheets

typedef struct { int first, count, across, w, h, pw, ph; } Drawing;   // pictures first..., cell size, sheet size in pixels
static atomic_int sheetsAlive, readOnMain, readElsewhere;

static void colour(int n, uint8_t *p) { p[0] = 40 + n % 200; p[1] = 30 + n / 200; p[2] = 77; p[3] = 255; }   // R G B X
static size_t readSheet(void *info, void *buffer, off_t at, size_t count) {
    Drawing *d = info;
    if (pthread_main_np()) readOnMain++; else readElsewhere++;
    for (size_t i = 0; i < count; i++) {
        off_t byte = at + i, pixel = byte / 4;
        int x = pixel % d->pw, y = (int)(pixel / d->pw), col = x / d->w, row = y / d->h, n = row * d->across + col;
        uint8_t p[4] = {0, 0, 0, 255};                                 // black where there is no picture
        if (col < d->across && n < d->count) colour(d->first + n, p);
        ((uint8_t *)buffer)[i] = p[byte % 4];
    }
    return count;
}
static void freeSheet(void *info) { free(info); sheetsAlive--; }

// Reads its pixels only when somebody asks for them, and notes from which thread.
static UIImage *drawSheet(Drawing d) {
    Drawing *own = malloc(sizeof d);
    *own = d;
    sheetsAlive++;
    CGDataProviderDirectCallbacks cb = {0, NULL, NULL, readSheet, freeSheet};
    CGDataProviderRef from = CGDataProviderCreateDirect(own, (off_t)d.pw * d.ph * 4, &cb);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef i = CGImageCreate(d.pw, d.ph, 8, 32, d.pw * 4, space, kCGImageAlphaNoneSkipLast, from, NULL, false, kCGRenderingIntentDefault);
    UIImage *image = [UIImage imageWithCGImage:i scale:3 orientation:UIImageOrientationUp];   // as on a phone: points are not pixels
    CGImageRelease(i); CGColorSpaceRelease(space); CGDataProviderRelease(from);
    return image;
}

// Whether every pixel of a cut picture is picture n's colour, give or take `loose`.
static BOOL isPicture(UIImage *image, int n, int loose) {
    size_t w = CGImageGetWidth(image.CGImage), h = CGImageGetHeight(image.CGImage);
    if (!w || !h) return NO;
    uint8_t want[4], *px = calloc(w * h, 4);
    colour(n, want);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, w, h, 8, w * 4, space, kCGImageAlphaNoneSkipLast);
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), image.CGImage);
    CGContextRelease(c); CGColorSpaceRelease(space);
    BOOL same = YES;
    for (size_t i = 0; i < w * h && same; i++) for (int k = 0; k < 3; k++) if (abs(px[i * 4 + k] - want[k]) > loose) same = NO;
    free(px);
    return same;
}

#pragma mark - A stand-in for TikTok's image library: same selectors, same block

static NSMutableDictionary<NSString *, UIImage *(^)(void)> *server;   // address: draws it, or nil for an error
static NSMutableArray<NSString *> *asked;
static atomic_int inFlight;
static int mostInFlight, cancelled;
static NSInteger lastOptions;
static BOOL hold, atOnce;       // hold: answer when released. atOnce: from inside the call, like a cache hit
static NSMutableArray<dispatch_block_t> *held;

@interface FakeRequest : NSObject @end
@implementation FakeRequest
- (void)cancel { cancelled++; }
@end

@interface BDWebImageManager : NSObject @end
@implementation BDWebImageManager
+ (instancetype)sharedManager { static id m; return m ?: (m = [self new]); }
- (id)requestImage:(NSURL *)url options:(NSInteger)options complete:(void (^)(id, UIImage *, NSData *, NSError *, NSInteger))done {
    [asked addObject:url.absoluteString];
    lastOptions = options;
    mostInFlight = MAX(mostInFlight, ++inFlight);
    FakeRequest *r = [FakeRequest new];
    dispatch_block_t answer = ^{
        inFlight--;
        UIImage *(^draw)(void) = server[url.absoluteString];
        UIImage *image = draw ? draw() : nil;
        done(r, image, image ? [NSMutableData dataWithLength:90000] : nil, image ? nil : [NSError errorWithDomain:@"http" code:403 userInfo:nil], 0);
    };
    if (atOnce) answer();
    else if (hold) [held addObject:answer];
    else dispatch_async(dispatch_get_global_queue(0, 0), answer);     // not on the main thread, to be hard on it
    return r;
}
@end

#pragma mark - Videos

static AWEAwemeModel *video(NSInteger num, float duration, float interval, int across, int down, int w, int h, NSInteger sheets) {
    static int id_;
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"%d", ++id_];
    m.video = [AWEVideoModel new];
    TTKVideoBigThumbnailModel *t = [TTKVideoBigThumbnailModel new];
    t.imgNum = num; t.duration = duration; t.interval = interval;
    t.imgXLen = across; t.imgYLen = down; t.imgXSize = w; t.imgYSize = h;
    NSMutableArray *urls = [NSMutableArray array];
    for (NSInteger i = 0; i < sheets; i++) [urls addObject:[NSString stringWithFormat:@"https://pictures.test/%@/%ld~noop.image?x=1&y=2", m.itemID, (long)i]];
    t.imgUrlList = urls;
    m.video.bigThumbsModels = @[t];
    return m;
}
static TTKVideoBigThumbnailModel *thumb(AWEAwemeModel *m) { return [m.video.bigThumbsModels firstObject]; }

// Puts the sheets of a video on the server. cut: 0 full sheets, 1 no empty rows on the
// last one, 2 no empty places at all. scale: made smaller on the way.
static void serve(AWEAwemeModel *m, int count, int cut, double scale) {
    TTKVideoBigThumbnailModel *t = thumb(m);
    int per = (int)(t.imgXLen * t.imgYLen);
    [t.imgUrlList enumerateObjectsUsingBlock:^(NSString *u, NSUInteger i, BOOL *stop) {
        int first = (int)i * per, on = MIN(per, count - first), rows = (on + (int)t.imgXLen - 1) / (int)t.imgXLen;
        Drawing d = {first, on, (int)t.imgXLen, (int)(t.imgXSize * scale), (int)(t.imgYSize * scale)};
        d.pw = d.w * (cut == 2 ? MIN(on, d.across) : d.across);
        d.ph = d.h * (cut ? rows : (int)t.imgYLen);
        server[u] = ^{ return drawSheet(d); };
    }];
}

// Every picture of a video through the loader; how many came, and whether all are right.
static int allRight(AWEAwemeModel *m, int *came) {
    @autoreleasepool {
        SovSheet *s = [SovSheet sheetForModel:m];
        SovSheetLoader *l = [[SovSheetLoader alloc] initWithSheet:s];
        __block int right = 0, got = 0;
        for (int n = 0; n < s.count; n++) [l picture:n for:l then:^(UIImage *p) { got++; right += isPicture(p, n, 0); }];
        until(^BOOL { return got == s.count || l.failed; });
        [l close];
        if (came) *came = got;
        return right;
    }
}

#pragma mark - The screen, laid out without a window

@interface FakePlayer : NSObject <SovFeedPlayer>
@property (strong) AWEAwemeModel *model;
@property double duration, currentPlaybackTime, playbackRate;
@property BOOL isPlaying;
@end
@implementation FakePlayer
- (BOOL)play { self.isPlaying = YES; return YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { self.currentPlaybackTime = t; done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q { self.playbackRate = r; }
- (void)setVolumn:(double)v {}
- (UIImage *)currentFrameAsImage { return nil; }
- (id)bsModel { return nil; }
- (id)speedControlService { return nil; }
@end

@interface SovSheetController (Test)
- (void)p_take:(SovSheet *)sheet of:(id)model;
- (void)p_setStep:(NSInteger)step around:(NSInteger)picture;
- (void)p_tick;
@end

static FakePlayer *show(AWEAwemeModel *m, double length, double at) {
    static FakePlayer *p;   // the module holds it weakly
    p = [FakePlayer new];
    p.model = m; p.duration = length; p.currentPlaybackTime = at; p.playbackRate = 1;
    [[SovereignPlayer shared] playerDidShow:p];
    return p;
}
static UICollectionView *gridOf(UIViewController *c) {
    for (UIView *v in c.view.subviews) if ([v isKindOfClass:[UICollectionView class]]) return (UICollectionView *)v;
    return nil;
}
static UIImage *imageOf(UICollectionViewCell *c) { return [[c valueForKey:@"picture"] image]; }
// The one that is marked, -1 for none, -2 for more than one.
static NSInteger marked(UICollectionView *g) {
    NSInteger found = -1;
    for (UICollectionViewCell *c in g.visibleCells) if (c.accessibilityTraits & UIAccessibilityTraitSelected) found = found < 0 ? [g indexPathForCell:c].item : -2;
    return found;
}
static BOOL inSight(UICollectionView *g, NSInteger i) {
    return CGRectIntersectsRect(g.bounds, [g layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0]].frame);
}
// Every place in sight has the right picture, at `every` apart.
static BOOL filled(UICollectionView *g, int every) { @autoreleasepool {
    return until(^BOOL {
        [g layoutIfNeeded];
        for (UICollectionViewCell *c in g.visibleCells) if (!imageOf(c)) return NO;
        return g.visibleCells.count > 0;
    }) && ^{ for (UICollectionViewCell *c in g.visibleCells) if (!isPicture(imageOf(c), (int)[g indexPathForCell:c].item * every, 0)) return NO; return YES; }();
} }
static void tap(UICollectionView *g, NSInteger i) { [g.delegate collectionView:g didSelectItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0]]; }

static void screen(AWEAwemeModel *m, AWEAwemeModel *next) {
    FakePlayer *p = show(m, 235, 83);
    [p play];
    SovereignPlayer *player = [SovereignPlayer shared];
    __weak SovSheetController *weakC;
    @autoreleasepool {
        SovSheetController *c = [SovSheetController new];
        weakC = c;
        [c p_take:[SovSheet sheetForModel:m] of:m];
        c.view.frame = CGRectMake(0, 0, 402, 480);
        [c viewWillAppear:NO];
        [c.view layoutIfNeeded];
        UICollectionView *g = gridOf(c);
        check([g numberOfItemsInSection:0] == 24 && marked(g) == 8 && inSight(g, 8), @"235 seconds open as 24 pictures, the one playing marked and in sight");
        check(filled(g, 10), @"every place in sight gets its own picture");
        CGSize cell = ((UICollectionViewFlowLayout *)g.collectionViewLayout).itemSize;
        check(fabs(cell.width / cell.height - 136.0 / 240) < 0.01 && floor((402 - 32 + 6) / (cell.width + 6)) == 4, @"four across, in the shape of the video");

        tap(g, 12);
        check(fabs(p.currentPlaybackTime - 120.04) < 0.001 && p.isPlaying && (!inSight(g, 12) || marked(g) == 12), @"a tap goes there and plays on");
        tap(g, 9);
        check(marked(g) == 9, @"and moves the mark");
        p.currentPlaybackTime = 101;
        [c p_tick];
        [g layoutIfNeeded];
        check(marked(g) == 10, @"the mark follows the video");
        p.currentPlaybackTime = 60; [player markStart]; p.currentPlaybackTime = 70; [player markEnd];
        tap(g, 20);
        check(!player.looping && p.currentPlaybackTime > 199, @"a tap after a loop leaves the loop");
        p.currentPlaybackTime = 60; [player markStart]; p.currentPlaybackTime = 70; [player markEnd];
        tap(g, 5);
        check(!player.looping && p.currentPlaybackTime < 60, @"and so does one before it: the loop would pull you back");
        [p pause];
        tap(g, 3);
        check(!p.isPlaying && fabs(p.currentPlaybackTime - 30.04) < 0.001, @"a paused video stays paused");
        tap(g, 0);
        check(p.currentPlaybackTime == 0, @"the first one is the very start");

        p.currentPlaybackTime = 100;
        [c p_tick];
        [g layoutIfNeeded];
        [c p_setStep:0 around:-1];
        check([g numberOfItemsInSection:0] == 235 && marked(g) == 100 && inSight(g, 100), @"one a second: the same moment stays in sight");
        check(filled(g, 1) && g.visibleCells.count < 40, @"and only what is in sight is drawn");
        g.contentOffset = CGPointMake(0, g.contentSize.height - g.bounds.size.height);
        [g layoutIfNeeded];
        check(inSight(g, 234) && filled(g, 1), @"down to the last picture, on the sheet that is not full");
        // Jump about faster than the pictures come.
        for (int i = 0; i < 12; i++) { g.contentOffset = CGPointMake(0, (i * 7919) % (int)(g.contentSize.height - 500)); [g layoutIfNeeded]; if (i % 4 == 0) settle(0.005); }
        check(filled(g, 1), @"after a wild scroll every place still has its own picture");
        for (int i = 0; i < 9; i++) [c p_setStep:i % 5 around:i * 25];
        [c p_setStep:4 around:200];
        [g layoutIfNeeded];
        check([g numberOfItemsInSection:0] == 16 && filled(g, 15), @"and after changing how many, back and forth");
        [c p_setStep:99 around:-1];
        check([g numberOfItemsInSection:0] == 8 && filled(g, 30), @"no fewer than there is a choice for");

        p = show(next, 200, 57);
        [c p_tick];
        [c.view layoutIfNeeded];
        check([g numberOfItemsInSection:0] == 20 && marked(g) == 5 && filled(g, 5), @"another long video comes up: its pictures, its shape");
        cell = ((UICollectionViewFlowLayout *)g.collectionViewLayout).itemSize;
        check(cell.width > cell.height, @"landscape ones lie flat");
        __weak UIImage *weakPicture;
        BOOL none = YES;
        @autoreleasepool {
            weakPicture = imageOf(g.visibleCells.firstObject);
            [c viewDidDisappear:NO];
            for (UICollectionViewCell *x in g.visibleCells) if (imageOf(x)) none = NO;
        }
        check(none && !weakPicture, @"closing lets go of every picture");
        [c viewWillAppear:NO];
        [c.view layoutIfNeeded];
        check(filled(g, 5), @"and they come back when it does");
        [c viewDidDisappear:NO];
        // UIKit's sheet and the screen hold each other until it has been presented, which here it never is.
        [c setValue:nil forKey:@"temporaryPresentationController"];
    }
    check(until(^BOOL { return sheetsAlive == 0; }), @"and of every sheet");
    check(until(^BOOL { return weakC == nil; }), @"nothing of ours keeps the screen alive");
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    server = [NSMutableDictionary dictionary]; asked = [NSMutableArray array]; held = [NSMutableArray array];
    int came = 0;

    // The three videos whose numbers were read on the phone.
    AWEAwemeModel *m = video(235, 235.00164794921875, 1, 5, 5, 136, 240, 10);
    SovSheet *s = [SovSheet sheetForModel:m];
    check(s.count == 235 && s.interval == 1 && s.perSheet == 25 && s.addresses.count == 10, @"235 seconds: 235 pictures on 10 sheets");
    check([SovSheet sheetForModel:video(145, 145.39999389648438, 1, 5, 5, 136, 240, 6)].count == 145, @"145.4 seconds: 145 pictures");
    check([SovSheet sheetForModel:video(190, 189.73333740234375, 1, 5, 5, 136, 240, 8)].count == 190, @"189.7 seconds: 190 pictures");
    CGSize full = CGSizeMake(680, 1200);
    check(CGRectEqualToRect([s cropOf:0 inImageOfSize:full], CGRectMake(0, 0, 136, 240)) &&
          CGRectEqualToRect([s cropOf:4 inImageOfSize:full], CGRectMake(544, 0, 136, 240)) &&
          CGRectEqualToRect([s cropOf:5 inImageOfSize:full], CGRectMake(0, 240, 136, 240)) &&
          CGRectEqualToRect([s cropOf:25 inImageOfSize:full], CGRectMake(0, 0, 136, 240)) &&
          CGRectEqualToRect([s cropOf:234 inImageOfSize:full], CGRectMake(544, 240, 136, 240)), @"left to right, then down, then the next sheet");
    check(CGRectIsNull([s cropOf:235 inImageOfSize:full]) && CGRectIsNull([s cropOf:-1 inImageOfSize:full]), @"nothing past the last picture");
    check([s pictureAt:0] == 0 && [s pictureAt:41.99] == 41 && [s pictureAt:42] == 42 && [s pictureAt:9999] == 234 && [s pictureAt:-3] == 0 && [s pictureAt:NAN] == 0, @"which picture belongs to a time");
    check([s timeOf:42] == 42 && [s timeOf:9999] == 234, @"and which time to a picture");

    // Every picture of whole videos, cut out for real.
    serve(m, 235, 0, 1);
    check(allRight(m, &came) == 235 && came == 235, @"all 235 pictures are the right ones, to the last pixel");
    check(lastOptions == 0x10 && mostInFlight <= 3, @"not kept in TikTok's memory, at most three sheets at a time");
    check(readOnMain == 0 && readElsewhere > 0, @"no sheet is unpacked on the main thread");
    until(^BOOL { return sheetsAlive == 0; });
    check(sheetsAlive == 0, @"and no sheet is left when it is closed");
    serve(m, 235, 1, 1);
    check(allRight(m, NULL) == 235, @"a last sheet without its empty rows");
    AWEAwemeModel *few = video(53, 53, 1, 5, 5, 136, 240, 3);
    serve(few, 53, 2, 1);
    check(allRight(few, NULL) == 53, @"a last sheet of three pictures and nothing else");
    AWEAwemeModel *one = video(26, 26, 1, 5, 5, 136, 240, 2);
    serve(one, 26, 2, 1);
    check(allRight(one, NULL) == 26, @"a last sheet that is one single picture");
    serve(m, 235, 0, 0.5);
    check(allRight(m, NULL) == 235, @"sheets at half size");
    AWEAwemeModel *wide = video(100, 200, 2, 4, 7, 240, 136, 4);
    serve(wide, 100, 0, 1);
    check(allRight(wide, NULL) == 100 && [[SovSheet sheetForModel:wide] timeOf:10] == 20, @"a sheet of 4 by 7, landscape, one every 2 seconds");
    serve(wide, 100, 1, 0.5);
    check(allRight(wide, NULL) == 100, @"the same, smaller and cut short");
    AWEAwemeModel *odd = video(71, 35.4, 0.5, 6, 3, 97, 173, 4);
    serve(odd, 71, 0, 1);
    check(allRight(odd, NULL) == 71, @"odd numbers: 97 x 173, 6 by 3, twice a second");
    AWEAwemeModel *strip = video(40, 40, 1, 20, 1, 60, 107, 2);
    serve(strip, 40, 0, 1);
    check(allRight(strip, NULL) == 40, @"a sheet that is one long row");

    // Sizes that end up between pixels: whole pixels, inside the picture.
    BOOL inside = YES;
    SovSheet *o = [SovSheet sheetForModel:odd];
    CGSize got = CGSizeMake(400, 400 * (173 * 3) / (97.0 * 6));
    got.height = round(got.height);
    for (int n = 0; n < 18; n++) {
        CGRect r = [o cropOf:n inImageOfSize:got];
        double w = got.width / 6, h = got.height / 3;
        if (CGRectIsNull(r) || r.origin.x != floor(r.origin.x) || r.size.width != floor(r.size.width) ||
            r.origin.x < (n % 6) * w - 0.001 || CGRectGetMaxX(r) > (n % 6 + 1) * w + 0.001 ||
            r.origin.y < (n / 6) * h - 0.001 || CGRectGetMaxY(r) > (n / 6 + 1) * h + 0.001) inside = NO;
    }
    check(inside, @"a sheet scaled to an uneven size still gives whole pixels from inside the picture");
    check(CGRectIsNull([s cropOf:3 inImageOfSize:CGSizeMake(680, 700)]) && CGRectIsNull([s cropOf:3 inImageOfSize:CGSizeMake(1200, 680)]) &&
          CGRectIsNull([s cropOf:3 inImageOfSize:CGSizeZero]), @"a size that cannot be this layout gives no picture instead of a wrong one");

    // What the lists say about themselves, and lies.
    check([SovSheet sheetForModel:video(300, 235, 1, 5, 5, 136, 240, 10)].count == 235, @"no pictures after the end of the video");
    check([SovSheet sheetForModel:video(235, 235, 1, 5, 5, 136, 240, 4)].count == 100, @"nor for sheets that are not there");
    check([SovSheet sheetForModel:video(0, 60, 1, 5, 5, 136, 240, 3)].count == 60, @"no number given: from the length");
    check(![SovSheet sheetForModel:nil] && ![SovSheet sheetForModel:[AWEAwemeModel new]] && ![SovSheet sheetForModel:video(100, 100, 0, 5, 5, 136, 240, 4)] &&
          ![SovSheet sheetForModel:video(100, 100, 1, 0, 5, 136, 240, 4)] && ![SovSheet sheetForModel:video(100, 100, 1, 5, 5, 0, 240, 4)] &&
          ![SovSheet sheetForModel:video(100, 100, 1, 5, 5, 136, 240, 0)] && ![SovSheet sheetForModel:video(1, 1, 1, 5, 5, 136, 240, 1)] &&
          ![SovSheet sheetForModel:video(100, 100, NAN, 5, 5, 136, 240, 4)], @"no sheets, or nonsense: no pictures at all");
    AWEAwemeModel *bad = [AWEAwemeModel new];
    bad.video = [AWEVideoModel new];
    bad.video.bigThumbsModels = @"text";
    check(![SovSheet sheetForModel:bad], @"another type where the list should be");
    bad.video.bigThumbsModels = @[@"text", thumb(m)];
    check([SovSheet sheetForModel:bad].count == 235, @"an entry that makes no sense is passed over");
    AWEAwemeModel *gap = video(75, 75, 1, 5, 5, 136, 240, 3);
    serve(gap, 75, 0, 1);
    NSMutableArray *urls = [thumb(gap).imgUrlList mutableCopy];
    urls[1] = NSNull.null;
    thumb(gap).imgUrlList = urls;

    // More and fewer.
    NSString *(^steps)(int) = ^(int n) {
        SovSheet *x = [SovSheet sheetForModel:video(n, n, 1, 5, 5, 136, 240, n / 25 + 1)];
        return [NSString stringWithFormat:@"%@ from %@", [x.steps componentsJoinedByString:@" "], x.steps[x.firstStep]];
    };
    check([steps(235) isEqual:@"1 2 5 10 15 30 from 10"] && [steps(61) isEqual:@"1 2 5 10 from 2"] && [steps(20) isEqual:@"1 2 from 1"] && [steps(3) isEqual:@"1 from 1"], @"it opens with the whole video on about one screen");
    check([steps(2400) isEqual:@"1 2 5 10 15 30 60 120 300 from 120"], @"also for 40 minutes");
    check([SovMomentText(185, 1) isEqual:@"3:05"] && [SovMomentText(3725, 1) isEqual:@"1:02:05"] && [SovMomentText(2.5, 0.5) isEqual:@"0:02.5"] && [SovMomentText(59.999, 1) isEqual:@"1:00"], @"times read well");

    // A sheet that does not come.
    SovSheetLoader *l = [[SovSheetLoader alloc] initWithSheet:[SovSheet sheetForModel:gap]];
    __block int right = 0, changes = 0;
    l.onChange = ^{ changes++; };
    for (int n = 0; n < 75; n++) [l picture:n for:l then:^(UIImage *p) { right += isPicture(p, n, 0); }];
    until(^BOOL { return right == 50 && l.failed; });
    check(right == 50 && l.failed && changes == 1, @"one missing sheet: the other two are right, and it says so");
    [l close];
    serve(few, 53, 0, 1);
    UIImage *(^second)(void) = server[thumb(few).imgUrlList[1]];
    [server removeObjectForKey:thumb(few).imgUrlList[1]];
    l = [[SovSheetLoader alloc] initWithSheet:[SovSheet sheetForModel:few]];
    __block UIImage *late = nil;
    [l picture:30 for:l then:^(UIImage *p) { late = p; }];
    until(^BOOL { return l.failed; });
    BOOL failedFirst = l.failed && !late;
    server[thumb(few).imgUrlList[1]] = second;
    [l retry];
    until(^BOOL { return late != nil; });
    check(failedFirst && !l.failed && isPicture(late, 30, 0), @"Try again brings it");
    [l close];
    serve(few, 53, 0, 1);
    server[thumb(few).imgUrlList[0]] = ^{ return drawSheet((Drawing){0, 25, 5, 136, 240, 500, 1200}); };
    l = [[SovSheetLoader alloc] initWithSheet:[SovSheet sheetForModel:few]];
    [l picture:3 for:l then:^(UIImage *p) { late = nil; }];
    until(^BOOL { return l.failed; });
    check(l.failed && late, @"a sheet of another size than promised counts as missing");
    [l close];

    // Scrolling: only what is still wanted, only what is in sight.
    serve(m, 235, 0, 1);
    hold = YES;
    [asked removeAllObjects];
    l = [[SovSheetLoader alloc] initWithSheet:s];
    NSObject *cellA = [NSObject new], *cellB = [NSObject new];
    __block int toA = 0, toB = 0;
    for (int n = 0; n < 235; n++) [l picture:n for:cellA then:^(UIImage *p) { toA++; }];
    for (int n = 75; n < 225; n++) [l forget:n for:cellA];
    [l picture:10 for:cellB then:^(UIImage *p) { toB++; }];
    [l forget:10 for:cellA];                                  // a cell going away must not take the new one's picture
    check(asked.count == 3, @"three sheets are asked for, the rest wait");
    while (held.count) @autoreleasepool {
        dispatch_block_t b = held.firstObject;
        [held removeObjectAtIndex:0];
        int had = toA;
        b();
        until(^BOOL { return toA > had; });
    }
    check(asked.count == 4 && [asked.lastObject hasSuffix:@"9~noop.image?x=1&y=2"], @"sheets you scrolled past are never asked for");
    check(toA == 84 && toB == 1, @"a picture goes to who shows it now");
    until(^BOOL { return sheetsAlive <= 2; });
    check(sheetsAlive == 2, @"at most two whole sheets are held");
    [asked removeAllObjects];
    __block UIImage *again = nil;
    [l picture:233 for:cellA then:^(UIImage *p) { again = p; }];
    until(^BOOL { return again != nil; });
    check(isPicture(again, 233, 0) && asked.count == 0, @"and one of those is used again without asking");
    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    until(^BOOL { return sheetsAlive == 0; });
    check(sheetsAlive == 0 && isPicture(again, 233, 0), @"none when memory is short, and the pictures in sight stay");

    // Closing in the middle.
    __block int after = 0;
    [l picture:0 for:cellA then:^(UIImage *p) { after++; }];
    [l picture:60 for:cellA then:^(UIImage *p) { after++; }];
    cancelled = 0;
    [l close];
    @autoreleasepool { for (dispatch_block_t b in held) b(); }
    [held removeAllObjects];
    until(^BOOL { return sheetsAlive == 0; });
    [l picture:1 for:cellA then:^(UIImage *p) { after++; }];
    check(cancelled == 2 && after == 0 && sheetsAlive == 0 && !held.count, @"closing stops the downloads and nothing arrives after it");
    hold = NO;
    __weak SovSheetLoader *weakLoader;
    @autoreleasepool {
        SovSheetLoader *gone = [[SovSheetLoader alloc] initWithSheet:s];
        weakLoader = gone;
        [gone picture:0 for:cellA then:^(UIImage *p) { after++; }];
    }
    settle(0.2);
    check(!weakLoader && after == 0, @"a loader nobody holds goes away, also with a download under way");
    atOnce = YES;
    __block int quick = 0;
    l = [[SovSheetLoader alloc] initWithSheet:s];
    @autoreleasepool { [l picture:7 for:cellA then:^(UIImage *p) { quick += isPicture(p, 7, 0); }]; }
    until(^BOOL { return quick == 1; });
    check(quick == 1, @"an answer from inside the call works too");
    [l close];
    atOnce = NO;

    // A real file, unpacked the way iOS does it: colours shift a little in a JPEG.
    server[thumb(m).imgUrlList[0]] = ^{ return [UIImage imageWithData:UIImageJPEGRepresentation(drawSheet((Drawing){0, 25, 5, 136, 240, 680, 1200}), 0.95)]; };
    __block UIImage *jpeg = nil;
    l = [[SovSheetLoader alloc] initWithSheet:s];
    [l picture:13 for:cellA then:^(UIImage *p) { jpeg = p; }];
    until(^BOOL { return jpeg != nil; });
    check(jpeg && isPicture(jpeg, 13, 24) && CGImageGetWidth(jpeg.CGImage) == 136 && CGImageGetHeight(jpeg.CGImage) == 240, @"a sheet from a JPEG file");
    [l close];

    // Whether to offer it.
    [SovereignPlayer install];
    check([SovSheetController canShow:m] && ![SovSheetController canShow:[AWEAwemeModel new]], @"offered for videos with pictures, not for others");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_player_sheet"];
    check(![SovSheetController canShow:m], @"and not when it is switched off");

    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_player_sheet"];
    serve(m, 235, 0, 1);
    serve(wide, 100, 0, 1);
    check(until(^BOOL { return sheetsAlive == 0; }), @"no sheet is left over from any of this");
    screen(m, wide);

    printf(failed ? "%d FAILED\n" : "all passed\n", failed);
    return failed != 0;
} }
