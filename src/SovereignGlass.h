// The glass look: TikTok built it for iOS 26 and gives it to few people. Nothing is drawn here.
// These are the values its server would have sent; SovereignSwitches.x hands them out.
//
// Read in MusicallyCore 48.3.0. Each flag is asked once, kept, and never asked again, which is
// why the switches count from the next start.
//
// The tab bar. +[TTKTabBarLiquidGlassConfig isLiquidGlassTabBarAllowed] (0x2087436c) is what the
// bar, its buttons, the feed, Explore and the profile ask, most of them straight from Swift, so
// only the flag can be answered. YES takes both of these:
//   1. 0x209bb29c, worked out once and kept at 0x39122d18:
//        iOS 26, and UIDesignRequiresCompatibility in Info.plist, which has to be there and be NO
//        (0x2085c890; it is there and NO), and ttk_tabbar_liquid_glass_fix, YES unless they say no
//        on an iPhone that folds: ttk_tabbar_fold_screen_liquid_glass_enabled
//        an iPad, or an iPhone that folds, or room for the home indicator under the window, or
//        ttk_tabbar_non_fullscreen_liquid_glass_enabled. A window that was only just made has no
//        such room yet, and the answer is kept, so this one is said on every phone
//   2. ttk_tabbar_liquid_glass_enabled
// All of them but the "fix" are fields, BOOL, of one dictionary: ttk_tabbar_liquid_glass_config,
// {} on the phone. (A field that is not a BOOL or a number counts as NO: 0x2085a628.)
//
// The bar keeps its frame, 49 points and the safe area (0x20875728 does not ask about glass). The
// capsule lies inside: 60 high, max(4, safe area - 16) from the bottom, 16 from the sides, at most
// 480 wide (0x106fac98, 0x106f9fa4). On an iPhone with 34 below, that is 5 points under the old
// top edge. Without a home indicator: 48 high, 1 from the bottom. A finger can slide from tab to
// tab; that passes over buttons that are hidden (0x10701de0), so "Hide the + button" needs no more.
//
// The video behind it. In a window under feed_player_content_logic_lowerbound (450) points wide,
// so on every iPhone held upright, the list of videos ends where the bar begins, and the glass
// would lie on black. enable_liquid_glass_smaller_450, BOOL, takes the list down to the edge
// of the screen (-[AWEFeedModuleService coverImageBottomOffset] becomes 0) and fills what is
// behind the bar with the blurred end of the video (-[TTKFeedInteractionPlayerContainerElement
// p_shouldReserveSmallDeviceBottomSpaceForViewportSize:]). iOS 26; not on the two iPhone SE
// (iPhone12,8 and iPhone14,6), nor on one that folds.
//
// Everything else comes from TikTok's kit (TUX). Each of -[TUXExperiments isLiquidGlass...Enabled]
// (0x2270a794) takes both of these, and is kept as well:
//   1. tux_liquid_glass_enabled, BOOL, NO on the phone
//   2. tux_liquid_glass_component_versions, name to version, both text: has to name the part, with
//      a version that is not above TikTok's own (0x12814614). One value that is not text, and
//      none of them counts
// Whoever asks also asks +[TUXAppInfoUtils supportLiquidGlass]: iOS 26 and Info.plist, as above.
// The banner for a message has a flag more: social_iap_liquid_glass_enable.
// tux_liquid_glass_device_model_block_list is registered, and nothing in 48.3.0 reads it.
#import <UIKit/UIKit.h>

@interface SovereignGlass : NSObject
+ (BOOL)offered;                                                         // iOS 26 and later
// By flag, for the switches that are on. Empty where it is not offered.
+ (NSDictionary<NSString *, id> *)answersForBar:(BOOL)bar menus:(BOOL)menus;
+ (BOOL)owns:(NSString *)flag;                                           // answered whole even if TikTok has said nothing yet
@end

// only: some of the flags and parts, by name, with spaces between. nil or empty: all.
NSDictionary<NSString *, id> *SovGlassAnswers(BOOL bar, BOOL menus, NSString *only);

// Where TikTok's tabs begin, in this page. With glass the videos go on below that.
// CGFLOAT_MAX: there are none.
CGFloat SovTabsTop(UIView *page);
