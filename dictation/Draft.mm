#import "Draft.h"
#include <atomic>
#include <chrono>

thread_local bool drafting = false;
static double monotonic() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
static void appendWords(NSMutableString *dst, NSArray *items) {
    for (NSDictionary *item in items) {
        if (dst.length && ![item[@"join"] boolValue])
            [dst appendString:@" "];
        [dst appendString:item[@"text"]];
    }
}
@implementation LiveDraft {
    ModelHandle _model;
    tinyasr_session *_stream;
    NSMutableString *_stable;
    NSString *_previous;
    DraftUpdate _update;
    dispatch_queue_t _queue;
    std::atomic_bool _stopped;
}
- (instancetype)initWithModel:(ModelHandle)model language:(NSString *)lang update:(DraftUpdate)update {
    if ((self = [super init])) {
        _model = model;
        _stopped = false;
        _queue = dispatch_queue_create(
            "local.tinyvoce.preview",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        char error[512] = {};
        _stream = tinyasr_session_new(_model.get(), lang.UTF8String, monotonic, 1, 1, error, sizeof error);
        if (!_stream)
            return nil;
        _stable = [NSMutableString string];
        _update = [update copy];
    }
    return self;
}
- (void)append:(const float *)pcm count:(size_t)n {
    if (!n || _stopped.load())
        return;
    NSData *data = [NSData dataWithBytes:pcm length:n * sizeof(float)];
    dispatch_async(_queue, ^{
      @autoreleasepool {
          const float *audio = (const float *)data.bytes;
          for (size_t i = 0; i < n && !self->_stopped.load(); i += 2560) {
              drafting = true;
              const char *json = tinyasr_session_push(self->_stream, audio + i, MIN(n - i, 2560));
              drafting = false;
              if (!json || !strcmp(json, "[]"))
                  continue;
              NSArray *events = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:json
                                                                                       length:strlen(json)]
                                                                options:0
                                                                  error:nil];
              NSMutableString *text = nil;
              for (NSDictionary *event in events) {
                  if ([event[@"type"] isEqual:@"commit"]) {
                      appendWords(self->_stable, event[@"words"]);
                      text = [self->_stable mutableCopy];
                  } else if ([event[@"type"] isEqual:@"partial"]) {
                      text = [self->_stable mutableCopy];
                      appendWords(text, event[@"open"]);
                      appendWords(text, event[@"tail"]);
                  }
              }
              if (text.length && ![text isEqual:self->_previous] && !self->_stopped.load()) {
                  self->_previous = [text copy];
                  self->_update(self->_previous);
              }
          }
      }
    });
}
- (void)stop {
    _stopped = true;
}
- (void)dealloc {
    if (_stream)
        tinyasr_session_free(_stream);
}
@end
