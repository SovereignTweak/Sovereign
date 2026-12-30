#import "SovereignPictures.h"
#import "SovereignCore.h"
#import "SovereignFiles.h"
#import "SovereignHUD.h"
#import "SovereignManager.h"
#import "SovereignSave.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/message.h>
#import <objc/runtime.h>

static const CGFloat kSide = 44, kSmallest = 72;      // our arrow; and a sticker is never drawn smaller in its panel
static const char kArrow = 0;

@interface SovStickerArrow : UIButton
@property (nonatomic, weak) UIImageView *picture;
@end
@implementation SovStickerArrow @end

@interface SovStickerHold : UILongPressGestureRecognizer
@property (nonatomic, weak) UIViewController *panel;
@end
@implementation SovStickerHold @end

@interface SovereignPictures () <UIGestureRecognizerDelegate>
@end

@implementation SovereignPictures

static BOOL sovSaves(void) { return [SovereignManager on:@"sov_saveButton"]; }

#pragma mark - Comments

+ (BOOL)savesPhotoOf:(id)context {
    NSArray *photos = sovSaves() ? sovValue(sovValue(context, @"selectedComment"), @"imageList") : nil;
    if (![photos isKindOfClass:[NSArray class]] || !photos.count) return NO;
    // In the list nobody can tell which of several is meant. The viewer knows its page.
    BOOL viewer = sovBool(context, @"isFromPhotoSlide");
    if (photos.count > 1 && !viewer) return NO;
    NSInteger page = viewer ? MIN(MAX(sovInteger(context, @"intraPhotoPageIndex"), 0), (NSInteger)photos.count - 1) : 0;
    // A photo that is still on its way up has no address.
    return [SovereignSave bestURL:sovValue(photos[page], @"originUrl")] != nil;
}

#pragma mark - Messages

static _Thread_local BOOL sovAsking;
+ (BOOL)asking { return sovAsking; }

+ (BOOL)maySave:(id)message {
    if (!message || !sovSaves()) return NO;
    // Both have to be there and say no. A name that has changed must not open what was meant to vanish.
    NSNumber *vanishes = sovValue(message, @"isDisappearingMessage"), *views = sovValue(message, @"disappearingMessageStatus");
    if (![vanishes isKindOfClass:[NSNumber class]] || vanishes.boolValue || ![views isKindOfClass:[NSNumber class]] || views.integerValue) return NO;
    NSInteger type = sovInteger(message, @"messageType"), state = sovInteger(message, @"messageState");
    if ((type != 1802 && type != 1803) || (state && state != 3)) return NO;      // a photo or a video, and not on its way or failed
    // Taken back, no longer there, a photo you have to answer first: TikTok knows, if it is asked
    // the way it asks where its server has switched saving on.
    sovAsking = YES;
    BOOL may = sovBool(message, @"isAllowedForward");
    sovAsking = NO;
    return may;
}

static BOOL sovAnswers(id thing, NSString *question, id about) {
    SEL s = NSSelectorFromString(question);
    return [thing respondsToSelector:s] && ((BOOL (*)(id, SEL, id))objc_msgSend)(thing, s, about);
}

+ (void)controls:(id)component model:(id)aweme {
    if (![self maySave:sovValue(sovValue(aweme, @"requestData"), @"templateMessage")]) return;
    // A picture made with AI has a page of its own, and the button would do nothing there.
    if (sovAnswers(NSClassFromString(@"AWEIMCanvasPictureFeedDetailEligibility"), @"shouldUseCanvasAIPictureDetailForAweme:", aweme)) return;
    // With these two TikTok has its own at the bottom.
    Class all = NSClassFromString(@"ABTestCodeGen");
    SEL chat = NSSelectorFromString(@"TikTokIMImpl");
    id flags = [all respondsToSelector:chat] ? ((id (*)(id, SEL))objc_msgSend)(all, chat) : nil;
    if (flags && sovBool(flags, @"imEnableDownloadForwardReceivedMedia") && sovBool(flags, @"imOptimizePreviewPageUI")) return;
    UIView *button = sovValue(component, @"downloadButton");
    if ([button isKindOfClass:[UIView class]]) button.hidden = NO;
}

#pragma mark - Stickers: where

+ (instancetype)shared {
    static SovereignPictures *me; static dispatch_once_t once;
    dispatch_once(&once, ^{ me = [self new]; });
    return me;
}

