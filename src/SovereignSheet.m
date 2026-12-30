#import "SovereignSheet.h"
#import "SovereignLens.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSession.h"

static NSString *const kOn = @"sov_player_sheet";

NSString *SovMomentText(double seconds, double step) {
    double t = MAX(0, isfinite(seconds) ? seconds : 0);
    long tenths = lround(t * 10), s = tenths / 10;
    NSString *text = s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, s / 60 % 60, s % 60]
                               : [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
    BOOL whole = fabs(step - round(step)) < 0.01;
    return whole ? text : [text stringByAppendingFormat:@".%ld", tenths % 10];
}

#pragma mark - Layout

@implementation SovSheet {
    NSInteger _across, _down;
}

static double sovValueNumber(id obj, NSString *key) {
    id v = sovValue(obj, key);
    double n = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
    return isfinite(n) ? n : 0;
}

// AWEVideoModel.bigThumbsModels, a list of TTKVideoBigThumbnailModel (48.3.0). Seen on
// a phone: one entry, 136 x 240 pictures, 5 by 5 on a sheet, one a second.
+ (instancetype)sheetForModel:(id)aweme {
    NSArray *all = sovValue(sovValue(aweme, @"video"), @"bigThumbsModels");
    if (![all isKindOfClass:[NSArray class]]) return nil;
    for (id thumb in all) {
        SovSheet *s = [[self alloc] initWithThumb:thumb];
        if (s) return s;
    }
    return nil;
}

- (instancetype)initWithThumb:(id)thumb {
    if (!(self = [super init])) return nil;
    double across = sovValueNumber(thumb, @"imgXLen"), down = sovValueNumber(thumb, @"imgYLen");
    double w = sovValueNumber(thumb, @"imgXSize"), h = sovValueNumber(thumb, @"imgYSize");
    double length = sovValueNumber(thumb, @"duration"), number = sovValueNumber(thumb, @"imgNum");
    _interval = sovValueNumber(thumb, @"interval");
    if (across < 1 || across > 100 || down < 1 || down > 100 || w < 8 || w > 4096 || h < 8 || h > 4096 || _interval < 0.05) return nil;
    NSArray *urls = sovValue(thumb, @"imgUrlList");
    if (![urls isKindOfClass:[NSArray class]] || !urls.count) return nil;
    // One address per sheet: a gap has to stay a gap, or every later picture is wrong.
    NSMutableArray *addresses = [NSMutableArray array];
    for (id u in urls) [addresses addObject:[u isKindOfClass:[NSString class]] ? u : @""];
    _addresses = [addresses copy];
    _across = across;
    _down = down;
    _perSheet = _across * _down;
    _pictureSize = CGSizeMake(w, h);
    _sheetSize = CGSizeMake(w * _across, h * _down);
    // The last sheet is not full. Its number of pictures is what keeps the empty places out.
    double fits = length > 0 ? ceil(length / _interval - 0.02) : 0, most = _perSheet * (double)_addresses.count;
    if (number < 1) number = fits;
    else if (fits >= 1) number = MIN(number, fits);
    _count = MIN(number, most);
    if (_count < 2) return nil;

    NSMutableArray *steps = [NSMutableArray array];
    for (NSNumber *k in @[@1, @2, @5, @10, @15, @30, @60, @120, @300, @600]) {
        NSInteger shown = (_count + k.integerValue - 1) / k.integerValue;
        if (k.integerValue > 1 && shown < 6) break;
        [steps addObject:k];
        if (shown > 32) _firstStep = steps.count;   // still too many: the next one, if there is one
    }
    _steps = [steps copy];
    _firstStep = MIN(_firstStep, (NSInteger)_steps.count - 1);
    return self;
}

- (double)timeOf:(NSInteger)n { return MIN(MAX(0, n), _count - 1) * _interval; }

- (NSInteger)pictureAt:(double)t {
    return isfinite(t) ? MIN(MAX(0, floor(t / _interval + 1e-6)), _count - 1) : 0;
}

