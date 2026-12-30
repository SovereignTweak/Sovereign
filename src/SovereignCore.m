#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignInspector.h"
#import "SovereignFeed.h"
#import "SovereignGood.h"
#import "SovereignListen.h"
#import <objc/message.h>
#import <objc/runtime.h>

#pragma mark - Safe KVC

id sovValue(id obj, NSString *key) {
    if (!obj) return nil;
    @try {
        id v = [obj valueForKey:key];
        return v == (id)[NSNull null] ? nil : v;
    } @catch (__unused NSException *e) {
        [SovereignInspector logOnce:[NSString stringWithFormat:@"no property: %@.%@", [obj class], key]];
        return nil;
    }
}

NSString *sovString(id obj, NSString *key) {
    id v = sovValue(obj, key);
    return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}

BOOL sovBool(id obj, NSString *key) {
    id v = sovValue(obj, key);
    return [v isKindOfClass:[NSNumber class]] && [v boolValue];
}

NSInteger sovInteger(id obj, NSString *key) {
    id v = sovValue(obj, key);
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

BOOL sovIsVideo(id model) {
    NSString *item = sovString(model, @"itemID");
    for (NSUInteger i = 0; i < item.length; i++) {
        unichar c = [item characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return item != nil;
}

NSString *sovDuration(double seconds) {
    long s = isfinite(seconds) && seconds > 0 ? lround(seconds) : 0, m = s / 60, h = m / 60;
    if (!m) return [NSString stringWithFormat:@"%lds", s];
    if (m < 10 && s % 60) return [NSString stringWithFormat:@"%ldm %lds", m, s % 60];
    if (!h) return [NSString stringWithFormat:@"%ldm", m];
    return m % 60 ? [NSString stringWithFormat:@"%ldh %ldm", h, m % 60] : [NSString stringWithFormat:@"%ldh", h];
}

//   -[TTKCViewComponent setHidden:forReason:animation:]  v36@0:8B16@20@28   (48.3.0)
void sovHideElement(id element, BOOL hide) {
    static char kOurs;
    BOOL ours = [objc_getAssociatedObject(element, &kOurs) boolValue];
    if (!element || (!hide && !ours)) return;      // never touch what we did not hide
    objc_setAssociatedObject(element, &kOurs, hide ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL sel = NSSelectorFromString(@"setHidden:forReason:animation:");
    if ([element respondsToSelector:sel]) {
        ((void (*)(id, SEL, BOOL, id, id))objc_msgSend)(element, sel, hide, @"sovereign", nil);
        return;
    }
    id v = sovValue(element, @"view");
    if ([v isKindOfClass:[UIView class]]) ((UIView *)v).hidden = hide;
}

void sovOwnBar(UINavigationController *nav) {
    UINavigationBarAppearance *still = [UINavigationBarAppearance new], *edge = [UINavigationBarAppearance new];
    [still configureWithDefaultBackground];
    [edge configureWithTransparentBackground];
    for (UINavigationBarAppearance *a in @[still, edge]) {
        a.titleTextAttributes = a.largeTitleTextAttributes = @{NSForegroundColorAttributeName: UIColor.labelColor};
    }
    nav.navigationBar.standardAppearance = nav.navigationBar.compactAppearance = still;
    nav.navigationBar.scrollEdgeAppearance = edge;
}
UINavigationController *sovNav(UIViewController *root) {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    sovOwnBar(nav);
    return nav;
}

#pragma mark - Verdict

// The anchor types TikTok's own -[TikTokECommerceModuleService isECProductAnchor:]
// (6, 33, 35) and -isECShopAnchor: (89) accept. Same in 45.9.0 and 48.3.0.
static BOOL sovIsShopAnchorType(NSInteger type) {
    return type == 6 || type == 33 || type == 35 || type == 89;
}

static BOOL sovIsShopLink(NSString *link) {
    if (!link.length) return NO;
    NSString *s = link.lowercaseString;
    for (NSString *mark in @[@"://ec/", @"://ec?", @"//acshop", @"__ec", @"ecmall", @"/pdp", @"shop.tiktok.com"]) {
        if ([s containsString:mark]) return YES;
    }
    return [s hasSuffix:@"://ec"];
}

// What a Shop anchor sells. Its extra field is a JSON array of products, each with
// its own extra holding another JSON string, and the real title is in there. The
// outer keyword is only a fallback: sellers put things like "Low Stock" in it.
static NSString *sovProductName(id anchor) {
    NSData *raw = [sovString(anchor, @"extra") dataUsingEncoding:NSUTF8StringEncoding];
    id list = raw ? [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil] : nil;
    id item = [list isKindOfClass:[NSArray class]] ? [list firstObject] : list;
    if ([item isKindOfClass:[NSDictionary class]]) {
        id inner = item[@"extra"];
        if ([inner isKindOfClass:[NSString class]]) {
            inner = [NSJSONSerialization JSONObjectWithData:[inner dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        }
        for (id name in @[[inner isKindOfClass:[NSDictionary class]] ? inner[@"title"] ?: @"" : @"", item[@"keyword"] ?: @""]) {
            if ([name isKindOfClass:[NSString class]] && [name length]) {
                return [name length] > 80 ? [[name substringToIndex:78] stringByAppendingString:@"\u2026"] : name;
            }
        }
    }
    return sovString(anchor, @"keyword");
}

// One strong phrase is enough. Weak ones appear in ordinary captions too, so two
// are needed.
static NSString *sovPitchInCaption(NSString *caption) {
    if (!caption.length) return nil;
    static NSArray<NSString *> *strong, *weak;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        strong = @[@"#tiktokshop", @"#ttshop", @"#shopwithtiktok", @"#tiktokmademebuyit", @"#sponsored",
                   @"#commissionearned", @"#commissionsearned", @"#affiliate",
                   @"#dealsforyou", @"#giftedbybrand", @"orange cart", @"yellow basket", @"yellow cart"];
        weak = @[@"tiktok shop", @"pricing mistake", @"pricing error", @"price mistake", @"price error",
                 @"price glitch", @"pricing glitch", @"glitch price", @"messed up the price", @"wrong price",
                 @"before they fix", @"run don't walk", @"run don\u2019t walk", @"link below", @"tap the link",
                 @"flash sale", @"selling out", @"sold out", @"back in stock", @"restock", @"free shipping",
                 @"% off", @"coupon", @"add to cart", @"grab yours", @"get yours", @"while it lasts",
                 @"while supplies last", @"#deal", @"#sale", @"#ad ", @"#paidpartner"];
    });
    NSString *s = [caption.lowercaseString stringByAppendingString:@" "];
    NSMutableArray *hits = [NSMutableArray array];
    // Somebody who writes every hashtag there is wants to be seen, and the Shop's are only two of forty. The
    // same goes for #PaidPartnership: TikTok's own label says whether it's true (tests/backtest: 18 of 18 were not).
    BOOL pile = [s componentsSeparatedByString:@"#"].count > 21;
    for (NSString *p in strong) if ([s containsString:p]) { if (!pile || ![p hasPrefix:@"#"]) return p; [hits addObject:p]; break; }
    for (NSString *p in weak) if ([s containsString:p]) [hits addObject:[p stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]];
    return hits.count >= 2 ? [hits componentsJoinedByString:@"\" and \""] : nil;
}

// A LIVE in the feed is an ordinary video model of type 101 with the room in cellRoom
// (AWELiveFollowFeedCellModel.liveRoomRawData). It carries no commerceModel, no
// anchors and no label, so nothing that spots a Shop video works on it.
BOOL sovIsLive(id aweme) {
    return sovInteger(aweme, @"awemeType") == 101 || sovValue(aweme, @"cellRoom") != nil;
}
NSString *sovLiveRoom(id aweme) {
    id raw = sovValue(sovValue(aweme, @"cellRoom"), @"liveRoomRawData") ?: sovValue(aweme, @"liveRoomRawData");
    if ([raw isKindOfClass:[NSDictionary class]] && [NSJSONSerialization isValidJSONObject:raw]) raw = [NSJSONSerialization dataWithJSONObject:raw options:0 error:nil];
    if ([raw isKindOfClass:[NSData class]]) raw = [[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding];
    return [raw isKindOfClass:[NSString class]] && [raw length] ? raw : nil;
}
// has_commerce_goods is what TikTok's own LIVE code asks before it shows the shopping bag.
static BOOL sovLiveSells(id aweme) {
    if (sovBool(aweme, @"isLiveHasProducts")) return YES;
    NSString *room = sovLiveRoom(aweme);
    if (room) return [room rangeOfString:@"\"has_commerce_goods\"\\s*:\\s*(true|1)" options:NSRegularExpressionSearch].length > 0;
    id model = sovValue(aweme, @"liveRoomModel");      // HTSLiveRoom
    return model && sovBool(model, @"hasCommerceGoods");
}

@interface SovereignBoost ()
@property (nonatomic, readwrite, copy) NSString *region;
@property (nonatomic, readwrite) long long target;
@property (nonatomic, readwrite, strong) NSDate *ends;
@end
@implementation SovereignBoost
@end

// [{region, endTime, targetVV}]: TikTok's internal "heating" record. The numbers
// come as numbers or as text.
static NSArray<SovereignBoost *> *sovBoosts(id aweme) {
    id list = sovValue(aweme, @"boostInfo");
    if (![list isKindOfClass:[NSArray class]]) return @[];
    double (^number)(id, NSString *) = ^double(id entry, NSString *key) {
        id v = sovValue(entry, key);
        double d = [v isKindOfClass:[NSNumber class]] || [v isKindOfClass:[NSString class]] ? [v doubleValue] : 0;
        return isfinite(d) && d > 0 && d < 1e15 ? d : 0;
    };
    NSMutableArray *out = [NSMutableArray array];
    for (id entry in (NSArray *)list) {
        SovereignBoost *b = [SovereignBoost new];
        b.region = sovString(entry, @"region");
        b.target = (long long)number(entry, @"targetVV");
        double end = number(entry, @"endTime");
        if (end) b.ends = [NSDate dateWithTimeIntervalSince1970:end];
        [out addObject:b];
    }
    return out;
}

@interface SovereignVerdict ()
@property (nonatomic, readwrite) SovSignal signals;
@property (nonatomic, readwrite, copy) NSString *headline;
@property (nonatomic, readwrite, copy) NSArray<NSString *> *reasons;
@property (nonatomic, readwrite, copy) NSArray<SovereignBoost *> *boosts;
@end

@implementation SovereignVerdict

+ (instancetype)verdictForModel:(id)aweme {
    if (!aweme) return nil;
    static char kVerdict;
    SovereignVerdict *v = objc_getAssociatedObject(aweme, &kVerdict);
    if (!v) {
        v = [self p_judge:aweme];
        objc_setAssociatedObject(aweme, &kVerdict, v, OBJC_ASSOCIATION_RETAIN);
    }
    return v;
}

+ (instancetype)p_judge:(id)aweme {
    SovSignal sig = 0;
    NSMutableArray *why = [NSMutableArray array];
    id commerce = sovValue(aweme, @"commerceModel");

    id payload = sovValue(aweme, @"originAdInfo");
    if (sovBool(aweme, @"isAds") || (payload && !sovBool(payload, @"isEmpty"))) {
        sig |= SovSignalAd;
        [why addObject:@"TikTok showed you this as an ad"];
    }
    if (sovBool(aweme, @"isSoftAds")) {
        sig |= SovSignalSoftAd;
        [why addObject:@"TikTok calls this a \"soft ad\""];
    }
    if (sovBool(commerce, @"isPseudoAd")) {
        sig |= SovSignalPseudoAd;
        [why addObject:@"Someone paid for this video, but TikTok treats it like a normal one"];
    }

    id extras = sovValue(aweme, @"i18nAnchorsExtras");
    BOOL shop = sovBool(extras, @"isEcVideo") || sovInteger(extras, @"productCount") > 0;
    NSString *product = nil;
    id anchors = sovValue(aweme, @"i18nAnchors");
    if ([anchors isKindOfClass:[NSArray class]]) {
        for (id a in (NSArray *)anchors) {
            // AWEI18nAnchorModel. It has url / schema / deepLink / universalLink,
            // and none of openURL / webURL / mpURL.
            if (sovIsShopAnchorType(sovInteger(a, @"type")) || sovIsShopLink(sovString(a, @"schema")) ||
                sovIsShopLink(sovString(a, @"url")) || sovIsShopLink(sovString(a, @"deepLink"))) {
                shop = YES;
                product = product ?: sovProductName(a);
            }
        }
    }
    if (shop) {
        sig |= SovSignalShop;
        [why addObject:product ? [@"Sells a TikTok Shop product: " stringByAppendingString:product]
                               : @"Sells a TikTok Shop product"];
    }

    // "movewjack earns commission" sits on the Shop panel, one tap away from view.
    NSString *label = sovString(commerce, @"bcLabelTestText") ?:
                      sovString(sovValue(extras, @"panelTopDisclosureLabel"), @"displayText");
    if (label || sovInteger(commerce, @"brandedContentType") > 0) {
        sig |= SovSignalDisclosed;
        [why addObject:label ? [NSString stringWithFormat:@"Disclosure label: \"%@\"", label]
                             : @"Marked as branded content"];
    }
    // The creator paid for reach with TikTok's Promote. AWEBoostTagModel: boostType 1
    // with a label is what TikTok itself draws the "Promoted" tag from.
    id promoted = sovValue(aweme, @"boostTagInfo");
    if (sovInteger(promoted, @"boostType") == 1 && sovString(promoted, @"label")) {
        sig |= SovSignalDisclosed;
        [why addObject:[NSString stringWithFormat:@"TikTok labels it \"%@\"", sovString(promoted, @"label")]];
    }

    NSString *pitch = sovPitchInCaption(sovString(aweme, @"descriptionString"));
    if (pitch) {
        sig |= SovSignalPromoText;
        [why addObject:[NSString stringWithFormat:@"Caption says \"%@\"", pitch]];
    }

    if (sovIsLive(aweme)) {
        sig |= SovSignalLive;
        if (sovLiveSells(aweme)) {
            sig |= SovSignalLiveShop;
            [why addObject:@"A LIVE with products for sale"];
        }
    }

    NSArray *boosts = sovBoosts(aweme);
    if (boosts.count) sig |= SovSignalHeated;

    SovereignVerdict *v = [self new];
    v.signals = sig;
    v.reasons = why;
    v.boosts = boosts;
    v.headline = (sig & (SovSignalAd | SovSignalSoftAd)) ? @"Ad"
               : (sig & SovSignalPseudoAd)  ? @"Disguised ad"
               : (sig & SovSignalLiveShop)  ? @"LIVE shopping"
               : (sig & SovSignalShop)      ? @"Shop video"
               : (sig & SovSignalDisclosed) ? @"Paid content"
               : (sig & SovSignalPromoText) ? @"The caption sounds like a sales pitch"
               : (sig & SovSignalHeated)    ? @"Boosted by TikTok"
                                            : @"This video isn\u2019t selling anything";
    return v;
}

- (BOOL)isCommercial {
    return (self.signals & ~SovSignalNeutral) != 0;
}

- (BOOL)shouldDrop {
    SovSignal s = self.signals;
    if ([SovereignFeedFilter onlyAds]) return NO;
    if ((s & (SovSignalAd | SovSignalSoftAd)) && [SovereignManager on:@"sov_ads"]) return YES;
    if ((s & (SovSignalPseudoAd | SovSignalDisclosed)) && [SovereignManager on:@"sov_dropDisguised"]) return YES;
    if ((s & SovSignalShop) && [SovereignManager on:@"sov_skipShopVideos"]) return YES;
    if ((s & SovSignalLiveShop) && [SovereignManager on:@"sov_dropLiveShop"]) return YES;
    if ((s & SovSignalPromoText) && [SovereignManager on:@"sov_dropPromoText"]) return YES;
    return NO;
}

@end

#pragma mark - Bus

NSNotificationName const SovVideoShownNotification = @"SovVideoShown";
NSNotificationName const SovVideoBlockedNotification = @"SovVideoBlocked";

static void sovPost(NSNotificationName name, NSDictionary *info) {
    dispatch_block_t post = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:name object:nil userInfo:info];
    };
    if ([NSThread isMainThread]) post(); else dispatch_async(dispatch_get_main_queue(), post);
}

@implementation SovereignReason
+ (instancetype)text:(NSString *)text source:(NSString *)source {
    if (!text.length) return nil;
    SovereignReason *r = [self new];
    r->_text = [text copy];
    r->_source = [source copy];
    return r;
}
@end

@implementation SovereignBus
+ (void)postShown:(id)model forYou:(BOOL)forYou {
    if (model) sovPost(SovVideoShownNotification, @{@"model": model, @"forYou": @(forYou)});
}
+ (void)postShown:(id)model { [self postShown:model forYou:YES]; }
+ (void)postBlocked:(id)model reason:(SovereignReason *)reason where:(NSString *)where {
    SovereignVerdict *verdict = [SovereignVerdict verdictForModel:model];
    if (!verdict || [reason.source isEqual:@"feed.onlyAds"]) return;
    NSMutableDictionary *info = [@{@"model": model, @"verdict": verdict, @"where": where ?: @""} mutableCopy];
    info[@"rule"] = reason.text;
    info[@"source"] = reason.source;
    sovPost(SovVideoBlockedNotification, info);
}
@end

#pragma mark - Feed filter

@implementation SovereignFeedFilter

static NSMutableArray *sovRules(void) {
    static NSMutableArray *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ r = [NSMutableArray array]; });
    return r;
}

+ (void)addRule:(SovereignReason *(^)(id model))rule {
    @synchronized (self) { [sovRules() addObject:[rule copy]]; }
}

static NSMutableArray *sovPageRules(void) {
    static NSMutableArray *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ r = [NSMutableArray array]; });
    return r;
}
+ (void)addPageRule:(NSDictionary<NSNumber *, SovereignReason *> *(^)(NSArray *, NSString *))rule {
    @synchronized (self) { [sovPageRules() addObject:[rule copy]]; }
}

