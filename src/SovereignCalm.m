#import "SovereignSoft.h"
#import "SovereignCalm.h"
#import "SovereignAdvance.h"
#import "SovereignCore.h"
#import "SovereignGray.h"
#import "SovereignGuard.h"
#import "SovereignJournal.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignMoments.h"
#import "SovereignPlayer.h"
#import "SovereignAfter.h"
#import "SovereignRecap.h"
#import "SovereignRoom.h"
#import "SovereignTide.h"
#import "SovereignMeet.h"
#import "Settings/SovHomeUI.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wunguarded-availability"

static NSString *const kLast = @"sov_calm_last";
static NSString *const kDrain = @"sov_calm_drain";
// 0 no, 1 until five in the morning, 2 until it is switched off. People who asked for it had taken the
// app off their phone and missed their friends (r/sideloaded 1vce3vc, 1wzw9yl).
static NSString *const kOnly = @"sov_calm_only", *const kOnlyUntil = @"sov_calm_onlyUntil";
static NSString *const kDrainAfter = @"sov_calm_drainAfter";   // videos
static NSString *const kDrainHow = @"sov_calm_drainHow";       // 0 the color goes, 1 water rises, 2 both, 3 the room comes back
static NSString *const kAsleep = @"sov_calm_asleep";
static NSString *const kDull = @"sov_calm_dull";
static NSString *const kGood = @"sov_calm_good";
static NSString *const kSlow = @"sov_calm_slow";
static NSString *const kFade = @"sov_calm_fade";
static NSString *const kSoft = @"sov_calm_soft", *const kPicture = @"sov_calm_color";     // what fades: each has its own switch
static NSString *const kTold = @"sov_calm_fadeTold";   // that the sound is not broken
static NSString *const kOver = @"sov_calm_fadeOver";         // minutes it takes
static NSString *const kBedtime = @"sov_session_cutoff";     // minutes after midnight: one time for Session and for this
static NSString *const kAfter = @"sov_calm_asleepAfter";     // minutes without a touch

static const NSInteger kGray = 5, kGrayFirst = 20;  // videos without any color before the feed rests; more the first time somebody goes back
static const NSTimeInterval kHere = 3 * 60;         // touched this recently, somebody is watching
static const NSTimeInterval kSay = 8;               // how long a line stays
static const NSTimeInterval kQuiet = 45 * 60;       // between two offers to stop, whichever they are
static const NSTimeInterval kAnswered = 90 * 60;    // after "Keep going"
const NSTimeInterval SovSkip = 3;                   // left this soon is skipped, as in Stats
#define kSkip SovSkip
static const NSTimeInterval kWatched = 10;          // shorter than this, seeing the end says nothing
static const NSTimeInterval kStayed = 60;           // and after this long it does not matter whether you saw it
static const NSTimeInterval kLate = 15 * 60;        // so long before bedtime it is late enough to stop on a good one
static const NSTimeInterval kNod = 60;              // it takes this long to go quiet once you seem asleep
static const NSTimeInterval kLight = 10 * 60;       // a tap gives the light back for this long
static const NSTimeInterval kAgain = 5 * 60;        // and then it takes at least this long to go
static const double kDarkest = 0.82;                // you can still see what is there
static const NSTimeInterval kStir = 5 * 60;         // touched again so soon: you were not asleep
static const NSTimeInterval kKeep = 24 * 3600;      // where you fell asleep is worth telling for a day

double SovCalmLevel(NSTimeInterval since, NSTimeInterval over) { return over > 0 ? MIN(MAX(since / over, 0), 1) : since >= 0; }

NSInteger SovCalmMany(NSInteger skipped, NSInteger seen) {
    double rate = seen < 100 ? 0.5 : MIN(MAX((double)skipped / seen, 0.01), 0.99);
    return MIN(MAX((NSInteger)ceil(log(0.01) / log(rate)), 6), 20);
}

NSTimeInterval SovCalmWait(NSInteger nth) { return nth < 1 ? 0 : MIN(0.3 + 0.12 * (nth - 1), 4); }

static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }

static NSInteger sovMinute(NSDate *d) {
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:d];
    return c.hour * 60 + c.minute;
}
static double sovSeconds(id model) {           // AWEVideoModel.duration is in milliseconds
    id ms = sovValue(sovValue(model, @"video"), @"duration");
    double s = [ms respondsToSelector:@selector(doubleValue)] ? [ms doubleValue] / 1000 : 0;
    return isfinite(s) && s > 0 ? s : 0;
}
static NSString *sovTime(NSDate *d) { return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]; }
static NSString *sovBedtime(void) {
    NSInteger m = [SovereignSession cutoff];
    NSDate *d = [NSCalendar.currentCalendar dateBySettingHour:m / 60 minute:m % 60 second:0 ofDate:NSDate.date options:0];
    return d ? sovTime(d) : @"";
}

#pragma mark - Shared pieces

static UILabel *sovLabel(NSString *text, UIFontTextStyle style, UIFontDescriptorSymbolicTraits traits, UIColor *color) {
    UILabel *l = [UILabel new];
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
    l.font = [UIFont fontWithDescriptor:traits ? ([d fontDescriptorWithSymbolicTraits:traits] ?: d) : d size:0];
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = color;
    l.text = text;
    return l;
}
static UIStackView *sovStack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis;
    s.spacing = spacing;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}
static void sovFill(UIView *v, UIView *in) {
    v.frame = in.bounds;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [in addSubview:v];
}
static UIButton *sovButton(NSString *title, UIButtonConfiguration *c, UIFontTextStyle style, CGFloat height, dispatch_block_t tapped) {
    c.title = title;
    c.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *in) {
        NSMutableDictionary *a = [in mutableCopy];
        a[NSFontAttributeName] = [UIFont preferredFontForTextStyle:style];
        return a;
    };
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { tapped(); }]];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:height].active = YES;
    return b;
}

#pragma mark - Where you fell asleep

@implementation SovCalmSleep
+ (instancetype)sleepFrom:(id)d {
    if (![d isKindOfClass:NSDictionary.class]) return nil;
    NSString *(^text)(NSString *) = ^NSString *(NSString *k) { return [d[k] isKindOfClass:NSString.class] && [d[k] length] ? d[k] : nil; };
    double (^number)(NSString *) = ^double(NSString *k) { return [d[k] isKindOfClass:NSNumber.class] ? [d[k] doubleValue] : 0; };
    SovCalmSleep *s = [self new];
    s.item = text(@"item"); s.uid = text(@"uid"); s.handle = text(@"handle"); s.caption = text(@"caption");
    s.photo = number(@"photo") != 0;
    s.videos = (NSInteger)MAX(number(@"videos"), 0);
    s.from = [NSDate dateWithTimeIntervalSince1970:number(@"from")];
    s.to = [NSDate dateWithTimeIntervalSince1970:number(@"to")];
    return s.item && number(@"from") > 0 && number(@"to") >= number(@"from") ? s : nil;
}
- (NSDictionary *)saved {
    NSMutableDictionary *d = [@{@"item": self.item ?: @"", @"photo": @(self.photo), @"videos": @(self.videos),
                                @"from": @(self.from.timeIntervalSince1970), @"to": @(self.to.timeIntervalSince1970)} mutableCopy];
    d[@"uid"] = self.uid; d[@"handle"] = self.handle; d[@"caption"] = self.caption;
    return d;
}
// About TikTok, not about you.
- (NSString *)text {
    long m = MAX(1, lround([self.to timeIntervalSinceDate:self.from] / 60));
    NSString *ran = [NSString stringWithFormat:@"%ld %@", m, m == 1 ? @"minute" : @"minutes"];
    if (!self.videos) return [NSString stringWithFormat:@"It was %@. This video kept playing for %@, and then Sovereign paused it.", sovTime(self.from), ran];
    return [NSString stringWithFormat:@"It was %@. TikTok played %ld more %@ in %@, and then Sovereign paused it.", sovTime(self.from), (long)self.videos, self.videos == 1 ? @"video" : @"videos", ran];
}
@end

@interface SovereignCalm () <UIGestureRecognizerDelegate>
@property (nonatomic, readwrite, strong) SovCalmLine *line;
@property (nonatomic, readwrite, strong) SovCalmCard *card;
@property (nonatomic, readonly) SovereignSession *session;
// The video on screen.
@property (nonatomic, copy) NSString *item;
@property (nonatomic, weak) id model;
@property (nonatomic) BOOL forYou;
@property (nonatomic, copy) NSString *lastItem;     // the one that is the last
@property (nonatomic) SovCalmWhy owed;              // to rest as soon as For You is back in front
@property (nonatomic, strong) NSDate *leftAt;       // For You, or TikTok, went out of sight
@property (nonatomic) BOOL opened;
@property (nonatomic, strong) NSDate *shownAt;      // when it came up
@property (nonatomic, strong) NSDate *coveredAt;    // and since when a card lies over it
@property (nonatomic) double length;                // seconds, 0 if it has none
@property (nonatomic) BOOL wasLiked, wasSaved;      // before you got there
@property (nonatomic) NSInteger slowed;             // new videos since bedtime, this sitting
@property (nonatomic) NSTimeInterval waited;        // for the one on screen
@property (nonatomic, copy) NSString *offered;      // on this one it was said already
@property (nonatomic) SovCalmWhy saying;            // what the line is about
@property (nonatomic, copy) NSString *blocked;      // Sovereign is skipping this one
@property (nonatomic, strong) NSMutableSet<NSString *> *seen;      // in For You, since TikTok opened
@property (nonatomic) NSInteger skips, many;        // in a row; and how many are many
@property (nonatomic, strong) NSDate *askedAt;      // the journal, about what is usual
@property (nonatomic, strong) NSDate *quietUntil;   // no offers before then
// Is anybody there?
@property (nonatomic) NSUInteger touches, touchesThen;   // now, and when this video came up or last ended
@property (nonatomic, strong) NSDate *touchedAt, *tickedAt;
@property (nonatomic) float volume;                 // of the phone, at that time
// New videos in For You this sitting, and those from before they went on after the card. The two together
// are always how many there really were: what a skip adds to the first is taken from the second.
@property (nonatomic) NSInteger drained, drainedBefore, returned;      // returned: how often they went back after the stop
@property (nonatomic) NSInteger turn;                 // of the sound being tried
@property (nonatomic) BOOL trying;                   // the sound is only being tried
@property (nonatomic) NSInteger fifths;                        // saved up towards one more or one less, -4 to 4
@property (nonatomic) BOOL letIn;                             // "Messages only", but they went on for this sitting
@property (nonatomic) BOOL wet;                               // the water is from here
@property (nonatomic) BOOL small;                             // and so is the room
@property (nonatomic, copy) NSString *drainedItem;            // the last one that was counted
@property (nonatomic, strong) NSDate *timerEnds;             // your sleep timer, while "my last one" has its place
@property (nonatomic, strong) NSDate *pausedSince;
@property (nonatomic, weak) id awakeModel;          // the video of the last touch
@property (nonatomic) NSInteger alone;              // times a video ended, or gave way to the next, since then
@property (nonatomic) NSInteger ranOn;              // videos that came by themselves since then
@property (nonatomic, copy) NSDictionary *here;     // about that video, for when it is gone
@property (nonatomic, strong) UIImage *picture;     // of it
@property (nonatomic, strong) NSDate *nodding;      // since when it goes quiet
@property (nonatomic) BOOL asleep;                  // it did, somewhere else than on For You: dark until a touch
@property (nonatomic, strong) SovCalmSleep *sleep;
// Getting dark.
@property (nonatomic, strong) NSDate *fadeFrom;     // nil: not yet, or not tonight. Ahead of now: a tap gave the light back
@property (nonatomic) NSTimeInterval fadeOver;
@property (nonatomic, strong) NSDate *landing;      // Session's cutoff waits until here, and no longer
@property (nonatomic) BOOL ended;                   // Session's own end card is what lies there
@property (nonatomic) BOOL early;                   // For You was in front before bedtime, this sitting
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, strong) UIView *shade;
@property (nonatomic, readwrite) double depth;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation SovereignCalm

