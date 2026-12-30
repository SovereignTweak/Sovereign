#import "SovereignSave.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignStory.h"
#import "SovereignFiles.h"
#import "SovereignHUD.h"

static const NSInteger kButton = 998;

static UIViewController *sovTop(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *vc = w.isKeyWindow ? w.rootViewController : nil;
            while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
            if (vc) return vc;
        }
    }
    return nil;
}

static void sovSay(NSString *text) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:text message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [sovTop() presentViewController:a animated:YES completion:nil];
}

#pragma mark - One download

// Fetches, says how far it is, and puts the result in Photos or the share sheet.
// then: gets the files instead; nil means that it failed.
static void sovSave(NSArray<NSURL *> *addresses, NSString *extension, NSString *name, void (^then)(NSArray<NSURL *> *)) {
    UIView *in = sovTop().view;
    SovHUD *hud = in ? [SovHUD in:in text:then ? @"Downloading the video" : @"Saving"] : nil;
    __weak SovHUD *weak = hud;
    hud.onTap = ^{                                      // nobody has to wait for it
        weak.text = then ? @"Your message opens when the video is ready" : @"Saving in the background";
        weak.detail = nil; weak.part = -1;
        [weak goAfter:0.8];
    };
    void (^failed)(NSString *) = ^(NSString *why) {
        SovHUD *h = weak.superview ? weak : in ? [SovHUD in:in text:nil] : nil;
        h.text = why; h.detail = nil; h.part = -1;
        [h goAfter:1.8];
    };
    [SovDownload get:addresses extension:extension part:^(double part) { weak.part = part; } done:^(NSArray<NSURL *> *files) {
        files = files.count ? [SovereignSave name:files as:name] : nil;
        if (then) { files ? [weak goAfter:0] : failed(@"Couldn\u2019t download the video"); then(files); return; }
        if (!files) { failed(@"Couldn\u2019t save"); return; }
        // Photos takes no sound.
        if ([SovereignManager on:@"sov_saveToShare"] || [@[@"mp3", @"m4a"] containsObject:extension]) {
            [weak goAfter:0];
            [SovereignFiles share:files from:sovTop()];
            return;
        }
        [SovereignFiles keep:files then:^(NSString *problem) { problem ? failed(problem) : [weak goAfter:0]; }];
    }];
}

#pragma mark - The menu

@implementation SovereignSave

// In Files and in the share sheet it says whose it is and from when, not 36 random letters.
+ (NSString *)nameFor:(id)model {
    NSString *by = sovString(sovValue(model, @"author"), @"customID") ?: sovString(sovValue(model, @"author"), @"nickname");
    double at = sovInteger(model, @"createTime");
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"yyyy-MM-dd";
    NSString *name = [@[by ? [@"@" stringByAppendingString:by] : @"TikTok", at > 0 ? [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:at]] : @""] componentsJoinedByString:@" "];
    name = [[name componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\\\n"]] componentsJoinedByString:@"-"];
    return [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}
+ (NSArray<NSURL *> *)name:(NSArray<NSURL *> *)files as:(NSString *)name {
    if (!name.length) return files;
    NSMutableArray *out = [NSMutableArray array];
    for (NSURL *f in files) {
        NSURL *to = nil;
        for (NSUInteger n = files.count > 1 ? out.count + 1 : 0; !to || [to checkResourceIsReachableAndReturnError:nil]; n++)
            to = [f.URLByDeletingLastPathComponent URLByAppendingPathComponent:[NSString stringWithFormat:@"%@%@.%@", name, n ? [NSString stringWithFormat:@" %lu", (unsigned long)n + (files.count > 1 ? 0 : 1)] : @"", f.pathExtension]];
        [out addObject:[NSFileManager.defaultManager moveItemAtURL:f toURL:to error:nil] ? to : f];
    }
    return out;
}

+ (NSURL *)bestURL:(id)urlModel {
    id list = sovValue(urlModel, @"originURLList");
    if (![list isKindOfClass:[NSArray class]]) return nil;
    NSString *best = nil;
    for (id u in (NSArray *)list) {
        if (![u isKindOfClass:[NSString class]]) continue;
        for (NSString *mark in @[@"video_mp4", @".jpeg", @".mp3"]) if ([u containsString:mark]) best = u;
    }
    if (!best && [[(NSArray *)list firstObject] isKindOfClass:[NSString class]]) best = [(NSArray *)list firstObject];
    return best ? [NSURL URLWithString:best] : nil;
}

static UIAction *item(NSString *title, NSString *symbol, void (^act)(void)) {
    return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *a) { act(); }];
}

static void sovFetch(NSArray<NSURL *> *urls, NSString *extension, NSString *name, NSString *otherwise) {
    if (urls.count) sovSave(urls, extension, name, nil); else sovSay(otherwise);
}
static void sovCopy(NSString *text, NSString *otherwise) {
    if (text.length) UIPasteboard.generalPasteboard.string = text; else sovSay(otherwise);
}

