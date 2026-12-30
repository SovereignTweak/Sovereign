// Photos and stickers from comments and messages. tests/run.sh pictures
//   SOV_SHOT=<folder>: also writes the GIFs there, to look at.
#import "../src/SovereignPictures.h"
#import "../src/SovereignFiles.h"
#import "../src/SovereignHUD.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEURLModel, @property NSArray *originURLList;)
MODEL(AWECommentImageData, @property AWEURLModel *originUrl, *cropUrl; @property NSInteger source; @property id livePhoto;)
MODEL(AWECommentModel, @property NSArray *imageList; @property NSNumber *allowDownloadPhoto; @property BOOL hasImage;)
MODEL(TTKCommentListRowActionContext, @property AWECommentModel *selectedComment; @property BOOL isFromPhotoSlide; @property NSInteger intraPhotoPageIndex;)
MODEL(AWEIMFeedListRequestData, @property id templateMessage;)
MODEL(AWEAwemeModel, @property AWEIMFeedListRequestData *requestData;)
MODEL(TTKFeedDetailDMMediaTopRightControlsViewComponent, @property UIButton *downloadButton, *shareButton;)
MODEL(BDAnimateImageFrame, @property UIImage *image; @property NSUInteger index; @property double delay;)

// The server's switches, with the hook of the .x in front of the first.
static BOOL server, bottom, canvas;
@interface ABTestCodeGen : NSObject @end
@implementation ABTestCodeGen
+ (instancetype)TikTokIMImpl { static ABTestCodeGen *g; static dispatch_once_t once; dispatch_once(&once, ^{ g = [self new]; }); return g; }
- (BOOL)imEnableDownloadForwardReceivedMedia { return [SovereignPictures asking] || server; }
- (BOOL)imOptimizePreviewPageUI { return bottom; }
@end
@interface AWEIMCanvasPictureFeedDetailEligibility : NSObject @end
@implementation AWEIMCanvasPictureFeedDetailEligibility
+ (BOOL)shouldUseCanvasAIPictureDetailForAweme:(id)aweme { return canvas; }
@end

// As TikTok's: what may leave a chat hangs on the switch, on who sent it, and on what became of it.
@interface AWEIMMessage : NSObject
@property NSInteger messageType, messageState, disappearingMessageStatus; @property BOOL sendFromMe, unavailable;
@end
@implementation AWEIMMessage
- (BOOL)isDisappearingMessage { return self.disappearingMessageStatus != 0; }
- (BOOL)isAllowedForward {
    if (self.isDisappearingMessage || self.unavailable) return NO;
    return ABTestCodeGen.TikTokIMImpl.imEnableDownloadForwardReceivedMedia || self.sendFromMe;
}
@end
// The same in some later TikTok, where the mark has another name.
MODEL(AWEIMMessageRenamed, @property NSInteger messageType, messageState; @property BOOL isAllowedForward;)

@interface BDImage : UIImage
@property NSData *animatedImageData; @property NSArray<BDAnimateImageFrame *> *frames;
@end
static NSArray<BDAnimateImageFrame *> *theirFrames;       // what TikTok's own reader makes of bytes iOS cannot read
@implementation BDImage
+ (UIImage *)imageWithData:(NSData *)data { BDImage *i = theirFrames ? [[BDImage alloc] initWithCGImage:theirFrames[0].image.CGImage] : nil; i.frames = theirFrames; return i; }
- (NSUInteger)frameCount { return self.frames.count; }
- (id)frameAtIndex:(NSInteger)i { return self.frames[i]; }
@end
@interface BDImageView : UIImageView @property NSURL *bd_imageURL; @end
@implementation BDImageView @end

