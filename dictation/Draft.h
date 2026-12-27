#pragma once
#include "tinyasr.h"
#import <Foundation/Foundation.h>
#include <memory>

extern thread_local bool drafting;
using ModelHandle = std::shared_ptr<tinyasr_models>;
typedef void (^DraftUpdate)(NSString *text);

// A separate session owns provisional text. Finishing the file never waits
// on queued partials, even when a long prefix arrives after language ID.
@interface LiveDraft : NSObject
- (instancetype)initWithModel:(ModelHandle)model language:(NSString *)lang update:(DraftUpdate)update;
- (void)append:(const float *)pcm count:(size_t)count;
- (void)stop;
@end
