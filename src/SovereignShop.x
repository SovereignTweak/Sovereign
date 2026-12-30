#import "TikTok.h"
#import "SovereignManager.h"
#import "SovereignCore.h"
#import "SovereignInspector.h"

// ============================================================================
// Sovereign - Shop cards, anchor pills, and the in-feed search bar
//
// Unlike the earlier pillar files, EVERY class and selector in this file was
// verified against TikTok 45.9.0's real Objective-C metadata (a full walk of
// __objc_classlist in MusicallyCore -- see re/objcdump.py). The
// type encodings quoted in the comments come straight out of the binary, so
// the signatures below match the real methods exactly.
//
// These surfaces are NOT AWEAwemeModel.isAds, which is exactly why the classic
// "hide ads" filter never touched them.
// ============================================================================


// ---------------------------------------------------------------------------
// 1. Cards TikTok splices into the For You feed
//
// TTKFeedCardInsertService is the single gate for every non-video card that
// gets inserted between videos: the TikTok Shop product card, Lemon8 promos,
// mini-game previews, TikTok Plus, drama cards, "interests reselection",
// birthday cards, friend suggestions -- and Amber Alerts.
//   -isCardInsertEnable                  B16@0:8
//   -isCardCanShowWithTiming:condition:  B32@0:8@16@24
//   -availableCardTypes                  @16@0:8
// ---------------------------------------------------------------------------
%hook TTKFeedCardInsertService

- (BOOL)isCardInsertEnable {
	if ([SovereignManager on:@"sov_killFeedCards"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)isCardCanShowWithTiming:(id)timing condition:(id)condition {
	if ([SovereignManager on:@"sov_killFeedCards"]) {
		return NO;
	}
	return %orig;
}

- (id)availableCardTypes {
	if ([SovereignManager on:@"sov_killFeedCards"]) {
		return @[];
	}
	return %orig;
}

%end


// ---------------------------------------------------------------------------
// 2. The TikTok Shop "product selection card"
//
// This is the full-screen unit with a product image carousel, a price / flash
// sale / coupon panel, a search keyword, and the "Not interested" /
// "Search more" button pair. It is an inserted commerce card, not an ad model.
//   TTKECFeedProductSelectionCardComponent -shouldRegister          B16@0:8
//   TTKECFeedProductSelectionCardElement   -shouldShowCardWithModel: B24@0:8@16
// ---------------------------------------------------------------------------
%hook TTKECFeedProductSelectionCardComponent

- (BOOL)shouldRegister {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked ProductSelectionCardComponent.shouldRegister"];
		return NO;
	}
	return %orig;
}

- (void)registerFeedCard {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return;
	}
	%orig;
}

%end

%hook TTKECFeedProductSelectionCardElement

- (BOOL)shouldShowCardWithModel:(id)model {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked ProductSelectionCardElement.shouldShowCardWithModel:"];
		return NO;
	}
	return %orig;
}

%end


// ---------------------------------------------------------------------------
// 2b. The OTHER full-screen shop card: "GECC goods".
//
// Found 2026-08-23 after the product-selection kill did not stop the card.
// TikTok ships at least two full-screen commerce cards and this is the one with
// the coupon/voucher row (TTKECFeedInteractionCardInsertGECCGoodsVoucherModel)
// and the "Not interested" button (-handleNotInterestedButtonTapped:).
// Registration is refused at every entry point the component has.
//   TTKFeedCardInsertGECCGoodsComponent
//     -shouldRegister                B16@0:8
//     -clientControlShouldRegister   B16@0:8
//     -registerPromotionCardIfNeeded B16@0:8
//     -registerFeedGoodsCardIfNeeded v16@0:8
//     -registerFeedCard              v16@0:8
//   TTKFeedInteractionCardInsertGECCGoodsElement
//     -fetchGoodsInfoIsPreFetch:     v20@0:8B16
// ---------------------------------------------------------------------------
%hook TTKFeedCardInsertGECCGoodsComponent

- (BOOL)shouldRegister {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked GECCGoodsComponent.shouldRegister"];
		return NO;
	}
	return %orig;
}

- (BOOL)clientControlShouldRegister {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)registerPromotionCardIfNeeded {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return NO;
	}
	return %orig;
}

- (void)registerFeedGoodsCardIfNeeded {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return;
	}
	%orig;
}

- (void)registerFeedCard {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return;
	}
	%orig;
}

%end

%hook TTKFeedInteractionCardInsertGECCGoodsElement

// Belt and braces: if the card is registered anyway, never fetch its goods.
- (void)fetchGoodsInfoIsPreFetch:(BOOL)prefetch {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked GECCGoodsElement.fetchGoodsInfoIsPreFetch:"];
		return;
	}
	%orig;
}

- (void)componentViewDidLoad {
	%orig;
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"GECCGoodsElement still mounted a view - report this"];
		@try {
			id me = self;   // forward-declared class: go through id for KVC
			id v = [me valueForKey:@"view"];
			if ([v isKindOfClass:[UIView class]]) ((UIView *)v).hidden = YES;
		} @catch (__unused NSException *e) {}
	}
}

