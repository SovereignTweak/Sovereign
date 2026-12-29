#import "SovereignTips.h"
#import "SovereignCalm.h"
#import "SovereignCore.h"
#import "SovereignCrowd.h"
#import "SovereignGood.h"
#import "SovereignGuard.h"
#import "SovereignListen.h"
#import "SovereignManager.h"
#import "SovereignPoint.h"
#import "SovereignSession.h"

static NSString *const kTips = @"sov_tips", *const kTipsLog = @"sov_tipsLog";
static const NSTimeInterval kWatches = 7;            // stays this long: it is not just going by
static NSUserDefaults *ud(void) { return NSUserDefaults.standardUserDefaults; }

@implementation SovereignTips {
    NSString *_item;
}

+ (instancetype)shared {
    static SovereignTips *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; s.clock = ^{ return [NSDate date]; }; });
    return s;
}

// from: when Sovereign came. at: the last one said. no: refusals in a row. used, said: names, and how often.
- (NSMutableDictionary *)p_log {
    NSMutableDictionary *log = [[ud() dictionaryForKey:kTipsLog] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (!log[@"from"]) { log[@"from"] = @(self.clock().timeIntervalSince1970); [ud() setObject:log forKey:kTipsLog]; }
    return log;
}
+ (void)used:(NSString *)what {
    NSMutableDictionary *log = [[self shared] p_log];
    NSArray *used = log[@"used"] ?: @[];
    if ([used containsObject:what]) return;
    log[@"used"] = [used arrayByAddingObject:what];
    [ud() setObject:log forKey:kTipsLog];
}

- (NSString *)tipFor:(NSDictionary *)f {
    if (![SovereignManager on:kTips]) return nil;
    NSDictionary *log = [self p_log];
    double now = self.clock().timeIntervalSince1970;
    if (now - [log[@"from"] doubleValue] < 86400 || now - [log[@"at"] doubleValue] < 86400) return nil;
    NSDictionary *said = log[@"said"];
    BOOL (^fits)(NSString *) = ^BOOL(NSString *what) { return ![log[@"used"] containsObject:what] && [said[what] integerValue] < 2; };
    if ([f[@"late"] boolValue] && [f[@"today"] integerValue] >= 15 && fits(@"last")) return @"last";
    if ([f[@"point"] boolValue] && [f[@"seconds"] doubleValue] >= 90 && fits(@"point")) return @"point";
    if ([f[@"today"] integerValue] >= 60 && fits(@"good")) return @"good";
    if ([f[@"comments"] integerValue] >= 500 && fits(@"people")) return @"people";
    return nil;
}
- (void)said:(NSString *)what {
    NSMutableDictionary *log = [self p_log], *said = [log[@"said"] mutableCopy] ?: [NSMutableDictionary dictionary];
    said[what] = @([said[what] integerValue] + 1);
    log[@"said"] = said;
    log[@"at"] = @(self.clock().timeIntervalSince1970);
    [ud() setObject:log forKey:kTipsLog];
}
- (void)answered:(BOOL)yes {
    NSMutableDictionary *log = [self p_log];
    NSInteger no = yes ? 0 : [log[@"no"] integerValue] + 1;
    log[@"no"] = @(no);
    [ud() setObject:log forKey:kTipsLog];
    if (no >= 2) [ud() setBool:NO forKey:kTips];
}

- (void)shown:(id)model {
    NSString *item = _item = sovString(model, @"itemID");
    if (!item || SovereignGuard.isOff || ![SovereignManager on:kTips]) return;
    __weak SovereignTips *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kWatches * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [me p_look:model item:item]; });
}
- (void)p_look:(id)model item:(NSString *)item {
    SovereignSession *session = [SovereignSession shared];
    SovereignCalm *calm = [SovereignCalm shared];
    UIViewController *feed = session.feedInFront;
    if (![item isEqual:_item] || !feed || feed.view.window.rootViewController.presentedViewController || session.cover || calm.line || [SovereignListen on] || [SovereignGood on]) return;
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:self.clock()];
    NSInteger left = ([SovereignSession cutoff] - c.hour * 60 - c.minute + 1440) % 1440;
    NSString *tip = [self tipFor:@{
        @"seconds": @(sovInteger(sovValue(model, @"video"), @"duration") / 1000.0), @"point": @([SovereignPoint suits:model]),
        @"comments": @([SovereignCrowd on] ? sovInteger(sovValue(model, @"statistics"), @"commentCount") : 0),
        @"today": @([SovereignManager videosToday]), @"late": @(left < 60 || left > 1440 - 240)}];
    if (!tip || ([tip isEqual:@"point"] && ![SovereignPoint canAsk])) return;
    NSArray *words = @{@"point": @[@"Long one. Want the short version?", @"Sure"], @"people": @[@"Lots of comments on this one.", @"What are they saying?"],
                       @"good": @[@"Want ten good ones, then call it?", @"Ten good ones"], @"last": @[@"It\u2019s getting late. Make this your last one?", @"Last one"]}[tip];
    [self said:tip];
    __weak SovereignTips *me = self;
    __weak UIViewController *page = feed;
    [calm say:words[0] buttons:@[words[1], @"No thanks"] for:9 picked:^(NSInteger i) {
        [me answered:i == 0];
        if (i != 0 || !page) return;
        if ([tip isEqual:@"point"]) [SovPointScreen presentFrom:page model:model];
        else if ([tip isEqual:@"people"]) [SovCrowdScreen presentFrom:page model:model];
        else if ([tip isEqual:@"good"]) [[SovereignGood shared] start:10];
        else [[SovereignCalm shared] lastOne:model];
        [SovereignTips used:tip];
    }];
}

+ (void)install {
    [ud() registerDefaults:@{kTips: @YES}];
    [[NSNotificationCenter defaultCenter] addObserverForName:SovVideoShownNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        [[self shared] shown:[n.userInfo[@"forYou"] boolValue] ? n.object : nil];
    }];
    [SovereignRegistry addSection:@"Sovereign button" rows:@[
        @{@"key": kTips, @"title": @"Suggest features", @"keep": @YES, @"was": @"tips hints discover onboarding",
          @"detail": @"A quick tip when something would help with the video you\u2019re on. Once a day at most. Say no twice and it stops."},
    ]];
}
@end
