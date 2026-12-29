// Get to the point: where a video that talks for minutes says the one thing it is about.
//
//   SovPoint         the answer: one sentence, the second at which it is said, a few moments
//   SovereignPoint   asks the language model in the phone (mind/SovereignMind.swift)
//   SovPointScreen   shows it, over the video; a tap jumps
//
// The model reads the captions that "What was said" has already fetched. Nothing is sent
// anywhere. Phones without Apple Intelligence never see any of it.
#import <UIKit/UIKit.h>
@class SovSaidLine;

@interface SovPlace : NSObject
@property (nonatomic) double at;                         // seconds
@property (nonatomic, copy) NSString *title;
@end

@interface SovPoint : NSObject
@property (nonatomic, copy) NSString *gist;              // gives it away, in one sentence
@property (nonatomic) double at;                         // where that is said. -1: nowhere in particular
@property (nonatomic, copy) NSString *quote;             // what is really said there, to judge it by
@property (nonatomic, copy) NSArray<SovPlace *> *moments;   // in order
// The captions in a few parts, about equally long: the model says what happens in each before it
// says what it comes down to. Asked for the sentence alone it got a story wrong (it made the
// man who had vanished the killer). Any thread.
+ (NSArray<NSArray<SovSaidLine *> *> *)partsOf:(NSArray<SovSaidLine *> *)lines;
+ (NSArray<NSString *> *)textsFor:(NSArray<NSArray<SovSaidLine *> *> *)parts;      // as many as it takes to ask, numbered through
+ (instancetype)pointFrom:(NSString *)answer parts:(NSArray<NSArray<SovSaidLine *> *> *)parts;   // nil if it makes no sense
// Where that is said: by the words both have, a rare one counting more. The model names a
// line as well, but nearly always the last one. A question, and what comes early, counts
// less: that is where the answer is promised. -1: nowhere.
+ (NSInteger)lineFor:(NSString *)sentence in:(NSArray<SovSaidLine *> *)lines;
+ (instancetype)join:(NSArray<SovPoint *> *)parts;
@end

@interface SovereignPoint : NSObject
+ (void)install;                                         // the switch and the menu action; from %ctor
+ (BOOL)canAsk;                                          // the model is there and ready. Loads it the first time
+ (NSString *)whyNot;                                    // in words, for the settings. nil: it is ready
+ (BOOL)suits:(id)model;                                 // long enough, and somebody talks
+ (void)find:(id)model then:(void (^)(SovPoint *point, NSString *problem))done;    // main thread
// One question to the model, one answer in words. asker: replaced in tests.
+ (void)ask:(NSString *)prompt instructions:(NSString *)how then:(void (^)(NSString *answer, NSString *problem))done;
@property (class, nonatomic, copy) void (^asker)(NSString *prompt, void (^done)(NSString *answer, NSString *problem));
@end

// Lines that breathe while the model reads.
@interface SovPointWait : UIView
@end

@interface SovPointScreen : UIViewController
+ (void)presentFrom:(UIViewController *)from model:(id)model;
@end