// Three panels: two whose insides are Swift and answer to nothing, and the older one.
@interface TTKCommentStickerPreviewPanelController : UIViewController @end
@implementation TTKCommentStickerPreviewPanelController
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [SovereignPictures stickerPanel:self]; }
@end
@interface AWEIMStickerPreviewPanelViewController : UIViewController @property UIImageView *stickerPreviewImageView; @property NSURL *stickerUrl; @end
@implementation AWEIMStickerPreviewPanelViewController
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [SovereignPictures stickerPanel:self]; }
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void set(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; }
static void swap(Class c, SEL s, id block) { method_setImplementation(class_getClassMethod(c, s), imp_implementationWithBlock(block)); }
static NSArray<NSURL *> *fetched; static NSData *answer; static NSMutableArray<NSString *> *names; static NSMutableArray<NSData *> *kept; static int shared;

// A dot that moves, on nothing, with a soft edge.
static UIImage *paint(CGFloat side, CGFloat x) {
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat]; f.scale = 1; f.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIColor colorWithRed:1 green:1 blue:1 alpha:0.7] setFill]; UIRectFill(CGRectMake(0, 0, side, side / 4));
        [[UIColor colorWithRed:1 green:1 blue:1 alpha:0.2] setFill]; UIRectFill(CGRectMake(0, side / 4, side, side / 4));
        [UIColor.redColor setFill]; UIRectFill(CGRectMake(x, side / 2, side / 4, side / 4));
    }];
}
static NSData *moving(NSString *type, CFStringRef kind, CFStringRef time, int frames) {
    NSMutableData *d = [NSMutableData data];
    CGImageDestinationRef o = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)d, (__bridge CFStringRef)type, frames, NULL);
    if (!o) return nil;
    for (int i = 0; i < frames; i++) CGImageDestinationAddImage(o, paint(64, i * 8).CGImage, (__bridge CFDictionaryRef)@{(__bridge id)kind: @{(__bridge id)time: @(0.05 + i * 0.02)}});
    BOOL ok = CGImageDestinationFinalize(o); CFRelease(o);
    return ok ? d : nil;
}
// What is in a GIF: its frames' delays, and a dot of one of them.
static NSArray<NSNumber *> *delays(NSData *gif) {
    CGImageSourceRef s = gif ? CGImageSourceCreateWithData((__bridge CFDataRef)gif, NULL) : NULL;
    if (!s || ![UTTypeGIF.identifier isEqual:(__bridge NSString *)CGImageSourceGetType(s)]) return nil;
    NSMutableArray *a = [NSMutableArray array];
    for (size_t i = 0; i < CGImageSourceGetCount(s); i++) {
        NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(s, i, NULL));
        [a addObject:@(lround([p[(id)kCGImagePropertyGIFDictionary][(id)kCGImagePropertyGIFUnclampedDelayTime] doubleValue] * 100))];
    }
    return a;
}
static uint32_t dot(NSData *picture, size_t frame, int x, int y) {
    CGImageSourceRef s = CGImageSourceCreateWithData((__bridge CFDataRef)picture, NULL);
    CGImageRef i = CGImageSourceCreateImageAtIndex(s, frame, NULL);
    uint8_t px[4] = {0}; CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(px, 1, 1, 8, 4, rgb, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(c, CGRectMake(-x, -((int)CGImageGetHeight(i) - 1 - y), CGImageGetWidth(i), CGImageGetHeight(i)), i);
    CGContextRelease(c);
    return px[0] << 24 | px[1] << 16 | px[2] << 8 | px[3];
}
static NSData *webp(void) {                                // three frames of 24 points: 50, 70 and 90 thousandths
    return [[NSData alloc] initWithBase64EncodedString:
    @"UklGRpgFAABXRUJQVlA4WAoAAAASAAAAFwAAFwAAQU5JTQYAAAAAAAAAAABBTk1GEgIAAAEAAAAAABQAABYAADIAAAJBTFBIIQEAAA034yCSJEWKrDl89m8XLURE+jcNumJSTdpcFqvOts7OaLbd/rLJukKtlqap"
    @"kXfyDQi2bR1vvti2bTY1Uwd1Yzt3/mP4NIWI/qtt24Yx4slO/wJKvRoAAAAAsFvuoPGHrBIsProLd9q9kUAzfvp2uAAJdI7Rv4pAGmqyORyVUuyPisHQbpRw0zPj73mipzMcD1DQDchSZ8Gy054Bm73ZRiZToiFH"
    @"gxbAdrYGwuWgiSy+bh+Pgk76ywit5IyWBtUeR8M1P5UiV6z02RFOhNnxQo0RPVlxrfxvi1ZKSc6jzDzQSj7RIZncT5q30gnA5DJ5rZgE70zemyUg5OiFqTQ/awgf1OAa3DWvVDxPCT/BzX09yQzQvRAu0DxHwqv4"
    @"eR2xXgAAVlA4INAAAACwBACdASoVABcAPyl8tVOuJ6Uit/qoAcAlCWws5v5NVEgYB3VFRl8K1oE9hzOAAPs2fsez1t/8Mreftjnzsk4YXtsMZCcDdm/rUgqgqZzmdBQZuYnzmdjaiAx/23ap+p/jB7+s9UeorCyd"
    @"203UG/B/zx3/9H/uA2v5wc/udpQ06S2gDf6OIYGBWo1ZoSL1/kj9/ec8e8cyooF8P9ZG6XQOTjWL6GXTQEu+B2cdIJIkla5lg5TlotdLWzLQ9Ke868cjlKmc2UiFo9cngEHGAAAAQU5NRpgBAAABAAAAAAAUAAAO"
    @"AABGAAACQUxQSNMAAAANL8KgkSRF6Z67e2bw7/VMREQCQYBIGh6A1GqdC9XJluXap9+yDomxUIHQo3Q4bCNJkWaP+Z75/56ZmXk7/5iONoWI/qtt24bJ5pZ2BgAAAAAAAACAnIwp0J7b08+uFhRB/ZaTvZ/7imyG"
    @"uVzrijhh/R5JiyjwNiURc2O0W6hWtAL/g1GEHzcf5+n8A7x/hk3XO8nEmSfhf9o8OIrtrI7XajTmFNpjKXWQjwa4peDSPSRaasNkN9YIOsf4Cv3ULuVWj0cDvHp61+Z2FnWqCL4j1cYAAFZQOCCkAAAAEAQAnQEq"
    @"FQAPAD85XslfLyOqphgB4CcJbD2tSDYp/gCZMAyDqvA4+QAAzPh9isp3X/JJfCfUwIbvckza819hvcz3PpLsk2VaM2ctG9Ifs15Ul9ZdA7RcxALhNT0rV00h/x7Ef/qEfZN+3wTf+S8Qf/z5/ctYrP05I3HTmdtI"
    @"UZL2cFn+DQL6an/+5UIoH4yPgo0/vRSF6whzjy495qUoDPoAAABBTk1GsgEAAAEAAAAAABQAAA4AAFoAAAJBTFBI1wAAAA0/wqiNJEeq6s3hfsef7B2HiEh+IgpYH6VWk7IKBXt69rvn21whTksCVRD5wmEk2aZ1"
    @"n81vm+9bT9+6m39GnzeFiP6rTduA8RzqGQAAAAAAAAAACJrE0N6PVyj5gsHgtJwf/Ip1ZiCfpmvHfXmw8PYhT9gOPLk/nuILlpBycWzrFAClIJ+y5ByZ2E1imdDbQzPI4cBJhF4MDZfVIn0+Sp2MistmHFBe+3g8"
    @"TjdlmP2E2Llm0gt/LNXRH/d6uxt/Vxj8dSm2+vQT4Nf+uza2s49TmXVZNQAAAFZQOCC6AAAAkAQAnQEqFQAPAD85iL5UrykmozAIAeAnCWw9/LwUrOAEDAN2duBvQJpiBQXAAP2mfrnQvpf8eUADx3i3D2RmGwue"
    @"Xu+tY6I/Rl///WEANzdlM/sOKVezMrAAnp6YZiB0w5oIVqSdvP5eEBUS7/n+W//UI/9euUc9v1P7Bd8//7R/Z0vg3tXUIJ+awklme70jWkrgyVuEP/JJFXOpMhXscB//lgfx5L7CJ0BAFRdn+tC+WSCv+Qz/hAAA" options:0];
}
static UIButton *arrow(UIView *in) {
    UIButton *found = nil;
    for (UIView *v in in.subviews) { if ([v.accessibilityLabel isEqual:@"Save sticker"]) return (UIButton *)v; found = found ?: arrow(v); }
    return found;
}
static int holds(UIView *in) {
    int n = 0;
    for (UIGestureRecognizer *g in in.gestureRecognizers) n += [NSStringFromClass(g.class) isEqual:@"SovStickerHold"];
    for (UIView *v in in.subviews) n += holds(v);
    return n;
}
static AWEURLModel *address(NSString *a) { AWEURLModel *u = [AWEURLModel new]; u.originURLList = a ? @[a] : @[]; return u; }
static AWECommentImageData *photo(NSString *a) { AWECommentImageData *p = [AWECommentImageData new]; p.originUrl = address(a); return p; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    kept = [NSMutableArray array]; names = [NSMutableArray array];
    swap([SovDownload class], @selector(get:extension:part:done:), ^id(id me, NSArray *a, NSString *e, id part, void (^done)(NSArray *)) {
        fetched = a;
        done(answer ? @[[SovereignFiles file:answer as:@"part.image"]] : nil);
        return nil;
    });
    swap([SovereignFiles class], @selector(keep:then:), ^(id me, NSArray<NSURL *> *files, void (^then)(NSString *)) {
        for (NSURL *f in files) { [names addObject:f.lastPathComponent]; [kept addObject:[NSData dataWithContentsOfURL:f] ?: [NSData data]]; }
        then(nil);
    });
    swap([SovereignFiles class], @selector(share:from:), ^(id me, NSArray *things, id from) { shared += (int)things.count; });
    check([SovereignManager on:@"sov_saveButton"], @"on from the start, with the arrow on videos");

    printf("-- a photo in a comment\n");
    TTKCommentListRowActionContext *menu = [TTKCommentListRowActionContext new];
    menu.selectedComment = [AWECommentModel new];
    check(![SovereignPictures savesPhotoOf:menu] && ![SovereignPictures savesPhotoOf:nil] && ![SovereignPictures savesPhotoOf:@"?"], @"a comment without one: TikTok's menu as it is");
    menu.selectedComment.imageList = @[photo(@"https://example.com/a.heic")]; menu.selectedComment.allowDownloadPhoto = @NO;
    check([SovereignPictures savesPhotoOf:menu], @"one photo: Save photo, whatever the server says");
    [menu.selectedComment.imageList[0] setLivePhoto:@{}];
    check([SovereignPictures savesPhotoOf:menu], @"a live one too: its still");
    menu.selectedComment.imageList = @[photo(nil)];
    check(![SovereignPictures savesPhotoOf:menu], @"one that is still being sent has no address, so nothing to save");
    menu.selectedComment.imageList = @[photo(@"https://example.com/a.heic"), photo(nil), photo(@"https://example.com/c.heic")];
    check(![SovereignPictures savesPhotoOf:menu], @"several, held in the list: nobody can tell which");
    menu.isFromPhotoSlide = YES;
    BOOL first = [SovereignPictures savesPhotoOf:menu]; menu.intraPhotoPageIndex = 1; BOOL second = [SovereignPictures savesPhotoOf:menu]; menu.intraPhotoPageIndex = 9;
    check(first && !second && [SovereignPictures savesPhotoOf:menu], @"in the viewer: the one on screen, and never past the last");
    set(@"sov_saveButton", NO); check(![SovereignPictures savesPhotoOf:menu], @"off: TikTok's"); set(@"sov_saveButton", YES);

    printf("-- a photo or video in a chat\n");
    AWEIMMessage *(^sent)(NSInteger) = ^(NSInteger type) { AWEIMMessage *m = [AWEIMMessage new]; m.messageType = type; m.messageState = 3; return m; };
    AWEIMMessage *m = sent(1802);
    check(!m.isAllowedForward && [SovereignPictures maySave:m] && [SovereignPictures maySave:sent(1803)], @"what others sent: yes, though the server says no");
    check(![SovereignPictures asking] && !m.isAllowedForward, @"and only for that one question: forwarding stays as it was");
    m.sendFromMe = YES; check([SovereignPictures maySave:m], @"your own as well"); m.sendFromMe = NO;
    for (NSInteger mark = 1; mark <= 3; mark++) { m.disappearingMessageStatus = mark; check(![SovereignPictures maySave:m], [NSString stringWithFormat:@"meant to be seen once (%ld): no", (long)mark]); }
    m.sendFromMe = YES; check(![SovereignPictures maySave:m], @"not your own one either"); m.sendFromMe = NO; m.disappearingMessageStatus = 0;
    server = YES; m.disappearingMessageStatus = 1; check(![SovereignPictures maySave:m], @"nor where the server lets you save"); server = NO; m.disappearingMessageStatus = 0;
    AWEIMMessageRenamed *later = [AWEIMMessageRenamed new]; later.messageType = 1802; later.messageState = 3; later.isAllowedForward = YES;
    check(![SovereignPictures maySave:later], @"a TikTok where the mark has another name: no, rather than a wrong yes");
    m.unavailable = YES; check(![SovereignPictures maySave:m], @"taken back: no"); m.unavailable = NO;
    m.messageState = 2; BOOL onItsWay = [SovereignPictures maySave:m]; m.messageState = 0; check(!onItsWay && [SovereignPictures maySave:m], @"still being sent: no"); m.messageState = 3;
    check(![SovereignPictures maySave:sent(7)] && ![SovereignPictures maySave:nil] && ![SovereignPictures maySave:@"?"], @"words and anything else: no");

    TTKFeedDetailDMMediaTopRightControlsViewComponent *top = [TTKFeedDetailDMMediaTopRightControlsViewComponent new];
    AWEAwemeModel *aweme = [AWEAwemeModel new]; aweme.requestData = [AWEIMFeedListRequestData new];
    BOOL (^shows)(void) = ^{                                  // TikTok hides both each time, then it is our turn
        top.downloadButton = [UIButton new]; top.shareButton = [UIButton new]; top.downloadButton.hidden = top.shareButton.hidden = YES;
        [SovereignPictures controls:top model:aweme];
        return (BOOL)!top.downloadButton.hidden;
    };
    check(!shows(), @"no message behind it: nothing");
    aweme.requestData.templateMessage = m;
    check(shows() && top.shareButton.hidden, @"TikTok's own download button comes out, its share button does not");
    m.disappearingMessageStatus = 1; check(!shows(), @"seen once: neither"); m.disappearingMessageStatus = 0;
    canvas = YES; check(!shows(), @"an AI picture has a page where it would do nothing"); canvas = NO;
    server = bottom = YES; check(!shows(), @"TikTok has one at the bottom: not a second"); bottom = NO; check(shows(), @"else at the top"); server = NO;
    set(@"sov_saveButton", NO); check(!shows(), @"off: TikTok's"); set(@"sov_saveButton", YES);
    top.downloadButton = nil; [SovereignPictures controls:top model:aweme]; [SovereignPictures controls:nil model:aweme]; [SovereignPictures controls:@"?" model:@"?"]; [SovereignPictures controls:top model:nil];
    check(YES, @"without any of it: no harm");

    printf("-- GIF\n");
    const char *to = getenv("SOV_SHOT");
    NSData *w = webp(), *g = [SovereignPictures gifFrom:w];
    check([delays(g) isEqual:(@[@5, @7, @9])], [NSString stringWithFormat:@"WebP that moves: every frame, with its time %@", [delays(g) componentsJoinedByString:@" "]]);
    if (to) [g writeToFile:[NSString stringWithFormat:@"%s/webp.gif", to] atomically:YES];
    NSData *heic = moving(@"public.heics", kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSDelayTime, 4); g = [SovereignPictures gifFrom:heic];
    // Between writing and reading, ImageIO gives the last frame of these the time of the one before.
    check(!heic || [delays(g) isEqual:(@[@5, @7, @9, @9])], [NSString stringWithFormat:@"HEIC that moves %@", heic ? [delays(g) componentsJoinedByString:@" "] : @"(this Mac cannot make one)"]);
    NSData *png = moving(UTTypePNG.identifier, kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGDelayTime, 4); g = [SovereignPictures gifFrom:png];
    check([delays(g) isEqual:(@[@5, @7, @9, @11])], @"PNG that moves");
    check(dot(g, 0, 32, 8) == 0xFFFFFFFF && dot(g, 0, 32, 24) == 0 && dot(g, 0, 32, 60) == 0, [NSString stringWithFormat:@"soft edges: there or not, and not mixed with black (%08x %08x)", dot(g, 0, 32, 8), dot(g, 0, 32, 24)]);
    check(dot(g, 0, 4, 40) >> 24 > 200 && (dot(g, 0, 4, 40) & 0xFF) == 255 && dot(g, 3, 4, 40) == 0 && dot(g, 3, 28, 40) >> 24 > 200, @"the last picture is wiped before the next");
    if (to) [g writeToFile:[NSString stringWithFormat:@"%s/png.gif", to] atomically:YES];
    NSData *already = moving(UTTypeGIF.identifier, kCGImagePropertyGIFDictionary, kCGImagePropertyGIFDelayTime, 4);
    check([SovereignPictures gifFrom:already] == already, @"a GIF stays the GIF it is");
    NSData *still = UIImagePNGRepresentation(paint(64, 0));
    check(![SovereignPictures gifFrom:still] && ![SovereignPictures gifFrom:UIImageJPEGRepresentation(paint(64, 0), 1)] && ![SovereignPictures gifFrom:nil] && ![SovereignPictures gifFrom:[@"<html>" dataUsingEncoding:4]], @"nothing that stands still becomes one");
    NSMutableArray *f = [NSMutableArray array];
    for (int i = 0; i < 3; i++) { BDAnimateImageFrame *one = [BDAnimateImageFrame new]; one.image = paint(64, i * 8); one.delay = i ? 0.001 : 0; [f addObject:one]; }
    NSData *odd = [@"a HEIC only TikTok can read" dataUsingEncoding:4];
    theirFrames = f; g = [SovereignPictures gifFrom:odd]; theirFrames = nil;
    check([delays(g) isEqual:(@[@10, @2, @2])], @"what iOS cannot read, TikTok's reader does; no time is a tenth, and none is under two hundredths");

    NSString *(^file)(NSData *, UIImage *) = ^(NSData *d, UIImage *shown) { return [SovereignPictures fileFrom:d or:shown].lastPathComponent; };
    check([file(w, nil) isEqual:@"TikTok sticker.gif"] && [file(still, nil) isEqual:@"TikTok sticker.png"] && [file(UIImageJPEGRepresentation(paint(64, 0), 1), nil) isEqual:@"TikTok sticker.jpg"], @"a name a person would give it");
    NSURL *a = [SovereignPictures fileFrom:still or:nil], *b = [SovereignPictures fileFrom:still or:nil];
    check([[NSData dataWithContentsOfURL:a] isEqual:still] && ![a isEqual:b] && [b checkResourceIsReachableAndReturnError:nil], @"a still PNG byte for byte, and two at once are two files");
    NSData *stillHeic = UIImageHEICRepresentation(paint(64, 0));
    check(!stillHeic || [file(stillHeic, nil) isEqual:@"TikTok sticker.png"], @"another format becomes PNG");
    check([file(odd, paint(64, 0)) isEqual:@"TikTok sticker.png"] && [file(nil, paint(64, 0)) isEqual:@"TikTok sticker.png"] && ![SovereignPictures fileFrom:nil or:nil] && ![SovereignPictures fileFrom:odd or:nil], @"nothing usable came: the one on screen, or nothing");

    printf("-- the panel of a sticker\n");
    UIView *window = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 500)];
    TTKCommentStickerPreviewPanelController *panel = [TTKCommentStickerPreviewPanelController new];
    UIView *page = panel.view; page.frame = window.bounds;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:page.bounds]; [page addSubview:scroll];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(100, 230, 190, 20)]; title.text = @"Noodle"; title.textColor = [UIColor colorWithRed:.1 green:.2 blue:.3 alpha:1]; [scroll addSubview:title];
    BDImageView *sticker = [[BDImageView alloc] initWithFrame:CGRectMake(115, 60, 160, 160)];
    UICollectionViewCell *similar = [[UICollectionViewCell alloc] initWithFrame:CGRectMake(0, 280, 200, 200)];
    BDImageView *other = [[BDImageView alloc] initWithFrame:similar.bounds]; [similar.contentView addSubview:other]; [scroll addSubview:similar];
    [window addSubview:page];
    void (^lay)(UIView *) = ^(UIView *v) { [v setNeedsLayout]; [v layoutIfNeeded]; };
    lay(page); check(!arrow(page) && !holds(page), @"no sticker yet, only similar ones: nothing");
    [scroll addSubview:sticker]; for (int i = 0; i < 5; i++) lay(page);
    UIButton *save = arrow(page); CGRect at = [save convertRect:save.bounds toView:page];
    int n = 0; for (UIView *v in scroll.subviews) n += [v.accessibilityLabel isEqual:@"Save sticker"];
    check(n == 1 && holds(page) == 1 && !save.hidden, @"one arrow and one hold after many layouts");
    check(CGRectEqualToRect(at, CGRectMake(338, 176, 44, 44)), [NSString stringWithFormat:@"beside the sticker, at the bottom of it %@", NSStringFromCGRect(at)]);
    check([save.tintColor isEqual:title.textColor], @"in the color of the words there, so it can be read on light and dark");
    UIButton *remix = [[UIButton alloc] initWithFrame:CGRectMake(300, 170, 80, 36)]; [scroll addSubview:remix]; lay(page);
    at = [save convertRect:save.bounds toView:page]; check(!CGRectIntersectsRect(at, remix.frame) && !save.hidden && CGRectGetMaxY(at) <= 170, @"a button of TikTok's there: above it");
    [remix removeFromSuperview];
    scroll.contentSize = CGSizeMake(390, 900); scroll.contentOffset = CGPointMake(0, 50); lay(page);
    check(CGRectGetMaxY([save convertRect:save.bounds toView:page]) == 170, @"scrolls along with it"); scroll.contentOffset = CGPointZero;
    BDImageView *next = [[BDImageView alloc] initWithFrame:sticker.frame]; [sticker removeFromSuperview]; [scroll addSubview:next]; lay(page);
    check(arrow(page) && arrow(page) != save && holds(page) == 1, @"another picture in its place: the arrow is that one's"); sticker = next;
    set(@"sov_saveButton", NO); lay(page); UIGestureRecognizer *hold = nil; for (UIGestureRecognizer *r in scroll.gestureRecognizers) if ([NSStringFromClass(r.class) isEqual:@"SovStickerHold"]) hold = r;
    check(!arrow(page) && hold && ![hold.delegate gestureRecognizerShouldBegin:hold], @"off: no arrow, and holding does nothing"); set(@"sov_saveButton", YES); lay(page);

    printf("-- saving one\n");
    BDImage *shown = [[BDImage alloc] initWithCGImage:paint(24, 0).CGImage]; shown.animatedImageData = w; sticker.image = shown; sticker.bd_imageURL = [NSURL URLWithString:@"https://example.com/s.awebp"];
    void (^tap)(UIViewController *) = ^(UIViewController *p) { fetched = nil; NSUInteger had = kept.count + shared; [arrow(p.view) sendActionsForControlEvents:UIControlEventTouchUpInside]; for (int i = 0; i < 100 && kept.count + shared == had; i++) pump(0.02); pump(0.02); };
    tap(panel);
    check(kept.count == 1 && [names[0] isEqual:@"TikTok sticker.gif"] && delays(kept[0]).count == 3 && !fetched, @"one that moves: a GIF, from the bytes TikTok has already");
    shown.animatedImageData = nil; answer = w; tap(panel);
    check(kept.count == 2 && delays(kept[1]).count == 3 && [fetched isEqual:@[sticker.bd_imageURL]], @"no bytes: from the address the picture came from, and no other");
    answer = nil; tap(panel);
    check(kept.count == 3 && [names[2] isEqual:@"TikTok sticker.png"], @"not to be had: the one on screen");
    sticker.bd_imageURL = [NSURL URLWithString:@"file:///etc/hosts"]; tap(panel); check(kept.count == 4 && !fetched, @"an address that is none is left alone"); sticker.bd_imageURL = nil;
    sticker.image = nil; NSUInteger had = kept.count; [SovereignPictures saveStickerIn:panel]; pump(0.3);
    NSString *said = nil; for (UIView *v in page.subviews) if ([v isKindOfClass:[SovHUD class]]) said = ((SovHUD *)v).text;
    check(kept.count == had && [said hasPrefix:@"Couldn"], [NSString stringWithFormat:@"nothing there: nothing saved, and it says so: %@", said]);
    sticker.image = shown; shown.animatedImageData = w;
    [SovereignPictures saveStickerIn:panel]; [SovereignPictures saveStickerIn:panel]; pump(0.5); check(kept.count == had + 1, @"two quick taps save one");
    set(@"sov_saveToShare", YES); tap(panel); check(shared == 1 && kept.count == had + 1, @"Share instead of saving: the share sheet"); set(@"sov_saveToShare", NO);
    [SovereignPictures saveStickerIn:nil]; [SovereignPictures stickerPanel:nil]; [SovereignPictures stickerPanel:[UIViewController new]];

    AWEIMStickerPreviewPanelViewController *old = [AWEIMStickerPreviewPanelViewController new];
    old.view.frame = window.bounds; [window addSubview:old.view]; lay(old.view); check(!arrow(old.view), @"the older panel, still empty");
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(100, 40, 190, 190)]; [old.view addSubview:box];
    old.stickerPreviewImageView = [[BDImageView alloc] initWithFrame:CGRectMake(15, 15, 60, 60)]; [box addSubview:old.stickerPreviewImageView];
    BDImageView *mix = [[BDImageView alloc] initWithFrame:CGRectMake(0, 300, 200, 150)]; [old.view addSubview:mix]; lay(old.view);
    old.stickerPreviewImageView.image = paint(64, 0); old.stickerUrl = [NSURL URLWithString:@"https://example.com/old.webp"]; answer = w; had = kept.count;
    check(arrow(old.view) && CGRectGetMaxY(arrow(old.view).frame) == 115 && box.gestureRecognizers.count == 1, @"it says which picture is the sticker, however small");
    tap(old); check(kept.count == had + 1 && delays(kept.lastObject).count == 3 && [fetched isEqual:@[old.stickerUrl]], @"and where it is");

    printf("-- settings\n");
    for (NSString *words in @[@"save sticker", @"save comment photo", @"gif", @"dm photo", @"picture message", @"save received"]) {
        BOOL found = NO;
        for (NSDictionary *group in [SovHomeCatalog search:words]) for (NSDictionary *r in group[@"rows"]) found |= [r[@"key"] isEqual:@"sov_saveButton"];
        check(found, [NSString stringWithFormat:@"\"%@\" finds the switch", words]);
    }
    printf("%s\n", failed ? "FAILED" : "all good");
    return failed ? 1 : 0;
} }