// Left to right, then down. That, and one address per sheet, is how TikTok's own preview
// (-[TTKFeedDragCleanModeThumbnailView setTime:]) and its search screen read them. Both
// find the row by dividing by imgYLen, which is the same thing on a square sheet, the
// only kind seen so far.
- (CGRect)cropOf:(NSInteger)n inImageOfSize:(CGSize)size {
    if (n < 0 || n >= _count || size.width < 1 || size.height < 1) return CGRectNull;
    NSInteger on = MIN(_perSheet, _count - n / _perSheet * _perSheet);   // pictures on this sheet
    NSInteger place = n % _perSheet, col = place % _across, row = place / _across;
    NSInteger cols = MIN(on, _across), rows = (on + _across - 1) / _across;
    double w = _pictureSize.width, h = _pictureSize.height;
    // The size that was promised: full, or cut off after the last row or picture.
    BOOL exact = (size.width == _across * w || size.width == cols * w) && (size.height == _down * h || size.height == rows * h);
    if (!exact) {
        // Made smaller or larger on the way, still with every column.
        double scale = size.width / (_across * w), high = size.height / (h * scale), whole = round(high);
        if (fabs(high - whole) > 0.04 || whole < rows || whole > _down) return CGRectNull;
        w *= scale;
        h = size.height / whole;
    }
    // Whole pixels inside the picture, so no edge shows a line of its neighbour.
    double x0 = ceil(col * w - 1e-6), y0 = ceil(row * h - 1e-6), x1 = floor((col + 1) * w + 1e-6), y1 = floor((row + 1) * h + 1e-6);
    if (x1 > size.width || y1 > size.height || x1 - x0 < 1 || y1 - y0 < 1) return CGRectNull;
    return CGRectMake(x0, y0, x1 - x0, y1 - y0);
}
@end

#pragma mark - Loading

// BDWebImage, the image library TikTok is built on. Types from re/sig.py:
//   +sharedManager                    @16@0:8
//   -requestImage:options:complete:   @40@0:8@16q24@?32   what TikTok's own preview calls
//   -[BDWebImageRequest cancel]       v16@0:8
// The block gets request, image, data, error and where it came from: the preview's block
// takes the image from its second and the error from its fourth place. It looks in
// TikTok's cache first, so a sheet TikTok has already loaded costs nothing.
@protocol SovImageLibrary <NSObject>
+ (id)sharedManager;
- (id)requestImage:(NSURL *)url options:(NSInteger)options
          complete:(void (^)(id request, UIImage *image, NSData *data, NSError *error, NSInteger from))done;
- (void)cancel;
@end
// What -[BDWebImageManager requestImage:] sets when a caller turns its memory cache off.
// The file stays in TikTok's disk cache, the 3 MB bitmap goes when we are done with it.
static const NSInteger kNotInMemory = 0x10;
static const NSInteger kAtOnce = 3, kKeep = 2;

static id sovLibrary(void);
void SovLoadPicture(NSArray<NSString *> *addresses, void (^done)(UIImage *)) {
    NSURL *url = [addresses.firstObject isKindOfClass:[NSString class]] ? [NSURL URLWithString:addresses.firstObject] : nil;
    id library = sovLibrary();
    if (!url || !library) { done(nil); return; }
    [(id<SovImageLibrary>)library requestImage:url options:0 complete:^(id request, UIImage *image, NSData *data, NSError *error, NSInteger from) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([image isKindOfClass:[UIImage class]]) done(image);
            else if (addresses.count > 1) SovLoadPicture([addresses subarrayWithRange:NSMakeRange(1, addresses.count - 1)], done);
            else done(nil);
        });
    }];
}

@interface SovAsker : NSObject
@property (nonatomic, strong) id who;
@property (nonatomic, copy) void (^done)(UIImage *);
@end
@implementation SovAsker @end

@implementation SovSheetLoader {
    SovSheet *_sheet;
    NSMutableDictionary<NSNumber *, NSMutableDictionary<NSNumber *, SovAsker *> *> *_waiting;   // sheet: picture: who
    NSMutableSet<NSNumber *> *_cutting;              // pictures under the knife
    NSMutableDictionary<NSNumber *, id> *_asked;     // sheet: its request
    NSMutableDictionary<NSNumber *, UIImage *> *_kept;
    NSMutableArray<NSNumber *> *_order;              // of _kept, the last used at the end
    NSMutableSet<NSNumber *> *_broken;
    dispatch_queue_t _knife;
    BOOL _closed, _logged;
}

static id sovLibrary(void) {
    Class c = NSClassFromString(@"BDWebImageManager");
    id m = [c respondsToSelector:@selector(sharedManager)] ? [(Class<SovImageLibrary>)c sharedManager] : nil;
    return [m respondsToSelector:@selector(requestImage:options:complete:)] ? m : nil;
}