%end



// ---------------------------------------------------------------------------
// 2c. The e-commerce SEARCH card in For You - the actual Ghost Energy pager.
//
// Identified 2026-08-23 from -configWithProduct:queryTitle:index: and -queryIcon
// on TTKECSearchFYPSearchCardProductComponent: this is the card built from a
// search you ran, which is why it shows a magnifier, your query, a product
// carousel, a voucher row (TTKECSearchFYPCardVoucher*) and a "Search more"
// button. It renders through TTKECFeedGoodsCardBasePage, shared with the GECC
// goods card above.
//   TTKECSearchFYPSearchCardNormalPage -startEcomRequest        v16@0:8
//                                      -validFirstRequestData   @16@0:8
//   TTKECSearchFYPSearchCardContainerBase
//                                      -updateWithConfig:goodsModel: v32@0:8@16@24
//                                      -configProducts:         v24@0:8@16
//   TTKECFeedGoodsCardBasePage         -setModel:               v24@0:8@16
//   TTKECSearchFYPSearchCardApi +awemeV1SearchPackProductEcom:completion:
//                                                               v32@0:8@16@?24
// ---------------------------------------------------------------------------
%hook TTKECSearchFYPSearchCardNormalPage

- (void)startEcomRequest {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked SearchFYPSearchCardNormalPage.startEcomRequest"];
		return;
	}
	%orig;
}

- (id)validFirstRequestData {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return nil;
	}
	return %orig;
}

%end

%hook TTKECSearchFYPSearchCardContainerBase

- (void)updateWithConfig:(id)config goodsModel:(id)model {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked SearchFYPSearchCardContainerBase.updateWithConfig:goodsModel:"];
		((UIView *)self).hidden = YES;
		return;
	}
	%orig;
}

- (void)configProducts:(id)products {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		return;
	}
	%orig;
}

%end

// Shared base of both full-screen goods pages: no model, nothing to draw.
%hook TTKECFeedGoodsCardBasePage

- (void)setModel:(id)model {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked FeedGoodsCardBasePage.setModel:"];
		((UIView *)self).hidden = YES;
		return;
	}
	%orig;
}

%end

// Last line of defence: never fetch the products the card is made of. The
// completion is deliberately not called - by the time this matters the card has
// already been refused above, so nothing is left waiting on it.
%hook TTKECSearchFYPSearchCardApi

+ (void)awemeV1SearchPackProductEcom:(id)params completion:(id)completion {
	if ([SovereignManager on:@"sov_killShopCard"]) {
		[SovereignInspector logOnce:@"blocked SearchFYPSearchCardApi.awemeV1SearchPackProductEcom:"];
		return;
	}
	%orig;
}

%end

// ---------------------------------------------------------------------------
// 3. Anchor pills under a video ("Shop . Anker 3-In-1 Charger", location,
//    sound, effect, Add Yours, Wikipedia ...)
//
// AWEPlayInteractionAnchorElement is the feed host for all of them.
//   -shouldShowAnchorView                  B16@0:8
//   -shouldShowAnchorViewWithoutCondition   B16@0:8
//   +hasAnchorDataWithModel:                B24@0:8@16
// ---------------------------------------------------------------------------
// Two switches: what sells something is an ad. Where a video was filmed, its sound and its effect are
// not, and people look for them, so those only go when you say so.
static BOOL sovHidesLink(id model) {
	if ([SovereignManager on:@"sov_killPlaces"]) return YES;
	return [SovereignManager on:@"sov_killAnchors"] && ([SovereignVerdict verdictForModel:model].signals & (SovSignalShop | SovSignalAd | SovSignalPseudoAd)) != 0;
}

%hook AWEPlayInteractionAnchorElement

- (BOOL)shouldShowAnchorView {
	if (sovHidesLink(sovValue(self, @"model"))) return NO;
	return %orig;
}

- (BOOL)shouldShowAnchorViewWithoutCondition {
	if (sovHidesLink(sovValue(self, @"model"))) return NO;
	return %orig;
}

+ (BOOL)hasAnchorDataWithModel:(id)model {
	if (sovHidesLink(model)) return NO;
	return %orig;
}

%end

// A place can also come as a tag of its own, above the name ("Brooklyn Bridge, New York
// City", seen on the phone).
//   TTKPOIFeedRegionTagElement -shouldShowTagView  B16@0:8
%hook TTKPOIFeedRegionTagElement

- (BOOL)shouldShowTagView {
	if ([SovereignManager on:@"sov_killPlaces"]) return NO;
	return %orig;
}

%end

// And the way it is drawn now: one element for all such tags, with a view for each kind.
//   -updateAfterStandardizedDecisionWithComponentKey:tagModel:decisionReason:  v40@0:8@16@24q32
%hook TTKFeedStandardizedHighTagElement

