#import "SovereignAdvance.h"

// A finger on the glass: someone is watching.
//   UIApplication -sendEvent:  v24@0:8@16
%hook UIApplication

- (void)sendEvent:(UIEvent *)event {
	if (event.type == UIEventTypeTouches) {
		for (UITouch *touch in event.allTouches) {
			if (touch.phase == UITouchPhaseBegan) {
				[[SovereignAdvance shared] touched];
				break;
			}
		}
	}
	%orig;
}

%end

%ctor {
	%init;
	// SovereignMeet asks first: a six second video with a lot to read plays more than three times, too.
	[[NSUserDefaults standardUserDefaults] registerDefaults:@{@"sov_moveOn": @3}];
}