+ (instancetype)shared {
    static SovereignCalm *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        _clock = ^{ return NSDate.date; };
        _seen = [NSMutableSet set];
        _many = SovCalmMany(0, 0);
    }
    return self;
}
- (SovereignSession *)session { return [SovereignSession shared]; }

+ (void)install {
    [ud() registerDefaults:@{kSoft: @YES, kPicture: @YES, kLast: @YES, kAsleep: @YES, kAfter: @20, kDull: @NO, kGood: @NO, kFade: @NO, kSlow: @NO, kOver: @20, kDrain: @NO, kOnly: @0, kDrainAfter: @50, kDrainHow: @0}];
    SovereignCalm *me = [self shared];
    [ud() addObserver:me forKeyPath:kDrain options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:NULL];
    // About the video on screen, so with those. One of the two, never both.
    [SovereignHub addAction:@"This is my last video" symbol:@"moon" order:12 visible:^BOOL { return [SovereignManager on:kLast] && !me.isLast; }
                    handler:^(id model, UIViewController *from) { [me lastOne:model]; }];
    [SovereignHub addAction:@"Keep scrolling after this video" symbol:@"play.circle" order:12 visible:^BOOL { return me.isLast; }
                    handler:^(id model, UIViewController *from) { [me notLastOne]; }];
    [SovereignHub addAction:@"Turn off my feed for today" symbol:@"bubble.left.and.bubble.right" order:49 visible:^BOOL { return ![me p_only] || me.letIn; }
                    handler:^(id model, UIViewController *from) { [me onlyMessagesToday]; }];
    [SovereignAfter install];
    [SovereignRegistry addSection:@"Stopping for the day" rows:@[
        @{@"key": kOnly, @"title": @"Messages only", @"detail": @"Turns For You off. Your inbox, search and profiles still work.", @"default": @0, @"was": @"no feed dm chat only hide fyp",
          @"choices": @[@[@"Off", @0], @[@"Always", @2]]},
        @{@"key": kLast, @"title": @"This is my last video", @"detail": @"In the Sovereign menu. Your feed stops when the video you\u2019re watching ends.", @"keep": @YES},
        @{@"key": kDrain, @"title": @"Fade TikTok as I scroll", @"detail": @"The longer you scroll, the more the color and sound of your videos fade. Then your feed stops.", @"was": @"grayscale black and white gray fade cut off doomscroll doomscrolling addiction",
          @"note": @"Videos you skip right away barely count, and ones you finish count a little less. Five videos after everything has faded, your feed stops. If you go back, you get 20 more videos the first time and five each time after that. The color and sound come back while you\u2019re away, completely after half an hour."},
        @{@"key": kPicture, @"title": @"Fade the picture", @"detail": @"Your videos slowly lose their color, or whatever you pick below. You can turn this off and still fade the sound.", @"needs": kDrain, @"was": @"grayscale gray color black and white"},
        @{@"key": kDrainHow, @"title": @"How your videos fade", @"detail": @"If you pick the water, it starts rising with your first video and moves when you tilt your phone.", @"needs": kPicture, @"default": @0, @"was": @"rising water tide flood ocean room sky smaller window clock",
          @"choices": @[@[@"The color fades", @0], @[@"Water rises", @1], @[@"The color fades and water rises", @2], @[@"The video shrinks", @3]]},
        @{@"key": kSoft, @"title": @"Fade the sound", @"detail": @"The sound slowly gets quieter and more muffled, like it\u2019s coming from the next room. If you picked the water, it sounds like you\u2019re underwater. It also works with the bedtime fade.", @"needs": kDrain, @"was": @"audio sound lull sleep muffle low pass quiet soothing",
          @"note": @"Starts with the next video that loads."},
        @{@"title": @"Try the sound", @"detail": @"Closes this screen and switches your video between faded and normal sound every five seconds.", @"action": ^(UIViewController *from) { [me p_trySound:from]; }},
        @{@"title": @"Try the water", @"detail": @"Closes this screen and shows you the water for ten seconds.", @"action": ^(UIViewController *from) { [me p_tryWater:from]; }},
        @{@"title": @"Try the shrinking video", @"detail": @"Closes this screen and shrinks your video. Tap the sky around it to leave your feed.", @"action": ^(UIViewController *from) { [me p_tryRoom:from]; }},
        @{@"key": kDrainAfter, @"title": @"Start fading after", @"detail": @"Then the color takes the same number of videos to fade all the way.", @"needs": kDrain, @"default": @50,
          @"choices": @[@[@"10 videos", @10], @[@"20 videos", @20], @[@"30 videos", @30], @[@"50 videos", @50], @[@"75 videos", @75], @[@"100 videos", @100]]},
        @{@"key": @"sov_calm_recap", @"title": @"Show the videos I really watched", @"detail": @"When your feed stops, the card shows the videos you really watched, so you can go back to one or save it.", @"was": @"recap summary evening remember best"},
        SovereignAfter.rows[0], SovereignAfter.rows[1],
        @{@"key": kAsleep, @"title": @"Notice when you fall asleep", @"detail": @"If you don\u2019t touch your phone for a while in the evening or at night, the video stops. Later, Sovereign shows you where you fell asleep."},
        @{@"key": kAfter, @"title": @"Stop the video after", @"detail": @"", @"needs": kAsleep, @"default": @20,
          @"choices": @[@[@"10 minutes", @10], @[@"15 minutes", @15], @[@"20 minutes", @20], @[@"30 minutes", @30], @[@"45 minutes", @45]]},
        @{@"key": kGood, @"title": @"Suggest stopping after a good video", @"detail": @"When you\u2019re close to a limit or your bedtime, Sovereign asks if you want to stop scrolling after a video you liked, saved or finished."},
        @{@"key": kDull, @"title": @"Check in after a lot of skips", @"detail": @"If you skip way more videos in a row than usual, Sovereign asks once if you want to stop scrolling."},
        @{@"key": kFade, @"title": @"Fade out at bedtime", @"detail": @"At bedtime, the screen and sound slowly fade and then your feed stops. Tap the video for ten more minutes.", @"skip": @"This depends on what you like"},
        @{@"key": kOver, @"title": @"How long the bedtime fade takes", @"detail": @"", @"needs": kFade, @"default": @20,
          @"choices": @[@[@"5 minutes", @5], @[@"10 minutes", @10], @[@"20 minutes", @20], @[@"30 minutes", @30], @[@"45 minutes", @45], @[@"1 hour", @60]]},
        @{@"key": kSlow, @"title": @"Slow the feed after bedtime", @"detail": @"After your bedtime, each new video takes a little longer to load, up to four seconds. Videos you go back to load right away.", @"skip": @"This depends on what you like"},
        @{@"title": @"Bedtime", @"detail": @"Sovereign uses this time for everything here and for Stop my feed every night.", @"value": ^NSString * { return sovBedtime(); },
          @"action": ^(UIViewController *from) {
              [from presentViewController:[SovCalmBedtimeSheet sheetThen:^{
                  [me p_newBedtime];
                  if ([from isKindOfClass:SovHomeList.class]) [(SovHomeList *)from rebuild];      // the row shows the time
              }] animated:YES completion:nil];
          }},
    ]];
    SovereignRoom.onLeave = ^{ [me rest:SovCalmLeft]; };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:me selector:@selector(shown:) name:SovVideoShownNotification object:nil];
    [nc addObserver:me selector:@selector(skipping:) name:SovVideoBlockedNotification object:nil];
    [nc addObserver:me selector:@selector(slept) name:SovPlayerSleptNotification object:nil];
    [nc addObserver:me selector:@selector(coverChanged) name:SovSessionCoverNotification object:nil];
    [nc addObserver:me selector:@selector(guardChanged) name:SovGuardChangedNotification object:nil];
    [nc addObserver:me selector:@selector(willResign) name:UIApplicationWillResignActiveNotification object:nil];
}

- (BOOL)isNight:(NSDate *)now { return SovSessionIsNight(sovMinute(now), [SovereignSession cutoff]); }
// People nod off before their bedtime.
- (BOOL)isEvening:(NSDate *)now { return now && SovSessionIsNight(sovMinute(now), ([SovereignSession cutoff] + 22 * 60) % (24 * 60)); }

#pragma mark - What happens on screen

