#import "SovereignPortrait.h"

// No hooks: the journal already hears of every video. The columns have to be known
// before it opens, which is after every %ctor has run.
%ctor {
	[SovereignPortrait install];
}
