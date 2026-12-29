#import "TikTok.h"
#import "SovereignInspector.h"
#import "SovereignManager.h"
#import "SovereignCore.h"
#import "SovereignRecorder.h"

// ============================================================================
// Sovereign - surface inspector wiring.
//
// With "Surface inspector" on, a TWO-FINGER long press anywhere snapshots the
// view hierarchy under your fingers, names the class of everything on screen and
// the responder chain that owns it, and copies the log to the clipboard. That is
// how an unidentified surface gets identified instead of guessed at.
// ============================================================================

%hook UIWindow

- (void)makeKeyAndVisible {
	%orig;
	[SovereignInspector installGestureOnWindow:self];
}

%end


// ============================================================================
// Feed recorder. The For You hooks in SovereignAdShield.x already see every page,
// so they report to it directly; these cover the other feeds, record only, and
// change nothing.
//   -_refreshDataSourceWithArray:cleanRefresh:requestId:  @36@0:8@16B24@28
//   -_loadmoreDataSourceWithArray:requestId:              @32@0:8@16@24
// ============================================================================
%hook TTKFeedBaseDataController

- (id)_refreshDataSourceWithArray:(id)list cleanRefresh:(BOOL)clean requestId:(id)requestId {
	[[SovereignRecorder shared] noteList:list where:[NSStringFromClass([(id)self class]) stringByAppendingString:@" refresh"]];
	return %orig;
}

- (id)_loadmoreDataSourceWithArray:(id)list requestId:(id)requestId {
	[[SovereignRecorder shared] noteList:list where:[NSStringFromClass([(id)self class]) stringByAppendingString:@" load more"]];
	return %orig;
}

%end

%ctor {
	%init;
	dispatch_async(dispatch_get_main_queue(), ^{
		[[SovereignRecorder shared] start];
	});
	[SovereignRecorder install];
}
