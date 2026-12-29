#import "SovereignMoments.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignPlayer.h"

static NSString *const kPlace = @"sov_resumeMore";
static const double kLong = 20, kIn = 5, kOut = 3;       // seconds: how long a video, how far into it, how close to its end

// TikTok has this itself, with a list of what it works on. With that list opened up the
// phone still began every video of For You at 0 again (2026-12-27), so this is our own.
@implementation SovereignPlace {
    NSMutableDictionary<NSString *, NSNumber *> *_places;    // only while TikTok is open
    NSMutableArray<NSString *> *_order;
}

+ (instancetype)shared {
    static SovereignPlace *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; s->_places = [NSMutableDictionary dictionary]; s->_order = [NSMutableArray array]; });
    return s;
}

- (void)note:(id<SovFeedPlayer>)player {
    NSString *item = player ? sovString([player model], @"itemID") : nil;
    if (!item || ![SovereignManager on:kPlace]) return;
    double at = [player currentPlaybackTime], length = [player duration];
    if (!(at > 0) || !(length > 0)) return;              // put away already: it does not know any more
    [_order removeObject:item];
    _places[item] = nil;
    if (length < kLong || at < kIn || at > length - kOut) return;
    _places[item] = @(at);
    [_order addObject:item];
    if (_order.count <= 200) return;
    _places[_order[0]] = nil;
    [_order removeObjectAtIndex:0];
}

- (void)shown:(id<SovFeedPlayer>)player {
    NSString *item = sovString([player model], @"itemID");
    NSNumber *place = item ? _places[item] : nil;
    if (!place || ![SovereignManager on:kPlace]) return;
    [self p_go:player to:place.doubleValue];
    // Its engine can still be loading, and starts at 0 when it is done.
    __weak id<SovFeedPlayer> weak = player;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id<SovFeedPlayer> p = weak;
        if (p && [SovereignPlayer shared].player == p && [sovString([p model], @"itemID") isEqual:item]) [self p_go:p to:place.doubleValue];
    });
}
// Not if it is already there, or somebody has moved it on.
- (void)p_go:(id<SovFeedPlayer>)player to:(double)place {
    if ([player currentPlaybackTime] < 2) [player seekToTime:place completion:^(BOOL done) {}];
}
@end
