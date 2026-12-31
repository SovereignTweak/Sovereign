// The screens behind the Sovereign home screen. They all draw the same rows (see
// SovHomeCatalog.h), plus a few that only screens use:
//   @"symbol", @"color"   an icon in a colored tile. @"glyph": the bare symbol
//   @"push"               ^UIViewController *(void)
//   @"tint"               title color, for buttons
//   @"tick"               @YES / @NO: a checkmark that the action toggles. @"one": it is one of several answers
//   @"dot"                a small colored dot before the title
//   @"cell"               a ready-made cell
#import <UIKit/UIKit.h>
#import "SovHomeCatalog.h"

@class SovHomeHealth, SovHomeToday;

@interface SovHomeList : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong, readonly) UITableView *tableView;
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;
- (NSArray<NSDictionary *> *)build;               // for subclasses: the sections to show
- (void)rebuild;
- (void)setBottomButton:(NSString *)title action:(void (^)(void))action;   // nil title removes it
- (void)say:(NSString *)title message:(NSString *)message;
@end

@interface SovHomeGroupScreen : SovHomeList
- (instancetype)initWithGroup:(NSString *)title;
@end

// Shows what is about to change; changes nothing until the button is pressed.
@interface SovHomeChangesScreen : SovHomeList
- (instancetype)initWithName:(NSString *)name intro:(NSString *)intro changes:(NSArray<SovHomeChange *> *)changes leftAlone:(NSArray<NSDictionary *> *)left;
@end

@interface SovHomePresetsScreen : SovHomeList @end
@interface SovHomeBackupScreen : SovHomeList <UIDocumentPickerDelegate> @end
@interface SovHomeConflictsScreen : SovHomeList @end
@interface SovHomeAboutScreen : SovHomeList @end

@interface SovHomeHealthScreen : SovHomeList
- (instancetype)initWithHealth:(SovHomeHealth *)health;
@end

// Only for when nothing is remembered: the journal has the full list.
@interface SovHomeTodayScreen : SovHomeList
- (instancetype)initWithToday:(SovHomeToday *)today;
@end

UITableViewCell *sovTodayCard(SovHomeToday *today);
