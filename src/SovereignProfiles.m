#import "SovereignProfiles.h"
#import "SovereignCore.h"
#import "SovereignFiles.h"
#import "SovereignHUD.h"
#import "SovereignManager.h"
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>

static NSString *const kLikes = @"sov_thumbLikes", *const kDates = @"sov_thumbDates", *const kMany = @"sov_howManyVideos";
static NSString *const kPicture = @"sov_savePictures", *const kBio = @"sov_copyBios", *const kLongBio = @"sov_longBio";
static NSString *const kLongComment = @"sov_longComments", *const kHandle = @"sov_handles", *const kFlag = @"sov_postedFlag";
static NSString *const kHold = @"sov_hold_picture";
static const NSInteger kFlagTag = 666;                // the tests look for it

static const char kThumb = 0, kSpoken = 0, kOver = 0;
static BOOL sovOn(NSString *key) { return [SovereignManager on:key]; }
// The size of TikTok's own words, which follows the text size set in TikTok.
static CGFloat sovSizeOf(id label, CGFloat otherwise) {
    UIFont *font = sovValue(label, @"font");
    return [font isKindOfClass:[UIFont class]] ? font.pointSize : otherwise;
}

#pragma mark - Words

// iOS has the short numbers of every language, but Objective-C cannot ask for them. The library
// underneath can: 14 is UNUM_DECIMAL_COMPACT_SHORT in unicode/unum.h.
static NSString *sovCompact(long long n, NSString *locale) {
    static void *(*make)(int, const UniChar *, int32_t, const char *, void *, int *);
    static int32_t (*write)(const void *, int64_t, UniChar *, int32_t, void *, int *);
    static NSMutableDictionary<NSString *, NSValue *> *made;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *icu = dlopen("/usr/lib/libicucore.A.dylib", RTLD_LAZY);
        if (icu) { make = dlsym(icu, "unum_open"); write = dlsym(icu, "unum_formatInt64"); }
        made = [NSMutableDictionary dictionary];
    });
    if (!make || !write) return nil;
    int bad = 0;
    void *format = made[locale].pointerValue;
    if (!format) {
        format = make(14, NULL, 0, locale.UTF8String, NULL, &bad);
        if (!format || bad > 0) return nil;
        made[locale] = [NSValue valueWithPointer:format];
    }
    UniChar text[64];
    int32_t length = write(format, n, text, 64, NULL, &bad);
    return bad > 0 || length <= 0 || length > 64 ? nil : [NSString stringWithCharacters:text length:length];
}

static NSString *sovPlain(double n, NSInteger digits, NSLocale *locale) {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.locale = locale; f.numberStyle = NSNumberFormatterDecimalStyle; f.maximumFractionDigits = digits;
    return [f stringFromNumber:@(n)];
}

NSString *SovShortCount(long long n, NSLocale *locale) {
    locale = locale ?: NSLocale.currentLocale;
    n = MAX(n, 0);
    NSString *text = sovCompact(n, locale.localeIdentifier);
    if (text) return text;
    if (n < 1000) return sovPlain(n, 0, locale);
    NSArray *units = @[@"K", @"M", @"B"];
    double v = n / 1000.0; NSUInteger u = 0;
    while (v >= 999.5 && u < 2) { v /= 1000; u++; }
    return [sovPlain(v, v < 9.95 ? 1 : 0, locale) stringByAppendingString:units[u]];
}

static NSString *sovDay(NSDate *date, NSDateFormatterStyle style, NSLocale *locale) {
    static NSDateFormatter *f; static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.timeStyle = NSDateFormatterNoStyle; });
    f.locale = locale ?: NSLocale.currentLocale; f.dateStyle = style;
    return [f stringFromDate:date];
}
NSString *SovShortDate(NSDate *date, NSLocale *locale) { return date ? sovDay(date, NSDateFormatterShortStyle, locale) : nil; }