// The feed the other way around: for the deals, or to see what is being sold. It goes before the switches that block
// ads, and what it leaves out is no news: it's not counted, and not in the history.
static NSString *const kOnlyAds = @"feed.onlyAds";
+ (BOOL)onlyAds { return [SovereignManager on:@"sov_onlyAds"]; }

+ (SovereignReason *)ruleBlocking:(id)model {
    if ([self onlyAds] && ![SovereignVerdict verdictForModel:model].isCommercial) return [SovereignReason text:@"Not an ad" source:kOnlyAds];
    SovereignReason *why = [SovereignFeed reasonToDrop:model];
    if (why) return why;
    NSArray *rules;
    @synchronized (self) { rules = [sovRules() copy]; }
    for (SovereignReason *(^rule)(id) in rules) {
        why = rule(model);
        if (why) return why;
    }
    return nil;
}

+ (void)adsRemoved:(NSArray *)before kept:(NSArray *)after {
    if (![SovereignManager on:@"sov_ads"] || ![before isKindOfClass:[NSArray class]] || ![after isKindOfClass:[NSArray class]]) return;
    if (before.count <= after.count) return;
    for (id m in before) {
        if ([after indexOfObjectIdenticalTo:m] == NSNotFound && sovBool(m, @"isAds")) {
            [SovereignBus postBlocked:m reason:nil where:@"TikTok's own ad remover"];
        }
    }
}

