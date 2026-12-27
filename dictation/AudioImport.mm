#import "AudioImport.h"
#import <AudioToolbox/AudioToolbox.h>
#include <unistd.h>
#include <cerrno>
#include <algorithm>
#include <cmath>
#include <memory>
#include <vector>

NSArray<UTType *> *audioFileTypes(void) {
    // Include containers whose preferred type isn't a subtype of public.audio.
    NSMutableOrderedSet *types = [NSMutableOrderedSet orderedSetWithObject:UTTypeAudio];
    CFArrayRef extensions = nullptr;
    UInt32 size = sizeof extensions;
    if (!AudioFileGetGlobalInfo(kAudioFileGlobalInfo_AllExtensions, 0, nullptr, &size, &extensions)) {
        for (NSString *ext in CFBridgingRelease(extensions)) {
            UTType *type = [UTType typeWithFilenameExtension:ext];
            if (type)
                [types addObject:type];
        }
    }
    for (NSString *ext in @[ @"ogg", @"oga", @"opus", @"flac", @"webm", @"weba", @"wma",
                              @"mka", @"mkv", @"mov", @"mp4", @"ape", @"wv", @"dts" ]) {
        UTType *type = [UTType typeWithFilenameExtension:ext];
        if (type)
            [types addObject:type];
    }
    return types.array;
}

BOOL readAudioFile(NSURL *url, AudioConsumer consume) {
    ExtAudioFileRef file = nullptr;
    if (!url.isFileURL || ExtAudioFileOpenURL((__bridge CFURLRef)url, &file))
        return NO;
    std::unique_ptr<OpaqueExtAudioFile, decltype(&ExtAudioFileDispose)> owner(file, ExtAudioFileDispose);
    AudioStreamBasicDescription source = {};
    UInt32 size = sizeof source;
    if (ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileDataFormat, &size, &source) ||
        !std::isfinite(source.mSampleRate) || source.mSampleRate <= 0 || !source.mChannelsPerFrame ||
        source.mChannelsPerFrame > 64)
        return NO;
    SInt64 length = 0;
    size = sizeof length;
    if (ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileLengthFrames, &size, &length))
        length = 0;
    // The Ogg FLAC decoder can stop after its first page and report
    // success. Without a trusted length, use the fallback for that container.
    if (source.mFormatID == kAudioFormatFLAC && length <= 0) {
        AudioFileID audio = nullptr;
        AudioFileTypeID type = 0;
        size = sizeof audio;
        if (ExtAudioFileGetProperty(file, kExtAudioFileProperty_AudioFile, &size, &audio))
            return NO;
        size = sizeof type;
        if (AudioFileGetProperty(audio, kAudioFilePropertyFileFormat, &size, &type) || type == 'Oggf')
            return NO;
    }
    AudioStreamBasicDescription pcm = {};
    pcm.mSampleRate = 16000;
    pcm.mFormatID = kAudioFormatLinearPCM;
    pcm.mFormatFlags = kAudioFormatFlagsNativeFloatPacked;
    // A one-channel client format can silently select the first input
    // channel. Preserve the channels through resampling, then mix explicitly.
    UInt32 channels = source.mChannelsPerFrame;
    pcm.mBytesPerPacket = pcm.mBytesPerFrame = channels * sizeof(float);
    pcm.mFramesPerPacket = 1;
    pcm.mChannelsPerFrame = channels;
    pcm.mBitsPerChannel = 32;
    if (ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat, sizeof pcm, &pcm))
        return NO;

    // Compressed streams can report an approximate length. Always read to EOF.
    constexpr UInt32 capacity = 8192;
    std::vector<float> samples(capacity * channels);
    uint64_t frames = 0;
    while (true) {
        @autoreleasepool {
            AudioBufferList buffers = {1, {{channels, capacity * pcm.mBytesPerFrame, samples.data()}}};
            UInt32 count = capacity;
            if (ExtAudioFileRead(file, &count, &buffers))
                return NO;
            if (!count) {
                // Some OS versions signal early EOF on Ogg FLAC. Lossless
                // frame counts are reliable, unlike VBR packet estimates.
                if (source.mFormatID == kAudioFormatFLAC && length > 0 &&
                    frames + 32 < length * 16000. / source.mSampleRate)
                    return NO;
                return frames > 0;
            }
            if (channels > 1) {
                for (UInt32 i = 0; i < count; ++i) {
                    float sum = 0;
                    for (UInt32 c = 0; c < channels; ++c)
                        sum += samples[i * channels + c];
                    samples[i] = sum / channels;
                }
            }
            frames += count;
            double fraction = length > 0 ? std::min(.99, frames * source.mSampleRate / (16000. * length)) : -1;
            if (!consume(samples.data(), count, fraction))
                return NO;
        }
    }
}

NSURL *localFFmpeg(void) {
    for (NSString *path in @[ @"/opt/homebrew/bin/ffmpeg", @"/usr/local/bin/ffmpeg", @"/opt/local/bin/ffmpeg" ]) {
        if ([NSFileManager.defaultManager isExecutableFileAtPath:path])
            return [NSURL fileURLWithPath:path.stringByResolvingSymlinksInPath];
    }
    return nil;
}

BOOL readAudioWithFFmpeg(NSURL *program, NSURL *url, NSProgress *progress, AudioConsumer consume) {
    if (!url.isFileURL || !program || ![program isEqual:localFFmpeg()] || progress.cancelled)
        return NO;
    NSFileHandle *input = [NSFileHandle fileHandleForReadingFromURL:url error:nil];
    if (!input)
        return NO;
    // Feed the selected file through stdin. No shell, secondary file URLs,
    // network protocols, temporary audio, or filenames in process arguments.
    NSTask *task = [NSTask new];
    task.executableURL = program;
    task.arguments = @[ @"-nostdin", @"-v", @"error", @"-protocol_whitelist", @"pipe",
                        @"-i", @"pipe:0", @"-map", @"0:a:0", @"-ar", @"16000",
                        @"-ac", @"1", @"-f", @"f32le", @"pipe:1" ];
    task.environment = @{ @"PATH" : @"/usr/bin:/bin" };
    NSPipe *pipe = [NSPipe pipe];
    task.standardInput = input;
    task.standardOutput = pipe;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil])
        return NO;
    progress.cancellationHandler = ^{
      if (task.running)
          [task terminate];
    };
    float samples[8192];
    size_t bytes = 0;
    BOOL valid = YES, any = NO;
    while (!progress.cancelled) {
        ssize_t n = read(pipe.fileHandleForReading.fileDescriptor, (char *)samples + bytes, sizeof samples - bytes);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0) {
            valid = !n && !bytes;
            break;
        }
        bytes += n;
        size_t count = bytes / sizeof(float);
        if (count) {
            any = YES;
            @autoreleasepool {
                if (!consume(samples, count, -1)) {
                    valid = NO;
                    break;
                }
            }
            bytes %= sizeof(float);
            memmove(samples, samples + count, bytes);
        }
    }
    [pipe.fileHandleForReading closeFile];
    if ((!valid || progress.cancelled) && task.running)
        [task terminate];
    [task waitUntilExit];
    progress.cancellationHandler = nil;
    return valid && any && !progress.cancelled && task.terminationStatus == 0;
}
