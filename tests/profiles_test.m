// Small things on profiles and names. tests/run.sh profiles
//   SOV_SHOT=<folder>: also draws a thumbnail, a header and a name row there, to look at.
#import "../src/SovereignProfiles.h"
#import "../src/SovereignFiles.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEURLModel, @property NSArray *URLList;)
MODEL(AWEUserModel, @property NSString *customID, *nickname, *signature; @property NSNumber *visibleVideosCount; @property AWEURLModel *avatarLarger;)
MODEL(AWEAwemeStatisticsModel, @property NSNumber *diggCount;)
MODEL(AWEAwemeModel, @property AWEAwemeStatisticsModel *statistics; @property id createTime; @property NSString *region;)
MODEL(TTKProfilePageContext, @property AWEUserModel *currentPageUser;)
MODEL(TTKProfileRootComponent, @property UIView *view; @property TTKProfilePageContext *profileContext;)
MODEL(TTKEnlargeAvatarViewModel, @property BOOL showSocialAvatar;)
MODEL(TTKProfileBIOSignatureComponent, @property UIView *bioTouchAreaView; @property NSString *signature;)
MODEL(AWEProfileEditItemModel, @property NSInteger type;)
MODEL(AWEProfileEditTextViewController, @property AWEProfileEditItemModel *itemModel;)
MODEL(AWEPlayInteractionAuthorElementViewModel, @property AWEUserModel *currentUser;)

@interface AWEUserWorkCollectionViewCell : UICollectionViewCell @property AWEAwemeModel *model; @property UILabel *countLabel; @end
@implementation AWEUserWorkCollectionViewCell @end
@interface TTKProfileAvatarSectionView : UIView @end
@implementation TTKProfileAvatarSectionView @end
@interface BDImageView : UIImageView @end
@implementation BDImageView @end
@interface TTKBioSignatureContainerView : UIView @property UILabel *bioLabel; @end
@implementation TTKBioSignatureContainerView @end
@interface TTKEnlargeAvatarViewController : UIViewController @property UIView *avatarContainerView; @property AWEUserModel *user; @property TTKEnlargeAvatarViewModel *viewModel; @end
@implementation TTKEnlargeAvatarViewController @end
@interface AWEPlayInteractionAuthorUserNameButton : UIButton @property UILabel *authorLabel; @end
@implementation AWEPlayInteractionAuthorUserNameButton
- (CGSize)intrinsicContentSize { return self.authorLabel.intrinsicContentSize; }
- (void)layoutSubviews { [super layoutSubviews]; self.authorLabel.frame = self.bounds; }
@end

// Writes the name as TikTok does, with the hook of the .x around -authorName.
@interface AWEPlayInteractionAuthorElement : NSObject
@property AWEAwemeModel *model; @property UIStackView *stackView; @property AWEPlayInteractionAuthorUserNameButton *authorButton; @property AWEPlayInteractionAuthorElementViewModel *viewModel;
@end
@implementation AWEPlayInteractionAuthorElement
- (void)updateAuthorLabel {
    self.authorButton.authorLabel.text = [SovereignProfiles name:self.viewModel.currentUser.nickname on:self];
    [self.authorButton invalidateIntrinsicContentSize];
}
@end

static NSString *asked, *why; static dispatch_block_t yes; static int questions;
@interface AWEUIAlertView : UIView @end
@implementation AWEUIAlertView
+ (void)showAlertWithTitle:(NSString *)t description:(NSString *)d image:(id)i actionButtonTitle:(NSString *)a cancelButtonTitle:(NSString *)c actionBlock:(dispatch_block_t)go cancelBlock:(dispatch_block_t)no {
    asked = t; why = d; yes = go; questions++;
}
@end

@interface Hold : UILongPressGestureRecognizer @property UIGestureRecognizerState at; @property (weak) UIView *on; @end
@implementation Hold
- (UIGestureRecognizerState)state { return self.at; }
- (UIView *)view { return self.on ?: [super view]; }
@end
static Hold *hold(UIView *on) { Hold *h = [Hold new]; h.at = UIGestureRecognizerStateBegan; h.on = on; return h; }

