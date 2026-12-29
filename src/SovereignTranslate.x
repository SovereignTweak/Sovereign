#import "TikTok.h"
#import "SovereignCore.h"
#import "SovereignTranslate.h"

// ============================================================================
// Sovereign - translate on this phone. Everything is in SovereignTranslate.m.
//
// TikTok 48.3.0 has a "Translate" under each comment, for whoever is in the right test
// (comment_auto_translation_consumer_style 3). Read from its code:
//   the row and its height ask  shouldAddTranslateLabel(:)
//   the tap, and the long press menu, ask  +shouldTranslateComment:
//   AWECommentsTranslationController draws the label only in style 3, keeps the state,
//   and asks the server in one place, _requestTranslationForBatchComments:...
// ============================================================================

//   +shouldTranslateComment:   B24@0:8@16
%hook TTKCommentModelUtil
+ (BOOL)shouldTranslateComment:(id)comment {
	BOOL theirs = %orig;
	return theirs || [SovereignTranslate offers:comment];
}
%end

//   -shouldAddTranslateLabel:  B24@0:8@16   for the height of the row
%hook TTKCommentBaseCellComponent
- (BOOL)shouldAddTranslateLabel:(id)comment {
	BOOL theirs = %orig;
	return theirs || ([SovereignTranslate draws] && [SovereignTranslate offers:comment]);
}
%end

//   -shouldAddTranslateLabel   B16@0:8      for the row itself
%hook AWECommentPanelBaseCell
- (BOOL)shouldAddTranslateLabel {
	BOOL theirs = %orig;
	return theirs || ([SovereignTranslate draws] && [SovereignTranslate offers:sovValue(self, @"commentModel")]);
}
%end

%hook AWECommentsTranslationController
//   q16@0:8
- (NSInteger)commentPanelStyle {
	NSInteger theirs = %orig;
	return [SovereignTranslate draws] ? 3 : theirs;
}
//   v56@0:8@16@24@32@40@?48    done: a list of AWEContentTranslationModel, a number, an error
- (void)_requestTranslationForBatchComments:(NSArray *)comments legacyTranslationInfo:(NSArray *)infos targetLanguageCode:(NSString *)target additionalParams:(NSDictionary *)params completion:(id)done {
	void (^rest)(NSArray *, NSArray *, id) = ^(NSArray *c, NSArray *i, id d) {
		%orig(c, i, target, params, d);
	};
	if (![SovereignTranslate answer:comments infos:infos to:target rest:rest done:done]) %orig;
}
%end

// Some accounts are in a test that takes translating comments away altogether: 1 hides the
// buttons, 2 also refuses. 0 is everybody else.
//   -commentTranslationReverse   q16@0:8
%hook ABTestCodeGen
- (NSInteger)commentTranslationReverse {
	NSInteger theirs = %orig;
	return [SovereignTranslate on] ? 0 : theirs;
}
%end

%ctor {
	%init;
	[SovereignTranslate install];
}
