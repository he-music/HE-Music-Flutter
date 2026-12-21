#import "MixEdgeReader.h"
#import <AudioToolbox/AudioToolbox.h>
#if TARGET_OS_OSX
#import <FlutterMacOS/FlutterMacOS.h>
#else
#import <Flutter/Flutter.h>
#endif

// AudioFile seeks in a single cached range. Only worker threads wait for I/O.
@interface MixEdgeReader ()
@property (atomic) BOOL cancelled;
@property (atomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableURLRequest *request;
@property (nonatomic, strong) NSMutableData *page;
@property (nonatomic) NSUInteger pagesRead;
@property (nonatomic) SInt64 offset;
@property (nonatomic) SInt64 size;
@property (nonatomic, strong) dispatch_semaphore_t ready;
@end

@implementation MixEdgeReader
- (void)cancel {
    @synchronized (self) {
        self.cancelled = YES;
        [self.session invalidateAndCancel];
    }
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
        didReceiveResponse:(NSURLResponse *)response
        completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    NSString *range = [http valueForHTTPHeaderField:@"Content-Range"];
    long long start, end, total;
    if (http.statusCode == 206 && range &&
        sscanf(range.UTF8String, "bytes %lld-%lld/%lld", &start, &end, &total) == 3 &&
        start == _offset && end - start < 256 * 1024) {
        _size = total;
        completionHandler(NSURLSessionResponseAllow);
    } else {
        // Cancel at the headers if the origin ignores Range.
        completionHandler(NSURLSessionResponseCancel);
    }
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    [_page appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) _page = nil;
    dispatch_semaphore_signal(_ready);
}

- (BOOL)loadPage:(SInt64)start {
    // Cap AudioFile scans on unindexed streams at 64 × 256 KiB per edge.
    if (_pagesRead == 64) return NO;
    _pagesRead++;
    _offset = start;
    _page = [NSMutableData data];
    SInt64 last = start + 256 * 1024 - 1;
    if (_size) last = MIN(last, _size - 1);
    [_request setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", start, last] forHTTPHeaderField:@"Range"];
    @synchronized (self) {
        if (self.cancelled) return NO;
        NSURLSessionDataTask *task = [self.session dataTaskWithRequest:_request];
        if (!task) return NO;
        [task resume];
    }
    dispatch_semaphore_wait(_ready, DISPATCH_TIME_FOREVER);
    return _page.length && !self.cancelled;
}

static SInt64 edgeSize(void *context) {
    return ((__bridge MixEdgeReader *)context).size;
}

static OSStatus edgeRead(void *context, SInt64 pos, UInt32 count, void *bytes, UInt32 *actual) {
    MixEdgeReader *reader = (__bridge MixEdgeReader *)context;
    *actual = 0;
    while (*actual < count && pos < reader.size) {
        if (reader.cancelled) return kAudioFileNotOpenError;
        if (pos < reader.offset || pos >= reader.offset + (SInt64)reader.page.length) {
            if (![reader loadPage:pos]) return kAudioFileUnspecifiedError;
        }
        NSUInteger offset = pos - reader.offset;
        UInt32 n = (UInt32)MIN(count - *actual, reader.page.length - offset);
        memcpy((char *)bytes + *actual, (const char *)reader.page.bytes + offset, n);
        *actual += n;
        pos += n;
    }
    return noErr;
}

- (NSArray *)read:(NSDictionary *)args {
    NSURL *url = [NSURL URLWithString:args[@"uri"]];
    AudioFileID file = NULL;
    ExtAudioFileRef audio = NULL;
    @try {
        if (self.cancelled) return nil;
        if (url.isFileURL) {
            if (ExtAudioFileOpenURL((__bridge CFURLRef)url, &audio)) return nil;
        } else {
            _ready = dispatch_semaphore_create(0);
            _request = [NSMutableURLRequest requestWithURL:url];
            _request.allHTTPHeaderFields = args[@"headers"];
            [_request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
            self.session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration
                delegate:self delegateQueue:nil];
            if (![self loadPage:0]) return nil;
            if (AudioFileOpenWithCallbacks((__bridge void *)self, edgeRead, NULL, edgeSize, NULL, 0, &file) ||
                ExtAudioFileWrapAudioFileID(file, false, &audio)) return nil;
        }
        AudioStreamBasicDescription src = {0};
        UInt32 size = sizeof(src);
        if (ExtAudioFileGetProperty(audio, kExtAudioFileProperty_FileDataFormat, &size, &src)) return nil;
        // Asking ExtAudioFile for mono can select just the left channel.
        // Resample interleaved frames, then average all channels as on Android.
        UInt32 channels = src.mChannelsPerFrame;
        UInt32 stride = channels * sizeof(float);
        AudioStreamBasicDescription dst = {
            .mSampleRate = 12000, .mFormatID = kAudioFormatLinearPCM,
            .mFormatFlags = kAudioFormatFlagsNativeFloatPacked,
            .mBytesPerPacket = stride, .mFramesPerPacket = 1, .mBytesPerFrame = stride,
            .mChannelsPerFrame = channels, .mBitsPerChannel = 32
        };
        if (ExtAudioFileSetProperty(audio, kExtAudioFileProperty_ClientDataFormat, sizeof(dst), &dst)) return nil;
        SInt64 start = [args[@"startUs"] longLongValue];
        if (start && ExtAudioFileSeek(audio, (SInt64)(start * src.mSampleRate / 1e6))) return nil;
        UInt32 frames = (UInt32)(([args[@"endUs"] longLongValue] - start) * 12000 / 1000000);
        NSMutableData *data = [NSMutableData dataWithLength:frames * sizeof(float)];
        NSMutableData *block = [NSMutableData dataWithLength:4096 * stride];
        float *mono = data.mutableBytes;
        UInt32 used = 0;
        while (used < frames && !self.cancelled) {
            UInt32 n = MIN(4096, frames - used);
            float *input = block.mutableBytes;
            AudioBufferList output = {1, {{channels, n * stride, input}}};
            if (ExtAudioFileRead(audio, &n, &output)) return nil;
            if (!n) break;
            for (UInt32 i = 0; i < n; i++) {
                float sum = 0;
                for (UInt32 c = 0; c < channels; c++) sum += *input++;
                mono[used++] = sum / channels;
            }
        }
        if (!used || self.cancelled) return nil;
        data.length = used * sizeof(float);
        return @[@12000, [FlutterStandardTypedData typedDataWithFloat32:data]];
    } @finally {
        if (audio) ExtAudioFileDispose(audio);
        if (file) AudioFileClose(file);
        [self.session invalidateAndCancel];
    }
}
@end