// The largest picture. Similar stickers and sets are in lists, and those are left out.
static void sovLargest(UIView *in, UIImageView **best) {
    for (UIView *v in in.subviews) {
        if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:[UICollectionViewCell class]] || [v isKindOfClass:[UITableViewCell class]] || [v isKindOfClass:[UIControl class]]) continue;
        CGSize s = v.bounds.size;
        if ([v isKindOfClass:[UIImageView class]] && MIN(s.width, s.height) >= kSmallest && s.width * s.height > (*best).bounds.size.width * (*best).bounds.size.height) *best = (UIImageView *)v;
        sovLargest(v, best);
    }
}
static UIImageView *sovSticker(UIViewController *panel) {
    UIView *page = panel.viewIfLoaded;
    UIImageView *v = [panel respondsToSelector:NSSelectorFromString(@"stickerPreviewImageView")] ? sovValue(panel, @"stickerPreviewImageView") : nil;
    if (![v isKindOfClass:[UIImageView class]] || ![v isDescendantOfView:page]) { v = nil; if (page) sovLargest(page, &v); }
    return v;
}
// TikTok has a light and a dark look of its own, so ours goes by the words in the panel.
static UIColor *sovInk(UIView *in) {
    for (UIView *v in in.subviews) {
        if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:[UIControl class]]) continue;
        UIColor *c = [v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length ? [(UILabel *)v textColor] : sovInk(v);
        if (c) return c;
    }
    return nil;
}

+ (void)stickerPanel:(UIViewController *)panel {
    static BOOL placing;                                      // laying out asks for this again
    UIView *page = panel.viewIfLoaded;
    if (!page || placing) return;
    SovStickerArrow *arrow = objc_getAssociatedObject(panel, &kArrow);
    UIImageView *picture = sovSaves() ? sovSticker(panel) : nil;
    // It moves with the picture when the panel is scrolled.
    UIView *host = page;
    for (UIView *v = picture.superview; v && v != page; v = v.superview) if ([v isKindOfClass:[UIScrollView class]]) { host = v; break; }
    if (arrow && (!picture || arrow.picture != picture || arrow.superview != host)) {
        [arrow removeFromSuperview];
        objc_setAssociatedObject(panel, &kArrow, arrow = nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!picture) return;
    [self holdOn:picture in:panel];
    if (!arrow) {
        arrow = [SovStickerArrow buttonWithType:UIButtonTypeSystem];
        arrow.picture = picture;
        arrow.accessibilityLabel = @"Save sticker";
        arrow.translatesAutoresizingMaskIntoConstraints = NO;
        [arrow setImage:[UIImage systemImageNamed:@"arrow.down"] forState:UIControlStateNormal];
        __weak UIViewController *weak = panel;
        [arrow addAction:[UIAction actionWithHandler:^(UIAction *a) { [SovereignPictures saveStickerIn:weak]; }] forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:arrow];
        [NSLayoutConstraint activateConstraints:@[
            [arrow.trailingAnchor constraintEqualToAnchor:page.safeAreaLayoutGuide.trailingAnchor constant:-8], [arrow.bottomAnchor constraintEqualToAnchor:picture.bottomAnchor],
            [arrow.widthAnchor constraintEqualToConstant:kSide], [arrow.heightAnchor constraintEqualToConstant:kSide],
        ]];
        objc_setAssociatedObject(panel, &kArrow, arrow, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIColor *ink = sovInk(page) ?: UIColor.labelColor;
    if (![arrow.tintColor isEqual:ink]) arrow.tintColor = ink;
    placing = YES;
    arrow.transform = CGAffineTransformIdentity;
    [page layoutIfNeeded];
    placing = NO;
    // Beside the picture, from the bottom up, and never on a button of TikTok's.
    NSArray<NSValue *> *theirs = [SovereignSave buttonsOn:page but:arrow];
    CGRect at = [arrow convertRect:arrow.bounds toView:page];
    CGFloat from = at.origin.y;
    for (BOOL moved = YES; moved;) {
        moved = NO;
        for (NSValue *v in theirs) {
            if (!CGRectIntersectsRect(at, v.CGRectValue)) continue;
            at.origin.y = CGRectGetMinY(v.CGRectValue) - kSide - 2;
            moved = YES;
        }
    }
    arrow.hidden = CGRectGetMinY(at) < CGRectGetMinY([picture convertRect:picture.bounds toView:page]) - kSide;
    arrow.transform = CGAffineTransformMakeTranslation(0, at.origin.y - from);
}

#pragma mark - Stickers: touch and hold

// A picture takes no touches itself, so what it lies on does.
+ (void)holdOn:(UIImageView *)picture in:(UIViewController *)panel {
    UIView *on = picture.userInteractionEnabled ? picture : picture.superview;
    for (UIGestureRecognizer *g in on.gestureRecognizers) if ([g isKindOfClass:[SovStickerHold class]]) return;
    SovStickerHold *hold = [[SovStickerHold alloc] initWithTarget:self.shared action:@selector(p_held:)];
    hold.panel = panel;
    hold.delegate = self.shared;
    [on addGestureRecognizer:hold];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)hold {
    UIImageView *picture = sovSaves() ? sovSticker(((SovStickerHold *)hold).panel) : nil;
    return picture && CGRectContainsPoint(picture.bounds, [hold locationInView:picture]);
}
- (void)p_held:(SovStickerHold *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [SovereignPictures saveStickerIn:hold.panel];
}

#pragma mark - Stickers: what

+ (void)saveStickerIn:(UIViewController *)panel {
    static BOOL busy;
    UIImageView *view = sovSticker(panel);
    UIView *in = panel.viewIfLoaded.window ?: panel.viewIfLoaded;
    if (!view || busy) return;
    busy = YES;
    SovHUD *hud = [SovHUD in:in text:@"Saving"];
    UIImage *shown = view.image;
    // TikTok keeps the bytes of a sticker that moves. Else its address: the panel's, or where the picture came from.
    NSData *bytes = [shown respondsToSelector:NSSelectorFromString(@"animatedImageData")] ? sovValue(shown, @"animatedImageData") : nil;
    if (![bytes isKindOfClass:[NSData class]] || !bytes.length) bytes = nil;
    id address = [panel respondsToSelector:NSSelectorFromString(@"stickerUrl")] ? sovValue(panel, @"stickerUrl") : nil;
    if (!address && [view respondsToSelector:NSSelectorFromString(@"bd_imageURL")]) address = sovValue(view, @"bd_imageURL");
    if ([address isKindOfClass:[NSString class]]) address = [NSURL URLWithString:address];
    if (![address isKindOfClass:[NSURL class]] || ![[address scheme] hasPrefix:@"http"]) address = nil;

    void (^end)(NSString *) = ^(NSString *text) { busy = NO; hud.text = text; [hud goAfter:text ? 1.4 : 0]; };
    void (^keep)(NSData *) = ^(NSData *data) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{     // a long one takes a second
            NSURL *file = [self fileFrom:data or:shown];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!file) { end(@"Couldn\u2019t get the sticker"); return; }
                if ([SovereignManager on:@"sov_saveToShare"]) { end(nil); [SovereignFiles share:@[file] from:[SovereignSave top]]; return; }
                [SovereignFiles keep:@[file] then:^(NSString *problem) { end(problem ?: @"Saved to Photos"); }];
            });
        });
    };
    if (bytes || !address) { keep(bytes); return; }
    [SovDownload get:@[address] extension:@"image" part:nil done:^(NSArray<NSURL *> *files) {
        NSURL *file = files.firstObject;
        NSData *data = file ? [NSData dataWithContentsOfURL:file] : nil;
        if (file) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        keep(data);
    }];
}