static NSArray<NSURL *> *fetched; static NSData *answer; static NSMutableArray<NSURL *> *kept; static NSMutableArray<NSData *> *keptData;
static void swap(Class c, SEL s, id block) { method_setImplementation(class_getClassMethod(c, s), imp_implementationWithBlock(block)); }

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void set(NSString *key, BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:key]; pump(0.05); }
static UIImage *paint(UIColor *c, CGFloat side) {
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat]; f.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *x) { [c setFill]; UIRectFill(CGRectMake(0, 0, side, side)); }];
}
static void shot(UIView *v, NSString *name) {
    const char *to = getenv("SOV_SHOT"); if (!to) return;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat]; f.scale = 3;
    UIImage *i = [[[UIGraphicsImageRenderer alloc] initWithSize:v.bounds.size format:f] imageWithActions:^(UIGraphicsImageRendererContext *x) { [v.layer renderInContext:x.CGContext]; }];
    [UIImagePNGRepresentation(i) writeToFile:[NSString stringWithFormat:@"%s/%@.png", to, name] atomically:YES];
}
static UILabel *text(NSString *t, CGRect f, CGFloat size) { UILabel *l = [[UILabel alloc] initWithFrame:f]; l.text = t; l.font = [UIFont systemFontOfSize:size]; return l; }
static AWEAwemeModel *video(long long likes, id made) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.statistics = [AWEAwemeStatisticsModel new]; m.statistics.diggCount = @(likes); m.createTime = made;
    return m;
}
static NSArray<UILabel *> *ours(AWEUserWorkCollectionViewCell *c) {
    NSMutableArray *a = [NSMutableArray array];
    for (UIView *v in c.contentView.subviews) if (v.class == [UILabel class] && v != c.countLabel) [a addObject:v];
    return a;
}
static void give(AWEUserWorkCollectionViewCell *c, AWEAwemeModel *m) { c.model = m; c.accessibilityLabel = @"Video, 9 views"; [SovereignProfiles thumb:c model:m]; [c layoutIfNeeded]; }
static BOOL has(NSString *in, NSString *what) { return [in rangeOfString:what].location != NSNotFound; }

