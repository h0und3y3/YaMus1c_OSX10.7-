// Ручное управление памятью (MRC): так не нужен libarclite и сборка идёт под 10.9.
#import "YMAPI.h"
#import "YMConfig.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>

static NSString *S(id v) {
    if (!v || v == [NSNull null]) return nil;
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return nil;
}
static NSError *YMErr(NSString *m) {
    return [NSError errorWithDomain:@"YM" code:1 userInfo:@{NSLocalizedDescriptionKey: m}];
}
// как urllib.parse.quote_plus в requests
static NSString *Enc(NSString *s) {
    // CFURLCreateStringByAddingPercentEscapes есть на всех версиях; в нём экранируем всё, кроме -._~ и букв/цифр
    CFStringRef r = CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault, (CFStringRef)s, NULL,
                                                            CFSTR("!*'();:@&=+$,/?#[]% \"<>\\^`{|}"), kCFStringEncodingUTF8);
    return r ? [(NSString *)r autorelease] : @"";
}
static NSString *Form(NSArray *pairs) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *p in pairs) [a addObject:[NSString stringWithFormat:@"%@=%@", Enc(p[0]), Enc(p[1])]];
    return [a componentsJoinedByString:@"&"];
}

#pragma mark - Модели
@implementation YMTrack
- (void)dealloc { [_tid release]; [_albumId release]; [_title release]; [_artist release]; [_album release]; [_coverURI release]; [super dealloc]; }
+ (YMTrack *)trackFromDict:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSString *tid = S(d[@"id"]);
    if (tid.length == 0) return nil;
    YMTrack *t = [[[YMTrack alloc] init] autorelease];
    t.tid = tid;
    NSArray *albums = [d[@"albums"] isKindOfClass:[NSArray class]] ? d[@"albums"] : nil;
    NSDictionary *a = albums.count ? albums[0] : nil;
    t.albumId = S(a[@"id"]);
    t.title = S(d[@"title"]) ?: @"Без названия";
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *ar in ([d[@"artists"] isKindOfClass:[NSArray class]] ? d[@"artists"] : @[])) {
        NSString *n = S(ar[@"name"]); if (n.length) [names addObject:n];
    }
    t.artist = names.count ? [names componentsJoinedByString:@", "] : @"Неизвестен";
    t.album = S(a[@"title"]) ?: @"";
    t.duration = [S(d[@"durationMs"]) integerValue] / 1000;
    t.coverURI = S(d[@"coverUri"]) ?: S(a[@"coverUri"]);
    return t;
}
- (NSString *)rotorId { return _albumId.length ? [NSString stringWithFormat:@"%@:%@", _tid, _albumId] : _tid; }
- (NSURL *)coverURLWithSize:(int)size {
    if (_coverURI.length == 0) return nil;
    NSString *c = [_coverURI stringByReplacingOccurrencesOfString:@"%%" withString:[NSString stringWithFormat:@"%dx%d", size, size]];
    return [NSURL URLWithString:[c hasPrefix:@"http"] ? c : [@"https://" stringByAppendingString:c]];
}
@end

@implementation YMPlaylist
- (void)dealloc { [_title release]; [_uid release]; [_kind release]; [_coverURI release]; [super dealloc]; }
@end

#pragma mark - XML download-info
@interface YMXML : NSObject <NSXMLParserDelegate> { NSMutableString *buf; }
@property (nonatomic, retain) NSMutableDictionary *values;
@end
@implementation YMXML
- (instancetype)init { if ((self = [super init])) { _values = [[NSMutableDictionary alloc] init]; buf = [[NSMutableString alloc] init]; } return self; }
- (void)dealloc { [_values release]; [buf release]; [super dealloc]; }
- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)e namespaceURI:(NSString *)n qualifiedName:(NSString *)q attributes:(NSDictionary *)a { [buf setString:@""]; }
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s { [buf appendString:s]; }
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)e namespaceURI:(NSString *)n qualifiedName:(NSString *)q {
    if ([@[@"host", @"path", @"ts", @"s"] containsObject:e]) _values[e] = [[buf copy] autorelease];
}
@end

