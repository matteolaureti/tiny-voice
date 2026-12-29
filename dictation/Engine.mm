#import "Engine.h"
#import "Draft.h"
#include "Endpoint.h"
#import "Strings.h"
#include "tinyasr.h"
#include "tinylid.h"
// AVAudioFile reading our 16 kHz Float32 WAVs returned 15,360 frames
// per full read on the reference Mac, including for a 16,000-frame buffer.
static constexpr size_t pollSamples = 15360;

// Only final recognition fans out. Drafts cannot take the worker pool
// away from the final Beam 8 pass when the shortcut is released.
static void schedule(void *, size_t n, tinyasr_task task, void *ctx) {
    if (drafting || n == 1) {
        for (size_t i = 0; i < n; ++i)
            task(ctx, i);
    } else {
        dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
    }
}
// Only choose a provisional language for warm-up and live captions.
// TinyLID makes the independent final decision from the audio.
static NSString *preferredDraft(NSArray<NSString *> *codes) {
    for (NSString *locale in NSLocale.preferredLanguages) {
        if ([codes containsObject:locale])
            return locale;
        NSString *base = [NSLocale localeWithLocaleIdentifier:locale].languageCode;
        if (base && [codes containsObject:base])
            return base;
    }
    return [codes containsObject:@"en"] ? @"en" : codes.firstObject;
}

