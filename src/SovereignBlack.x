#import "TikTok.h"
#import "SovereignBlack.h"

// ============================================================================
// Sovereign - pure black. Why and how is in SovereignBlack.h.
//
// Every way to a color of TikTok's design system ends in the first of these:
//   -[UIView tux_colorName:], +[UIColor tux_colorName:theme:]
// The second is the table from before that, which has names of its own.
// ============================================================================

//   +tux_colorName:theme:p3:     @36@0:8@16@?24B32
%hook UIColor

+ (id)tux_colorName:(id)name theme:(id)theme p3:(BOOL)p3 {
	UIColor *theirs = %orig;
	return [SovereignBlack color:theirs named:name];
}

%end

//   +colorNamed:                 @24@0:8@16
%hook AWEUIColor

+ (id)colorNamed:(id)name {
	UIColor *theirs = %orig;
	return [SovereignBlack color:theirs named:name];
}

%end


%ctor {
	%init;
	[SovereignBlack install];
}