#pragma mark - Клиент
@interface YMAPI () {
    NSString *uidCache;
    NSString *batchId;
    NSMutableArray *seen;
    NSArray *lastBatch;
    BOOL radioStarted;
    NSString *sessionId;
    BOOL useSession;
    NSDictionary *firstRes;
    NSMutableDictionary *directCache;
    NSMutableSet *likedSet;
}
@end

// NSURLSession есть только с 10.9, поэтому везде NSURLConnection — он работает на всех версиях
static NSData *SyncSend(NSURLRequest *req, NSInteger *code, NSError **err) {
    NSHTTPURLResponse *resp = nil; NSError *e = nil;
    NSData *d = [NSURLConnection sendSynchronousRequest:req returningResponse:&resp error:&e];
    if (code) *code = [resp isKindOfClass:[NSHTTPURLResponse class]] ? [resp statusCode] : 0;
    if (err) *err = e;
    return d;
}
static NSMutableURLRequest *PlainRequest(NSURL *url) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    [r setHTTPShouldHandleCookies:NO];
    return r;
}

@implementation YMAPI
- (instancetype)initWithToken:(NSString *)token {
    if ((self = [super init])) {
        _token = [token copy];
        seen = [[NSMutableArray alloc] init];
        directCache = [[NSMutableDictionary alloc] init];
        likedSet = [[NSMutableSet alloc] init];
        useSession = YES; _waveMode = @"default";
        [_waveMode retain];
    }
    return self;
}
- (void)dealloc { [_token release]; [uidCache release]; [batchId release]; [seen release]; [lastBatch release]; [directCache release]; [likedSet release]; [sessionId release]; [firstRes release]; [_waveMode release]; [super dealloc]; }

