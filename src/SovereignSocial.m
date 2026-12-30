#import "SovereignSocial.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kCheck = @"sov_followCheck", *const kAsk = @"sov_askSend";
static NSString *const kTold = @"SovereignFollowTold";      // the reason was said. Not a setting, so not under sov_

static const NSTimeInterval kWait = 12;      // people saw it as soon as they opened the profile again
static const NSTimeInterval kApart = 10;     // between two looks
static const NSTimeInterval kMost = 45;      // further away than this, a follow is left alone
static const NSTimeInterval kSettle = 2;     // you may have unfollowed them yourself a moment ago

NSTimeInterval SovFollowTurn(NSTimeInterval now, NSTimeInterval last) {
    NSTimeInterval wait = MAX(kWait, last + kApart - now);
    return wait > kMost ? -1 : wait;
}
BOOL SovFollowCounts(NSInteger answered) { return answered == 1 || answered == 2; }

static UIWindow *sovWindow(void) {
    UIWindow *any = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow) return w;
            any = any ?: w;
        }
    }
    return any;
}
static id sovAsk(id obj, NSString *key) { return [obj respondsToSelector:NSSelectorFromString(key)] ? sovValue(obj, key) : nil; }

@interface SovereignSocial ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSUUID *> *waiting;     // people followed just now
@property (nonatomic) NSTimeInterval last;                                            // when the latest look is planned for
@property (nonatomic, strong) id listener;
@end

@implementation SovereignSocial

+ (instancetype)shared {
    static SovereignSocial *me; static dispatch_once_t once;
    dispatch_once(&once, ^{ me = [self new]; });
    return me;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _waiting = [NSMutableDictionary dictionary];
    _later = ^(NSTimeInterval seconds, dispatch_block_t then) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
    };
    // The request TikTok makes to show somebody. That you looked at a profile is told in another
    // one (TTKProfileViewsVisitor), so nobody sees you there. Scene 2 is what TikTok uses when it
    // only wants to know about a person.
    //   AWEProfileDataManager +getUserProfileWithID:scene:completion:   @40@0:8@16Q24@?32
    _look = ^(NSString *uid, void (^then)(id)) {
        Class data = NSClassFromString(@"AWEProfileDataManager");
        SEL get = NSSelectorFromString(@"getUserProfileWithID:scene:completion:");
        if (![data respondsToSelector:get]) { then(nil); return; }
        ((id (*)(id, SEL, NSString *, NSUInteger, id))objc_msgSend)(data, get, uid, 2, ^(id answer, NSError *error) {
            id user = [answer respondsToSelector:NSSelectorFromString(@"followStatus")] ? answer : sovAsk(answer, @"user");
            dispatch_async(dispatch_get_main_queue(), ^{ then([error isKindOfClass:[NSError class]] ? nil : user); });
        });
    };
    _say = ^(NSString *text, NSString *detail) { [SovSocialLine show:text detail:detail in:sovWindow()]; };
    return self;
}

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kCheck: @YES, kAsk: @YES}];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { [[self shared] listen]; }];
}

#pragma mark - A follow that did not stick

// Every follow and unfollow in TikTok, LIVE too, ends in a message to whoever listens to AWEUserMessage.
// AWEUserMessageListener is TikTok's own small listener: its init signs it up. Ours is one of those that
// also hears who it was, and whether it worked.
//   -didFinishFollowUser:status:error:     v40@0:8@16q24@32
//   -didFinishUnFollowUser:status:error:   v40@0:8@16q24@32
- (BOOL)listen {
    if (self.listener) return YES;
    Class theirs = NSClassFromString(@"AWEUserMessageListener");
    SEL make = NSSelectorFromString(@"initWithOnFollowStatusChanged:"), yes = NSSelectorFromString(@"didFinishFollowUser:status:error:"), no = NSSelectorFromString(@"didFinishUnFollowUser:status:error:");
    if (![theirs instancesRespondToSelector:make] || ![theirs instancesRespondToSelector:yes] || ![theirs instancesRespondToSelector:no]) return NO;
    Class ours = NSClassFromString(@"SovFollowListener");
    if (!ours) {
        ours = objc_allocateClassPair(theirs, "SovFollowListener", 0);
        void (^main)(dispatch_block_t) = ^(dispatch_block_t b) { if (NSThread.isMainThread) b(); else dispatch_async(dispatch_get_main_queue(), b); };
        class_addMethod(ours, yes, imp_implementationWithBlock(^(id me, id user, NSInteger status, NSError *error) {
            main(^{ [[SovereignSocial shared] followed:user status:status error:error]; });
        }), "v40@0:8@16q24@32");
        class_addMethod(ours, no, imp_implementationWithBlock(^(id me, id user, NSInteger status, NSError *error) {
            main(^{ [[SovereignSocial shared] unfollowed:user error:error]; });
        }), "v40@0:8@16q24@32");
        objc_registerClassPair(ours);
    }
    self.listener = ((id (*)(id, SEL, id))objc_msgSend)([ours alloc], make, ^(NSString *uid, NSInteger status) {});
    return self.listener != nil;
}

