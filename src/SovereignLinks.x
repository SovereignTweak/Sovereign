#import "TikTok.h"
#import "SovereignLinks.h"
#import "SovereignManager.h"

// ============================================================================
// Sovereign - private links. Checked against 48.3.0 in the binary.
//
// One place is enough for short links: whatever asks for one (the share sheet and its
// early request, QR codes, LIVE, sounds, comments, products, web pages, iOS's own
// "share this") ends in this one method, which posts the long link with you in it to
// /tiktok/share/link/shorten/v1/. The long link, cleaned, is answered instead, so there
// is no request at all.
//
// It does not cover links that go out without being shortened. Those are read from
// two objects, whichever button was used: BTDShareModel for other apps, AWEShareLinkModel
// for the clipboard. AWEAwemeModel is left alone: TikTok adds you again on the way.
// ============================================================================

//   +shortenURL:platform:scene:extraParams:completion:  v56@0:8@16@24Q32@40@?48
//   the block  v32@?0@"NSURL"8@16@"NSError"24
// Its answer with no error counts as a good one: TikTok only refuses a long link
// (its flag forbid_share_long_url) when the request failed.
%hook TTKShareShortURLHelper

+ (void)shortenURL:(NSURL *)url platform:(NSString *)platform scene:(NSUInteger)scene extraParams:(NSDictionary *)extra completion:(void (^)(NSURL *, id, NSError *))done {
	NSURL *clean = done && [SovereignManager on:@"sov_privacy_links"] ? SovCleanURL(url) : nil;
	if (!clean) {
		%orig;
		return;
	}
	void (^answer)(NSURL *, id, NSError *) = [done copy];
	dispatch_async(dispatch_get_main_queue(), ^{ answer(clean, nil, nil); });
}

%end

//   -setShareURL:  v24@0:8@16, given an NSString
%hook BTDShareModel

- (void)setShareURL:(id)link {
	id clean = [SovereignManager on:@"sov_privacy_links"] && [link isKindOfClass:[NSString class]] ? SovCleanLink(link) : nil;
	id use = clean ?: link;
	%orig(use);
}

%end

//   -setTextForCopy:  v24@0:8@16
%hook AWEShareLinkModel

- (void)setTextForCopy:(NSString *)text {
	NSString *use = [SovereignManager on:@"sov_privacy_links"] ? SovOnlyLink(text) : text;
	%orig(use);
}

%end

%ctor {
	%init;
	[SovereignLinks install];
}