// Запрос к api.music.yandex.net с заголовками yandex_music.Client
- (id)call:(NSString *)method path:(NSString *)path query:(NSArray *)q form:(NSArray *)form json:(NSDictionary *)json error:(NSError **)err {
    NSString *u = [YM_BASE_URL stringByAppendingString:path];
    if (q.count) u = [u stringByAppendingFormat:@"?%@", Form(q)];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:u]
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:YM_TIMEOUT];
    r.HTTPMethod = method;
    [r setHTTPShouldHandleCookies:NO];
    [r setValue:YM_USER_AGENT forHTTPHeaderField:@"User-Agent"];
    [r setValue:YM_CLIENT_HEADER forHTTPHeaderField:@"X-Yandex-Music-Client"];
    [r setValue:YM_LANGUAGE forHTTPHeaderField:@"Accept-Language"];
    [r setValue:[@"OAuth " stringByAppendingString:_token] forHTTPHeaderField:@"Authorization"];
    [r setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    if (form) {
        r.HTTPBody = [Form(form) dataUsingEncoding:NSUTF8StringEncoding];
        [r setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    } else if (json) {
        r.HTTPBody = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
        [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    NSInteger code = 0; NSError *e = nil;
    NSData *d = SyncSend(r, &code, &e);
    if (!d) { if (err) *err = e ?: YMErr(@"Нет ответа сервера"); return nil; }
    if (code == 401 || code == 403) { if (err) *err = YMErr(@"Токен недействителен или истёк"); return nil; }
    if (code < 200 || code >= 300) { if (err) *err = YMErr([NSString stringWithFormat:@"HTTP ошибка %ld", (long)code]); return nil; }
    id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    id res = [obj isKindOfClass:[NSDictionary class]] ? obj[@"result"] : nil;
    if ((!res || res == [NSNull null]) && [path hasPrefix:@"/loader"] && [obj isKindOfClass:[NSDictionary class]]) res = obj;   // loader отвечает без обёртки result
    if (!res || res == [NSNull null]) { if (err) *err = YMErr(@"Пустой ответ сервера"); return nil; }
    return res;
}

- (NSString *)uid:(NSError **)err {
    if (uidCache) return uidCache;
    NSDictionary *r = [self call:@"GET" path:@"/account/status" query:nil form:nil json:nil error:err];
    NSString *u = S(r[@"account"][@"uid"]);
    if (!u.length) { if (err && !*err) *err = YMErr(@"Не удалось получить uid аккаунта"); return nil; }
    uidCache = [u copy];
    return uidCache;
}

#pragma mark Плейлисты
- (NSArray *)playlists:(NSError **)err {
    NSString *uid = [self uid:err]; if (!uid) return nil;
    NSArray *list = [self call:@"GET" path:[NSString stringWithFormat:@"/users/%@/playlists/list", uid] query:nil form:nil json:nil error:err];
    if (!list) return nil;
    NSMutableArray *out = [NSMutableArray array];
    YMPlaylist *likes = [[[YMPlaylist alloc] init] autorelease];
    likes.title = @"Мне нравится"; likes.isLikes = YES; [out addObject:likes];
    for (NSDictionary *p in list) {
        NSString *kind = S(p[@"kind"]); if (!kind.length) continue;
        YMPlaylist *pl = [[[YMPlaylist alloc] init] autorelease];
        pl.kind = kind; pl.uid = S(p[@"uid"]) ?: uid;
        pl.title = S(p[@"title"]) ?: @"Без названия";
        pl.trackCount = [S(p[@"trackCount"]) integerValue];
        NSDictionary *cov = [p[@"cover"] isKindOfClass:[NSDictionary class]] ? p[@"cover"] : nil;
        NSArray *items = [cov[@"itemsUri"] isKindOfClass:[NSArray class]] ? cov[@"itemsUri"] : nil;
        pl.coverURI = S(cov[@"uri"]) ?: (items.count ? S(items[0]) : nil);
        [out addObject:pl];
    }
    return out;
}

// client.tracks(ids): POST /tracks
- (NSArray *)fetchTracksIds:(NSArray *)ids error:(NSError **)err {
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < ids.count; i += 200) {
        NSArray *chunk = [ids subarrayWithRange:NSMakeRange(i, MIN(200, ids.count - i))];
        NSMutableArray *form = [NSMutableArray array];
        for (NSString *s in chunk) [form addObject:@[@"track-ids", s]];
        [form addObject:@[@"with-positions", @"True"]];
        NSArray *raws = [self call:@"POST" path:@"/tracks" query:nil form:form json:nil error:err];
        if (!raws) return nil;
        for (NSDictionary *d in raws) { YMTrack *t = [YMTrack trackFromDict:d]; if (t) [out addObject:t]; }
    }
    return out;
}

- (NSArray *)tracksOfPlaylist:(YMPlaylist *)pl error:(NSError **)err {
    if (pl.isLikes) {   // main.py /likes: первые 200
        NSString *uid = [self uid:err]; if (!uid) return nil;
        NSDictionary *r = [self call:@"GET" path:[NSString stringWithFormat:@"/users/%@/likes/tracks", uid] query:nil form:nil json:nil error:err];
        if (!r) return nil;
        NSArray *short_ = r[@"library"][@"tracks"];
        NSMutableArray *ids = [NSMutableArray array];
        for (NSDictionary *t in short_) {
            if (ids.count >= 200) break;
            NSString *i = S(t[@"id"]), *a = S(t[@"albumId"]);
            if (i.length) [ids addObject:a.length ? [NSString stringWithFormat:@"%@:%@", i, a] : i];
        }
        return [self fetchTracksIds:ids error:err];
    }
    NSDictionary *p = [self call:@"GET" path:[NSString stringWithFormat:@"/users/%@/playlists/%@", pl.uid, pl.kind] query:nil form:nil json:nil error:err];
    if (!p) return nil;
    NSMutableArray *slots = [NSMutableArray array];   // YMTrack или NSString id
    NSMutableArray *missing = [NSMutableArray array];
    for (NSDictionary *it in ([p[@"tracks"] isKindOfClass:[NSArray class]] ? p[@"tracks"] : @[])) {
        YMTrack *t = [YMTrack trackFromDict:it[@"track"]];
        if (t) { [slots addObject:t]; continue; }
        NSString *i = S(it[@"id"]), *a = S(it[@"albumId"]);
        if (i.length) { [slots addObject:i]; [missing addObject:a.length ? [NSString stringWithFormat:@"%@:%@", i, a] : i]; }
    }
    if (missing.count) {
        NSArray *fetched = [self fetchTracksIds:missing error:err];
        if (!fetched) return nil;
        NSMutableDictionary *by = [NSMutableDictionary dictionary];
        for (YMTrack *t in fetched) by[t.tid] = t;
        NSMutableArray *res = [NSMutableArray array];
        for (id s in slots) {
            if ([s isKindOfClass:[YMTrack class]]) [res addObject:s]; else if (by[s]) [res addObject:by[s]];
        }
        return res;
    }
    return slots;
}

#pragma mark Моя волна (get_my_wave из main.py)
- (NSString *)nowISO {
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease];
    f.locale = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease];
    f.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss.SSSSSS";
    return [[f stringFromDate:[NSDate date]] stringByAppendingString:@"+00:00"];
}

