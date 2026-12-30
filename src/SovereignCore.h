// Sovereign core: the pieces every feature module shares.
//
//   SovereignVerdict   what a video commercially is, and why
//   SovereignBus       "a video was shown / blocked" events
//   SovereignHub       the one button on the feed, and what is in its menu
//   SovereignRegistry  settings rows contributed by modules, so no module has
//                      to edit the settings screen
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Safe KVC: nil instead of an exception when TikTok renames a property.
// The first miss for each class + key is written to the inspector log, because
// a silent nil here is how a filter dies without anyone noticing.
id sovValue(id obj, NSString *key);
NSString *sovString(id obj, NSString *key);    // nil unless a non-empty string
BOOL sovBool(id obj, NSString *key);
NSInteger sovInteger(id obj, NSString *key);

// TikTok puts cards in the feed as AWEAwemeModel too, with an ID such as
// "card_4990237444_1798383758". Only a video or photo post has a plain number.
BOOL sovIsVideo(id model);

// "34s", "4m 12s", "2h 58m". The one way Sovereign writes a length of time.
NSString *sovDuration(double seconds);

// Hide or show one of the feed's own buttons (a TTKCViewComponent). TikTok reuses
// them for the next video and un-hides the view as it does, so this uses its own
// list of reasons to be hidden: the button stays away until ours is taken off.
void sovHideElement(id element, BOOL hide);

// A navigation controller of our own. TikTok sets the title colour of every bar in
// the app to black, which cannot be read on a dark one; these say their own.
UINavigationController *sovNav(UIViewController *root);
void sovOwnBar(UINavigationController *nav);

#pragma mark - Verdict

typedef NS_OPTIONS(NSUInteger, SovSignal) {
    SovSignalAd         = 1 << 0,  // isAds, or a raw ad payload
    SovSignalSoftAd     = 1 << 1,  // isSoftAds
    SovSignalPseudoAd   = 1 << 2,  // a paid boost the app itself files as organic
    SovSignalShop       = 1 << 3,  // carries a TikTok Shop product or shop link
    SovSignalDisclosed  = 1 << 4,  // server sent a commercial disclosure label, or draws a "Promoted" tag
    SovSignalPromoText  = 1 << 5,  // the caption reads like a Shop pitch
    SovSignalLiveShop   = 1 << 7,  // a LIVE with products for sale
    SovSignalLive       = 1 << 8,  // any LIVE in the feed. Not an ad.
    SovSignalHeated     = 1 << 6,  // TikTok staff pushed it to a view target. Not an ad.
};

// One entry of TikTok's boost record (TTKBoostInfo): a region, a view target and
// when the push stops.
@interface SovereignBoost : NSObject
@property (nonatomic, readonly, copy) NSString *region;   // TikTok's code: "US". May be nil
@property (nonatomic, readonly) long long target;         // 0 if not given
@property (nonatomic, readonly, strong) NSDate *ends;     // nil if not given
@end

// Worth telling, but not a reason to call a video commercial.
static const SovSignal SovSignalNeutral = SovSignalHeated | SovSignalLive;

// The LIVE's room as TikTok's server sent it (JSON), or nil if this is not a LIVE.
NSString *sovLiveRoom(id aweme);
BOOL sovIsLive(id aweme);

@interface SovereignVerdict : NSObject
@property (nonatomic, readonly) SovSignal signals;
@property (nonatomic, readonly, copy) NSString *headline;            // "Disguised ad"
@property (nonatomic, readonly, copy) NSArray<NSString *> *reasons;  // evidence of selling, in plain words
@property (nonatomic, readonly, copy) NSArray<SovereignBoost *> *boosts;   // usually empty; not evidence of an ad
@property (nonatomic, readonly) BOOL isCommercial;
// Reads the user's switches every time, so a toggle takes effect at once.
@property (nonatomic, readonly) BOOL shouldDrop;

// Cached on the model. Safe from any thread. Call it once the model is fully
// built (feed list or later), not from inside a model initialiser.
+ (instancetype)verdictForModel:(id)aweme;
@end

#pragma mark - Bus

