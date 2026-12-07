#import "YMPlayer.h"
#import "YMConfig.h"
#import <AVFoundation/AVFoundation.h>
#import "YMAudio.h"

NSString * const YMPlayerChanged = @"YMPlayerChanged";

@interface YMPlayer () {
    AVPlayer *player;
    id timeObs;
    id endObs;
    NSMutableArray *queue;
    NSMutableSet *seenWave;
    NSInteger index;
    int gen;
    int failures;
    BOOL fetching;
}
@property (nonatomic, retain, readwrite) YMTrack *current;
@property (nonatomic, readwrite) BOOL playing, loading, wave;
@property (nonatomic, readwrite) double time, duration;
@property (nonatomic, copy, readwrite) NSString *errorText;
@end

@implementation YMPlayer

- (instancetype)init {
    if ((self = [super init])) { queue = [[NSMutableArray alloc] init]; seenWave = [[NSMutableSet alloc] init]; }
    return self;
}

- (void)changed { [[NSNotificationCenter defaultCenter] postNotificationName:YMPlayerChanged object:self]; }

- (dispatch_queue_t)bg { return dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0); }

#pragma mark Управление
- (void)playQueue:(NSArray *)tracks start:(NSInteger)i {
    if (i < 0 || i >= (NSInteger)tracks.count) return;
    self.wave = NO;
    [queue setArray:tracks]; index = i; failures = 0;
    [self startCurrent];
}

- (void)startWave {
    YMAPI *api = self.api; if (!api) return;
    self.wave = YES; self.errorText = nil; self.loading = YES; failures = 0;
    [seenWave removeAllObjects];
    [self changed];
    dispatch_async([self bg], ^{
        [api resetWave];
        NSError *e = nil;
        NSArray *tracks = [api waveTracksReset:YES queue:nil error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self.wave) return;
            if (!tracks.count) {
                self.wave = NO; self.loading = NO;
                self.errorText = e ? e.localizedDescription : @"Волна не вернула треков";
                [self changed]; return;
            }
            for (YMTrack *t in tracks) [seenWave addObject:t.tid];
            [queue setArray:tracks]; index = 0;
            [self startCurrent];
        });
    });
}

- (void)stopWave { self.wave = NO; [self changed]; }

- (void)togglePlayPause {
    if (!player) return;
    if (self.playing) { [player pause]; self.playing = NO; } else { [player play]; self.playing = YES; }
    [self changed];
}

- (void)stop { [player pause]; self.playing = NO; [self changed]; }

- (void)next {
    if (!queue.count) return;
    if (self.wave && self.current) {
        NSString *type = self.time > 30 ? @"trackFinished" : @"skip";
        NSString *tid = self.current.tid; double played = self.time; YMAPI *api = self.api;
        dispatch_async([self bg], ^{ [api rotorFeedback:type trackId:tid played:played]; });
    }
    if (index + 1 < (NSInteger)queue.count) { index++; [self startCurrent]; }
    else if (self.wave) [self fetchMoreForce:YES];
    else [self stop];
}

- (void)previous {
    if (self.time > 3) { [self seek:0]; return; }
    if (index > 0) { index--; [self startCurrent]; } else [self seek:0];
}

- (void)seek:(double)sec {
    [player seekToTime:CMTimeMakeWithSeconds(sec, 600)];
    self.time = sec; [self changed];
}

#pragma mark Воспроизведение
- (void)startCurrent {
    if (index < 0 || index >= (NSInteger)queue.count) return;
    YMTrack *t = queue[index];
    YMAPI *api = self.api;
    self.current = t; self.time = 0; self.duration = t.duration; self.loading = YES;
    int g = ++gen;
    [self changed];
    dispatch_async([self bg], ^{
        NSError *e = nil;
        NSURL *u = [api directMP3URLForTrack:t.tid error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (g != gen) return;
            if (!u) {
                self.loading = NO;
                self.errorText = [NSString stringWithFormat:@"%@: %@", t.title, e.localizedDescription ?: @"ошибка"];
                if (++failures < 3) [self next]; else [self stop];
                return;
            }
            failures = 0;
            [self attach:u];
            if (self.wave) dispatch_async([self bg], ^{ [api rotorFeedback:@"trackStarted" trackId:t.tid played:0]; });
            [self fetchMoreForce:NO];
        });
    });
}

