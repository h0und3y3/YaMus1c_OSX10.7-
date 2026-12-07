#import "YMAudio.h"
#import <MediaToolbox/MediaToolbox.h>
#import <AudioToolbox/AudioToolbox.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

static const float kFreqs[YM_EQ_BANDS] = {31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000};

static volatile float gGain[YM_EQ_BANDS];
static volatile int gEnabled = 1;
static volatile int gVersion = 1;
static volatile double gRate = 44100;

#define RING 4096
static float gRing[RING];
static volatile uint32_t gWrite = 0;

typedef struct {
    double rate;
    int isFloat, nonInterleaved, channels;
    int localVersion;
    int nActive;
    double c[YM_EQ_BANDS][5];       // b0 b1 b2 a1 a2 (нормированные)
    double z[2][YM_EQ_BANDS][2];    // состояние биквадов (до 2 каналов)
    float pre;
} YMTapCtx;

static void UpdateCoefs(YMTapCtx *c) {
    c->localVersion = gVersion;
    c->nActive = 0; c->pre = 1.0f;
    if (!gEnabled) return;
    float maxBoost = 0;
    for (int i = 0; i < YM_EQ_BANDS; i++) {
        float g = gGain[i];
        if (fabsf(g) < 0.05f || kFreqs[i] > c->rate * 0.45) continue;
        double A = pow(10.0, g / 40.0), w0 = 2.0 * M_PI * kFreqs[i] / c->rate;
        double alpha = sin(w0) / (2.0 * 1.4), cw = cos(w0);
        double b0 = 1 + alpha * A, b1 = -2 * cw, b2 = 1 - alpha * A;
        double a0 = 1 + alpha / A, a1 = -2 * cw, a2 = 1 - alpha / A;
        int k = c->nActive++;
        c->c[k][0] = b0 / a0; c->c[k][1] = b1 / a0; c->c[k][2] = b2 / a0; c->c[k][3] = a1 / a0; c->c[k][4] = a2 / a0;
        if (g > maxBoost) maxBoost = g;
    }
    if (maxBoost > 0) c->pre = powf(10.0f, -0.5f * maxBoost / 20.0f);   // запас по громкости
}

static void tapInit(MTAudioProcessingTapRef tap, void *clientInfo, void **storageOut) {
    *storageOut = calloc(1, sizeof(YMTapCtx));
}
static void tapFinalize(MTAudioProcessingTapRef tap) { free(MTAudioProcessingTapGetStorage(tap)); }
static void tapPrepare(MTAudioProcessingTapRef tap, CMItemCount maxFrames, const AudioStreamBasicDescription *f) {
    YMTapCtx *c = (YMTapCtx *)MTAudioProcessingTapGetStorage(tap);
    memset(c, 0, sizeof(*c));
    c->rate = f->mSampleRate > 0 ? f->mSampleRate : 44100;
    c->channels = (int)f->mChannelsPerFrame;
    c->isFloat = (f->mFormatFlags & kAudioFormatFlagIsFloat) && f->mBitsPerChannel == 32;
    c->nonInterleaved = (f->mFormatFlags & kAudioFormatFlagIsNonInterleaved) ? 1 : 0;
    c->localVersion = -1;
    gRate = c->rate;
}
static void tapUnprepare(MTAudioProcessingTapRef tap) {}

static void tapProcess(MTAudioProcessingTapRef tap, CMItemCount numberFrames, MTAudioProcessingTapFlags flags,
                       AudioBufferList *abl, CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut) {
    if (MTAudioProcessingTapGetSourceAudio(tap, numberFrames, abl, flagsOut, NULL, framesOut) != noErr) return;
    YMTapCtx *c = (YMTapCtx *)MTAudioProcessingTapGetStorage(tap);
    if (!c || !c->isFloat) return;
    if (c->localVersion != gVersion) UpdateCoefs(c);

    int nch = c->nonInterleaved ? (int)abl->mNumberBuffers : (int)abl->mBuffers[0].mNumberChannels;
    if (nch < 1) return;
    CMItemCount frames = *framesOut;
    for (CMItemCount i = 0; i < frames; i++) {
        float mono = 0; int mc = 0;
        for (int ch = 0; ch < nch; ch++) {
            float *p = c->nonInterleaved ? (float *)abl->mBuffers[ch].mData + i
                                         : (float *)abl->mBuffers[0].mData + i * nch + ch;
            float x = *p;
            if (ch < 2 && c->nActive > 0) {
                double v = x * c->pre;
                for (int b = 0; b < c->nActive; b++) {
                    const double *k = c->c[b];
                    double y = k[0] * v + c->z[ch][b][0];
                    c->z[ch][b][0] = k[1] * v - k[3] * y + c->z[ch][b][1];
                    c->z[ch][b][1] = k[2] * v - k[4] * y;
                    v = y;
                }
                x = (float)v;
                if (x > 1.0f) x = 1.0f; else if (x < -1.0f) x = -1.0f;
                *p = x;
            }
            if (ch < 2) { mono += x; mc++; }
        }
        gRing[gWrite & (RING - 1)] = mc ? mono / mc : 0;
        gWrite++;
    }
}

@implementation YMAudio
+ (void)initialize { if (self == [YMAudio class]) for (int i = 0; i < YM_EQ_BANDS; i++) gGain[i] = 0; }
+ (const float *)bandFrequencies { return kFreqs; }
+ (void)setEQEnabled:(BOOL)on { gEnabled = on ? 1 : 0; gVersion++; }
+ (BOOL)eqEnabled { return gEnabled != 0; }
+ (void)setGain:(float)db forBand:(int)b { if (b < 0 || b >= YM_EQ_BANDS) return; gGain[b] = MAX(-12.f, MIN(12.f, db)); gVersion++; }
+ (float)gainForBand:(int)b { return (b >= 0 && b < YM_EQ_BANDS) ? gGain[b] : 0; }
+ (double)sampleRate { return gRate; }

+ (uint32_t)copyLatestSamples:(float *)out count:(int)n {
    uint32_t w = gWrite;
    for (int i = 0; i < n; i++) out[i] = gRing[(w - (uint32_t)n + (uint32_t)i) & (RING - 1)];
    return w;
}

+ (AVAudioMix *)audioMixForTrack:(AVAssetTrack *)track {
    // MTAudioProcessingTap есть только с 10.9 (MediaToolbox подключён weak): на старых ОС эквалайзера/визуализатора нет
    if (MTAudioProcessingTapCreate == NULL) return nil;
    if (![AVMutableAudioMixInputParameters instancesRespondToSelector:@selector(setAudioTapProcessor:)]) return nil;
    MTAudioProcessingTapCallbacks cb;
    memset(&cb, 0, sizeof(cb));
    cb.version = kMTAudioProcessingTapCallbacksVersion_0;
    cb.init = tapInit; cb.finalize = tapFinalize; cb.prepare = tapPrepare; cb.unprepare = tapUnprepare; cb.process = tapProcess;
    MTAudioProcessingTapRef tap = NULL;
    OSStatus s = MTAudioProcessingTapCreate(kCFAllocatorDefault, &cb, kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (s != noErr || !tap) return nil;
    AVMutableAudioMixInputParameters *p = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    p.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[p];
    return mix;
}
@end