+ (BOOL)available { return sovLibrary() != nil; }

- (instancetype)initWithSheet:(SovSheet *)sheet {
    if ((self = [super init])) {
        _sheet = sheet;
        _waiting = [NSMutableDictionary dictionary];
        _cutting = [NSMutableSet set];
        _asked = [NSMutableDictionary dictionary];
        _kept = [NSMutableDictionary dictionary];
        _order = [NSMutableArray array];
        _broken = [NSMutableSet set];
        _knife = dispatch_queue_create("sov.sheet", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(p_dropSheets)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)dealloc { [self close]; }

- (BOOL)failed { return _broken.count > 0; }

- (void)picture:(NSInteger)n for:(id)who then:(void (^)(UIImage *))done {
    if (_closed || n < 0 || n >= _sheet.count) return;
    NSNumber *s = @(n / _sheet.perSheet);
    if (!_waiting[s]) _waiting[s] = [NSMutableDictionary dictionary];
    SovAsker *a = [SovAsker new];
    a.who = who;
    a.done = done;
    _waiting[s][@(n)] = a;
    if (_kept[s]) [self p_cut:s]; else [self p_next];
}

- (void)forget:(NSInteger)n for:(id)who {
    NSNumber *s = @(n / _sheet.perSheet);
    if (_waiting[s][@(n)].who != who) return;   // someone else shows it now
    [_waiting[s] removeObjectForKey:@(n)];
    if (!_waiting[s].count) [_waiting removeObjectForKey:s];
}

- (void)retry {
    if (!_broken.count) return;
    [_broken removeAllObjects];
    if (self.onChange) self.onChange();
    [self p_next];
}

- (void)close {
    _closed = YES;
    self.onChange = nil;
    for (id request in _asked.allValues) if ([request respondsToSelector:@selector(cancel)]) [(id<SovImageLibrary>)request cancel];
    [_asked removeAllObjects];
    [_waiting removeAllObjects];
    [self p_dropSheets];
}

- (void)p_dropSheets {
    [_kept removeAllObjects];
    [_order removeAllObjects];
}

- (void)p_next {
    while (!_closed && (NSInteger)_asked.count < kAtOnce) {
        NSNumber *next = nil;
        for (NSNumber *s in _waiting) {
            if (_asked[s] || _kept[s] || [_broken containsObject:s]) continue;
            if (!next || [s compare:next] == NSOrderedAscending) next = s;
        }
        if (!next) return;
        [self p_ask:next];
    }
}

- (void)p_ask:(NSNumber *)s {
    _asked[s] = NSNull.null;   // the answer can come before the call returns
    NSString *address = s.unsignedIntegerValue < _sheet.addresses.count ? _sheet.addresses[s.unsignedIntegerValue] : @"";
    NSURL *url = address.length ? [NSURL URLWithString:address] : nil;
    id library = sovLibrary();
    CFTimeInterval began = CACurrentMediaTime();
    __weak SovSheetLoader *weakSelf = self;
    void (^came)(UIImage *, NSData *, NSError *) = ^(UIImage *image, NSData *data, NSError *error) {
        UIImage *good = !error && [image isKindOfClass:[UIImage class]] && image.CGImage ? image : nil;
        NSUInteger bytes = [data isKindOfClass:[NSData class]] ? data.length : 0;
        double ms = (CACurrentMediaTime() - began) * 1000;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf p_sheet:s came:good bytes:bytes ms:ms]; });
    };
    if (!url || !library) { came(nil, nil, nil); return; }
    id request = [(id<SovImageLibrary>)library requestImage:url options:kNotInMemory
        complete:^(id r, UIImage *image, NSData *data, NSError *error, NSInteger from) { came(image, data, error); }];
    if (request && _asked[s]) _asked[s] = request;
}

- (void)p_sheet:(NSNumber *)s came:(UIImage *)image bytes:(NSUInteger)bytes ms:(double)ms {
    if (_closed || !_asked[s]) return;
    [_asked removeObjectForKey:s];
    if (!_logged || !image) {
        _logged = YES;
        [SovereignInspector log:image ? [NSString stringWithFormat:@"pictures: %ld on %lu sheets, every %g s. Sheet %@ is %zu x %zu, full is %g x %g, %lu bytes, %.0f ms",
                (long)_sheet.count, (unsigned long)_sheet.addresses.count, _sheet.interval, s, CGImageGetWidth(image.CGImage), CGImageGetHeight(image.CGImage),
                _sheet.sheetSize.width, _sheet.sheetSize.height, (unsigned long)bytes, ms]
            : [NSString stringWithFormat:@"pictures: sheet %@ did not come, %.0f ms", s, ms]];
    }
    if (image) {
        [self p_keep:image as:s];
        [self p_cut:s];
    } else {
        [self p_broke:s];
    }
    [self p_next];
}

