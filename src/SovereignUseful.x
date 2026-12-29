#import "TikTok.h"
#import "SovereignUseful.h"

// ============================================================================
// Sovereign - useful comments first. Everything is in SovereignUseful.m.
//
// How a page gets into the list in 48.3.0, read from the code of
// TTKCommentListDataController:
//   the first    ... -> processWithDeduplicatedCommentArray: -> setDataList:, main thread
//   the others   loadMoreComments... -> removeDuplicatedCommentsWithArray: on its own
//                queue, then one by one in that order into the end of dataList
// and after both the whole table is loaded again.
// ============================================================================

//   -processWithDeduplicatedCommentArray:                             @24@0:8@16
//   -loadMoreCommentsWithInsertIDs:lastViewedID:scene:completion:     v48@0:8@16@24q32@?40
//   -removeDuplicatedCommentsWithArray:                               @24@0:8@16
%hook TTKCommentListDataController

- (id)processWithDeduplicatedCommentArray:(NSArray *)page {
	id theirs = %orig;
	return [SovereignUseful on] ? [SovereignUseful firstPage:theirs of:self] : theirs;
}

// Scene 4 fetches the comments TikTok hides itself.
- (void)loadMoreCommentsWithInsertIDs:(id)ids lastViewedID:(id)last scene:(NSInteger)scene completion:(id)done {
	if ([SovereignUseful on]) [SovereignUseful loadsMore:self hidden:scene == 4];
	%orig;
}

// Also asked when a comment is deleted, with that one and its replies.
- (id)removeDuplicatedCommentsWithArray:(NSArray *)page {
	id theirs = %orig;
	return [SovereignUseful on] ? [SovereignUseful nextPage:theirs of:self] : theirs;
}

%end


// The delegate of the table. One section is one comment, row 0 the comment itself.
//   -tableView:heightForRowAtIndexPath:             d32@0:8@16@24
//   -tableView:willDisplayCell:forRowAtIndexPath:   v40@0:8@16@24@32
%hook TTKCommentListControllerComponent

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
	CGFloat theirs = %orig;
	return [SovereignUseful height:theirs at:path of:self];
}

- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
	%orig;
	[SovereignUseful shows:cell at:path of:self];
}

%end


//   -layoutSubviews  v16@0:8
%hook AWECommentListHeaderView

- (void)layoutSubviews {
	%orig;
	[SovereignUseful laidOut:(UIView *)self];
}

%end


%ctor {
	%init;
	[SovereignUseful install];
}
