#import "SovereignPlaying.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"
#import "SovereignSave.h"
#import <objc/message.h>
#import <objc/runtime.h>

static const NSInteger kEye = 999;                     // other parts look for it by this number
static const CGFloat kPhotoDrop = 36;                  // a photo post says "1/4" in that corner
static char kShifted, kNormalFor, kPicked, kClearOf, kControls, kSent;

static BOOL sovNear(double a, double b) { return fabs(a - b) < 0.011; }

@implementation SovereignPlaying

+ (void)install {
    // Out of For You only, and never out of TikTok: a LIVE from a profile, a message or the LIVE tab opens.
    // Somebody you follow is on purpose: a LIVE of theirs that is missing looks like a mistake.
    [SovereignFeedFilter addRule:^SovereignReason *(id model) {
        return [SovereignManager on:@"sov_noLive"] && sovIsLive(model) && sovInteger(sovValue(model, @"author"), @"followStatus") <= 0 ? [SovereignReason text:@"A LIVE" source:@"feed.live"] : nil;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:SovPlayerShownNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [self cameUp:n.object]; }];
}

#pragma mark - One speed

// What was chosen in the settings, or 0 for TikTok's own way.
static double sovOneSpeed(void) {
    if (![SovereignManager on:@"sov_oneSpeed"]) return 0;
    id kept = [NSUserDefaults.standardUserDefaults objectForKey:@"sov_oneSpeedRate"];
    double r = [kept isKindOfClass:NSNumber.class] ? [kept doubleValue] : 1;
    return r >= 0.25 && r <= 3 && !sovNear(r, 1) ? r : 0;
}
static id sovVideoOf(id service) { return sovValue(sovValue(service, @"sharedSourceInfoService"), @"awemeModel"); }
static BOOL sovKept(id model) {
    NSString *who = sovString(sovValue(model, @"author"), @"userID");
    return who && [SovereignManager on:@"sov_player_keep"] && [SovereignPlayer creatorRates][who] != nil;
}

// 1 is what TikTok sets when nobody asked for anything. Every other speed is somebody's: a pick
// from the menu, a finger held down, a speed from Playback.
+ (double)rate:(double)asked for:(id)service {
    double one = sovOneSpeed();
    if (!one || !sovNear(asked, 1)) return asked;
    id model = sovVideoOf(service);
    NSString *item = sovString(model, @"itemID");
    if (sovKept(model) || (item && [objc_getAssociatedObject(service, &kNormalFor) isEqual:item])) return asked;
    objc_setAssociatedObject(service, &kShifted, @(one), OBJC_ASSOCIATION_RETAIN);
    return one;
}

// "Normal" in TikTok's menu has to be possible, and is the same 1. It comes from the speed that
// was playing, ours or one picked before; a finger that lets go comes from the 2 it started itself.
+ (void)picking:(double)rate in:(id)service {
    double one = sovOneSpeed(), now = [sovValue(service, @"playbackRate") doubleValue];
    if (!one) return;
    NSString *item = sovString(sovVideoOf(service), @"itemID");
    NSArray *before = objc_getAssociatedObject(service, &kPicked);
    BOOL picked = item && [before.firstObject isEqual:item] && sovNear([before.lastObject doubleValue], now);
    BOOL already = item && [objc_getAssociatedObject(service, &kNormalFor) isEqual:item];
    BOOL normal = sovNear(rate, 1) && (already || picked || sovNear(now, one));
    objc_setAssociatedObject(service, &kNormalFor, normal ? item : nil, OBJC_ASSOCIATION_RETAIN);
    objc_setAssociatedObject(service, &kPicked, item && !normal ? @[item, @(rate)] : nil, OBJC_ASSOCIATION_RETAIN);
}

