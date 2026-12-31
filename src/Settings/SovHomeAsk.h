// The settings as questions. "How should your feed end?" has three answers, and an answer sets as many
// switches as it takes. The switches themselves stay in SovHomeCatalog; every one is still there under
// "Every setting", and nothing here has a value of its own: what is chosen is read from the switches.
//
// A question is a dictionary:
//   @"ask"      the question
//   @"kind"     @"phones": small moving pictures side by side. @"list": one line each. One answer.
//               @"hide", @"keep": tiles, as many as you like. @"buttons": a video page to tap on. @"rows": just rows
//   @"answers"  for phones and lists: @"title", @"detail" (text, or a block that returns it), @"art" (SovHomePhone.h),
//               @"set": what it writes, @"if": what has to be so for it to be chosen (default: all of @"set"),
//               @"is": a block instead, @"then": rows to show while it is chosen, @"now": for the first screen
//   @"tiles"    @"title", @"symbol", @"set", @"unset", @"key": the one switch behind it, if it is one
//   @"rows"     keys, titles or whole rows, after the answers
//   @"both"     what to say when two answers hold at once
//   @"footer", @"now"  text or a block. now: what this comes to, for the first screen
#import "SovHomeCatalog.h"

@interface SovHomeAsk : NSObject
+ (NSArray<NSDictionary *> *)questionsFor:(NSString *)page;                 // by the title of its group
+ (BOOL)isChosen:(NSDictionary *)answer;                                    // tiles as well
+ (NSArray<NSDictionary *> *)chosen:(NSDictionary *)question;
+ (void)choose:(NSDictionary *)answer;
+ (void)put:(NSDictionary *)tile on:(BOOL)on;
+ (NSString *)words:(id)textOrBlock;
+ (NSArray<SovHomeRow *> *)rows:(NSArray *)list;                            // only what can do something now
+ (NSString *)summaryFor:(NSString *)page;                                  // "Fades after 50 videos. Stops at 11:00 PM."
+ (NSArray<NSDictionary *> *)search:(NSString *)text;                       // @{@"page", @"ask", @"now"}
@end
