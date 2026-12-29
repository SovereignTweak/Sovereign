// Private links: what goes, what stays, and that it still says the same video.
//   tests/run.sh links
#import "../src/SovereignLinks.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property id shareURL, photoAlbum; @property AWEUserModel *author;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void becomes(NSString *link, NSString *want, NSString *what) {
    NSString *got = SovCleanLink(link);
    check(got == want || [got isEqual:want], [got isEqual:want] || got == want ? what : [NSString stringWithFormat:@"%@: %@", what, got]);
}

int main(void) { @autoreleasepool {
    [SovereignManager registerDefaults];
    [SovereignLinks install];
    check([SovereignManager on:@"sov_privacy_links"], @"on unless switched off");
    check([[SovHomeCatalog rowForKey:@"sov_privacy_links"][@"title"] isEqual:@"Private links"], @"it has a row");
    BOOL placed = NO;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:@"Privacy"]) placed = [[g.rows valueForKey:@"key"] containsObject:@"sov_privacy_links"];
    check(placed, @"under Privacy");

    // The shape of the links on a phone (first 160 characters of a real one), with made-up numbers.
    NSString *video = @"https://www.tiktok.com/@noodle.nook/video/7719000000000000014";
    NSString *sent = [video stringByAppendingString:@"?_r=1&u_code=e3i2kc971dafff&preview_pb=0&sharer_language=en&_d=f5a4caja22ffff&share_item_id=7719000000000000014&source=h5_m&timestamp=1798383741&user_id=6900000000000000001&sec_user_id=MS4wLjABAAAAxyz"];
    NSString *shared = [sent stringByAppendingString:@"&tt_from=copy&utm_source=copy&utm_medium=ios&utm_campaign=client_share&share_link_id=0A1B-22&share_enter_from=homepage_hot&panel_source_v2=share_panel&link_attached=1"];
    becomes(sent, video, @"a video link as the server sends it is only the video");
    becomes(shared, video, @"and so is one that has been through the share sheet");
    becomes(video, video, @"a clean one stays the same");
    for (NSString *who in @[@"u_code", @"_d=", @"user_id", @"share_link_id", @"MS4w", @"f5a4", @"utm_"]) check(![SovCleanLink(shared) containsString:who], [@"no " stringByAppendingString:who]);

    becomes(@"https://www.tiktok.com/@noodle.nook/photo/7719000000000000014?_r=1&u_code=e3&ug_photo_idx=3&_d=f5", @"https://www.tiktok.com/@noodle.nook/photo/7719000000000000014?ug_photo_idx=3", @"which photo of a post is kept");
    becomes([video stringByAppendingString:@"?share_comment_id=77&u_code=e3&_d=f5"], [video stringByAppendingString:@"?share_comment_id=77"], @"so is which comment");
    becomes(@"https://www.tiktok.com/@noodle.nook?u_code=e3&_d=f5&_r=1", @"https://www.tiktok.com/@noodle.nook", @"a profile");
    becomes(@"https://www.tiktok.com/@noodle.nook/live?_r=1&user_id=5", @"https://www.tiktok.com/@noodle.nook/live", @"a LIVE");
    becomes(@"https://www.tiktok.com/tag/gamingmemes?_r=1&name=gamingmemes&u_code=e3&_d=f5&share_challenge_id=88", @"https://www.tiktok.com/tag/gamingmemes", @"a hashtag");
    becomes(@"https://www.tiktok.com/music/original-sound-7719000000000000015?_d=f5", @"https://www.tiktok.com/music/original-sound-7719000000000000015", @"a sound");
    becomes(@"https://www.tiktok.com/tag/麺?u_code=e3", @"https://www.tiktok.com/tag/麺", @"letters that are not Latin are left alone");
    becomes(@"HTTPS://WWW.TikTok.com/@a/video/12?U_CODE=e3#x", @"HTTPS://WWW.TikTok.com/@a/video/12", @"capitals make no difference");
    becomes(@"https://m.tiktok.com/v/12.html?u_code=e3", @"https://m.tiktok.com/v/12.html", @"the older form");

    becomes(@"https://www.tiktok.com/view/product/17?u_code=e3&chain_key=ab%3D%3D&sec_user_id=MS&region=US&utm_source=copy#top", @"https://www.tiktok.com/view/product/17?chain_key=ab%3D%3D&region=US#top", @"a page that may need the rest keeps the rest, letter for letter");
    becomes(@"https://www.tiktok.com/search?q=beef%20noodles&_t=1&_d=f5", @"https://www.tiktok.com/search?q=beef%20noodles", @"a search still searches");
    becomes(@"https://example.com/a?id=4&utm_source=copy&share_link_id=0A&sec_user_id=MS", @"https://example.com/a?id=4", @"a web page opened in TikTok");
    becomes(@"https://example.com", @"https://example.com", @"an address and nothing else");

    becomes(@"https://vm.tiktok.com/ZMabcdef/", nil, @"a short link is left as it is");
    becomes(@"https://www.tiktok.com/t/ZTabcdef/?u_code=e3", nil, @"in both forms");
    becomes(@"https://www.tiktok.com/invitefriends/x?u_code=e3", nil, @"an invitation still says who invites");
    becomes(@"https://www.tiktok.com/@invitedhome/video/7712345678901234567?u_code=e3&_d=x", @"https://www.tiktok.com/@invitedhome/video/7712345678901234567", @"but a name with the word in it is not one");
    becomes(@"https://www.tiktok.com/music/The-Invitation-7712345678901234567?u_code=e3", @"https://www.tiktok.com/music/The-Invitation-7712345678901234567", @"and neither is a song");
    becomes(@"aweme://aweme/detail/12?u_code=e3", nil, @"an address inside the app is not a web link");
    becomes(@"", nil, @"nothing"); becomes(nil, nil, @"nil"); becomes((id)@4, nil, @"a number"); becomes(@"https://", nil, @"half an address");
    becomes([video stringByAppendingString:@"?"], video, @"an empty question mark goes");
    becomes([video stringByAppendingString:@"?&&u_code"], video, @"broken ones do not break it");

    check([SovCleanURL([NSURL URLWithString:shared]).absoluteString isEqual:video], @"an NSURL");
    check(!SovCleanURL([NSURL URLWithString:@"https://vm.tiktok.com/ZM/"]) && !SovCleanURL(nil) && !SovCleanURL((id)@"x"), @"nil where TikTok should go on by itself");

    NSString *text = [NSString stringWithFormat:@"Check out noodle.nook's video! (%@). And %@ too", shared, @"https://vm.tiktok.com/ZM1/"];
    check([SovCleanText(text) isEqual:[NSString stringWithFormat:@"Check out noodle.nook's video! (%@). And https://vm.tiktok.com/ZM1/ too", video]], SovCleanText(text));
    check([SovCleanText(@"no link here?") isEqual:@"no link here?"] && !SovCleanText(nil) && [SovCleanText(@"") isEqual:@""], @"text without one is not touched");
    check([SovLinkVideo(@"https://www.tiktok.com/@noodle.nook/video/7514830000000000000?_t=1") isEqual:@"7514830000000000000"] && [SovLinkVideo(@"https://m.tiktok.com/v/7514830000000000000.html") isEqual:@"7514830000000000000"] && [SovLinkVideo(@"https://www.tiktok.com/@a/photo/7514830000000000001") isEqual:@"7514830000000000001"], @"which video a link opens");
    check(!SovLinkVideo(@"https://vm.tiktok.com/ZM1abc/") && !SovLinkVideo(@"https://nottiktok.com/@a/video/7514830000000000000") && !SovLinkVideo(@"https://evil.com/?u=https://www.tiktok.com/@a/video/7514830000000000000") && !SovLinkVideo(nil), @"and what is none");
    check([SovTikTokLinkIn(@"look at this https://vm.tiktok.com/ZM1abc/ lol") isEqual:@"https://vm.tiktok.com/ZM1abc/"] && !SovTikTokLinkIn(@"https://example.com"), @"a link in a message");
    check([SovOnlyLink(@"\u25b6\ufe0fWatch the full video now! https://vm.tiktok.com/ZM1/") isEqual:@"https://vm.tiktok.com/ZM1/"] && [SovOnlyLink(@"see https://example.com/a now") isEqual:@"see https://example.com/a now"] && !SovOnlyLink(nil), @"Copy link copies the link, and nothing TikTok adds");
    check([SovCleanText(shared) isEqual:video], @"text that is only the link, as Copy link puts it");
    NSString *two = [NSString stringWithFormat:@"%@\n%@", shared, sent];
    check([SovCleanText(two) isEqual:([NSString stringWithFormat:@"%@\n%@", video, video])], @"two in one text");

    AWEAwemeModel *m = [AWEAwemeModel new];
    check(!SovVideoLink(nil) && !SovVideoLink(m), @"no video, no link");
    m.itemID = @"7719000000000000014"; m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    check([SovVideoLink(m) isEqual:video], @"made from the name and number");
    m.photoAlbum = NSObject.new;
    check([SovVideoLink(m) containsString:@"/photo/"], @"a photo post says so");
    m.photoAlbum = nil; m.shareURL = shared;
    check([SovVideoLink(m) isEqual:video], @"or from TikTok's own, cleaned");
    m.shareURL = @"https://vm.tiktok.com/ZM1/";
    check([SovVideoLink(m) isEqual:video], @"never a short one");
    m.itemID = @"card_4990237444_1798383758";
    check(!SovVideoLink(m), @"a card is not a video");

    printf("\n%s\n", failed ? "FAILED" : "all passed");
    return failed != 0;
} }