- (void)p_broke:(NSNumber *)s {
    [_broken addObject:s];
    if (self.onChange) self.onChange();
}

- (void)p_keep:(UIImage *)image as:(NSNumber *)s {
    _kept[s] = image;
    [_order removeObject:s];
    [_order addObject:s];
    while (_order.count > kKeep) {
        [_kept removeObjectForKey:_order.firstObject];
        [_order removeObjectAtIndex:0];
    }
}

// Its own small bitmap, so the sheet it came from can go.
static UIImage *sovCut(CGImageRef sheet, CGRect crop) {
    CGImageRef part = CGImageCreateWithImageInRect(sheet, crop);
    if (!part) return nil;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, crop.size.width, crop.size.height, 8, 0, space,
                                           kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    CGImageRef own = NULL;
    if (c) {
        CGContextSetInterpolationQuality(c, kCGInterpolationNone);   // same size: nothing to smooth
        CGContextDrawImage(c, CGRectMake(0, 0, crop.size.width, crop.size.height), part);
        own = CGBitmapContextCreateImage(c);
        CGContextRelease(c);
    }
    CGImageRelease(part);
    UIImage *picture = own ? [UIImage imageWithCGImage:own] : nil;
    CGImageRelease(own);
    return picture;
}

- (void)p_cut:(NSNumber *)s {
    UIImage *image = _kept[s];
    NSMutableSet<NSNumber *> *wanted = [NSMutableSet setWithArray:_waiting[s].allKeys ?: @[]];
    [wanted minusSet:_cutting];
    if (!image || !wanted.count) return;
    [_cutting unionSet:wanted];
    [self p_keep:image as:s];   // used again
    SovSheet *sheet = _sheet;
    __weak SovSheetLoader *weakSelf = self;
    dispatch_async(_knife, ^{
        NSMutableDictionary *cut = [NSMutableDictionary dictionary];
        @autoreleasepool {
            CGSize size = CGSizeMake(CGImageGetWidth(image.CGImage), CGImageGetHeight(image.CGImage));
            for (NSNumber *n in wanted) {
                CGRect crop = [sheet cropOf:n.integerValue inImageOfSize:size];
                if (!CGRectIsNull(crop)) cut[n] = sovCut(image.CGImage, crop);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf p_hand:cut from:s wanted:wanted]; });
    });
}

- (void)p_hand:(NSDictionary<NSNumber *, UIImage *> *)cut from:(NSNumber *)s wanted:(NSSet<NSNumber *> *)wanted {
    if (_closed) return;
    [_cutting minusSet:wanted];
    for (NSNumber *n in wanted) {
        SovAsker *a = _waiting[s][n];
        if (!a || !cut[n]) continue;
        [self forget:n.integerValue for:a.who];
        a.done(cut[n]);
    }
    if (cut.count) return;
    // A sheet of a size that does not fit. Asking again would bring the same one.
    [_kept removeObjectForKey:s];
    [_order removeObject:s];
    [SovereignInspector log:[NSString stringWithFormat:@"pictures: sheet %@ has a size that does not fit", s]];
    [self p_broke:s];
}
@end

#pragma mark - One moment

@interface SovMomentCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *picture;
@property (nonatomic, strong) UILabel *time;
@property (nonatomic) NSInteger moment;     // the picture it shows, or waits for
@property (nonatomic) BOOL current;
@end