NSString *SovFlag(NSString *region) {
    if (![region isKindOfClass:[NSString class]]) return nil;
    static NSSet *countries; static dispatch_once_t once;
    dispatch_once(&once, ^{ countries = [NSSet setWithArray:NSLocale.ISOCountryCodes]; });
    region = region.uppercaseString;
    // Two letters that are no country would come out as two letters in boxes.
    if (region.length != 2 || ![countries containsObject:region]) return nil;
    uint32_t c[2] = { 0x1F1E6 + [region characterAtIndex:0] - 'A', 0x1F1E6 + [region characterAtIndex:1] - 'A' };
    return [[NSString alloc] initWithBytes:c length:8 encoding:NSUTF32LittleEndianStringEncoding];
}

#pragma mark - Where the number of videos goes

// Lies over the whole top of a profile, lets every touch through, and holds one label. It is
// laid out whenever the top changes its size, and looks for a free place again then.
@interface SovVideosOver : UIView
@property (nonatomic, readonly) UILabel *label;
- (void)place;
@property (nonatomic, readonly) UILabel *fourth;        // or one more number in the row: Following, Followers, Likes, Videos
@property (nonatomic) NSInteger count;
@end

static BOOL sovShows(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text.length > 0;
    if ([v isKindOfClass:[UIImageView class]]) return ((UIImageView *)v).image != nil;
    if ([v isKindOfClass:[UIControl class]]) return YES;
    if (v.subviews.count) return NO;                                    // what is in it is asked
    return v.layer.contents || v.layer.sublayers.count || (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01);
}
static void sovEach(UIView *view, void (^found)(UIView *)) {
    for (UIView *v in view.subviews) {
        if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:[SovVideosOver class]]) continue;
        found(v);
        sovEach(v, found);
    }
}

@implementation SovVideosOver { BOOL _soon; }
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.userInteractionEnabled = NO;
    _label = [UILabel new];
    // The gap under the picture is 16 points, so it grows only a little.
    _label.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2] scaledFontForFont:[UIFont systemFontOfSize:11] maximumPointSize:12.5];
    _label.hidden = YES;
    [self addSubview:_label];
    _fourth = [UILabel new];
    _fourth.numberOfLines = 2;
    _fourth.hidden = YES;
    [self addSubview:_fourth];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_soon) return;
    _soon = YES;                                                        // the others are not where they will be yet
    dispatch_async(dispatch_get_main_queue(), ^{ self->_soon = NO; [self place]; });
}
- (void)place {
    UIView *root = self.superview;
    __block UIView *part = nil, *picture = nil; __block UIColor *color = nil;
    Class avatar = NSClassFromString(@"TTKProfileAvatarSectionView");
    NSMutableArray *taken = [NSMutableArray array], *stats = [NSMutableArray array];
    __block UILabel *number = nil, *word = nil;
    sovEach(root, ^(UIView *v) {
        if (avatar && [v isKindOfClass:avatar]) part = v;
        if (sovShows(v)) [taken addObject:[NSValue valueWithCGRect:[v convertRect:v.bounds toView:self]]];
        // Following, Followers, Likes: a number over a word each.
        NSArray *two = v.class == [UIStackView class] ? [(UIStackView *)v arrangedSubviews] : nil;
        if (two.count == 2 && [two[0] isKindOfClass:[UILabel class]] && [two[1] isKindOfClass:[UILabel class]] && CGRectGetMinY([two[1] frame]) > CGRectGetMinY([two[0] frame])) {
            [stats addObject:[NSValue valueWithCGRect:[v convertRect:v.bounds toView:self]]];
            number = two[0]; word = two[1];
        }
        // The words under the other numbers ("Followers"): right on a dark page and over a picture too.
        if (!color && v.class == [UILabel class] && [(UILabel *)v text].length) color = [(UILabel *)v textColor];
    });
    sovEach(part, ^(UIView *v) {
        if ([v isKindOfClass:[UIImageView class]] && v.bounds.size.width > picture.bounds.size.width) picture = v;
    });
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    if (number && self.count > 0) {
        NSString *n = self.count < 10000 ? sovPlain(self.count, 0, NSLocale.currentLocale) : SovShortCount(self.count, nil);
        NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:[n stringByAppendingString:@"\n"] attributes:@{NSFontAttributeName: number.font, NSForegroundColorAttributeName: number.textColor ?: UIColor.labelColor}];
        [t appendAttributedString:[[NSAttributedString alloc] initWithString:self.count == 1 ? @"Video" : @"Videos" attributes:@{NSFontAttributeName: word.font, NSForegroundColorAttributeName: word.textColor ?: UIColor.secondaryLabelColor}]];
        _fourth.attributedText = t;
        CGSize s = [_fourth sizeThatFits:CGSizeMake(200, 80)];
        CGRect column = [SovereignProfiles columnFor:CGSizeMake(ceil(s.width), ceil(s.height)) after:stats in:self.bounds taken:taken rightToLeft:rtl];
        _fourth.hidden = CGRectIsNull(column);
        if (!CGRectIsNull(column)) { _fourth.frame = column; _label.hidden = YES; return; }
    }
    _fourth.hidden = YES;
    _label.textColor = color ?: UIColor.secondaryLabelColor;
    CGSize size = [_label sizeThatFits:CGSizeMake(200, 40)];
    CGRect at = !picture || !_label.text.length ? CGRectNull : [SovereignProfiles placeFor:CGSizeMake(ceil(size.width), ceil(size.height)) picture:[picture convertRect:picture.bounds toView:self]
        in:self.bounds taken:taken rightToLeft:rtl];
    _label.hidden = CGRectIsNull(at);
    if (!CGRectIsNull(at)) _label.frame = at;
}
@end