// Of one frame, in seconds. Below 0: this kind does not move.
static double sovDelay(NSDictionary *about) {
    NSDictionary *names = @{
        (id)kCGImagePropertyWebPDictionary: @[(id)kCGImagePropertyWebPUnclampedDelayTime, (id)kCGImagePropertyWebPDelayTime],
        (id)kCGImagePropertyHEICSDictionary: @[(id)kCGImagePropertyHEICSUnclampedDelayTime, (id)kCGImagePropertyHEICSDelayTime],
        (id)kCGImagePropertyGIFDictionary: @[(id)kCGImagePropertyGIFUnclampedDelayTime, (id)kCGImagePropertyGIFDelayTime],
        (id)kCGImagePropertyPNGDictionary: @[(id)kCGImagePropertyAPNGUnclampedDelayTime, (id)kCGImagePropertyAPNGDelayTime],
    };
    for (id kind in names) for (id name in names[kind]) {
        NSNumber *n = about[kind][name];
        if ([n isKindOfClass:[NSNumber class]]) return MAX(n.doubleValue, 0);
    }
    return -1;
}

// In a GIF a dot is there or it is not. ImageIO would mix soft edges with black, and that is
// a dark rim on anything bright.
static CGImageRef sovHard(CGImageRef from) CF_RETURNS_RETAINED {
    size_t w = CGImageGetWidth(from), h = CGImageGetHeight(from);
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    if (!c) return NULL;
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), from);
    uint8_t *dot = CGBitmapContextGetData(c);
    for (size_t i = 0; i < w * h; i++, dot += 4) {
        unsigned a = dot[3];
        if (a == 255) continue;
        for (int k = 0; k < 3; k++) dot[k] = a < 128 ? 0 : MIN(dot[k] * 255 / a, 255);
        dot[3] = a < 128 ? 0 : 255;
    }
    CGImageRef out = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return out;
}