- (void)shown:(NSNotification *)n {
    id model = n.userInfo[@"model"];
    NSString *item = sovString(model, @"itemID");
    if (!item || [item isEqual:self.item]) return;      // TikTok says it again when you come back from another screen
    NSDate *now = self.clock();
    [self p_touches:now];
    BOOL byHand = self.touches != self.touchesThen;
    self.touchesThen = self.touches;
    BOOL wasForYou = self.forYou && self.shownAt, forYou = [n.userInfo[@"forYou"] boolValue], fresh = ![self.seen containsObject:item];
    BOOL skipped = [now timeIntervalSinceDate:self.shownAt] - self.waited < kSkip && ![self p_likedNow];
    BOOL good = [self p_wasGood:now] && ![self.item isEqual:self.offered];
    BOOL ours = [self.blocked isEqual:self.item];           // not theirs: Sovereign did not let it stay
    BOOL weighed = forYou && self.item && [self.item isEqual:self.drainedItem] && [self p_weigh:now];
    self.item = item;
    self.model = model;
    self.forYou = forYou;
    self.shownAt = now;
    self.length = sovSeconds(model);
    self.blocked = nil;
    self.wasLiked = sovBool(model, @"userDigged");
    self.wasSaved = sovBool(model, @"userFavorited");
    // Listening is not looking, and neither is a phone that nobody has touched for a while.
    BOOL counts = forYou && fresh && ![SovereignListen on] && [now timeIntervalSinceDate:self.touchedAt ?: now] < kHere;
    if (counts) _drained++;
    self.drainedItem = counts ? item : nil;
    if (counts || weighed) [self p_save];
    if (forYou) [self.seen addObject:item];
    [self p_colour:1.5];
    if (forYou) [self performSelector:@selector(p_explain) withObject:nil afterDelay:1.5];
    [SovereignTide splash];
    if (byHand && forYou && wasForYou && !ours) self.skips = skipped && fresh ? self.skips + 1 : 0;      // one they stayed with, or went back to, starts it over
    self.waited = [self p_makeWait];
    if (byHand || (!self.awakeModel && !self.here)) self.awakeModel = model;
    else { self.ranOn++; [self p_alone:nil now:now]; }
    [self p_clock];
    if (self.isLast && forYou && ![item isEqual:self.lastItem]) { [self rest:SovCalmLast]; return; }
    if (forYou && [SovereignManager on:kDrain] && self.drained > SovCalmDrainEnd(self.p_lasts, self.returned)) { [self rest:SovCalmDrained]; return; }
    if (!byHand) return;
    if (self.saying == SovCalmGood) [self hush];            // a swipe is an answer
    if (!forYou) return;
    if (self.skips >= self.many && [SovereignManager on:kDull] && [self offer:SovCalmDull for:7]) self.skips = 0;
    if (good && wasForYou && !ours && fresh) [self p_offerGood:now];
}

#pragma mark - Messages only

- (BOOL)p_only {
    NSInteger how = [ud() integerForKey:kOnly];
    if (how == 1 && [self.clock() timeIntervalSince1970] >= [ud() doubleForKey:kOnlyUntil]) { [ud() setInteger:0 forKey:kOnly]; how = 0; }
    return how > 0 && [SovereignManager on:kOnly];
}
- (void)onlyMessagesToday {
    NSDate *five = [NSCalendar.currentCalendar nextDateAfterDate:self.clock() matchingHour:5 minute:0 second:0 options:NSCalendarMatchNextTime];
    [ud() setDouble:five.timeIntervalSince1970 forKey:kOnlyUntil];
    [ud() setInteger:1 forKey:kOnly];
    self.letIn = NO;
    [self rest:SovCalmOnly];
}

#pragma mark - Drain the color

double SovCalmDrain(NSInteger videos, NSInteger lasts) { return lasts > 0 ? MIN(MAX((double)(videos - lasts) / lasts, 0), 1) : 0; }
// Water rises from the first video on, and stands at the top when the color would be gone.
double SovCalmWater(NSInteger videos, NSInteger lasts) { return lasts > 0 ? MIN(MAX((double)videos / (2 * lasts), 0), 1) : 0; }
// Away for a while: some of it comes back, all of it after half an hour.
NSInteger SovCalmAfter(NSInteger videos, NSTimeInterval away) { return away < 120 ? videos : MAX(lround(videos * (1 - away / SovSessionGap)), 0); }
NSInteger SovCalmDrainEnd(NSInteger lasts, NSInteger returned) { return 2 * lasts + (returned == 1 ? kGrayFirst : kGray); }
// One that was left within seconds was not watched, so it does not count. Not quite nothing, or
// somebody who only skips would never get to the end: five of them are one. One watched for its
// own sake costs less.
NSInteger SovCalmFifths(NSTimeInterval stay, double length) {
    BOOL end = length > 0 && stay >= 0.9 * length;
    if (stay >= kStayed || (stay >= kWatched && end)) return -2;
    return stay < kSkip && !end ? -4 : 0;
}

// Set to a number, by a break or a new sitting, it is that number and nothing is saved up.
- (void)setDrained:(NSInteger)drained { _drained = drained; self.fifths = 0; }

// The one on screen is left for the next. YES: it changed the count.
- (BOOL)p_weigh:(NSDate *)now {
    NSInteger more = SovCalmFifths([now timeIntervalSinceDate:self.shownAt] - self.waited, self.length);
    if (more == -4 && [self p_likedNow]) more = 0;      // liked at once is not skipped
    if (more != -4 && _drained >= 2 * self.p_lasts) return NO;      // nothing left to drain: "five videos later" means five that were watched
    self.fifths += more;
    NSInteger whole = self.fifths / 5;                  // towards zero, both ways
    if (!whole || _drained + whole < 0) return NO;
    self.fifths -= whole * 5;
    _drained += whole;
    self.drainedBefore -= whole;                        // the card still says how many there were
    return YES;
}

// Where the water stands: with the videos, so that whatever is opened over them stays dry.
- (UIView *)p_page {
    UIView *v = self.session.feedInFront.viewIfLoaded;
    return [v isKindOfClass:UIScrollView.class] ? v.superview : v;
}
- (NSInteger)p_lasts { return MIN(MAX([ud() integerForKey:kDrainAfter], 1), 500); }

// Only For You: a friend's picture in a message keeps its color.
- (void)p_colour:(NSTimeInterval)slowly {
    BOOL on = self.session.feedInFront && [SovereignManager on:kDrain] && [SovereignManager on:kPicture];
    NSInteger how = [ud() integerForKey:kDrainHow];
    [SovereignGray set:on && (how == 0 || how == 2) ? SovCalmDrain(self.drained, self.p_lasts) : 0 for:@"drain" over:slowly];
    BOOL wet = on && (how == 1 || how == 2), small = on && how == 3;
    if (wet || self.wet) [SovereignTide set:wet ? SovCalmWater(self.drained, self.p_lasts) : 0 on:[self p_page] over:slowly * 1.5];
    self.wet = wet;                                     // water that somebody else let in is not ours to let out
    if (small || self.small) [SovereignRoom set:small ? SovCalmDrain(self.drained, self.p_lasts) : 0 on:[self p_page] over:slowly * 1.5];
    self.small = small;
    [self p_soften];
}

#pragma mark - On purpose

- (void)p_off:(NSString *)key say:(NSString *)text {
    [ud() setBool:NO forKey:key];
    [SovereignMeet settled:key];                        // whoever turns it off is not asked about it again
    [self p_colour:0.8];
    [self tick];
    __weak SovereignCalm *me = self;
    [self tell:text undo:^{ [ud() setBool:YES forKey:key]; [me p_colour:0.8]; }];
}
- (NSString *)fadeAhead {
    if (![SovereignManager on:kDrain]) return nil;
    NSInteger how = [ud() integerForKey:kDrainHow], lasts = self.p_lasts, left = lasts - self.drained;
    BOOL color = [SovereignManager on:kPicture];
    if (color && (how == 1 || how == 2)) return @"The water rises as you scroll";       // from the first video on
    NSString *what = @"TikTok fades";
    if (!color && ![SovereignManager on:kSoft]) { what = @"Your feed stops"; left = MAX(SovCalmDrainEnd(lasts, self.returned) - self.drained, 1); }
    else if (left <= 0) return @"TikTok will keep fading";
    return [NSString stringWithFormat:@"%@ after %ld %@%@", what, (long)left, self.drained > 0 ? @"more " : @"", left == 1 ? @"video" : @"videos"];
}
- (NSArray<NSDictionary *> *)rightNow {
    NSMutableArray *all = [NSMutableArray array];
    __weak SovereignCalm *me = self;
    NSInteger lasts = self.p_lasts, left = MAX(SovCalmDrainEnd(lasts, self.returned) + 1 - self.drained, 1), how = [ud() integerForKey:kDrainHow];
    BOOL color = [SovereignManager on:kPicture], far = SovCalmDrain(self.drained, lasts) > 0, water = color && (how == 1 || how == 2);
    BOOL soft = [SovereignManager on:kSoft] && far, seen = color && (far || (water && self.drained > 0));
    if ([SovereignManager on:kDrain] && (seen || soft)) {
        NSString *what = !seen ? nil : how == 1 ? @"The water is rising" : how == 3 ? @"Your videos are shrinking" : @"The color is fading";
        NSString *both = seen && soft ? [what stringByAppendingString:@" and the sound is getting quieter"] : what ?: @"The sound is getting quieter";
        NSMutableArray *rows = [NSMutableArray arrayWithObject:@[@"Bring everything back to normal", @"arrow.counterclockwise", [^{ [me startOver]; [me tell:@"Everything is back to normal. TikTok will fade again as you scroll." undo:nil]; } copy]]];
        // Each of the two on its own, and then all of it.
        if (seen && soft) {
            [rows addObject:@[how == 1 ? @"Stop the water" : how == 3 ? @"Stop shrinking my videos" : @"Stop fading the color", how == 1 ? @"drop" : how == 3 ? @"arrow.up.left.and.arrow.down.right" : @"circle.lefthalf.filled",
                [^{ [me p_off:kPicture say:@"Your videos will look normal now. The sound still fades."]; } copy]]];
            [rows addObject:@[@"Stop fading the sound", @"speaker.wave.2", [^{ [me p_off:kSoft say:@"Your videos will sound normal now. The picture still fades."]; } copy]]];
        }
        [rows addObject:@[@"Stop fading TikTok", @"xmark.circle", [^{ [me p_off:kDrain say:@"TikTok won\u2019t fade anymore."]; } copy]]];
        [all addObject:@{@"title": [NSString stringWithFormat:@"%@ on purpose, to help you stop scrolling. Your feed stops in about %ld %@.", both, (long)left, left == 1 ? @"video" : @"videos"], @"rows": rows}];
    }
    if ([self p_level:self.clock()] > 0) {
        [all addObject:@{@"title": @"It\u2019s past your bedtime, so the screen and sound are fading on purpose.",
            @"rows": @[@[@"Don\u2019t fade at bedtime", @"xmark.circle", [^{ [me p_off:kFade say:@"TikTok won\u2019t fade at bedtime anymore."]; } copy]]]}];
    }
    if ([SovereignManager on:kSlow] && [self isNight:self.clock()]) {
        [all addObject:@{@"title": @"It\u2019s past your bedtime, so new videos take longer to load on purpose.",
            @"rows": @[@[@"Stop slowing down my feed", @"xmark.circle", [^{ [me p_off:kSlow say:@"Videos will load at full speed again."]; } copy]]]}];
    }
    if ([SovereignManager on:@"sov_grayscale"]) {
        [all addObject:@{@"title": @"Gray screen is on.", @"rows": @[@[@"Bring the color back", @"paintpalette", [^{ [me p_off:@"sov_grayscale" say:@"The color is back."]; } copy]]]}];
    }
    return all;
}
// Once, when it can be noticed for the first time: it is not the phone.
- (void)p_explain {
    if ([ud() boolForKey:kTold] || ![SovereignManager on:kDrain] || SovCalmDrain(self.drained, self.p_lasts) < 0.2 || ![self maySpeak]) return;
    [ud() setBool:YES forKey:kTold];
    BOOL soft = [SovereignManager on:kSoft], color = [SovereignManager on:kPicture];
    NSInteger how = [ud() integerForKey:kDrainHow];
    if (!soft && !color) return;
    __weak SovereignCalm *me = self;
    [self say:[NSString stringWithFormat:@"Your phone isn\u2019t broken. The longer you scroll, the %@, to help you stop scrolling.",
            !color ? @"more the sound fades" : how == 1 ? (soft ? @"higher the water rises and the more the sound fades" : @"higher the water rises")
            : how == 3 ? (soft ? @"smaller your videos get and the more the sound fades" : @"smaller your videos get") : soft ? @"more the color and sound fade" : @"more the color fades"]
       symbol:@"circle.lefthalf.filled" color:[UIColor colorWithRed:0.56 green:0.56 blue:0.62 alpha:1] buttons:@[@"Got it", @"Turn this off"] for:12 picked:^(NSInteger i) { if (i == 1) [me p_off:kDrain say:@"TikTok won\u2019t fade anymore."]; }];
    [SovereignMeet chatted];
}

