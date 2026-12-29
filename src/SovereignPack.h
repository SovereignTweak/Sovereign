// Pack for a flight: hours of videos that play without a network.
//
// TikTok keeps offline videos of its own and For You plays them by itself when there is no
// network (tried in airplane mode on 2026-12-28). So nothing here plays anything. It chooses,
// puts what it chose into TikTok's store, sees to it that it arrives, and keeps TikTok from
// throwing it away before the trip is over.
//
//   SovPackPace     how long this person stays with a video, by its length
//   SovPackTrip     what was packed for how many hours, and what became of it; a file
//   SovShelf        TikTok's store: put, look, take out
//   SovereignPack   the packing: ask for videos, choose, one after the other, until it is enough
#import <UIKit/UIKit.h>

#pragma mark - The sum

@interface SovPackPace : NSObject
// @[length, seconds] of the videos that were on screen, newest first. With fewer than sixty it
// is what one person did in 236 videos.
+ (instancetype)paceFrom:(NSArray<NSArray *> *)rows;
- (double)stayFor:(double)length;                           // seconds
@property (nonatomic, readonly) double perVideo;            // seconds
- (NSInteger)videosFor:(double)hours;
- (double)bytesFor:(double)hours;
@end

#pragma mark - A trip

typedef NS_ENUM(NSInteger, SovPackedState) { SovPackedAsked, SovPackedThere, SovPackedFailed };

@interface SovPacked : NSObject
@property (nonatomic, copy) NSString *item, *who, *words, *from, *said;      // from: "foryou", "later", "people"; said: its captions
@property (nonatomic) double length, stay, bytes;
@property (nonatomic) SovPackedState state;
@property (nonatomic) BOOL watched;
@property (nonatomic) NSTimeInterval asked, at;              // on its way since; packed
@property (nonatomic) NSInteger tries;
@end

typedef NS_ENUM(NSInteger, SovPackState) { SovPackIdle, SovPackBusy, SovPackDone };

@interface SovPackTrip : NSObject
@property (nonatomic) double hours;
@property (nonatomic) BOOL later, people;                   // these go in as well
@property (nonatomic) BOOL always;                          // no trip: what is always there, see -tend
@property (nonatomic, strong) NSDate *made, *left, *landed; // left: the network was gone for the first time
@property (nonatomic) BOOL done;                            // it is enough, or somebody said so
@property (nonatomic, readonly) NSMutableArray<SovPacked *> *videos;     // in the order they play
- (double)ready;                                            // seconds of watching that have arrived
- (double)share;                                            // of what was asked for, 0 to 1
- (NSInteger)there;
- (NSInteger)watched;
- (double)bytes;
- (double)secondsLeft;                                      // of watching, among what has not been watched
- (SovPacked *)video:(NSString *)item;
- (NSDictionary *)plain;
+ (instancetype)from:(NSDictionary *)plain;
@end

#pragma mark - TikTok's store

@protocol SovShelf <NSObject>
- (NSString *)problem;                                      // why nothing can be packed, in words, or nil
- (NSInteger)network;                                       // 0 none, 1 Wi-Fi, 2 cellular
- (double)room;                                             // free bytes on the phone
- (double)put:(id)model;                                    // how many bytes it will be, about; 0: it cannot be
- (void)order;                                               // have it count the scores again
- (NSString *)packed:(id)model;                              // it is on its way: its captions too. Their number, or nil
- (void)cleared:(NSArray<NSString *> *)words;                // those are not needed any more
- (BOOL)easy;                                                // the network costs nothing and the battery is fine
- (void)push:(NSInteger)atOnce;                              // TikTok holds its queue back for a quiet moment. Not now
- (void)rest;                                               // and from now on again
- (BOOL)has:(NSString *)item;                               // listed
- (double)there:(NSString *)item;                           // its bytes when it has arrived, else 0
- (BOOL)watched:(NSString *)item;
- (void)take:(NSArray<NSString *> *)items;
- (void)ask:(void (^)(NSArray *models, NSString *problem))done;           // videos TikTok would pack. Main thread
- (void)full:(NSArray *)models then:(void (^)(NSArray *models))done;      // the same ones, with every quality they come in
@end

@interface SovTikTokShelf : NSObject <SovShelf>
+ (NSArray *)gears:(NSArray *)all;                          // the one to keep, in a list; for tests
@end

#pragma mark - Packing

extern NSNotificationName const SovPackChangedNotification;  // main thread, about once a second while it packs

@interface SovereignPack : NSObject                          // main thread
+ (instancetype)shared;
+ (void)install;
- (instancetype)initWithFile:(NSString *)path shelf:(id<SovShelf>)shelf;
@property (nonatomic, strong) id<SovShelf> shelf;
@property (nonatomic, readonly) SovPackTrip *trip;           // or nil
@property (nonatomic, readonly) SovPackState state;
@property (nonatomic, readonly) NSString *waiting;           // why it does not go on right now, in words
@property (nonatomic, readonly) double secondsToGo;          // of packing; -1 while nobody can say
@property (nonatomic, readonly) SovPackPace *pace;
@property (nonatomic) BOOL cellular;                         // for this trip. Asked every time
- (void)learn:(void (^)(void))done;                          // the pace, from the history
- (void)start:(double)hours later:(BOOL)later people:(BOOL)people;
- (void)enough;                                              // stop here and keep what there is
- (void)drop;                                                // the trip is over: free the space
- (void)tend;                                                // keeps some ready without anybody asking
+ (BOOL)always;
- (void)keep;                                                // landed, and there is another flight
- (void)tick;                                                // once a second
- (void)look;                                                // what has been watched, what has gone
- (void)shown:(NSString *)item;                              // this one came up; or nil. Also notices takeoff and landing
@property (nonatomic, copy) NSTimeInterval (^clock)(void);   // for tests

- (NSString *)left;                                          // "3 h 10 left" in the air, for the crown; else nil

// For SovereignPack.x. Any thread.
+ (BOOL)holds:(NSString *)item;                              // in the pack of a trip that is not over
+ (BOOL)packing;                                             // right now
+ (NSInteger)held;                                           // how many of them are in TikTok's store
+ (double)rankOf:(NSString *)item;                           // TikTok plays the highest score first; -1: not ours
+ (NSDictionary *)ranked:(NSDictionary *)scores items:(NSArray *)items;      // with ours among them
+ (NSArray *)without:(NSArray *)entries;                     // AWEOfflineVideoDirectoryModel, without ours
@end