#pragma mark -

@interface SovereignProfiles () <UIGestureRecognizerDelegate>
@end

@implementation SovereignProfiles

static NSHashTable *sovDrawn(void) {
    static NSHashTable *all; static dispatch_once_t once;
    dispatch_once(&once, ^{ all = [NSHashTable weakObjectsHashTable]; });
    return all;
}

+ (instancetype)shared {
    static SovereignProfiles *me; static dispatch_once_t once;
    dispatch_once(&once, ^{ me = [self new]; });
    return me;
}

static unsigned sovSwitches(void) {
    unsigned all = 0, bit = 1;
    for (NSString *k in @[kLikes, kDates, kMany, kHandle, kFlag]) { if (sovOn(k)) all |= bit; bit <<= 1; }
    return all;
}

// TikTok writes its own settings all the time, from any thread; only a change of ours is looked into.
+ (void)install {
    static _Atomic unsigned was; static dispatch_once_t once;
    dispatch_once(&once, ^{
        atomic_store(&was, sovSwitches());
        [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            unsigned now = sovSwitches();
            if (atomic_exchange(&was, now) != now) dispatch_async(dispatch_get_main_queue(), ^{ [self again]; });
        }];
    });
}

+ (void)again {
    SEL name = NSSelectorFromString(@"updateAuthorLabel");
    for (id thing in sovDrawn().allObjects) {
        if ([thing isKindOfClass:[UICollectionViewCell class]]) [self draw:thing model:sovValue(thing, @"model")];
        else if ([thing respondsToSelector:name]) { ((void (*)(id, SEL))objc_msgSend)(thing, name); [self flagOn:thing]; }
        else [self header:thing];
    }
}

#pragma mark - Thumbnails

