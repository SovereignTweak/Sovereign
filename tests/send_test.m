// The Messages draft: which copy goes, what happens with one that is too big, and who it is
// for. The screens are Apple's and need a phone; what they are given is checked here.
//   tests/run.sh send
#import "../src/SovereignSend.h"
#import "../src/SovereignFiles.h"
#import "../src/SovereignShare.h"
#import "../src/SovereignSave.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"
#import <Contacts/Contacts.h>
#import <objc/runtime.h>

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEURLModel, @property id originURLList; @property double sizeByte;)
MODEL(AWEVideoModel, @property AWEURLModel *h264URL, *playURL;)
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *shareURL; @property AWEVideoModel *video; @property id photoAlbum, cellRoom, music, poiData, poiAnchorModel; @property NSInteger awemeType; @property AWEUserModel *author;)

@interface SovereignSend (Test)
+ (instancetype)shared;
+ (NSString *)nameOf:(CNContact *)c or:(NSString *)to;
- (void)get:(NSURL *)url link:(NSString *)link;
- (void)draftWith:(NSURL *)file link:(NSString *)link;
- (void)offer:(NSString *)link because:(NSString *)wrong;
- (void)whenActive:(void (^)(void))act;
- (void)picked:(NSString *)to of:(CNContact *)c in:(UIViewController *)picker;
- (void)chooseFrom:(UIViewController *)from then:(void (^)(void))then;
@property (nonatomic, copy) void (^chosen)(void);
@end

static int failed, asked, drafts;
static NSURL *draftFile;
static NSString *draftLink, *offered;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static BOOL until(BOOL (^so)(void)) {
    for (int i = 0; i < 500 && !so(); i++) @autoreleasepool { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; }
    return so();
}
static void instead(SEL sel, id block) { method_setImplementation(class_getInstanceMethod([SovereignSend class], sel), imp_implementationWithBlock(block)); }
static AWEURLModel *copy(NSString *url, double bytes) {
    AWEURLModel *u = [AWEURLModel new];
    u.originURLList = @[[@"https://a.example/first?" stringByAppendingString:url], [NSString stringWithFormat:@"https://b.example/video_mp4/%@", url]];
    u.sizeByte = bytes;
    return u;
}
static AWEAwemeModel *video(double good, double small) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @"7719000000000000014";
    m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    m.video = [AWEVideoModel new];
    m.video.h264URL = good < 0 ? nil : copy(@"h264", good);
    m.video.playURL = small < 0 ? nil : copy(@"hevc", small);
    return m;
}
static NSURL *made(NSString *name, NSData *data) {
    NSURL *u = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [data writeToURL:u atomically:YES];
    return u;
}

