// Voice commands on the pill, in the Listen sheet and in settings; headphones in settings.
//   VoiceHint  VoiceOpen  VoiceHeard  VoiceOff  VoiceHintLarge
//   VoiceSheet  VoiceSheetOn  VoiceSheetRefused  HandsSettings
#import "../src/SovereignHands.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignListen.h"
#import "../src/SovereignVoice.h"
#import "../src/Settings/SovHomeScreen.h"

@interface SilentMic : SovVoiceMic @end
@implementation SilentMic
- (void)open {}
- (void)close {}
- (void)startAgain {}
@end
@interface SovereignListen (VoicePreview)
@property (nonatomic, weak) UIViewController *feed;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
// Listening for 30 minutes with the microphone open, and `news` from it.
static void sovVoice(void (^then)(SovereignVoice *voice)) {
    [SovereignListen install];
    [[SovereignLens shared] install];
    [[SovereignLens shared] attachTo:sovRoot()];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_player_voice"];
    [SovereignHands shared].clear = ^BOOL(UIViewController *page) { return YES; };
    SovereignVoice *v = [SovereignVoice shared];
    v.mic = [SilentMic new];
    v.ask = ^(void (^done)(NSString *)) { done(nil); };
    v.speaker = ^BOOL { return YES; };
    v.active = ^BOOL { return YES; };
    v.act = ^BOOL(SovHand what, UIViewController *feed) { return YES; };
    [SovereignListen shared].feed = sovRoot();
    [[SovereignListen shared] startFor:30];
    v.mic.news(SovMicStarted, nil);
    if (then) then(v);
}
static UIViewController *sovSheet(BOOL on, NSString *problem) {
    [NSUserDefaults.standardUserDefaults setBool:on forKey:@"sov_player_voice"];
    SovereignVoice *v = [SovereignVoice shared];
    v.ask = ^(void (^done)(NSString *)) { done(problem); };
    if (problem) [v turnOn:YES then:^(NSString *p) {}];
    return [SovListenChoices sheet];
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(VoiceHint) { sovVoice(nil); return nil; } @end
SCREEN(VoiceOpen) { sovVoice(^(SovereignVoice *v) { v.clock = ^{ return NSProcessInfo.processInfo.systemUptime + 60; }; }); return nil; } @end
SCREEN(VoiceHeard) {
    sovVoice(^(SovereignVoice *v) {
        double now = NSProcessInfo.processInfo.systemUptime;
        v.clock = ^{ return now; };
        v.mic.news(SovMicWords, @"next");
        v.clock = ^{ return now + 0.5; };
        [v look];
    });
    return nil;
} @end
SCREEN(VoiceOff) { sovVoice(^(SovereignVoice *v) { v.mic.news(SovMicFailed, @"preview"); }); return nil; } @end
SCREEN(VoiceHintLarge) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
    sovVoice(nil);
    return nil;
} @end
SCREEN(VoiceSheet) { return sovSheet(NO, nil); } @end
SCREEN(VoiceSheetOn) { return sovSheet(YES, nil); } @end
SCREEN(VoiceSheetRefused) { return sovSheet(NO, @"The microphone is off for LiveContainer in iOS Settings."); } @end

extern NSString *sovSampleDay(void);
extern void sovInstallModules(void);
@interface HandsSettings : NSObject @end
@implementation HandsSettings
+ (void)sovPrepare { sovSampleDay(); sovInstallModules(); [SovereignHands install]; [SovereignListen install]; [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_player_voice"]; }
+ (UIViewController *)sovPreview {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[SovHomeScreen new]];
    nav.navigationBar.prefersLargeTitles = YES;
    [nav pushViewController:[[SovHomeGroupScreen alloc] initWithGroup:@"Playing and saving"] animated:NO];
    return nav;
}
@end
