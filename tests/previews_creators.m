// The next part, my people and what they sent, on the fake feed.
//   SovPartIdle  SovPartBusy  SovPartNone  SovPartLarge  SovPartChoice
#import "../src/SovereignNextPart.h"
#import "../src/SovereignPosts.h"
#import "../src/SovereignCore.h"

#define FAKE(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name - (id)valueForUndefinedKey:(NSString *)k { return nil; } @end
FAKE(SovFakeCreator, @property NSString *userID, *secUserID, *customID, *nickname;)
FAKE(SovFakePost, @property NSString *itemID, *descriptionString; @property NSNumber *createTime; @property SovFakeCreator *author;)

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    }
    return nil;
}
static SovFakePost *sovPost(NSString *caption, double hours) {
    static long long n = 7514830000000000000;
    SovFakePost *p = [SovFakePost new];
    p.itemID = @(n++).stringValue;
    p.descriptionString = caption;
    p.createTime = @(1798300000 + hours * 3600);
    p.author = [SovFakeCreator new];
    p.author.userID = @"1"; p.author.customID = @"noodle.nook"; p.author.nickname = @"Noodle Nook";
    return p;
}
static void sovLarge(void) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
}
static void sovPill(NSString *caption) {
    SovFakePost *p = sovPost(caption, 0);
    [[SovereignNextPart shared] show:p part:[SovPart in:caption] on:sovRoot()];
}

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovPartIdle) { sovPill(@"The broth that took three days, part 1"); return nil; } @end
SCREEN(SovPartBusy) {
    SovereignPosts.shared.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) {};
    sovPill(@"The broth that took three days, part 1");
    [[SovereignNextPart shared] look:2 from:sovRoot()];
    return nil;
} @end
SCREEN(SovPartNone) {
    SovereignPosts.shared.pause = 0;
    SovereignPosts.shared.send = ^(NSString *path, NSString *uid, NSDictionary *params, void (^answer)(NSArray *, id, NSString *)) { answer(@[], nil, nil); };
    sovPill(@"The broth that took three days, part 1");
    [[SovereignNextPart shared] look:2 from:sovRoot()];
    return nil;
} @end
SCREEN(SovPartLarge) { sovLarge(); sovPill(@"Fixing my kitchen, episode 12"); return nil; } @end
SCREEN(SovPartChoice) {
    SovFakePost *one = sovPost(@"The broth that took three days, part 1 #ramen", 0);
    NSArray *posts = @[sovPost(@"The broth that took three days, and what happened when I left the lid off overnight #ramen", 20),
                       sovPost(@"Part 2 #cooking", 300), sovPost(@"Three days of broth, the end", 50)];
    return [SovPartChoices sheetFor:@"part 2" of:one among:[SovPartFinder find:2 of:one in:posts] picked:nil];
} @end
