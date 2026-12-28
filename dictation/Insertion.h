#import <AppKit/AppKit.h>

@interface Insertion : NSObject
// Called on the main queue at the start of a global shortcut. No field
// contents are read. Only a PID and the focused AX element are retained.
+ (instancetype)capture;
// Call once on the main queue to finish after any pending focus lookup.
- (void)whenReady:(dispatch_block_t)action;
// A change count allows Paste to reuse the explicit copy only
// while that exact clipboard revision still belongs to this dictation.
+ (NSNumber *)copyTranscript:(NSString *)text;
- (NSString *)insert:(NSString *)text copiedRevision:(NSNumber *)revision;
+ (BOOL)trusted;
+ (void)requestPermission;
@end