- (void)followed:(id)user status:(NSInteger)status error:(NSError *)error {
    NSString *uid = sovString(user, @"userID");
    if (error || !uid || ![SovereignManager on:kCheck]) return;      // an error TikTok shows itself
    if (status == 0) { [self p_undone:user]; return; }               // said yes, and did not do it
    if (!SovFollowCounts(status) || self.waiting[uid]) return;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime, wait = SovFollowTurn(now, self.last);
    if (wait < 0) return;
    self.last = now + wait;
    NSUUID *mine = NSUUID.UUID;
    self.waiting[uid] = mine;
    self.later(wait, ^{
        if (self.waiting[uid] != mine) return;
        self.look(uid, ^(id then) {
            // Unknown is not undone, and blocking somebody ends a follow as well.
            BOOL gone = [then respondsToSelector:NSSelectorFromString(@"followStatus")] && sovInteger(then, @"followStatus") == 0 && [sovAsk(then, @"blockStatus") integerValue] == 0;
            if (self.waiting[uid] != mine) return;
            if (!gone) { [self.waiting removeObjectForKey:uid]; return; }
            self.later(kSettle, ^{
                if (self.waiting[uid] != mine) return;
                [self.waiting removeObjectForKey:uid];
                [self p_undone:user];
            });
        });
    });
}

- (void)unfollowed:(id)user error:(NSError *)error {
    NSString *uid = sovString(user, @"userID");
    if (uid) [self.waiting removeObjectForKey:uid];
}

- (void)p_undone:(id)user {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSString *handle = sovString(user, @"customID") ?: sovString(user, @"nickname");
    NSString *detail = handle ? [@"@" stringByAppendingString:handle] : nil;
    if (!sovString(user, @"customID")) detail = handle;
    if (![ud boolForKey:kTold]) {
        [ud setBool:YES forKey:kTold];
        NSString *why = @"TikTok often limits follows in apps that didn\u2019t come from the App Store. Sovereign didn\u2019t cause this, and neither did you.";
        detail = detail ? [NSString stringWithFormat:@"%@\n%@", detail, why] : why;
    }
    self.say(@"TikTok undid that follow", detail);
}

#pragma mark - Before one touch sends something

+ (NSString *)questionFor:(id)who {
    NSString *name = [sovAsk(who, @"name") isKindOfClass:[NSString class]] ? [sovAsk(who, @"name") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
    if (!name.length) return @"Send this video?";
    if (name.length > 28) name = [[name substringToIndex:[name rangeOfComposedCharacterSequenceAtIndex:27].location] stringByAppendingString:@"\u2026"];
    return [NSString stringWithFormat:@"Send this to %@?", name];
}

// The same question as before a like (SovereignAsk.m), so it looks like one of the family.
//   AWEUIAlertView +showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:
//                                                                               v72@0:8@16@24@32@40@48@?56@?64
+ (void)p_ask:(NSString *)question why:(NSString *)why yes:(NSString *)yes go:(dispatch_block_t)go no:(dispatch_block_t)no {
    if (![SovereignManager on:kAsk]) { go(); return; }
    static NSTimeInterval asked;      // a double tap is one question
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (asked && now - asked < 0.6) return;
    Class alert = NSClassFromString(@"AWEUIAlertView");
    SEL show = NSSelectorFromString(@"showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:");
    if (![alert respondsToSelector:show]) { go(); return; }      // better TikTok's way than a button that does nothing
    asked = now;
    ((void (*)(id, SEL, id, id, id, id, id, id, id))objc_msgSend)(alert, show, question, why, nil, yes, @"Cancel", go, no);
}
+ (void)beforeSendingTo:(id)who go:(dispatch_block_t)go {
    [self p_ask:[self questionFor:who] why:@"One tap sends this video, so Sovereign asks you first." yes:@"Send" go:go no:nil];
}
// Whoever said yes once is awake and means it, and may be sending it to five people.
+ (void)beforeSendingTo:(id)who from:(id)list go:(dispatch_block_t)go {
    static const char kMeant;
    if (list && objc_getAssociatedObject(list, &kMeant)) { go(); return; }
    [self p_ask:[self questionFor:who] why:@"One tap sends this video, so Sovereign asks you first. It won\u2019t ask again until you close this list." yes:@"Send" go:^{
        if (list) objc_setAssociatedObject(list, &kMeant, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        go();
    } no:nil];
}
+ (void)beforeRepost:(dispatch_block_t)go {
    [self p_ask:@"Repost this video?" why:@"One tap reposts this video, so Sovereign asks you first." yes:@"Repost" go:go no:nil];
}
// TikTok posts the emoji three times (-sendCommentWith3EmojiText:emojiId:inputSource:), so that is what is shown.
// Its own emojis can be a name in brackets instead of a character, and nobody can read those.
+ (NSString *)questionForEmoji:(NSString *)emoji {
    BOOL readable = [emoji isKindOfClass:[NSString class]] && emoji.length && emoji.length <= 16 && [emoji rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x20, 0x5f)]].location == NSNotFound;
    return readable ? [NSString stringWithFormat:@"Post %@%@%@ as a comment?", emoji, emoji, emoji] : @"Post this emoji as a comment?";
}
+ (void)beforePosting:(NSString *)emoji go:(dispatch_block_t)go no:(dispatch_block_t)no {
    [self p_ask:[self questionForEmoji:emoji] why:@"One tap posts this comment for everyone to see, so Sovereign asks you first." yes:@"Post" go:go no:no];
}

