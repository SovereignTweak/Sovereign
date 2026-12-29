// Small things on profiles and names, each with a switch of its own:
//
//   Thumbnails    likes and the day it was posted, on the videos of a profile
//   Top           how many videos there are
//   Hold          a profile picture to save it, the text under a profile to copy it
//   Longer        a bio of 222 characters, a comment of 500
//   On a video    the @name instead of the display name, and the flag of the country
//
// Everything here is drawn again when one of its switches changes, so nothing stays behind.
#import <UIKit/UIKit.h>

NSString *SovShortCount(long long n, NSLocale *locale);       // "1.2K", "3.4M", and what they write elsewhere
NSString *SovShortDate(NSDate *date, NSLocale *locale);       // "12/5/26"
NSString *SovFlag(NSString *region);                          // nil unless it is a country

@interface SovereignProfiles : NSObject                       // main thread
+ (void)install;

+ (void)thumb:(UICollectionViewCell *)cell model:(id)model;   // each time TikTok gives a cell its video
+ (void)header:(id)root;                                      // a TTKProfileRootComponent

// From TikTok's own recognizers. YES: it was ours, TikTok has nothing to do.
+ (BOOL)heldPictureOf:(id)user by:(UIGestureRecognizer *)hold;
+ (BOOL)heldBio:(UIView *)bio by:(UIGestureRecognizer *)hold;
+ (void)bioOf:(id)component;                                  // remembers whose text it is
+ (void)largePicture:(UIViewController *)page;                // has none, so it gets one

+ (NSInteger)bioLength:(NSInteger)theirs on:(id)page;
+ (NSUInteger)commentLength:(NSUInteger)theirs;

// element: the AWEPlayInteractionAuthorElement of a video
+ (NSString *)name:(NSString *)theirs on:(id)element;
+ (void)flagOn:(id)element;

// Where the number of videos goes: after Likes, if the numbers stand at the edge and there is room.
+ (CGRect)columnFor:(CGSize)size after:(NSArray<NSValue *> *)stats in:(CGRect)area taken:(NSArray<NSValue *> *)taken rightToLeft:(BOOL)rtl;
// Else under the picture, else at the edge beside it, and only
// where nothing else is. CGRectNull if there is no such place.
+ (CGRect)placeFor:(CGSize)size picture:(CGRect)picture in:(CGRect)area taken:(NSArray<NSValue *> *)taken rightToLeft:(BOOL)rtl;
@end
