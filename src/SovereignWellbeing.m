#import "SovereignWellbeing.h"
#import "SovereignGray.h"
#import "SovereignManager.h"

// There used to be a time limit and checkpoints here, two plain alerts. A session that you
// choose yourself, and a feed that slowly fades, do that better.
@implementation SovereignWellbeing {
    NSDate *_start, *_left;
    NSTimer *_timer;
}

+ (instancetype)shared {
    static SovereignWellbeing *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SovereignWellbeing new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(left) name:UIApplicationDidEnterBackgroundNotification object:nil];
    return self;
}
- (void)left { _left = [NSDate date]; }

- (void)beginSession {
    if (!_start || (_left && -[_left timeIntervalSinceNow] > 30 * 60)) {
        _start = [NSDate date];
        [SovereignManager resetSession];
    }
    _left = nil;
    if (!_timer) _timer = [NSTimer scheduledTimerWithTimeInterval:15 target:self selector:@selector(refresh) userInfo:nil repeats:YES];
    [self refresh];
}
- (void)refresh { [SovereignGray set:[SovereignManager grayscale] for:@"switch" over:0.4]; }

- (void)noteVideoAdvanced {
    [SovereignManager incrementVideosThisSession];
    [SovereignManager incrementVideosToday];
}
@end
