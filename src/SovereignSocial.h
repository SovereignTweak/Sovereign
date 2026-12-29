// What TikTok does with other people behind your back, or before you meant it.
//
//   A follow that did not stick   TikTok says yes, and some seconds later you do not follow them. One quiet line.
//   Before a quick send           one touch sends a video to somebody, and there is no taking it back. One question.
//
// Nothing here follows, sends or reposts. For the follow there is one ordinary request per follow, the one
// TikTok makes itself to show a person, and never more than a few in a minute.
#import <UIKit/UIKit.h>

// Seconds from `now` until it is this follow's turn to be looked at, if the last look is planned for `last`.
// Negative: too many in a row, this one is left alone.
NSTimeInterval SovFollowTurn(NSTimeInterval now, NSTimeInterval last);

// AWEUserModel.followStatus: -1 unknown, 0 not, 1 following, 2 friends, 4 asked a private account.
// That one can say no by itself, so it proves nothing about TikTok.
BOOL SovFollowCounts(NSInteger answered);

@interface SovereignSocial : NSObject        // main thread
+ (instancetype)shared;
+ (void)install;                             // defaults, and TikTok's own news about follows; from %ctor
- (BOOL)listen;                              // NO if TikTok has no such listener any more

// From TikTok's listener. user: an AWEUserModel.
- (void)followed:(id)user status:(NSInteger)status error:(NSError *)error;
- (void)unfollowed:(id)user error:(NSError *)error;

// Before one touch sends something. Runs `go` at once when the switch is off.
// who: an AWEIMShareModel, or anything with a name; may be nil.
+ (void)beforeSendingTo:(id)who go:(dispatch_block_t)go;
// The same in a list with a Send button beside each name: one yes counts until that list is closed.
+ (void)beforeSendingTo:(id)who from:(id)list go:(dispatch_block_t)go;
+ (void)beforeRepost:(dispatch_block_t)go;
+ (BOOL)reposted:(id)aweme by:(id)handler;   // by you, before now. handler: an AWEIMShareRepostActionHandler
+ (NSString *)questionFor:(id)who;
// A comment, which is public. no: when the answer is no.
+ (void)beforePosting:(NSString *)emoji go:(dispatch_block_t)go no:(dispatch_block_t)no;
+ (NSString *)questionForEmoji:(NSString *)emoji;

// Replaced in tests.
@property (nonatomic, copy) void (^later)(NSTimeInterval seconds, dispatch_block_t then);
@property (nonatomic, copy) void (^look)(NSString *uid, void (^then)(id user));     // nil: could not be found out
@property (nonatomic, copy) void (^say)(NSString *text, NSString *detail);
@end

// One line over whatever is on screen. Goes away by itself, or when touched.
@interface SovSocialLine : UIView
- (instancetype)initWithText:(NSString *)text detail:(NSString *)detail;
+ (void)show:(NSString *)text detail:(NSString *)detail in:(UIView *)page;
@property (nonatomic, readonly, copy) NSString *text, *detail;
@end