+ (NSArray *)filter:(NSArray *)list where:(NSString *)where {
    if (![list isKindOfClass:[NSArray class]] || !list.count) return list;
    Class aweme = NSClassFromString(@"AWEAwemeModel");
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:list.count];
    NSMutableArray *dropped = [NSMutableArray array];   // @[model] or @[model, reason]
    BOOL only = [self onlyAds];                         // there are few enough of them: one may come back
    for (id item in list) {
        if (![item isKindOfClass:aweme]) { [kept addObject:item]; continue; }
        BOOL drop = [SovereignVerdict verdictForModel:item].shouldDrop;
        SovereignReason *why = drop ? nil : (only ? nil : [SovereignFeed reasonAlreadySeen:item]) ?: [self ruleBlocking:item];
        if (drop || why) [dropped addObject:why ? @[item, why] : @[item]];
        else [kept addObject:item];
    }
    if (kept.count) {
        NSArray *rules;
        @synchronized (self) { rules = [sovPageRules() copy]; }
        for (NSDictionary *(^rule)(NSArray *, NSString *) in rules) {
            NSDictionary<NSNumber *, SovereignReason *> *out = rule([kept copy], where);
            if (!out.count || out.count >= kept.count) continue;
            NSMutableIndexSet *gone = [NSMutableIndexSet indexSet];
            for (NSNumber *i in out) { [dropped addObject:@[kept[i.unsignedIntegerValue], out[i]]]; [gone addIndex:i.unsignedIntegerValue]; }
            [kept removeObjectsAtIndexes:gone];
        }
    }
    // Last: before the limits it could leave them nothing but the topic you want less of.
    [SovereignListen chooseFrom:kept dropped:dropped];
    [SovereignGood chooseFrom:kept dropped:dropped];
    if (!dropped.count) return list;
    if (!kept.count) {
        // If nothing else is loaded yet it gets to play: rather something you muted than an ad.
        NSUInteger one = [dropped indexOfObjectWithOptions:NSEnumerationReverse passingTest:^BOOL(NSArray *d, NSUInteger i, BOOL *stop) { return d.count > 1; }];
        if (one == NSNotFound) one = dropped.count - 1;
        [kept addObject:[dropped[one] firstObject]];
        [dropped removeObjectAtIndex:one];
    }
    for (NSArray *d in dropped) {
        [SovereignBus postBlocked:d[0] reason:d.count > 1 ? d[1] : nil where:where];
    }
    return kept;
}
@end

