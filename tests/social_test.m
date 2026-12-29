// A follow that did not stick, and one touch that would send: stand-ins for TikTok's classes, nobody is followed. tests/run.sh social
#import "../src/SovereignSocial.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignCore.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID; @property NSInteger followStatus, blockStatus;)
MODEL(AWEProfileResponseModel, @property AWEUserModel *user;)
MODEL(AWEIMShareModel, @property NSString *name; @property NSInteger sendStatus;)
MODEL(TTKUpvoteDataController, @property BOOL haveMyVideoRepost;)
MODEL(AWEAwemeModel, @property NSString *itemID;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

// TikTok's own listener: signs itself up in init, tells its block, and is told by the message centre.
static NSMutableArray *signedUp;
@interface AWEUserMessageListener : NSObject
- (instancetype)initWithOnFollowStatusChanged:(void (^)(NSString *, NSInteger))changed;
- (void)didFinishFollowUser:(id)user status:(NSInteger)status error:(NSError *)error;
- (void)didFinishUnFollowUser:(id)user status:(NSInteger)status error:(NSError *)error;
@end
@implementation AWEUserMessageListener
- (instancetype)initWithOnFollowStatusChanged:(void (^)(NSString *, NSInteger))changed { if ((self = [super init])) { signedUp = signedUp ?: [NSMutableArray array]; [signedUp addObject:self]; } return self; }
- (void)didFinishFollowUser:(id)user status:(NSInteger)status error:(NSError *)error { check(NO, @"theirs was called instead of ours"); }
- (void)didFinishUnFollowUser:(id)user status:(NSInteger)status error:(NSError *)error { check(NO, @"theirs was called instead of ours"); }
@end

// The request, and what the server knows.
static NSMutableArray *asked; static id answer; static NSError *answerError; static BOOL whole;
@interface AWEProfileDataManager : NSObject @end
@implementation AWEProfileDataManager
+ (id)getUserProfileWithID:(NSString *)uid scene:(NSUInteger)scene completion:(void (^)(id, NSError *))done {
    [asked addObject:uid]; [asked addObject:@(scene)];
    id a = answer;
    if (whole) { AWEProfileResponseModel *r = [AWEProfileResponseModel new]; r.user = answer; a = r; }
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ done(a, answerError); });
    return nil;
}
@end

static NSDictionary *alert;
@interface AWEUIAlertView : UIView @end
@implementation AWEUIAlertView
+ (void)showAlertWithTitle:(NSString *)t description:(NSString *)d image:(id)i actionButtonTitle:(NSString *)y cancelButtonTitle:(NSString *)n actionBlock:(dispatch_block_t)go cancelBlock:(dispatch_block_t)no {
    alert = @{@"title": t, @"text": d, @"yes": y, @"no": n, @"go": go, @"stop": no ?: ^{}};
}
@end
static TTKUpvoteDataController *reposts;
@interface TTKUpvoteService : NSObject @end
@implementation TTKUpvoteService - (id)getUpvoteDataControllerWithAwemeId:(NSString *)i { return [i isEqual:@"77"] ? reposts : nil; } @end
MODEL(AWEIMShareRepostActionHandler, @property TTKUpvoteService *upvoteService;)

