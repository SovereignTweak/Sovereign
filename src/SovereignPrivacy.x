#import "TikTok.h"
#import "SovereignClipboard.h"
#import "SovereignManager.h"
#import "SovereignLog.h"
#import "SovereignTraces.h"
#import <AdSupport/AdSupport.h>
#import <CoreLocation/CoreLocation.h>
#import <CoreMotion/CoreMotion.h>
#import <Contacts/Contacts.h>

// ============================================================================
// Sovereign · Pillar 3 — Privacy & Anti-Tracking  (flagship)
//
// Every selector hooked here was grep-verified present in TikTok 45.9.0's
// MusicallyCore metadata (mc.txt). Owning classes for the ByteDance targets were
// confirmed from fully-qualified `-[Class sel]` / `+[Class sel]` IMP symbols in
// the dump where present:
//     +[BDTrackerIMPL impl_eventV3:params:]   (CLASS method, note the '+')
//     -[AWEAd3rdPartyURLTracker trackURLStrings:withContext:]
//     -[AppsFlyerLib logEvent:withValues:] / -[AppsFlyerLib setUserEmails:withCryptType:]
//     -[Heimdallr startModule:manually:]
//     -[CLLocationManager startUpdatingLocation] / -[CMMotionManager startDeviceMotionUpdates]
// The Apple framework classes are imported (not redeclared) via the AdSupport /
// CoreLocation / CoreMotion / Contacts headers above. These headers are compiled
// in for their type declarations only; because this file exclusively %hooks these
// classes and never calls into their symbols, NONE of those frameworks need to be
// added to the Makefile FRAMEWORKS line.
//
// AUDIT DOCTRINE (roadmap): prefer nulling the payload over killing the SDK.
// Anti-tamper checks that a reporter *started*, less so what it sent, and blanket
// silence is itself a fingerprint. So: return EMPTY/ZERO for reads, conditional
// no-ops for start/upload/event methods, and gate the genuinely risky ones
// (Heimdallr stub, consent gate, event-pipe drop) behind their own toggles.
//
// ALL toggles read through [SovereignManager on:@"sov_..."], which is boolForKey:
// and therefore DEFAULT OFF for every key below (none are added to
// registerDefaults). Each hook that guesses a wrong owning class simply fails to
// install (Logos logs it) rather than crashing.
// ============================================================================

// ---------------------------------------------------------------------------
// Apple: ASIdentifierManager — zero the IDFA (all-zero NSUUID) when gated.
// ---------------------------------------------------------------------------
%hook ASIdentifierManager
- (NSUUID *)advertisingIdentifier {
    if ([SovereignManager on:@"sov_idfaZero"])
        return [[NSUUID alloc] initWithUUIDString:@"00000000-0000-0000-0000-000000000000"];
    return %orig;
}
%end

// ---------------------------------------------------------------------------
// Apple: CLLocationManager — starve every location start path (return, no %orig).
// ---------------------------------------------------------------------------
%hook CLLocationManager
- (void)startUpdatingLocation {
    if ([SovereignManager on:@"sov_locationStarve"]) return; %orig;
}
- (void)startMonitoringSignificantLocationChanges {
    if ([SovereignManager on:@"sov_locationStarve"]) return; %orig;
}
- (void)startUpdatingHeading {
    if ([SovereignManager on:@"sov_locationStarve"]) return; %orig;
}
- (void)startMonitoringVisits {
    if ([SovereignManager on:@"sov_locationStarve"]) return; %orig;
}
- (void)requestLocation {
    if ([SovereignManager on:@"sov_locationStarve"]) return; %orig;
}
%end

