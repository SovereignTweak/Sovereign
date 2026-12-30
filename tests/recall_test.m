// "Which one did you just see?": when it asks, what it shows, and that it asks no more than once. tests/run.sh recall
#import "../src/SovereignRecall.h"
#import "../src/SovereignManager.h"
#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEURLModel, @property NSArray *originURLList;)
MODEL(AWEVideoModel, @property NSNumber *duration; @property AWEURLModel *coverURL;)
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEVideoModel *video; @property AWEUserModel *author; @property id photoAlbum;)
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void spin(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSDate *now;
static NSMutableArray<AWEAwemeModel *> *feed;       // what TikTok has loaded
static NSUInteger place;
static SovereignRecall *R;
static SovRecallCard *asked; static int cards;
static AWEAwemeModel *video(NSInteger n) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @(7514830000000000000 + n).stringValue; m.descriptionString = @"soup";
    m.author = [AWEUserModel new]; m.author.customID = [NSString stringWithFormat:@"maker%ld", (long)n];
    m.video = [AWEVideoModel new]; m.video.coverURL = [AWEURLModel new]; m.video.coverURL.originURLList = @[[NSString stringWithFormat:@"https://x.test/%ld", (long)n]];
    return m;
}
static void next(double stay) { now = [now dateByAddingTimeInterval:stay]; [SovereignBus postShown:feed[place++] forYou:YES]; spin(0.005); }
static void fresh(void) { now = [now ?: [NSDate dateWithTimeIntervalSince1970:1798383758] dateByAddingTimeInterval:26 * 3600]; feed = [NSMutableArray array]; static NSInteger n; for (int i = 0; i < 80; i++) [feed addObject:video(n++)]; place = 0; asked = nil; cards = 0; }

int main(void) { @autoreleasepool {
    // Settings outlive a run: they are in ~/Library/Preferences, whatever HOME says.
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults]; [SovereignRecall install];
    R = [SovereignRecall shared];
    R.clock = ^{ return now; };
    __block BOOL may = YES, pictures = YES;
    R.mayAsk = ^{ return may; };
    R.ahead = ^NSArray * { return [feed subarrayWithRange:NSMakeRange(place, MIN(6, feed.count - place))]; };
    R.load = ^(NSArray *c, void (^done)(UIImage *)) { done(pictures ? [UIImage new] : nil); };
    R.show = ^(SovRecallCard *c) { asked = c; cards++; };
    fresh(); for (int i = 0; i < 40; i++) next(8);
    check(!cards && ![SovereignRecall on], @"off until somebody wants it");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_calm_recall"];

    fresh(); for (int i = 0; i < 24; i++) next(8);
    check(!cards && R.videos == 24, @"not before 25 videos");
    next(8); check(cards == 1, @"then once");
    NSArray<SovRecallPick *> *three = [asked valueForKey:@"_picks"];
    NSArray *lately = [[feed subarrayWithRange:NSMakeRange(14, 10)] valueForKey:@"itemID"], *all = [[feed subarrayWithRange:NSMakeRange(0, 25)] valueForKey:@"itemID"];
    int seen = 0, right = -1; for (int i = 0; i < 3; i++) if ([all containsObject:three[i].item]) { seen++; right = i; }
    check(three.count == 3 && seen == 1 && [lately containsObject:three[right].item] && three[right].seen, @"three pictures, one of them from the last ten videos and the others never seen");
    for (int i = 0; i < 40; i++) next(8); check(cards == 1, @"and no more on that day, however long it gets");

    __block int on = 0, enough = 0; asked.onOn = ^{ on++; }; asked.onEnough = ^{ enough++; };
    [asked answer:right]; check([asked.title isEqual:@"Yes, that\u2019s the video"] && !asked.blurred && !on, @"right, and it says so");
    [asked answer:(right + 1) % 3]; [asked skip]; spin(1.7); check(on == 1 && !asked.blurred, @"then it goes by itself, once");

    fresh(); for (int i = 0; i < 25; i++) next(8); check(cards == 1, @"the next day it may ask again");
    on = 0; asked.onOn = ^{ on++; }; [asked answer:-1];
    check(asked.blurred && [asked.title isEqual:@"The videos are starting to blur together"] && [asked.text hasPrefix:@"The right answer was "], [NSString stringWithFormat:@"not sure: \"%@. %@\"", asked.title, asked.text]);
    spin(1.7); check(!on, @"and it waits for an answer to that"); [asked skip]; check(on == 1, @"a swipe is one");
    fresh(); for (int i = 0; i < 25; i++) next(8); on = 0; asked.onOn = ^{ on++; }; [asked skip]; [asked skip]; [asked answer:0]; check(on == 1 && !asked.blurred, @"a tap elsewhere skips it");

    fresh(); for (int i = 0; i < 30; i++) next(1); check(!cards, @"nobody has to know what they skipped");
    next(8); next(1); next(1); check(cards == 1 && [[asked valueForKey:@"_picks"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"seen = YES"]].count == 1, @"only one they looked at");
    fresh(); may = NO; for (int i = 0; i < 27; i++) next(8); check(!cards, @"not while something else is there"); may = YES; next(8); next(8); check(cards == 1, @"but as soon as there is room");
    fresh(); pictures = NO; for (int i = 0; i < 30; i++) next(8); check(!cards, @"never without its pictures"); pictures = YES;
    fresh(); for (int i = 0; i < 20; i++) next(8); now = [now dateByAddingTimeInterval:3600]; for (int i = 0; i < 20; i++) next(8); check(!cards && R.videos == 20, @"after an hour away the count starts over");
    fresh(); for (AWEAwemeModel *m in feed) m.video.coverURL = nil; for (int i = 0; i < 30; i++) next(8); check(!cards, @"a photo post without a cover is not asked about");
    fresh(); for (NSUInteger i = 0; i < feed.count; i++) if (i > 20) feed[i].author.customID = @"same"; for (int i = 0; i < 30; i++) next(8); check(!cards, @"nor two by the same person");
    // Real covers are larger than their place, and must not push the row over the edge.
    UIImage *large = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(540, 960)] imageWithActions:^(UIGraphicsImageRendererContext *c) {}];
    NSMutableArray *big = [NSMutableArray array]; for (int i = 0; i < 3; i++) { SovRecallPick *p = [SovRecallPick new]; p.image = large; p.seen = i == 2; [big addObject:p]; }
    for (NSNumber *wide in @[@320, @375, @402, @440, @820]) {
        SovRecallCard *card = [[SovRecallCard alloc] initWithPicks:big]; card.frame = CGRectMake(0, 0, wide.doubleValue, 874);
        BOOL fits = YES;
        for (int turn = 0; turn < 2; turn++) {
            [card layoutIfNeeded];
            for (UIView *v in [[card valueForKey:@"_covers"] arrayByAddingObjectsFromArray:@[[card valueForKey:@"_head"], [card valueForKey:@"_enough"]]]) { CGRect r = [v convertRect:v.bounds toView:card]; fits &= CGRectGetMinX(r) >= 15 && CGRectGetMaxX(r) <= wide.doubleValue - 15 && CGRectGetMaxY(r) < 874 - 100; }
            [card answer:-1];
        }
        check(fits, [NSString stringWithFormat:@"everything fits on a screen %@ wide", wide]);
    }
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
