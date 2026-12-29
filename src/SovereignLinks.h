// Private links: a link you copy or share opens the same thing, and no longer says
// whose phone it came from.
//
// TikTok's servers send every video with a link that already has you in it: u_code is your
// account number in base 23 (the app makes the same one for web pages), and _d is written
// the same way and looks like the number of your phone. Sharing adds user_id, sec_user_id
// and share_link_id, and then swaps all of it for a short link, which keeps them on
// TikTok's side, where taking them off is no longer possible.
#import <Foundation/Foundation.h>

@interface SovereignLinks : NSObject
+ (void)install;                                  // the switch; from %ctor
@end

// The same link without what points back to you. nil if it has to stay as it is: a short
// link, an invitation, something that is not a web address.
NSString *SovCleanLink(NSString *link);
NSURL *SovCleanURL(NSURL *url);                   // the same for an address
NSString *SovOnlyLink(NSString *text);            // what TikTok writes around its one link goes as well
NSString *SovCleanText(NSString *text);           // every link in a piece of text; never nil for text

// The number of the video a TikTok link opens. nil: a short link, or something else.
NSString *SovLinkVideo(NSString *link);
NSString *SovTikTokLinkIn(NSString *text);         // the first one, or nil
NSString *SovVideoLink(id aweme);                 // clean, whatever the switch says; nil without a number
