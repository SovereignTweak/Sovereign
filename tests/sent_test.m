// What somebody sent you. TikTok's chat list is a stand-in with the names and shapes read in
// the binary; it fails the test if anybody asks it for a message.
//   tests/run.sh sent
#import "glass.h"
#import "../src/SovereignSent.h"
#import "../src/SovereignPosts.h"
#import "../src/SovereignNextPart.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"

@interface SovereignSent (Test) - (void)tapped; @end
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static BOOL wait_(BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!done() && limit.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
    return done();
}
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeModel, @property NSString *itemID; @property NSNumber *createTime; @property id author, video, music, status, cellRoom; @property NSInteger awemeType;)

static int touched;                              // how often a message was asked for
@interface AWEIMFeedListRequestData : NSObject @property (nonatomic, copy) NSString *itemId, *senderId; @end
@implementation AWEIMFeedListRequestData
- (id)originalMsg { touched++; return nil; }
- (id)templateMessage { touched++; return nil; }
- (id)referrableItem { touched++; return nil; }
- (id)extraInfo { touched++; return nil; }
- (id)valueForUndefinedKey:(NSString *)k { touched++; return nil; }
@end
MODEL(AWEIMLazyFetchRequestDatas, @property NSArray *requestDatas; @property NSString *nextMessageID;)
MODEL(AWEIMMessageConversation, @property NSString *currentUserID;)

static NSArray *entries;
static NSMutableArray *questions;
@interface AWEIMFeedScreenDataUtility : NSObject @end
@implementation AWEIMFeedScreenDataUtility
+ (id)requestDatasForFeedMessagesInConversation:(id)c baseMessageID:(NSString *)base direction:(NSUInteger)d limit:(NSUInteger)n source:(NSInteger)s {
    @synchronized (questions) { [questions addObject:@[base ?: @"none", @(d), @(n), @(s), @(NSThread.isMainThread)]]; }
    AWEIMLazyFetchRequestDatas *a = [AWEIMLazyFetchRequestDatas new];
    a.requestDatas = entries;
    return a;
}
@end
@interface ChatPage : UIViewController @property UIView *navBar; @property UIViewController *shown; @end
@implementation ChatPage
- (void)loadView { self.view = [[Glass alloc] initWithFrame:CGRectMake(0, 0, 390, 844)]; }
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)a completion:(void (^)(void))done { self.shown = vc; }
- (UIViewController *)getCurrentVC { return self; }
@end
MODEL(AWEIMChatRoomFeedPlayerComponent, @property AWEIMMessageConversation *conversation; @property ChatPage *layoutAccessor;)