- (void)sendFeedback:(NSString *)type batch:(NSString *)batch track:(NSString *)tid played:(double)played {
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObjectsAndKeys:type, @"type", [self nowISO], @"timestamp", nil];
    if (tid) body[@"trackId"] = tid;
    if ([type isEqualToString:@"trackFinished"] || [type isEqualToString:@"skip"]) body[@"totalPlayedSeconds"] = @(MAX(1.0, played));
    if (sessionId) {   // сессионный API: {event, batchId}
        NSMutableDictionary *b = [NSMutableDictionary dictionaryWithObject:body forKey:@"event"];
        if (batch.length) b[@"batchId"] = batch;
        [self call:@"POST" path:[NSString stringWithFormat:@"/rotor/session/%@/feedback", sessionId] query:nil form:nil json:b error:nil];
        return;
    }
    if ([type isEqualToString:@"radioStarted"]) body[@"from"] = YM_WAVE_FROM;
    NSArray *q = batch.length ? @[@[@"batch-id", batch]] : nil;
    [self call:@"POST" path:[NSString stringWithFormat:@"/rotor/station/%@/feedback", YM_WAVE_STATION] query:q form:nil json:body error:nil];
}

// эндпоинт /rotor/feedback в main.py
- (void)rotorFeedback:(NSString *)type trackId:(NSString *)tid played:(double)played {
    NSString *full = tid;
    for (NSDictionary *b in lastBatch) if ([b[@"id"] isEqualToString:tid]) { full = b[@"rotor"]; break; }
    [self sendFeedback:type batch:batchId track:full played:played];
}

- (void)resetWave { [sessionId release]; sessionId = nil; [firstRes release]; firstRes = nil; useSession = YES; [batchId release]; batchId = nil; [seen removeAllObjects]; [lastBatch release]; lastBatch = nil; radioStarted = NO; }

// Настоящая «Моя волна»: rotor session (как в современных клиентах), режим — diversity
- (NSDictionary *)sessionNew:(NSError **)err {
    NSString *mode = self.waveMode;
    if (mode.length && ![mode isEqualToString:@"default"])
        [self call:@"POST" path:[NSString stringWithFormat:@"/rotor/station/%@/settings3", YM_WAVE_STATION] query:nil form:nil
              json:@{@"moodEnergy": @"all", @"diversity": mode, @"language": @"any"} error:nil];
    NSDictionary *b = @{@"seeds": @[YM_WAVE_STATION], @"includeTracksInResponse": @YES, @"includeWaveModel": @YES, @"interactive": @YES};
    NSDictionary *r = [self call:@"POST" path:@"/rotor/session/new" query:nil form:nil json:b error:err];
    if (![r isKindOfClass:[NSDictionary class]] || !S(r[@"radioSessionId"])) return nil;
    return r;
}

