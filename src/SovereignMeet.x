#import "SovereignMeet.h"

// Nothing to hook: it listens for videos that come up.
%ctor {
	[SovereignMeet install];
}
