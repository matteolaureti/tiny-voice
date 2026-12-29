#import "Packs.h"
#import <Foundation/Foundation.h>
#include <chrono>
static inline double clockSeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
static constexpr double audioTail = 0.200;
@interface BeamEngine : NSObject
@property(copy) void (^preview)(NSString *);
// Called on the engine queue if automatic detection resolves during capture.
@property(copy) void (^identified)(NSString *language);
- (void)stopPreview;
- (void)padTail;
@property(readonly) NSArray<NSString *> *languages;
@property(readonly) NSString *failure;
@property(readonly) NSUInteger samples;
@property(readonly) NSUInteger committed;
@property(readonly) NSString *selected;
@property(readonly) NSArray<NSString *> *lidCodes;
- (instancetype)initWithDirectory:(NSString *)dir packs:(Packs *)packs;
- (void)reload;
- (BOOL)prepare:(NSString *)language;
- (BOOL)begin:(NSString *)language;
- (void)feed:(const float *)pcm count:(size_t)count;
- (NSString *)finish;
- (void)cancel;
@end