// TikTok gets the next videos ready long before they are seen, some of them before the switch
// was touched. Only a speed nobody chose is put right.
+ (void)cameUp:(SovereignPlayer *)player {
    id p = player.player;
    id service = [p respondsToSelector:@selector(speedControlService)] ? [p speedControlService] : nil;
    SEL set = @selector(setPlaybackRate:);
    if (![service respondsToSelector:set] || sovKept(sovValue(p, @"model"))) return;
    double now = player.rate, one = sovOneSpeed(), ours = [objc_getAssociatedObject(service, &kShifted) doubleValue];
    if (!sovNear(now, 1) && !(ours && sovNear(now, ours))) return;
    objc_setAssociatedObject(service, &kShifted, one ? @(one) : nil, OBJC_ASSOCIATION_RETAIN);
    if (sovNear(now, one ?: 1) || [self rate:1 for:service] != (one ?: 1)) return;
    ((void (*)(id, SEL, double))objc_msgSend)(service, set, one ?: 1);
}

#pragma mark - The buttons in the corner

+ (UIButton *)eyeIn:(UIView *)cell {
    for (UIView *v in cell.subviews) if (v.tag == kEye && [v isKindOfClass:UIButton.class]) return (UIButton *)v;
    return nil;
}
+ (BOOL)clear:(UIView *)cell { return objc_getAssociatedObject(cell, &kClearOf) != nil; }

static void sovFaceOf(UIButton *eye, BOOL cleared) {
    [eye setImage:[UIImage systemImageNamed:cleared ? @"eye.slash" : @"eye"] forState:UIControlStateNormal];
    eye.accessibilityLabel = cleared ? @"Show everything on the video" : @"Clear the screen";
    eye.alpha = cleared ? 0.5 : 1;
}

static id sovModelOn(UIView *cell) { return sovValue(sovValue(cell, @"viewController"), @"model"); }

// What was hidden is remembered with the cell: by the time it gets another video, TikTok may
// have given it another page as well, and the old one would stay empty wherever it goes.
+ (void)set:(BOOL)cleared on:(UIView *)cell {
    id controls = cleared ? sovValue(sovValue(cell, @"viewController"), @"interactionController") : objc_getAssociatedObject(cell, &kControls);
    SEL hide = NSSelectorFromString(@"hideAllElements:exceptArray:");     // TTKFeedInteractionContainerElement
    BOOL can = [controls respondsToSelector:hide];
    if (can) ((void (*)(id, SEL, BOOL, id))objc_msgSend)(controls, hide, cleared, nil);
    cleared = cleared && can;
    objc_setAssociatedObject(cell, &kControls, cleared ? controls : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(cell, &kClearOf, cleared ? sovString(sovModelOn(cell), @"itemID") ?: @"" : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [SovereignSave buttonIn:cell].hidden = cleared;
    UIButton *eye = [self eyeIn:cell];
    if (eye) sovFaceOf(eye, cleared);
}

+ (void)addEyeTo:(UIView *)cell {
    __weak UIView *weak = cell;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *a) {
        UIView *on = weak;
        if (on) [SovereignPlaying set:![SovereignPlaying clear:on] on:on];
    }]];
    b.tag = kEye;
    b.tintColor = UIColor.whiteColor;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    sovFaceOf(b, NO);
    [cell addSubview:b];
    UILayoutGuide *safe = cell.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [b.topAnchor constraintEqualToAnchor:safe.topAnchor constant:50],
        [b.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-10],
        [b.widthAnchor constraintEqualToConstant:30], [b.heightAnchor constraintEqualToConstant:30],
    ]];
}

+ (void)dress:(UIView *)cell model:(id)model {
    if (![cell isKindOfClass:UIView.class]) return;
    model = model ?: sovModelOn(cell);
    BOOL video = sovIsVideo(model) && !sovIsLive(model);          // cards and LIVE have corners of their own
    BOOL eye = video && [SovereignManager on:@"sov_eyeButton"], save = video && [SovereignManager on:@"sov_saveButton"];
    NSString *clear = objc_getAssociatedObject(cell, &kClearOf);
    if (clear && !(eye && [clear isEqual:sovString(model, @"itemID")])) [self set:NO on:cell];
    if (!eye) [[self eyeIn:cell] removeFromSuperview];
    else if (![self eyeIn:cell]) [self addEyeTo:cell];
    if (save) [SovereignSave addButtonTo:cell];
    else [[SovereignSave buttonIn:cell] removeFromSuperview];
    UIButton *b = [SovereignSave buttonIn:cell];
    b.hidden = [self clear:cell];
    b.transform = [self eyeIn:cell].transform = CGAffineTransformMakeTranslation(0, sovValue(model, @"photoAlbum") ? kPhotoDrop : 0);
}