- (void)attach:(NSURL *)url {
    if (timeObs) { [player removeTimeObserver:timeObs]; timeObs = nil; }
    if (endObs) { [[NSNotificationCenter defaultCenter] removeObserver:endObs]; endObs = nil; }
    [player pause];
    // Стрим в iOS-клиенте шёл через Flask/requests — UA python-requests
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:@{@"AVURLAssetHTTPHeaderFieldsKey": @{@"User-Agent": YM_PLAIN_UA}}];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    [player release];
    player = [[AVPlayer alloc] initWithPlayerItem:item];
    timeObs = [player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, 600) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) {
        self.time = CMTimeGetSeconds(t);
        double d = CMTimeGetSeconds(player.currentItem.duration);
        if (d > 0 && d < 1e7) self.duration = d;
        if (self.loading && self.time > 0) self.loading = NO;
        [self changed];
    }];
    endObs = [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:item queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        if (self.wave && self.current) {
            NSString *tid = self.current.tid; double played = MAX(30.0, self.duration); YMAPI *api = self.api;
            dispatch_async([self bg], ^{ [api rotorFeedback:@"trackFinished" trackId:tid played:played]; });
        }
        if (index + 1 < (NSInteger)queue.count) { index++; [self startCurrent]; }
        else if (self.wave) [self fetchMoreForce:YES];
        else { self.playing = NO; [self changed]; }
    }];
    // Эквалайзер/визуализатор: подключаем tap, когда загрузились дорожки
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (player.currentItem != item) return;
            NSArray *tr = [asset tracksWithMediaType:AVMediaTypeAudio];
            if (!tr.count) return;
            AVAudioMix *mix = [YMAudio audioMixForTrack:tr[0]];
            if (mix) item.audioMix = mix;
        });
    }];
    [player play];
    self.playing = YES; self.loading = NO;
    [self changed];
}

- (BOOL)isCurrentLiked { return self.current && self.api ? [self.api isLiked:self.current.tid] : NO; }

- (void)toggleLike {
    YMTrack *t = self.current; YMAPI *api = self.api;
    if (!t || !api) return;
    BOOL want = ![api isLiked:t.tid];
    dispatch_async([self bg], ^{
        NSError *e = nil;
        BOOL ok = [api setLike:want forTrackId:t.tid error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) self.errorText = [NSString stringWithFormat:@"Лайк: %@", e.localizedDescription ?: @"ошибка"];
            [self changed];
        });
    });
}

// preloadMoreWaveTracksIfNeededForced из YMCore.m
- (void)fetchMoreForce:(BOOL)force {
    if (!self.wave || fetching) return;
    if (!force && index < (NSInteger)queue.count - 3) return;
    fetching = YES;
    YMAPI *api = self.api;
    NSString *anchor = [(YMTrack *)queue.lastObject rotorId];
    dispatch_async([self bg], ^{
        NSArray *tracks = [api waveTracksReset:NO queue:anchor error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            fetching = NO;
            if (!self.wave) return;
            NSInteger added = 0;
            for (YMTrack *t in tracks) if (![seenWave containsObject:t.tid]) { [seenWave addObject:t.tid]; [queue addObject:t]; added++; }
            if (!added && tracks.count) {
                [seenWave removeAllObjects];
                for (YMTrack *t in tracks) { [seenWave addObject:t.tid]; [queue addObject:t]; added++; }
            }
            if (force && added && index + 1 < (NSInteger)queue.count) { index++; [self startCurrent]; }
        });
    });
}
@end