// The picture and the sound go together, and at bedtime the sound goes with the light.
- (void)p_soften {
    if (self.trying || !self.session.feedInFront || ![SovereignManager on:kSoft]) { if (!self.trying) SovSoftSet(0, 0); return; }
    BOOL drains = [SovereignManager on:kDrain];
    double far = drains ? SovCalmDrain(self.drained, self.p_lasts) : 0, sea = self.wet ? SovCalmWater(self.drained, self.p_lasts) : 0;
    SovSoftSet(MAX(far, [self p_level:self.clock()]), sea * sea);
}
// Soft, normal, soft, normal, five seconds each: only next to each other can anybody hear what it does.
- (void)p_trySound:(UIViewController *)from { [self p_try:from with:^(UIView *page) { [self flashSound:6]; }]; }
- (void)flashSound:(NSInteger)times {
    NSInteger how = [ud() integerForKey:kDrainHow], turn = ++self.turn;
    self.trying = YES;
    SovSoftHurry(YES);
    for (NSInteger i = 0; i <= times; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (turn != self.turn) return;
        BOOL soft = i % 2 == 0;
        if (i == times || !self.session.feedInFront) { self.turn++; self.trying = NO; SovSoftHurry(NO); [self hush]; [self p_soften]; return; }
        SovSoftSet(soft, soft && (how == 1 || how == 2));
        [self say:soft ? @"Soft" : @"Normal" symbol:soft ? @"speaker.wave.1.fill" : @"speaker.wave.3.fill" color:soft ? UIColor.systemIndigoColor : UIColor.systemGrayColor buttons:@[] for:5 picked:nil];
    });
}
// Turned on in the middle of a sitting: a feed that is gray at once, or stops, would be a strange start.
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    id was = change[NSKeyValueChangeOldKey], is = change[NSKeyValueChangeNewKey];
    BOOL before = [was respondsToSelector:@selector(boolValue)] && [was boolValue], now = [is respondsToSelector:@selector(boolValue)] && [is boolValue];
    if (!now || before) return;
    if (NSThread.isMainThread) [self startOver]; else dispatch_async(dispatch_get_main_queue(), ^{ [self startOver]; });
}
// How it would sound, while a question about it is on screen.
- (void)previewSound:(BOOL)on {
    if (on == self.trying) return;
    self.trying = on;
    SovSoftHurry(on);
    if (on) SovSoftSet(1, 0); else [self p_soften];
}
- (void)startOver { self.drained = self.drainedBefore = self.returned = 0; [self p_save]; [self p_colour:1]; }

- (void)p_tryWater:(UIViewController *)from { [self p_try:from with:^(UIView *page) { [SovereignTide showOn:page]; }]; }
- (void)p_tryRoom:(UIViewController *)from { [self p_try:from with:^(UIView *page) { [SovereignRoom showOn:page]; }]; }
- (void)p_try:(UIViewController *)from with:(void (^)(UIView *page))show {
    UIViewController *top = from;
    while (top.presentingViewController) top = top.presentingViewController;
    __weak SovereignCalm *me = self;
    [top dismissViewControllerAnimated:YES completion:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *page = [me p_page];
            if (page) show(page);
        });
    }];
}

#pragma mark - A slower feed

// Before it comes into view, so it is never seen or heard first. Only what is new: a video
// that was there before comes at once, and so do photo posts and LIVEs, which have another player.
- (void)willShow:(id<SovFeedPlayer>)player {
    UIViewController *cell = [player respondsToSelector:@selector(container)] ? [player container] : nil;
    [[SovCalmVeil on:cell] lift];
    UIViewController *feed = self.session.feedInFront;
    if (![SovereignManager on:kSlow] || !cell || !feed || cell.parentViewController != feed || !self.forYou || self.session.cover) return;
    if ([SovereignListen on] || ![self isNight:self.clock()]) return;
    NSString *item = sovString([player model], @"itemID");
    if (item && ![self.seen containsObject:item]) [SovCalmVeil over:cell player:player item:item];
}
- (void)gone:(id<SovFeedPlayer>)player {
    if ([player respondsToSelector:@selector(container)]) [[SovCalmVeil on:[player container]] lift];
}

// It has arrived: now the waiting begins.
- (NSTimeInterval)p_makeWait {
    if (![self isNight:self.clock()]) self.slowed = 0;
    for (UIViewController *cell in self.session.feedInFront.childViewControllers) {
        SovCalmVeil *veil = [SovCalmVeil on:cell];
        if (![veil.item isEqual:self.item]) continue;
        NSTimeInterval wait = SovCalmWait(++self.slowed);
        if (self.length > 0) wait = MIN(wait, MAX(self.length - 0.7, 0));      // or a short one would end before it began
        [veil liftAfter:wait];
        return wait;
    }
    return 0;
}

#pragma mark - Liked, ended, stopped

- (void)skipping:(NSNotification *)n {
    if (![n.userInfo[@"where"] isEqual:@"on screen"]) return;
    self.blocked = sovString(n.userInfo[@"model"], @"itemID");
    if (!self.blocked || ![self.blocked isEqual:self.drainedItem]) return;
    self.drainedItem = nil;                             // it was gone at once: that is not one you watched
    _drained = MAX(_drained - 1, 0);
    [self p_colour:1.5];
}

// TikTok sets these on the video itself: -[TTKFeedInteractionLikeManager
// updateModelWithContext:reset:updateLikeAction:], -[TTKFeedInteractionFavoriteManager doSafeFavorite:].
- (BOOL)p_likedNow {
    id m = self.model;
    return m && ((!self.wasLiked && sovBool(m, @"userDigged")) || (!self.wasSaved && sovBool(m, @"userFavorited")));
}

- (BOOL)p_wasGood:(NSDate *)now {
    if ([self p_likedNow]) return YES;
    double stay = self.shownAt ? [now timeIntervalSinceDate:self.shownAt] - self.waited : 0;
    return stay >= kWatched && self.length > 0 && stay >= 0.9 * self.length;
}

- (void)looped:(id<SovFeedPlayer>)player {
    NSString *item = sovString([player model], @"itemID");
    Class message = NSClassFromString(@"AWEIMChatRoomDMMediaDetailCellController");
    if (!item || (message && [player respondsToSelector:@selector(container)] && [[player container] isKindOfClass:message])) return;     // your messages are not remembered
    NSDate *now = self.clock();
    [self p_touches:now];
    if (![item isEqual:self.item]) {                    // from a profile or a search: nobody says when those come up
        self.item = item;
        self.model = self.awakeModel = [player model];
        self.forYou = NO;
    }
    if ([item isEqual:self.lastItem]) { [self rest:SovCalmLast]; return; }    // the player's own timer should have been first
    self.touchesThen = self.touches;                    // what comes next without another touch comes by itself
    [self p_alone:player now:now];
    [self p_clock];
    if (self.forYou && self.alone == 1 && ![item isEqual:self.offered] && [self p_wasGood:now]) [self p_offerGood:now];
}

// A sleep timer stopped the video.
- (void)slept {
    if (self.isLast) { [self rest:SovCalmLast]; return; }
    NSDate *now = self.clock();
    if (![SovereignListen on] && ![SovereignListen shared].ending && [self p_seemsAsleep:now]) [self p_fellAsleep:now];
}

- (void)feedOpened {
    if (self.opened && !self.leftAt) return;            // Session looks again, nobody came back
    NSDate *now = self.clock();
    if (self.leftAt && fabs([now timeIntervalSinceDate:self.leftAt]) > SovSessionGap) [self p_startOver];
    if (!self.opened) [self p_load];
    else if (self.leftAt) [self p_backAfter:[now timeIntervalSinceDate:self.leftAt]];
    if (self.leftAt) self.shownAt = [self.shownAt dateByAddingTimeInterval:[now timeIntervalSinceDate:self.leftAt]];      // not watched meanwhile
    self.opened = YES;
    self.leftAt = nil;
    [self p_awake:now];
    [self p_clock];
    [self performSelector:@selector(tick) withObject:nil afterDelay:0.1];      // as dark as it was
    [self p_askUsual:now];
    if (self.card.why == SovCalmAsleep && self.session.cover == self.card) { [self p_stir]; return; }
    SovCalmWhy why = self.owed;
    if (self.card && self.session.cover != self.card) why = self.card.why;      // TikTok made a new page
    if (!why && self.sleep && [SovereignManager on:kAsleep]) {
        NSTimeInterval ago = [now timeIntervalSinceDate:self.sleep.to];
        if (ago < kStir || ago > kKeep) [self forget];
        else { [self rest:SovCalmAsleep]; [self.card wake]; return; }
    }
    if (!why && !self.letIn && [self p_only]) why = SovCalmOnly;
    if (why) [self rest:why];
}
- (void)feedClosed {
    [self willResign];
    [self p_shadeOff];                                  // nothing but For You is dark; its sound once it has stopped
    [self performSelector:@selector(tick) withObject:nil afterDelay:0.6];
}
- (void)willResign { self.leftAt = self.leftAt ?: self.clock(); }

// Going away pays off at once, not only after the whole half hour.
- (void)p_backAfter:(NSTimeInterval)away {
    NSInteger left = SovCalmAfter(self.drained, away);
    if (left >= self.drained) return;
    self.drainedBefore += self.drained - left;          // the card still counts them all
    self.drained = left;
    if (!left) self.returned = 0;
}

