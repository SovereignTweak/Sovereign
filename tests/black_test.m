// Pure black, on colors that answer by theme the way TikTok's do.
//   tests/run.sh black
#import "../src/SovereignBlack.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

static UIColor *hex(unsigned v, CGFloat alpha) { return [UIColor colorWithRed:(v >> 16 & 255) / 255. green:(v >> 8 & 255) / 255. blue:(v & 255) / 255. alpha:alpha]; }
static BOOL dark;       // TikTok has a theme of its own and does not look at the traits
static UIColor *theirs(unsigned light, unsigned night) {
    return [UIColor colorWithDynamicProvider:^(UITraitCollection *t) { return dark ? hex(night, 1) : hex(light, 1); }];
}
static NSString *say(UIColor *c) {
    CGFloat r, g, b, a;
    [[c resolvedColorWithTraitCollection:UITraitCollection.currentTraitCollection] getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"%02lX%02lX%02lX%@", lround(r * 255), lround(g * 255), lround(b * 255), a < 1 ? [NSString stringWithFormat:@" %.2f", a] : @""];
}
static void is(UIColor *c, NSString *want, NSString *what) { check([say(c) isEqual:want], [say(c) isEqual:want] ? what : [NSString stringWithFormat:@"%@: %@, wanted %@", what, say(c), want]); }
static double light(UIColor *c) {
    CGFloat v[4]; [[c resolvedColorWithTraitCollection:UITraitCollection.currentTraitCollection] getRed:v green:v + 1 blue:v + 2 alpha:v + 3];
    for (int i = 0; i < 3; i++) v[i] = v[i] <= 0.04045 ? v[i] / 12.92 : pow((v[i] + 0.055) / 1.055, 2.4);
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignBlack install];

    for (NSString *n in @[@"UIPageFlat1", @"TUXColorUIPageFlat1", @"UISheetGrouped1", @"UISheetFlat1Elevated", @"BGPrimary"]) check(SovBlackLayer(n) == 1, [n stringByAppendingString:@" is the ground"]);
    for (NSString *n in @[@"UIPageGrouped2", @"UISheetFlat2Elevated", @"BGSecondary"]) check(SovBlackLayer(n) == 2, [n stringByAppendingString:@" lies on it"]);
    check(SovBlackLayer(@"TUXColorUISheetFlat3") == 3 && SovBlackLayer(@"BGTertiary") == 3, @"and the third on that");
    for (id n in @[@"UIText1", @"UIText1Display", @"UIShapeNeutral4", @"UISheetBackdrop1", @"UISheetGlass", @"UIImageOverlayBlack", @"UILineSecondary", @"BGCreation", @"BGBrand", @"TextPrimary", @"", @7])
        check(SovBlackLayer(n) == 0, [NSString stringWithFormat:@"%@ is left alone", n]);
    check(SovBlackLayer(nil) == 0, @"no name");

    UIColor *page = theirs(0xFFFFFF, 0x121212);
    dark = YES;
    check(![SovereignBlack on] && [SovereignBlack color:page named:@"UIPageFlat1"] == page, @"off from the start, and then it is TikTok's own color");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_pureBlack"];
    UIColor *ground = [SovereignBlack color:page named:@"UIPageFlat1"], *card = [SovereignBlack color:theirs(0xFFFFFF, 0x2C2C2C) named:@"UIPageGrouped2Elevated"],
            *field = [SovereignBlack color:theirs(0xFFFFFF, 0x424242) named:@"UISheetFlat3Elevated"], *text = [SovereignBlack color:theirs(0x161823, 0xF6F6F6) named:@"UIText1"];
    is(ground, @"000000", @"the page is black");
    is([SovereignBlack color:theirs(0xFFFFFF, 0x161823) named:@"BGPrimary"], @"000000", @"also the older dark with some blue in it");
    is(card, @"171717", @"a card is a shade above it");
    is(field, @"212121", @"and what lies in the card above that");
    is([SovereignBlack color:theirs(0xFFFFFF, 0x000000) named:@"UIPageGrouped2"], @"000000", @"what is black already does not get lighter");
    is([SovereignBlack color:hex(0x121212, 0.9) named:@"BGReverse"], @"000000 0.90", @"see-through stays see-through");
    is([SovereignBlack color:theirs(0, 0xFE2C55) named:@"UIPageFlat1"], @"FE2C55", @"a real color stays");
    is(text, @"F6F6F6", @"and so does text");
    check(light(ground) < light(card) && light(card) < light(field), @"three layers you can tell apart");
    check((light(text) + .05) / (light(field) + .05) > 12, @"text is easy to read on the lightest");
    dark = NO;
    is(ground, @"FFFFFF", @"the same color, once TikTok is light");
    is(card, @"FFFFFF", @"the card too");
    check([SovereignBlack color:nil named:@"UIPageFlat1"] == nil, @"no color, no color");

    NSString *at = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:@"sov_pureBlack"]) at = g.title;
    check([at isEqual:@"Screen and buttons"], [NSString stringWithFormat:@"the switch is under %@", at]);
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
