// Does everything Sovereign relies on exist in this TikTok?
//
// Two sources: the hook list written by re/hooklist.py, looked up in the running
// app, and the "no property" lines the inspector collects when a read fails.
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SovHealthState) { SovHealthGood, SovHealthPart, SovHealthGone };

@interface SovHealthItem : NSObject
@property (nonatomic, copy) NSString *title;           // "Block Shop cards"
@property (nonatomic) NSInteger found, total;
@property (nonatomic, copy) NSArray<NSString *> *missing;   // "TTKMainOwnPlayer -enableHDR10"
@property (nonatomic) BOOL used;                       // its switch is on, or it has none
@property (nonatomic, readonly) SovHealthState state;
@end

@interface SovHomeHealth : NSObject
@property (nonatomic, copy) NSArray<SovHealthItem *> *items;      // worst first
@property (nonatomic, copy) NSArray<NSString *> *unread;          // "commerceModel on AWEAwemeModel"
@property (nonatomic, copy) NSString *version;                    // TikTok's
+ (instancetype)check;
+ (instancetype)checkHooks:(NSArray<NSString *> *)hooks log:(NSString *)log;
+ (NSArray<NSString *> *)hooks;                                   // the written list
- (NSArray<SovHealthItem *> *)broken;
- (NSString *)verdict;                                            // one plain sentence
- (NSString *)report;                                             // everything, for pasting
@end

extern NSString *const SovBuiltFor;   // the TikTok version this Sovereign was checked against