+ (NSArray<UIMenuElement *> *)menuFor:(id)model {
    if (!model) return @[];
    NSArray *(^one)(NSURL *) = ^(NSURL *url) { return url ? @[url] : @[]; };
    NSURL *video = [self bestURL:sovValue(sovValue(model, @"video"), @"playURL")];
    NSURL *sound = [self bestURL:sovValue(sovValue(model, @"music"), @"playURL")];
    id album = sovValue(sovValue(model, @"photoAlbum"), @"photos");
    NSMutableArray<NSURL *> *photos = [NSMutableArray array];
    if ([album isKindOfClass:[NSArray class]]) for (id p in (NSArray *)album) [photos addObjectsFromArray:one([self bestURL:sovValue(p, @"originPhotoURL")])];
    NSString *itemID = sovString(model, @"itemID"), *caption = sovString(model, @"descriptionString"), *name = [self nameFor:model];

    NSMutableArray *save = [NSMutableArray array], *copy = [NSMutableArray array];
    if (photos.count) {
        NSString *address = photos[0].absoluteString, *kind = [address containsString:@".png"] ? @"png" : [address containsString:@".heic"] ? @"heic" : @"jpeg";
        [save addObject:item(photos.count == 1 ? @"Save photo" : @"Save all photos", @"photo.on.rectangle", ^{ sovFetch(photos, kind, name, nil); })];
        if (photos.count > 1) {
            NSMutableArray *each = [NSMutableArray array];
            for (NSURL *url in photos) {
                [each addObject:item([NSString stringWithFormat:@"Photo %lu", (unsigned long)each.count + 1], @"photo", ^{ sovFetch(@[url], kind, name, nil); })];
            }
            [save addObject:[UIMenu menuWithTitle:@"Save one photo" image:[UIImage systemImageNamed:@"photo"] identifier:nil options:0 children:each]];
        }
    } else {
        [save addObject:item(@"Save video", @"film", ^{ sovFetch(one(video), @"mp4", name, @"Couldn\u2019t save this video."); })];
        // One of three things in Sovereign that ask someone other than TikTok (with SovereignWeather and SovereignNews): tikwm.com
        // is told the video's number.
        NSURL *better = sovIsVideo(model) ? [NSURL URLWithString:[NSString stringWithFormat:@"https://tikwm.com/video/media/hdplay/%@.mp4", itemID]] : nil;
        UIAction *hd = item(@"Save in HD", @"film.stack", ^{ sovFetch(one(better), @"mp4", name, @"Couldn\u2019t save this video."); });
        hd.subtitle = @"Downloads through tikwm.com";
        if (!sovBool(model, @"isStory")) [save addObject:hd];     // a story is often for friends, and tikwm is not one
        [copy addObject:item(@"Copy video link", @"link", ^{ sovCopy(video.absoluteString, @"Couldn\u2019t copy the link."); })];
    }
    [save addObject:item(@"Save sound", @"music.note", ^{
        sovFetch(one(sound), [sound.absoluteString containsString:@".mp3"] ? @"mp3" : @"m4a", name, @"This video has no sound to save.");
    })];
    [copy addObject:item(@"Copy sound link", @"link", ^{ sovCopy(sound.absoluteString, @"Couldn\u2019t copy the link."); })];
    [copy addObject:item(@"Copy caption", @"text.quote", ^{ sovCopy(caption, @"This video has no caption."); })];
    return @[[UIMenu menuWithTitle:@"Save" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:save],
             [UIMenu menuWithTitle:@"Copy" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:copy]];
}

+ (void)fetch:(NSURL *)url extension:(NSString *)extension then:(void (^)(NSURL *))done {
    if (url) sovSave(@[url], extension, nil, ^(NSArray<NSURL *> *files) { done(files.firstObject); });
    else done(nil);
}
+ (UIViewController *)top { return sovTop(); }

+ (UIButton *)buttonIn:(UIView *)view {
    for (UIView *s in view.subviews) if (s.tag == kButton && [s isKindOfClass:UIButton.class]) return (UIButton *)s;
    return nil;
}
static void sovButtons(UIView *v, UIView *page, UIView *ours, NSMutableArray<NSValue *> *found) {
    for (UIView *s in v.subviews) {
        if (s == ours || s.hidden || s.alpha < 0.05) continue;
        BOOL taps = [s isKindOfClass:UIControl.class] || (s.accessibilityTraits & UIAccessibilityTraitButton);
        for (UIGestureRecognizer *g in taps ? @[] : s.gestureRecognizers) taps |= [g isKindOfClass:UITapGestureRecognizer.class];
        CGRect r = [s convertRect:s.bounds toView:page];
        // The page itself takes taps too, to go to the next story. That is not a button.
        if (taps && r.size.width > 0 && r.size.width <= 160 && r.size.height <= 100) [found addObject:[NSValue valueWithCGRect:r]];
        sovButtons(s, page, ours, found);
    }
}
+ (NSArray<NSValue *> *)buttonsOn:(UIView *)page but:(UIView *)ours {
    NSMutableArray *found = [NSMutableArray array];
    if (page) sovButtons(page, page, ours, found);
    return found;
}
+ (void)addButtonTo:(UIView *)cell {
    __weak UIView *weakCell = cell;
    if ([cell viewWithTag:kButton]) return;
    [self addButtonTo:cell model:^id { return [SovereignStory storyIn:sovValue(sovValue(weakCell, @"viewController"), @"model")]; }];
}
+ (void)addButtonTo:(UIView *)cell model:(id (^)(void))model {
    if ([self buttonIn:cell]) return;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = kButton;
    b.tintColor = UIColor.whiteColor;
    b.accessibilityLabel = @"Save";
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setImage:[UIImage systemImageNamed:@"arrow.down"] forState:UIControlStateNormal];
    b.showsMenuAsPrimaryAction = YES;
    b.menu = [UIMenu menuWithChildren:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) {
        done([SovereignSave menuFor:model()]);
    }]]];
    [cell addSubview:b];
    [NSLayoutConstraint activateConstraints:@[
        [b.topAnchor constraintEqualToAnchor:cell.safeAreaLayoutGuide.topAnchor constant:90],
        [b.trailingAnchor constraintEqualToAnchor:cell.safeAreaLayoutGuide.trailingAnchor constant:-10],
        [b.widthAnchor constraintEqualToConstant:30], [b.heightAnchor constraintEqualToConstant:30],
    ]];
}
@end
