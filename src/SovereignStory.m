#import "SovereignStory.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignSave.h"

NSString *const SovQuietStories = @"sov_storyQuiet";
NSString *const SovQuietProfiles = @"sov_profileQuiet";
static NSString *const kSeen = @"sov_storyQuietSeen";       // story: when
static const NSTimeInterval kKeep = 48 * 3600;              // a story lasts a day

@implementation SovereignStory

#pragma mark - Not telling

+ (BOOL)keepsPlay:(id)aweme { return aweme && [SovereignManager on:SovQuietStories] && sovBool(aweme, @"isStory"); }

+ (BOOL)keepsPost:(NSString *)url {
    return [url isKindOfClass:NSString.class] && [url containsString:@"/tiktok/story/interaction/report/"] && [SovereignManager on:SovQuietStories];
}

+ (void)answer:(id)completion {
    void (^done)(id, NSError *) = [completion copy];
    if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(nil, nil); });
}

#pragma mark - The ring stays gray

+ (NSDictionary *)p_seen {
    NSDictionary *d = [NSUserDefaults.standardUserDefaults dictionaryForKey:kSeen];
    return d ?: @{};
}
+ (void)sawQuietly:(NSString *)story {
    if (![story isKindOfClass:NSString.class] || !story.length) return;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [[self p_seen] enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSNumber *at, BOOL *stop) {
        if ([at isKindOfClass:NSNumber.class] && now - at.doubleValue < kKeep) d[k] = at;
    }];
    d[story] = @(now);
    [NSUserDefaults.standardUserDefaults setObject:d forKey:kSeen];
}
+ (BOOL)didSeeQuietly:(NSString *)story {
    return [story isKindOfClass:NSString.class] && [SovereignManager on:SovQuietStories] && [self p_seen][story] != nil;
}

#pragma mark - Saving

+ (id)storyIn:(id)model { return model ? sovValue(model, @"currentPlayingStory") ?: model : nil; }

static __weak UIViewController *sovViewer;

+ (void)placeButtonIn:(UIViewController *)viewer raise:(BOOL)raise {
    static BOOL placing;                                // laying out asks for this again
    UIView *page = viewer.viewIfLoaded;
    if (!page || placing) return;
    sovViewer = viewer;
    if (![SovereignManager on:@"sov_saveButton"]) { [[SovereignSave buttonIn:page] removeFromSuperview]; return; }
    __weak UIViewController *weak = viewer;
    // Asked when the menu opens: stories move on by themselves.
    [SovereignSave addButtonTo:page model:^id { return [SovereignStory storyIn:sovValue(weak, @"currentAwemeContext")]; }];
    UIButton *b = [SovereignSave buttonIn:page];
    placing = YES;
    if (raise && page.subviews.lastObject != b) [page bringSubviewToFront:b];
    b.transform = CGAffineTransformIdentity;
    [page layoutIfNeeded];
    placing = NO;
    // Below the close button, the three dots and whatever else is in that corner, never on them.
    NSArray *theirs = [SovereignSave buttonsOn:page but:b];
    CGRect at = CGRectInset(b.frame, -6, -6);
    CGFloat from = at.origin.y;
    for (BOOL moved = YES; moved;) {
        moved = NO;
        for (NSValue *v in theirs) {
            if (!CGRectIntersectsRect(at, v.CGRectValue)) continue;
            at.origin.y = CGRectGetMaxY(v.CGRectValue) + 2;
            moved = YES;
        }
    }
    b.hidden = CGRectGetMaxY(at) > page.bounds.size.height * 0.7;
    b.transform = CGAffineTransformMakeTranslation(0, at.origin.y - from);
}

+ (void)storyChanged {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *v = sovViewer;
        if (v.viewIfLoaded.window) [SovereignStory placeButtonIn:v raise:NO];
    });
}
@end
