#import "SovereignSend.h"
#import "SovereignFiles.h"
#import "SovereignCore.h"
#import "SovereignLinks.h"
#import "SovereignManager.h"
#import "SovereignSave.h"
#import "Settings/SovHomeUI.h"
#import <Contacts/Contacts.h>
#import <ContactsUI/ContactsUI.h>
#import <MessageUI/MessageUI.h>

// The two frameworks only this file needs. TikTok links both itself.
__asm__(".linker_option \"-framework\", \"MessageUI\"");
__asm__(".linker_option \"-framework\", \"ContactsUI\"");
__asm__(".linker_option \"-framework\", \"Contacts\"");

static NSString *const kSend = @"sov_player_send";

// Apple gives no number for a draft; 100 MB is what iMessage is known to stop at. Below it
// Messages does as it likes: for somebody without iMessage it makes a video much smaller.
static const double kMost = 100e6;

#pragma mark - Which copy

@implementation SovSendFile

// AWEVideoModel, each an AWEURLModel with its size in sizeByte. On all 13 videos of the first
// map h264URL was the better one, up to 720p, in the format every phone plays, and 1.3 to
// 92 MB; playURL was HEVC, mostly 540p and about a quarter of the size. Not from
// bitrateModels: more than half of those are split, with the sound in a file of its own.
+ (instancetype)fileFor:(id)aweme {
    if (!sovIsVideo(aweme) || sovIsLive(aweme) || sovValue(aweme, @"photoAlbum")) return nil;
    id video = sovValue(aweme, @"video");
    SovSendFile *f = [self new];
    BOOL any = NO;
    for (id copy in @[sovValue(video, @"h264URL") ?: NSNull.null, sovValue(video, @"playURL") ?: NSNull.null]) {
        NSURL *url = copy == NSNull.null ? nil : [SovereignSave bestURL:copy];
        if (!url) continue;
        id n = sovValue(copy, @"sizeByte");
        double bytes = [n isKindOfClass:[NSNumber class]] && isfinite([n doubleValue]) ? MAX(0, [n doubleValue]) : 0;
        f->_bytes = any && bytes ? MIN(f->_bytes ?: bytes, bytes) : bytes;
        any = YES;
        if (bytes <= kMost) {
            f->_url = url;
            f->_bytes = bytes;
            break;
        }
    }
    return any ? f : nil;
}
@end

#pragma mark - Sending

@interface SovereignSend () <MFMessageComposeViewControllerDelegate, CNContactPickerDelegate>
@property (nonatomic, copy) void (^chosen)(void);     // what to go on with
@property (nonatomic, strong) NSURL *file;            // in the draft on screen
@end

@implementation SovereignSend

+ (instancetype)shared {
    static SovereignSend *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

+ (NSArray<NSDictionary *> *)settingsRows {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kSend: @YES}];
    return @[
        @{@"key": kSend, @"title": @"Send the video in Messages", @"detail": @"Starts a text message with the video in it. You choose when to send it."},
        @{@"title": @"Who videos go to", @"detail": @"Pick the person you usually send videos to. Their name is only saved on your phone.",
          @"value": ^{ return [SovereignSend person][@"name"] ?: @"Nobody picked yet"; },
          @"action": ^(UIViewController *from) { [[SovereignSend shared] askFrom:from]; }},
    ];
}

+ (NSDictionary *)rowFor:(id)aweme {
    SovSendFile *f = [SovereignManager on:kSend] ? [SovSendFile fileFor:aweme] : nil;
    if (!f) return nil;
    NSString *name = [self person][@"name"], *size = f.bytes ? [NSByteCountFormatter stringFromByteCount:(long long)f.bytes countStyle:NSByteCountFormatterCountStyleFile] : nil;
    NSString *detail = !f.url ? [NSString stringWithFormat:@"This video is %@, which is too big for Messages. Your message has the link instead.", size]
                     : !name ? @"Pick who gets your videos. After that, sending one takes a single tap."
                     : size ? [NSString stringWithFormat:@"Puts the video (%@) in a message. You hit send.", size] : @"Puts the video itself in a message. You hit send.";
    return @{@"title": name ? [@"Send to " stringByAppendingString:name] : @"Send to someone", @"detail": detail, @"symbol": @"message",
             @"act": ^(UIViewController *from) { [SovereignSend send:aweme from:from]; }};
}