static AWEUserModel *person(NSString *uid, NSString *handle, NSInteger status) {
    AWEUserModel *u = [AWEUserModel new];
    u.userID = uid; u.customID = handle; u.nickname = @"Somebody"; u.followStatus = status;
    return u;
}
static NSMutableArray<NSArray *> *said; static NSMutableArray *waits;

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults]; [SovereignSocial install];
    check([ud boolForKey:@"sov_followCheck"] && [ud boolForKey:@"sov_askSend"], @"both are on from the start");

    printf("-- whose turn\n");
    check(SovFollowTurn(1000, 0) == 12, @"twelve seconds after a follow");
    check(SovFollowTurn(1000, 1012) == 22 && SovFollowTurn(1000, 995) == 12, @"ten seconds between two");
    check(SovFollowTurn(1000, 1040) < 0, @"after many in a row the rest is left alone");
    NSTimeInterval last = 0; int looks = 0;
    for (int i = 0; i < 60; i++) { NSTimeInterval t = SovFollowTurn(1000 + i, last); if (t >= 0) { last = 1000 + i + t; looks++; } }
    check(looks <= 10, [NSString stringWithFormat:@"sixty follows in a minute: %d looks", looks]);
    check(SovFollowCounts(1) && SovFollowCounts(2) && !SovFollowCounts(4) && !SovFollowCounts(0) && !SovFollowCounts(-1), @"a request to a private account is not a follow");

    printf("-- listening\n");
    SovereignSocial *me = [SovereignSocial shared];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidFinishLaunchingNotification object:nil];
    pump(0.05);
    check(signedUp.count == 1 && [me listen] && signedUp.count == 1, @"one listener, made once TikTok is up");
    AWEUserMessageListener *news = signedUp.firstObject;
    said = [NSMutableArray array]; asked = [NSMutableArray array]; waits = [NSMutableArray array];
    me.later = ^(NSTimeInterval s, dispatch_block_t then) { [waits addObject:@(s)]; dispatch_async(dispatch_get_main_queue(), then); };
    me.say = ^(NSString *t, NSString *d) { [said addObject:@[t, d ?: @""]]; };
    void (^fresh)(void) = ^{ [said removeAllObjects]; [asked removeAllObjects]; [waits removeAllObjects]; answer = nil; answerError = nil; whole = NO; [me setValue:@0 forKey:@"last"]; };

    printf("-- it did not stick\n");
    AWEUserModel *a = person(@"1", @"anna", 1);
    fresh(); answer = person(@"1", @"anna", 0);
    [news didFinishFollowUser:a status:1 error:nil]; pump(0.2);
    check([asked isEqual:(@[@"1", @2])], @"one request, for that person");
    check(said.count == 1 && [said[0][0] isEqual:@"TikTok undid that follow"], @"it says so");
    check([said[0][1] hasPrefix:@"@anna\n"] && [said[0][1] containsString:@"App Store"], @"with who, and why");
    fresh(); answer = person(@"1", @"anna", 0); whole = YES;
    [news didFinishFollowUser:a status:2 error:nil]; pump(0.2);
    check([said isEqual:(@[@[@"TikTok undid that follow", @"@anna"]])], @"the reason comes once; and the whole answer is understood too");
    fresh();
    [news didFinishFollowUser:person(@"2", nil, 0) status:0 error:nil]; pump(0.1);
    check(said.count == 1 && !asked.count && [said[0][1] isEqual:@"Somebody"], @"a yes that did nothing needs no request");
    fresh(); answer = person(@"1", @"anna", 0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ [news didFinishFollowUser:a status:1 error:nil]; }); pump(0.2);
    check(said.count == 1, @"from another thread");

    printf("-- nothing to say\n");
    void (^quiet)(NSString *) = ^(NSString *what) { pump(0.2); check(!said.count, what); };
    fresh(); answer = person(@"1", @"anna", 1); [news didFinishFollowUser:a status:1 error:nil]; quiet(@"it stuck");
    fresh(); answer = person(@"1", @"anna", -1); [news didFinishFollowUser:a status:1 error:nil]; quiet(@"unknown is not undone");
    fresh(); answer = [NSObject new]; [news didFinishFollowUser:a status:1 error:nil]; quiet(@"an answer that makes no sense");
    fresh(); [news didFinishFollowUser:a status:1 error:nil]; quiet(@"no answer");
    fresh(); answer = person(@"1", @"anna", 0); answerError = [NSError errorWithDomain:@"x" code:1 userInfo:nil]; [news didFinishFollowUser:a status:1 error:nil]; quiet(@"no network");
    fresh(); AWEUserModel *b = person(@"1", @"anna", 0); b.blockStatus = 1; answer = b; [news didFinishFollowUser:a status:1 error:nil]; quiet(@"you blocked them");
    fresh(); answer = person(@"1", @"anna", 0); [news didFinishFollowUser:a status:1 error:answerError = [NSError errorWithDomain:@"x" code:1 userInfo:nil]]; quiet(@"an error is TikTok's to show");
    check(!asked.count, @"and asks nothing");
    fresh(); answer = person(@"3", @"private", 0); [news didFinishFollowUser:person(@"3", @"private", 4) status:4 error:nil]; quiet(@"a private account that has not answered");
    check(!asked.count, @"is not asked about");
    fresh(); answer = person(@"1", @"anna", 0); [news didFinishFollowUser:a status:1 error:nil]; [news didFinishUnFollowUser:a status:0 error:nil]; quiet(@"you unfollowed them yourself");
    check(!asked.count, @"before the look");
    fresh(); answer = person(@"1", @"anna", 0);
    me.later = ^(NSTimeInterval s, dispatch_block_t then) { if (s == 2) [news didFinishUnFollowUser:a status:0 error:nil]; dispatch_async(dispatch_get_main_queue(), then); };
    [news didFinishFollowUser:a status:1 error:nil]; quiet(@"or during it");
    check(asked.count == 2, @"which had been sent");
    me.later = ^(NSTimeInterval s, dispatch_block_t then) { [waits addObject:@(s)]; dispatch_async(dispatch_get_main_queue(), then); };
    fresh(); answer = person(@"1", @"anna", 1); [news didFinishFollowUser:a status:1 error:nil]; [news didFinishFollowUser:a status:1 error:nil]; quiet(@"told twice");
    check(asked.count == 2, @"is one request");
    [ud setBool:NO forKey:@"sov_followCheck"];
    fresh(); answer = person(@"1", @"anna", 0); [news didFinishFollowUser:a status:1 error:nil]; quiet(@"switched off");
    check(!asked.count && !waits.count, @"does nothing at all");

    printf("-- before one touch sends\n");
    __block int sent = 0; dispatch_block_t go = ^{ sent++; };
    AWEIMShareModel *who = [AWEIMShareModel new]; who.name = @"Anna";
    [SovereignSocial beforeSendingTo:who go:go];
    check(!sent && [alert[@"title"] isEqual:@"Send this to Anna?"] && [alert[@"yes"] isEqual:@"Send"] && [alert[@"no"] isEqual:@"Cancel"], @"asks, and sends nothing");
    ((dispatch_block_t)alert[@"go"])(); check(sent == 1, @"yes sends, once");
    alert = nil; [SovereignSocial beforeSendingTo:who go:go]; check(!alert && sent == 1, @"a double tap is one question");
    pump(0.7);
    [SovereignSocial beforeSendingTo:nil go:go]; check([alert[@"title"] isEqual:@"Send this video?"], @"nobody in particular");
    who.name = @"   "; check([[SovereignSocial questionFor:who] isEqual:@"Send this video?"], @"an empty name");
    who.name = @"The extremely long family group chat 👨‍👩‍👧‍👦"; check([[SovereignSocial questionFor:who] isEqual:@"Send this to The extremely long family g…?"], [SovereignSocial questionFor:who]);
    NSObject *list = [NSObject new], *again = [NSObject new]; who.name = @"Anna"; int had = sent;
    pump(0.7); alert = nil; [SovereignSocial beforeSendingTo:who from:list go:go];
    check(sent == had && [alert[@"title"] isEqual:@"Send this to Anna?"] && [alert[@"text"] containsString:@"until you close"], @"a list with Send buttons: the first one asks");
    pump(0.7); alert = nil; [SovereignSocial beforeSendingTo:who from:list go:go]; check(alert && sent == had, @"no answer is no yes: it asks again");
    ((dispatch_block_t)alert[@"go"])(); check(sent == had + 1, @"yes sends, once");
    alert = nil; [SovereignSocial beforeSendingTo:who from:list go:go]; [SovereignSocial beforeSendingTo:who from:list go:go]; check(!alert && sent == had + 3, @"and the rest of that list goes right away");
    pump(0.7); [SovereignSocial beforeSendingTo:who from:again go:go]; check(alert && sent == had + 3, @"the next list asks again"); sent = had;
    pump(0.7); alert = nil;
    [SovereignSocial beforeRepost:go]; check([alert[@"title"] isEqual:@"Repost this video?"] && sent == 1, @"a repost as well");
    AWEIMShareRepostActionHandler *h = [AWEIMShareRepostActionHandler new]; h.upvoteService = [TTKUpvoteService new];
    AWEAwemeModel *v = [AWEAwemeModel new]; v.itemID = @"77"; reposts = [TTKUpvoteDataController new];
    check(![SovereignSocial reposted:v by:h] && ![SovereignSocial reposted:nil by:nil], @"not reposted yet");
    reposts.haveMyVideoRepost = YES; check([SovereignSocial reposted:v by:h], @"taking one back needs no question");
    pump(0.7); alert = nil;
    __block int closed = 0; int before = sent;
    [SovereignSocial beforePosting:@"😂" go:go no:^{ closed++; }];
    check([alert[@"title"] isEqual:@"Post 😂😂😂 as a comment?"] && [alert[@"yes"] isEqual:@"Post"] && sent == before && !closed, @"an emoji as a comment: as it would be posted, and nothing is");
    ((dispatch_block_t)alert[@"stop"])(); check(closed == 1 && sent == before, @"no closes the emojis and posts nothing");
    alert = nil; [SovereignSocial beforePosting:@"😂" go:go no:nil]; check(!alert && sent == before, @"a second touch right after does nothing");
    pump(0.7); [SovereignSocial beforePosting:@"❤️" go:go no:nil]; ((dispatch_block_t)alert[@"go"])(); check(sent == before + 1, @"yes posts it, once");
    check([[SovereignSocial questionForEmoji:@"👨‍👩‍👧‍👦"] containsString:@"👨‍👩‍👧‍👦"] && [[SovereignSocial questionForEmoji:@"👍🏽"] containsString:@"👍🏽"], @"long emojis are readable");
    for (id e in @[@"[laughcry]", @"", @7, @"laugh"]) check([[SovereignSocial questionForEmoji:e] isEqual:@"Post this emoji as a comment?"], [NSString stringWithFormat:@"\"%@\" is not", e]);
    check([[SovereignSocial questionForEmoji:nil] isEqual:@"Post this emoji as a comment?"], @"nor is nothing");
    before = sent;
    [ud setBool:NO forKey:@"sov_askSend"]; alert = nil;
    [SovereignSocial beforeSendingTo:who go:go]; check(!alert && sent == before + 1, @"switched off, it is TikTok's way");
    [SovereignSocial beforePosting:@"😂" go:go no:nil]; check(!alert && sent == before + 2, @"for the emoji too");

    printf("-- the settings\n");
    check(![SovHomeCatalog snapshot][@"SovereignFollowTold"] && [SovHomeCatalog snapshot][@"sov_askSend"], @"what was said once is not in a backup");

    printf("-- the line\n");
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 402, 874)];
    [SovSocialLine show:@"TikTok undid that follow" detail:@"@anna" in:page];
    [SovSocialLine show:@"TikTok undid that follow" detail:@"@ben" in:page];
    SovSocialLine *line = page.subviews.lastObject; [page layoutIfNeeded];
    check([line.detail isEqual:@"@ben"] && line.frame.size.width <= 370 && line.frame.size.height >= 44 && line.frame.origin.y >= 52, @"fits, under the tabs");
    check([line.accessibilityLabel isEqual:@"TikTok undid that follow. @ben"], @"is read as one");
    [line accessibilityPerformEscape]; pump(0.5); check(!page.subviews.count, @"goes when touched, and there is only one");
    printf(failed ? "%d failed\n" : "all good\n", failed);
    return failed != 0;
} }