#pragma mark - Links in your browser

static void (^sovOpen)(NSURL *, void (^)(BOOL));
+ (void (^)(NSURL *, void (^)(BOOL)))openLink {
    return sovOpen ?: ^(NSURL *link, void (^done)(BOOL)) { [UIApplication.sharedApplication openURL:link options:@{} completionHandler:done]; };
}
+ (void)setOpenLink:(void (^)(NSURL *, void (^)(BOOL)))open { sovOpen = [open copy]; }

static NSString *sovQuery(NSURL *url, NSString *name) {
    if (!url) return nil;
    for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems) if ([q.name isEqual:name] && q.value.length) return q.value;
    return nil;
}
static NSURL *sovWeb(NSString *text) {
    NSURL *u = text.length ? [NSURL URLWithString:text] : nil;
    return u.host.length && ([u.scheme.lowercaseString isEqual:@"https"] || [u.scheme.lowercaseString isEqual:@"http"]) ? u : nil;
}
static BOOL sovTikToks(NSURL *u) {
    NSArray<NSString *> *parts = [u.host.lowercaseString componentsSeparatedByString:@"."];
    NSString *name = parts.count > 1 ? parts[parts.count - 2] : parts.firstObject;
    return [name hasPrefix:@"tiktok"] || [@[@"musical", @"byteoversea", @"ibytedtos", @"ibyteimg", @"bytedance", @"bytednsdoc", @"ttwstatic", @"snssdk"] containsObject:name];
}
// Signing in and paying end with the page telling TikTok how it went. In another browser that
// answer is lost, so when in doubt a page stays.
static BOOL sovAnswersTikTok(NSURL *u) {
    NSString *where = [[u.host stringByAppendingString:u.path ?: @""] lowercaseString];
    for (NSString *word in @[@"passport", @"oauth", @"login", @"signin", @"sign_in", @"sign-in", @"authoriz", @"authenticat", @"account", @"appleid.", @"webauthn", @"captcha", @"verif", @"checkout", @"payment", @"3ds", @"paypal", @"venmo"])
        if ([where containsString:word]) return YES;
    return NO;
}

+ (NSURL *)outside:(id)origin {
    NSURL *from = [origin isKindOfClass:NSURL.class] ? origin : [origin isKindOfClass:NSString.class] ? [NSURL URLWithString:origin] : nil;
    NSURL *web = sovWeb(sovQuery(from, @"url")) ?: sovWeb(from.absoluteString);
    // A link in a bio goes over a page of TikTok's that only passes on: tiktok.com/link/v2?target=
    if (web && sovTikToks(web) && [web.path hasPrefix:@"/link"]) web = sovWeb(sovQuery(web, @"target"));
    return web && !sovTikToks(web) && !sovAnswersTikTok(web) ? web : nil;
}

// Once it is on screen: before that TikTok may only be getting a page ready.
+ (void)pageCameUp:(UIViewController *)page {
    if (![SovereignManager on:@"sov_ownBrowser"] || objc_getAssociatedObject(page, &kSent)) return;
    NSString *kind = NSStringFromClass([page class]);
    for (NSString *own in @[@"PIPO", @"TTKEC", @"Donation", @"Game"]) if ([kind containsString:own]) return;      // money, and games
    NSURL *link = [self outside:sovValue(page, @"originURL")];
    UINavigationController *nav = page.navigationController;
    BOOL pushed = nav.viewControllers.count > 1 && nav.topViewController == page;
    UIViewController *shown = pushed ? nil : nav.viewControllers.count == 1 && nav.topViewController == page ? nav : page;
    BOOL alone = shown.presentingViewController && shown.presentingViewController.presentedViewController == shown;
    if (!link || !(pushed || alone)) return;             // part of a page of TikTok's: there is nothing to close
    objc_setAssociatedObject(page, &kSent, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.openLink(link, ^(BOOL opened) {
        if (!opened) return;                             // then TikTok's page is better than none
        if (pushed) { if (nav.topViewController == page) [nav popViewControllerAnimated:NO]; }
        else [shown.presentingViewController dismissViewControllerAnimated:NO completion:nil];
    });
}
@end
