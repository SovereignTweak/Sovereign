// Stories without telling, and the save button in their viewer. The hooks themselves are thin.
#import "../src/SovereignStory.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignSave.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property BOOL isStory; @property id video, photoAlbum, music, currentPlayingStory;)
MODEL(SovGuideCard, @property NSString *title;)       // TikTok puts cards between stories that are no video at all
@interface SovFakeViewer : UIViewController
@property id currentAwemeContext;
@end
@implementation SovFakeViewer @end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }
static void turn(NSTimeInterval s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSDictionary *at(NSString *url) { return @{@"originURLList": @[url]}; }
static AWEAwemeModel *story(NSString *item) {
    AWEAwemeModel *m = AWEAwemeModel.new;
    m.itemID = item; m.isStory = YES;
    m.video = @{@"playURL": at([@"https://v.example.com/video_mp4/" stringByAppendingString:item])};
    return m;
}
static NSArray<NSString *> *titles(NSArray<UIMenuElement *> *menu) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIMenuElement *e in menu) [out addObjectsFromArray:[e isKindOfClass:UIMenu.class] ? [@[e.title] arrayByAddingObjectsFromArray:titles(((UIMenu *)e).children)] : @[e.title]];
    return out;
}
static UIButton *theirs(UIView *in, CGRect r) {
    UIButton *b = [[UIButton alloc] initWithFrame:r];
    [in addSubview:b];
    return b;
}
static CGRect ours(UIViewController *v) { UIButton *b = [SovereignSave buttonIn:v.view]; return b ? b.frame : CGRectNull; }

