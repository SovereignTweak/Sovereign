#import "SovereignAhead.h"
#import "SovereignCore.h"
#import "SovereignLens.h"
#import "SovereignListen.h"
#import "SovereignManager.h"

@implementation SovereignAhead

+ (NSString *)textFor:(NSInteger)videos seconds:(double)seconds {
    long m = lround(seconds / 60);
    NSString *time = seconds < 45 ? @"under a minute" : [NSString stringWithFormat:@"about %ld min", MAX(m, 1)];
    return [NSString stringWithFormat:@"Next %ld videos: %@", (long)videos, time];
}

// AWENewFeedTableViewController.dataController is the AWEHotListDataController, and its
// dataSource is what the table shows, row by row. TikTok's own readers take it on the main
// thread without a lock (-[TTKFeedDataService _getModelSafelyForRow:]), and so does this.
+ (NSString *)costIn:(UIViewController *)feed withCurrent:(BOOL)current {
    if (!feed || ![SovereignManager on:@"sov_session_ahead"]) return nil;
    NSArray *list = sovValue(sovValue(feed, @"dataController"), @"dataSource");
    if (![list isKindOfClass:[NSArray class]]) return nil;
    list = [list copy];
    id now = sovValue(feed, @"currentAweme");
    NSString *item = sovString(now, @"itemID");
    NSUInteger at = now ? [list indexOfObjectIdenticalTo:now] : NSNotFound;
    if (at == NSNotFound && item) at = [list indexOfObjectPassingTest:^BOOL(id m, NSUInteger i, BOOL *stop) { return [sovString(m, @"itemID") isEqual:item]; }];
    if (at == NSNotFound) return nil;

    NSInteger videos = 0;
    double seconds = 0;
    for (NSUInteger i = current ? at : at + 1; i < list.count; i++) {
        id m = list[i];
        double stay = sovIsVideo(m) && !sovIsLive(m) ? [SovereignReceipts expectedStayForModel:m] : 0;
        if (stay <= 0 || [SovereignVerdict verdictForModel:m].shouldDrop || [SovereignFeedFilter ruleBlocking:m] || [SovereignListen reasonToSkip:m]) continue;
        videos++;
        seconds += stay;
    }
    return videos < 3 ? nil : [self textFor:videos seconds:seconds];
}
@end
