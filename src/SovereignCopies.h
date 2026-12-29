// Posts that TikTok treats as the same video.
//
// Every post comes with a groupID. TikTok's own duplicate filter compares that and
// nothing else (-[AWEHotListDataController hitGroupIdDedupFilterForOld:andNew:] in
// 48.3.0: groupID, or itemID when it is empty; never for ads and LIVEs), but only
// among the videos it has loaded. Here it is remembered with your watch history.
//
// groupIDLists is left alone: the app only sends it back with its statistics, as
// group_id_list_a and group_id_list_b, and compares nothing with it.
//
// It means "the same video to TikTok". It does not say who made it, or that anyone
// took it from anyone, so neither does Sovereign.
#import "SovereignJournal.h"

@interface SovereignCopies : NSObject
+ (instancetype)shared;
+ (void)install;                                  // the switch, its settings rows, the history column; from %ctor
// The number of the group, or 0: an ad, a LIVE, a card or something without a number
// of its own. A post without a usable group is a group of one, as in TikTok's filter.
+ (unsigned long long)groupOf:(id)model;

#pragma mark For the feed
// "feed.copy", or nil. Only for pages that are being loaded, like "feed.seen". Never
// for the one of its group you saw last, so going back to a video is safe. Any thread.
- (SovereignReason *)reasonToDrop:(id)model;
- (void)forget:(NSString *)itemID;                // nil: everything
@property (readonly) NSUInteger count;            // groups in memory

#pragma mark For About this video
// Copies in your history, the last one you saw first. Empty with Remember videos off.
+ (void)seenCopiesOf:(id)model then:(void (^)(NSArray<SovJournalEntry *> *seen))done;
// Rows are @[label, value], or @[label, value, SovJournalEntry] for one that can be opened.
+ (NSArray<NSArray *> *)copiesOf:(id)model seen:(NSArray<SovJournalEntry *> *)seen now:(NSDate *)now;
+ (NSArray<NSArray *> *)howItWasMade:(id)model;
@end
