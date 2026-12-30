#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignSoft.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Every engine gets the softener once, when it is new. The player calls the four functions with
// what they expect, or not at all: the type of the structure has to be the one it was in 48.3.0.
//   TTVideoEngine -setAudioProcessor:  v24@0:8^{EngineAudioWrapper=^?^?^?^?^v}16
static void sovAttach(id engine) {
	static char kDone;
	if (!engine || !SovSoftWanted() || objc_getAssociatedObject(engine, &kDone)) return;
	SEL door = NSSelectorFromString(@"setAudioProcessor:");
	NSMethodSignature *how = [engine respondsToSelector:door] ? [engine methodSignatureForSelector:door] : nil;
	if (how.numberOfArguments != 3 || strcmp([how getArgumentTypeAtIndex:2], "^{EngineAudioWrapper=^?^?^?^?^v}")) return;
	SovAudioWrapper *w = SovSoftWrapper();
	if (!w) return;
	objc_setAssociatedObject(engine, &kDone, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	((void (*)(id, SEL, SovAudioWrapper *))objc_msgSend)(engine, door, w);
}

// The player of 48.3.0. This is where it gives a new engine its options.
//   TikTokMediaPlayerV2 -playbackCore:didCreateEngine:  v32@0:8@16@24
%hook TikTokMediaPlayerV2

- (void)playbackCore:(id)core didCreateEngine:(id)engine {
	%orig;
	sovAttach(engine);
}

%end

// The one before it, which some phones still get. TikTok's own measuring of the sound goes in here.
//   TTKMediaAudioMetricsComponent -didRecreatePlayer  v16@0:8
%hook TTKMediaAudioMetricsComponent

- (void)didRecreatePlayer {
	%orig;
	sovAttach(sovValue(sovValue(sovValue(self, @"playControlService"), @"playerController"), @"engine"));
}

%end

%ctor {
	%init;
}
