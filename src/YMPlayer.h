#import <Foundation/Foundation.h>
#import "YMAPI.h"

extern NSString * const YMPlayerChanged;

@interface YMPlayer : NSObject
@property (nonatomic, retain) YMAPI *api;
@property (nonatomic, retain, readonly) YMTrack *current;
@property (nonatomic, readonly) BOOL playing, loading, wave;
@property (nonatomic, readonly) double time, duration;
@property (nonatomic, copy, readonly) NSString *errorText;
- (void)playQueue:(NSArray *)tracks start:(NSInteger)i;
- (void)startWave;
- (void)stopWave;
- (void)togglePlayPause;
- (void)next;
- (void)previous;
- (void)seek:(double)sec;
- (void)stop;
- (BOOL)isCurrentLiked;
- (void)toggleLike;
@end