// Half an hour away: whatever was going on is over.
- (void)p_startOver {
    self.slowed = 0;
    self.drained = self.drainedBefore = self.returned = 0;
    self.drainedItem = nil;                             // nor is it one of the new ones
    self.letIn = NO;
    self.forYou = NO;                                   // what is there now is not "the next one"
    self.skips = 0;
    self.fadeFrom = self.landing = nil;
    self.early = NO;
    self.owed = SovCalmNone;
    [self p_forgetLast];
    if (self.card.why != SovCalmAsleep) [self p_back:self.card];
}

- (void)coverChanged {
    // A moment later: the video is told to stop only after this, and must not get loud first.
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(tick) object:nil];
    [self performSelector:@selector(tick) withObject:nil afterDelay:0.6];
    SovSessionCover *cover = self.session.cover;
    // Reading a card is not watching the video behind it.
    NSDate *now = self.clock();
    if (cover) self.coveredAt = self.coveredAt ?: now;
    else if (self.coveredAt) {
        self.shownAt = [[self.shownAt dateByAddingTimeInterval:[now timeIntervalSinceDate:self.coveredAt]] earlierDate:now];
        self.coveredAt = nil;
    }
    BOOL ended = self.ended;
    self.ended = [cover isKindOfClass:SovSessionEndCard.class];
    if (!cover) {
        // "Five more minutes" of Session: they go down slowly too, and end with them.
        if (ended && self.fadeFrom && self.session.isExtended) {
            self.early = NO;                            // Session counts these itself
            self.fadeFrom = self.clock();
            self.fadeOver = SovSessionExtra;
            self.landing = [self.fadeFrom dateByAddingTimeInterval:SovSessionExtra];
        }
        return;
    }
    self.nodding = nil;
    [self hush];
    if (cover == self.card) return;
    // The limit was first. It has stopped, so half the time without a touch will do to keep it for the morning.
    if (self.ended && !ended && [self p_seemsAsleep:self.clock() after:0.5]) [self p_remember:self.clock()];
    self.card = nil;
    [self p_forgetLast];
}

- (void)guardChanged {
    if (!SovereignGuard.isOff) return;
    [SovereignGray set:0 for:@"drain" over:0.4];
    [self hush];
    [self p_forgetLast];
    self.card = nil;                                    // Session took it down
    self.owed = SovCalmNone;
    [self tick];
}


#pragma mark - The clock

// One timer for everything that depends on the time, and only while something does.
- (void)p_clock {
    BOOL wanted = self.item && ([SovereignManager on:kAsleep] || [SovereignManager on:kFade]) && !(self.session.feedInFront && self.session.cover);
    NSTimeInterval every = self.nodding ? 0.5 : 5;
    if (wanted && self.timer.timeInterval == every) return;
    if (!self.timer) self.tickedAt = nil;
    [self.timer invalidate];
    self.timer = nil;
    if (!wanted) return;
    __weak SovereignCalm *me = self;
    self.timer = [NSTimer timerWithTimeInterval:every repeats:YES block:^(NSTimer *t) { [me tick]; }];
    self.timer.tolerance = every / 5;
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)tick {
    NSDate *now = self.clock();
    [self p_touches:now];
    [self p_nod:now];
    [self p_dusk:now];
    self.tickedAt = now;
    [self p_draw:self.nodding ? 0.5 : 4];
    [self p_clock];
}

// Screen and sound together. Over the whole of TikTok, so that comments do not shine
// through; not the brightness of the phone, which belongs to you.
- (void)p_draw:(NSTimeInterval)slowly {
    [self p_colour:0.6];
    // The black card lies in the page only. The tabs and open comments would shine around it.
    BOOL dark = self.card.isDark, covered = self.session.feedInFront && self.session.cover && !dark;
    NSDate *now = self.clock();
    double nod = covered ? 0 : self.asleep || dark ? 1 : self.nodding ? MIN(MAX([now timeIntervalSinceDate:self.nodding] / kNod, 0), 1) : 0;
    double dusk = covered || !self.session.feedInFront ? 0 : [self p_level:now];
    self.depth = MAX(nod, dusk);
    [SovereignPlayer setHush:(1 - self.depth) * (1 - self.depth)];      // squared, or ears hear nothing until the end
    [self p_listenForTap:self.depth > 0.12];
    __weak SovereignCalm *me = self;
    BOOL waiting = self.depth > 0 || (self.sleep && !self.card);     // light at once, not at the next look; and somebody who touches is awake
    [SovereignAdvance shared].onTouch = waiting ? ^{
        NSDate *at = me.clock();
        [me p_touches:at];
        if (![me p_over]) return;
        if (me.card.isDark) [me p_stir]; else if ([me p_level:at] > 0) [me p_light:at];
    } : nil;
    UIWindow *w = self.session.feedInFront.viewIfLoaded.window ?: [self p_cell].viewIfLoaded.window;
    if (self.depth <= 0) {
        [self p_shadeOff];
        return;
    }
    if (!w) return;
    if (self.shade.window != w) {
        [self.shade removeFromSuperview];
        UIView *shade = self.shade = [UIView new];
        shade.backgroundColor = [UIColor colorWithRed:0.03 green:0.012 blue:0 alpha:1];
        shade.alpha = 0;
        shade.userInteractionEnabled = NO;                // touches go through
        shade.accessibilityElementsHidden = YES;
        shade.layer.zPosition = 10000;                    // above sheets that come later
        sovFill(shade, w);
    }
    [UIView animateWithDuration:slowly delay:0 options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.shade.alpha = MAX(0.98 * nod, kDarkest * dusk); } completion:nil];
}
- (void)p_shadeOff {
    UIView *shade = self.shade;
    if (!shade) return;
    self.shade = nil;
    [UIView animateWithDuration:0.6 animations:^{ shade.alpha = 0; } completion:^(BOOL done) { [shade removeFromSuperview]; }];
}
- (UIViewController *)p_cell {
    id<SovFeedPlayer> p = [SovereignPlayer shared].player;
    return [p respondsToSelector:@selector(container)] ? [p container] : nil;
}

#pragma mark - Fade out at bedtime

- (double)p_level:(NSDate *)now {
    return self.fadeFrom && [SovereignManager on:kFade] ? SovCalmLevel([now timeIntervalSinceDate:self.fadeFrom], self.fadeOver) : 0;
}

- (void)p_dusk:(NSDate *)now {
    BOOL front = self.session.feedInFront != nil, night = [self isNight:now];
    if (!night && front) self.early = YES;
    if (!night || ![SovereignManager on:kFade]) { self.fadeFrom = self.landing = nil; return; }
    if (!front || self.session.cover) return;
    if (!self.fadeFrom) {                     // the hour has come, or you came after it
        self.fadeFrom = now;
        self.fadeOver = MIN(MAX([ud() integerForKey:kOver], 1), 120) * 60;
        self.landing = [now dateByAddingTimeInterval:self.fadeOver];
    }
    // With "Stop every night" on, Session has the last word, and its own card for it.
    if ([self p_level:now] < 1 || self.session.hasCutoff) return;
    if ([self p_seemsAsleep:now]) [self p_fellAsleep:now]; else [self rest:SovCalmBedtime];
}

// A sitting that began after the cutoff is Session's from the start. One that was going on
// then ends when it is dark.
- (BOOL)holdsNight {
    if (!self.early || ![SovereignManager on:kFade]) return NO;
    NSDate *now = self.clock();
    return [self isNight:now] && (!self.landing || [now compare:self.landing] == NSOrderedAscending);
}

- (void)p_light:(NSDate *)now {
    if (!self.fadeFrom) return;
    NSTimeInterval left = self.fadeOver * (1 - [self p_level:now]);
    self.fadeFrom = [now dateByAddingTimeInterval:kLight];
    self.fadeOver = MAX(left, kAgain);
    // Unless Session stops before that: then it is dark again by the time it does.
    NSTimeInterval end = [self.landing timeIntervalSinceDate:now];
    if (self.session.hasCutoff && end > 0 && end < kLight + self.fadeOver) {
        self.fadeOver = MIN(end / 3, kAgain);
        self.fadeFrom = [self.landing dateByAddingTimeInterval:-self.fadeOver];
    }
    [self p_draw:0.6];
}

- (void)p_newBedtime {
    self.fadeFrom = self.landing = nil;
    [self tick];
}

// A tap would pause the video. In the dark the first one means light, and TikTok does not
// hear about it. Only on the video itself: the buttons, the caption and the tabs keep theirs.
- (void)p_listenForTap:(BOOL)on {
    UIView *page = self.session.feedInFront.viewIfLoaded;
    if (on && page && self.tap.view != page) {
        [self.tap.view removeGestureRecognizer:self.tap];
        self.tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_tapped)];
        self.tap.delegate = self;
        [page addGestureRecognizer:self.tap];
    }
    if (on || !self.tap.enabled) { self.tap.enabled = on; return; }
    // The finger that brought the light is still on its way to TikTok as a tap, and that
    // would pause the video. So this one goes on listening for a moment.
    __weak SovereignCalm *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (me.depth <= 0.12) me.tap.enabled = NO; });
}
// Comments, or a screen of its own: a tap there never reaches the page.
- (BOOL)p_over {
    UIViewController *feed = self.session.feedInFront;
    SEL comments = NSSelectorFromString(@"isCommentPanelShowing");    // B16@0:8
    if ([feed respondsToSelector:comments] && ((BOOL (*)(id, SEL))objc_msgSend)(feed, comments)) return YES;
    return feed.presentedViewController || feed.viewIfLoaded.window.rootViewController.presentedViewController;
}
- (void)p_tapped {
    [self p_light:self.clock()];
    [[SovereignHush shared] tapped];                      // the first tap brings the sound too, and it did not hear this one
}

+ (BOOL)isVideo:(CGPoint)p in:(CGSize)size {
    return p.x > 0 && p.x < size.width - 84 && p.y > 120 && p.y < size.height - 230;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isKindOfClass:UIControl.class] && [SovereignCalm isVideo:[touch locationInView:g.view] in:g.view.bounds.size];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return other != self.tap && [other isKindOfClass:UITapGestureRecognizer.class];
}

#pragma mark - You fell asleep here

- (void)p_touches:(NSDate *)now {
    NSUInteger t = [SovereignAdvance shared].touches;
    if (t == self.touches) return;
    self.touches = t;
    if (self.sleep && !self.card && fabs([now timeIntervalSinceDate:self.sleep.to]) < kStir) [self forget];     // awake after all
    [self p_awake:now];
}

// Somebody is there: start again from this video.
- (void)p_awake:(NSDate *)now {
    self.touchedAt = now;
    self.volume = AVAudioSession.sharedInstance.outputVolume;
    self.alone = self.ranOn = 0;
    self.here = nil;
    self.picture = nil;
    self.awakeModel = self.model;
    if (!self.nodding && !self.asleep) return;
    self.nodding = nil;
    self.asleep = NO;
    [self p_draw:0.6];
}