#pragma mark Who

static NSURL *sovPersonFile(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"Sovereign/send/person.plist"]];
}

+ (NSDictionary *)person {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfURL:sovPersonFile() error:nil];
    return sovString(d, @"name") && sovString(d, @"to") ? d : nil;
}
+ (void)setPerson:(NSDictionary *)person {
    NSURL *file = sovPersonFile(), *folder = file.URLByDeletingLastPathComponent;
    if (!person) {
        [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        return;
    }
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [folder setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    [person writeToURL:file error:nil];
}

- (void)askFrom:(UIViewController *)from {
    NSString *name = [SovereignSend person][@"name"];
    void (^show)(void) = ^{ if ([from isKindOfClass:[SovHomeList class]]) [(SovHomeList *)from rebuild]; };   // the row says who
    if (!name) {
        [self chooseFrom:from then:show];
        return;
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Videos go to %@", name] message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Choose someone else" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self chooseFrom:from then:show]; }]];
    [a addAction:[UIAlertAction actionWithTitle:[@"Forget " stringByAppendingString:name] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [SovereignSend setPerson:nil];
        show();
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

// Apple's own list of contacts. It runs outside TikTok, asks for no permission, and hands
// over the one line that was tapped.
- (void)chooseFrom:(UIViewController *)from then:(void (^)(void))then {
    self.chosen = then;
    CNContactPickerViewController *p = [CNContactPickerViewController new];
    p.delegate = self;
    p.displayedPropertyKeys = @[CNContactPhoneNumbersKey, CNContactEmailAddressesKey];
    p.predicateForEnablingContact = [NSPredicate predicateWithFormat:@"phoneNumbers.@count > 0 OR emailAddresses.@count > 0"];
    p.predicateForSelectionOfContact = [NSPredicate predicateWithFormat:@"phoneNumbers.@count == 1 AND emailAddresses.@count == 0"];
    [from presentViewController:p animated:YES completion:nil];
}

+ (NSString *)nameOf:(CNContact *)c or:(NSString *)to {
    for (NSString *key in @[CNContactNicknameKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey]) {
        NSString *s = [c isKeyAvailable:key] ? sovString(c, key) : nil;
        if (s) return s;
    }
    return to;
}
- (void)contactPicker:(CNContactPickerViewController *)p didSelectContact:(CNContact *)c {
    CNPhoneNumber *n = [c isKeyAvailable:CNContactPhoneNumbersKey] ? c.phoneNumbers.firstObject.value : nil;
    [self picked:n.stringValue of:c in:p];
}
- (void)contactPicker:(CNContactPickerViewController *)p didSelectContactProperty:(CNContactProperty *)line {
    id v = line.value;
    [self picked:[v isKindOfClass:[CNPhoneNumber class]] ? [v stringValue] : [v isKindOfClass:[NSString class]] ? v : nil of:line.contact in:p];
}
- (void)contactPickerDidCancel:(CNContactPickerViewController *)p { self.chosen = nil; }

- (void)picked:(NSString *)to of:(CNContact *)c in:(UIViewController *)picker {
    void (^then)(void) = self.chosen;
    self.chosen = nil;
    if (!to.length) return;
    [SovereignSend setPerson:@{@"name": [SovereignSend nameOf:c or:to], @"to": to}];
    if (then) [self when:picker isGone:then tries:30];
}
// Apple closes its list by itself and does not say when.
- (void)when:(UIViewController *)picker isGone:(void (^)(void))then tries:(NSInteger)n {
    if (!picker.presentingViewController || n == 0) {
        then();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self when:picker isGone:then tries:n - 1]; });
}