// The top of a profile as it was on the phone (48.3.0, 440 points wide).
static UIView *top(BOOL centred) {
    UIView *root = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 440, 293)];
    root.backgroundColor = UIColor.whiteColor;
    CGRect p = centred ? CGRectMake(172, 10, 96, 96) : CGRectMake(328, 10, 96, 96);
    TTKProfileAvatarSectionView *part = [[TTKProfileAvatarSectionView alloc] initWithFrame:CGRectInset(p, 0, -4)];
    BDImageView *pic = [[BDImageView alloc] initWithFrame:CGRectMake(0, 4, 96, 96)]; pic.image = paint(UIColor.orangeColor, 96); pic.layer.cornerRadius = 48; pic.clipsToBounds = YES;
    [part addSubview:pic]; [root addSubview:part];
    UILabel *under = text(@"Following", CGRectMake(centred ? 100 : 16, centred ? 160 : 92, 58, 17), 13); under.textColor = UIColor.grayColor;
    [root addSubview:text(@"Noodle", centred ? CGRectMake(150, 108, 140, 30) : CGRectMake(16, 6, 97, 38), 24)];
    [root addSubview:under];
    UIButton *follow = [[UIButton alloc] initWithFrame:centred ? CGRectMake(100, 185, 240, 40) : CGRectMake(16, 126, 408, 40)]; follow.backgroundColor = UIColor.redColor;
    [root addSubview:follow];
    return root;
}
static UILabel *count(UIView *root) {
    UILabel *found = nil; int n = 0;
    for (UIView *v in root.subviews) if ([NSStringFromClass(v.class) hasPrefix:@"Sov"]) { found = v.subviews.firstObject; n++; }
    return n > 1 ? nil : found;
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignProfiles install];
    kept = [NSMutableArray array]; keptData = [NSMutableArray array];
    swap([SovDownload class], @selector(get:extension:part:done:), ^id(id me, NSArray *a, NSString *e, id part, void (^done)(NSArray *)) {
        fetched = a;
        if (!answer) { done(nil); return nil; }
        NSURL *f = [[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:[@"part." stringByAppendingString:e]];
        [NSFileManager.defaultManager createDirectoryAtURL:f.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [answer writeToURL:f atomically:YES]; done(@[f]); return nil;
    });
    swap([SovereignFiles class], @selector(keep:then:), ^(id me, NSArray<NSURL *> *files, void (^then)(NSString *)) {
        for (NSURL *f in files) { [kept addObject:f]; [keptData addObject:[NSData dataWithContentsOfURL:f] ?: NSData.data]; }
        then(nil);
    });

    UIPasteboard *board = [UIPasteboard pasteboardWithUniqueName];       // not the clipboard of this Mac
    swap([UIPasteboard class], @selector(generalPasteboard), ^(id me) { return board; });

    printf("-- numbers and dates\n");
    NSLocale *us = [NSLocale localeWithLocaleIdentifier:@"en_US"], *de = [NSLocale localeWithLocaleIdentifier:@"de_DE"], *jp = [NSLocale localeWithLocaleIdentifier:@"ja_JP"];
    NSMutableArray *bad = [NSMutableArray array];
    NSDictionary *said = @{@0: @"0", @7: @"7", @999: @"999", @1234: @"1.2K", @9849: @"9.8K", @12345: @"12K", @123456: @"123K", @3400000: @"3.4M", @1200000000: @"1.2B", @(-5): @"0"};
    for (NSNumber *n in said) if (![SovShortCount(n.longLongValue, us) isEqual:said[n]]) [bad addObject:[NSString stringWithFormat:@"%@ is %@", n, SovShortCount(n.longLongValue, us)]];
    check(!bad.count, [NSString stringWithFormat:@"short in English %@", [bad componentsJoinedByString:@", "]]);
    check(has(SovShortCount(3400000, de), @"3,4") && has(SovShortCount(3400000, de), @"Mio"), [NSString stringWithFormat:@"and in German: %@", SovShortCount(3400000, de)]);
    check([SovShortCount(12000, jp) isEqual:@"1.2万"], [NSString stringWithFormat:@"and in Japanese: %@", SovShortCount(12000, jp)]);
    NSDate *day = [NSDate dateWithTimeIntervalSince1970:1796515200];      // 2026-12-05, noon in London
    check([SovShortDate(day, us) isEqual:@"12/5/26"] && [SovShortDate(day, de) isEqual:@"05.12.26"] && !SovShortDate(nil, us), [NSString stringWithFormat:@"dates: %@, %@", SovShortDate(day, us), SovShortDate(day, de)]);

    printf("-- flags\n");
    check([SovFlag(@"US") isEqual:@"🇺🇸"] && [SovFlag(@"ie") isEqual:@"🇮🇪"], @"two letters, large or small");
    BOOL none = YES; for (id r in @[@"", @"U", @"USA", @"ZZ", @"XX", @"12", @"u!", @"日本", @"🇺🇸", @5]) if (SovFlag(r)) { none = NO; printf("      %s\n", [r description].UTF8String); }
    check(none && !SovFlag(nil), @"nothing for what is no country");

    printf("-- thumbnails\n");
    AWEUserWorkCollectionViewCell *cell = [[AWEUserWorkCollectionViewCell alloc] initWithFrame:CGRectMake(0, 0, 146, 194)];
    cell.contentView.backgroundColor = [UIColor colorWithRed:0.95 green:0.93 blue:0.85 alpha:1];
    cell.countLabel = text(@"12.3M", CGRectMake(24, 171, 118, 22), 13); cell.countLabel.textColor = UIColor.whiteColor; [cell.contentView addSubview:cell.countLabel];
    give(cell, video(1234, @(1796515200)));
    check(!ours(cell).count && [cell.accessibilityLabel isEqual:@"Video, 9 views"], @"off: TikTok's own");
    set(@"sov_thumbLikes", YES); [cell layoutIfNeeded];
    UILabel *l = ours(cell).firstObject;
    check(ours(cell).count == 1 && has(l.text, SovShortCount(1234, nil)) && !has(l.text, @"\n"), @"on: there at once, likes only");
    set(@"sov_thumbDates", YES); [cell layoutIfNeeded];
    check(ours(cell).count == 1 && has(l.text, SovShortCount(1234, nil)) && has(l.text, SovShortDate(day, nil)), @"and the date, in the same label");
    check(CGRectGetMaxY(l.frame) <= cell.countLabel.frame.origin.y && l.frame.origin.x < 10 && l.frame.origin.y > 100 && CGRectContainsRect(cell.contentView.bounds, l.frame), [NSString stringWithFormat:@"above the play count, at the left: %@", NSStringFromCGRect(l.frame)]);
    check([cell.accessibilityLabel hasPrefix:@"Video, 9 views, "] && has(cell.accessibilityLabel, @"likes, posted "), [NSString stringWithFormat:@"VoiceOver: %@", cell.accessibilityLabel]);
    shot(cell, @"thumb");
    for (int i = 0; i < 20; i++) give(cell, video(i * 1000, @(1796515200)));
    check(ours(cell).count == 1 && ours(cell).firstObject == l && has(l.text, SovShortCount(19000, nil)), @"reused twenty times: one label, the last video");
    check([[cell.accessibilityLabel componentsSeparatedByString:@"posted"] count] == 2, @"and said once");
    give(cell, video(1, @"yesterday"));
    check(has(l.text, @"1") && !has(l.text, @"\n") && has(l.accessibilityLabel, @"1 like"), @"a date that is none is left out");
    give(cell, [AWEAwemeModel new]);
    check(!ours(cell).count && [cell.accessibilityLabel isEqual:@"Video, 9 views"], @"nothing known: nothing there");
    give(cell, nil);
    check(!ours(cell).count, @"no video: nothing there");
    give(cell, video(5, @(1796515200))); set(@"sov_thumbLikes", NO); set(@"sov_thumbDates", NO);
    check(!ours(cell).count && cell.contentView.subviews.count == 1 && [cell.accessibilityLabel isEqual:@"Video, 9 views"], @"off again: gone at once, the words too");

    printf("-- how many videos\n");
    TTKProfileRootComponent *root = [TTKProfileRootComponent new];
    root.view = top(NO); root.profileContext = [TTKProfilePageContext new]; root.profileContext.currentPageUser = [AWEUserModel new];
    root.profileContext.currentPageUser.visibleVideosCount = @1234;
    NSUInteger before = root.view.subviews.count;
    [SovereignProfiles header:root]; pump(0.05);
    check(root.view.subviews.count == before, @"off: nothing");
    set(@"sov_howManyVideos", YES); [root.view layoutIfNeeded]; pump(0.05);
    UILabel *n = count(root.view);
    check(n && !n.hidden && has(n.text, @"234 videos") && n.class == [UILabel class], [NSString stringWithFormat:@"on: %@ at %@", n.text, NSStringFromCGRect(n.frame)]);
    check(n.frame.origin.y >= 106 && CGRectGetMaxY(n.frame) <= 126 && fabs(CGRectGetMidX(n.frame) - 376) < 1, @"between the picture and the buttons");
    check(![root.view hitTest:n.center withEvent:nil] || [root.view hitTest:n.center withEvent:nil] == root.view, @"touches go through");
    shot(root.view, @"top");
    for (int i = 0; i < 10; i++) [SovereignProfiles header:root];
    root.profileContext.currentPageUser.visibleVideosCount = @1; [SovereignProfiles header:root]; [root.view layoutIfNeeded]; pump(0.05);
    check(root.view.subviews.count == before + 1 && [count(root.view).text isEqual:@"1 video"], @"asked often: still one, and one is a video");
    root.profileContext.currentPageUser.visibleVideosCount = @0; [SovereignProfiles header:root];
    check(root.view.subviews.count == before, @"none, or not known: nothing");
    root.profileContext.currentPageUser.visibleVideosCount = @98765; [SovereignProfiles header:root]; pump(0.05);
    set(@"sov_howManyVideos", NO);
    check(root.view.subviews.count == before, @"off again: gone at once");
    set(@"sov_howManyVideos", YES);
    root.view = top(YES); [SovereignProfiles header:root]; [root.view layoutIfNeeded]; pump(0.05); n = count(root.view);
    BOOL free = n && !n.hidden; for (UIView *v in root.view.subviews) if (v != n.superview && CGRectIntersectsRect(v.frame, n.frame)) free = NO;
    check(free && CGRectGetMaxX(n.frame) == 424, [NSString stringWithFormat:@"picture in the middle: at the edge, on nothing %@", NSStringFromCGRect(n.frame)]);
    shot(root.view, @"top-centred");
    NSValue *all = [NSValue valueWithCGRect:CGRectMake(0, 0, 440, 293)];
    check(CGRectIsNull([SovereignProfiles placeFor:CGSizeMake(60, 14) picture:CGRectMake(328, 10, 96, 96) in:all.CGRectValue taken:@[all] rightToLeft:NO]), @"no room: not on top of something");
    check([SovereignProfiles placeFor:CGSizeMake(60, 14) picture:CGRectMake(172, 10, 96, 96) in:all.CGRectValue taken:@[[NSValue valueWithCGRect:CGRectMake(150, 100, 140, 40)]] rightToLeft:YES].origin.x == 16, @"right to left: the other edge");
    NSArray *(^at)(NSArray *) = ^(NSArray *l) { NSMutableArray *o = [NSMutableArray array]; for (NSString *r in l) [o addObject:[NSValue valueWithCGRect:CGRectFromString(r)]]; return o; };
    NSArray *row = at(@[@"{{98,178},{58,37}}", @"{{16,178},{58,37}}", @"{{180,178},{61,37}}"]), *ring = at(@[@"{{320,108},{112,112}}"]);      // as on the phone
    check(CGRectEqualToRect([SovereignProfiles columnFor:CGSizeMake(47, 37) after:row in:all.CGRectValue taken:ring rightToLeft:NO], CGRectMake(265, 178, 47, 37)), @"the numbers at the edge: ours is the fourth");
    check(CGRectGetMinX([SovereignProfiles columnFor:CGSizeMake(60, 37) after:row in:all.CGRectValue taken:ring rightToLeft:NO]) == 257, @"closer when there is less room");
    check(CGRectIsNull([SovereignProfiles columnFor:CGSizeMake(80, 37) after:row in:all.CGRectValue taken:ring rightToLeft:NO]), @"and not at all when there is none");
    check(CGRectIsNull([SovereignProfiles columnFor:CGSizeMake(47, 37) after:at(@[@"{{100,178},{58,37}}", @"{{182,178},{58,37}}"]) in:all.CGRectValue taken:@[] rightToLeft:NO]), @"nor when they stand in the middle");
    check(CGRectGetMaxX([SovereignProfiles columnFor:CGSizeMake(47, 37) after:at(@[@"{{366,178},{58,37}}", @"{{284,178},{58,37}}"]) in:all.CGRectValue taken:@[] rightToLeft:YES]) == 260, @"right to left: on the other side");
    set(@"sov_howManyVideos", NO);

    printf("-- hold a picture\n");
    UIView *w = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 440, 956)];
    AWEUserModel *user = [AWEUserModel new]; user.customID = @"noodle.nook"; user.avatarLarger = [AWEURLModel new];
    user.avatarLarger.URLList = @[@"https://example.com/a.jpeg", @"https://example.com/b.jpeg"];
    BDImageView *small = [[BDImageView alloc] initWithFrame:CGRectMake(0, 0, 96, 96)]; small.image = paint(UIColor.orangeColor, 96); [w addSubview:small];
    set(@"sov_savePictures", NO);
    check(![SovereignProfiles heldPictureOf:user by:hold(small)] && !questions, @"off: TikTok does what it does");
    set(@"sov_savePictures", YES);
    check(![SovereignProfiles heldPictureOf:nil by:hold(small)] && !questions, @"nobody's picture: TikTok's");
    answer = UIImageJPEGRepresentation(paint(UIColor.blueColor, 1080), 0.9);
    check([SovereignProfiles heldPictureOf:user by:hold(small)] && questions == 1 && has(asked, @"@noodle.nook") && !kept.count, [NSString stringWithFormat:@"one question first: %@ %@", asked, why]);
    Hold *still = hold(small); still.at = UIGestureRecognizerStateChanged;
    check([SovereignProfiles heldPictureOf:user by:still] && questions == 1, @"and only one while the finger is down");
    yes();
    check(fetched.count == 1 && [[fetched[0] absoluteString] isEqual:@"https://example.com/a.jpeg"] && kept.count == 1 && [keptData[0] isEqual:answer] && [kept[0].lastPathComponent isEqual:@"@noodle.nook profile picture.jpg"], @"the full-size one, byte for byte");
    check(![NSFileManager.defaultManager fileExistsAtPath:kept[0].path], @"no file stays behind");
    answer = UIImageHEICRepresentation(paint(UIColor.blueColor, 1080));
    [SovereignProfiles heldPictureOf:user by:hold(small)]; yes();
    check(!answer || (kept.count == 2 && [kept[1].pathExtension isEqual:@"png"] && [UIImage imageWithData:keptData[1]].size.width == 1080), @"another format becomes PNG, as large");
    answer = nil; NSUInteger had = kept.count;
    [SovereignProfiles heldPictureOf:user by:hold(small)]; yes();
    check(kept.count == had + 1 && [UIImage imageWithData:keptData.lastObject].size.width == 96, @"not to be had: the one on screen");
    answer = [@"<html>no</html>" dataUsingEncoding:NSUTF8StringEncoding]; had = kept.count;
    [SovereignProfiles heldPictureOf:user by:hold(small)]; yes();
    check(kept.count == had + 1 && [UIImage imageWithData:keptData.lastObject].size.width == 96, @"and also if what came is no picture");

    printf("-- the large picture\n");
    TTKEnlargeAvatarViewController *page = [TTKEnlargeAvatarViewController new];
    page.user = user; page.viewModel = [TTKEnlargeAvatarViewModel new];
    page.avatarContainerView = [[UIView alloc] initWithFrame:CGRectMake(40, 200, 300, 300)]; [page.view addSubview:page.avatarContainerView];
    BDImageView *large = [[BDImageView alloc] initWithFrame:CGRectMake(0, 0, 300, 300)]; large.image = paint(UIColor.greenColor, 300); [page.avatarContainerView addSubview:large];
    BDImageView *cover = [[BDImageView alloc] initWithFrame:CGRectMake(0, 600, 146, 194)]; cover.image = paint(UIColor.redColor, 50); [page.view addSubview:cover];
    for (int i = 0; i < 10; i++) { [SovereignProfiles largePicture:page]; [page.view setNeedsLayout]; [page.view layoutIfNeeded]; }
    check(page.avatarContainerView.gestureRecognizers.count == 1 && !cover.gestureRecognizers.count && !large.gestureRecognizers.count && !page.view.gestureRecognizers.count, @"one recognizer after many layouts, none on other pictures");
    UIGestureRecognizer *g = page.avatarContainerView.gestureRecognizers[0];
    BOOL may = [g.delegate gestureRecognizerShouldBegin:g]; set(@"sov_savePictures", NO);
    check(may && ![g.delegate gestureRecognizerShouldBegin:g], @"it does not begin when the switch is off"); set(@"sov_savePictures", YES);
    answer = UIImageJPEGRepresentation(paint(UIColor.blueColor, 1080), 0.9); questions = 0; fetched = nil;
    [(id)g.delegate performSelector:@selector(p_held:) withObject:hold(page.avatarContainerView)]; yes();
    check(questions == 1 && fetched.count == 1 && [keptData.lastObject isEqual:answer], @"saves the full-size one");
    page.viewModel.showSocialAvatar = YES; fetched = nil;
    [(id)g.delegate performSelector:@selector(p_held:) withObject:hold(page.avatarContainerView)]; yes();
    check(!fetched && [UIImage imageWithData:keptData.lastObject].size.width == 300, @"a drawn one on screen: that one, not the photo");

    printf("-- the text under a profile\n");
    TTKBioSignatureContainerView *bio = [TTKBioSignatureContainerView new]; [w addSubview:bio];
    bio.bioLabel = text(@"I cook noodles and... more", CGRectZero, 14);
    TTKProfileBIOSignatureComponent *whose = [TTKProfileBIOSignatureComponent new]; whose.bioTouchAreaView = bio; whose.signature = @" I cook noodles and 🍜\nask me ";
    questions = 0; set(@"sov_copyBios", NO);
    check(![SovereignProfiles heldBio:bio by:hold(bio)] && !questions, @"off: TikTok's, which translates");
    set(@"sov_copyBios", YES);
    check([SovereignProfiles heldBio:bio by:hold(bio)] && [why isEqual:bio.bioLabel.text], @"what the label says, if nothing else is known");
    [SovereignProfiles bioOf:whose]; UIPasteboard.generalPasteboard.string = @"before";
    check([SovereignProfiles heldBio:bio by:hold(bio)] && questions == 2 && [UIPasteboard.generalPasteboard.string isEqual:@"before"], [NSString stringWithFormat:@"asked first: %@", asked]);
    yes();
    check([UIPasteboard.generalPasteboard.string isEqual:@"I cook noodles and 🍜\nask me"], @"all of it, not the part before \"more\"");
    Hold *up = hold(bio); up.at = UIGestureRecognizerStateEnded;
    check([SovereignProfiles heldBio:bio by:up] && questions == 2, @"letting go asks nothing");
    check(!bio.gestureRecognizers.count, @"no recognizer of ours, so links stay as they are");
    whose.signature = @""; bio.bioLabel.text = @" ";
    check(![SovereignProfiles heldBio:bio by:hold(bio)] && questions == 2, @"no text: TikTok's");

    printf("-- longer\n");
    AWEProfileEditTextViewController *edit = [AWEProfileEditTextViewController new]; edit.itemModel = [AWEProfileEditItemModel new];
    edit.itemModel.type = 4; NSInteger b = [SovereignProfiles bioLength:80 on:edit];
    edit.itemModel.type = 1; NSInteger name = [SovereignProfiles bioLength:30 on:edit]; edit.itemModel.type = 2; NSInteger handle = [SovereignProfiles bioLength:24 on:edit];
    check(b == 222 && name == 30 && handle == 24, @"the bio, and not the name or the @name");
    edit.itemModel.type = 4;
    check([SovereignProfiles bioLength:300 on:edit] == 300 && [SovereignProfiles commentLength:200] == 500 && [SovereignProfiles commentLength:600] == 600, @"never shorter than TikTok's");
    set(@"sov_longBio", NO); set(@"sov_longComments", NO);
    check([SovereignProfiles bioLength:80 on:edit] == 80 && [SovereignProfiles commentLength:200] == 200, @"off: TikTok's");

    printf("-- on a video\n");
    AWEPlayInteractionAuthorElement *e = [AWEPlayInteractionAuthorElement new];
    e.model = [AWEAwemeModel new]; e.model.region = @"IE";
    e.viewModel = [AWEPlayInteractionAuthorElementViewModel new]; e.viewModel.currentUser = user; user.nickname = @"Noodle Nook";
    e.authorButton = [AWEPlayInteractionAuthorUserNameButton new]; e.authorButton.authorLabel = text(@"", CGRectZero, 15); [e.authorButton addSubview:e.authorButton.authorLabel];
    [e.authorButton setContentCompressionResistancePriority:250 forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *ago = text(@"2d ago", CGRectZero, 13); [ago setContentCompressionResistancePriority:1000 forAxis:UILayoutConstraintAxisHorizontal];
    e.stackView = [[UIStackView alloc] initWithArrangedSubviews:@[e.authorButton, ago]]; e.stackView.spacing = 4; e.stackView.alignment = UIStackViewAlignmentCenter;
    UIView *area = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 328, 22)]; area.backgroundColor = UIColor.darkGrayColor; [area addSubview:e.stackView];
    e.stackView.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[[e.stackView.leadingAnchor constraintEqualToAnchor:area.leadingAnchor], [e.stackView.centerYAnchor constraintEqualToAnchor:area.centerYAnchor], [e.stackView.trailingAnchor constraintLessThanOrEqualToAnchor:area.trailingAnchor]]];
    NSString *(^shown)(void) = ^{ return e.authorButton.authorLabel.text; };
    [e updateAuthorLabel]; [SovereignProfiles flagOn:e];
    check([shown() isEqual:@"Noodle Nook"] && e.stackView.arrangedSubviews.count == 2, @"off: the name, and no flag");
    set(@"sov_handles", YES);
    check([shown() isEqual:@"@noodle.nook"], @"handles: the @name, on the video that is there already");
    check([[SovereignProfiles name:@"" on:e] isEqual:@""], @"an ad without an account stays without a name");
    user.customID = nil; [e updateAuthorLabel]; check([shown() isEqual:@"Noodle Nook"], @"no handle known: the name"); user.customID = @"noodle.nook";
    set(@"sov_handles", NO); check([shown() isEqual:@"Noodle Nook"], @"off again: the name at once");
    set(@"sov_postedFlag", YES); [area layoutIfNeeded];
    UILabel *flag = [area viewWithTag:666];
    check(flag.class == [UILabel class] && [flag.text isEqual:@"🇮🇪"] && flag.text.length > 2 && has(flag.accessibilityLabel, @"Posted from "), [NSString stringWithFormat:@"flag: %@ (%@)", flag.text, flag.accessibilityLabel]);
    check(e.stackView.arrangedSubviews[1] == flag && e.stackView.arrangedSubviews[2] == ago, @"right behind the name, before the time");
    shot(area, @"name");
    user.nickname = @"Somebody with a name that is much too long for one line of a video on a phone"; [e updateAuthorLabel]; [area setNeedsLayout]; [area layoutIfNeeded];
    check(!CGRectIntersectsRect(flag.frame, e.authorButton.frame) && CGRectGetMaxX(ago.frame) <= 328.5 && flag.frame.size.width > 10, [NSString stringWithFormat:@"a long name gets shorter, the flag is not on it: name to %.0f, flag from %.0f", CGRectGetMaxX(e.authorButton.frame), flag.frame.origin.x]);
    shot(area, @"name-long");
    for (NSString *r in @[@"US", @"IE", @"JP"]) { e.model.region = r; [SovereignProfiles flagOn:e]; }
    check(e.stackView.arrangedSubviews.count == 3 && [flag.text isEqual:@"🇯🇵"], @"the next videos: one flag, the right one");
    e.model.region = @"ZZ"; [SovereignProfiles flagOn:e]; check(![area viewWithTag:666] && e.stackView.arrangedSubviews.count == 2, @"no such country: no flag, nor the last one");
    e.model.region = @"US"; [SovereignProfiles flagOn:e]; e.authorButton.hidden = YES; [SovereignProfiles flagOn:e]; check(![area viewWithTag:666], @"no name: no flag");
    e.authorButton.hidden = NO; [SovereignProfiles flagOn:e]; BOOL there = [area viewWithTag:666] != nil; set(@"sov_postedFlag", NO);
    check(there && ![area viewWithTag:666] && e.stackView.subviews.count == 2, @"off again: gone at once");

    printf("-- settings\n");
    check([SovereignManager on:@"sov_savePictures"] && ![SovereignManager on:@"sov_thumbLikes"], @"the switches are the ones of the catalogue");
    printf("%s\n", failed ? "FAILED" : "all good");
    return failed ? 1 : 0;
} }
