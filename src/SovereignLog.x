#import "SovereignLog.h"

// Where TikTok writes its log. Checked against 48.3.0:
//   BDTrackerProtocol  +eventV3:params:                  v32@0:8@16@24
//                      +eventV3:params:isDoubleSending:  v36@0:8@16@24B32
// The first calls +[TTTrackerIMPL impl_eventV3:params:], which may stop the entry
// (Sovereign's switch, in SovereignPrivacy.x, or TikTok's own rules). What is not
// stopped arrives, from either, at
//   TTTracker          +eventV3:params:isDoubleSending:  v36@0:8@16@24B32
// the start of the part that stores and sends. All of it on one thread, one call inside
// the other, so what became of an entry is known when the first one returns.
//
// SovereignProbe.x hooks the same methods in a tester build. Each keeps its own count
// and calls on, so neither notices the other.
//
// The door is on this function's stack: it has to be closed however the call ends.
%hook BDTrackerProtocol

+ (void)eventV3:(id)name params:(id)params {
	SovLogDoor door;
	BOOL first = SovLogEnter(&door, name);
	@try {
		%orig;
	} @finally {
		if (first) SovLogLeave(&door, params);
	}
}

+ (void)eventV3:(id)name params:(id)params isDoubleSending:(BOOL)twice {
	SovLogDoor door;
	BOOL first = SovLogEnter(&door, name);
	@try {
		%orig;
	} @finally {
		if (first) SovLogLeave(&door, params);
	}
}

%end

%hook TTTracker

+ (void)eventV3:(id)name params:(id)params isDoubleSending:(BOOL)twice {
	SovLogMark(name, params, SovLogPassedOn);
	%orig;
}

%end

// What it asks its servers for.
//   TTHttpTaskChromium  -resume  v16@0:8
%hook TTHttpTaskChromium

- (void)resume {
	SovLogAsk(self);
	%orig;
}

%end

%ctor {
	%init;
	[SovereignLog install];
}