// Why a video was dropped by something other than the verdict: words for the
// screen, and an ID for whoever asked, so nobody has to compare sentences.
@interface SovereignReason : NSObject
@property (nonatomic, readonly, copy) NSString *text;     // "You muted @someone until Friday"
@property (nonatomic, readonly, copy) NSString *source;   // "feed.long", or a rule's own ID
+ (instancetype)text:(NSString *)text source:(NSString *)source;
@end

// userInfo[@"model"]: the AWEAwemeModel. Always posted on the main thread.
extern NSNotificationName const SovVideoShownNotification;    // full-screen on display; + @"forYou": @YES or @NO
extern NSNotificationName const SovVideoBlockedNotification;  // + @"verdict", @"where", maybe @"rule" and @"source" (strings)

@interface SovereignBus : NSObject
+ (void)postShown:(id)model forYou:(BOOL)forYou;
+ (void)postShown:(id)model;   // in For You
+ (void)postBlocked:(id)model reason:(SovereignReason *)reason where:(NSString *)where;   // reason: nil if the verdict did it
@end

#pragma mark - Feed filter

@interface SovereignFeedFilter : NSObject
+ (BOOL)onlyAds;                          // "Only ads" is on: everything else stays out
// Returns the list minus what the user blocks. Never returns an empty list for a
// non-empty one: an empty page reads as "end of feed", so one item is kept and
// the on-display skip deals with it.
+ (NSArray *)filter:(NSArray *)list where:(NSString *)where;

// A module can add its own reason to drop a video, or return nil to let it
// through. Runs on any thread, for every video in every page: keep it quick.
+ (void)addRule:(SovereignReason *(^)(id model))rule;

// A rule about the order of videos ("not two in a row") is asked about a page, after all
// the others: it gets what they left, in order, and returns what to drop, by index.
// An answer that would leave nothing is ignored. where: as in the blocked event.
+ (void)addPageRule:(NSDictionary<NSNumber *, SovereignReason *> *(^)(NSArray *page, NSString *where))rule;

// First reason, or nil. Also asked about the video on screen, so it leaves out
// "you have seen it": by then you always have.
+ (SovereignReason *)ruleBlocking:(id)model;

// Reports what TikTok's own ad remover took out of a page (see SovereignAdShield.x).
+ (void)adsRemoved:(NSArray *)before kept:(NSArray *)after;
@end

#pragma mark - Hub

// One Sovereign button on the feed instead of one per feature. Modules add
// actions; SovereignLens draws the button and the menu.
//   handler gets the video on screen (may be nil) and a controller to present from.
//   order   below 40: about this video. 40 and up: whole screens
//   visible asked each time the menu opens; nil means always
@interface SovereignHub : NSObject
+ (void)addAction:(NSString *)title symbol:(NSString *)sfSymbol order:(NSInteger)order
          visible:(BOOL (^)(void))visible handler:(void (^)(id model, UIViewController *from))handler;
// The same with a menu of its own inside, so that a feature with several actions takes one
// line. items: made when the menu opens; from() is a controller to present from, asked for
// when something is tapped. handler: what the entry does where there is no menu to open.
+ (void)addMenu:(NSString *)title symbol:(NSString *)sfSymbol order:(NSInteger)order visible:(BOOL (^)(void))visible
          items:(NSArray<UIMenuElement *> *(^)(id model, UIViewController *(^from)(void)))items handler:(void (^)(id model, UIViewController *from))handler;
+ (NSArray<NSDictionary *> *)actions;    // @{@"title", @"symbol", @"order", @"handler"}, maybe @"items", in order, visible ones only
+ (id)currentModel;                      // the video on screen; main thread
@end

#pragma mark - Settings registry

// A row is one of:
//   @{@"key": @"sov_x", @"title": .., @"detail": ..}            a switch
//   @{@"title": .., @"detail": .., @"action": ^(UIViewController *from){ }}
// An action row looks like the way into a screen. Add @"style": @"plain" when it
// acts at once, or @"destructive" when it deletes something. @"value": a block
// that returns what is chosen now, shown on the right.
@interface SovereignRegistry : NSObject
+ (void)addSection:(NSString *)title rows:(NSArray<NSDictionary *> *)rows;
+ (NSArray<NSDictionary *> *)sections;   // @{@"title", @"rows"}
@end
