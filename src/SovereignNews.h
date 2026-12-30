// Whether there is a newer Sovereign. Nobody who sideloads an app hears about updates otherwise.
//
// Once a day, while TikTok is open, it asks GitHub for the newest release. The request says "Sovereign" and
// nothing else, so GitHub learns an IP address and nothing about the phone, the account or this version.
// If there is one, the crown gets a blue badge until its menu was opened once, or for three days.
// It never downloads anything: the link leads to the release page, always the same one, whatever the answer says.
//
// At the same time it reads news.json at the top of the public repository, for the rare thing everybody should
// know ("Don't update TikTok yet"). The first one that fits is shown the same way, and goes once it was read:
//   {"announcements": [{"id": "2027-01-tiktok49", "title": "Don't update TikTok yet", "text": "One or two sentences.",
//                       "until": "2027-02-01", "upTo": "1.0.1", "link": "https://github.com/SovereignTweak/Sovereign/issues/12"}]}
// id, title and until (the last day, two months away at most) have to be there. upTo: only for this version and older ones.
// Links lead to that repository or nowhere.
#import <UIKit/UIKit.h>

extern NSString *const SovVersion;                        // this one. The same as in `control`
extern NSNotificationName const SovNewsNotification;      // something about it changed; main thread

@interface SovAnnouncement : NSObject
@property (nonatomic, readonly, copy) NSString *ident, *title, *text;      // text may be nil
@property (nonatomic, readonly, copy) NSURL *link;                         // or nil
@end

@interface SovereignNews : NSObject
+ (instancetype)shared;
+ (void)install;
+ (BOOL)on;
+ (NSArray<NSDictionary *> *)rows;                        // the switch, for the section about the button
+ (BOOL)is:(NSString *)version newerThan:(NSString *)other;      // "1.10" is newer than "1.9"
@property (nonatomic, readonly, copy) NSString *newer;    // "1.0.2", or nil when this is the newest we know of
@property (nonatomic, readonly, copy) NSString *line;     // what is new in it, in one line, or nil
@property (nonatomic, readonly, strong) SovAnnouncement *announcement;     // to be read, or nil
- (void)read:(SovAnnouncement *)a from:(UIViewController *)from;           // shows all of it, once
@property (nonatomic, readonly) BOOL unseen;              // one of the two is worth a badge
@property (nonatomic, readonly, strong) NSDate *asked;    // when GitHub last answered
- (void)seen;                                             // the menu was open
- (void)freshen;                                          // asks if it is time to
- (void)look:(void (^)(BOOL answered))then;               // asks now, also when it is switched off; main queue
- (void)open;                                             // the release page

@property (nonatomic, copy) NSDate *(^clock)(void);       // in tests
@property (nonatomic, copy) void (^fetch)(NSURL *url, void (^then)(id json));   // in tests; then may come on any queue
@end