// A video ended, or went on to the next, without anybody.
- (void)p_alone:(id<SovFeedPlayer>)player now:(NSDate *)now {
    self.alone++;
    if (![SovereignManager on:kAsleep] || ![self isEvening:now]) return;
    if (!self.here) self.here = [SovereignJournal factsAbout:self.awakeModel];
    // Once, and not of every video that plays twice while you watch it.
    BOOL quiet = self.alone > 1 || [now timeIntervalSinceDate:self.touchedAt] > 45;
    if (self.picture || !quiet || !player || [player model] != self.awakeModel) return;
    UIImage *frame = SovFrameOf(player);
    if (!frame) return;
    CGFloat k = 480 / MAX(frame.size.width, frame.size.height);
    CGSize small = CGSizeMake(MAX(round(frame.size.width * k), 1), MAX(round(frame.size.height * k), 1));
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    format.opaque = YES;
    self.picture = [[[UIGraphicsImageRenderer alloc] initWithSize:small format:format] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [frame drawInRect:(CGRect){CGPointZero, small}];
    }];
}

- (BOOL)p_seemsAsleep:(NSDate *)now { return [self p_seemsAsleep:now after:1]; }
- (BOOL)p_seemsAsleep:(NSDate *)now after:(double)share {
    NSTimeInterval after = MIN(MAX([ud() integerForKey:kAfter], 5), 120) * 60 * share;
    return [SovereignManager on:kAsleep] && self.alone > 0 && self.touchedAt && [now timeIntervalSinceDate:self.touchedAt] >= after
        && ([self isEvening:now] || [self isEvening:self.touchedAt]);
}

- (void)p_nod:(NSDate *)now {
    UIApplication *app = UIApplication.sharedApplication;
    // TikTok sounds in the background while you do something else, or iOS had it frozen.
    BOOL busy = app.applicationState == UIApplicationStateBackground && app.protectedDataAvailable;
    BOOL frozen = self.tickedAt && [now timeIntervalSinceDate:self.tickedAt] > 60;
    // Listening is meant to go on without a finger, and VoiceOver keeps its touches to itself.
    BOOL unseen = [SovereignListen on] || UIAccessibilityIsVoiceOverRunning() || UIAccessibilityIsSwitchControlRunning();
    BOOL buttons = fabsf(AVAudioSession.sharedInstance.outputVolume - self.volume) > 0.01;      // somebody pressed louder or quieter
    // Paused, by you or by turning the phone over. Not the gap between two videos.
    id<SovFeedPlayer> player = [SovereignPlayer shared].player;
    BOOL still = player && ![player isPlaying] && !self.asleep && !self.card && !self.nodding;
    if (!still) self.pausedSince = nil; else if (!self.pausedSince) self.pausedSince = now;
    BOOL paused = still && [now timeIntervalSinceDate:self.pausedSince] >= 10;
    if (busy || frozen || unseen || buttons || paused || ![SovereignManager on:kAsleep]) { [self p_awake:now]; return; }
    BOOL arranged = [SovereignPlayer shared].sleep != SovSleepOff;       // it will stop by itself, when you said
    if (arranged || self.asleep || (self.session.feedInFront && self.session.cover)) { self.nodding = nil; return; }
    if (!self.nodding) { if ([self p_seemsAsleep:now]) { [self hush]; self.nodding = now; } }
    else if ([now timeIntervalSinceDate:self.nodding] >= kNod) [self p_fellAsleep:now];
}

- (void)p_remember:(NSDate *)now {
    NSDictionary *f = self.here ?: [SovereignJournal factsAbout:self.awakeModel ?: self.model];
    if (!f) return;
    SovCalmSleep *s = [SovCalmSleep new];
    s.item = f[@"item"]; s.uid = f[@"uid"]; s.handle = f[@"handle"]; s.photo = [f[@"photo"] boolValue];
    NSString *caption = f[@"caption"];
    s.caption = caption.length > 200 ? [caption substringToIndex:[caption rangeOfComposedCharacterSequenceAtIndex:200].location] : caption;
    s.from = self.touchedAt; s.to = now; s.videos = self.ranOn;
    self.sleep = s;
    [self p_save];
}

- (void)p_fellAsleep:(NSDate *)now {
    self.nodding = nil;
    [self p_remember:now];
    [[SovereignPlayer shared].player pause];            // with the screen locked too
    if (self.session.feedInFront && self.sleep) { [self rest:SovCalmAsleep]; return; }
    self.asleep = YES;
    [self p_draw:0.5];
}

// The black card was touched, or TikTok was opened again with it still there.
- (void)p_stir {
    if (fabs([self.clock() timeIntervalSinceDate:self.sleep.to]) >= kStir) { [self.card wake]; [self p_draw:0.6]; return; }
    SovCalmCard *card = self.card;
    [self forget];
    [self p_back:card];
}

- (void)forget {
    self.sleep = nil;
    [self p_save];
}

+ (NSString *)p_path:(NSString *)name {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [[docs stringByAppendingPathComponent:@"Sovereign"] stringByAppendingPathComponent:name];
}
static dispatch_queue_t sovFiles(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("tweak.sovereign.calm", DISPATCH_QUEUE_SERIAL); });
    return q;
}
- (void)p_load {
    NSData *d = [NSData dataWithContentsOfFile:[SovereignCalm p_path:@"calm.json"]];
    id saved = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if (![saved isKindOfClass:NSDictionary.class]) return;
    self.sleep = [SovCalmSleep sleepFrom:saved[@"asleep"]];
    self.picture = nil;
    // Closing TikTok does not bring the color back. Time does.
    NSDictionary *d2 = [saved[@"drain"] isKindOfClass:NSDictionary.class] ? saved[@"drain"] : nil;
    if ([d2[@"n"] isKindOfClass:NSNumber.class] && [d2[@"at"] isKindOfClass:NSNumber.class] && fabs(self.clock().timeIntervalSince1970 - [d2[@"at"] doubleValue]) < SovSessionGap) {
        self.drained = MAX(self.drained, [d2[@"n"] integerValue]);
        if ([d2[@"before"] isKindOfClass:NSNumber.class]) self.drainedBefore = MAX([d2[@"before"] integerValue], -self.drained);
        if ([d2[@"back"] isKindOfClass:NSNumber.class]) self.returned = MAX([d2[@"back"] integerValue], 0);
        [self p_backAfter:self.clock().timeIntervalSince1970 - [d2[@"at"] doubleValue]];
    }
    if ([saved[@"quiet"] isKindOfClass:NSNumber.class]) self.quietUntil = [NSDate dateWithTimeIntervalSince1970:[saved[@"quiet"] doubleValue]];
}
- (void)p_save {
    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
    saved[@"asleep"] = self.sleep.saved;
    if (self.drained) saved[@"drain"] = @{@"n": @(self.drained), @"before": @(self.drainedBefore), @"back": @(self.returned), @"at": @(self.clock().timeIntervalSince1970)};
    saved[@"quiet"] = self.quietUntil ? @(self.quietUntil.timeIntervalSince1970) : nil;
    UIImage *picture = self.sleep ? self.picture ?: [UIImage imageWithContentsOfFile:[SovereignCalm p_path:@"asleep.jpg"]] : nil;
    dispatch_async(sovFiles(), ^{
        NSString *file = [SovereignCalm p_path:@"calm.json"], *jpg = [SovereignCalm p_path:@"asleep.jpg"];
        NSFileManager *fm = NSFileManager.defaultManager;
        [fm createDirectoryAtPath:file.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSJSONSerialization dataWithJSONObject:saved options:0 error:nil] writeToFile:file atomically:YES];
        NSData *d = picture ? UIImageJPEGRepresentation(picture, 0.8) : nil;
        if (d) [d writeToFile:jpg atomically:YES]; else [fm removeItemAtPath:jpg error:nil];
    });
}

#pragma mark - My last one

- (BOOL)isLast { return self.lastItem != nil; }

- (void)lastOne:(id)model {
    [SovereignMeet used:@"last"];
    NSString *item = sovString(model, @"itemID") ?: self.item;
    if (!item) return;
    self.lastItem = item;
    SovereignPlayer *player = [SovereignPlayer shared];
    self.timerEnds = player.sleep == SovSleepTimer ? [self.clock() dateByAddingTimeInterval:player.sleepLeft] : nil;
    if ([sovString([player.player model], @"itemID") isEqual:item]) [player stopAtEndOfVideo];   // a photo post has no end but yours
    __weak SovereignCalm *me = self;
    [self say:@"This is your last video. Enjoy it." buttons:@[@"Never mind"] for:5 picked:^(NSInteger i) { [me notLastOne]; }];
}
- (void)notLastOne {
    [self p_forgetLast];
    [self hush];
}
- (void)p_forgetLast {
    if (!self.lastItem) return;
    self.lastItem = nil;
    SovereignPlayer *player = [SovereignPlayer shared];
    if (player.sleep == SovSleepEndOfVideo) [player cancelSleep];
    // A sleep timer of yours was running before, and the player has room for one only.
    NSTimeInterval left = [self.timerEnds timeIntervalSinceDate:self.clock()];
    if (self.timerEnds && left > 1 && player.sleep == SovSleepOff) [player sleepAfterMinutes:left / 60];
    self.timerEnds = nil;
}

#pragma mark - Resting

- (void)rest:(SovCalmWhy)why {
    [self hush];
    [self p_forgetLast];
    self.owed = SovCalmNone;
    if (!self.session.feedInFront) { self.owed = why; return; }
    SovCalmCard *card = why == SovCalmAsleep ? [self p_sleepCard] : [[SovCalmCard alloc] initWithWhy:why night:[self isNight:self.clock()] bedtime:why == SovCalmDrained ? @(self.drainedBefore + self.drained - 1).stringValue : sovBedtime()];
    __weak SovereignCalm *me = self;
    __weak SovCalmCard *weakCard = card;
    card.onBack = ^{
        if (why == SovCalmAsleep) [me forget];
        if (why == SovCalmOnly) me.letIn = YES;         // for this sitting. Half an hour away, and it rests again
        if (why == SovCalmDrained) {                    // twenty more in gray, and five each time after that. The one behind the card is the first
            me.returned++;
            me.drainedBefore += me.drained - 2 * me.p_lasts - 1;
            me.drained = 2 * me.p_lasts + 1;
        }
        [me p_back:weakCard];
    };
    self.card = card;
    [self.session rest:card];
    [self p_floorUnder:card];
    // TikTok keeps the screen on while something plays. Nothing does now, so the phone may lock.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakCard && me.session.cover == weakCard) UIApplication.sharedApplication.idleTimerDisabled = NO;
    });
}

