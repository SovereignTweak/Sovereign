#import "SovereignWelcome.h"

// Nothing to hook: it waits for the first video in For You.
%ctor {
	[SovereignWelcome launched];
	[SovereignWelcome install];
}