+ (void)thumb:(UICollectionViewCell *)cell model:(id)model {
    [sovDrawn() addObject:cell];
    // TikTok has just written its own sentence for VoiceOver; ours is put behind it.
    objc_setAssociatedObject(cell, &kSpoken, cell.accessibilityLabel, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [self draw:cell model:model];
}

static NSAttributedString *sovLine(NSString *symbol, NSString *text, UIFont *font) {
    NSTextAttachment *icon = [NSTextAttachment new];
    UIImage *drawn = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithFont:font scale:UIImageSymbolScaleSmall]];
    icon.image = [drawn imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    NSMutableAttributedString *line = [[NSAttributedString attributedStringWithAttachment:icon] mutableCopy];
    [line appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\u00a0" stringByAppendingString:text]]];
    return line;
}

+ (void)draw:(UICollectionViewCell *)cell model:(id)model {
    NSNumber *likes = sovOn(kLikes) ? sovValue(sovValue(model, @"statistics"), @"diggCount") : nil;
    NSNumber *made = sovOn(kDates) ? sovValue(model, @"createTime") : nil;
    if (![likes isKindOfClass:[NSNumber class]] || likes.longLongValue < 0) likes = nil;
    if (![made isKindOfClass:[NSNumber class]] || made.doubleValue <= 0) made = nil;
    UILabel *label = objc_getAssociatedObject(cell, &kThumb);
    NSString *theirs = objc_getAssociatedObject(cell, &kSpoken);
    if (!likes && !made) {
        if (!label) return;
        [label removeFromSuperview];
        objc_setAssociatedObject(cell, &kThumb, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        cell.accessibilityLabel = theirs;
        return;
    }
    if (!label) {
        label = [UILabel new];
        label.numberOfLines = 0;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        // A shadow for bright pictures, kept as a picture itself so that scrolling costs nothing.
        label.layer.shadowOpacity = 0.75; label.layer.shadowRadius = 1.5; label.layer.shadowOffset = CGSizeMake(0, 0.5);
        label.layer.shouldRasterize = YES; label.layer.rasterizationScale = UIScreen.mainScreen.scale;
        [cell.contentView addSubview:label];
        // TikTok's play count is the lowest 23 points.
        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:6],
            [label.trailingAnchor constraintLessThanOrEqualToAnchor:cell.contentView.trailingAnchor constant:-4],
            [label.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-24],
        ]];
        objc_setAssociatedObject(cell, &kThumb, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [cell.contentView bringSubviewToFront:label];

    UIFont *font = [UIFont systemFontOfSize:MIN(MAX(sovSizeOf(sovValue(cell, @"countLabel"), 13), 11), 16) - 1 weight:UIFontWeightSemibold];
    NSMutableAttributedString *text = [NSMutableAttributedString new];
    NSMutableArray *spoken = [NSMutableArray array];
    if (likes) {
        [text appendAttributedString:sovLine(@"heart.fill", SovShortCount(likes.longLongValue, nil), font)];
        [spoken addObject:[NSString stringWithFormat:@"%@ %@", sovPlain(likes.doubleValue, 0, NSLocale.currentLocale), likes.longLongValue == 1 ? @"like" : @"likes"]];
    }
    if (made) {
        NSDate *day = [NSDate dateWithTimeIntervalSince1970:made.doubleValue];
        if (likes) [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
        [text appendAttributedString:sovLine(@"clock", SovShortDate(day, nil), font)];
        [spoken addObject:[@"posted " stringByAppendingString:sovDay(day, NSDateFormatterMediumStyle, nil)]];
    }
    NSMutableParagraphStyle *lines = [NSMutableParagraphStyle new];
    BOOL rtl = cell.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    lines.baseWritingDirection = rtl ? NSWritingDirectionRightToLeft : NSWritingDirectionLeftToRight;
    lines.alignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    lines.lineSpacing = 1;
    [text addAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: UIColor.whiteColor, NSParagraphStyleAttributeName: lines} range:NSMakeRange(0, text.length)];
    label.attributedText = text;
    label.accessibilityLabel = [spoken componentsJoinedByString:@", "];
    if (theirs.length) cell.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", theirs, label.accessibilityLabel];
}

#pragma mark - How many videos

+ (void)header:(id)root {
    UIView *view = sovValue(root, @"view");
    if (![view isKindOfClass:[UIView class]]) return;
    [sovDrawn() addObject:root];
    SovVideosOver *over = objc_getAssociatedObject(view, &kOver);
    NSInteger n = sovOn(kMany) ? sovInteger(sovValue(sovValue(root, @"profileContext"), @"currentPageUser"), @"visibleVideosCount") : 0;
    // None: nobody has posted, or TikTok does not know yet. The page says which.
    if (n <= 0) {
        [over removeFromSuperview];
        objc_setAssociatedObject(view, &kOver, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!over) {
        over = [[SovVideosOver alloc] initWithFrame:view.bounds];
        objc_setAssociatedObject(view, &kOver, over, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    over.count = n;
    over.label.text = over.fourth.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", sovPlain(n, 0, NSLocale.currentLocale), n == 1 ? @"video" : @"videos"];
    [view addSubview:over];                     // or to the front, if it is there
    [over setNeedsLayout];
}

+ (CGRect)columnFor:(CGSize)size after:(NSArray<NSValue *> *)stats in:(CGRect)area taken:(NSArray<NSValue *> *)taken rightToLeft:(BOOL)rtl {
    if (stats.count < 2) return CGRectNull;
    stats = [stats sortedArrayUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) { return [@(CGRectGetMinX(rtl ? b.CGRectValue : a.CGRectValue)) compare:@(CGRectGetMinX(rtl ? a.CGRectValue : b.CGRectValue))]; }];
    CGRect first = stats.firstObject.CGRectValue, second = stats[1].CGRectValue, last = stats.lastObject.CGRectValue;
    // In the middle of the page a fourth would push nothing aside and look lopsided.
    if ((rtl ? CGRectGetMaxX(area) - CGRectGetMaxX(first) : CGRectGetMinX(first) - CGRectGetMinX(area)) > 32) return CGRectNull;
    CGFloat theirs = rtl ? CGRectGetMinX(first) - CGRectGetMaxX(second) : CGRectGetMinX(second) - CGRectGetMaxX(first);
    for (CGFloat gap = MAX(theirs, 12); gap >= 12; gap -= 4) {
        CGRect r = { { rtl ? CGRectGetMinX(last) - gap - size.width : CGRectGetMaxX(last) + gap, CGRectGetMinY(last) }, size };
        BOOL is = CGRectContainsRect(area, r);
        for (NSValue *other in taken) if (is && CGRectIntersectsRect(r, other.CGRectValue)) is = NO;
        if (is) return r;
    }
    return CGRectNull;
}

+ (CGRect)placeFor:(CGSize)size picture:(CGRect)p in:(CGRect)area taken:(NSArray<NSValue *> *)taken rightToLeft:(BOOL)rtl {
    CGFloat edge = 16, middle = MIN(MAX(CGRectGetMidX(p) - size.width / 2, CGRectGetMinX(area) + edge), CGRectGetMaxX(area) - edge - size.width);
    CGFloat side = rtl ? CGRectGetMinX(area) + edge : CGRectGetMaxX(area) - edge - size.width;
    NSMutableArray<NSValue *> *tries = [NSMutableArray array];
    for (CGFloat gap = 2; gap <= 6; gap++) [tries addObject:[NSValue valueWithCGPoint:CGPointMake(middle, CGRectGetMaxY(p) + gap)]];
    for (CGFloat up = size.height; up <= p.size.height; up += 8) [tries addObject:[NSValue valueWithCGPoint:CGPointMake(side, CGRectGetMaxY(p) - up)]];
    for (NSValue *t in tries) {
        CGRect r = { t.CGPointValue, size };
        BOOL is = CGRectContainsRect(area, r);
        for (NSValue *other in taken) if (is && CGRectIntersectsRect(r, other.CGRectValue)) is = NO;
        if (is) return r;
    }
    return CGRectNull;
}

#pragma mark - Touch and hold

// The same question as before a like, so that it looks like one of the family.
//   AWEUIAlertView +showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:
//                                                                               v72@0:8@16@24@32@40@48@?56@?64
+ (void)ask:(NSString *)question why:(NSString *)why yes:(NSString *)yes go:(dispatch_block_t)go {
    Class alert = NSClassFromString(@"AWEUIAlertView");
    SEL show = NSSelectorFromString(@"showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:");
    if (![alert respondsToSelector:show]) { go(); return; }
    [[UIImpactFeedbackGenerator new] impactOccurred];
    ((void (*)(id, SEL, id, id, id, id, id, id, id))objc_msgSend)(alert, show, question, why, nil, yes, @"Cancel", go, nil);
}

+ (BOOL)heldPictureOf:(id)user by:(UIGestureRecognizer *)hold {
    if (!user || !sovOn(kPicture)) return NO;
    if (hold.state == UIGestureRecognizerStateBegan) [self askToSave:user shown:[hold.view isKindOfClass:[UIImageView class]] ? ((UIImageView *)hold.view).image : nil full:YES over:hold.view.window];
    return YES;
}

+ (void)largePicture:(UIViewController *)page {
    UIView *around = sovValue(page, @"avatarContainerView");
    if (![around isKindOfClass:[UIView class]]) return;
    for (UIGestureRecognizer *g in around.gestureRecognizers) if ([g.name isEqual:kHold]) return;
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self.shared action:@selector(p_held:)];
    hold.name = kHold;
    hold.delegate = self.shared;
    [around addGestureRecognizer:hold];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)hold { return sovOn(kPicture); }
- (void)p_held:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    UIResponder *page = hold.view;
    while (page && ![page isKindOfClass:[UIViewController class]]) page = page.nextResponder;
    __block UIImageView *largest = nil;
    sovEach(hold.view, ^(UIView *v) {
        if ([v isKindOfClass:[UIImageView class]] && ((UIImageView *)v).image && v.bounds.size.width > largest.bounds.size.width) largest = (UIImageView *)v;
    });
    // Somebody can have a drawn picture beside the photo. Then what is on screen is meant.
    BOOL drawn = sovBool(sovValue(page, @"viewModel"), @"showSocialAvatar");
    [SovereignProfiles askToSave:sovValue(page, @"user") shown:largest.image full:!(drawn && largest.image) over:hold.view.window];
}

+ (void)askToSave:(id)user shown:(UIImage *)shown full:(BOOL)full over:(UIWindow *)window {
    // avatarLarger is the largest there is, and what TikTok's own large picture shows.
    id list = full ? sovValue(sovValue(user, @"avatarLarger"), @"URLList") : nil;
    NSURL *address = nil;
    for (id a in [list isKindOfClass:[NSArray class]] ? list : @[]) {
        NSURL *u = [a isKindOfClass:[NSURL class]] ? a : [a isKindOfClass:[NSString class]] ? [NSURL URLWithString:a] : nil;
        if ([u.scheme hasPrefix:@"http"]) { address = u; break; }
    }
    if (!address && !shown) return;
    NSString *handle = sovString(user, @"customID");
    NSString *who = handle ? [@"@" stringByAppendingString:handle] : nil;
    [self ask:who ? [NSString stringWithFormat:@"Save the picture of %@?", who] : @"Save this picture?" why:@"The picture will be saved to Photos." yes:@"Save" go:^{
        void (^keep)(NSURL *) = ^(NSURL *file) {
            NSURL *picture = [self pictureFrom:file or:shown name:who ? [who stringByAppendingString:@" profile picture"] : @"Profile picture"];
            if (!picture) { [self say:@"Couldn\u2019t get the picture" over:window]; return; }
            [SovereignFiles keep:@[picture] then:^(NSString *problem) {
                [NSFileManager.defaultManager removeItemAtURL:picture error:nil];
                [self say:problem ?: @"Saved to Photos" over:window];
            }];
        };
        if (address) [SovDownload get:@[address] extension:@"image" part:nil done:^(NSArray<NSURL *> *files) { keep(files.firstObject); }];
        else keep(nil);
    }];
}

// TikTok's pictures come as JPEG, HEIC or WebP. JPEG and PNG are kept as they are; Photos does
// not take all the others, so those become PNG, which loses nothing.
+ (NSURL *)pictureFrom:(NSURL *)file or:(UIImage *)shown name:(NSString *)name {
    NSData *data = file ? [NSData dataWithContentsOfURL:file] : nil;
    if (file) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    const uint8_t *b = data.bytes;
    NSString *kind = data.length < 4 ? nil : b[0] == 0xFF && b[1] == 0xD8 ? @"jpg" : b[0] == 0x89 && b[1] == 'P' ? @"png" : nil;
    if (!kind || ![UIImage imageWithData:data]) {
        UIImage *image = (data ? [UIImage imageWithData:data] : nil) ?: shown;
        data = image ? UIImagePNGRepresentation(image) : nil;
        kind = @"png";
    }
    NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *to = [docs URLByAppendingPathComponent:[[name stringByReplacingOccurrencesOfString:@"/" withString:@"_"] stringByAppendingPathExtension:kind]];
    return data.length && [data writeToURL:to atomically:YES] ? to : nil;
}

+ (void)say:(NSString *)text over:(UIWindow *)window {
    if (!window) return;
    [[SovHUD in:window text:text] goAfter:1.6];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}

#pragma mark - The text under a profile

static NSMapTable *sovBios(void) {
    static NSMapTable *all; static dispatch_once_t once;
    dispatch_once(&once, ^{ all = [NSMapTable weakToWeakObjectsMapTable]; });
    return all;
}
+ (void)bioOf:(id)component {
    UIView *bio = sovValue(component, @"bioTouchAreaView");
    if (bio) [sovBios() setObject:component forKey:bio];
}

+ (BOOL)heldBio:(UIView *)bio by:(UIGestureRecognizer *)hold {
    if (!sovOn(kBio)) return NO;
    // A long one ends in "more" on the label; its component has all of it, translated if that is what is shown.
    NSString *text = sovString([sovBios() objectForKey:bio], @"signature") ?: [sovValue(bio, @"bioLabel") text];
    text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) return NO;
    if (hold.state != UIGestureRecognizerStateBegan) return YES;
    UIWindow *window = bio.window;
    [self ask:@"Copy this bio?" why:text yes:@"Copy" go:^{
        UIPasteboard.generalPasteboard.string = text;
        [self say:@"Copied" over:window];
    }];
    return YES;
}

