#import "SovereignExperiments.h"

// No hooks: TikTok keeps what its server sent in one place, and Sovereign only reads it.
%ctor {
	[SovereignExperiments install];
}
