// Come back to a video: the lists, when the feed has lost something, the times, playing in
// a row, and reminders with and without iOS's help. tests/run.sh keep
#import "../src/SovereignKeep.h"
#import "../src/SovereignAdvance.h"
#import "../src/SovereignGuard.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import "../src/SovereignSession.h"
#import <UserNotifications/UserNotifications.h>
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *userID, *nickname;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property id meta;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEUserModel *author; @property AWEVideoModel *video; @property id photoAlbum, cellRoom; @property NSInteger awemeType;)
MODEL(AWEHotListDataController, @property NSMutableArray *dataSource;)
@interface AWENewFeedTableViewController : UIViewController
@property AWEHotListDataController *dataController;
@property UIView *stage;       // not told to UIKit: there is no real window without an app around it
@end
@implementation AWENewFeedTableViewController
- (UIView *)view { return self.stage; }
- (UIView *)viewIfLoaded { return self.stage; }
@end
@interface AWENewAwemeDetailTableViewController : UIViewController @property int moved; @end
@implementation AWENewAwemeDetailTableViewController - (void)scrollToNextVideo { self.moved++; } @end

@interface FakePlayer : NSObject @property BOOL isPlaying; @property double currentPlaybackTime, duration, playbackRate; @property id model; @end
@implementation FakePlayer
- (BOOL)play { return self.isPlaying = YES; }
- (BOOL)pause { self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q {}
- (void)setVolumn:(double)v {}
@end

@interface SovereignKeep (Test)
@property (nonatomic, strong) SovKeepPill *pill;
@property (nonatomic, strong) SovKeepCard *card;
@property (nonatomic, strong) NSTimer *next;
- (NSArray<SovKept *> *)p_ripe;
- (void)p_show:(NSArray<SovKept *> *)ripe in:(UIView *)w root:(UIViewController *)root;
- (void)p_afterPhotos:(NSString *)item seconds:(double)seconds touches:(NSUInteger)touches;
- (void)willResign;
- (void)didActivate;
@end

// iOS's notification centre, as it answers in different places.
@interface FakeSettings : NSObject @property NSInteger authorizationStatus; @end
@implementation FakeSettings @end
@interface FakeCenter : NSObject @property NSInteger status; @property BOOL grants, mute, refuses; @property int questions; @property NSMutableDictionary *pending; @end
@implementation FakeCenter
- (instancetype)init { if ((self = [super init])) _pending = [NSMutableDictionary dictionary]; return self; }
- (void)getNotificationSettingsWithCompletionHandler:(void (^)(id))done { if (self.mute) return; FakeSettings *s = [FakeSettings new]; s.authorizationStatus = self.status; done(s); }
- (void)requestAuthorizationWithOptions:(NSUInteger)o completionHandler:(void (^)(BOOL, NSError *))done {
    self.questions++; self.status = self.grants ? 2 : 1;
    done(self.grants, self.grants ? nil : [NSError errorWithDomain:@"UNErrorDomain" code:1 userInfo:nil]);
}
- (void)addNotificationRequest:(id)r withCompletionHandler:(void (^)(NSError *))done {
    if (!self.refuses) self.pending[[r valueForKey:@"identifier"]] = r;
    done(self.refuses ? [NSError errorWithDomain:@"UNErrorDomain" code:1401 userInfo:nil] : nil);
}
- (void)removePendingNotificationRequestsWithIdentifiers:(NSArray *)a { [self.pending removeObjectsForKeys:a]; }
- (void)removeDeliveredNotificationsWithIdentifiers:(NSArray *)a {}
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void same(NSString *got, NSString *want) { check(got == want || [got isEqual:want], [NSString stringWithFormat:@"\"%@\"%@", want, got == want || [got isEqual:want] ? @"" : [NSString stringWithFormat:@"  but got \"%@\"", got]]); }
static void settle(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

static AWEAwemeModel *video(int n) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = [NSString stringWithFormat:@"75148300000000%05d", n];
    m.descriptionString = [NSString stringWithFormat:@"Video number %d", n];
    m.author = [AWEUserModel new];
    m.author.customID = [NSString stringWithFormat:@"maker%d", n]; m.author.userID = @(n).stringValue;
    m.video = [AWEVideoModel new];
    m.video.duration = @20000;
    return m;
}
static SovKept *kept(int n) { return [SovKept keptFrom:[SovereignJournal factsAbout:video(n)]]; }
static NSString *names(NSArray *videos) { return [[videos valueForKey:@"handle"] componentsJoinedByString:@" "]; }
static NSDate *at(NSString *s) { NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd HH:mm"; return [f dateFromString:s]; }

int main(void) { @autoreleasepool {
    NSTimeZone.defaultTimeZone = [NSTimeZone timeZoneWithName:@"America/New_York"];
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [ud setBool:NO forKey:@"sov_journal"];         // its part comes at the end
    __block NSDate *now = at(@"2026-12-28 15:20");  // a Monday
    void (^pass)(double) = ^(double s) { now = [now dateByAddingTimeInterval:s]; };

    // --- the lists ---------------------------------------------------------------------
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathComponent:@"keep.plist"]];
    SovKeepStore *s = [[SovKeepStore alloc] initWithFile:file];
    check(!s.later.count && !s.reminders.count && !s.watched.count, @"nothing to begin with");
    for (int i = 1; i <= 3; i++) { [s save:kept(i) at:now]; pass(60); }
    same(names(s.later), @"maker3 maker2 maker1");
    [s remind:kept(2) at:at(@"2026-12-28 20:00")];
    [s remind:kept(4) at:at(@"2026-12-28 18:00")];
    same(names(s.reminders), @"maker4 maker2");
    same(names(s.later), @"maker3 maker2 maker1");
    [s wait];
    SovKeepStore *again = [[SovKeepStore alloc] initWithFile:file];
    same(names(again.later), @"maker3 maker2 maker1");
    same(names(again.reminders), @"maker4 maker2");
    SovKept *two = [again entry:kept(2).item];
    check(two.length == 20 && [two.caption isEqual:@"Video number 2"] && [two.due isEqual:at(@"2026-12-28 20:00")] && [two.uid isEqual:@"2"], @"everything about it survives the file");
    same(two.link, [NSString stringWithFormat:@"https://www.tiktok.com/@maker2/video/%@", two.item]);
    id out = nil;
    [[NSURL fileURLWithPath:file] getResourceValue:&out forKey:NSURLIsExcludedFromBackupKey error:nil];
    check([out boolValue], @"the file stays out of backups");
    [s watched:two.item at:now];
    same(names(s.later), @"maker3 maker1");
    check([s entry:two.item].due != nil && !s.watched.count, @"a reminder for tonight outlives watching it this afternoon");
    [s watched:two.item at:at(@"2026-12-28 20:01")];
    check(![names([s dueAt:at(@"2026-12-28 23:00")]) containsString:@"maker2"], @"watched after its time, the reminder is done");
    same(names(s.watched), @"maker2");
    [s save:kept(2) at:now];
    same(names(s.later), @"maker2 maker3 maker1");
    check(!s.watched.count, @"and it can go back");
    [s unsave:kept(2).item]; check(![s entry:kept(2).item], @"taken out, nothing of it is left");
    same(names([s dueAt:at(@"2026-12-28 17:59")]), @"");
    same(names([s dueAt:at(@"2026-12-28 18:00")]), @"maker4");
    [s tell:kept(4).item]; check([s entry:kept(4).item].told, @"put away once");
    [s remind:kept(4) at:at(@"2026-12-29 08:00")]; check(![s entry:kept(4).item].told, @"a new time makes it new");
    [s watched:kept(3).item at:now]; [s watched:kept(9).item at:now];
    same(names(s.watched), @"maker3");
    for (int i = 100; i < 700; i++) [s save:kept(i) at:[now dateByAddingTimeInterval:i]];
    check(s.later.count == 500 && [s entry:kept(4).item].due, @"the pile ends at 500, reminders stay");
    for (int i = 500; i < 540; i++) [s watched:kept(i).item at:[now dateByAddingTimeInterval:i]];
    check(s.watched.count == 20, @"and it remembers the last twenty watched");
    [s wait];
    [@"not a list" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    s = [[SovKeepStore alloc] initWithFile:file]; [s save:kept(1) at:now]; [s wait];
    same(names([[SovKeepStore alloc] initWithFile:file].later), @"maker1");
    [@[@"odd", @{@"item": @5}, @{@"item": @"77", @"saved": @"yesterday"}, @{@"item": @"78", @"saved": now, @"handle": @7}] writeToFile:file atomically:YES];
    s = [[SovKeepStore alloc] initWithFile:file];
    check(s.later.count == 1 && !s.later[0].handle, @"a file with nonsense in it does no harm");
    check(![SovKept keptFrom:nil] && ![SovKept keptFrom:@{}], @"no ID, nothing to keep");
    [s save:nil at:now]; [s remind:nil at:now]; [s remind:kept(1) at:nil];
    check(s.later.count == 1, @"nor does nothing at all");

    // --- times ----------------------------------------------------------------------------
    NSString *(^choices)(NSString *) = ^(NSString *t) {
        NSMutableArray *a = [NSMutableArray array];
        NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"MM-dd HH:mm";
        for (NSArray *c in [SovKeepTimes choicesAt:at(t)]) [a addObject:[NSString stringWithFormat:@"%@ %@", c[0], [f stringFromDate:c[1]]]];
        return [a componentsJoinedByString:@", "];
    };
    same(choices(@"2026-12-28 15:20"), @"Tonight 12-28 20:00, Tomorrow morning 12-29 08:00, Saturday 01-02 10:00");
    same(choices(@"2026-12-28 19:30"), @"Tonight 12-28 22:00, Tomorrow morning 12-29 08:00, Saturday 01-02 10:00");
    same(choices(@"2026-12-28 23:30"), @"Tomorrow morning 12-29 08:00, Saturday 01-02 10:00");
    same(choices(@"2026-12-29 01:10"), @"This morning 12-29 08:00, Tonight 12-29 20:00, Saturday 01-02 10:00");
    same(choices(@"2027-01-01 21:00"), @"Tonight 01-01 22:00, Tomorrow morning 01-02 08:00, Saturday 01-02 10:00");
    same(choices(@"2027-01-02 08:00"), @"Tonight 01-02 20:00, Tomorrow morning 01-03 08:00, Next Saturday 01-09 10:00");
    same(choices(@"2027-01-02 12:00"), @"Tonight 01-02 20:00, Tomorrow morning 01-03 08:00, Next Saturday 01-09 10:00");
    same(choices(@"2027-03-13 23:30"), @"Tomorrow morning 03-14 08:00, Next Saturday 03-20 10:00");   // the night the clocks change
    NSString *(^say)(NSString *) = ^(NSString *t) { return [[SovKeepTimes textFor:at(t) now:at(@"2026-12-28 15:20")] stringByReplacingOccurrencesOfString:@"\u202f" withString:@" "]; };
    printf("      %s | %s | %s | %s\n", say(@"2026-12-28 20:00").UTF8String, say(@"2026-12-29 08:00").UTF8String, say(@"2027-01-02 10:00").UTF8String, [SovKeepTimes dayFor:at(@"2027-01-02 10:00") now:at(@"2026-12-28 15:20")].UTF8String);
    check([say(@"2026-12-28 20:00") hasPrefix:@"Today, "] && [say(@"2026-12-29 08:00") hasPrefix:@"Tomorrow, "] && [say(@"2026-12-27 08:00") hasPrefix:@"Yesterday, "] && ![say(@"2027-01-02 10:00") hasPrefix:@"T"], @"near days have names");

    // --- what was on screen ------------------------------------------------------------------
    SovKeepTrail *t = [SovKeepTrail new];
    NSMutableArray *list = [NSMutableArray array];
    for (int i = 1; i <= 9; i++) [list addObject:video(i)];
    BOOL lost = NO;
    for (int i = 0; i < 4; i++) lost |= [t shown:list[i] list:list];
    lost |= [t shown:list[3] list:list];
    check(!lost && t.models.count == 3 && [t.models[0] isEqual:list[2]], @"scrolling loses nothing");
    lost = [t shown:list[2] list:list];
    check(!lost && [t.models[0] isEqual:list[3]] && t.models.count == 3, @"nor does going up one");
    [t shown:list[3] list:list];
    id away = list[3]; [list removeObjectIdenticalTo:away];
    check(![t shown:list[3] list:list], @"\"Not interested\" is not a refresh");
    away = list[3]; [list removeObjectIdenticalTo:away];
    check(![t shown:list[3] list:list], @"twice in a row neither");
    NSMutableArray *copies = [NSMutableArray array];
    for (AWEAwemeModel *m in list) { AWEAwemeModel *c = video(0); c.itemID = m.itemID; [copies addObject:c]; }
    check(![t shown:copies[4] list:copies], @"nor are new objects for the same videos");
    NSMutableArray *fresh = [NSMutableArray array];
    for (int i = 21; i <= 29; i++) [fresh addObject:video(i)];
    id last = copies[4];
    check(![t shown:fresh[0] list:copies], @"a video the feed does not hold says nothing about the feed");
    [t drop:[fresh[0] itemID]];
    check([t shown:fresh[0] list:fresh] && !t.alone, @"all of them gone is");
    check(t.models[0] == last, @"and the one that was on screen is the first to go back to");
    check(![t shown:fresh[1] list:fresh], @"that is said once");
    NSMutableArray *third = [NSMutableArray array];
    for (int i = 41; i <= 49; i++) [third addObject:video(i)];
    check([t shown:third[0] list:third], @"and again when it happens again");
    same([[[t.models subarrayWithRange:NSMakeRange(0, 2)] valueForKeyPath:@"author.customID"] componentsJoinedByString:@" "], @"maker22 maker21");
    [t shown:fresh[0] list:fresh];
    check(t.alone, @"one seen and gone is less sure");
    check(![t shown:nil list:third] && ![t shown:[NSObject new] list:nil], @"nothing in, nothing out");
    for (int i = 0; i < 40; i++) [t shown:video(200 + i) list:nil];
    check(t.models.count == 9, @"it holds on to ten");
    [t clear]; check(!t.models.count, @"and lets go");

    // --- the address -------------------------------------------------------------------------
    same([SovereignKeep addressFor:@[]], nil);
    same([SovereignKeep addressFor:@[kept(1)]], @"aweme://aweme/detail/7514830000000000001");
    same([SovereignKeep addressFor:@[kept(3), kept(1), kept(3), kept(2)]], @"aweme://aweme/detaillist?id=7514830000000000003&ids=7514830000000000003,7514830000000000001,7514830000000000002");

    // --- on the feed ---------------------------------------------------------------------------
    [SovereignKeep install];
    SovereignKeep *k = [SovereignKeep shared];
    k.clock = ^{ return now; };
    k.store = [[SovKeepStore alloc] initWithFile:nil];
    FakeCenter *center = [FakeCenter new];
    k.center = ^id { return center; };
    NSMutableArray<NSString *> *opened = [NSMutableArray array];
    k.open = ^(NSString *address, NSString *web, UIViewController *from) { [opened addObject:address]; };
    UIView *w = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 402, 874)];     // stands in for the window
    k.window = ^(UIView *v) { return (UIWindow *)w; };
    AWENewFeedTableViewController *feed = [AWENewFeedTableViewController new];
    feed.dataController = [AWEHotListDataController new];
    list = [NSMutableArray array];
    for (int i = 1; i <= 9; i++) [list addObject:video(i)];
    feed.dataController.dataSource = list;
    feed.stage = [[UIView alloc] initWithFrame:w.bounds]; [w addSubview:feed.stage];
    [k feedAppeared:feed];
    void (^show)(id) = ^(id m) { [SovereignBus postShown:m forYou:YES]; settle(0.05); };
    show(list[0]); show(list[1]); show(list[2]);
    check(!k.pill, @"scrolling: no offer");
    feed.dataController.dataSource = fresh; show(fresh[0]);
    same(k.pill.accessibilityLabel, @"Go back to @maker3");
    [w layoutIfNeeded];
    check(k.pill.superview == feed.view && k.pill.frame.size.height >= 44 && k.pill.frame.size.width <= 402 - 128 && fabs(CGRectGetMidX(k.pill.frame) - 201) < 1, [@"the pill is in the middle, " stringByAppendingString:NSStringFromCGRect(k.pill.frame)]);
    [k.pill sendActionsForControlEvents:UIControlEventTouchUpInside]; settle(0.05);
    same(opened.lastObject, @"aweme://aweme/detaillist?id=7514830000000000003&ids=7514830000000000003,7514830000000000002,7514830000000000001");
    check(!k.pill, @"one tap, and it is gone");
    show(fresh[1]); [k refreshAsked]; pass(3);
    feed.dataController.dataSource = third; show(third[0]);
    check(!k.pill, @"a refresh you asked for: no offer");
    [k goBackFrom:feed];
    check([opened.lastObject hasPrefix:@"aweme://aweme/detaillist?id=7514830000000000022&"], @"but the menu still knows");
    show(third[1]); pass(16);
    feed.dataController.dataSource = list; show(list[5]);
    check(k.pill != nil, @"later ones are offered again");
    [SovereignBus postBlocked:list[5] reason:nil where:@"on screen"]; settle(0.05);
    [k goBackFrom:feed];
    check(![opened.lastObject containsString:[list[5] itemID]], @"what Sovereign skipped is not brought back");
    AWEAwemeModel *live = video(80); live.awemeType = 101; show(live);
    check(k.trail.models.count && ![k.trail.models containsObject:live], @"nor is a LIVE");
    [ud setBool:NO forKey:@"sov_journal_back"];
    show(list[6]); feed.dataController.dataSource = fresh; show(fresh[4]);
    check(!k.pill && !k.trail.models.count, @"switched off, nothing is offered or held");
    [ud setBool:YES forKey:@"sov_journal_back"];

    // --- watch later --------------------------------------------------------------------------------
    UIViewController *page = [UIViewController new], *other = [UIViewController new];
    AWEAwemeModel *a = video(301), *b = video(302), *c = video(303);
    [k full:a page:page];
    check([k save:a] && [k.store entry:a.itemID].saved, @"saved");
    pass(19); [k looped:page]; pass(5);
    check([k.store entry:a.itemID].saved != nil, @"watching on after saving is not coming back to it");
    [k full:a page:page]; [k gone:a]; [k full:a page:page]; pass(30); [k looped:page]; [k gone:a];
    check([k.store entry:a.itemID].saved != nil, @"nor is a look at a profile in between");
    [k full:b page:page]; pass(2); [k gone:b]; [k full:a page:page]; pass(5); [k gone:a];
    check([k.store entry:a.itemID].saved != nil, @"five of twenty seconds is not watched");
    [k full:a page:page]; pass(17); [k gone:a];
    same(names(k.store.watched), @"maker301");
    [k save:a]; [k full:b page:page]; [k full:a page:other]; pass(3); [k looped:other];
    check(![k.store entry:a.itemID].saved, @"played to its end is watched");
    [k save:b]; [k full:c page:page]; [k full:b page:page]; pass(4); [k willResign]; pass(600); [k didActivate]; pass(4); [k gone:b];
    check([k.store entry:b.itemID].saved != nil, @"time away from TikTok does not count");
    check(![k save:b] && ![k.store entry:b.itemID], @"a second tap takes it out");
    AWEAwemeModel *photos = video(304); photos.photoAlbum = @"x"; photos.video = nil;
    [k save:photos]; [k full:photos page:page]; pass(5); [k gone:photos];
    check(![k.store entry:photos.itemID].saved, @"photos count after a few seconds");

    // --- all in a row ----------------------------------------------------------------------------------
    AWENewAwemeDetailTableViewController *detail = [AWENewAwemeDetailTableViewController new];
    SovereignAdvance.shared.free = ^BOOL(UIViewController *p) { return YES; };
    for (AWEAwemeModel *m in @[c, b, a]) { [k save:m]; pass(1); }
    [k play:k.store.later inARow:YES from:feed];
    NSArray *asked = @[a.itemID, b.itemID, c.itemID];
    same(opened.lastObject, [NSString stringWithFormat:@"aweme://aweme/detaillist?id=%@&ids=%@", a.itemID, [asked componentsJoinedByString:@","]]);
    check([[k inOrder:@[c, a, b] for:asked] isEqual:(@[a, b, c])], @"the server's order is put right");
    check([[k inOrder:@[c, a, b] for:@[c.itemID, a.itemID, b.itemID]] isEqual:(@[c, a, b])] && [[k inOrder:@[c, a] for:nil] isEqual:(@[c, a])] && ![k inOrder:nil for:asked], @"somebody else's list is left alone");
    check([[k inOrder:@[c, video(9), a] for:asked] count] == 3, @"nothing is lost on the way");
    [k full:a page:detail]; pass(20); [k looped:detail]; settle(0.05);
    check(detail.moved == 1 && ![k.store entry:a.itemID].saved, @"at the end of one comes the next, and it leaves the list");
    [k gone:a]; [k full:b page:detail]; pass(20); [k looped:other]; settle(0.05);
    check(detail.moved == 1, @"another page is not moved");
    [k looped:detail]; settle(0.05); [k gone:b]; [k full:c page:detail]; pass(20); [k looped:detail]; settle(0.05);
    check(detail.moved == 2 && !k.store.later.count, @"the last one stays, and the list is empty");
    [k looped:detail]; settle(0.05); check(detail.moved == 2, @"and goes on repeating as TikTok does");
    [k save:a]; [k save:b]; [k play:k.store.later inARow:NO from:feed];
    AWENewAwemeDetailTableViewController *second = [AWENewAwemeDetailTableViewController new];
    [k full:b page:second]; pass(20); [k looped:second]; settle(0.05);
    check(second.moved == 0, @"tapped in the list, it waits for you to swipe");
    [k gone:b];
    [k save:photos]; pass(1); [k save:c]; pass(1); [k save:photos]; pass(1); [k save:photos];
    [k play:k.store.later inARow:YES from:feed]; pass(1);
    AWENewAwemeDetailTableViewController *third_ = [AWENewAwemeDetailTableViewController new];
    [k full:photos page:third_];
    NSUInteger touched = SovereignAdvance.shared.touches;
    [k p_afterPhotos:photos.itemID seconds:0.1 touches:touched]; [SovereignAdvance.shared touched]; settle(0.15);
    check(third_.moved == 0, @"a touch on a photo post gives it more time");
    settle(0.15); check(third_.moved == 1, @"without one it moves on, although photos have no end");
    [ud setBool:YES forKey:@"sov_loopKiller"];
    FakePlayer *player = [FakePlayer new];
    player.duration = 20; player.currentPlaybackTime = 5; player.isPlaying = YES; player.playbackRate = 1; player.model = c;
    [[SovereignPlayer shared] playerDidShow:(id)player];
    third_.moved = 0; [k gone:photos]; [k save:a]; [k save:c]; [k save:c]; [k play:@[kept(303), kept(301)] inARow:YES from:feed]; [k full:c page:third_];
    settle(1.1); check(third_.moved == 0, @"without repeats: not in the middle");
    player.currentPlaybackTime = 20; player.isPlaying = NO; settle(1.1);
    check(third_.moved == 1, @"but at the end it goes on as well");
    [[SovereignPlayer shared] playerDidHide:(id)player]; [k gone:c]; [ud setBool:NO forKey:@"sov_loopKiller"];
    NSMutableArray *many = [NSMutableArray array]; for (int i = 0; i < 50; i++) [many addObject:kept(400 + i)];
    [k play:many inARow:YES from:feed];
    check([[opened.lastObject componentsSeparatedByString:@","] count] == 20, @"twenty at once at the most");
    [k play:@[] inARow:YES from:feed]; check([[opened.lastObject componentsSeparatedByString:@","] count] == 20, @"none is none");

    // --- reminders ------------------------------------------------------------------------------------------
    now = at(@"2026-12-28 15:20");
    k.store = [[SovKeepStore alloc] initWithFile:nil];
    NSString *(^toast)(void) = ^NSString * {
        for (UIView *v in feed.view.subviews.reverseObjectEnumerator) for (UIView *r in v.subviews) if ([r isKindOfClass:[UIStackView class]] && [((UIStackView *)r).arrangedSubviews.firstObject isKindOfClass:[UILabel class]]) return [((UILabel *)((UIStackView *)r).arrangedSubviews.firstObject).text stringByReplacingOccurrencesOfString:@"\u202f" withString:@" "];
        return nil;
    };
    center.grants = YES;
    [k remind:kept(501) at:at(@"2026-12-28 20:00") from:feed]; settle(0.2);
    check(center.questions == 1 && center.pending.count == 1, @"the first reminder asks iOS, once");
    check([toast() hasPrefix:@"Reminder set for today, "], toast() ?: @"no toast");
    UNNotificationRequest *req = [center.pending.allValues firstObject];
    same([req.content body], @"@maker501: Video number 501");
    check([[(id)req.trigger nextTriggerDate] timeIntervalSinceDate:at(@"2026-12-28 20:00")] == 0 || [NSDate date].timeIntervalSince1970 > at(@"2026-12-28 20:00").timeIntervalSince1970, @"at the right moment");
    [center.pending removeAllObjects]; [k willResign]; settle(0.2);
    check(center.pending.count == 1 && center.questions == 1, @"what TikTok cleared is asked for again when you leave");
    [k didActivate];
    [k remind:kept(501) at:at(@"2026-12-29 08:00") from:feed]; settle(0.2);
    check(center.pending.count == 1, @"a new time replaces the old one");
    check(![k p_ripe].count, @"nothing is due yet");
    now = at(@"2026-12-29 08:00");
    same(names([k p_ripe]), @"maker501");
    [k p_show:[k p_ripe] in:w root:feed]; [w layoutIfNeeded];
    check(k.card.superview == w && k.card.frame.size.width == 378 && k.card.frame.size.height > 130 && k.card.frame.size.height < 260, [@"the card, " stringByAppendingString:NSStringFromCGRect(k.card.frame)]);
    k.card.onOther(); settle(0.2);
    check(!k.card && [[k.store entry:kept(501).item].due isEqual:at(@"2026-12-29 09:00")] && ![k p_ripe].count, @"an hour later is an hour later");
    now = at(@"2026-12-29 09:30");
    [k p_show:[k p_ripe] in:w root:feed]; k.card.onClose();
    check(![k p_ripe].count && [k.store dueAt:now].count == 1, @"put away, it stays in the list and does not come up again");
    [k remind:kept(502) at:at(@"2026-12-29 10:00") from:feed]; [k remind:kept(503) at:at(@"2026-12-29 10:05") from:feed]; settle(0.2);
    now = at(@"2026-12-29 12:00");
    [k p_show:[k p_ripe] in:w root:feed]; k.card.onPlay();
    same(opened.lastObject, @"aweme://aweme/detaillist?id=7514830000000000502&ids=7514830000000000502,7514830000000000503");
    [k full:video(502) page:second]; pass(20); [k gone:video(502)];
    check(![k.store entry:kept(502).item].due, @"watched, the reminder is gone");
    // iOS says no, answers with an error, or not at all.
    center.status = 1; [center.pending removeAllObjects];
    [k remind:kept(504) at:at(@"2026-12-29 20:00") from:feed]; settle(0.2);
    check([toast() hasPrefix:@"You\u2019ll see the video when you open TikTok after today, "] && !center.pending.count, toast() ?: @"no toast");
    center.status = 2; center.refuses = YES; [k remind:kept(505) at:at(@"2026-12-30 08:00") from:feed]; settle(0.2);
    check([toast() hasPrefix:@"You\u2019ll see the video when you open TikTok after tomorrow, "], toast() ?: @"no toast");
    center.refuses = NO; center.mute = YES; [k remind:kept(506) at:at(@"2026-12-29 21:00") from:feed]; settle(2.3);
    check([toast() hasPrefix:@"You\u2019ll see the video when"], @"no answer is a no, two seconds later");
    k.center = ^id { return nil; };
    [k remind:kept(507) at:at(@"2026-12-29 21:00") from:feed]; settle(0.2);
    check([k.store entry:kept(507).item].due && [toast() hasPrefix:@"You\u2019ll see the video when"], @"without a centre it still works");
    now = at(@"2026-12-30 09:00");
    same(names([k p_ripe]), @"maker504 maker506 maker507 maker505");
    [ud setBool:NO forKey:@"sov_journal_remind"]; check(![k p_ripe].count, @"switched off, nothing comes up"); [ud setBool:YES forKey:@"sov_journal_remind"];
    // While TikTok is open its own clock does it.
    k.clock = ^{ return [NSDate date]; };
    [k remind:kept(508) at:[NSDate dateWithTimeIntervalSinceNow:30] from:feed];          // before any of the dates above, whatever today is
    check(k.next.valid && fabs(k.next.fireDate.timeIntervalSinceNow - 29) < 2, @"the next one is on the clock");
    k.clock = ^{ return now; };

    // --- the menu, the settings, the screens ---------------------------------------------------------------------
    now = at(@"2026-12-28 15:20");
    k.store = [[SovKeepStore alloc] initWithFile:nil];
    NSString *(^menu)(id) = ^(id model) {
        NSMutableArray *titles = [NSMutableArray array];
        for (NSDictionary *x in [SovereignHub actions]) if (x[@"items"]) for (UIMenuElement *e in ((NSArray *(^)(id, id))x[@"items"])(model, ^{ return feed; })) {
            [titles addObject:[e isKindOfClass:[UIMenu class]] ? [NSString stringWithFormat:@"%@ (%@)", e.title, [[((UIMenu *)e).children valueForKey:@"title"] componentsJoinedByString:@", "]] : e.title];
        }
        return [titles componentsJoinedByString:@" | "];
    };
    show(fresh[4]); show(fresh[5]);
    same(menu(a), @"Go back to the last video | Watch later | Remind me (Tonight, Tomorrow morning, Saturday, Choose a time) | Your lists");
    [k save:a]; [k.store remind:kept(301) at:at(@"2026-12-28 20:00")];
    same(menu(a), @"Go back to the last video | Remove from Watch later | Remind me (Tonight, Tomorrow morning, Saturday, Choose a time, Remove the reminder) | Your lists");
    same(menu(live), @"Go back to the last video | Your lists");
    same(menu(nil), @"Go back to the last video | Your lists");
    [[SovereignLens shared] install];
    UIMenu *crown = [[SovereignLens shared] performSelector:@selector(menu)];
    same([[((UIMenu *)crown.children[0]).children valueForKey:@"title"] componentsJoinedByString:@", "], @"Come back to this video, About this video");
    check([((UIMenu *)crown.children[0]).children[0] isKindOfClass:[UIMenu class]], @"one line in the crown's menu, with its own inside");
    for (NSString *key in @[@"sov_journal_back", @"sov_journal_later", @"sov_journal_remind"]) [ud setBool:NO forKey:key];
    same([[[SovereignHub actions] valueForKey:@"title"] componentsJoinedByString:@", "], @"About this video, Settings");
    for (NSString *key in @[@"sov_journal_back", @"sov_journal_later", @"sov_journal_remind"]) [ud setBool:YES forKey:key];
    NSMutableDictionary *home = [NSMutableDictionary dictionary];
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *sec in g.sections) for (NSDictionary *r in sec[@"rows"]) if (r[@"key"]) home[r[@"key"]] = g.title;
    for (NSString *key in @[@"sov_journal_back", @"sov_journal_later", @"sov_journal_remind"]) check([home[key] isEqual:@"History"] && [SovereignGuard coversKey:key], [key stringByAppendingString:@" is under History, and the guard covers it"]);

    [k.store save:kept(302) at:now]; [k.store save:kept(303) at:now]; [k.store watched:kept(303).item at:now];
    NSString *(^screen)(SovKeepTab) = ^(SovKeepTab tab) {
        SovKeepList *l = [[SovKeepList alloc] initWithTab:tab];
        [l loadViewIfNeeded]; settle(0.05);
        NSMutableArray *all = [NSMutableArray array];
        for (NSInteger i = 0; i < l.tableView.numberOfSections; i++) {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSInteger j = 0; j < [l.tableView numberOfRowsInSection:i]; j++) {
                UITableViewCell *cell = [l tableView:l.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:j inSection:i]];
                [rows addObject:[cell isKindOfClass:[SovJournalCell class]] ? ((SovJournalCell *)cell).who.text : ((UIListContentConfiguration *)cell.contentConfiguration).text];
            }
            [all addObject:[NSString stringWithFormat:@"%@: %@", [l tableView:l.tableView titleForHeaderInSection:i] ?: @"-", [rows componentsJoinedByString:@", "]]];
        }
        if (l.tableView.backgroundView) [all addObject:@"empty"];
        return [all componentsJoinedByString:@" / "];
    };
    same(screen(SovKeepTabLater), @"-: Play all of these videos / To watch: @maker302, @maker301 / Watched: @maker303");
    same(screen(SovKeepTabReminders), @"Today: @maker301");
    now = at(@"2026-12-28 20:30"); [k.store remind:kept(306) at:at(@"2026-12-29 08:00")];
    same(screen(SovKeepTabReminders), @"Now: @maker301 / Tomorrow: @maker306");
    check([screen(SovKeepTabSeen) containsString:@"@maker25"], [@"just seen, without History: " stringByAppendingString:screen(SovKeepTabSeen)]);
    k.store = [[SovKeepStore alloc] initWithFile:nil];
    same(screen(SovKeepTabLater), @"empty");
    same(screen(SovKeepTabReminders), @"empty");

    // --- with History -----------------------------------------------------------------------------------------------
    [ud setBool:YES forKey:@"sov_journal"];
    for (int i = 601; i <= 604; i++) {
        NSMutableDictionary *e = [SovereignJournal factsAbout:video(i)];
        e[@"at"] = [NSDate dateWithTimeIntervalSinceNow:i - 605]; e[@"seconds"] = @5; e[@"times"] = @1;
        [SovereignJournal.shared write:e];
    }
    __block NSString *recent = nil;
    [k recent:^(NSArray *v) { recent = names(v); }]; settle(0.4);
    same(recent, @"maker604 maker603 maker602 maker601");
    k.clock = ^{ return [NSDate date]; };
    SovereignKeep *reborn = [SovereignKeep new];      // TikTok was closed and opened again
    reborn.open = k.open; reborn.window = k.window;
    [reborn feedAppeared:feed];
    [reborn performSelector:NSSelectorFromString(@"shown:") withObject:[NSNotification notificationWithName:@"x" object:nil userInfo:@{@"model": fresh[7], @"forYou": @YES}]]; settle(0.6);
    same(reborn.pill.accessibilityLabel, @"Go back to @maker604");
    [reborn.pill sendActionsForControlEvents:UIControlEventTouchUpInside]; settle(0.4);
    check([opened.lastObject hasPrefix:@"aweme://aweme/detaillist?id=7514830000000000604&ids=7514830000000000604,7514830000000000603"], @"back to where you were before it was closed");
    reborn = [SovereignKeep new]; reborn.window = k.window; reborn.clock = ^{ return [NSDate dateWithTimeIntervalSinceNow:3700]; };
    [reborn feedAppeared:feed];
    [reborn performSelector:NSSelectorFromString(@"shown:") withObject:[NSNotification notificationWithName:@"x" object:nil userInfo:@{@"model": fresh[7], @"forYou": @YES}]]; settle(0.6);
    check(!reborn.pill, @"not after more than an hour");

    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