@implementation SovMomentCell {
    UIView *_pill;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        UIView *v = self.contentView;
        v.backgroundColor = UIColor.tertiarySystemFillColor;
        v.layer.cornerRadius = 8;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        v.clipsToBounds = YES;
        _picture = [[UIImageView alloc] initWithFrame:v.bounds];
        _picture.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _picture.contentMode = UIViewContentModeScaleAspectFill;
        [v addSubview:_picture];
        _pill = [UIView new];
        _pill.layer.cornerRadius = 5;
        _pill.layer.cornerCurve = kCACornerCurveContinuous;
        _time = [UILabel new];
        _time.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
                      scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold] maximumPointSize:22];
        _time.adjustsFontForContentSizeCategory = YES;
        _time.adjustsFontSizeToFitWidth = YES;
        _time.minimumScaleFactor = 0.6;
        _time.textColor = UIColor.whiteColor;
        for (UIView *x in @[_pill, _time]) x.translatesAutoresizingMaskIntoConstraints = NO;
        [v addSubview:_pill];
        [_pill addSubview:_time];
        [NSLayoutConstraint activateConstraints:@[
            [_pill.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:6],
            [_pill.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-6],
            [_pill.trailingAnchor constraintLessThanOrEqualToAnchor:v.trailingAnchor constant:-6],
            [_time.leadingAnchor constraintEqualToAnchor:_pill.leadingAnchor constant:5],
            [_time.trailingAnchor constraintEqualToAnchor:_pill.trailingAnchor constant:-5],
            [_time.topAnchor constraintEqualToAnchor:_pill.topAnchor constant:2],
            [_time.bottomAnchor constraintEqualToAnchor:_pill.bottomAnchor constant:-2],
        ]];
        self.isAccessibilityElement = YES;
        self.current = NO;
    }
    return self;
}
- (void)prepareForReuse {
    [super prepareForReuse];
    _picture.image = nil;
    _moment = -1;
}
- (void)setCurrent:(BOOL)current {
    _current = current;
    _pill.backgroundColor = current ? self.tintColor : [UIColor colorWithWhite:0 alpha:0.6];
    self.contentView.layer.borderWidth = current ? 3 : 0;
    self.contentView.layer.borderColor = self.tintColor.CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (current ? UIAccessibilityTraitSelected : 0);
}
- (void)tintColorDidChange { [super tintColorDidChange]; self.current = _current; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; self.contentView.alpha = h ? 0.6 : 1; }
@end

#pragma mark - Screen

@interface SovSheetController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation SovSheetController {
    SovSheet *_sheet;
    SovSheetLoader *_loader;
    NSString *_itemID;
    NSInteger _step;                 // index in _sheet.steps
    NSInteger _current;              // which moment is playing
    NSInteger _away;                 // ticks without a video of ours on screen
    BOOL _placed;
    NSDictionary<NSNumber *, UIImage *> *_carry;   // pictures on screen while the grid is laid out again
    UICollectionView *_grid;
    UICollectionViewFlowLayout *_layout;
    UIButton *_more;
    UIStackView *_trouble;
    NSTimer *_timer;
}

static NSString *const kHalf = @"sov.half";
static const CGFloat kGap = 6, kSide = 16;

+ (void)install { [[NSUserDefaults standardUserDefaults] registerDefaults:@{kOn: @YES}]; }

+ (BOOL)canShow:(id)aweme {
    return [SovereignManager on:kOn] && [SovSheetLoader available] && [SovSheet sheetForModel:aweme] != nil;
}

+ (void)presentFrom:(UIViewController *)from {
    id model = [[SovereignPlayer shared].player model];
    if (!from || from.presentedViewController || ![self canShow:model]) return;
    SovSheetController *c = [self new];
    [c p_take:[SovSheet sheetForModel:model] of:model];
    [from presentViewController:c animated:YES completion:nil];
}

- (instancetype)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.modalPresentationStyle = UIModalPresentationPageSheet;
        UISheetPresentationController *sheet = self.sheetPresentationController;
        UISheetPresentationControllerDetent *half = [UISheetPresentationControllerDetent customDetentWithIdentifier:kHalf
            resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> ctx) { return ctx.maximumDetentValue * 0.56; }];
        sheet.detents = @[half, UISheetPresentationControllerDetent.largeDetent];
        // The video stays in sight and in reach, so you see where a tap took you.
        sheet.largestUndimmedDetentIdentifier = kHalf;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = NO;   // looking further is not a wish to cover it
        sheet.prefersGrabberVisible = YES;
        sheet.prefersEdgeAttachedInCompactHeight = YES;
        sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = YES;
        self.preferredContentSize = CGSizeMake(560, 0);
        sovHalfSheet(self);          // nearly solid, or a bright video shows through
    }
    return self;
}

- (void)p_take:(SovSheet *)sheet of:(id)model {
    [_loader close];
    _sheet = sheet;
    _itemID = sovString(model, @"itemID");
    _step = sheet.firstStep;
    [self p_startLoading];
    _current = [self p_momentNow];
    _placed = NO;
}

