#import "TikTok.h"
#import "SovereignCrowd.h"

// ============================================================================
// Sovereign - what people say. Everything is in SovereignCrowd.m.
//
// TikTok asks for the first 20 comments of a video before anybody opens them:
//   +preloadCommentListV2:completion:    @32@0:8@16@?24
//   +requestCommentListV2:completion:    the same, when they are opened
// both with a TTKCommentListRequestModel, and answered with an AWECommentResponseModel.
// ============================================================================

extern const char *_Block_signature(id block);
extern BOOL _Block_has_signature(id block);

// Only a block that takes the answer and an error is put behind ours.
static id sovListening(id done, id request) {
	if (!done || ![SovereignCrowd on] || !_Block_has_signature(done)) return done;
	NSMethodSignature *s = [NSMethodSignature signatureWithObjCTypes:_Block_signature(done)];
	if (s.numberOfArguments != 3 || [s getArgumentTypeAtIndex:1][0] != '@' || [s getArgumentTypeAtIndex:2][0] != '@' || s.methodReturnType[0] != 'v') return done;
	void (^theirs)(id, id) = done;
	return ^(id response, id error) {
		if (response) [SovereignCrowd loaded:response for:request];
		theirs(response, error);
	};
}

%hook TTKCommentNetworkService

+ (id)preloadCommentListV2:(id)request completion:(id)done {
	id ours = sovListening(done, request);
	return %orig(request, ours);
}
+ (id)requestCommentListV2:(id)request completion:(id)done {
	id ours = sovListening(done, request);
	return %orig(request, ours);
}

%end

%ctor {
	%init;
	[SovereignCrowd install];
}
