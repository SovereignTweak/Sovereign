#import "SovereignCopies.h"

// No hooks. The feed filter asks from SovereignFeed.m, the rest hangs on events.
%ctor {
	[SovereignCopies install];
}
