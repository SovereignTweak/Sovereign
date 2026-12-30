// Files from TikTok's servers: fetching them, and where they go then.
#import <UIKit/UIKit.h>

@interface SovDownload : NSObject
// All of them at once. part: 0 to 1, over all of them. done: once, with the files in the order
// of the addresses and without the ones that failed; nil if none came. They lie in a folder of our own,
// end in `extension`, and are ours to move. Everything on the main thread. It keeps itself alive.
+ (instancetype)get:(NSArray<NSURL *> *)addresses extension:(NSString *)extension
               part:(void (^)(double part))part done:(void (^)(NSArray<NSURL *> *files))done;
- (void)cancel;                                                   // done is not called any more
@end

@interface SovereignFiles : NSObject
+ (void)keep:(NSArray<NSURL *> *)files then:(void (^)(NSString *problem))then;   // in Photos. nil: all of them are there. Main thread
+ (void)share:(NSArray *)things from:(UIViewController *)from;    // the usual sheet; files, or an address
+ (NSURL *)file:(NSData *)data as:(NSString *)name;               // in that folder, under this very name. nil: it did not work. Any thread
+ (void)tidy;                                                     // at launch: what earlier downloads left behind
@end
