// Sovereign useful comments: the ones that tell you something first, the empty ones last.
//
// TikTok loads comments a page at a time. Every page is put in order once, on its way into
// TikTok's own list and before it can be seen, so nothing that is on screen ever moves.
// Replies hang off their comment by its number and come along by themselves. Nothing is
// asked of TikTok and nothing is taken out of its list: a folded comment has no height
// until its line is tapped.
//
// Only TikTok's normal order is changed. Newest, media and creator stay as they are.
#import <UIKit/UIKit.h>
#import "SovereignCore.h"

#pragma mark - What a comment says

typedef NS_ENUM(NSInteger, SovCommentKind) {
    SovCommentSays,        // something
    SovCommentFirst,       // "first", "im so early"
    SovCommentNames,       // only names of people
    SovCommentEmoji,       // only emoji, a sticker or dots
    SovCommentCopy,        // the same words as another one in this list
    SovCommentPicture,     // only a picture
};

// The words, only for comparing: no names, emoji, dots or accents, small letters, and a
// letter never twice in a row, so that "sooo good" and "so gooood" are the same.
//   extras  TikTok's text extras; the ones with a user are the names, spaces and all
NSString *sovCommentWords(NSString *text, NSArray *extras);
BOOL sovCommentAsks(NSString *text, NSString *words);     // a question, with or without a mark
BOOL sovCommentLinks(NSString *text);
// posted: when the video was, in seconds; 0 if not known. "First" under an old video is an answer.
SovCommentKind sovCommentKind(id comment, NSString *words, double posted);

#pragma mark - One list of comments

@interface SovCommentOrder : NSObject
@property (copy) NSString *creator, *me;                  // user numbers
@property (copy) NSSet<NSString *> *keep;                 // comments TikTok put where they are for a reason
@property double posted;
@property (readonly) BOOL differs;                        // from TikTok's order, or would if it was not chosen
@property (readonly) BOOL current;                        // was put in order under the choices of now
// A new page, in the order to add it in. fresh: it replaces the list. Any thread.
- (NSMutableArray *)page:(NSArray *)page fresh:(BOOL)fresh;
- (NSMutableArray *)again:(NSArray *)list;                // the whole list, after a choice changed
// Folded away at this place, and whether this is the one that has the line.
+ (BOOL)foldedAt:(NSUInteger)i in:(NSArray *)list line:(BOOL *)line;
+ (void)openAt:(NSUInteger)i in:(NSArray *)list;
+ (NSString *)lineAt:(NSUInteger)i in:(NSArray *)list spoken:(NSString **)spoken;   // "5 folded: 3 emoji, 2 tags"
@end

#pragma mark - In TikTok

@interface SovereignUseful : NSObject
+ (void)install;                                          // defaults and settings rows; from %ctor
+ (BOOL)on;                                               // either switch

// TTKCommentListDataController
+ (NSMutableArray *)firstPage:(NSArray *)page of:(id)data;
+ (void)loadsMore:(id)data hidden:(BOOL)hidden;           // hidden: the comments TikTok itself folded
+ (NSArray *)nextPage:(NSArray *)page of:(id)data;

// TTKCommentListControllerComponent. Main thread.
+ (CGFloat)height:(CGFloat)theirs at:(NSIndexPath *)path of:(id)component;
+ (void)shows:(UITableViewCell *)cell at:(NSIndexPath *)path of:(id)component;

// AWECommentListHeaderView. Main thread.
+ (void)laidOut:(UIView *)header;
// Where the button goes, left of the title. CGRectNull if it does not fit.
+ (CGRect)frameFor:(CGFloat)width beside:(CGRect)title in:(CGRect)header taken:(NSArray<NSValue *> *)taken;
@end
