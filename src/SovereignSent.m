#import "SovereignSent.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignNextPart.h"
#import "SovereignPosts.h"
#import "SovereignReel.h"
#import <objc/message.h>

static NSString *const kOn = @"sov_sent";
static const NSUInteger kLook = 60, kPlay = 20;      // entries looked at; videos in one go, one question to TikTok

@interface SovereignSent ()
@property (nonatomic, weak) UIViewController *chat;
@property (nonatomic, weak) id room;
@property (nonatomic, strong) SovPartPill *pill;
@property (nonatomic, copy) NSArray<NSString *> *videos;
@property (nonatomic) NSUInteger turn;
@property (nonatomic) BOOL asking;
@end

@implementation SovereignSent

+ (instancetype)shared {
    static SovereignSent *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}
+ (void)install { [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @NO}]; }
+ (NSDictionary *)row {
    return @{@"key": kOn, @"title": @"Play videos people sent me", @"detail": @"Adds a small button to your chats that plays the videos you haven\u2019t seen yet. Sovereign never reads your messages.",
             @"note": @"Needs Remember videos to know which ones you\u2019ve seen.", @"was": @"catch up messages chat shared videos", @"skip": @"Adds a button to your chats"};
}

+ (NSArray<NSString *> *)pick:(NSArray<NSArray<NSString *> *> *)shared notFrom:(NSString *)me seen:(NSSet<NSString *> *)seen {
    NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
    if (!me.length) return @[];                                  // cannot tell yours from theirs
    for (NSArray<NSString *> *s in shared) {
        NSString *item = s.firstObject;
        if (out.count == kPlay) break;
        if (item.length < 15 || [item rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].length) continue;   // a private photo has no such number
        if (![s.lastObject isEqual:me] && ![seen containsObject:item]) [out addObject:item];
    }
    return out.reversedOrderedSet.array;
}

#pragma mark - The chat

// 48.3.0, read in the binary. This is how -[AWEIMLazyFeedListDataController refreshWithCompletion:]
// gets the videos before the one you tapped:
//   +[AWEIMFeedScreenDataUtility requestDatasForFeedMessagesInConversation:baseMessageID:direction:limit:source:]
//        @56@0:8@16@24Q32Q40q48   an AWEIMMessageConversation; without a base and with direction 0
//        it is the newest first (-[TIMMessageStore messagesInConversation:baseMessage:limit:..]);
//        source 0: a chat's own player. It reads TikTok's database on the phone and asks nobody
//   AWEIMLazyFetchRequestDatas.requestDatas, AWEIMFeedListRequestData.itemId and .senderId   @16@0:8
//   AWEIMMessageConversation.currentUserID   @16@0:8
// AWEIMFeedListRequestData has more, among it the message. Nothing here asks for that.
static NSArray<NSArray<NSString *> *> *sovSharedIn(id conversation) {
    Class util = NSClassFromString(@"AWEIMFeedScreenDataUtility");
    SEL sel = NSSelectorFromString(@"requestDatasForFeedMessagesInConversation:baseMessageID:direction:limit:source:");
    if (!conversation || ![util respondsToSelector:sel]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    @try {
        id answer = ((id (*)(id, SEL, id, id, NSUInteger, NSUInteger, NSInteger))objc_msgSend)(util, sel, conversation, nil, 0, kLook, 0);
        NSArray *list = sovValue(answer, @"requestDatas");
        if ([list isKindOfClass:[NSArray class]]) for (id one in list) {
            NSString *item = sovString(one, @"itemId"), *sender = sovString(one, @"senderId");
            if (item && sender) [out addObject:@[[item copy], [sender copy]]];
        }
    } @catch (NSException *e) { [SovereignInspector logOnce:[NSString stringWithFormat:@"sent: %@", e.name]]; }
    return out;
}

- (void)chatAppeared:(id)component {
    [self p_clear];
    if (![SovereignManager on:kOn]) return;
    self.room = component;
    id conversation = sovValue(component, @"conversation"), layout = sovValue(component, @"layoutAccessor");
    SEL get = NSSelectorFromString(@"getCurrentVC");
    UIViewController *chat = [layout respondsToSelector:get] ? ((id (*)(id, SEL))objc_msgSend)(layout, get) : nil;
    NSString *me = sovString(conversation, @"currentUserID");
    if (![chat isKindOfClass:[UIViewController class]] || !me) return;
    NSUInteger turn = ++self.turn;
    __weak UIViewController *weakChat = chat;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{         // where TikTok does it
        NSArray *shared = sovSharedIn(conversation);
        if (!shared.count) return;
        NSMutableArray<NSString *> *items = [NSMutableArray array];
        for (NSArray<NSString *> *one in shared) [items addObject:one[0]];
        dispatch_async(dispatch_get_main_queue(), ^{
            sovSeenAmong(items, ^(NSSet<NSString *> *seen) {
                UIViewController *chat = weakChat;
                NSArray *videos = [SovereignSent pick:shared notFrom:me seen:seen];
                if (turn != self.turn || videos.count < 2 || !chat.viewIfLoaded.window) return;
                UIView *bar = sovValue(chat, @"navBar");
                CGFloat y = [bar isKindOfClass:[UIView class]] && bar.window ? CGRectGetMaxY([bar convertRect:bar.bounds toView:chat.view]) : chat.view.safeAreaInsets.top + 56;
                [self offer:videos on:chat below:y];
            });
        });
    });
}

