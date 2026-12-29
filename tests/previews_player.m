// The playback panel over a pretend video.
#import "../src/SovereignPlayer.h"
#import "../src/SovereignManager.h"

@interface SovPreviewModel : NSObject
@property (nonatomic, copy) NSString *itemID, *userID, *customID;
@property (nonatomic) NSInteger fps;
@property (nonatomic, readonly) id author;
@end
@implementation SovPreviewModel
- (id)author { return self; }
@end

@interface SovPreviewPlayer : NSObject <SovFeedPlayer>
@property (nonatomic, strong) SovPreviewModel *model;
@property (nonatomic) double playbackRate, at, since;
@property (nonatomic) BOOL isPlaying;
@end
@implementation SovPreviewPlayer
- (double)duration { return 47.3; }
- (double)currentPlaybackTime {
    return self.isPlaying ? fmod(self.at + (CACurrentMediaTime() - self.since) * self.playbackRate, self.duration) : self.at;
}
- (BOOL)play { self.since = CACurrentMediaTime(); self.isPlaying = YES; return YES; }
- (BOOL)pause { self.at = self.currentPlaybackTime; self.isPlaying = NO; return YES; }
- (void)seekToTime:(double)t completion:(void (^)(BOOL))done { self.at = t; self.since = CACurrentMediaTime(); done(YES); }
- (void)changeSpeed:(double)r logExtraDict:(NSDictionary *)d ignoreTrack:(BOOL)q { self.at = self.currentPlaybackTime; self.since = CACurrentMediaTime(); self.playbackRate = r; }
- (void)setVolumn:(double)v {}
- (UIImage *)currentFrameAsImage { return nil; }
- (id)bsModel { return self.model; }
- (id)speedControlService { return nil; }
@end

static SovPreviewPlayer *sovPreviewVideo(void) {
    static SovPreviewPlayer *p;   // the module holds it weakly
    p = [SovPreviewPlayer new];
    p.model = [SovPreviewModel new];
    p.model.itemID = @"1"; p.model.userID = @"7"; p.model.customID = @"noodle.nook"; p.model.fps = 30;
    p.playbackRate = 1;
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"sov_player": @YES, @"sov_player_keep": @YES}];
    [SovereignPlayer forgetCreator:nil];
    [[SovereignPlayer shared] playerDidShow:p];
    return p;
}

// In use: looping, a kept speed, the sleep timer running.
@implementation SovPlayerPanel (SovPreview)
+ (UIViewController *)sovPreview {
    SovPreviewPlayer *p = sovPreviewVideo();
    SovereignPlayer *s = [SovereignPlayer shared];
    p.at = 12.4; [s markStart];
    p.at = 21.85; [s markEnd];
    p.at = 16.2; [p play];
    s.rate = 1.25;
    s.keepsRateForCreator = YES;
    [s sleepAfterMinutes:30];
    return [SovPlayerPanel new];
}
@end

// As it first opens.
@interface SovPlayerPanelFresh : NSObject @end
@implementation SovPlayerPanelFresh
+ (UIViewController *)sovPreview {
    sovPreviewVideo().at = 8.1;
    return [SovPlayerPanel new];
}
@end
@interface SovPlayerPanelStep : NSObject @end
@implementation SovPlayerPanelStep
+ (UIViewController *)sovPreview {
    sovPreviewVideo().at = 8.1;
    [[SovereignPlayer shared] step:1];
    [[SovereignPlayer shared] sleepAtEndOfVideo];
    return [SovPlayerPanel new];
}
@end
// The largest text sizes, where the controls stack.
@interface SovPlayerPanelLargeText : NSObject @end
@implementation SovPlayerPanelLargeText
+ (UIViewController *)sovPreview {
    SovPlayerPanel *panel = (SovPlayerPanel *)[SovPlayerPanel sovPreview];
    UIView *v = panel.view;
    v.minimumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return panel;
}
@end

@implementation SovCreatorSpeedsController (SovPreview)
+ (UIViewController *)sovPreview {
    [NSUserDefaults.standardUserDefaults setObject:@{
        @"1": @{@"rate": @1.25, @"name": @"noodle.nook"}, @"2": @{@"rate": @1.5, @"name": @"longstorylen"},
        @"3": @{@"rate": @0.75, @"name": @"dance.with.mina"}} forKey:@"sov_player_speeds"];
    return [[UINavigationController alloc] initWithRootViewController:[SovCreatorSpeedsController new]];
}
@end