// What -[AWEIMShareRepostActionHandler handleRepostWithContext:] asks before it picks one of the two.
+ (BOOL)reposted:(id)aweme by:(id)handler {
    id service = sovAsk(handler, @"upvoteService");
    NSString *item = sovString(aweme, @"itemID");
    SEL get = NSSelectorFromString(@"getUpvoteDataControllerWithAwemeId:");
    if (!item || ![service respondsToSelector:get]) return NO;
    return [sovAsk(((id (*)(id, SEL, id))objc_msgSend)(service, get, item), @"haveMyVideoRepost") boolValue];
}
@end

#pragma mark - The line

@implementation SovSocialLine

- (instancetype)initWithText:(NSString *)text detail:(NSString *)detail {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _text = [text copy]; _detail = [detail copy];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.layer.cornerRadius = 22;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    blur.frame = self.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:blur];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.uturn.backward" withConfiguration:
        [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody]]];
    icon.tintColor = UIColor.secondaryLabelColor;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *(^label)(NSString *, UIFontTextStyle, UIColor *) = ^UILabel *(NSString *s, UIFontTextStyle style, UIColor *color) {
        UILabel *l = [UILabel new];
        l.font = [UIFont preferredFontForTextStyle:style];
        l.adjustsFontForContentSizeCategory = YES;
        l.numberOfLines = 0;
        l.textColor = color;
        l.text = s;
        l.hidden = !s.length;
        return l;
    };
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[label(text, UIFontTextStyleBody, UIColor.whiteColor), label(detail, UIFontTextStyleFootnote, UIColor.secondaryLabelColor)]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[icon, words]];
    all.spacing = 12;
    all.alignment = UIStackViewAlignmentCenter;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:self.topAnchor constant:12], [all.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],
        [all.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:18], [all.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-18],
    ]];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(accessibilityPerformEscape)]];
    UISwipeGestureRecognizer *up = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(accessibilityPerformEscape)];
    up.direction = UISwipeGestureRecognizerDirectionUp;
    [self addGestureRecognizer:up];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = detail.length ? [NSString stringWithFormat:@"%@. %@", text, detail] : text;
    self.accessibilityTraits = UIAccessibilityTraitStaticText;
    return self;
}

- (BOOL)accessibilityPerformEscape { [self p_leave]; return YES; }
- (void)p_leave {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.3 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
}

+ (void)show:(NSString *)text detail:(NSString *)detail in:(UIView *)page {
    if (!page) return;
    for (UIView *v in page.subviews) if ([v isKindOfClass:self]) [(SovSocialLine *)v p_leave];
    SovSocialLine *line = [[self alloc] initWithText:text detail:detail];
    [page addSubview:line];
    NSLayoutConstraint *wide = [line.widthAnchor constraintLessThanOrEqualToAnchor:page.widthAnchor constant:-32];
    [NSLayoutConstraint activateConstraints:@[
        // Under TikTok's tabs, and under the bar of a profile.
        [line.topAnchor constraintEqualToAnchor:page.safeAreaLayoutGuide.topAnchor constant:52],
        [line.centerXAnchor constraintEqualToAnchor:page.centerXAnchor], wide, [line.widthAnchor constraintLessThanOrEqualToConstant:400],
    ]];
    line.alpha = 0;
    [page layoutIfNeeded];
    if (!UIAccessibilityIsReduceMotionEnabled()) line.transform = CGAffineTransformMakeTranslation(0, -8);
    [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ line.alpha = 1; line.transform = CGAffineTransformIdentity; } completion:nil];
    BOOL spoken = UIAccessibilityIsVoiceOverRunning();
    if (spoken) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, line.accessibilityLabel);
    [line performSelector:@selector(p_leave) withObject:nil afterDelay:spoken ? 20 : detail.length > 60 ? 9 : 5];
}
@end
