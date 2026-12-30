// The sound gets softer: what goes, what stays, and that nothing changes until it should. tests/run.sh soft
#import "../src/SovereignSoft.h"
#import <math.h>
static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
enum { R = 44100, N = R * 4 };
static float L[N], P[N];
static double rms(const float *x, int from, int to) { double s = 0; for (int i = from; i < to; i++) s += x[i] * x[i]; return sqrt(s / (to - from)); }
static double dB(double x) { return 20 * log10(x + 1e-12); }
// Four seconds in pieces, as the player hands them over. Returns the second half's level against what went in.
static double through(double amount, double sea, void (^make)(int i, float *l, float *r)) {
    SovSoftSet(amount, sea);
    SovAudioWrapper *w = SovSoftWrapper(); w->open(w->context, R, 2, 15000);
    for (int i = 0; i < N; i++) make(i, &L[i], &P[i]);
    double before = rms(L, N / 2, N);
    for (int at = 0; at < N; at += 1024) { float *io[2] = {L + at, P + at}; w->process(w->context, io, MIN(1024, N - at), at); }
    w->close(w->context); w->release(w->context);
    return dB(rms(L, N / 2, N)) - dB(before);
}
static double tone(double hz, double level, double amount) { return through(amount, 0, ^(int i, float *l, float *r) { *l = *r = level * sin(2 * M_PI * hz * i / R); }); }

int main(void) { @autoreleasepool {
    __block uint32_t dice = 7;
    float (^noise)(void) = ^{ dice = dice * 1664525u + 1013904223u; return (float)((int32_t)dice / 2147483648.0 * 0.3); };
    static float was[N]; through(0, 0, ^(int i, float *l, float *r) { was[i] = *l = noise(); *r = -*l; });
    check(!memcmp(was, L, sizeof was), @"at 0 not a bit is changed");
    double low = tone(200, 0.02, 1), mid = tone(1000, 0.02, 1), high = tone(6000, 0.02, 1);
    printf("      at the end: 200 Hz %.1f dB, 1 kHz %.1f, 6 kHz %.1f\n", low, mid, high);
    check(low < -2 && low > -4.5, @"a low voice is only quieter"); check(high < low - 25, @"the highs are gone"); check(mid > low - 7, @"and words can still be made out");
    double half = tone(6000, 0.02, 0.5) - tone(200, 0.02, 0.5); check(half < -5 && half > -18, [NSString stringWithFormat:@"halfway there, halfway gone: %.1f dB", half]);
    double last = 1; BOOL falls = YES; for (double a = 0; a <= 1.001; a += 0.1) { double d = tone(3000, 0.1, a); falls &= d < last + 0.05; last = d; } check(falls, @"always a little softer, never back and forth");
    double loud = tone(300, 0.7, 1), soft = tone(300, 0.02, 1); check(loud < soft - 9, [NSString stringWithFormat:@"a shout comes down to a voice: %.0f dB more than a whisper does", soft - loud]);
    through(1, 0, ^(int i, float *l, float *r) { *l = *r = 0.1 * sin(2 * M_PI * 300 * i / R); });
    check(rms(L, 0, R / 20) < rms(L, N / 2, N) * 0.05 && rms(L, R * 2, R * 3) > rms(L, N / 2, N) * 0.9, @"a new video swells in");
    through(1, 0, ^(int i, float *l, float *r) { *l = 0.1 * sin(2 * M_PI * 300 * i / R); *r = 0; }); check(rms(P, N / 2, N) > rms(L, N / 2, N) * 0.6, @"what was only left comes from the middle");

    // a change while it plays: no jump
    SovSoftSet(0, 0); SovAudioWrapper *w = SovSoftWrapper(); w->open(w->context, R, 2, 0); double jump = 0, prev = 0;
    for (int at = 0; at < N; at += 512) { if (at == 512 * 60) SovSoftSet(1, 0); for (int i = at; i < MIN(at + 512, N); i++) L[i] = P[i] = 0.3 * sin(2 * M_PI * 220 * i / R); float *io[2] = {L + at, P + at}; w->process(w->context, io, MIN(512, N - at), at);
        for (int i = MAX(at, 1); i < MIN(at + 512, N); i++) jump = fmax(jump, fabs(L[i] - (i ? L[i - 1] : 0))); }
    check(jump < 0.3 * 2 * M_PI * 220 / R * 1.3, [NSString stringWithFormat:@"nothing clicks when it begins (%.4f)", jump]); w->release(w->context);

    double sea = through(1, 1, ^(int i, float *l, float *r) { *l = *r = 0; }); double level = dB(rms(L, N / 2, N));
    check(level > -60 && level < -28, [NSString stringWithFormat:@"waves, but far off: %.0f dB", level]);
    SovSoftSet(NAN, -4); check(SovSoftAmount() == 0, @"nonsense is nothing"); SovSoftSet(7, 0); check(SovSoftAmount() == 1, @"and more than all is all");
    w = SovSoftWrapper(); float one[256] = {0}; for (int i = 0; i < 256; i++) one[i] = i % 7 ? 0.2 : NAN; float *mono[1] = {one}; w->process(w->context, mono, 256, 0); w->open(w->context, 48000, 1, 0); w->process(w->context, mono, 256, 0); w->process(w->context, NULL, 256, 0); w->process(w->context, mono, 0, 0);
    BOOL fine = YES; for (int i = 0; i < 256; i++) fine &= isfinite(one[i]) != 0; check(fine, @"one channel, and rubbish in it"); w->release(w->context);
    CFAbsoluteTime t = CFAbsoluteTimeGetCurrent(); through(1, 1, ^(int i, float *l, float *r) { *l = *r = noise(); }); double took = CFAbsoluteTimeGetCurrent() - t;
    check(took < 0.4, [NSString stringWithFormat:@"four seconds of sound take %.0f ms", took * 1000]);
    printf(failed ? "%d FAILED\n" : "all good\n", failed);
    return failed != 0;
} }