- (NSDictionary *)stationTracksQueue:(NSString *)queue error:(NSError **)err {
    if (useSession) {
        if (firstRes) { NSDictionary *r = [[firstRes retain] autorelease]; [firstRes release]; firstRes = nil; return r; }
        if (sessionId) {
            NSDictionary *r = [self call:@"POST" path:[NSString stringWithFormat:@"/rotor/session/%@/tracks", sessionId] query:nil form:nil
                                    json:@{@"queue": queue.length ? @[queue] : @[]} error:err];
            if ([r isKindOfClass:[NSDictionary class]]) return r;
        }
        useSession = NO; [sessionId release]; sessionId = nil;   // откат на старый станционный API
    }
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[@"settings2", @"True"]];
    if (queue.length) [q addObject:@[@"queue", queue]];
    return [self call:@"GET" path:[NSString stringWithFormat:@"/rotor/station/%@/tracks", YM_WAVE_STATION] query:q form:nil json:nil error:err];
}

- (NSArray *)waveTracksReset:(BOOL)reset queue:(NSString *)queueArg error:(NSError **)err {
    if (reset || !radioStarted) {
        if (useSession && !sessionId) {
            NSDictionary *r = [self sessionNew:err];
            if (r) { sessionId = [S(r[@"radioSessionId"]) copy]; firstRes = [r retain]; }
            else useSession = NO;
        }
        if (!sessionId) [self sendFeedback:@"radioStarted" batch:nil track:nil played:0];
        radioStarted = YES;
    }
    NSMutableArray *collected = [NSMutableArray array];

    for (int iter = 0; iter < 4; iter++) {
        NSString *prevBatch = [[batchId copy] autorelease];
        NSArray *prev = [[lastBatch retain] autorelease];
        NSString *queueParam = nil;
        if (prev.count) {
            for (NSDictionary *b in prev) {
                [self sendFeedback:@"trackStarted" batch:prevBatch track:b[@"rotor"] played:0];
                [self sendFeedback:@"trackFinished" batch:prevBatch track:b[@"rotor"] played:MAX(30, [b[@"dur"] intValue])];
            }
            queueParam = [prev.lastObject objectForKey:@"rotor"];
        } else if (queueArg.length) queueParam = queueArg;

        NSDictionary *res = [self stationTracksQueue:queueParam error:err];
        if (!res) { if (collected.count) break; return nil; }
        NSArray *seq = [res[@"sequence"] isKindOfClass:[NSArray class]] ? res[@"sequence"] : nil;
        if (!seq.count) break;
        [batchId release]; batchId = [S(res[@"batchId"]) copy];

        NSMutableArray *meta = [NSMutableArray array];
        for (NSDictionary *item in seq) {
            YMTrack *t = [YMTrack trackFromDict:item[@"track"]];
            if (!t) continue;
            [meta addObject:@{@"id": t.tid, @"rotor": t.rotorId, @"dur": @(t.duration > 0 ? t.duration : 120)}];
            if (![seen containsObject:t.tid]) {
                [seen addObject:t.tid];
                if (seen.count > 400) [seen removeObjectAtIndex:0];
                [collected addObject:t];
            }
        }
        [lastBatch release]; lastBatch = [meta copy];
        if (meta.count) [self sendFeedback:@"trackStarted" batch:batchId track:meta[0][@"rotor"] played:0];
        if (collected.count >= 5) break;
    }

    if (!collected.count && lastBatch.count) {
        [seen removeAllObjects];
        NSDictionary *res = [self stationTracksQueue:nil error:nil];
        for (NSDictionary *item in ([res[@"sequence"] isKindOfClass:[NSArray class]] ? res[@"sequence"] : @[])) {
            YMTrack *t = [YMTrack trackFromDict:item[@"track"]];
            if (t) { [seen addObject:t.tid]; [collected addObject:t]; }
        }
    }
    return collected;
}

