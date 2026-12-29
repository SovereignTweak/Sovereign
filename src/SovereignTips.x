#import "SovereignTips.h"

// Nothing to hook: it listens for videos that come up.
%ctor {
	[SovereignTips install];
}
