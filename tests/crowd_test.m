// What people say: what a comment is taken for, and when enough of them agree. tests/run.sh crowd
#import "../src/SovereignCrowd.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPoint.h"
#import "../src/SovereignCore.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWECommentModel, @property NSString *content; @property NSNumber *diggCount; @property AWEUserModel *author; @property id originAdInfo; @property NSArray *textExtras;)
MODEL(AWECommentResponseModel, @property NSArray *commentArray;)
MODEL(TTKCommentListRequestModel, @property NSString *itemID; @property NSNumber *offset;)
MODEL(AWEAwemeStatisticsModel, @property NSNumber *commentCount;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEAwemeStatisticsModel *statistics; @property AWEUserModel *author;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static AWECommentModel *say(NSString *text, NSInteger likes) {
    AWECommentModel *c = [AWECommentModel new];
    c.content = text; c.diggCount = @(likes);
    c.author = [AWEUserModel new]; c.author.customID = [NSString stringWithFormat:@"someone%lu", (unsigned long)text.length];
    return c;
}
static NSArray *others(int n) {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < n; i++) [a addObject:say([NSString stringWithFormat:@"number %d made my whole day honestly", i], 5)];
    return a;
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];

    printf("-- one comment\n");
    NSDictionary *said = @{
        @(SovCrowdAI): @[@"this is AI", @"it's ai guys", @"thats so clearly AI", @"AI slop", @"AI 😭", @"ai.", @"more AI garbage", @"looks like AI to me", @"the video is ai", @"ai generated", @"made with AI", @"obviously A.I.", @"bro this is ai 💀", @"all ai now"],
        @(SovCrowdStaged): @[@"so staged", @"This is so scripted lol", @"fake", @"it's fake", @"clearly a skit", @"FAKE 🙄", @"it’s staged you can see the camera"],
        @(SovCrowdBait): @[@"rage bait", @"ragebait used to be believable", @"engagement bait"],
        @(SovCrowdSells): @[@"this is an ad", @"nice ad", @"this is literally a paid ad"],
        @(SovCrowdWrong): @[@"this is not true", @"that's just false", @"this has been debunked", @"Stop spreading this", @"misinformation"],
        @(SovCrowdStolen): @[@"stolen", @"give credit to the original", @"this is a repost", @"not your video"],
        @(SovCrowdWarns): @[@"do NOT try this", @"please don't do this at home", @"this is dangerous", @"dont eat that"],
    };
    for (NSNumber *k in [said.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSMutableArray *bad = [NSMutableArray array];
        for (NSString *t in said[k]) if ([SovCrowd kindOf:t] != k.integerValue) [bad addObject:[NSString stringWithFormat:@"%@ (%ld)", t, (long)[SovCrowd kindOf:t]]];
        check(!bad.count, [NSString stringWithFormat:@"kind %@: %lu ways to say it%@", k, (unsigned long)[said[k] count], bad.count ? [@", but not " stringByAppendingString:[bad componentsJoinedByString:@"; "]] : @""]);
    }
    NSArray *not = @[@"I use AI at work every day", @"my boss wants us to use ai tools", @"AI is going to take our jobs", @"I love this", @"said nobody ever", @"wait for it", @"the maid was so funny", @"is this ai?", @"Is this AI", @"where is this", @"he paid for it",
                     @"I tried this and it works", @"add more salt", @"this is wrong on so many levels 😂😂 love it haha you two", @"Aint no way", @"hair is so pretty", @"she said what", @"I got this ad yesterday too", @"credit card debt", @"I can't fake it", @"aiden is so cute", @"thats a fair point", @"it said so"];
    NSMutableArray *bad = [NSMutableArray array];
    for (NSString *t in not) if ([SovCrowd kindOf:t] > 0) [bad addObject:[NSString stringWithFormat:@"%@ (%ld)", t, (long)[SovCrowd kindOf:t]]];
    check(bad.count <= 1, [NSString stringWithFormat:@"%lu that say nothing of the kind%@", (unsigned long)not.count, bad.count ? [@", except " stringByAppendingString:[bad componentsJoinedByString:@"; "]] : @""]);
    check([SovCrowd kindOf:@"this is not AI, I know him"] == -SovCrowdAI && [SovCrowd kindOf:@"why does everyone think this is fake"] == -SovCrowdStaged && [SovCrowd kindOf:@"everybody saying ai slop in here needs help"] == -SovCrowdAI, @"who says it is real counts against it");

    // What went wrong on real videos (tests/backtest), in other words.
    NSArray *traps = @[@"she reposted this omg", @"too risky to repost", @"who else reposted", @"i repost everything lol", @"silent repost", @"the wind is a paid actor", @"the dog is a paid actor 😭",
                       @"10/10 rage bait", @"he mastered ragebait", @"rage baiting a cat is crazy", @"the first rage baiter", @"I thought this was AI for a second", @"grandpa would have loved saying that's AI", @"idc if it's AI",
                       @"I can't even tell if it's AI", @"haters will say it's AI", @"better than AI", @"\u201Cthat\u2019s wrong\u201D the way he says it", @"\"this is dangerous\" and does it anyway", @"if she says it's wrong it's wrong",
                       @"please don't do this to me", @"he stole the ball", @"she stole the show", @"staged or not he can sing", @"even if it was staged I'm crying"];
    NSMutableArray *fell = [NSMutableArray array];
    for (NSString *t in traps) if ([SovCrowd kindOf:t] > 0) [fell addObject:[NSString stringWithFormat:@"%@ (%ld)", t, (long)[SovCrowd kindOf:t]]];
    check(!fell.count, [NSString stringWithFormat:@"%lu that only sound like it%@", (unsigned long)traps.count, fell.count ? [@", but " stringByAppendingString:[fell componentsJoinedByString:@", "]] : @""]);
    NSDictionary *still = @{@"this is a repost": @(SovCrowdStolen), @"stolen video": @(SovCrowdStolen), @"at least give credit": @(SovCrowdStolen), @"stop reuploading": @(SovCrowdStolen), @"you stole this from her": @(SovCrowdStolen),
                            @"I know it's AI but it's so cute": @(SovCrowdAI), @"guys it's AI": @(SovCrowdAI), @"this is literally rage bait": @(SovCrowdBait), @"obvious ragebait": @(SovCrowdBait), @"I didn't realize this is an ad": @(SovCrowdSells),
                            @"false information": @(SovCrowdWrong), @"please never try this at home": @(SovCrowdWarns), @"this is actually very dangerous": @(SovCrowdWarns)};
    NSMutableArray *lost = [NSMutableArray array];
    for (NSString *t in still) if ([SovCrowd kindOf:t] != [still[t] integerValue]) [lost addObject:[NSString stringWithFormat:@"%@ (%ld)", t, (long)[SovCrowd kindOf:t]]];
    check(!lost.count, [NSString stringWithFormat:@"%lu that mean it%@", (unsigned long)still.count, lost.count ? [@", but not " stringByAppendingString:[lost componentsJoinedByString:@", "]] : @""]);

    printf("-- all of them\n");
    SovCrowd *c = [SovCrowd from:[others(17) arrayByAddingObjectsFromArray:@[say(@"this is AI", 3), say(@"ai slop", 1), say(@"so obviously AI", 0)]] caption:nil];
    check(c.kind == SovCrowdAI && c.agree == 3 && [c.line isEqual:@"People say it\u2019s AI"], @"three of twenty are enough");
    c = [SovCrowd from:[others(18) arrayByAddingObjectsFromArray:@[say(@"this is AI", 3), say(@"ai slop", 1)]] caption:nil];
    check(!c.line, @"two are not");
    c = [SovCrowd from:[others(18) arrayByAddingObjectsFromArray:@[say(@"this is so staged", 4000), say(@"fake", 1)]] caption:nil];
    check(c.kind == SovCrowdStaged, @"unless one of them is among the most liked");
    c = [SovCrowd from:[others(15) arrayByAddingObjectsFromArray:@[say(@"this is AI", 3), say(@"ai slop", 1), say(@"so obviously AI", 0), say(@"this is not AI, he lives next to me", 9)]] caption:nil];
    check(!c.line, @"and one who knows better takes one away");
    c = [SovCrowd from:@[say(@"this is AI", 1), say(@"This is AI!!", 1), say(@"this  is  ai", 1), say(@"nice", 2)] caption:nil];
    check(!c.line && c.all.count == 2, @"the same words count once");
    AWECommentModel *ad = say(@"buy this now", 900); ad.originAdInfo = @{};
    c = [SovCrowd from:@[say(@"you need to toast the rice first", 40), say(@"😂😂😂", 9000), ad, say(@"ok", 80), say(@"this is dangerous", 700), say(@"don't do this, I lost my eyebrows", 90)] caption:@"Easy rice"];
    check(c.all.count == 4 && c.kind == SovCrowdWarns && [[c best:2][0].text isEqual:@"this is dangerous"], @"ads and emoji are left out, and who agrees is quoted first");
    check([c.question hasPrefix:@"The video's title: Easy rice\n\nComments, the most liked first:\n1: this is dangerous\n2: don't do this"], @"what the model reads");
    NSMutableArray *many = [NSMutableArray array];
    for (int i = 0; i < 90; i++) [many addObject:say([@"" stringByPaddingToLength:900 withString:[NSString stringWithFormat:@"word%d 👩‍👩‍👧 ", i] startingAtIndex:0], i)];
    check([SovCrowd from:many caption:nil].question.length < 7000, @"never more than fits");
    check(![SovCrowd from:nil caption:nil].line && ![SovCrowd from:@[@"x", [NSNull null]] caption:nil].all.count, @"nothing, and nonsense");

    NSInteger useful = -1;
    check([[SovCrowd sayFrom:@"SAY: Everybody laughs about the tent.\nUSEFUL: 3" useful:&useful] isEqual:@"Everybody laughs about the tent."] && useful == 3, @"what the model answers");
    check([[SovCrowd sayFrom:@"Everybody laughs about the tent.\n\n3" useful:&useful] isEqual:@"Everybody laughs about the tent."] && useful == 3, @"also without the labels");
    check(![SovCrowd sayFrom:nil useful:&useful] && useful == 0 && ![SovCrowd sayFrom:@"no" useful:nil], @"or nothing");

    printf("-- in the app\n");
    [SovereignCrowd install];
    SovereignCrowd *me = [SovereignCrowd shared];
    AWECommentResponseModel *page = [AWECommentResponseModel new]; TTKCommentListRequestModel *ask = [TTKCommentListRequestModel new];
    ask.itemID = @"751"; page.commentArray = [others(17) arrayByAddingObjectsFromArray:@[say(@"this is AI", 3), say(@"ai slop", 1), say(@"so obviously AI", 0)]];
    [SovereignCrowd loaded:page for:ask]; pump(0.2);
    check([me known:@"751"].kind == SovCrowdAI, @"what TikTok loads by itself is read");
    ask.itemID = @"752"; ask.offset = @20; [SovereignCrowd loaded:page for:ask]; pump(0.1);
    check(![me known:@"752"], @"later pages are not");
    __block NSMutableArray *asked = [NSMutableArray array];
    me.fetch = ^(id m, NSUInteger offset, void (^done)(NSArray *)) { [asked addObject:@(offset)]; done(offset ? others(20) : page.commentArray); };
    AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = @"753"; m.statistics = [AWEAwemeStatisticsModel new]; m.statistics.commentCount = @300;
    __block SovCrowd *got = nil;
    [me ask:m then:^(SovCrowd *x, NSString *p) { got = x; }];
    check([asked isEqual:(@[@0, @20])] && got.all.count >= 20 && got.kind == SovCrowdAI, @"in the menu: the first forty");
    __block NSString *problem = nil;
    me.fetch = ^(id m, NSUInteger offset, void (^done)(NSArray *)) { done(nil); };
    [me ask:m then:^(SovCrowd *x, NSString *p) { problem = p; }];
    check([problem containsString:@"get the comments from TikTok"], @"and says so when TikTok does not answer");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_crowd"];
    ask.itemID = @"754"; ask.offset = @0; [SovereignCrowd loaded:page for:ask]; pump(0.1);
    check(![me known:@"754"], @"off is off");
    NSString *at = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *r in g.rows) if ([r[@"key"] isEqual:@"sov_crowd"]) at = g.title;
    check([at isEqual:@"Comments and profiles"], [NSString stringWithFormat:@"the switch is under %@", at]);
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