#pragma mark The draft

+ (void)send:(id)aweme from:(UIViewController *)from {
    SovereignSend *me = [self shared];
    SovSendFile *f = [SovSendFile fileFor:aweme];
    NSString *link = SovVideoLink(aweme);
    if (!f) return;
    if (![self person]) {
        [me chooseFrom:from then:^{ [me get:f.url link:link]; }];
        return;
    }
    [me get:f.url link:link];
}

- (void)get:(NSURL *)url link:(NSString *)link {
    if (!url) {
        [self draftWith:nil link:link];
        return;
    }
    [SovereignSave fetch:url extension:@"mp4" then:^(NSURL *file) {
        if (!file) return;                                    // it has said so
        double bytes = [[NSFileManager.defaultManager attributesOfItemAtPath:file.path error:nil] fileSize];
        NSString *wrong = ![SovereignSend isMovie:file] ? @"Couldn\u2019t download the video from TikTok" : bytes > kMost ? @"The video is too big for Messages" : nil;
        if (wrong) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        [self whenActive:^{
            if (wrong) [self offer:link because:wrong]; else [self draftWith:file link:link];
        }];
    }];
}
// It was going to be the video, so the link does not take its place without asking.
- (void)offer:(NSString *)link because:(NSString *)wrong {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:wrong message:nil preferredStyle:UIAlertControllerStyleAlert];
    if (link) [a addAction:[UIAlertAction actionWithTitle:@"Send the link instead" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self draftWith:nil link:link]; }]];
    [a addAction:[UIAlertAction actionWithTitle:link ? @"Cancel" : @"OK" style:UIAlertActionStyleCancel handler:nil]];
    [[SovereignSave top] presentViewController:a animated:YES completion:nil];
}

+ (BOOL)isMovie:(NSURL *)file {
    NSFileHandle *h = file ? [NSFileHandle fileHandleForReadingFromURL:file error:nil] : nil;
    NSData *head = [h readDataUpToLength:12 error:nil];
    [h closeFile];
    return head.length == 12 && !memcmp((const char *)head.bytes + 4, "ftyp", 4);
}

// A big one takes long enough to look at something else meanwhile.
- (void)whenActive:(void (^)(void))act {
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        act();
        return;
    }
    __block id token = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        [NSNotificationCenter.defaultCenter removeObserver:token];
        token = nil;
        act();
    }];
}

// file nil: the link has to do.
- (void)draftWith:(NSURL *)file link:(NSString *)link {
    NSString *to = [SovereignSend person][@"to"];
    if (![MFMessageComposeViewController canSendText] || !to) {
        // No Messages on this phone: the usual sheet takes the same file.
        id item = file ?: (id)[NSURL URLWithString:link ?: @""];
        if (item) [SovereignFiles share:@[item] from:[SovereignSave top]];
        return;
    }
    MFMessageComposeViewController *m = [MFMessageComposeViewController new];
    m.messageComposeDelegate = self;
    m.recipients = @[to];
    BOOL in = file && [MFMessageComposeViewController canSendAttachments] && [MFMessageComposeViewController isSupportedAttachmentUTI:@"public.mpeg-4"]
              && [m addAttachmentURL:file withAlternateFilename:@"video.mp4"];
    if (!in) m.body = link;
    self.file = in ? file : nil;
    [[SovereignSave top] presentViewController:m animated:YES completion:nil];
}

- (void)messageComposeViewController:(MFMessageComposeViewController *)m didFinishWithResult:(MessageComposeResult)result {
    // Messages may still be reading a video that is on its way; that one goes at the next launch.
    if (result != MessageComposeResultSent && self.file) [NSFileManager.defaultManager removeItemAtURL:self.file error:nil];
    self.file = nil;
    [m dismissViewControllerAnimated:YES completion:nil];
}
@end
