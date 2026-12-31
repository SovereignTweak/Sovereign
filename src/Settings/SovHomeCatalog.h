// Every Sovereign switch, in plain words, and what can be done with all of them
// at once: search, presets, conflicts, backup.
//
// A row is a dictionary:
//   @"key"      the NSUserDefaults key. Keys never change; only the words do
//   @"title", @"detail"
//   @"was"      older names, so a search for one still finds the row
//   @"also"     older keys that do exactly the same, kept in step with @"key"
//   @"risk"     what can go wrong. Shown while it is on, asked before it goes on
//   @"note"     worth knowing while it is on
//   @"noteOff"  worth knowing while it is off
//   @"needs"    does nothing unless this other switch is on
//   @"yields"   waits while this other switch is on, which does the same job
//   @"skip"     why "Everything on" leaves it alone
//   @"yours"    a personal choice: no preset touches it. @"keep": "Just the ads" doesn't
//   @"choices"  @[@[title, value], ...] instead of a switch, with @"default"
//   @"text"     a placeholder: the row is a text field. @"number": digits only
//   @"filled"   an older list: shown only while there is something in it
//   @"action"   ^(UIViewController *from): the row leads to a screen, or, with
//   @"style"    @"plain" acts at once, @"destructive" deletes something
//   @"value"    text on the right, or a block that returns it
#import <UIKit/UIKit.h>

typedef NSDictionary<NSString *, id> SovHomeRow;

@interface SovHomeGroup : NSObject
@property (nonatomic, copy) NSString *title, *symbol, *summary;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;   // @{@"title", @"rows", @"footer"}
- (NSArray<SovHomeRow *> *)rows;
@end

// One setting that is about to change, or could.
@interface SovHomeChange : NSObject
@property (nonatomic, copy) NSString *key, *title, *detail;       // title: nil for a value no switch shows
@property (nonatomic, copy) id value;                             // NSNull: as if it was never set
@property (nonatomic) BOOL turnsOn, turnsOff;                     // neither: some other value changes
@property (nonatomic) BOOL skipped;                               // the user unticked it
@end

extern NSString *const SovHomeRulesKey;

@interface SovHomeCatalog : NSObject
+ (NSArray<SovHomeGroup *> *)groups;                  // built-in rows plus whatever modules registered
+ (SovHomeRow *)rowForKey:(NSString *)key;
+ (SovHomeRow *)rowTitled:(NSString *)title;          // one that has no key, like "Find a video"
+ (NSString *)titleForKey:(NSString *)key;
+ (NSArray<NSDictionary *> *)search:(NSString *)text; // @{@"title": group, @"rows"}, only groups with a match

// What is stored, even while Sovereign is switched off as a whole.
+ (BOOL)isOn:(NSString *)key;
+ (NSString *)waitsFor:(SovHomeRow *)row;             // the switch to turn on first, or nil. What that one needs counts, too
+ (void)set:(BOOL)on row:(SovHomeRow *)row;
+ (void)write:(NSDictionary<NSString *, id> *)values; // several at once, any kind of value

// Switches working against each other right now.
+ (NSArray<NSDictionary *> *)conflicts;               // @{@"a", @"b", @"text"}: keys
+ (NSString *)conflictFor:(NSString *)key;            // the sentence, or nil
+ (NSString *)rival:(NSString *)key;                  // the other key, or nil

// Presets. Nothing changes until the changes are applied.
+ (NSArray<NSDictionary *> *)presets;                 // @{@"title", @"detail", @"symbol", @"values"}
+ (NSArray<SovHomeChange *> *)changesTo:(NSDictionary *)values;
+ (NSArray<NSDictionary *> *)leftAlone;               // @{@"title", @"why"}: what "Everything on" does not touch
+ (NSDictionary *)defaultValues;                      // how a fresh install starts. Rules and history are not settings
+ (void)apply:(NSArray<SovHomeChange *> *)changes named:(NSString *)name;
+ (NSString *)undoName;                               // the last applied set, nil if there is nothing to undo
+ (void)undo;

// Backup. The file also holds the rules; they come back as the value of
// SovHomeRulesKey, and applying that adds the ones you do not have.
+ (NSDictionary *)snapshot;                           // every setting that has a value
+ (NSData *)backup;
+ (NSDictionary *)readBackup:(NSData *)data error:(NSString **)problem;
@end
