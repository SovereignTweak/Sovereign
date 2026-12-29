#import "SovereignShare.h"

#import "SovereignManager.h"

// Send and open has no hooks: it reads the video on screen when you ask.

// Holding Like reposts, right where a thumb rests to play faster.
//   -handleLongPressWithGestureRecognizer:model:  v32@0:8@16@24
%hook TTKLongPressLikeRepostManager
- (void)handleLongPressWithGestureRecognizer:(id)press model:(id)model {
	if ([SovereignManager on:@"sov_noHoldRepost"]) return;
	%orig;
}
%end

%ctor {
	%init;
	[SovereignShare install];
}
