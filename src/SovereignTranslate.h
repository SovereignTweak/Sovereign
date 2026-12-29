// Translate, on this phone.
//
// TikTok took the "Translate" under a comment away from many people, but all of it is still in the
// app: the button, "See original", the heights. SovereignTranslate.x lets it out again, and gives
// TikTok's own list the answer that it would have asked its server for. The answer comes from the
// translator in the iPhone (mind/SovereignMind.swift), or from its language model if that is all
// there is. The words are not sent anywhere.
//
// "What was said" and the notes have a button for the whole text.
#import <UIKit/UIKit.h>

@interface SovereignTranslate : NSObject
+ (void)install;                                          // the switch; from %ctor
+ (BOOL)on;
+ (void)look;                                             // ask the phone which languages it can do. Again when you come back

#pragma mark Which language. Any thread.
+ (NSString *)languageOf:(NSString *)text;                // "es", "zh-Hans"; nil if not sure. Hindi in Latin letters is "hi"
+ (NSString *)foreign:(NSString *)text;                   // the same, but nil for what you read: the phone's languages and TikTok's
+ (BOOL)can:(NSString *)language;                         // this phone, by itself
+ (NSString *)nameOf:(NSString *)language;                // "Spanish"
+ (NSString *)target;

// each: one by one, in order, as they are done. A text it could not do keeps its own words.
// problem: in words, if none of them worked. Main thread.
+ (void)translate:(NSArray<NSString *> *)texts from:(NSArray<NSString *> *)languages to:(NSString *)target
             each:(void (^)(NSUInteger i, NSString *text))each then:(void (^)(NSString *problem))done;

#pragma mark TikTok's comments
+ (BOOL)offers:(id)comment;                               // AWECommentModel. Any thread
+ (BOOL)draws;                                            // the label is ours to show: TikTok has no other way to it here
// Instead of TikTok's request. rest: asks TikTok after all, for these; only comments TikTok itself
// has a button for and this phone cannot do. NO: nothing here for us.
+ (BOOL)answer:(NSArray *)comments infos:(NSArray *)infos to:(NSString *)target
          rest:(void (^)(NSArray *comments, NSArray *infos, id done))rest done:(void (^)(NSArray *contents, NSNumber *status, NSError *error))done;

// Replaced in tests: one text at a time; and what the phone can do ("here", "model").
@property (class, nonatomic, copy) void (^translator)(NSString *text, NSString *from, NSString *to, void (^done)(NSString *text, NSString *why));
@property (class, atomic, copy) NSDictionary<NSString *, NSString *> *abilities;
@end

// "Translate", "4 of 12", "Original": for a text of many lines, in the bar of its screen.
@interface SovTranslateItem : UIBarButtonItem
@property (nonatomic, readonly) BOOL shows;               // the translation
@property (nonatomic, copy) void (^onChange)(NSArray<NSString *> *lines);   // to show now, as many as there were
// nil if you read it, if it is not sure, or if the switch is off. A language the phone cannot do says so when tapped.
+ (instancetype)itemFor:(NSArray<NSString *> *)lines;
- (void)tap;
@end
