#import "SovereignSoft.h"
#import "SovereignManager.h"
#import "SovereignMeet.h"
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>

// This runs on the thread that makes the sound: no locks, no memory, no Objective-C.

enum { kChannels = 2 };
static const double kSlow = 3, kHurry = 0.18;                       // seconds until a change is mostly there: nobody hears it happen
static const double kBright = 18000, kDark = 900;    // Hz: where the highs end, at 0 and at 1
static const double kSwell = 1.6;                    // seconds a new video takes to come up, at 1
static const double kQuiet = 3;                      // dB less at 1
static const double kWave = 10;                      // seconds from one wave to the next

static _Atomic double sovAmount, sovSea, sovSeconds, sovIn, sovOut, sovAt;
static _Atomic int sovHurry, sovMade, sovOpened, sovRate, sovCount;

typedef struct {
    SovAudioWrapper *wrapper;
    double rate, amount, sea, loud, played, wave;
    double low[kChannels][2][2];                     // two steps of a filter, two memories each
    double noise[kChannels][3];
    uint32_t dice;
    int channels, fresh;
} SovSoft;

void SovSoftSet(double amount, double sea) {
    atomic_store(&sovAmount, amount > 0 ? fmin(amount, 1) : 0);          // also for what is not a number
    atomic_store(&sovSea, sea > 0 ? fmin(sea, 1) : 0);
}
double SovSoftAmount(void) { return atomic_load(&sovAmount); }
void SovSoftHurry(BOOL on) { atomic_store(&sovHurry, on); }

static void sovOpen(void *context, int rate, int channels, int duration) {
    SovSoft *s = context;
    if (!s) return;
    SovAudioWrapper *mine = s->wrapper;
    memset(s, 0, sizeof *s);
    s->wrapper = mine;
    atomic_fetch_add(&sovOpened, 1); atomic_store(&sovRate, rate); atomic_store(&sovCount, channels);
    s->rate = rate >= 8000 && rate <= 192000 ? rate : 44100;
    s->channels = channels;
    s->dice = 0x9E3779B9;
    s->fresh = 1;
}

static inline double sovNoise(SovSoft *s) { s->dice = s->dice * 1664525u + 1013904223u; return (int32_t)s->dice / 2147483648.0; }