int main(void) { @autoreleasepool {
    [ud() removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    AWEAwemeModel *video = AWEAwemeModel.new, *one = story(@"7001");
    video.itemID = @"6001";

    // --- not telling -------------------------------------------------------------
    check(![SovereignManager on:SovQuietStories] && ![SovereignManager on:SovQuietProfiles], @"both wait for a yes");
    check(![SovereignStory keepsPlay:one] && ![SovereignStory keepsPost:@"https://a/tiktok/story/interaction/report/v1"], @"off, everything is reported");
    [ud() setBool:YES forKey:SovQuietStories];
    check([SovereignStory keepsPlay:one], @"a story's play stays here");
    check(![SovereignStory keepsPlay:video] && ![SovereignStory keepsPlay:nil] && ![SovereignStory keepsPlay:SovGuideCard.new], @"a video's play is reported, or it would come back");
    check([SovereignStory keepsPost:@"https://a/tiktok/story/interaction/report/v1"], @"a tap in a story stays here");
    check(![SovereignStory keepsPost:@"https://a/aweme/v1/aweme/stats/"] && ![SovereignStory keepsPost:@"https://a/tiktok/story/item/multi"] && ![SovereignStory keepsPost:nil], @"no other request is touched");

    __block int answers = 0; __block BOOL good = NO;
    [SovereignStory answer:^(id model, NSError *error) { answers++; good = !model && !error && NSThread.isMainThread; }];
    check(!answers, @"the answer comes later, as from a server");
    turn(0.05);
    check(answers == 1 && good, @"once, on the main thread, without an error");
    [SovereignStory answer:nil];
    turn(0.02);

    // --- the ring ------------------------------------------------------------------
    [SovereignStory sawQuietly:@"7001"]; [SovereignStory sawQuietly:nil]; [SovereignStory sawQuietly:(id)@7];
    check([SovereignStory didSeeQuietly:@"7001"] && ![SovereignStory didSeeQuietly:@"7002"] && ![SovereignStory didSeeQuietly:nil], @"a story you saw stays seen after a restart");
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    [ud() setObject:@{@"old": @(now - 49 * 3600), @"new": @(now - 3600), @"odd": @"x"} forKey:@"sov_storyQuietSeen"];
    [SovereignStory sawQuietly:@"7003"];
    NSSet *kept = [NSSet setWithArray:[ud() dictionaryForKey:@"sov_storyQuietSeen"].allKeys];
    check([kept isEqual:([NSSet setWithArray:@[@"new", @"7003"]])], @"and is forgotten after two days");
    check(![[[NSString alloc] initWithData:[SovHomeCatalog backup] encoding:NSUTF8StringEncoding] containsString:@"7003"], @"what you watched is not in a backup");
    [ud() setBool:NO forKey:SovQuietStories];
    check(![SovereignStory didSeeQuietly:@"7003"], @"off, TikTok decides again");

    // --- what is saved ---------------------------------------------------------------
    AWEAwemeModel *all = AWEAwemeModel.new;                  // holds a person's stories, has no video itself
    all.isStory = YES; all.itemID = @"7000"; all.currentPlayingStory = one;
    check([SovereignStory storyIn:all] == one && [SovereignStory storyIn:video] == video && ![SovereignStory storyIn:nil], @"the story on screen, not the first one");
    NSArray *t = titles([SovereignSave menuFor:one]);
    check([t containsObject:@"Save video"] && ![t containsObject:@"Save in HD"], @"a story is not shown to another company");
    check([titles([SovereignSave menuFor:video]) containsObject:@"Save in HD"], @"a video still can be");
    AWEAwemeModel *picture = story(@"7004");
    picture.photoAlbum = @{@"photos": @[@{@"originPhotoURL": at(@"https://p.example.com/1.jpeg")}]};
    t = titles([SovereignSave menuFor:picture]);
    check([t containsObject:@"Save photo"] && ![t containsObject:@"Save video"], @"a photo story is a photo");
    check([titles([SovereignSave menuFor:SovGuideCard.new]) containsObject:@"Save video"] && [SovereignSave menuFor:nil].count == 0, @"a card that is no video does no harm");

    // --- where the button goes -------------------------------------------------------
    [ud() setBool:YES forKey:@"sov_saveButton"];
    SovFakeViewer *v = SovFakeViewer.new;
    v.view.frame = CGRectMake(0, 0, 440, 956);
    UIView *page = v.view, *story = [[UIView alloc] initWithFrame:page.bounds];
    [story addGestureRecognizer:[UITapGestureRecognizer new]];          // left and right go to the next one
    [page addSubview:story];
    [SovereignStory placeButtonIn:v raise:YES];
    CGRect plain = ours(v);
    check(!CGRectIsNull(plain) && CGRectGetMaxX(plain) == page.bounds.size.width - 10, @"there is a button on the right");
    UIButton *close = theirs(story, CGRectMake(388, plain.origin.y - 20, 40, 40)), *dots = theirs(story, CGRectMake(388, plain.origin.y + 26, 40, 40));
    [SovereignStory placeButtonIn:v raise:NO];
    check(!CGRectIntersectsRect(ours(v), close.frame) && !CGRectIntersectsRect(ours(v), dots.frame) && ours(v).origin.y > CGRectGetMaxY(dots.frame), @"below TikTok's own buttons, never on them");
    close.hidden = YES; dots.alpha = 0;
    [SovereignStory placeButtonIn:v raise:NO]; [SovereignStory placeButtonIn:v raise:NO];
    check(CGRectEqualToRect(ours(v), plain), @"back up when they are gone");
    NSUInteger many = 0;
    for (UIView *s in page.subviews) many += s.tag == 998;
    check(many == 1, @"one button, however often TikTok lays out");
    for (int i = 0; i < 20; i++) theirs(story, CGRectMake(388, i * 48, 40, 46));
    [SovereignStory placeButtonIn:v raise:NO];
    check([SovereignSave buttonIn:page].hidden, @"no room: no button, rather than one in the way");
    [ud() setBool:NO forKey:@"sov_saveButton"];
    [SovereignStory placeButtonIn:v raise:NO];
    check(![SovereignSave buttonIn:page], @"gone with its switch");

    // --- where to find it --------------------------------------------------------------
    for (NSString *key in @[SovQuietStories, SovQuietProfiles]) check([SovHomeCatalog rowForKey:key] != nil, [key stringByAppendingString:@" has a row"]);
    check([[[[SovHomeCatalog search:@"unseen"] valueForKeyPath:@"@unionOfArrays.rows"] valueForKey:@"key"] containsObject:SovQuietStories], @"searching for unseen finds it");
    printf(failed ? "%d failed\n" : "all good\n", failed);
    return failed != 0;
} }
