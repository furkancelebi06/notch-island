// Sistemin "Şu An Çalan" bilgisini (YouTube Music, Safari, Chrome, VLC...) okuyan yardımcı.
// macOS 15.4'ten beri MediaRemote yalnızca Apple imzalı süreçlere yanıt veriyor; bu yüzden
// bu kitaplık /usr/bin/perl içine yüklenir ve bilgiyi satır satır JSON olarak stdout'a yazar.
// stdin'den gelen komutlar: "toggle", "next", "prev".
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>

typedef void (*MRGetInfo)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*MRGetPID)(dispatch_queue_t, void (^)(int));
typedef void (*MRGetPlaying)(dispatch_queue_t, void (^)(BOOL));
typedef Boolean (*MRSendCommand)(int, NSDictionary *);

static MRGetInfo getInfo;
static MRGetPID getPID;
static MRGetPlaying getPlaying;
static MRSendCommand sendCommand;
static NSUInteger lastArtHash = 0;
static NSString *lastTitle = nil;

static void emit(NSDictionary *info, int pid, BOOL playing) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"pid"] = @(pid);
    out[@"playing"] = @(playing);
    NSString *keys[] = {@"Title", @"Artist", @"Album", @"Duration", @"ElapsedTime", @"PlaybackRate"};
    for (int i = 0; i < 6; i++) {
        id v = info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:keys[i]]];
        if (v) out[keys[i]] = v;
    }
    // Şarkı değişince kapağı yeniden gönder (aynı albümdeki şarkıların kapağı aynı olabilir).
    NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
    if (![title isEqual:lastTitle]) { lastTitle = [title copy]; lastArtHash = 0; }
    NSDate *ts = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    if ([ts isKindOfClass:[NSDate class]]) out[@"Timestamp"] = @([ts timeIntervalSince1970]);
    NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    if ([art isKindOfClass:[NSData class]] && art.length > 0) {
        NSUInteger h = art.length ^ [[art subdataWithRange:NSMakeRange(0, MIN(art.length, 512))] hash];
        if (h != lastArtHash) {
            lastArtHash = h;
            out[@"Artwork"] = [art base64EncodedStringWithOptions:0];
        }
    } else {
        lastArtHash = 0;
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:out options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void poll(dispatch_queue_t q) {
    getInfo(q, ^(NSDictionary *info) {
        getPID(q, ^(int pid) {
            getPlaying(q, ^(BOOL playing) {
                emit(info ?: @{}, pid, playing);
            });
        });
    });
}

static void readCommands(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        char line[64];
        while (fgets(line, sizeof line, stdin)) {
            int cmd = -1;
            if (strncmp(line, "toggle", 6) == 0) cmd = 2;
            else if (strncmp(line, "next", 4) == 0) cmd = 4;
            else if (strncmp(line, "prev", 4) == 0) cmd = 5;
            if (cmd >= 0) sendCommand(cmd, nil);
        }
        exit(0);  // uygulama kapandıysa yardımcı da kapansın
    });
}

// perl'ün DynaLoader'ı bu işlevi XS işlevi gibi çağırır; argümanları yok sayıyoruz.
void NowPlayingRun(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!h) { fprintf(stderr, "MediaRemote yok\n"); exit(1); }
    getInfo = (MRGetInfo)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
    getPID = (MRGetPID)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationPID");
    getPlaying = (MRGetPlaying)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    sendCommand = (MRSendCommand)dlsym(h, "MRMediaRemoteSendCommand");
    if (!getInfo || !getPID || !getPlaying || !sendCommand) { fprintf(stderr, "MediaRemote işlevleri yok\n"); exit(1); }

    readCommands();
    dispatch_queue_t q = dispatch_queue_create("nowplaying", DISPATCH_QUEUE_SERIAL);
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
    dispatch_source_set_timer(t, DISPATCH_TIME_NOW, NSEC_PER_SEC, NSEC_PER_SEC / 10);
    dispatch_source_set_event_handler(t, ^{ poll(q); });
    dispatch_resume(t);
    CFRunLoopRun();
}
