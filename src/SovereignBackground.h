// "Play with the screen off" is for a locked phone. Whoever goes to another app wants it
// quiet, unless they say otherwise. TikTok knows only that it is no longer in front.
#import <Foundation/Foundation.h>

@interface SovereignBackground : NSObject
+ (instancetype)shared;
+ (void)install;
- (void)left;                                       // TikTok is no longer in front
- (void)gone;                                       // and now in the background
- (void)back;                                       // and is in front again
- (void)lockChanged:(BOOL)locked;
- (void)madePictureInPicture:(id)controller;        // AVPictureInPictureController

// Replaced in tests.
@property (nonatomic, copy) BOOL (^locked)(void);
@property (nonatomic, copy) BOOL (^away)(void);     // not in front now
@property (nonatomic, copy) NSTimeInterval (^sinceTouch)(void);   // seconds since a finger was last put on the glass
@property (nonatomic) NSTimeInterval pause;         // before it decides, so that a lock can be told from leaving
@end
