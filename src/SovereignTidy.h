// Two things TikTok puts on top of what you came to see.
//
//   The creator's own caption. On videos the server picks, "more" does not open the caption
//   over the video any more: it opens a sheet with an AI overview. TikTok asks one question
//   before it does that, and here the answer is no, as it is for every other video.
//
//   Coins and rewards. The coin that floats over videos, its pop-ups, banners and badges are
//   all fed by one list from the server. They are told that there is nothing for them, which
//   is what everybody hears who is not part of a campaign.
#import <Foundation/Foundation.h>

@interface SovereignTidy : NSObject
+ (void)install;                         // defaults and settings rows; from %ctor
+ (BOOL)ownCaption;
+ (BOOL)ownCaptionOf:(id)model;           // the same, but not for an ad
+ (BOOL)holdsBack:(id)observer;          // one of the coin's own, and they are switched off
@end
