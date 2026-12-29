#import "SovereignLinks.h"
#import "SovereignJournal.h"
#import "SovereignManager.h"
#import "SovereignCore.h"

static NSString *const kLinks = @"sov_privacy_links";

@implementation SovereignLinks
+ (void)openCopiedFrom:(UIViewController *)from {
    UIPasteboard *board = UIPasteboard.generalPasteboard;
    NSString *link = SovTikTokLinkIn(board.string ?: board.URL.absoluteString);
    void (^say)(NSString *) = ^(NSString *text) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:text message:nil preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [from presentViewController:a animated:YES completion:nil];
    };
    if (!link) { say(@"What you copied isn\u2019t a TikTok link."); return; }
    void (^go)(NSString *) = ^(NSString *item) {
        SovJournalEntry *e = [SovJournalEntry new];
        e.item = item;
        [SovJournalKeeper open:e from:from];
    };
    NSString *item = SovLinkVideo(link);
    if (item) { go(item); return; }
    // A short link says nothing by itself. Asked where it leads, as a browser would, without cookies.
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:link] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
    r.HTTPMethod = @"HEAD";
    [[[NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration] dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *answer, NSError *e) {
        NSString *found = SovLinkVideo(answer.URL.absoluteString);
        dispatch_async(dispatch_get_main_queue(), ^{ if (found) go(found); else say(e ? @"Couldn\u2019t reach TikTok." : @"That link doesn\u2019t go to a video."); });
    }] resume];
}

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kLinks: @YES}];
    // iOS only gives tiktok.com links to the TikTok from the App Store. What was copied opens here.
    // Whether there is a link can be asked without reading it, so nobody is told that we looked.
    static BOOL has;
    void (^look)(NSNotification *) = ^(NSNotification *n) {
        [UIPasteboard.generalPasteboard detectPatternsForPatterns:[NSSet setWithObject:UIPasteboardDetectionPatternProbableWebURL] completionHandler:^(NSSet *found, NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{ has = found.count > 0; });
        }];
    };
    for (NSString *n in @[UIApplicationDidBecomeActiveNotification, UIPasteboardChangedNotification]) [[NSNotificationCenter defaultCenter] addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:look];
    [SovereignHub addAction:@"Open copied link" symbol:@"link" order:43 visible:^BOOL { return has && ![SovereignManager on:@"sov_pasteboardBlock"]; }
                    handler:^(id model, UIViewController *from) { [self openCopiedFrom:from]; }];
    [SovereignRegistry addSection:@"Links you share" rows:@[
        @{@"key": kLinks, @"title": @"Private links",
          @"detail": @"Links you copy or share open the same video, without your account or phone in them. They\u2019re longer than TikTok\u2019s short links. TikTok\u2019s QR codes may work differently."},
    ]];
}
@end

#pragma mark - What to take off

typedef NS_ENUM(NSInteger, SovLinkKind) {
    SovLinkOther,     // a page that may need what comes after the question mark
    SovLinkContent,   // the path alone says what opens
    SovLinkKeep,      // not ours to change
};

static SovLinkKind sovKindOfLink(NSString *host, NSString *path) {
    if (![host isEqual:@"tiktok.com"] && ![host hasSuffix:@".tiktok.com"]) return SovLinkOther;
    NSMutableArray<NSString *> *parts = [[path.lowercaseString componentsSeparatedByString:@"/"] mutableCopy];
    [parts removeObject:@""];
    NSString *first = parts.firstObject ?: @"";
    // A short link has nothing in it; what it stands for is kept by TikTok.
    if ([@[@"vm.tiktok.com", @"vt.tiktok.com"] containsObject:host] || [first isEqual:@"t"]) return SovLinkKeep;
    if ([first hasPrefix:@"@"]) return SovLinkContent;     // a profile, or a video, photo, LIVE or list of theirs
    NSArray *kinds = @[@"video", @"v", @"photo", @"tag", @"music", @"sticker", @"effect", @"place", @"question", @"discover", @"playlist"];
    if (parts.count > 1 && [kinds containsObject:first]) return SovLinkContent;
    // After those: a name or a song can have the word in it.
    // An invitation has to say who invites.
    if ([path rangeOfString:@"invit|referr?al" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].length) return SovLinkKeep;
    return SovLinkOther;
}

// On a link that opens by its path: which comment, which photo of a post, and whose story.
static BOOL sovSaysWhere(NSString *name) {
    return [name containsString:@"comment"] || [@[@"cid", @"ug_photo_idx", @"story_uid"] containsObject:name];
}

// Names TikTok puts on links, from -[..prepareURLForContext:channel:completion:],
// +webViewShareURLByAddingUserInfoToURL:shareType:, the QR code screen and the links its
// servers send. The first two lines are you, the rest is how and when you shared.
static BOOL sovSaysWho(NSString *name) {
    static NSSet *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = [NSSet setWithArray:@[
        @"u_code", @"_d", @"user_id", @"sec_user_id", @"sec_uid", @"uid", @"iid", @"install_id", @"device_id", @"did", @"share_iid",
        @"share_link_id", @"sharer_language", @"item_author_type", @"checksum", @"enable_checksum", @"checksum_invitation_scene",
        @"tt_from", @"social_share_type", @"share_app_id", @"share_enter_from", @"enter_from", @"panel_source_v2", @"ug_btm", @"timestamp",
        @"_t", @"link_attached", @"is_screenshot", @"is_downloaded_share_window", @"is_downloaded_share_window_photo_mode"]]; });
    return [names containsObject:name] || [name hasPrefix:@"utm_"] || [name hasPrefix:@"sp_"];
}