#pragma mark Поиск
- (NSArray *)searchTracks:(NSString *)text error:(NSError **)err {
    NSDictionary *r = [self call:@"GET" path:@"/search" query:@[@[@"text", text], @[@"nocorrect", @"False"], @[@"type", @"track"], @[@"page", @"0"], @[@"playlist-in-best", @"True"]] form:nil json:nil error:err];
    if (![r isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *res = [r[@"tracks"] isKindOfClass:[NSDictionary class]] ? r[@"tracks"][@"results"] : nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in res) { YMTrack *t = [YMTrack trackFromDict:d]; if (t) [out addObject:t]; }
    return out;
}

#pragma mark Загрузка своих треков в плейлист (приватный loader API, не проверено)
- (BOOL)uploadFile:(NSString *)path toPlaylist:(YMPlaylist *)pl error:(NSError **)err {
    if (!pl || pl.isLikes || !pl.kind.length) { if (err) *err = YMErr(@"Выберите обычный плейлист (не «Мне нравится»)"); return NO; }
    NSString *uid = [self uid:err]; if (!uid) return NO;
    NSData *file = [NSData dataWithContentsOfFile:path];
    if (!file.length) { if (err) *err = YMErr(@"Не удалось прочитать файл"); return NO; }
    NSString *name = [[path lastPathComponent] stringByDeletingPathExtension];
    NSDictionary *r = [self call:@"POST" path:@"/loader/upload-url"
                           query:@[@[@"uid", uid], @[@"playlist-id", [NSString stringWithFormat:@"%@:%@", pl.uid ?: uid, pl.kind]], @[@"path", name]]
                            form:nil json:nil error:err];
    NSString *target = [r isKindOfClass:[NSDictionary class]] ? S(r[@"post-target"]) : nil;
    if (!target.length) { if (err && !*err) *err = YMErr(@"Сервер не дал адрес загрузки"); return NO; }
    NSString *bnd = @"----YMBoundary7MA4YWxkTrZu0gW";
    NSMutableData *body = [NSMutableData data];
    [body appendData:[[NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%@\"\r\nContent-Type: application/octet-stream\r\n\r\n", bnd, [path lastPathComponent]] dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:file];
    [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", bnd] dataUsingEncoding:NSUTF8StringEncoding]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:target] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:300];
    req.HTTPMethod = @"POST"; req.HTTPBody = body;
    [req setHTTPShouldHandleCookies:NO];
    [req setValue:[@"multipart/form-data; boundary=" stringByAppendingString:bnd] forHTTPHeaderField:@"Content-Type"];
    [req setValue:YM_USER_AGENT forHTTPHeaderField:@"User-Agent"];
    [req setValue:[@"OAuth " stringByAppendingString:_token] forHTTPHeaderField:@"Authorization"];
    NSInteger code = 0; NSError *e = nil;
    SyncSend(req, &code, &e);
    if (code < 200 || code >= 300) { if (err) *err = e ?: YMErr([NSString stringWithFormat:@"Загрузка отклонена (HTTP %ld)", (long)code]); return NO; }
    return YES;
}

#pragma mark Прямая ссылка на MP3 (resolve_direct_mp3_url)
- (NSURL *)directMP3URLForTrack:(NSString *)tid error:(NSError **)err {
    NSDictionary *c = directCache[tid];
    if (c && [[NSDate date] timeIntervalSinceDate:c[@"ts"]] < YM_DIRECT_TTL) return c[@"url"];
    NSArray *infos = [self call:@"GET" path:[NSString stringWithFormat:@"/tracks/%@/download-info", tid] query:nil form:nil json:nil error:err];
    if (!infos.count) { if (err && !*err) *err = YMErr(@"Нет ссылок на скачивание"); return nil; }
    NSPredicate *mp3 = [NSPredicate predicateWithFormat:@"codec == 'mp3'"];
    NSArray *pool = [infos filteredArrayUsingPredicate:mp3];
    if (!pool.count) pool = infos;
    NSDictionary *best = nil;
    for (NSDictionary *i in pool) if (!best || [i[@"bitrateInKbps"] intValue] > [best[@"bitrateInKbps"] intValue]) best = i;
    NSURL *xmlURL = [NSURL URLWithString:S(best[@"downloadInfoUrl"]) ?: @""];
    if (!xmlURL) { if (err) *err = YMErr(@"Нет downloadInfoUrl"); return nil; }

    NSMutableURLRequest *r = PlainRequest(xmlURL);   // retrieve() — без заголовков библиотеки
    [r setValue:YM_PLAIN_UA forHTTPHeaderField:@"User-Agent"];
    NSData *xml = SyncSend(r, NULL, err);
    if (!xml) return nil;
    YMXML *h = [[[YMXML alloc] init] autorelease];
    NSXMLParser *p = [[[NSXMLParser alloc] initWithData:xml] autorelease];
    p.delegate = h; [p parse];
    NSString *host = h.values[@"host"], *path = h.values[@"path"], *ts = h.values[@"ts"], *s = h.values[@"s"];
    if (!host || path.length < 2 || !ts || !s) { if (err) *err = YMErr(@"Не удалось разобрать download-info"); return nil; }

    NSString *raw = [NSString stringWithFormat:@"%@%@%@", YM_SIGN_SALT, [path substringFromIndex:1], s];
    const char *cs = [raw UTF8String]; unsigned char md[CC_MD5_DIGEST_LENGTH];
    CC_MD5(cs, (CC_LONG)strlen(cs), md);
    NSMutableString *sign = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [sign appendFormat:@"%02x", md[i]];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://%@/get-mp3/%@/%@%@", host, sign, ts, path]];
    if (!url) { if (err) *err = YMErr(@"Плохая ссылка"); return nil; }
    if (directCache.count > 200) [directCache removeAllObjects];
    directCache[tid] = @{@"url": url, @"ts": [NSDate date]};
    return url;
}

- (NSData *)loadDataAtURL:(NSURL *)url {   // /cover в main.py: requests.get без заголовков
    NSMutableURLRequest *r = PlainRequest(url);
    [r setValue:YM_PLAIN_UA forHTTPHeaderField:@"User-Agent"];
    return SyncSend(r, NULL, NULL);
}


#pragma mark Лайки
- (BOOL)refreshLikes:(NSError **)err {
    NSString *uid = [self uid:err]; if (!uid) return NO;
    NSDictionary *r = [self call:@"GET" path:[NSString stringWithFormat:@"/users/%@/likes/tracks", uid]
                           query:@[@[@"if-modified-since-revision", @"0"]] form:nil json:nil error:err];
    if (!r) return NO;
    NSMutableSet *s = [NSMutableSet set];
    for (NSDictionary *t in ([r[@"library"][@"tracks"] isKindOfClass:[NSArray class]] ? r[@"library"][@"tracks"] : @[])) {
        NSString *i = S(t[@"id"]); if (i.length) [s addObject:i];
    }
    @synchronized (self) { [likedSet setSet:s]; }
    return YES;
}
- (BOOL)isLiked:(NSString *)tid { @synchronized (self) { return [likedSet containsObject:tid]; } }

- (BOOL)setLike:(BOOL)like forTrackId:(NSString *)tid error:(NSError **)err {
    NSString *uid = [self uid:err]; if (!uid) return NO;
    NSString *path = [NSString stringWithFormat:@"/users/%@/likes/tracks/%@", uid, like ? @"add-multiple" : @"remove"];
    id r = [self call:@"POST" path:path query:nil form:@[@[@"track-ids", tid]] json:nil error:err];
    if (!r) return NO;
    @synchronized (self) { if (like) [likedSet addObject:tid]; else [likedSet removeObject:tid]; }
    return YES;
}

#pragma mark Скачивание
- (NSString *)downloadTrack:(YMTrack *)t toDirectory:(NSString *)dir error:(NSError **)err {
    NSString *name = [NSString stringWithFormat:@"%@ - %@", t.artist, t.title];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?*\"<>|\n\r"];
    name = [[name componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"_"];
    if (name.length > 150) name = [name substringToIndex:150];
    NSString *path = [dir stringByAppendingPathComponent:[name stringByAppendingString:@".mp3"]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) return path;   // уже скачан
    NSURL *url = [self directMP3URLForTrack:t.tid error:err]; if (!url) return nil;
    NSMutableURLRequest *r = PlainRequest(url);
    [r setValue:YM_PLAIN_UA forHTTPHeaderField:@"User-Agent"];
    NSInteger code = 0;
    NSData *d = SyncSend(r, &code, err);
    if (!d || code < 200 || code >= 300 || d.length < 1024) { if (err && !*err) *err = YMErr(@"Не удалось скачать трек"); return nil; }
    if (![d writeToFile:path options:NSDataWritingAtomic error:err]) return nil;
    return path;
}

#pragma mark OAuth device-flow (auth_device_start / auth_device_poll)
+ (NSDictionary *)plainPost:(NSString *)url pairs:(NSArray *)pairs error:(NSError **)err {
    NSMutableURLRequest *r = PlainRequest([NSURL URLWithString:url]);
    r.HTTPMethod = @"POST"; r.timeoutInterval = 15;
    [r setValue:YM_PLAIN_UA forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [Form(pairs) dataUsingEncoding:NSUTF8StringEncoding];
    NSData *d = SyncSend(r, NULL, err);
    id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    return [j isKindOfClass:[NSDictionary class]] ? j : (d ? @{} : nil);
}
+ (NSDictionary *)startDeviceAuth:(NSError **)err {
    NSDictionary *d = [self plainPost:YM_DEVICE_CODE_URL pairs:@[@[@"client_id", YM_OAUTH_CLIENT_ID]] error:err];
    if (!d) return nil;
    if (!S(d[@"device_code"]).length) { if (err) *err = YMErr(S(d[@"error_description"]) ?: @"Не удалось начать авторизацию"); return nil; }
    return d;
}
+ (NSString *)pollDeviceAuth:(NSString *)code pending:(BOOL *)pending error:(NSError **)err {
    *pending = NO;
    NSDictionary *d = [self plainPost:YM_TOKEN_URL pairs:@[@[@"grant_type", @"device_code"], @[@"code", code],
                                                           @[@"client_id", YM_OAUTH_CLIENT_ID], @[@"client_secret", YM_OAUTH_CLIENT_SECRET]] error:err];
    if (!d) return nil;
    if (S(d[@"access_token"])) return S(d[@"access_token"]);
    NSString *e = S(d[@"error"]) ?: @"authorization_pending";
    if ([e isEqualToString:@"authorization_pending"] || [e isEqualToString:@"slow_down"]) { *pending = YES; return nil; }
    if (err) *err = YMErr(S(d[@"error_description"]) ?: e);
    return nil;
}
+ (NSString *)accountNameForToken:(NSString *)token {   // fetch_account_name
    NSMutableURLRequest *r = PlainRequest([NSURL URLWithString:YM_LOGIN_INFO_URL]);
    r.timeoutInterval = 10;
    [r setValue:YM_PLAIN_UA forHTTPHeaderField:@"User-Agent"];
    [r setValue:[@"OAuth " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    NSInteger code = 0;
    NSData *d = SyncSend(r, &code, NULL);
    id j = (d && code == 200) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if ([j isKindOfClass:[NSDictionary class]])
        for (NSString *k in @[@"display_name", @"real_name", @"login", @"default_email"]) if (S(j[k]).length) return S(j[k]);
    return @"Пользователь Яндекса";
}

#pragma mark Keychain
+ (NSMutableDictionary *)kcQuery:(NSString *)key {
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:(id)kSecClassGenericPassword, (id)kSecClass,
            @"ru.yamusic.mac", (id)kSecAttrService, key, (id)kSecAttrAccount, nil];
}
+ (NSString *)keychainGet:(NSString *)key {
    NSMutableDictionary *q = [self kcQuery:key];
    q[(id)kSecReturnData] = (id)kCFBooleanTrue;
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((CFDictionaryRef)q, &out) != errSecSuccess || !out) return nil;
    NSData *d = (NSData *)out;
    NSString *s = [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease];
    CFRelease(out);
    return s;
}
+ (void)keychainSet:(NSString *)key value:(NSString *)value {
    [self keychainDelete:key];
    NSMutableDictionary *q = [self kcQuery:key];
    q[(id)kSecValueData] = [value dataUsingEncoding:NSUTF8StringEncoding];
    SecItemAdd((CFDictionaryRef)q, NULL);
}
+ (void)keychainDelete:(NSString *)key { SecItemDelete((CFDictionaryRef)[self kcQuery:key]); }
@end
