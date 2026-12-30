// Locked goes on, left stops.
//   tests/run.sh background
#import "../src/SovereignBackground.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignPlayer.h"
#import <UIKit/UIKit.h>

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void run(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }

@interface FakePlayer : NSObject @property BOOL isPlaying; @end
@implementation FakePlayer
- (void)play { self.isPlaying = YES; }
- (void)pause { self.isPlaying = NO; }
- (id)model { return nil; }
- (void)setVolumn:(double)v {}
- (double)playbackRate { return 1; }
- (double)currentPlaybackTime { return 1; }
- (double)duration { return 30; }
@end
@interface FakeWindow : NSObject @property BOOL isPictureInPictureActive; @end
@implementation FakeWindow @end

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    [ud registerDefaults:@{@"sov_bg_away": @NO}];
    FakePlayer *p = [FakePlayer new];
    [[SovereignPlayer shared] setValue:p forKey:@"player"];
    SovereignBackground *b = [SovereignBackground shared];
    __block BOOL locked = NO, away = NO;
    __block double touch = 0.3;
    b.locked = ^{ return locked; }; b.away = ^{ return away; }; b.pause = 0.05; b.sinceTouch = ^{ return touch; };
    __block BOOL loud = NO; b.outLoud = ^{ return loud; };
    void (^leave)(void) = ^{ p.isPlaying = YES; away = YES; [b left]; run(0.12); };
    void (^back)(void) = ^{ away = NO; [b back]; };

    leave(); check(!p.isPlaying, @"to another app: it stops");
    back(); check(p.isPlaying, @"and goes on when you are back");
    locked = YES; leave(); check(p.isPlaying, @"locked: it goes on");
    locked = NO; [b lockChanged:NO]; run(1.7); check(!p.isPlaying, @"unlocked into something else: it stops");
    back(); check(p.isPlaying, @"and goes on in TikTok");
    leave(); p.isPlaying = YES; [b gone]; run(0.12); check(!p.isPlaying, @"something played on the way out: stopped too"); back();
    leave(); locked = YES; [b lockChanged:YES]; [b gone]; run(0.12); check(p.isPlaying, @"locked, but iOS said so late: it was wrong to stop");
    locked = NO; [b lockChanged:NO]; back(); run(1.7); check(p.isPlaying, @"unlocked into TikTok: it never stops");
    p.isPlaying = YES; away = YES; [b left]; back(); run(0.12); check(p.isPlaying, @"gone for a blink: nothing");
    p.isPlaying = YES; away = YES; [b left]; run(0.03); [b gone]; run(0.03); check(!p.isPlaying, @"reaching the background does not put it off"); back();
    away = YES; p.isPlaying = NO; [b left]; run(0.12); back(); check(!p.isPlaying, @"paused by you stays paused");
    touch = 20; p.isPlaying = YES; away = YES; [b left]; run(0.3); check(p.isPlaying, @"no finger: it may be the side button, so it plays on");
    locked = YES; [b lockChanged:YES]; [b gone]; run(2); check(p.isPlaying, @"it was, and there was no gap"); locked = NO; back();
    p.isPlaying = YES; away = YES; [b left]; run(0.1); [b gone]; run(0.12); check(!p.isPlaying, @"no finger and no lock: it stops in the background"); back();
    p.isPlaying = YES; away = YES; [b left]; run(2.2); check(!p.isPlaying, @"or after two seconds of something else in front"); back(); touch = 0.3;
    // without headphones the side button means enough
    loud = YES; locked = YES; leave(); check(!p.isPlaying, @"locked on the speaker: it stops"); locked = NO; back(); check(p.isPlaying, @"and goes on in TikTok");
    touch = 20; p.isPlaying = YES; away = YES; [b left]; run(0.1); locked = YES; [b lockChanged:YES]; check(!p.isPlaying, @"at once, not after two seconds");
    p.isPlaying = YES; [b gone]; run(0.12); check(!p.isPlaying, @"nothing starts by itself on the way");
    run(0.1); p.isPlaying = YES; run(0.3); check(p.isPlaying, @"play on the lock screen plays"); locked = NO; back(); touch = 0.3;
    [ud setBool:YES forKey:@"sov_bg_speaker"]; locked = YES; leave(); check(p.isPlaying, @"unless somebody wants the speaker, too"); locked = NO; back(); [ud removeObjectForKey:@"sov_bg_speaker"];
    loud = NO;
    FakeWindow *w = [FakeWindow new]; w.isPictureInPictureActive = YES; [b madePictureInPicture:w];
    leave(); check(p.isPlaying, @"in its small window it goes on"); back();
    w.isPictureInPictureActive = NO;
    [ud setBool:YES forKey:@"sov_bg_away"]; leave(); check(p.isPlaying, @"with \"And in other apps\" on it goes on"); back();
    [ud setBool:NO forKey:@"sov_bg_away"]; [ud setBool:NO forKey:@"sov_bg_audio"]; leave(); check(p.isPlaying, @"switched off, it is all TikTok's"); back();
    printf(failed ? "\n%d FAILED\n" : "\nall good\n", failed);
    return failed != 0;
} }
