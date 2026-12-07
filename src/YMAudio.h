#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

#define YM_EQ_BANDS 10

/// Эквалайзер и сбор сэмплов для визуализатора через MTAudioProcessingTap
/// (AVAudioEngine на 10.9 недоступен). Всё глобально: одновременно играет один трек.
@interface YMAudio : NSObject
+ (const float *)bandFrequencies;               // Гц, YM_EQ_BANDS штук
+ (void)setEQEnabled:(BOOL)on;
+ (BOOL)eqEnabled;
+ (void)setGain:(float)db forBand:(int)band;    // -12…+12 дБ
+ (float)gainForBand:(int)band;
+ (AVAudioMix *)audioMixForTrack:(AVAssetTrack *)track;   // nil, если tap недоступен
+ (uint32_t)copyLatestSamples:(float *)out count:(int)n;  // моно, возвращает счётчик записи
+ (double)sampleRate;
@end
