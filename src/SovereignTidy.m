#import "SovereignTidy.h"
#import "SovereignCore.h"
#import "SovereignManager.h"

static NSString *const kCaption = @"sov_ownCaption";
static NSString *const kRewards = @"sov_noRewards";

@implementation SovereignTidy

+ (void)install {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kCaption: @YES, kRewards: @YES}];
    [SovereignRegistry addSection:@"Clutter in your feed" rows:@[
        @{@"key": kCaption, @"title": @"Show the creator\u2019s own caption", @"detail": @"When you tap more, you see the whole caption over the video, without TikTok\u2019s AI overview.",
          @"was": @"ai overview summary description captions more text title panel smart search"},
        @{@"key": kRewards, @"title": @"No coins or rewards", @"detail": @"Hides the floating coin and the pop-ups, banners and badges that come with it.",
          @"note": @"You won\u2019t earn anything for watching while this is on.", @"was": @"reward popup widget pendant bonus incentive points campaign referral invite earn money"},
    ]];
}

+ (BOOL)ownCaption { return [SovereignManager on:kCaption]; }
+ (BOOL)ownCaptionOf:(id)model { return [self ownCaption] && !sovBool(model, @"isAds"); }

// By name, so that what TikTok adds later, and the button under short dramas, still get theirs.
// LIVE has a list of its own: gifts are not touched.
+ (BOOL)holdsBack:(id)observer {
    static NSArray<Class> *coins;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *found = [NSMutableArray array];
        for (NSString *name in @[
            @"TTKNormalPendantController", @"TTKTimerPendantBaseController", @"TTKPendantBubbleController",      // the coin, its timer, what it says
            @"TTKNewDetailTimerPendantController", @"TTKShortDramaTimerPendantController", @"TTKTouchPointCoreImpl.FeedAdsTimerPendantController",
            @"TTKReferralPopupController", @"TTKIncentiveAdRewardPopupController", @"TTKTouchPointCoreImpl.DraftBoxPopupController",
            @"TTKCampaginToastController", @"TTKCampaignInAppPushController", @"TTKCampaignFeedBannerController",      // TikTok spells it that way
            @"TTKTouchPointCoreImpl.FeedBottomBarController", @"TTKTouchPointCoreImpl.SharePanelTopViewController",
            @"TTKProfileActivityIconController", @"TTKUGProgressLiveActivityController", @"TTKCampaignShortcutController",
            @"TTKCampaignTaskManager", @"TTKTouchPointCoreImpl.SearchPeriodicTaskController", @"TTKTouchPointCoreImpl.SearchMultiPartsTaskController",
        ]) {
            Class c = NSClassFromString(name);
            if (c) [found addObject:c];
        }
        coins = found;
    });
    if (![SovereignManager on:kRewards]) return NO;
    for (Class c in coins) if ([observer isKindOfClass:c]) return YES;
    return NO;
}

@end