- (void)p_startLoading {
    _loader = [[SovSheetLoader alloc] initWithSheet:_sheet];
    __weak SovSheetController *weakSelf = self;
    _loader.onChange = ^{ [weakSelf p_showTrouble]; };
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    UILabel *title = [UILabel new];
    title.text = @"Pictures";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.adjustsFontForContentSizeCategory = YES;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    [title setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [title setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
    c.image = [UIImage systemImageNamed:@"square.grid.3x3"];
    c.imagePadding = 6;
    c.titleLineBreakMode = NSLineBreakByClipping;
    _more = [UIButton buttonWithConfiguration:c primaryAction:nil];
    _more.showsMenuAsPrimaryAction = YES;
    _more.accessibilityLabel = @"More or fewer pictures";
    UIButtonConfiguration *x = [UIButtonConfiguration plainButtonConfiguration];
    x.image = [UIImage systemImageNamed:@"xmark"];
    UIButton *close = [UIButton buttonWithConfiguration:x primaryAction:nil];
    close.accessibilityLabel = @"Close";
    [close addTarget:self action:@selector(p_close) forControlEvents:UIControlEventTouchUpInside];
    for (UIButton *b in @[_more, close]) {
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [b setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[title, _more, close]];
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 4;

    UILabel *sorry = [UILabel new];
    sorry.text = @"Some pictures didn\u2019t load. You can still tap them to jump there.";
    sorry.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    sorry.textColor = UIColor.secondaryLabelColor;
    sorry.adjustsFontForContentSizeCategory = YES;
    sorry.numberOfLines = 0;
    UIButtonConfiguration *again = [UIButtonConfiguration plainButtonConfiguration];
    again.title = @"Try again";
    again.buttonSize = UIButtonConfigurationSizeSmall;
    again.contentInsets = NSDirectionalEdgeInsetsMake(0, 8, 0, 0);
    UIButton *retry = [UIButton buttonWithConfiguration:again primaryAction:nil];
    [retry addTarget:self action:@selector(p_retry) forControlEvents:UIControlEventTouchUpInside];
    [retry.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [retry setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [retry setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _trouble = [[UIStackView alloc] initWithArrangedSubviews:@[sorry, retry]];
    _trouble.alignment = UIStackViewAlignmentCenter;
    _trouble.hidden = !_loader.failed;

    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[top, _trouble]];
    head.axis = UILayoutConstraintAxisVertical;
    _layout = [UICollectionViewFlowLayout new];
    _layout.minimumInteritemSpacing = _layout.minimumLineSpacing = kGap;
    _layout.sectionInset = UIEdgeInsetsMake(4, kSide, 16, kSide);
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:_layout];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.alwaysBounceVertical = YES;
    _grid.dataSource = self;
    _grid.delegate = self;
    [_grid registerClass:[SovMomentCell class] forCellWithReuseIdentifier:@"m"];
    [_grid addGestureRecognizer:[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(p_pinch:)]];
    for (UIView *v in @[head, _grid]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [head.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:20],
        [head.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [head.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-kSide],
        [_grid.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:4],
        [_grid.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_grid.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_grid.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    [self p_showStep];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_loader) { [self p_startLoading]; [_grid reloadData]; }
    if (_timer) return;
    __weak SovSheetController *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) { if (weakSelf) [weakSelf p_tick]; else [t invalidate]; }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_timer invalidate];
    _timer = nil;
    [_loader close];
    _loader = nil;
    for (SovMomentCell *cell in _grid.visibleCells) cell.picture.image = nil;
}

- (void)p_close { [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark Laying out

- (NSInteger)p_every { return _sheet.steps[_step].integerValue; }
- (NSInteger)p_moments { return (_sheet.count + self.p_every - 1) / self.p_every; }
// A hair of slack: a seek can land just before the picture it was meant for.
- (NSInteger)p_momentNow { return [_sheet pictureAt:[SovereignPlayer shared].time + 0.03] / self.p_every; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat room = _grid.bounds.size.width - 2 * kSide;
    if (room < 60 || !_sheet) return;
    double shape = _sheet.pictureSize.width / _sheet.pictureSize.height;
    CGFloat least = shape < 0.8 ? 76 : shape < 1.3 ? 96 : 116;
    least = MIN(1.6 * least, [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1] scaledValueForValue:least compatibleWithTraitCollection:self.traitCollection]);
    NSInteger columns = MAX(2, floor((room + kGap) / (least + kGap)));
    CGFloat w = floor((room - (columns - 1) * kGap) / columns);
    CGSize size = CGSizeMake(w, round(w / MIN(3, MAX(0.4, shape))));
    if (!CGSizeEqualToSize(size, _layout.itemSize)) {
        _layout.itemSize = size;
        [_layout invalidateLayout];
    }
    if (!_placed && _grid.bounds.size.height > 0) {
        _placed = YES;
        [_grid layoutIfNeeded];
        [self p_bring:_current animated:NO];
    }
}

- (void)p_bring:(NSInteger)moment animated:(BOOL)animated {
    if (moment < 0 || moment >= [_grid numberOfItemsInSection:0]) return;
    [_grid scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:moment inSection:0]
                  atScrollPosition:UICollectionViewScrollPositionCenteredVertically
                          animated:animated && !UIAccessibilityIsReduceMotionEnabled()];
}

- (void)p_showStep {
    NSString *(^name)(NSInteger) = ^(NSInteger k) {
        double s = k * self->_sheet.interval;
        return [@"Every " stringByAppendingString:s < 1 || (s < 60 && s != round(s)) ? [NSString stringWithFormat:@"%gs", round(s * 100) / 100] : sovDuration(s)];
    };
    NSMutableArray *ways = [NSMutableArray array];
    __weak SovSheetController *weakSelf = self;
    [_sheet.steps enumerateObjectsUsingBlock:^(NSNumber *k, NSUInteger i, BOOL *stop) {
        UIAction *a = [UIAction actionWithTitle:name(k.integerValue) image:nil identifier:nil handler:^(UIAction *x) { [weakSelf p_setStep:i around:-1]; }];
        a.subtitle = [NSString stringWithFormat:@"%ld pictures", (long)((self->_sheet.count + k.integerValue - 1) / k.integerValue)];
        a.state = (NSInteger)i == self->_step ? UIMenuElementStateOn : UIMenuElementStateOff;
        [ways addObject:a];
    }];
    _more.menu = [UIMenu menuWithTitle:@"One picture" children:ways];
    UIButtonConfiguration *c = _more.configuration;
    c.title = name(self.p_every);
    _more.configuration = c;
    _more.accessibilityValue = c.title;
    _more.hidden = _sheet.steps.count < 2;
}

// Lays the grid out again with the same moment in the same place.
//   around: a picture, or -1 for what is playing, or else the first one in sight
- (void)p_setStep:(NSInteger)step around:(NSInteger)picture {
    step = MIN(MAX(0, step), (NSInteger)_sheet.steps.count - 1);
    if (step == _step) return;
    NSArray<NSIndexPath *> *seen = [_grid.indexPathsForVisibleItems sortedArrayUsingSelector:@selector(compare:)];
    if (picture < 0) {
        BOOL inSight = [seen containsObject:[NSIndexPath indexPathForItem:_current inSection:0]];
        picture = (inSight || !seen.count ? _current : seen.firstObject.item) * self.p_every;
    }
    UICollectionViewLayoutAttributes *was = [_grid layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:picture / self.p_every inSection:0]];
    CGFloat y = was ? CGRectGetMidY(was.frame) - _grid.contentOffset.y : _grid.bounds.size.height / 2;
    NSMutableDictionary *carry = [NSMutableDictionary dictionary];
    for (SovMomentCell *cell in _grid.visibleCells) if (cell.picture.image) carry[@(cell.moment)] = cell.picture.image;
    _carry = carry;
    _step = step;
    _current = [self p_momentNow];
    [self p_showStep];
    [_grid setContentOffset:_grid.contentOffset animated:NO];   // stops a scroll in progress
    [_grid reloadData];
    [_grid layoutIfNeeded];
    UICollectionViewLayoutAttributes *is = [_grid layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:picture / self.p_every inSection:0]];
    CGFloat last = MAX(0, _grid.contentSize.height + _grid.adjustedContentInset.bottom - _grid.bounds.size.height);
    _grid.contentOffset = CGPointMake(0, MIN(last, MAX(0, CGRectGetMidY(is.frame) - y)));
    [_grid layoutIfNeeded];
    _carry = nil;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
}

- (void)p_pinch:(UIPinchGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan && g.state != UIGestureRecognizerStateChanged) return;
    NSInteger by = g.scale > 1.35 ? -1 : g.scale < 0.74 ? 1 : 0;   // apart: closer in time, so more
    if (!by) return;
    NSIndexPath *under = [_grid indexPathForItemAtPoint:[g locationInView:_grid]];
    [self p_setStep:_step + by around:under ? under.item * self.p_every : -1];
    g.scale = 1;
}

#pragma mark Following the video

- (void)p_tick {
    SovereignPlayer *player = [SovereignPlayer shared];
    id model = [player.player model];
    NSString *item = sovString(model, @"itemID");
    if (!player.player || !(item == _itemID || [item isEqual:_itemID])) {
        // You moved on in the feed. The next video may have pictures too; give it a moment to come up.
        SovSheet *next = player.player ? [SovSheet sheetForModel:model] : nil;
        if (next) {
            _away = 0;
            [self p_take:next of:model];
            [self p_showStep];
            [self p_showTrouble];
            [_grid reloadData];
            [self.view setNeedsLayout];
        } else if (++_away == 5) {
            [self p_close];
        }
        return;
    }
    _away = 0;
    NSInteger now = [self p_momentNow];
    if (now == _current) return;
    NSIndexPath *before = [NSIndexPath indexPathForItem:_current inSection:0], *after = [NSIndexPath indexPathForItem:now inSection:0];
    SovMomentCell *old = (SovMomentCell *)[_grid cellForItemAtIndexPath:before], *cell = (SovMomentCell *)[_grid cellForItemAtIndexPath:after];
    _current = now;
    old.current = NO;
    cell.current = YES;
    // Keep up with it, unless you are looking somewhere else.
    BOOL yours = _grid.tracking || _grid.dragging || _grid.decelerating || UIAccessibilityIsVoiceOverRunning();
    if (old && !yours && (!cell || !CGRectContainsRect(_grid.bounds, cell.frame))) [self p_bring:now animated:YES];
}

- (void)p_go:(NSInteger)moment {
    SovereignPlayer *player = [SovereignPlayer shared];
    if (!player.player) return;
    double t = [_sheet timeOf:moment * self.p_every];
    if (player.looping && (t < player.loopStart || t >= player.loopEnd)) [player clearLoop];   // it would pull you straight back
    // Just inside it: exactly on the border can end up one frame before.
    [player beginScrub];
    [player scrubTo:t > 0 ? t + 0.04 : 0];
    [player endScrub];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self p_tick];
    UISheetPresentationController *sheet = self.sheetPresentationController;
    if ([sheet.selectedDetentIdentifier isEqual:UISheetPresentationControllerDetentIdentifierLarge]) {
        [sheet animateChanges:^{ sheet.selectedDetentIdentifier = kHalf; }];   // or you would not see it
    }
}

