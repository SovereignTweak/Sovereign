#import "SovereignAsk.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import <objc/message.h>

@implementation SovereignAsk

//   AWEUIAlertView +showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:
//                                                                               v72@0:8@16@24@32@40@48@?56@?64
+ (void)key:(NSString *)key back:(BOOL)back ask:(NSString *)question yes:(NSString *)yes go:(dispatch_block_t)go {
    if (back || ![SovereignManager on:key]) { go(); return; }
    static NSTimeInterval asked;                   // people tap a video three and four times: one question
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (asked && now - asked < 0.6) return;
    Class alert = NSClassFromString(@"AWEUIAlertView");
    SEL show = NSSelectorFromString(@"showAlertWithTitle:description:image:actionButtonTitle:cancelButtonTitle:actionBlock:cancelBlock:");
    if (![alert respondsToSelector:show]) { go(); return; }     // better TikTok's way than a heart that does nothing
    asked = now;
    ((void (*)(id, SEL, id, id, id, id, id, id, id))objc_msgSend)(alert, show, question, @"You told Sovereign to ask you first.", nil, yes, @"Cancel", go, nil);
}

+ (void)like:(id)video go:(dispatch_block_t)go {
    [self key:@"sov_askLike" back:sovBool(video, @"userDigged") ask:sovValue(video, @"photoAlbum") ? @"Like this post?" : @"Like this video?" yes:@"Like" go:go];
}

// followStatus: 0 not at all, 1 following, 2 both ways, 4 asked a private account. A tap on
// anything but 0 takes it back.
+ (void)follow:(id)person go:(dispatch_block_t)go {
    NSString *handle = sovString(person, @"customID");
    [self key:@"sov_askFollow" back:sovInteger(person, @"followStatus") != 0 ask:handle ? [NSString stringWithFormat:@"Follow @%@?", handle] : @"Follow this account?" yes:@"Follow" go:go];
}

+ (void)comment:(id)comment dislike:(BOOL)dislike go:(dispatch_block_t)go {
    if (dislike) [self key:@"sov_askCommentDislike" back:sovBool(comment, @"userBuried") ask:@"Dislike this comment?" yes:@"Dislike" go:go];
    else [self key:@"sov_askCommentLike" back:sovBool(comment, @"userDigged") ask:@"Like this comment?" yes:@"Like" go:go];
}
@end
