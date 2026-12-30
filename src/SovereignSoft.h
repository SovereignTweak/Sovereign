// The sound gets softer as the picture loses its color.
//
// What keeps somebody awake in a sound is what is sharp, sudden and loud: hiss and consonants,
// a jump from one video to the next, a shout. So, little by little: the highs go, as if the
// phone lay in the next room; what is loud comes down to what is not; every new video swells
// in instead of starting; left and right move together; and all of it gets quieter. With the
// water it goes under water, and slow waves come in, six a minute.
//
// TikTok's player has a door for this: it hands over the sound of every video before it is
// heard, as TikTok's own quality measurements get it (TTKMediaAudioMetricsComponent). SovereignSoft.x
// goes through it.
#import <Foundation/Foundation.h>

// As TikTok fills it in (-createAudioWrapper, 48.3.0): 40 bytes from malloc, freed by release.
typedef struct {
    void (*open)(void *context, int rate, int channels, int duration);
    void (*process)(void *context, float **sound, int samples, int64_t time);       // one list of samples for each channel, changed in place
    void (*close)(void *context);
    void (*release)(void *context);
    void *context;
} SovAudioWrapper;

BOOL SovSoftWanted(void);                             // the switch, and something it goes with
SovAudioWrapper *SovSoftWrapper(void);               // one for each player, which frees it. NULL: no memory
void SovSoftSet(double amount, double sea);          // 0 to 1, for every player, from any thread. At 0 not a bit is changed
double SovSoftAmount(void);
void SovSoftHurry(BOOL on);                          // changes within half a second instead of three: to compare
// What came through so far, to see from outside that it works.
@interface SovereignSoft : NSObject
+ (NSDictionary *)seen;                              // players, opened, seconds, rate, channels, amount, in and out: the level of the last piece in dB
@end
void SovSoftSettle(void *context);                   // tests: be there at once