#pragma mark - Hub

@implementation SovereignHub

static NSMutableArray<NSDictionary *> *sovActions(void) {
    static NSMutableArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ a = [NSMutableArray array]; });
    return a;
}
static __weak id sovCurrent;

+ (void)load {
    [[NSNotificationCenter defaultCenter] addObserverForName:SovVideoShownNotification object:nil queue:nil
                                                  usingBlock:^(NSNotification *n) { sovCurrent = n.userInfo[@"model"]; }];
}
+ (void)addAction:(NSString *)title symbol:(NSString *)sfSymbol order:(NSInteger)order
          visible:(BOOL (^)(void))visible handler:(void (^)(id, UIViewController *))handler {
    [self addMenu:title symbol:sfSymbol order:order visible:visible items:nil handler:handler];
}
+ (void)addMenu:(NSString *)title symbol:(NSString *)sfSymbol order:(NSInteger)order visible:(BOOL (^)(void))visible
          items:(NSArray<UIMenuElement *> *(^)(id, UIViewController *(^)(void)))items handler:(void (^)(id, UIViewController *))handler {
    NSMutableDictionary *action = [@{@"title": title, @"symbol": sfSymbol, @"order": @(order), @"handler": [handler copy]} mutableCopy];
    action[@"items"] = [items copy];
    action[@"visible"] = [visible copy];
    @synchronized (self) {
        [sovActions() addObject:action];
        [sovActions() sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) {
            return [x[@"order"] compare:y[@"order"]];
        }];
    }
}
+ (NSArray<NSDictionary *> *)actions {
    NSArray *all;
    @synchronized (self) { all = [sovActions() copy]; }
    return [all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *a, id _) {
        BOOL (^visible)(void) = a[@"visible"];
        return !visible || visible();
    }]];
}
+ (id)currentModel { return sovCurrent; }
@end

#pragma mark - Settings registry

@implementation SovereignRegistry
static NSMutableArray<NSDictionary *> *sovSections(void) {
    static NSMutableArray *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NSMutableArray array]; });
    return s;
}
+ (void)addSection:(NSString *)title rows:(NSArray<NSDictionary *> *)rows {
    @synchronized (self) { [sovSections() addObject:@{@"title": title, @"rows": rows}]; }
}
+ (NSArray<NSDictionary *> *)sections {
    @synchronized (self) { return [sovSections() copy]; }
}
@end