// Owners serialize calls on a single queue. A new session never inherits context.
@implementation BeamEngine {
    ModelHandle _models;
    LiveDraft *_draft;
    BOOL _previewStopped;
    NSString *_draftLanguage, *_lastLanguage;
    size_t _previewPrefix;
    tinyasr_file *_file;
    NSMutableString *_words;
    NSUInteger _count;
    Packs *_packs;
    NSDictionary *_routes, *_active;
    NSString *_vad, *_candidates;
    TinylidModel *_lid;
    NSMutableData *_pending;
    NSUInteger _nextCheck;
}
- (instancetype)initWithDirectory:(NSString *)dir packs:(Packs *)packs {
    if ((self = [super init])) {
        setenv("ASR_BATCH", "1", 1);
        _packs = packs;
        _vad = [dir stringByAppendingPathComponent:@"silero_vad.onnx"];
        NSData *model = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:@"tinylid.bin"]];
        NSData *vad = [NSData dataWithContentsOfFile:_vad];
        _lid = tinylid_load((const uint8_t *)model.bytes, model.length);
        if (!_packs || !_lid || tinylid_set_vad(_lid, (const uint8_t *)vad.bytes, vad.length) != 0) {
            _failure = TV(@"Check the detector and catalog files");
            return self;
        }
        tinylid_set_threads(_lid, 4);
        NSMutableArray *codes = [NSMutableArray array];
        for (unsigned i = 0; i < tinylid_num_languages(_lid); i++)
            [codes addObject:@(tinylid_language(_lid, i))];
        _lidCodes = [codes copy];
        [self reload];
    }
    return self;
}
- (void)reload {
    [self cancel];
    _routes = [_packs routes];
    // Keep the warm recognizer when adding an unrelated speech pack.
    if (_active && ![_routes.allValues containsObject:_active]) {
        _models.reset();
        _active = nil;
    }
    _languages = [_routes.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableOrderedSet *ordered = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *p in _packs.all)
        for (NSString *l in p[@"languages"])
            if (_routes[l])
                [ordered addObject:l];
    _candidates = [ordered.array componentsJoinedByString:@","];
    _failure = nil;
}
- (NSString *)automaticCode:(NSString *)code {
    NSString *preferred = automaticWritingSystem(code, NSUserDefaults.standardUserDefaults);
    return _routes[preferred] && _routes[preferred] == _routes[code] ? preferred : code;
}
- (BOOL)prepare:(NSString *)language {
    _failure = nil;
    if ([language isEqual:@"auto"]) {
        if (_models || !_languages.count)
            return _models != nullptr;
        language = [self automaticCode:preferredDraft(_languages)];
    }
    NSDictionary *pack = _routes[language];
    if (!pack) {
        _failure = TV(@"Download the language pack");
        return NO;
    }
    if (_models && _active == pack)
        return YES;
    NSString *path = [_packs verifiedPath:pack];
    if (!path) {
        _failure = TV(@"Invalid model. Remove it and download it again.");
        return NO;
    }
    char error[512] = {};
    _models.reset();
    _active = nil;
    _models.reset(
        tinyasr_load_file(path.fileSystemRepresentation, _vad.fileSystemRepresentation, error, sizeof error),
        tinyasr_free);
    if (!_models) {
        _failure = @(error);
        return NO;
    }
    _active = pack;
    tinyasr_set_parallel_for(_models.get(), schedule, nullptr, 4);
    return YES;
}
- (void)stopPreview {
    _previewStopped = YES;
    [_draft stop];
    _draft = nil;
    _draftLanguage = nil;
    _previewPrefix = 0;
}
- (void)cancel {
    [self stopPreview];
    if (_file)
        tinyasr_file_free(_file);
    _file = nullptr;
    _words = nil;
    _pending = nil;
}
- (BOOL)startFile:(NSString *)language {
    if (![self prepare:language])
        return NO;
    char error[512] = {};
    _file = tinyasr_file_new(_models.get(), language.UTF8String, 8, error, sizeof error);
    if (!_file) {
        _failure = @(error);
        return NO;
    }
    if (_preview && !_previewStopped) {
        if (![_draftLanguage isEqual:language]) {
            [_draft stop];
            _draft = [[LiveDraft alloc] initWithModel:_models language:language update:_preview];
            _previewPrefix = 0;
        }
    }
    _lastLanguage = language;
    _selected = language;
    _words = [NSMutableString string];
    return YES;
}
- (BOOL)begin:(NSString *)language {
    [self cancel];
    _failure = nil;
    _previewStopped = NO;
    _selected = nil;
    _samples = _committed = _count = 0;
    if ([language isEqual:@"auto"] && _languages.count) {
        // Preview the most recent language immediately. TinyLID chooses the
        // final recognition language independently. Replay the prefix only if
        // its decision requires a different streaming session.
        if (_preview && _models && _active) {
            NSString *guess = (_lastLanguage && _routes[_lastLanguage] == _active) ? _lastLanguage : nil;
            if (!guess)
                guess = preferredDraft(_active[@"languages"]);
            _draftLanguage = [self automaticCode:guess];
            _draft = [[LiveDraft alloc] initWithModel:_models language:_draftLanguage update:_preview];
        }
        _pending = [NSMutableData data];
        _nextCheck = 2 * 16000;
        return YES;
    }
    return [self startFile:language];
}
// Listen to up to eight recent seconds, retaining the entire prefix until a
// language is chosen. Replay it through the same fixed polling boundaries.
- (void)identify:(BOOL)final {
    const float *pcm = (const float *)_pending.bytes;
    NSUInteger n = _pending.length / sizeof(float);
    if (!n)
        return;
    NSUInteger window = MIN(n, 8 * 16000);
    char code[64] = {};
    float confidence = 0;
    int status = tinylid_detect(_lid, pcm + n - window, window, _candidates.UTF8String, code, sizeof code,
                                &confidence);
    if (status < 0) {
        _failure = TV(@"Language detection failed");
        return;
    }
    if (!status || (!final && n < 8 * 16000 && confidence < (n < 64000 ? 0.97f : 0.7f)))
        return;
    if (![self startFile:[self automaticCode:@(code)]])
        return;
    if (!final && _identified) _identified(_selected);
    NSData *prefix = _pending;
    _pending = nil;
    [self feed:(const float *)prefix.bytes count:n];
}
- (void)drain {
    while (const char *json = tinyasr_file_next(_file)) {
        NSData *bytes = [NSData dataWithBytes:json length:strlen(json)];
        NSArray *items = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
        if (![items isKindOfClass:NSArray.class]) {
            _failure = TV(@"Invalid response");
            break;
        }
        for (NSDictionary *item in items) {
            if (_count && ![item[@"join"] boolValue])
                [_words appendString:@" "];
            [_words appendString:item[@"text"]];
            ++_count;
        }
    }
}
- (void)feed:(const float *)pcm count:(size_t)n {
    while (n && _pending && !_failure) {
        NSUInteger k = MIN(n, _nextCheck - _pending.length / sizeof(float));
        [_pending appendBytes:pcm length:k * sizeof(float)];
        if (_draft) {
            [_draft append:pcm count:k];
            _previewPrefix += k;
        }
        pcm += k;
        n -= k;
        if (_pending.length == _nextCheck * sizeof(float)) {
            _nextCheck = _nextCheck == 32000 ? 64000 : _nextCheck + 64000;
            [self identify:NO];
        }
    }
    if (!_file || _failure || !n)
        return;
    size_t skip = MIN(_previewPrefix, n);
    _previewPrefix -= skip;
    [_draft append:pcm + skip count:n - skip];
    // Upstream decides which leading silence to discard when polled.
    // Preserve the polling boundaries of the validated Beam 8 file runner,
    // independently of the size of the microphone callbacks.
    while (n) {
        size_t k = MIN(n, pollSamples - (_samples % pollSamples));
        tinyasr_file_push(_file, pcm, k);
        _samples += k;
        pcm += k;
        n -= k;
        if (!(_samples % pollSamples)) {
            [self drain];
            _committed = _count;
        }
    }
}
- (void)padTail {
    static const float silent[Endpoint::tail] = {};
    [self feed:silent count:Endpoint::tail];
}
- (NSString *)finish {
    [self stopPreview];
    if (_pending && !_failure)
        [self identify:YES];
    if (!_file) {
        _samples = _pending.length / sizeof(float);
        [self cancel];
        return @"";
    }
    if (_samples % pollSamples)
        [self drain];
    tinyasr_file_finish(_file);
    [self drain];
    NSString *result = [_words copy];
    [self cancel];
    return _failure ? @"" : result;
}
- (void)dealloc {
    if (_lid)
        tinylid_free(_lid);
    [self cancel];
    _models.reset();
}
@end