// ---------------------------------------------------------------------------
// Apple: CMMotionManager — freeze the accel/gyro/magnetometer/device-motion feeds.
// If gated we return before %orig so the sensor is never started and the handler
// never fires. NOTE: this is app-wide; enabling it may also freeze AR effects and
// camera stabilization (the roadmap's "scope to non-camera" refinement is a
// COMPLEX follow-up — see manifest).
// ---------------------------------------------------------------------------
%hook CMMotionManager
- (void)startDeviceMotionUpdates {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startDeviceMotionUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMDeviceMotionHandler)handler {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)referenceFrame {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)referenceFrame toQueue:(NSOperationQueue *)queue withHandler:(CMDeviceMotionHandler)handler {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startAccelerometerUpdates {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startAccelerometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMAccelerometerHandler)handler {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startGyroUpdates {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startGyroUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMGyroHandler)handler {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startMagnetometerUpdates {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
- (void)startMagnetometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMMagnetometerHandler)handler {
    if ([SovereignManager on:@"sov_motionFreeze"]) return; %orig;
}
%end

// ---------------------------------------------------------------------------
// Apple: CNContactStore — direct address-book reads return empty when gated.
// Pairs with the TTKContactsUploader no-op below (shared toggle sov_contactsBlock)
// so both the read side and the upload side are covered.
// ---------------------------------------------------------------------------
%hook CNContactStore
- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)fetchRequest error:(NSError **)error usingBlock:(void (^)(CNContact *contact, BOOL *stop))block {
    if ([SovereignManager on:@"sov_contactsBlock"]) return YES; // report success, enumerate nothing
    return %orig;
}
- (NSArray<CNContact *> *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate keysToFetch:(NSArray<id<CNKeyDescriptor>> *)keys error:(NSError **)error {
    if ([SovereignManager on:@"sov_contactsBlock"]) return @[];
    return %orig;
}
%end

// ---------------------------------------------------------------------------
// ByteDance: TTKContactsUploader — no-op the address-book upload path.
// Selectors confirmed in mc.txt: uploadAddressBook:dataTrackContext:completion:
// and the p_ variants (incl. the downgradeBlock: overload). Owner assigned per
// roadmap; inert if wrong. Assumed void-returning fire-and-forget uploaders.
// ---------------------------------------------------------------------------
// FIXED 2026-08-23: there is no TTKContactsUploader in 45.9.0. The upload path
// is split across a legacy uploader and a PSI (private-set-intersection) one.
%hook TTKContactsLegacyUploader
- (void)uploadAddressBook:(id)book dataTrackContext:(id)ctx completion:(id)completion {
    if ([SovereignManager on:@"sov_contactsBlock"]) return;
    %orig;
}
- (void)p_uploadAddressBook:(id)book dataTrackContext:(id)ctx completion:(id)completion {
    if ([SovereignManager on:@"sov_contactsBlock"]) return;
    %orig;
}
%end

%hook TTKContactsPSIUploader
- (void)uploadAddressBook:(id)book dataTrackContext:(id)ctx completion:(id)completion {
    if ([SovereignManager on:@"sov_contactsBlock"]) return;
    %orig;
}
- (void)p_uploadAddressBook:(id)book dataTrackContext:(id)ctx completion:(id)completion downgradeBlock:(id)downgrade {
    if ([SovereignManager on:@"sov_contactsBlock"]) return;
    %orig;
}
%end

// ---------------------------------------------------------------------------
// ByteDance: AppsFlyerLib — PII firewall. Stops your email + user id + custom
// events reaching the third-party ad-attribution vendor. Does not touch SDK init.
// ---------------------------------------------------------------------------
%hook AppsFlyerLib
- (void)setUserEmails:(id)userEmails withCryptType:(NSInteger)cryptType {
    if ([SovereignManager on:@"sov_appsflyerFirewall"]) return; %orig;
}
- (void)setCustomerUserID:(id)customerUserID {
    if ([SovereignManager on:@"sov_appsflyerFirewall"]) return; %orig;
}
- (void)logEvent:(id)eventName withValues:(id)values {
    if ([SovereignManager on:@"sov_appsflyerFirewall"]) return; %orig;
}
%end

// ---------------------------------------------------------------------------
// ByteDance: AWEAd3rdPartyURLTracker — drop 3rd-party ad-beacon fires.
// ---------------------------------------------------------------------------
%hook AWEAd3rdPartyURLTracker
- (void)trackURLStrings:(id)urlStrings withContext:(id)context {
    if ([SovereignManager on:@"sov_adBeaconBlock"]) return; %orig;
}
%end

// ---------------------------------------------------------------------------
// ByteDance: Heimdallr (Slardar APM) — stub module start. Keeps the object alive,
// just skips starting the module. RISKY (anti-tamper may notice), own toggle, OFF.
// ---------------------------------------------------------------------------
%hook Heimdallr
- (void)startModule:(id)module manually:(BOOL)manually {
    if ([SovereignManager on:@"sov_heimdallrStub"]) return; %orig;
}
%end

// ---------------------------------------------------------------------------
// ByteDance: BDTrackerIMPL — the master event pipe + consent gate.
//
// impl_eventV3:params: is a CLASS method (+). When sov_eventPipeDrop is on we do a
// SELECTIVE drop: keep session/lifecycle events (so a reporter still visibly
// fires), drop behavioral telemetry. HIGH risk, own toggle, OFF by default.
// ---------------------------------------------------------------------------
// FIXED 2026-12-27: 48.3.0 logs through TTTrackerIMPL, not BDTrackerIMPL. In the map of
// the phone every one of 1,841 events went there and none here, so the switch did
// nothing. BDTrackerIMPL stays hooked in case another version picks it.
static BOOL sovDropsEvent(id event) {
    if (![SovereignManager on:@"sov_eventPipeDrop"] || ![event isKindOfClass:[NSString class]]) return NO;
    // By how the name starts: play_session_events is one for every video.
    static NSArray<NSString *> *keep;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keep = @[@"app_launch", @"app_terminate", @"launch", @"terminate", @"enter_background", @"enter_foreground", @"session_"];
    });
    for (NSString *k in keep) if ([(NSString *)event hasPrefix:k]) return NO;
    return YES;
}

// Both checks for one entry. YES: it goes no further.
static BOOL sovHolds(id event, id params) {
    BOOL ours = SovNamesUs(params);       // see SovereignTraces.x; this is the second net
    if (!ours && !sovDropsEvent(event)) return NO;
    SovLogMark(event, params, ours ? SovLogOurs : SovLogHeld);
    return YES;
}

// Entries of an older kind come here without passing the two classes below: 11 of 1,852
// in the map. The others come here afterwards, already checked.
//   TTTracker +eventData:policy:isV3Format:  v36@0:8@16q24B32
%hook TTTracker
+ (void)eventData:(id)data policy:(NSInteger)policy isV3Format:(BOOL)v3 {
    if (!v3) {
        id name = [data isKindOfClass:[NSDictionary class]] ? (data[@"event"] ?: data[@"tag"] ?: data[@"category"]) : nil;
        if (sovHolds([name isKindOfClass:[NSString class]] ? name : @"(older kind)", data)) return;
    }
    %orig;
}
%end

%hook TTTrackerIMPL
+ (void)impl_eventV3:(id)event params:(id)params {
    if (sovHolds(event, params)) return;
    %orig;
}
%end

%hook BDTrackerIMPL
+ (void)impl_eventV3:(id)event params:(id)params {
    if (sovHolds(event, params)) return;
    %orig;
}
%end

// ---------------------------------------------------------------------------
%ctor {
    %init;
    [SovereignClipboard install];
    // Apple classes are always present; log only the ByteDance targets so an
    // on-device build immediately shows which (if any) failed to resolve.
    NSArray<NSString *> *targets = @[
        @"TTKContactsLegacyUploader",
        @"TTKContactsPSIUploader",
        @"AppsFlyerLib",
        @"AWEAd3rdPartyURLTracker",
        @"Heimdallr",
        @"BDTrackerIMPL",
    ];
    for (NSString *cls in targets) {
        if (!NSClassFromString(cls)) {
            NSLog(@"[Sovereign] Pillar3 hook target class missing on this build: %@ (hook inert)", cls);
        }
    }
}