int main(void) { @autoreleasepool {
    [SovereignManager registerDefaults];
    [SovereignShare install];
    NSString *link = @"https://www.tiktok.com/@noodle.nook/video/7719000000000000014";

    // --- which copy. The sizes are those of real videos ------------------------
    SovSendFile *f = [SovSendFile fileFor:video(45814957, 12952133)];
    check([f.url.absoluteString hasSuffix:@"h264"] && f.bytes == 45814957, @"the better copy goes, in the format every phone plays");
    f = [SovSendFile fileFor:video(143e6, 38e6)];
    check([f.url.absoluteString hasSuffix:@"hevc"] && f.bytes == 38e6, @"over 100 MB the smaller one goes");
    f = [SovSendFile fileFor:video(300e6, 143e6)];
    check(f && !f.url && f.bytes == 143e6, @"both too big: no file, and the smaller size to say so");
    f = [SovSendFile fileFor:video(-1, 4e6)];
    check([f.url.absoluteString hasSuffix:@"hevc"], @"with only one copy, that one");
    f = [SovSendFile fileFor:video(0, 4e6)];
    check([f.url.absoluteString hasSuffix:@"h264"] && !f.bytes, @"a size TikTok did not give is not guessed");
    check(![SovSendFile fileFor:video(-1, -1)] && ![SovSendFile fileFor:nil], @"no address, nothing to send");
    AWEAwemeModel *m = video(4e6, 1e6);
    m.photoAlbum = NSObject.new;
    check(![SovSendFile fileFor:m], @"not for a photo post");
    m.photoAlbum = nil; m.itemID = @"card_1";
    check(![SovSendFile fileFor:m], @"nor for a card");

    // --- the row, and who ---------------------------------------------------------
    [SovereignSend setPerson:nil];
    m = video(12300000, 1e6);
    NSDictionary *row = [SovereignSend rowFor:m];
    check(![SovereignSend person] && [row[@"title"] isEqual:@"Send to someone"], row[@"detail"]);
    [SovereignSend setPerson:@{@"name": @"Robin", @"to": @"+1 555 0100"}];
    row = [SovereignSend rowFor:m];
    check([row[@"title"] isEqual:@"Send to Robin"] && [row[@"detail"] containsString:@"12.3 MB"], row[@"detail"]);
    row = [SovereignSend rowFor:video(300e6, 143e6)];
    check([row[@"detail"] isEqual:@"This video is 143 MB, which is too big for Messages. Your message has the link instead."], row[@"detail"]);
    check([[[SovereignShare rowsFor:m] firstObject][@"title"] isEqual:@"Send to Robin"], @"first on the sheet");
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *folder = [docs stringByAppendingPathComponent:@"Sovereign/send"];
    id out = nil;
    [[NSURL fileURLWithPath:folder] getResourceValue:&out forKey:NSURLIsExcludedFromBackupKey error:nil];
    check([out boolValue], @"the folder is left out of backups");
    check(![[NSUserDefaults.standardUserDefaults dictionaryRepresentation].description containsString:@"555"], @"the number is not in the settings");
    [SovereignFiles tidy];
    check([SovereignSend person] != nil, @"clearing downloads at launch does not forget them");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_player_send"];
    check(![SovereignSend rowFor:m], @"off means no row");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_player_send"];
    NSDictionary *who = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([g.title isEqual:@"Playing and saving"]) for (NSDictionary *r in g.rows) if ([r[@"title"] isEqual:@"Who videos go to"]) who = r;
    check([((NSString *(^)(void))who[@"value"])() isEqual:@"Robin"], @"the settings row says who");

    CNMutableContact *c = [CNMutableContact new];
    check([[SovereignSend nameOf:c or:@"+1 555 0100"] isEqual:@"+1 555 0100"], @"no name: the number");
    c.givenName = @"Roberta"; c.familyName = @"Lee";
    check([[SovereignSend nameOf:c or:@"x"] isEqual:@"Roberta"], @"a first name");
    c.nickname = @"Bobbie";
    check([[SovereignSend nameOf:c or:@"x"] isEqual:@"Bobbie"], @"or what you call them");
    __block int went = 0;
    [SovereignSend shared].chosen = ^{ went++; };
    [[SovereignSend shared] picked:@"+1 555 0199" of:c in:nil];
    check([[SovereignSend person] isEqual:(@{@"name": @"Bobbie", @"to": @"+1 555 0199"})] && went == 1, @"a choice is kept, and goes on");
    [[SovereignSend shared] picked:nil of:c in:nil];
    check([[SovereignSend person][@"name"] isEqual:@"Bobbie"], @"an empty line changes nothing");
    [@{@"name": @"X"} writeToURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"person.plist"]] error:nil];
    check(![SovereignSend person], @"half a file is nobody");

    // --- getting it. Apple's screens are replaced by notes of what they are asked ---
    instead(@selector(draftWith:link:), ^(id me, NSURL *file, NSString *l) { drafts++; draftFile = file; draftLink = l; });
    instead(@selector(offer:because:), ^(id me, NSString *l, NSString *why) { offered = why; });
    instead(@selector(whenActive:), ^(id me, void (^act)(void)) { act(); });       // no app here, so never in front
    instead(@selector(chooseFrom:then:), ^(id me, id from, void (^then)(void)) { asked++; [SovereignSend setPerson:@{@"name": @"Robin", @"to": @"1"}]; then(); });
    const char mp4[] = "\0\0\0\x1c" "ftypisom" "\0\0\2\0" "isomiso2mp41";
    NSURL *good = made(@"good", [NSData dataWithBytes:mp4 length:sizeof mp4]), *page = made(@"page", [@"<html>403 Forbidden</html>" dataUsingEncoding:NSUTF8StringEncoding]);
    check([SovereignSend isMovie:good] && ![SovereignSend isMovie:page] && ![SovereignSend isMovie:nil] && ![SovereignSend isMovie:made(@"tiny", [NSData data])], @"a video is told from an error page");

    [[SovereignSend shared] get:good link:link];
    check(until(^{ return (BOOL)(drafts == 1); }) && draftFile && [SovereignSend isMovie:draftFile] && [draftFile.pathExtension isEqual:@"mp4"], @"downloaded, then in the draft");
    [NSFileManager.defaultManager removeItemAtURL:draftFile error:nil];
    [[SovereignSend shared] get:page link:link];
    until(^{ return NO; });
    check(drafts == 1 && !offered, @"an error page never gets into a draft");      // found out while it was fetched, and said there
    NSArray *left = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:docs error:nil] pathsMatchingExtensions:@[@"mp4"]];
    check(!left.count, @"and does not stay on the phone");
    offered = nil;
    [[SovereignSend shared] get:[NSURL fileURLWithPath:@"/nowhere/at/all"] link:link];
    until(^{ return (BOOL)(offered || drafts > 1); });
    check(!offered && drafts == 1, @"a download that fails opens nothing");
    draftFile = good;
    [[SovereignSend shared] get:nil link:link];
    check(drafts == 2 && !draftFile && [draftLink isEqual:link], @"too big from the start: the link");

    [SovereignSend setPerson:nil];
    AWEAwemeModel *big = video(300e6, 143e6);
    big.shareURL = [link stringByAppendingString:@"?u_code=e3&_d=f5"];
    [SovereignSend send:big from:nil];
    check(asked == 1 && drafts == 3 && [draftLink isEqual:link], @"with nobody chosen it asks first, and the link has nothing of yours in it");
    [SovereignSend send:big from:nil];
    check(asked == 1 && drafts == 4, @"and only once");
    [SovereignSend setPerson:nil];

    printf("\n%s\n", failed ? "FAILED" : "all passed");
    return failed != 0;
} }