static void sovWork(SovSoft *s, float **sound, int samples);
static double sovLevel(const float *x, int n) { double sum = 0; if (x) for (int i = 0; i < n; i += 4) sum += x[i] * x[i]; return sqrt(sum * 4 / n); }
static void sovProcess(void *context, float **sound, int samples, int64_t time) {
    SovSoft *s = context;
    if (!s || !sound || samples <= 0 || samples > 1 << 16 || s->channels < 1 || s->rate <= 0) return;
    atomic_store(&sovIn, sovLevel(sound[0], samples));
    sovWork(s, sound, samples);
    atomic_store(&sovOut, sovLevel(sound[0], samples));
    atomic_store(&sovSeconds, atomic_load(&sovSeconds) + samples / s->rate);
    atomic_store(&sovAt, s->amount);
}
static void sovWork(SovSoft *s, float **sound, int samples) {
    double want = atomic_load(&sovAmount), sea = atomic_load(&sovSea);
    // A video that opens is as soft as the last one was.
    if (s->fresh) { s->amount = want; s->sea = sea; s->fresh = 0; }
    if (want <= 0 && s->amount < 0.002) { s->amount = s->sea = 0; s->played += samples / s->rate; return; }
    int n = s->channels < kChannels ? s->channels : kChannels;
    for (int c = 0; c < n; c++) if (!sound[c]) return;

    double step = 1 - exp(-samples / (s->rate * (atomic_load(&sovHurry) ? kHurry : kSlow)));
    s->amount += (want - s->amount) * step;
    s->sea += (sea - s->sea) * step;
    double a = s->amount;

    // The highs: a filter of the second order, in the form that may be changed while it runs (Simper).
    double cut = fmin(kBright * pow(kDark / kBright, a), s->rate * 0.45), g = tan(M_PI * cut / s->rate), k = M_SQRT2;
    double a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2, mix = fmin(a * 12, 1);              // the first steps blend in
    // What is loud: above -14 dB at first, -26 at the end, up to two and a half times less of it.
    double over = pow(10, (-14 - 12 * a) / 20), flat = 1 - 1 / (1 + 1.5 * a);
    double rise = 1 - exp(-1 / (s->rate * 0.008)), fall = 1 - exp(-1 / (s->rate * 0.45));
    double less = pow(10, -kQuiet * a / 20), wide = 1 - 0.85 * a, swell = kSwell * a;

    for (int i = 0; i < samples; i++) {
        double x[kChannels], peak = 0;
        for (int c = 0; c < n; c++) {
            double dry = isfinite(sound[c][i]) ? sound[c][i] : 0, *m = s->low[c][0];
            double v3 = dry - m[1], v1 = a1 * m[0] + a2 * v3, v2 = m[1] + a2 * m[0] + a3 * v3;
            m[0] = 2 * v1 - m[0]; m[1] = 2 * v2 - m[1];
            x[c] = dry + (v2 - dry) * mix;
            peak = fmax(peak, fabs(x[c]));
        }
        if (n == 2) { double mid = (x[0] + x[1]) / 2, side = (x[0] - x[1]) / 2 * wide; x[0] = mid + side; x[1] = mid - side; }
        s->loud += (peak - s->loud) * (peak > s->loud ? rise : fall);
        double gain = less * (s->loud > over ? pow(s->loud / over, -flat) : 1);
        if (s->played < swell) { double up = s->played / swell; gain *= up * up * (3 - 2 * up); }
        s->played += 1 / s->rate;
        double wave = 0;
        if (s->sea > 0.001) {
            s->wave += 1 / (s->rate * kWave);
            if (s->wave >= 1) s->wave -= 1;
            // Comes in within a third of the time, and runs out over the rest.
            double p = s->wave, up = p < 0.35 ? p / 0.35 : (1 - p) / 0.65;
            wave = s->sea * (0.012 + 0.05 * up * up * (3 - 2 * up));
        }
        for (int c = 0; c < n; c++) {
            double y = x[c] * gain;
            if (wave > 0) {
                double *m = s->noise[c], w = sovNoise(s);
                m[0] += (w - m[0]) * 0.055; m[1] += (m[0] - m[1]) * 0.055; m[2] += (m[1] - m[2]) * 0.0015;      // between 10 and 400 Hz or so
                y += (m[1] - m[2]) * 6 * wave;
            }
            sound[c][i] = (float)fmax(fmin(y, 1), -1);
        }
    }
}
static void sovClose(void *context) {}
static void sovRelease(void *context) {
    SovSoft *s = context;
    if (!s) return;
    free(s->wrapper);
    free(s);
}

SovAudioWrapper *SovSoftWrapper(void) {
    SovAudioWrapper *w = malloc(sizeof *w);
    SovSoft *s = calloc(1, sizeof *s);
    if (!w || !s) { free(w); free(s); return NULL; }
    atomic_fetch_add(&sovMade, 1);
    s->wrapper = w;
    *w = (SovAudioWrapper){sovOpen, sovProcess, sovClose, sovRelease, s};
    return w;
}
void SovSoftSettle(void *context) { SovSoft *s = context; s->amount = atomic_load(&sovAmount); s->sea = atomic_load(&sovSea); s->fresh = 0; }

BOOL SovSoftWanted(void) {
    // Also while the question about it is still to come: it lets you hear what it means.
    return [SovereignManager on:@"sov_calm_soft"] && ([SovereignManager on:@"sov_calm_drain"] || [SovereignManager on:@"sov_calm_fade"] || [SovereignMeet isOpen:@"fade"]);
}

@implementation SovereignSoft
+ (NSDictionary *)seen {
    double (^dB)(double) = ^(double x) { return x > 0 ? 20 * log10(x) : -120.0; };
    return @{@"players": @(sovMade), @"opened": @(sovOpened), @"seconds": @(sovSeconds), @"rate": @(sovRate), @"channels": @(sovCount),
             @"wanted": @(sovAmount), @"amount": @(sovAt), @"in": @(dB(sovIn)), @"out": @(dB(sovOut))};
}
@end
