#import "TikTok.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - Comments & interactions (Pillar 8)
//
// REWRITTEN 2026-08-23 against TikTok 45.9.0's real ObjC metadata. The original
// class guesses (TTKCommentFilterKeywords, AWECommentRethinkAlertManager's
// canShowRethinkAlert) did not exist and never bound.
// ============================================================================


// --- Vanity-count blackout ---------------------------------------------------
// TTKCommentCountFormatter is a class-method formatter, not an instance one.
//   +localizeCount:isCompact:        @28@0:8q16B24
//   +localizeCompactFormat:          @24@0:8q16
//   +formatNumberByCurrentLocale:    @24@0:8q16
%hook TTKCommentCountFormatter

+ (id)localizeCount:(NSInteger)count isCompact:(BOOL)compact {
	if ([SovereignManager on:@"sov_vanityCountBlackout"]) {
		return @"";
	}
	return %orig;
}

+ (id)localizeCompactFormat:(NSInteger)count {
	if ([SovereignManager on:@"sov_vanityCountBlackout"]) {
		return @"";
	}
	return %orig;
}

+ (id)formatNumberByCurrentLocale:(NSInteger)count {
	if ([SovereignManager on:@"sov_vanityCountBlackout"]) {
		return @"";
	}
	return %orig;
}

%end


// --- Comment-ad excision -----------------------------------------------------
// Data-layer insertion is killed in SovereignExtra.x; this collapses the cell as
// a belt-and-braces UI excision.
%hook AWECommerceCommentAdsCell

- (void)layoutSubviews {
	%orig;
	if ([SovereignManager on:@"sov_commentAdExcision"]) {
		UIView *cell = (UIView *)self;
		cell.hidden = YES;
		cell.alpha = 0.0;
		cell.userInteractionEnabled = NO;
	}
}

%end


// --- Comment "rethink"/"reconsider" nag --------------------------------------
// The gate lives on the post component, not on the alert manager.
//   TTKCommentPostComponent -canShowRethinkAlert  B16@0:8
%hook TTKCommentPostComponent

- (BOOL)canShowRethinkAlert {
	if ([SovereignManager on:@"sov_rethinkNagRemoval"]) {
		return NO;
	}
	return %orig;
}

%end


// --- Force TikTok's own comment keyword filter on ----------------------------
// Applies whatever filtered-keyword list you set in TikTok's privacy settings.
//   TTKPNSPrivacyUtils +enableCommentFilter  B16@0:8
%hook TTKPNSPrivacyUtils

+ (BOOL)enableCommentFilter {
	if ([SovereignManager on:@"sov_commentKeywordMute"]) {
		return YES;
	}
	return %orig;
}

%end


%ctor {
	%init;
	NSArray<NSString *> *targets = @[
		@"TTKCommentCountFormatter",
		@"AWECommerceCommentAdsCell",
		@"TTKCommentPostComponent",
		@"TTKPNSPrivacyUtils",
	];
	for (NSString *cls in targets) {
		if (!NSClassFromString(cls)) {
			NSLog(@"[Sovereign] missing: %@", cls);
		}
	}
}