#pragma mark - Cleaning

// Works on the text itself: what stays is left exactly as it was written.
NSString *SovCleanLink(NSString *link) {
    if (![link isKindOfClass:[NSString class]]) return nil;
    NSRange scheme = [link rangeOfString:@"^https?://" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch];
    if (!scheme.length) return nil;
    NSUInteger end = link.length, hash = [link rangeOfString:@"#"].location, ask = [link rangeOfString:@"?"].location;
    if (hash == NSNotFound) hash = end;
    if (ask == NSNotFound || ask > hash) ask = hash;
    NSString *base = [link substringToIndex:ask], *rest = [base substringFromIndex:NSMaxRange(scheme)];
    NSUInteger slash = [rest rangeOfString:@"/"].location;
    NSString *host = (slash == NSNotFound ? rest : [rest substringToIndex:slash]).lowercaseString;
    NSString *path = slash == NSNotFound ? @"" : [rest substringFromIndex:slash];
    host = [host componentsSeparatedByString:@":"].firstObject;
    SovLinkKind kind = host.length ? sovKindOfLink(host, path) : SovLinkKeep;
    if (kind == SovLinkKeep) return nil;

    NSArray<NSString *> *all = ask < hash ? [[link substringWithRange:NSMakeRange(ask + 1, hash - ask - 1)] componentsSeparatedByString:@"&"] : @[];
    NSString *(^nameOf)(NSString *) = ^(NSString *part) {
        NSString *name = [part componentsSeparatedByString:@"="].firstObject;
        return (name.stringByRemovingPercentEncoding ?: name).lowercaseString;
    };
    NSMutableArray *kept = [NSMutableArray array];
    for (NSString *part in all) {
        NSString *name = nameOf(part);
        if (kind == SovLinkContent ? sovSaysWhere(name) : name.length && !sovSaysWho(name)) [kept addObject:part];
    }
    NSString *clean = kept.count ? [NSString stringWithFormat:@"%@?%@", base, [kept componentsJoinedByString:@"&"]] : base;
    return kind == SovLinkContent ? clean : [clean stringByAppendingString:[link substringFromIndex:hash]];
}

NSURL *SovCleanURL(NSURL *url) {
    if (![url isKindOfClass:[NSURL class]]) return nil;
    NSString *clean = SovCleanLink(url.absoluteString);
    return clean ? [NSURL URLWithString:clean] : nil;
}

// "▶️Watch the full video now! https://..." is not what somebody meant to copy.
NSString *SovOnlyLink(NSString *text) {
    NSString *clean = SovCleanText(text);
    if (![clean isKindOfClass:[NSString class]]) return clean;
    NSDataDetector *find = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
    NSArray<NSTextCheckingResult *> *links = [find matchesInString:clean options:0 range:NSMakeRange(0, clean.length)];
    NSString *host = links.count == 1 ? links[0].URL.host.lowercaseString : nil;
    return [host isEqual:@"tiktok.com"] || [host hasSuffix:@".tiktok.com"] ? [clean substringWithRange:links[0].range] : clean;
}

NSString *SovCleanText(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return text;
    static NSRegularExpression *links;
    static dispatch_once_t once;
    // A full stop or bracket after a link belongs to the sentence.
    dispatch_once(&once, ^{ links = [NSRegularExpression regularExpressionWithPattern:@"https?://[^\\s<>\"]*[^\\s<>\".,;:!?)\\]']" options:NSRegularExpressionCaseInsensitive error:nil]; });
    NSMutableString *out = [text mutableCopy];
    for (NSTextCheckingResult *r in [links matchesInString:text options:0 range:NSMakeRange(0, text.length)].reverseObjectEnumerator) {
        NSString *clean = SovCleanLink([text substringWithRange:r.range]);
        if (clean) [out replaceCharactersInRange:r.range withString:clean];
    }
    return [out copy];
}

static NSString *sovFirst(NSString *pattern, NSString *text, NSUInteger group) {
    if (![text isKindOfClass:[NSString class]]) return nil;
    NSTextCheckingResult *r = [[NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil] firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    return r && [r rangeAtIndex:group].location != NSNotFound ? [text substringWithRange:[r rangeAtIndex:group]] : nil;
}
NSString *SovLinkVideo(NSString *link) { return sovFirst(@"^https?://(?:[a-z0-9-]+\\.)*tiktok\\.com/(?:[^?#]*/)?(?:video|photo|v)/(\\d{15,20})", link, 1); }
NSString *SovTikTokLinkIn(NSString *text) { return sovFirst(@"https?://(?:[a-z0-9-]+\\.)*tiktok\\.com/[^\\s<>\"]+", text, 0); }

NSString *SovVideoLink(id aweme) {
    if (!sovIsVideo(aweme)) return nil;
    NSString *item = sovString(aweme, @"itemID"), *clean = SovCleanLink(sovString(aweme, @"shareURL"));
    if ([clean containsString:item]) return clean;      // knows a photo post from a video
    NSString *handle = sovString(sovValue(aweme, @"author"), @"customID");
    return [NSString stringWithFormat:@"https://www.tiktok.com/@%@/%@/%@", handle ?: @"", sovValue(aweme, @"photoAlbum") ? @"photo" : @"video", item];
}