- (SovCalmCard *)p_sleepCard {
    SovCalmSleep *sleep = self.sleep;
    UIImage *picture = self.picture ?: [UIImage imageWithContentsOfFile:[SovereignCalm p_path:@"asleep.jpg"]];
    BOOL here = [sovString(sovValue(self.session.feedInFront, @"currentAweme"), @"itemID") isEqual:sleep.item];
    SovCalmCard *card = [[SovCalmCard alloc] initWithSleep:sleep picture:picture here:here];
    __weak SovereignCalm *me = self;
    card.onStir = ^{ [me p_stir]; };
    if (!here) card.onThere = ^{
        SovJournalEntry *e = [SovJournalEntry new];
        e.item = sleep.item; e.uid = sleep.uid; e.handle = sleep.handle; e.photo = sleep.photo;
        UIViewController *from = me.session.feedInFront;
        [me forget];
        [me p_back:me.card];
        if (from) [SovJournalKeeper open:e from:from];
    };
    return card;
}

// The card lies on the page. TikTok's tab bar below it can be white, and stays as bright as it was.
- (void)p_floorUnder:(SovCalmCard *)card {
    UIWindow *w = card.window;
    if (!w) return;
    CGFloat top = CGRectGetMaxY([card convertRect:card.bounds toView:w]);
    if (top < 1 || top > CGRectGetHeight(w.bounds) - 1) return;
    UIView *floor = [[UIView alloc] initWithFrame:CGRectMake(0, top, CGRectGetWidth(w.bounds), CGRectGetHeight(w.bounds) - top)];
    floor.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    floor.backgroundColor = UIColor.blackColor;
    floor.userInteractionEnabled = NO;                  // the tabs go on working
    floor.accessibilityElementsHidden = YES;
    floor.alpha = 0;
    [w addSubview:floor];
    [UIView animateWithDuration:0.5 animations:^{ floor.alpha = 0.82; }];
    // It goes with the card, whoever takes that away, and while another screen is in front.
    __weak SovCalmCard *weak = card;
    [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        BOOL here = weak.window == w && !w.rootViewController.presentedViewController;
        if (here) return;
        [t invalidate];
        [UIView animateWithDuration:0.25 animations:^{ floor.alpha = 0; } completion:^(BOOL done) { [floor removeFromSuperview]; }];
    }];
}

- (void)p_back:(SovCalmCard *)card {
    if (!card || card != self.card) return;
    self.card = nil;
    [self p_light:self.clock()];                        // back in, and not into the dark
    [self p_awake:self.clock()];
    [self.session lift:card];
}

#pragma mark - Offering to stop

// Only where it cannot be in the way, and not again for a while.
- (BOOL)p_mayOffer:(NSDate *)now {
    UIViewController *feed = self.session.feedInFront;
    if (!feed || self.session.cover || self.line || self.isLast || self.nodding || self.asleep || [SovereignListen on] || [SovereignListen shared].ending) return NO;
    NSTimeInterval quiet = [self.quietUntil timeIntervalSinceDate:now];
    if (now && quiet > 0 && quiet <= kAnswered) return NO;      // more than that: the clock was set back
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    if (feed.presentedViewController || feed.viewIfLoaded.window.rootViewController.presentedViewController) return NO;
    SEL comments = NSSelectorFromString(@"isCommentPanelShowing");    // B16@0:8
    return ![feed respondsToSelector:comments] || !((BOOL (*)(id, SEL))objc_msgSend)(feed, comments);
}

- (BOOL)isFree { return [self p_mayOffer:self.clock()]; }
- (BOOL)maySpeak { return [self p_mayOffer:nil]; }
- (NSInteger)skippedInARow { return self.skips; }
- (NSInteger)manySkips { return self.many; }

- (void)p_quietFor:(NSTimeInterval)seconds {
    self.quietUntil = [self.clock() dateByAddingTimeInterval:seconds];
    [self p_save];                                      // it counts after TikTok was closed as well
}

- (BOOL)offer:(SovCalmWhy)why for:(NSTimeInterval)seconds {
    NSDate *now = self.clock();
    if (![self p_mayOffer:now]) return NO;
    [self p_quietFor:kQuiet];
    NSString *text = why == SovCalmGood ? @"That was a good video to end on. Want to stop scrolling?" : [self isNight:now] ? @"You\u2019ve been skipping a lot of videos. Want to stop scrolling for tonight?" : @"You\u2019ve been skipping a lot of videos. Want to stop scrolling?";
    __weak SovereignCalm *me = self;
    [self say:text buttons:@[@"Stop scrolling", @"Keep scrolling"] for:seconds picked:^(NSInteger i) {
        if (i == 0) [me rest:why];
        else [me p_quietFor:kAnswered];
    }];
    self.saying = self.line ? why : SovCalmNone;
    return self.line != nil;
}

- (void)p_offerGood:(NSDate *)now {
    if (![SovereignManager on:kGood]) return;
    BOOL late = [self isNight:now] || [self isNight:[now dateByAddingTimeInterval:kLate]];
    if (!late && !self.session.isNearEnd) return;
    NSString *item = self.item;
    if ([self offer:SovCalmGood for:kSay]) self.offered = item;
}

// What is usual for this person: how many of the last thirty days' videos they skipped.
- (void)p_askUsual:(NSDate *)now {
    if (![SovereignManager on:kDull] || ![SovereignJournal isOn] || (self.askedAt && fabs([now timeIntervalSinceDate:self.askedAt]) < 12 * 3600)) return;
    self.askedAt = now;
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                                                               fromDate:[now dateByAddingTimeInterval:-30 * 86400]];
    __weak SovereignCalm *me = self;
    [[SovereignJournal shared] ask:@"SELECT count(*), sum(seconds < 3) FROM day WHERE day >= ? AND blocked = 0 AND elsewhere = 0"
                              with:@[@(c.year * 10000 + c.month * 100 + c.day)] then:^(NSArray<NSArray *> *rows) {
        NSArray *r = rows.firstObject;
        if (r.count == 2 && [r[0] isKindOfClass:NSNumber.class] && [r[1] isKindOfClass:NSNumber.class]) me.many = SovCalmMany([r[1] integerValue], [r[0] integerValue]);
    }];
}

#pragma mark - Saying something

- (void)say:(NSString *)text buttons:(NSArray *)titles for:(NSTimeInterval)seconds picked:(void (^)(NSInteger))picked {
    [self say:text symbol:titles.count ? @"moon.fill" : nil color:UIColor.systemIndigoColor buttons:titles for:seconds picked:picked];
}
- (void)say:(NSString *)text symbol:(NSString *)symbol color:(UIColor *)color buttons:(NSArray *)titles for:(NSTimeInterval)seconds picked:(void (^)(NSInteger))picked {
    [self hush];
    UIView *page = [self p_page];
    if (!page) return;
    __weak SovereignCalm *me = self;
    __block __weak SovCalmLine *weak = nil;
    SovCalmLine *line = [[SovCalmLine alloc] initWithText:text buttons:titles picked:^(NSInteger i) {
        SovCalmLine *asked = weak;
        if (i < 0) { [me hush]; return; }
        // The answer may turn the card into its result. If it does not, the card is done.
        if (picked) picked(i);
        if (me.line == asked && !asked.became) [me hush];
    }];
    weak = line;
    line.color = color; line.symbol = symbol;
    [line showOn:page];
    self.line = line;
    BOOL spoken = UIAccessibilityIsVoiceOverRunning();
    if (spoken) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, line);
    [self performSelector:@selector(hush) withObject:nil afterDelay:spoken ? 30 : seconds];
}
- (void)tell:(NSString *)text undo:(dispatch_block_t)undo {
    SovCalmLine *line = self.line.low ? self.line : nil;
    if (!line) {
        UIView *page = [self p_page];
        if (!page) return;
        [self hush];
        line = [[SovCalmLine alloc] initWithText:text buttons:@[@""] picked:nil];
        [line become:text good:YES undo:undo];
        [line showOn:page];
        self.line = line;
    } else [line become:text good:YES undo:undo];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hush) object:nil];
    [self performSelector:@selector(hush) withObject:nil afterDelay:undo ? 5 : 3.2];
}

- (void)hush {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hush) object:nil];
    SovCalmLine *line = self.line;
    self.saying = SovCalmNone;
    if (!line) return;
    self.line = nil;
    [line leave];
}
@end

#pragma mark - The veil

@implementation SovCalmVeil {
    __weak id<SovFeedPlayer> _player;
    double _start;
    BOOL _lifted;
}
static char kVeil;
+ (SovCalmVeil *)on:(UIViewController *)cell { return cell ? objc_getAssociatedObject(cell, &kVeil) : nil; }
+ (instancetype)over:(UIViewController *)cell player:(id<SovFeedPlayer>)player item:(NSString *)item {
    SovCalmVeil *v = [self new];
    v->_player = player;
    v->_item = [item copy];
    v.backgroundColor = [UIColor colorWithWhite:0.03 alpha:1];
    v.userInteractionEnabled = NO;
    v.accessibilityElementsHidden = YES;
    v.layer.zPosition = 1000;                                // over whatever TikTok adds to the video meanwhile
    objc_setAssociatedObject(cell, &kVeil, v, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    sovFill(v, cell.view);
    [SovereignPlayer mute:player on:YES];
    __weak SovCalmVeil *weakVeil = v;      // whatever happens, this is the longest it stays
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakVeil lift]; });
    return v;
}
- (void)liftAfter:(NSTimeInterval)seconds {
    double t = [_player currentPlaybackTime];
    _start = isfinite(t) && t > 1.5 ? t : 0;                 // TikTok may start where you left off last time
    [SovereignPlayer mute:_player on:YES];
    __weak SovCalmVeil *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me p_begin]; });
}
- (void)p_begin {
    if (_lifted) return;
    double t = [_player currentPlaybackTime];
    if (t - _start > 0.2) [_player seekToTime:_start completion:^(BOOL ok) {}];
    __weak SovCalmVeil *me = self;                           // the picture gets there a moment later
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me lift]; });
}
- (void)lift {
    if (_lifted) return;
    _lifted = YES;
    UIViewController *cell = (UIViewController *)self.superview.nextResponder;
    if ([cell isKindOfClass:UIViewController.class] && [SovCalmVeil on:cell] == self) objc_setAssociatedObject(cell, &kVeil, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [SovereignPlayer mute:_player on:NO];
    [UIView animateWithDuration:0.5 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
}
@end

#pragma mark - Bedtime

@implementation SovCalmBedtimeSheet {
    dispatch_block_t _changed;
}
+ (UIViewController *)sheetThen:(dispatch_block_t)changed {
    SovCalmBedtimeSheet *vc = [self new];
    vc->_changed = [changed copy];
    UINavigationController *nav = sovNav(vc);
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sovHalfSheet(nav);          // nearly solid, or the video shows through the numbers
    return nav;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Bedtime";
    self.view.backgroundColor = UIColor.clearColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    UIDatePicker *wheel = [UIDatePicker new];
    wheel.datePickerMode = UIDatePickerModeTime;
    wheel.preferredDatePickerStyle = UIDatePickerStyleWheels;
    wheel.accessibilityLabel = @"Bedtime";
    NSInteger m = [SovereignSession cutoff];
    wheel.date = [NSCalendar.currentCalendar dateBySettingHour:m / 60 minute:m % 60 second:0 ofDate:NSDate.date options:0] ?: NSDate.date;
    [wheel addTarget:self action:@selector(turned:) forControlEvents:UIControlEventValueChanged];
    UILabel *text = sovLabel(@"Your night lasts until 5 in the morning. This is the same time as \u201CStop my feed at\u201D in Session.", UIFontTextStyleFootnote, 0, UIColor.secondaryLabelColor);
    UIStackView *all = sovStack(@[wheel, text], UILayoutConstraintAxisVertical, 8);
    UIScrollView *scroll = [UIScrollView new];
    sovFill(scroll, self.view);
    [scroll addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:16], [all.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-16],
        [all.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:24], [all.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-24],
    ]];
}
- (void)turned:(UIDatePicker *)wheel {
    [ud() setInteger:sovMinute(wheel.date) forKey:kBedtime];
    if (_changed) _changed();
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - The card

@implementation SovCalmCard {
    UIView *_black;
}

static UIImage *sovSymbol(NSString *name) {
    return [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightLight]];
}

