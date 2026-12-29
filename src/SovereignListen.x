#import "TikTok.h"
#import "SovereignCrowd.h"
#import "SovereignGood.h"
#import "SovereignListen.h"

// Everything is in SovereignListen.m. This tells it which page to put the pill on.
//   -viewDidAppear:  v20@0:8B16
%hook AWENewFeedTableViewController

- (void)viewDidAppear:(BOOL)animated {
	%orig;
	[[SovereignListen shared] feedAppeared:(UIViewController *)self];
	[[SovereignGood shared] feedAppeared:(UIViewController *)self];
	[[SovereignCrowd shared] feedAppeared:(UIViewController *)self];
}

%end

%ctor {
	%init;
	[SovereignListen install];
}