static NSString *number(int i) { return [NSString stringWithFormat:@"75148300000000000%02d", i]; }
static AWEIMFeedListRequestData *entry(NSString *item, NSString *sender) { AWEIMFeedListRequestData *e = [AWEIMFeedListRequestData new]; e.itemId = item; e.senderId = sender; return e; }
static SovPartPill *pillOn(UIViewController *vc) { for (UIView *v in vc.view.subviews) if ([v isKindOfClass:[SovPartPill class]]) return (id)v; return nil; }

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [SovereignJournal install]; [SovereignSent install];
    questions = [NSMutableArray array];

    // --- which ones ---
    NSArray *(^e)(int, NSString *) = ^(int i, NSString *who) { return @[number(i), who]; };
    NSArray *shared = @[e(9, @"her"), e(8, @"me"), e(7, @"her"), @[@"photo", @"her"], e(9, @"her"), e(6, @"him"), e(5, @"her")];
    check([[SovereignSent pick:shared notFrom:@"me" seen:[NSSet setWithObject:number(5)]] isEqual:(@[number(6), number(7), number(9)])], @"theirs, once each, not seen, the oldest first");
    check([SovereignSent pick:shared notFrom:nil seen:[NSSet set]].count == 0, @"none if it is not clear which are yours");
    NSMutableArray *many = [NSMutableArray array];
    for (int i = 50; i > 0; i--) [many addObject:e(i, @"her")];
    NSArray *twenty = [SovereignSent pick:many notFrom:@"me" seen:[NSSet set]];
    check(twenty.count == 20 && [twenty.firstObject isEqual:number(31)] && [twenty.lastObject isEqual:number(50)], @"the newest twenty, in order");

    // --- in a chat ---
    ChatPage *chat = [ChatPage new];
    chat.navBar = [[Glass alloc] initWithFrame:CGRectMake(0, 0, 390, 100)];
    [chat.view addSubview:chat.navBar];
    AWEIMChatRoomFeedPlayerComponent *room = [AWEIMChatRoomFeedPlayerComponent new];
    room.layoutAccessor = chat;
    room.conversation = [AWEIMMessageConversation new];
    room.conversation.currentUserID = @"me";
    entries = @[entry(number(3), @"her"), entry(number(2), @"me"), entry(number(1), @"her"), entry(nil, @"her")];

    [SovereignSent.shared chatAppeared:room];
    settle(0.3);
    check(!questions.count && !pillOn(chat), @"off until you turn it on");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_sent"];
    [SovereignSent.shared chatAppeared:room];
    wait_(^{ return (BOOL)(pillOn(chat) != nil); });
    check([pillOn(chat).accessibilityLabel hasPrefix:@"Play 2 videos they sent"], pillOn(chat).accessibilityLabel ?: @"(no pill)");
    CGFloat y = 0;
    for (NSLayoutConstraint *c in chat.view.constraints) if (c.firstItem == pillOn(chat) && c.firstAttribute == NSLayoutAttributeTop) y = c.constant;
    check(y >= 100, @"under the bar of the chat");
    check([questions.lastObject isEqual:(@[@"none", @0, @60, @0, @NO])], @"asked once, for the newest, off the main thread");
    check(touched == 0, @"and nobody asked for a message");

    AWEAwemeModel *seen = [AWEAwemeModel new];
    seen.itemID = number(3); seen.createTime = @1798000000;
    [SovereignJournal.shared shown:seen elsewhere:YES];
    [SovereignJournal.shared ended:seen];
    [SovereignJournal.shared checkpoint];
    [SovereignSent.shared chatAppeared:room];
    settle(0.5);
    check(!pillOn(chat), @"nothing for a single one: a tap does that");

    // Playing: TikTok is asked for the videos by their numbers.
    entries = @[entry(number(13), @"her"), entry(number(11), @"her")];
    [SovereignSent.shared chatAppeared:room];
    wait_(^{ return (BOOL)(pillOn(chat) != nil); });
    __block NSArray *wanted = nil;
    __block void (^late)(NSArray *, id, NSString *) = nil;
    SovereignPosts.shared.pause = 0;
    SovereignPosts.shared.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) { wanted = params[@"ids"]; late = answer; };
    [SovereignSent.shared tapped];
    wait_(^{ return (BOOL)(wanted != nil); });
    check([wanted isEqual:(@[number(11), number(13)])], @"asks for exactly these, the oldest first");
    check([pillOn(chat).accessibilityLabel isEqual:@"Getting the videos"], @"and says so");
    late(@[], nil, @"No connection to TikTok.");
    settle(0.3);
    check([chat.shown isKindOfClass:[UIAlertController class]] && [((UIAlertController *)chat.shown).message isEqual:@"No connection to TikTok."], @"a problem is said");
    wanted = nil; chat.shown = nil;
    [SovereignSent.shared tapped];
    wait_(^{ return (BOOL)(wanted != nil); });
    AWEAwemeModel *one = [AWEAwemeModel new];
    one.itemID = number(11);
    late(@[one], nil, nil);
    settle(0.1);
    check([((UIAlertController *)chat.shown).message containsString:@"shows videos differently"], @"and so is a TikTok without the page it needs");
    check(touched == 0, @"still nobody asked for a message");
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed ? 1 : 0;
} }
