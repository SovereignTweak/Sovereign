// Pure black next to what TikTok draws, in the grays of its own table.
//   SovBlackPreview
#import "../src/SovereignBlack.h"
#import <objc/runtime.h>

static UIColor *sovGray(unsigned v) { return [UIColor colorWithWhite:v / 255. alpha:1]; }
static UILabel *sovText(NSString *s, UIFontTextStyle style, CGFloat alpha) {
    UILabel *l = [UILabel new];
    l.text = s; l.font = [UIFont preferredFontForTextStyle:style]; l.textColor = [UIColor colorWithWhite:1 alpha:alpha]; l.numberOfLines = 0;
    return l;
}
static UIStackView *sovColumn(NSArray *views, CGFloat spacing, UIEdgeInsets in) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = UILayoutConstraintAxisVertical; s.spacing = spacing; s.layoutMargins = in; s.layoutMarginsRelativeArrangement = YES;
    return s;
}
static UIView *sovSide(NSString *title, BOOL black) {
    UIColor *(^color)(NSString *, unsigned) = ^(NSString *name, unsigned v) {
        [NSUserDefaults.standardUserDefaults setBool:black forKey:@"sov_pureBlack"];
        return [SovereignBlack color:sovGray(v) named:name];
    };
    UIView *(^line)(void) = ^{ UIView *v = [UIView new]; v.backgroundColor = [UIColor colorWithWhite:1 alpha:.12]; [v.heightAnchor constraintEqualToConstant:.5].active = YES; return v; };
    UIStackView *(^box)(NSArray *, UIColor *) = ^(NSArray *views, UIColor *c) {
        UIStackView *s = sovColumn(views, 10, UIEdgeInsetsMake(14, 14, 14, 14));
        s.backgroundColor = c; s.layer.cornerRadius = 14;
        return s;
    };
    UIStackView *card = box(@[sovText(@"Privacy", UIFontTextStyleBody, .9), line(), sovText(@"Notifications", UIFontTextStyleBody, .9), line(),
                              box(@[sovText(@"A field in a card", UIFontTextStyleSubheadline, .6)], color(@"UIPageGrouped3Elevated", 0x42))], color(@"UIPageGrouped2Elevated", 0x2C));
    UIStackView *s = sovColumn(@[sovText(title, UIFontTextStyleHeadline, 1), sovText(@"mapsandmore", UIFontTextStyleFootnote, .6), sovText(@"The green one is half the price and does not leak.", UIFontTextStyleBody, .9), line(),
                                 sovText(@"slowwoodwork", UIFontTextStyleFootnote, .6), sovText(@"Sand it first, always.", UIFontTextStyleBody, .9), card, [UIView new]], 12, UIEdgeInsetsMake(80, 14, 20, 14));
    s.backgroundColor = color(@"UISheetFlat1", 0x12);
    return s;
}
@interface SovBlackPreview : NSObject @end
@implementation SovBlackPreview
+ (UIViewController *)sovPreview {
    UIViewController *vc = [UIViewController new];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[sovSide(@"TikTok", NO), sovSide(@"Pure black", YES)]];
    s.distribution = UIStackViewDistributionFillEqually;
    s.frame = vc.view.bounds; s.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view addSubview:s];
    return vc;
}
@end
