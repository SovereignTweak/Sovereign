#import "TikTok.h"
#import "SovereignHands.h"

// Everything is in SovereignHands.m. TTKAudioPanelService is TikTok's side of the lock
// screen; its methods are the targets it gives iOS, called on the main thread.
//   -handleNextTrackCommand                        q16@0:8   an MPRemoteCommandHandlerStatus
//   -handlePreviousTrackCommand                    q16@0:8
//   -handlePauseCommand, -handlePlayCommand, -handleTogglePlayPauseCommand   q16@0:8
//   -setupCommandCenterInfoWithItem:isFromBegin:   v28@0:8@16B24   each time a video starts
%hook TTKAudioPanelService

- (NSInteger)handleNextTrackCommand {
	if ([[SovereignHands shared] pressed:1 from:self]) return 0;     // success
	return %orig;
}

- (NSInteger)handlePreviousTrackCommand {
	if ([[SovereignHands shared] pressed:-1 from:self]) return 0;
	return %orig;
}

- (NSInteger)handlePauseCommand {
	if ([[SovereignHands shared] wants:0 from:self]) return 0;
	return %orig;
}
- (NSInteger)handlePlayCommand {
	if ([[SovereignHands shared] wants:1 from:self]) return 0;
	return %orig;
}
- (NSInteger)handleTogglePlayPauseCommand {
	if ([[SovereignHands shared] wants:-1 from:self]) return 0;
	return %orig;
}

- (void)setupCommandCenterInfoWithItem:(id)item isFromBegin:(BOOL)begin {
	%orig;
	[[SovereignHands shared] dressLockScreen:self];
}

%end

//   -_onScrollDidEnd  v16@0:8   after a finger, an animation and "next video" alike
%hook TTKFeedTableViewService
- (void)_onScrollDidEnd {
	[[SovereignHands shared] scrollEnded:self];
	%orig;
}
%end

%ctor {
	%init;
	[SovereignHands install];
}