static NSData *sovGIF(size_t count, CGImageRef (^frame)(size_t i, double *seconds)) {
    NSMutableData *to = [NSMutableData data];
    CGImageDestinationRef gif = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)to, (__bridge CFStringRef)UTTypeGIF.identifier, count, NULL);
    if (!gif) return nil;
    CGImageDestinationSetProperties(gif, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFLoopCount: @0}});    // for ever
    BOOL all = YES;
    for (size_t i = 0; i < count && all; i++) @autoreleasepool {
        double seconds = 0;
        CGImageRef one = frame(i, &seconds), hard = one ? sovHard(one) : NULL;
        // Less than two hundredths, and whoever shows it takes ten.
        NSNumber *time = @(seconds > 0 ? MAX(seconds, 0.02) : 0.1);
        if (hard) CGImageDestinationAddImage(gif, hard, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFUnclampedDelayTime: time, (id)kCGImagePropertyGIFDelayTime: time}});
        all = hard != NULL;
        CGImageRelease(hard); CGImageRelease(one);
    }
    all = all && CGImageDestinationFinalize(gif);
    CFRelease(gif);
    return all ? to : nil;
}

// TikTok's stickers come as WebP, sometimes as HEIC or GIF. iOS reads all three.
+ (NSData *)gifFrom:(NSData *)data {
    if (![data isKindOfClass:[NSData class]] || !data.length) return nil;
    CGImageSourceRef from = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    size_t count = from ? CGImageSourceGetCount(from) : 0;
    double (^delay)(size_t) = ^(size_t i) { return sovDelay(CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(from, i, NULL))); };
    NSData *gif = nil;
    if (count > 1 && delay(0) >= 0) {
        gif = [UTTypeGIF.identifier isEqual:(__bridge NSString *)CGImageSourceGetType(from)] ? data :
            sovGIF(count, ^CGImageRef(size_t i, double *seconds) { *seconds = delay(i); return CGImageSourceCreateImageAtIndex(from, i, NULL); });
    }
    if (from) CFRelease(from);
    if (gif || count > 0) return gif;
    // A HEIC that iOS cannot read: TikTok has a reader of its own. Not the one on screen, which is playing.
    Class theirs = NSClassFromString(@"BDImage");
    SEL frameAt = NSSelectorFromString(@"frameAtIndex:");
    UIImage *image = [theirs respondsToSelector:@selector(imageWithData:)] ? [theirs imageWithData:data] : nil;
    NSInteger frames = [image respondsToSelector:frameAt] ? sovInteger(image, @"frameCount") : 0;
    return frames < 2 ? nil : sovGIF(frames, ^CGImageRef(size_t i, double *seconds) {
        id one = ((id (*)(id, SEL, NSInteger))objc_msgSend)(image, frameAt, i);
        UIImage *drawn = sovValue(one, @"image");
        *seconds = [sovValue(one, @"delay") doubleValue];
        return [drawn isKindOfClass:[UIImage class]] ? CGImageRetain(drawn.CGImage) : NULL;
    });
}

+ (NSURL *)fileFrom:(NSData *)data or:(UIImage *)shown {
    NSData *gif = [self gifFrom:data];
    if (gif) return [SovereignFiles file:gif as:@"TikTok sticker.gif"];
    const uint8_t *b = data.bytes;
    NSString *kind = data.length < 4 ? nil : b[0] == 0xFF && b[1] == 0xD8 ? @"jpg" : b[0] == 0x89 && b[1] == 'P' ? @"png" : nil;
    if (!kind || ![UIImage imageWithData:data]) {             // PNG loses nothing, and keeps what is see-through
        Class theirs = NSClassFromString(@"BDImage");
        UIImage *image = !data.length ? nil : [UIImage imageWithData:data] ?: [theirs respondsToSelector:@selector(imageWithData:)] ? [theirs imageWithData:data] : nil;
        image = image ?: shown;
        data = image ? UIImagePNGRepresentation(image) : nil;
        kind = @"png";
    }
    return [SovereignFiles file:data as:[@"TikTok sticker." stringByAppendingString:kind]];
}
@end
