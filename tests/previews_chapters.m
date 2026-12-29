// The title page between two chapters.
//   SovChaptersPage  SovChaptersTwo  SovChaptersMoving  SovChaptersLarge  SovChaptersStopped
#import "../src/SovereignCalm.h"
#import "../src/SovereignChapters.h"
#import "../src/SovereignLens.h"
#import "../src/SovereignSession.h"

@interface SovereignSession (ChaptersPreview)
@property (nonatomic, weak) UIViewController *feed;
@property (nonatomic) BOOL onScreen;
@end

static UIViewController *sovRoot(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) if ([scene isKindOfClass:[UIWindowScene class]]) return ((UIWindowScene *)scene).windows.firstObject.rootViewController;
    return nil;
}
static void sovRest(SovSessionCover *card) {
    [SovereignSession install]; [SovereignCalm install];
    [[SovereignLens shared] install]; [[SovereignLens shared] attachTo:sovRoot()];
    [SovereignSession shared].feed = sovRoot(); [SovereignSession shared].onScreen = YES;
    [[SovereignSession shared] rest:card];
}
static SovChapterCard *sovPage(void) { return [[SovChapterCard alloc] initWithSubjects:@[@"comedy"] after:@[@"food"] videos:6 seconds:190]; }

#define SCREEN(name) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview
SCREEN(SovChaptersPage) { sovRest(sovPage()); return nil; } @end
SCREEN(SovChaptersTwo) { sovRest([[SovChapterCard alloc] initWithSubjects:@[@"learning", @"travel"] after:nil videos:5 seconds:0]); return nil; } @end
SCREEN(SovChaptersMoving) {
    SovChapterCard *c = sovPage();
    sovRest(c);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [c moved:-260 speed:-100 ended:NO]; });
    return nil;
} @end
SCREEN(SovChaptersLarge) {
    if (@available(iOS 17.0, *)) sovRoot().view.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraLarge;
    sovRest([[SovChapterCard alloc] initWithSubjects:@[@"travel"] after:@[@"style"] videos:8 seconds:240]);
    return nil;
} @end
SCREEN(SovChaptersStopped) { sovRest([[SovCalmCard alloc] initWithWhy:SovCalmChapter night:NO bedtime:nil]); return nil; } @end