- (instancetype)initWithWhy:(SovCalmWhy)why night:(BOOL)night bedtime:(NSString *)time {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _why = why;
    _title = night ? @"Good night" : @"See you later";
    switch (why) {
        case SovCalmLast:    _text = @"That was your last video."; break;
        case SovCalmDull:    _text = @"There\u2019ll be better videos later."; break;
        case SovCalmGood:    _text = @"That was a good video to end on."; break;
        case SovCalmDrained: {
            BOOL color = [SovereignManager on:kPicture], soft = [SovereignManager on:kSoft];
            _text = [NSString stringWithFormat:!color && !soft ? @"You watched %@ videos. That\u2019s enough for now."
                : !color ? @"You watched %@ videos. The longer you stay away from your feed, the more normal your videos sound again."
                : [ud() integerForKey:kDrainHow] == 3 ? @"You watched %@ videos. The longer you stay away from your feed, the bigger your videos get again."
                : @"You watched %@ videos. The longer you stay away from your feed, the more color comes back.", time];
            break;
        }
        case SovCalmChapter: _text = @"This is a good place to stop scrolling."; break;
        case SovCalmLeft:    _text = @"You stopped scrolling on your own. That\u2019s the hard part."; break;
        case SovCalmBedtime: _text = [NSString stringWithFormat:@"It\u2019s past %@.", time]; break;
        case SovCalmOnly:    _title = @"Messages only"; _text = [ud() integerForKey:kOnly] == 1 ? @"Your feed is off until tomorrow. Your inbox, search and profiles still work." : @"Your feed is off. Your inbox, search and profiles still work."; break;
        default: break;
    }
    if (why == SovCalmOnly) { [self p_restWith:sovSymbol(@"bubble.left.and.bubble.right") more:nil]; return self; }
    [self p_restWith:sovSymbol(night ? @"moon.stars" : @"cup.and.saucer") more:nil];
    return self;
}
- (instancetype)initWithPicked:(NSInteger)seen of:(NSInteger)looked {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _why = SovCalmPicked;
    _title = @"That\u2019s it";
    _text = looked > seen ? [NSString stringWithFormat:@"The best %ld out of %ld videos.", (long)seen, (long)looked] : [NSString stringWithFormat:@"%ld good videos.", (long)seen];
    [self p_restWith:sovSymbol(@"sparkles") more:[NSString stringWithFormat:@"%ld more good videos", (long)seen]];
    return self;
}
- (void)p_restWith:(UIImage *)picture more:(NSString *)more {
    __weak SovCalmCard *me = self;
    UIImageView *symbol = [[UIImageView alloc] initWithImage:picture];
    symbol.contentMode = UIViewContentModeCenter;
    symbol.tintColor = UIColor.tertiaryLabelColor;
    UILabel *title = sovLabel(_title, UIFontTextStyleTitle1, UIFontDescriptorTraitBold, [UIColor colorWithWhite:1 alpha:0.86]);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *words = sovStack(@[symbol, title, sovLabel(_text, UIFontTextStyleBody, 0, UIColor.secondaryLabelColor)], UILayoutConstraintAxisVertical, 12);
    [words setCustomSpacing:20 afterView:symbol];
    SovAfterLine *after = _why == SovCalmOnly ? nil : [SovAfterLine line];
    if (after) { [words addArrangedSubview:after]; [words setCustomSpacing:30 afterView:words.arrangedSubviews[2]]; }
    SovRecapStrip *strip = _why == SovCalmOnly ? nil : [[SovereignRecap shared] strip];
    if (strip) { UIView *last = words.arrangedSubviews.lastObject; [words addArrangedSubview:strip]; [words setCustomSpacing:28 afterView:last]; }
    UIButtonConfiguration *quiet = [UIButtonConfiguration plainButtonConfiguration];
    quiet.baseForegroundColor = UIColor.secondaryLabelColor;
    UIButton *back = sovButton(@"Back to my feed", quiet, UIFontTextStyleBody, 44, ^{ if (me.onBack) me.onBack(); });
    NSMutableArray *buttons = [NSMutableArray arrayWithObject:back];
    if (more) {
        UIButtonConfiguration *gray = [UIButtonConfiguration filledButtonConfiguration];
        gray.baseForegroundColor = UIColor.whiteColor; gray.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
        gray.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        [buttons insertObject:sovButton(more, gray, UIFontTextStyleHeadline, 52, ^{ if (me.onMore) me.onMore(); }) atIndex:0];
    }
    [self p_lay:words buttons:sovStack(buttons, UILayoutConstraintAxisVertical, 8) spare:@[^{ symbol.hidden = YES; }, ^{ strip.small = YES; }, ^{ after.hidden = YES; }, ^{ strip.hidden = YES; }]];
}

- (instancetype)initWithSleep:(SovCalmSleep *)sleep picture:(UIImage *)picture here:(BOOL)here {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _why = SovCalmAsleep;
    _title = @"You fell asleep here";
    _text = sleep.text;
    __weak SovCalmCard *me = self;
    UILabel *title = sovLabel(_title, UIFontTextStyleTitle1, UIFontDescriptorTraitBold, [UIColor colorWithWhite:1 alpha:0.86]);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIImageView *top;
    if (picture) {
        top = [[UIImageView alloc] initWithImage:picture];
        top.contentMode = UIViewContentModeScaleAspectFill;
        top.clipsToBounds = YES;
        top.layer.cornerRadius = 14;
        top.layer.cornerCurve = kCACornerCurveContinuous;
        top.alpha = 0.85;
        [top.heightAnchor constraintEqualToConstant:168].active = YES;
        [top.widthAnchor constraintEqualToConstant:MIN(MAX(168 * picture.size.width / picture.size.height, 80), 280)].active = YES;
        top.accessibilityIgnoresInvertColors = YES;
    } else {
        top = [[UIImageView alloc] initWithImage:sovSymbol(@"bed.double")];
        top.contentMode = UIViewContentModeCenter;
        top.tintColor = UIColor.tertiaryLabelColor;
    }
    NSMutableArray *rows = [NSMutableArray arrayWithObjects:top, title, nil];
    // With very large text there is room for the words or for the picture.
    BOOL big = UIContentSizeCategoryIsAccessibilityCategory(UIScreen.mainScreen.traitCollection.preferredContentSizeCategory);
    top.hidden = big;
    if (sleep.handle) [rows addObject:sovLabel([@"@" stringByAppendingString:sleep.handle], UIFontTextStyleHeadline, 0, [UIColor colorWithWhite:1 alpha:0.86])];
    if (sleep.caption) {
        UILabel *caption = sovLabel(sleep.caption, UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor);
        caption.numberOfLines = 2;
        [rows addObject:caption];
    }
    UILabel *text = sovLabel(_text, UIFontTextStyleBody, 0, UIColor.secondaryLabelColor);
    [rows addObject:text];
    UIStackView *words = sovStack(rows, UILayoutConstraintAxisVertical, 4);
    words.alignment = UIStackViewAlignmentCenter;
    [words setCustomSpacing:20 afterView:top];
    [words setCustomSpacing:14 afterView:title];
    [words setCustomSpacing:18 afterView:rows[rows.count - 2]];

    UIButtonConfiguration *plain = [UIButtonConfiguration plainButtonConfiguration], *gray = [UIButtonConfiguration filledButtonConfiguration];
    gray.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    plain.baseForegroundColor = UIColor.secondaryLabelColor;
    gray.baseForegroundColor = UIColor.whiteColor;
    gray.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    UIButton *there = sovButton(@"Go back to that video", gray, UIFontTextStyleHeadline, 52, ^{ if (me.onThere) me.onThere(); });
    there.hidden = here;
    UIButton *back = sovButton(here ? @"Back to my feed" : @"Start with a new video", plain, UIFontTextStyleBody, 44, ^{ if (me.onBack) me.onBack(); });
    [self p_lay:words buttons:sovStack(@[there, back], UILayoutConstraintAxisVertical, 8) spare:@[^{ top.hidden = YES; }]];

    // Nothing that shines, until somebody is there to read it.
    _black = [UIView new];
    _black.backgroundColor = UIColor.blackColor;
    UIImageView *moon = [[UIImageView alloc] initWithImage:sovSymbol(@"moon")];
    moon.tintColor = [UIColor colorWithWhite:1 alpha:0.12];
    moon.contentMode = UIViewContentModeCenter;
    sovFill(moon, _black);
    sovFill(_black, self);
    [_black addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_stirred)]];
    _black.isAccessibilityElement = YES;
    _black.accessibilityViewIsModal = YES;
    _black.accessibilityTraits = UIAccessibilityTraitButton;
    _black.accessibilityLabel = @"Your feed is taking a break";
    return self;
}
- (void)p_stirred { if (self.onStir) self.onStir(); }
- (BOOL)isDark { return _black != nil; }
- (void)wake {
    UIView *black = _black;
    _black = nil;
    black.accessibilityViewIsModal = NO;
    [UIView animateWithDuration:0.8 animations:^{ black.alpha = 0; } completion:^(BOOL done) { [black removeFromSuperview]; }];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self);
}

// Almost black, the words in the middle and the buttons where Session has its own.
- (void)p_lay:(UIStackView *)words buttons:(UIStackView *)buttons spare:(NSArray<dispatch_block_t> *)spare {
    sovFill([[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]], self);
    UIView *dark = [UIView new];
    dark.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    sovFill(dark, self);
    [self layWords:words buttons:buttons lift:40 spare:spare];
}
@end