#pragma mark - Longer

+ (NSInteger)bioLength:(NSInteger)theirs on:(id)page {
    // The same page edits the name (1) and the @name (2). TikTok allows the bio 80 or 160.
    BOOL bio = sovInteger(sovValue(page, @"itemModel"), @"type") == 4;
    return bio && sovOn(kLongBio) ? MAX(theirs, 222) : theirs;
}
+ (NSUInteger)commentLength:(NSUInteger)theirs { return sovOn(kLongComment) ? MAX(theirs, 500) : theirs; }

#pragma mark - On a video

+ (NSString *)name:(NSString *)theirs on:(id)element {
    [sovDrawn() addObject:element];
    // Empty: an ad without an account, and it stays without a name.
    if (!sovOn(kHandle) || !theirs.length) return theirs;
    NSString *handle = sovString(sovValue(sovValue(element, @"viewModel"), @"currentUser"), @"customID");
    return handle ? [@"@" stringByAppendingString:handle] : theirs;
}

// In TikTok's own row, right behind the name: the row makes the name shorter when there is no
// room for both, so the flag is never on it.
+ (void)flagOn:(id)element {
    [sovDrawn() addObject:element];
    UIStackView *row = sovValue(element, @"stackView");
    if (![row isKindOfClass:[UIStackView class]]) return;
    UIView *name = sovValue(element, @"authorButton");
    UILabel *label = nil;
    for (UIView *v in row.arrangedSubviews) if (v.tag == kFlagTag && [v isKindOfClass:[UILabel class]]) label = (UILabel *)v;
    NSUInteger at = [row.arrangedSubviews indexOfObjectIdenticalTo:name];
    NSString *region = sovOn(kFlag) && at != NSNotFound && !name.hidden ? sovString(sovValue(element, @"model"), @"region") : nil;
    NSString *flag = SovFlag(region);
    if (!flag) { [label removeFromSuperview]; return; }
    if (!label) {
        label = [UILabel new];
        label.tag = kFlagTag;
        [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        // TikTok keeps the row in order by this number; the name has 3, the next one more.
        SEL order = NSSelectorFromString(@"setTtk_authorStackViewIndex:");
        if ([label respondsToSelector:order]) ((void (*)(id, SEL, NSInteger))objc_msgSend)(label, order, 3);
        [row insertArrangedSubview:label atIndex:at + 1];
    }
    label.font = [UIFont systemFontOfSize:MIN(sovSizeOf(sovValue(name, @"authorLabel"), 15), 18)];
    label.text = flag;
    label.accessibilityLabel = [@"Posted from " stringByAppendingString:[NSLocale.currentLocale localizedStringForCountryCode:region.uppercaseString] ?: region];
}
@end
