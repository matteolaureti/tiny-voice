#include "Endpoint.h"
#import "Engine.h"
#import <AVFAudio/AVFAudio.h>
#include <algorithm>
#include <atomic>
#include <memory>
#include <pthread.h>
#include <thread>
static void until(double target) {
    auto wait = target - clockSeconds();
    if (wait > 0)
        std::this_thread::sleep_for(std::chrono::duration<double>(wait));
}
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 4) {
            fprintf(stderr, "usage: replay LANGUAGE SPEED|batch FILE...\n");
            return 2;
        }
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
        double t0 = clockSeconds();
        Packs *packs = [[Packs alloc]
            initWithManifest:@"dictation/packs.json"
                   directory:NSProcessInfo.processInfo.environment[@"TV_PACKS"] ?: @".build/models"];
        BeamEngine *engine = [[BeamEngine alloc] initWithDirectory:@".build/models" packs:packs];
        if (engine.failure) {
            fprintf(stderr, "%s\n", engine.failure.UTF8String);
            return 1;
        }
        fprintf(stderr, "load %.3f s, languages %s\n", clockSeconds() - t0,
                [engine.languages componentsJoinedByString:@","].UTF8String);
        if (![engine prepare:@(argv[1])])
            return 3;
        bool batch = !strcmp(argv[2], "batch");
        double speed = batch ? 1 : atof(argv[2]);
        if (!(speed >= 1 && speed <= 100))
            return 2;
        dispatch_queue_t q = dispatch_queue_create(
            "local.beam.replay",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
        for (int i = 3; i < argc; i++)
            @autoreleasepool {
                double fileStart = clockSeconds();
                NSString *path = @(argv[i]);
                NSError *err = nil;
                AVAudioFile *file = [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:path]
                                                                  error:&err];
                if (!file || file.processingFormat.channelCount != 1 ||
                    file.processingFormat.sampleRate != 16000 || file.length <= 0 ||
                    file.length > 16000 * 3600)
                    return 4;
                AVAudioPCMBuffer *buf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat
                                                                      frameCapacity:file.length];
                AVAudioPCMBuffer *tmp = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat
                                                                      frameCapacity:16000];
                while (file.framePosition < file.length) {
                    if (![file readIntoBuffer:tmp error:&err] || !tmp.frameLength ||
                        buf.frameLength + tmp.frameLength > buf.frameCapacity)
                        return 5;
                    memcpy(buf.floatChannelData[0] + buf.frameLength, tmp.floatChannelData[0],
                           tmp.frameLength * sizeof(float));
                    buf.frameLength += tmp.frameLength;
                }
                if (buf.frameLength != file.length)
                    return 5;
                if (batch) {
                    if (![engine begin:@(argv[1])])
                        return 6;
                    [engine feed:buf.floatChannelData[0] count:buf.frameLength];
                    NSString *result = [engine finish];
                    double elapsed = clockSeconds() - fileStart;
                    if (engine.failure || !result || engine.samples != buf.frameLength)
                        return 7;
                    NSDictionary *row = @{
                        @"file" : path.lastPathComponent, @"duration" : @(buf.frameLength / 16000.),
                        @"text" : result, @"seconds" : @(elapsed), @"language" : engine.selected ?: @""
                    };
                    NSData *out = [NSJSONSerialization dataWithJSONObject:row options:0 error:&err];
                    if (!out)
                        return 8;
                    fwrite(out.bytes, 1, out.length, stdout);
                    puts("");
                    fflush(stdout);
                    continue;
                }
                auto updates = std::make_shared<std::atomic<int>>(0);
                if (!getenv("TV_NO_LIVE"))
                    engine.preview = ^(NSString *v) {
                      if (v.length)
                          ++*updates;
                    };
                if (![engine begin:@(argv[1])])
                    return 6;
                int n = buf.frameLength;
                double duration = n / 16000.;
                double prefix = std::max(0., duration - 1.);
                double start = clockSeconds(), end = start + prefix / speed + (duration - prefix);
                double release = end - std::min(duration, audioTail);
                double key = 0;
                __block unsigned completed = 0;
                Endpoint endpoint;
                int cut = std::max(0, n - Endpoint::tail);
                bool early = false;
                int partials = 0;
                for (int off = 0; off < n;) {
                    if (off == cut) {
                        until(release);
                        key = clockSeconds();
                        partials = updates->load();
                        early = endpoint.quiet() && !getenv("TV_FULL_TAIL");
                        dispatch_async(q, ^{
                          [engine stopPreview];
                          completed = (unsigned)engine.committed;
                        });
                        if (early)
                            break;
                    }
                    int k = std::min(640, (off < cut ? cut : n) - off);
                    double pos = (off + k) / 16000.;
                    double due = start + std::min(prefix, pos) / speed + std::max(0., pos - prefix);
                    until(due);
                    endpoint.push(buf.floatChannelData[0] + off, k);
                    dispatch_async(q, ^{
                      @autoreleasepool {
                          [engine feed:buf.floatChannelData[0] + off count:k];
                      }
                    });
                    off += k;
                }
                double stop = clockSeconds();
                __block NSString *text;
                dispatch_sync(q, ^{
                  if (early)
                      [engine padTail];
                  text = [engine finish];
                });
                double done = clockSeconds();
                if (!key || engine.failure || engine.samples != n)
                    return 7;
                NSDictionary *row = @{
                    @"file" : path.lastPathComponent,
                    @"duration" : @(duration),
                    @"text" : text,
                    @"pre_words" : @(completed),
                    @"after_ms" : @((done - stop) * 1000),
                    @"key_ms" : @((done - key) * 1000),
                    @"tail_ms" : @((stop - key) * 1000),
                    @"early" : @(early),
                    @"partials" : @(partials),
                    @"language" : engine.selected ?: @"",
                    @"speed" : @(speed)
                };
                NSData *out = [NSJSONSerialization dataWithJSONObject:row options:0 error:&err];
                if (!out)
                    return 8;
                fwrite(out.bytes, 1, out.length, stdout);
                puts("");
                fflush(stdout);
            }
    }
}
