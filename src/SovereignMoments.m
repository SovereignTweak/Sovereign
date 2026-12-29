#import "SovereignMoments.h"
#import "SovereignCore.h"

@implementation SovereignMoments
+ (void)install {
    [SovereignRegistry addSection:@"When life interrupts" rows:@[
        [SovereignRewind install],
        [SovereignFlip install],
        [SovereignHush install],
    ]];
}
@end
