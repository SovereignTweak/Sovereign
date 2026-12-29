#import "TikTok.h"
#import "SovereignBackground.h"

// A video in its small window goes on in other apps: that is what the window is for.
//   AVPictureInPictureController -initWithContentSource:  @24@0:8@16   -initWithPlayerLayer:  @24@0:8@16
%hook AVPictureInPictureController

- (id)initWithContentSource:(id)source {
	id me = %orig;
	[[SovereignBackground shared] madePictureInPicture:me];
	return me;
}

- (id)initWithPlayerLayer:(id)layer {
	id me = %orig;
	[[SovereignBackground shared] madePictureInPicture:me];
	return me;
}

%end

%ctor {
	%init;
	[SovereignBackground install];
}
