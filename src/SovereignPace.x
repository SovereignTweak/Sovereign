#import "TikTok.h"
#import "SovereignPace.h"
#import "SovereignPlayer.h"

// Talking speed. SovereignPlayer knows which video plays and says so, and every change of
// speed goes through -[SovereignPlayer paceAt:], where a speed you chose wins. One hook,
// to hear about a speed that is picked in TikTok itself.
//
// Read from TikTok, checked in 48.3.0:
//   AWEVideoMetaModel.volumeInfo   JSON as text; Metrics.AEDInfo has SpeechRatio, MusicRatio, SingingRatio

// TTKMediaSpeedControlService
//   -changeSpeed:logExtraDict:  v32@0:8d16@24
//   -playbackRate               d16@0:8
// Called by TikTok's speed menus (-[TTKFeedSpeedControlViewController _setRowSelected:],
// -[TTKFeedInteractionLongPressPanelManager didSelectOptionIndex:forControlItemType:], ..)
// and by -[TTKFeedInteractionLongPressSpeedUpManager stopFastPlayBack:]. Sovereign itself
// calls the one with ignoreTrack:, so nothing here comes from us. SovereignPlaying.x has a hook on
// setPlaybackRate: of the same class, further down the same road.
%hook TTKMediaSpeedControlService

- (void)changeSpeed:(double)rate logExtraDict:(NSDictionary *)extra {
	double before = [(id<SovFeedPlayer>)self playbackRate];
	%orig;
	[[SovereignPlayer shared] menuSet:rate from:before in:self];
}

%end

%ctor {
	%init;
	[SovereignPace install];
}
