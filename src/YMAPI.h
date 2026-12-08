#import <Foundation/Foundation.h>

@interface YMTrack : NSObject
@property (nonatomic, copy) NSString *tid, *albumId, *title, *artist, *album, *coverURI;
@property (nonatomic, assign) NSInteger duration;
+ (YMTrack *)trackFromDict:(NSDictionary *)d;
- (NSString *)rotorId;
- (NSURL *)coverURLWithSize:(int)size;
@end

@interface YMPlaylist : NSObject
@property (nonatomic, copy) NSString *title, *uid, *kind, *coverURI;
@property (nonatomic, assign) NSInteger trackCount;
@property (nonatomic, assign) BOOL isLikes;
@end

// Все методы БЛОКИРУЮЩИЕ — вызывать из фонового потока.
@interface YMAPI : NSObject
@property (nonatomic, copy, readonly) NSString *token;
@property (nonatomic, copy) NSString *waveMode;   // default / favorite / discover / popular
- (instancetype)initWithToken:(NSString *)token;
- (NSString *)uid:(NSError **)err;
- (NSArray *)playlists:(NSError **)err;
- (NSArray *)tracksOfPlaylist:(YMPlaylist *)pl error:(NSError **)err;
- (NSArray *)waveTracksReset:(BOOL)reset queue:(NSString *)queue error:(NSError **)err;
- (void)resetWave;
- (void)rotorFeedback:(NSString *)type trackId:(NSString *)tid played:(double)played;
- (NSArray *)searchTracks:(NSString *)text error:(NSError **)err;
- (BOOL)uploadFile:(NSString *)path toPlaylist:(YMPlaylist *)pl error:(NSError **)err;
- (NSURL *)directMP3URLForTrack:(NSString *)tid error:(NSError **)err;
- (NSData *)loadDataAtURL:(NSURL *)url;

// Лайки (users_likes_tracks / add-multiple / remove)
- (BOOL)refreshLikes:(NSError **)err;
- (BOOL)isLiked:(NSString *)tid;
- (BOOL)setLike:(BOOL)like forTrackId:(NSString *)tid error:(NSError **)err;
// Скачивание MP3 в папку; возвращает путь к файлу
- (NSString *)downloadTrack:(YMTrack *)t toDirectory:(NSString *)dir error:(NSError **)err;

+ (NSDictionary *)startDeviceAuth:(NSError **)err;           // device_code, user_code, verification_url, interval
+ (NSString *)pollDeviceAuth:(NSString *)code pending:(BOOL *)pending error:(NSError **)err;
+ (NSString *)accountNameForToken:(NSString *)token;
+ (NSString *)keychainGet:(NSString *)key;
+ (void)keychainSet:(NSString *)key value:(NSString *)value;
+ (void)keychainDelete:(NSString *)key;
@end
