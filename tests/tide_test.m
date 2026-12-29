// Rising water: it stays water. tests/run.sh tide
#import "../src/SovereignTide.h"
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void run(SovTideView *v, double s) { for (int i = 0; i < s * 60; i++) [v step:1.0 / 60]; }
static double lowest(SovTideView *v) { double m = 0; for (int i = 0; i <= 40; i++) m = MIN(m, [v heightAt:i / 40.0]); return m; }
static double highest(SovTideView *v) { double m = 0; for (int i = 0; i <= 40; i++) m = MAX(m, [v heightAt:i / 40.0]); return m; }
static double mean(SovTideView *v) { double m = 0; for (int i = 0; i < 44; i++) m += [v heightAt:i / 43.0] / 44; return m; }

int main(void) { @autoreleasepool {
    SovTideView *v = [[SovTideView alloc] initWithFrame:CGRectMake(0, 0, 402, 874)];
    v.level = 0.5; v.hurry = 1.5; run(v, 4);
    check(fabs(v.now - 0.5) < 0.01, @"it rises to where it should be");
    check(highest(v) - lowest(v) < 0.5, @"and is flat when nothing moves");
    v.tilt = 0.2; run(v, 6);
    check(fabs([v heightAt:0] - 40.2) < 4 && fabs([v heightAt:1] + 40.2) < 4, [NSString stringWithFormat:@"a tilted phone: level with the ground (%.0f and %.0f)", [v heightAt:0], [v heightAt:1]]);
    check(fabs(mean(v)) < 0.01, @"with no more water than before");
    v.tilt = 0; run(v, 8);
    [v splashAt:0.5 strength:420]; run(v, 0.1);
    double up = highest(v); check(up > 8 && up < 80, [NSString stringWithFormat:@"a swipe makes a wave (%.0f points)", up]);
    run(v, 9); check(highest(v) < 2, [NSString stringWithFormat:@"that calms down (%.1f)", highest(v)]);
    for (int i = 0; i < 400; i++) { [v push:i % 2 ? 9 : -9]; [v splashAt:0 strength:4000]; [v step:0.5]; }
    check(isfinite(highest(v)) && highest(v) <= 440 && lowest(v) >= -440, @"shaken wildly it stays in the glass");
    v.tilt = NAN; v.level = INFINITY; [v step:-3]; [v step:NAN]; run(v, 1);
    check(isfinite(v.now) && isfinite([v heightAt:0.3]), @"nonsense does nothing");
    CFTimeInterval t = CACurrentMediaTime(); run(v, 10); t = (CACurrentMediaTime() - t) / 600 * 1000;
    check(t < 2, [NSString stringWithFormat:@"%.2f ms for a frame", t]);
    UIView *page = [[UIView alloc] initWithFrame:v.frame];
    [SovereignTide set:0.4 on:page over:1]; SovTideView *w = [SovereignTide view];
    check(w.superview == page && !w.userInteractionEnabled, @"it lies over the page and touches go through");
    UIView *other = [[UIView alloc] initWithFrame:v.frame];
    for (int i = 0; i < 200; i++) [w step:1.0 / 60];
    [SovereignTide set:0.5 on:other over:1];
    check([SovereignTide view].superview == other && !w.superview && [SovereignTide view].now > 0.3, @"on a new page it is the same water");
    [SovereignTide set:0 on:nil over:1]; check([SovereignTide amount] == 0, @"and it can go");
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