#pragma mark - The pill

- (void)p_clear {
    [self.pill removeFromSuperview];
    self.pill = nil;
    self.videos = nil;
    self.chat = nil;
    self.asking = NO;
}

- (void)offer:(NSArray<NSString *> *)videos on:(UIViewController *)chat below:(CGFloat)y {
    [self p_clear];
    self.chat = chat;
    self.videos = videos;
    SovPartPill *pill = self.pill = [SovPartPill buttonWithType:UIButtonTypeCustom];
    [pill addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    __weak SovereignSent *me = self;
    pill.menu = [UIMenu menuWithTitle:@"" children:@[[UIAction actionWithTitle:@"Hide this button for now" image:[UIImage systemImageNamed:@"xmark"] identifier:nil handler:^(UIAction *a) { [me p_clear]; }]]];
    [chat.view addSubview:pill];
    [NSLayoutConstraint activateConstraints:@[
        [pill.centerXAnchor constraintEqualToAnchor:chat.view.centerXAnchor],
        [pill.topAnchor constraintEqualToAnchor:chat.view.topAnchor constant:y + 4],
        [pill.widthAnchor constraintLessThanOrEqualToAnchor:chat.view.widthAnchor constant:-64],
    ]];
    [self p_idle];
    pill.alpha = 0;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ pill.alpha = 1; } completion:nil];
}

- (void)p_idle {
    long n = (long)self.videos.count;
    [self.pill showText:[NSString stringWithFormat:@"Play %ld %@they sent", n, n == (long)kPlay ? @"of the videos " : @"videos "]
                 spoken:[NSString stringWithFormat:@"Play %ld videos they sent, one after another", n] busy:NO];
}

// A chat can also be a sheet over a video. TikTok knows where its own player goes then:
//   -[AWEIMChatRoomFeedPlayerComponent p_pushHostNavigationController]  @16@0:8
- (UINavigationController *)p_host {
    SEL sel = NSSelectorFromString(@"p_pushHostNavigationController");
    id nav = [self.room respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(self.room, sel) : nil;
    return [nav isKindOfClass:[UINavigationController class]] ? nav : self.chat.navigationController;
}

- (void)tapped {
    UIViewController *chat = self.chat;
    if (!chat || self.asking || !self.videos.count) return;
    self.asking = YES;
    [self.pill showText:@"Getting the videos" spoken:@"Getting the videos" busy:YES];
    NSUInteger turn = self.turn, wanted = self.videos.count;
    [SovereignPosts.shared videos:self.videos then:^(NSArray *posts, id next, NSString *problem) {
        if (turn != self.turn) return;                 // another chat by now
        self.asking = NO;
        [self p_idle];
        if (!chat.viewIfLoaded.window) return;         // you left it while waiting
        SovereignReel *reel = posts.count ? [SovereignReel play:posts title:nil enterFrom:@"chat" from:nil on:[self p_host]] : nil;
        if (!reel) {
            NSString *why = problem ?: (posts.count ? @"This version of TikTok shows videos differently." : @"The videos may have been deleted or made private.");
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Couldn\u2019t play the videos" message:why preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [chat presentViewController:a animated:YES completion:nil];
            return;
        }
        long n = (long)posts.count, lost = (long)(wanted - posts.count);
        reel.onEnd = ^SovReelEnd * {
            NSString *line = [NSString stringWithFormat:@"%ld %@ you hadn\u2019t seen.%@", n, n == 1 ? @"video" : @"videos", lost ? [NSString stringWithFormat:@" %ld more %@ no longer there.", lost, lost == 1 ? @"is" : @"are"] : @""];
            return [[SovReelEnd alloc] initWithTitle:@"You\u2019re all caught up" line:line];
        };
        [self p_clear];
    }];
}
@end
