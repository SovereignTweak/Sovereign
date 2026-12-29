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
	[[NSUserDefaults standardUserDefaults] registerDefaults:@{@"sov_moveOn": @3}];
}
