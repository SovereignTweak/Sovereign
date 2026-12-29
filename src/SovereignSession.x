// Sovereign: the feed gets an end. All the thinking is in SovereignSession.m;
// this file is the four places it touches TikTok.
#import "TikTok.h"
#import "SovereignSession.h"

// For You is one of several feeds this class shows (Following, Friends, Nearby,
// Live ...). TikTok tells them apart by refer string, and "homepage_hot" is its
// own test for For You in -viewDidAppear:. A video opened from a message, a
// profile or search is a different class and is never touched.
//
//   -viewDidAppear:                 v20@0:8B16
//   -viewWillDisappear:             v20@0:8B16
//   -interruptVerticalPanRecognizer: B24@0:8@16   YES refuses pull to refresh;
//       TikTok's own screen time card answers YES here while it is up
%hook AWENewFeedTableViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ([sovString(self, @"referString") isEqualToString:@"homepage_hot"]) {
        [[SovereignSession shared] feedAppeared:(UIViewController *)self];
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    [[SovereignSession shared] feedLeft:(UIViewController *)self];
}
- (BOOL)interruptVerticalPanRecognizer:(id)pan {
    if ([[SovereignSession shared] isHolding:self]) {
        return YES;
    }
    return %orig;
}
%end

// Every start of a feed video goes through -playVideo:, which asks this first
// and pauses on YES. It exists for TikTok's own daily limit and sleep hours
// cards, so the player, the queue and the page stay in a state TikTok knows.
//   -shouldBlockPlayAction          B16@0:8
%hook TTKFeedPlayControlService
- (BOOL)shouldBlockPlayAction {
    if ([[SovereignSession shared] isHoldingService:self]) {
        return YES;
    }
    return %orig;
}
%end

%ctor {
    %init;
    [SovereignSession install];
}
