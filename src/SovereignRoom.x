// The comments make the video small themselves and put it at the top. The room makes way.
#import "TikTok.h"
#import "SovereignRoom.h"

// Every way of opening or closing a comment panel ends here, as in SovereignLens.x.
//   -setIsShowing:  v20@0:8B16
%hook TTKCommentPopControlComponent
- (void)setIsShowing:(BOOL)showing {
    %orig;
    [SovereignRoom commentsShowing:showing];
}
%end

%ctor { %init; }
