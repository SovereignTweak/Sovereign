#import "TikTok.h"
#import "SovereignTidy.h"

// ============================================================================
// Sovereign - the creator's own caption, and no coins. Why is in SovereignTidy.h.
//
// A tap on the caption, in AWEPlayInteractionDescriptionViewManagerV2:
//   enableTitlePanelWithAwemeModel:interactionContext:   yes: openTitlePanel...
//                                                        no:  updateDescLabelIfExpand:...
// The service behind it asks TTKSearchVisualControlService, for every caption it draws
// (pannelType of the video, from the server). The same answer decides if a short caption
// gets a "more" it has no use for, and if the title of a photo post opens the sheet.
// ============================================================================

//   -enableDescriptionVisualSearchWithInteractionContext:aweme:     B32@0:8@16@24
%hook TTKSearchVisualControlService

- (BOOL)enableDescriptionVisualSearchWithInteractionContext:(id)context aweme:(id)model {
	return [SovereignTidy ownCaption] ? NO : %orig;
}

%end

// Some groups of people get the sheet on every video, with comments in it (some values of
// feed_title_panel_style), and there nobody asks the service above. An ad keeps its own.
//   -enableTitlePanelWithAwemeModel:interactionContext:                    B32@0:8@16@24
//   -shouldAppendDescriptionMoreSuffixWithAwemeModel:interactionContext:   B32@0:8@16@24
%hook TTKFeedInteractionTitlePanelService

- (BOOL)enableTitlePanelWithAwemeModel:(id)model interactionContext:(id)context {
	return [SovereignTidy ownCaptionOf:model] ? NO : %orig;
}

- (BOOL)shouldAppendDescriptionMoreSuffixWithAwemeModel:(id)model interactionContext:(id)context {
	return [SovereignTidy ownCaptionOf:model] ? NO : %orig;
}

%end


// Everything the server sends for the coin and its friends is handed out here: from the
// answer to a request, from the file it was kept in, and from a push. Nothing to hand out is
// normal, and makes one that is already there go away.
//   -handleTouchPoints:forObserver:dataSource:skipNil:   v44@0:8@16@24@32B40
%hook TTKTouchPointManager

- (void)handleTouchPoints:(id)points forObserver:(id)observer dataSource:(id)source skipNil:(BOOL)skip {
	id theirs = [SovereignTidy holdsBack:observer] ? nil : points;
	%orig(theirs, observer, source, skip);
}

%end


%ctor {
	%init;
	[SovereignTidy install];
}
