#import "SovereignLock.h"

// Nothing to hook: iOS says when TikTok comes and goes.
%ctor {
	[SovereignLock install];
}
