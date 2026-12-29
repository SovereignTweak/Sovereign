// Send and open: which places and songs are offered, and the address each one opens.
//   tests/run.sh share
#import "../src/SovereignShare.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(TTKPoiAddressInfo, @property id cityName, address, latitude, longitude;)
MODEL(TTKPoiData, @property id poiName, addressInfo;)
MODEL(TTKPOIAnchorModel, @property id poiName, cityName, formattedAddress;)
MODEL(AWEMusicPGCSoundModel, @property id title, author;)
MODEL(AWEMusicModel, @property id musicName, authorName, ownerHandle, matchedPGCSound, matchedPGCTitle, matchedPGCAuthor; @property BOOL isPGC;)
MODEL(AWEAwemeModel, @property NSString *itemID; @property id poiData, poiAnchorModel, music;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static AWEAwemeModel *video(void) { AWEAwemeModel *m = [AWEAwemeModel new]; m.itemID = @"7719000000000000014"; return m; }
static AWEAwemeModel *at(id name, id city, id street, id lat, id lon) {
    AWEAwemeModel *m = video();
    TTKPoiData *p = [TTKPoiData new];
    TTKPoiAddressInfo *a = [TTKPoiAddressInfo new];
    a.cityName = city; a.address = street; a.latitude = lat; a.longitude = lon;
    p.poiName = name; p.addressInfo = a;
    m.poiData = p;
    return m;
}
static AWEAwemeModel *with(NSString *name, NSString *author, NSString *owner) {
    AWEAwemeModel *m = video();
    AWEMusicModel *s = [AWEMusicModel new];
    s.musicName = name; s.authorName = author; s.ownerHandle = owner;
    m.music = s;
    return m;
}
static NSString *item(NSURL *url, NSString *name) {
    for (NSURLQueryItem *i in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems) if ([i.name isEqual:name]) return i.value;
    return nil;
}

int main(void) { @autoreleasepool {
    [SovereignManager registerDefaults];
    [SovereignShare install];

    // --- places ----------------------------------------------------------------
    check(![SovFind placeIn:nil] && ![SovFind placeIn:video()], @"no place, nothing to open");
    SovFind *f = [SovFind placeIn:at(@"Café Luna & Sons", @"Boston", @"12 Main St", @"42.360100", @"-71.058900")];
    check([f.text isEqual:@"Café Luna & Sons, Boston"], f.text);
    check([f.app.scheme isEqual:@"maps"] && [item(f.app, @"q") isEqual:@"Café Luna & Sons"], @"the name goes in whole, with its & and é");
    check([item(f.app, @"sll") isEqual:@"42.360100,-71.058900"], @"and is looked for around the point TikTok gave");
    check([f.web.absoluteString hasPrefix:@"https://maps.apple.com/?q=Caf%C3%A9%20Luna%20%26%20Sons&sll="], f.web.absoluteString);
    f = [SovFind placeIn:at(@"Café Luna", @"Boston", @"12 Main St", nil, nil)];
    check([item(f.app, @"q") isEqual:@"Café Luna, Boston"] && !item(f.app, @"sll"), @"without a point the town is added");
    check([item([SovFind placeIn:at(@"Café Luna", nil, @"12 Main St", @"0", @"0")].app, @"q") isEqual:@"Café Luna, 12 Main St"], @"0, 0 is no point; the street will do");
    f = [SovFind placeIn:at(@"Boston Common", @"Boston", nil, nil, nil)];
    check([f.text isEqual:@"Boston Common"] && [item(f.app, @"q") isEqual:@"Boston Common"], @"the town is not said twice");
    check(!item([SovFind placeIn:at(@"X", nil, nil, @"420", @"9")].app, @"sll") && !item([SovFind placeIn:at(@"X", nil, nil, @[], @"nan")].app, @"sll"), @"a point that is not on Earth is not used");
    check(item([SovFind placeIn:at(@"X", nil, nil, @42.5, @(-71))].app, @"sll") != nil, @"numbers do as well as text");
    check(![SovFind placeIn:at(@"  ", @"Boston", nil, nil, nil)] && ![SovFind placeIn:at(@7, @"Boston", nil, nil, nil)], @"a place without a name is not offered");
    AWEAwemeModel *old = video();
    TTKPOIAnchorModel *anchor = [TTKPOIAnchorModel new];
    anchor.poiName = @"Café Luna"; anchor.cityName = @"Boston";
    old.poiAnchorModel = anchor;
    check([[SovFind placeIn:old].text isEqual:@"Café Luna, Boston"], @"the older kind is read too");

    // --- songs. The first four are the sounds of a real feed -------------------
    AWEAwemeModel *m = with(@"original sound - magichead0108", @"magichead0108", @"magichead0108");
    check(![SovFind songIn:m], @"an original sound is not offered");
    AWEMusicPGCSoundModel *known = [AWEMusicPGCSoundModel new];
    known.title = @"Irreversible Cashectomy"; known.author = @"BOLTCUTTER";
    ((AWEMusicModel *)m.music).matchedPGCSound = known;
    f = [SovFind songIn:m];
    check([f.text isEqual:@"Irreversible Cashectomy, BOLTCUTTER"], @"unless TikTok knows the song in it");
    check([f.app.absoluteString hasPrefix:@"music://music.apple.com/"] && [item(f.app, @"term") isEqual:@"Irreversible Cashectomy BOLTCUTTER"], f.app.absoluteString);
    check([f.web.absoluteString hasPrefix:@"https://music.apple.com/"] && [f.web.path hasSuffix:@"/search"], f.web.absoluteString);
    ((AWEMusicModel *)m.music).matchedPGCSound = nil;
    ((AWEMusicModel *)m.music).matchedPGCTitle = @"Irreversible Cashectomy"; ((AWEMusicModel *)m.music).matchedPGCAuthor = @"BOLTCUTTER";
    check([[SovFind songIn:m].text isEqual:@"Irreversible Cashectomy, BOLTCUTTER"], @"from either copy of it");
    check(![SovFind songIn:with(@"original sound - theonion", @"The Onion", @"theonion")], @"another original sound");
    f = [SovFind songIn:with(@"Party 4 U Official Instrumental", @"Dan Swift Del Rey", @"danswiftiedelrey")];
    check([f.text isEqual:@"Party 4 U Official Instrumental"], @"a song somebody uploaded is looked up without the uploader's name");
    f = [SovFind songIn:with(@"Espresso", @"Sabrina Carpenter", nil)];
    check([item(f.app, @"term") isEqual:@"Espresso Sabrina Carpenter"], @"a song from the library, with who sings it");
    m = with(@"Espresso", @"Sabrina Carpenter", @"sabrinacarpenter"); ((AWEMusicModel *)m.music).isPGC = YES;
    check([[SovFind songIn:m].detail isEqual:@"Sabrina Carpenter"], @"also when the singer has an account");
    check([[SovFind songIn:with(@"Rock + Roll & 50%", @"AC/DC", nil)].app.absoluteString hasSuffix:@"term=Rock%20%2B%20Roll%20%26%2050%25%20AC%2FDC"], @"signs in a title do not break the address");
    check([[SovFind songIn:with(@"Dreams", @"dreams", nil)].text isEqual:@"Dreams"], @"the same word is not said twice");

    for (NSString *s in @[@"sonido original - la.casa", @"オリジナル楽曲 - 麺屋", @"Originalton - moritz", @"оригинальный звук - ivan", @"Original Sound", @"son original - zoé"])
        check(![SovFind songIn:with(s, @"x", @"changed.since")], s);
    check(![SovFind songIn:with(@"mingi tundmatu heli - noodle.nook", @"x", @"Noodle.Nook")], @"any other language, by the handle at the end");
    check([SovFind songIn:with(@"Chanson originale", @"Zoé", nil)] != nil, @"a title that only contains the words is a title");
    check(![SovFind songIn:video()] && ![SovFind songIn:nil] && ![SovFind songIn:with(nil, @"x", nil)], @"no sound, no song");
    m = video(); m.music = @"text";
    check(![SovFind songIn:m], @"something else in its place is ignored");

    // --- the sheet and the menu --------------------------------------------------
    m = at(@"Café Luna", @"Boston", nil, @"42.36", @"-71.05");
    m.music = with(@"Espresso", @"Sabrina Carpenter", nil).music;
    NSArray *titles = [[SovereignShare rowsFor:m] valueForKey:@"title"];
    check([titles isEqual:(@[@"Open in Maps", @"Open in Apple Music"])], [titles componentsJoinedByString:@" | "]);
    check([[SovereignShare rowsFor:m][0][@"detail"] isEqual:@"Café Luna, Boston"], @"a row says what it will open");
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setBool:NO forKey:@"sov_player_maps"];
    check([[[SovereignShare rowsFor:m] valueForKey:@"title"] isEqual:@[@"Open in Apple Music"]], @"each has its own switch");
    [ud setBool:NO forKey:@"sov_player_music"];
    check(![SovereignShare rowsFor:m].count, @"both off, nothing left");
    BOOL (^inMenu)(void) = ^{ return [[[SovereignHub actions] valueForKey:@"title"] containsObject:@"Send and open"]; };
    [SovereignBus postShown:m];
    check(!inMenu(), @"and no entry in the menu");
    [ud setBool:YES forKey:@"sov_player_music"];
    check(inMenu(), @"on again, it is there");
    [ud setBool:YES forKey:@"sov_player_maps"];
    m.itemID = @"card_1";
    check(![SovereignShare rowsFor:m].count && ![SovereignShare rowsFor:nil].count, @"a card in the feed has nothing to open");
    for (NSString *key in @[@"sov_player_maps", @"sov_player_music"]) {
        BOOL placed = NO;
        for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:@"Playing and saving"]) placed = [[g.rows valueForKey:@"key"] containsObject:key];
        check(placed, [key stringByAppendingString:@" is under Playing and saving"]);
    }

    printf("\n%s\n", failed ? "FAILED" : "all passed");
    return failed != 0;
} }
