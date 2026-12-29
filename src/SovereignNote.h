// Sovereign note: a video as one tidy note, to copy or to share to Notes.
//
//   sovIngredients   the ingredients with their amounts, if it is a recipe that names them
//   SovNote          the note itself, as plain text
//   SovNoteScreen    what it looks like, with Copy and Share
//
// Nothing is guessed: an ingredient is only listed if it was written in the maker's own
// list, or named together with an amount.
#import <UIKit/UIKit.h>
#import "SovereignSpoken.h"

@interface SovIngredients : NSObject
@property (nonatomic, copy) NSArray<NSString *> *list;    // "2 tablespoons soy sauce", or "For the sauce:"
@property (nonatomic) BOOL listed;                        // the maker's own list, word for word
@end
// nil if there are none, or too few to be sure this is a recipe. Any thread.
SovIngredients *sovIngredients(NSString *caption, NSString *said);

@interface SovNote : NSObject
@property (nonatomic, copy) NSString *caption, *handle, *link;
@property (nonatomic, copy) NSArray<SovSaidLine *> *lines;
@property (nonatomic, readonly) SovIngredients *ingredients;  // read once
@property (nonatomic, readonly) NSString *title;
// @[heading, text], in order. The first has the title and who made it.
@property (nonatomic, readonly) NSArray<NSArray<NSString *> *> *parts;
@property (nonatomic, readonly) NSString *text;
@property (nonatomic, readonly) BOOL empty;               // neither a caption nor words
+ (instancetype)noteFor:(id)model lines:(NSArray<SovSaidLine *> *)lines;
+ (void)noteForItem:(NSString *)item lines:(NSArray<SovSaidLine *> *)lines then:(void (^)(SovNote *note))done;   // from History
+ (BOOL)isOn;
+ (void)install;                                          // the switch; from %ctor
@end

@interface SovNoteScreen : UIViewController
- (instancetype)initWithNote:(SovNote *)note;
@end