- (void)updateAfterStandardizedDecisionWithComponentKey:(id)key tagModel:(id)tag decisionReason:(NSInteger)reason {
	%orig;
	UIView *view = sovValue(self, @"tagView");
	if (![view isKindOfClass:[UIView class]]) view = nil;
	BOOL place = [NSStringFromClass([view class]) containsString:@"POI"] || [[key description].lowercaseString containsString:@"poi"];
	for (UIView *v in view.subviews) place |= [NSStringFromClass([v class]) containsString:@"POI"];
	sovHideElement(self, place && [SovereignManager on:@"sov_killPlaces"]);
}

%end


// ---------------------------------------------------------------------------
// 4. The "Search . <query>" bar wedged between the caption and the tab bar
//
// Internally the "RS banner" / trending bar. Killed at the element AND at the
// model, so it neither mounts nor has a phrase to show.
//   TTKFeedSearchRSBannerElement -isSearchBannerMounted     B16@0:8
//                                -shouldEnhanceFeedbar      B16@0:8
//                                -updateSearchRSBannerData  v16@0:8
//                                -updateFeedbarQuery        v16@0:8
//                                -currentSuggestedSearchWord @16@0:8
// ---------------------------------------------------------------------------
%hook TTKFeedSearchRSBannerElement

// 48.3.0 can draw the bar through a second renderer that does not ask any of the
// questions below, which left an empty strip with an arrow. Hide the bar itself.
//   -componentViewDidLoad  v16@0:8     -updateWithModel:  v24@0:8@16
- (void)componentViewDidLoad {
	%orig;
	sovHideElement(self, [SovereignManager on:@"sov_killFeedSearchBar"]);
}

- (void)updateWithModel:(id)model {
	%orig;
	sovHideElement(self, [SovereignManager on:@"sov_killFeedSearchBar"]);
}

// TikTok takes the element for another video and shows it again after that ("Ask, what
// happened on Brooklyn Bridge", once in some two hundred videos). So also when the page
// comes into view, and when it has decided who gets the place at the bottom.
//   -containerWillDisplay  v16@0:8     -fcpDecisionCompleted  v16@0:8
- (void)containerWillDisplay {
	%orig;
	sovHideElement(self, [SovereignManager on:@"sov_killFeedSearchBar"]);
}

- (void)fcpDecisionCompleted {
	%orig;
	sovHideElement(self, [SovereignManager on:@"sov_killFeedSearchBar"]);
}

- (BOOL)isSearchBannerMounted {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return NO;
	}
	return %orig;
}

- (BOOL)shouldEnhanceFeedbar {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return NO;
	}
	return %orig;
}

- (void)updateSearchRSBannerData {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return;
	}
	%orig;
}

- (void)updateFeedbarQuery {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return;
	}
	%orig;
}

- (id)currentSuggestedSearchWord {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

%end

%hook TTKAdFeedSearchRSBannerElement

- (BOOL)isSearchBannerMounted {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return NO;
	}
	return %orig;
}

- (id)currentSuggestedSearchWord {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

%end


// ---------------------------------------------------------------------------
// 5. Starve the search bar at the data layer as well
//   AWEAwemeModel -videoSugWord/-feedSearchBarSugword/
//                 -bottomFeedbarSearchSugWord/-hiddenVideoSugWord  @16@0:8
//                 -isDisableSearchTrendingBar                      B16@0:8
// ---------------------------------------------------------------------------
%hook AWEAwemeModel

- (id)videoSugWord {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

- (id)feedSearchBarSugword {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

- (id)bottomFeedbarSearchSugWord {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

- (id)hiddenVideoSugWord {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return nil;
	}
	return %orig;
}

- (BOOL)isDisableSearchTrendingBar {
	if ([SovereignManager on:@"sov_killFeedSearchBar"]) {
		return YES;
	}
	return %orig;
}

%end


// ---------------------------------------------------------------------------
// Launch self-check: anything printed here did not bind and needs re-checking.
// ---------------------------------------------------------------------------
%ctor {
	%init;
	NSArray *expected = @[ @"TTKFeedCardInsertService",
	                       @"TTKECFeedProductSelectionCardComponent",
	                       @"TTKECFeedProductSelectionCardElement",
	                       @"AWEPlayInteractionAnchorElement",
	                       @"TTKFeedSearchRSBannerElement",
	                       @"TTKAdFeedSearchRSBannerElement",
	                       @"AWEAwemeModel",
	                       @"TTKFeedCardInsertGECCGoodsComponent",
	                       @"TTKFeedInteractionCardInsertGECCGoodsElement",
	                       @"TTKECSearchFYPSearchCardNormalPage",
	                       @"TTKECSearchFYPSearchCardContainerBase",
	                       @"TTKECFeedGoodsCardBasePage",
	                       @"TTKECSearchFYPSearchCardApi" ];
	for (NSString *name in expected) {
		if (!NSClassFromString(name)) {
			[SovereignInspector log:[NSString stringWithFormat:@"missing class: %@", name]];
		}
	}
}