- (void)p_showTrouble {
    if (_trouble.hidden == !_loader.failed) return;
    _trouble.hidden = !_loader.failed;
    if (_loader.failed) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Some pictures didn\u2019t load");
}
- (void)p_retry { [_loader retry]; }

#pragma mark The grid

- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)s { return _sheet ? self.p_moments : 0; }

static NSString *sovSpoken(double seconds) {
    static NSDateComponentsFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateComponentsFormatter new];
        f.allowedUnits = NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;
        f.unitsStyle = NSDateComponentsFormatterUnitsStyleFull;
    });
    return [f stringFromTimeInterval:seconds];
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)path {
    SovMomentCell *cell = [v dequeueReusableCellWithReuseIdentifier:@"m" forIndexPath:path];
    NSInteger n = path.item * self.p_every;
    double t = [_sheet timeOf:n];
    cell.moment = n;
    cell.time.text = SovMomentText(t, _sheet.interval);
    cell.accessibilityLabel = sovSpoken(t);
    cell.current = path.item == _current;
    cell.picture.image = _carry[@(n)];
    if (cell.picture.image) return cell;
    __weak SovMomentCell *weakCell = cell;
    [_loader picture:n for:cell then:^(UIImage *picture) { if (weakCell.moment == n) weakCell.picture.image = picture; }];
    return cell;
}

- (void)collectionView:(UICollectionView *)v didEndDisplayingCell:(SovMomentCell *)cell forItemAtIndexPath:(NSIndexPath *)path {
    if (cell.moment >= 0) [_loader forget:cell.moment for:cell];   // not by path: that can already mean another step
}

- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)path {
    [v deselectItemAtIndexPath:path animated:NO];
    [self p_go:path.item];
}
@end
