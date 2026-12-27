// Isolated AX and event doubles. Never read or modify the general clipboard,
// post a real keystroke or request Accessibility during these tests.
#import "../dictation/Insertion.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#include <cassert>
static bool allowed = true, writable = true, secure = false;
static pid_t front = 12345;
static int identity = 1, posts = 0, writes = 0;
static NSString *result;
static NSPasteboard *board;
@interface Destination : NSObject
@end
@implementation Destination
+ (instancetype)sharedWorkspace {
    return [Destination new];
}
- (instancetype)frontmostApplication {
    return self;
}
- (pid_t)processIdentifier {
    return front;
}
+ (NSPasteboard *)generalPasteboard {
    return board;
}
@end
static AXError readMock(AXUIElementRef, CFStringRef name, CFTypeRef *value) {
    if (CFEqual(name, kAXFocusedUIElementAttribute)) {
        *value = AXUIElementCreateApplication(identity);
        return kAXErrorSuccess;
    }
    id x = nil;
    if (CFEqual(name, kAXRoleAttribute))
        x = @"AXTextArea";
    if (CFEqual(name, kAXSubroleAttribute) && secure)
        x = @"AXSecureTextField";
    if (CFEqual(name, kAXSelectedTextRangeAttribute))
        x = @YES;
    if (!x)
        return kAXErrorAttributeUnsupported;
    *value = CFBridgingRetain(x);
    return kAXErrorSuccess;
}
static AXError writeMock(AXUIElementRef, CFStringRef name, CFTypeRef text) {
    assert(CFEqual(name, kAXSelectedTextAttribute));
    ++writes;
    result = [(__bridge NSString *)text copy];
    return kAXErrorSuccess;
}
static void postMock(pid_t pid, CGEventRef event) {
    assert(pid == front && CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode) == kVK_ANSI_V);
    assert(CGEventGetFlags(event) & kCGEventFlagMaskCommand);
    ++posts;
}
#define NSWorkspace Destination
// The generalPasteboard getter below instead uses a private, named pasteboard.
#define generalPasteboard pasteboardForInsertionTest
@interface NSPasteboard (InsertionTest)
+ (NSPasteboard *)pasteboardForInsertionTest;
@end
@implementation NSPasteboard (InsertionTest)
+ (NSPasteboard *)pasteboardForInsertionTest {
    return board;
}
@end
#define AXIsProcessTrusted() allowed
#define AXUIElementCopyAttributeValue readMock
#define AXUIElementSetAttributeValue writeMock
#define AXUIElementSetMessagingTimeout(a, b) ((void)0)
#define AXUIElementGetPid(a, b) (*(b) = front, kAXErrorSuccess)
#define AXUIElementIsAttributeSettable(a, b, c) (*(c) = writable, kAXErrorSuccess)
#define CGEventPostToPid postMock
#include "../dictation/Insertion.mm"

int main() {
    @autoreleasepool {
        board = [NSPasteboard pasteboardWithUniqueName];
        [board clearContents];
        [board setString:@"saved" forType:NSPasteboardTypeString];
        Insertion *d = [Insertion capture];
        assert(![d insert:@"Café in Rome." copiedRevision:nil] && writes == 1 &&
               [result isEqual:@"Café in Rome."]);
        assert([d insert:@"duplicate" copiedRevision:nil]);
        d = [Insertion capture];
        ++front;
        assert([d insert:@"wrong app" copiedRevision:nil]);
        d = [Insertion capture];
        ++identity;
        assert([d insert:@"wrong field" copiedRevision:nil]);
        secure = true;
        assert([[Insertion capture] insert:@"protected" copiedRevision:nil]);
        secure = false;
        allowed = false;
        assert([[Insertion capture] insert:@"denied" copiedRevision:nil]);
        allowed = true;
        assert(writes == 1 && !posts);
        writable = false;
        assert(![[Insertion capture] insert:@"paste" copiedRevision:nil] && posts == 2);
        assert([[board stringForType:NSPasteboardTypeString] isEqual:@"paste"]);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.7]];
        assert([[board stringForType:NSPasteboardTypeString] isEqual:@"saved"]);
        assert(![[Insertion capture] insert:@"again" copiedRevision:nil] && posts == 4);
        [board clearContents];
        [board setString:@"new" forType:NSPasteboardTypeString];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.7]];
        assert([[board stringForType:NSPasteboardTypeString] isEqual:@"new"]);
        [board clearContents];
        [board setData:[NSData data] forType:NSPasteboardTypeRTF];
        assert([[Insertion capture] insert:@"no temporary paste" copiedRevision:nil]);
        NSNumber *revision = [Insertion copyTranscript:@"Café in Rome."];
        assert(revision && [board.types containsObject:NSPasteboardTypeString]);
        assert(![[Insertion capture] insert:@"Café in Rome." copiedRevision:revision] && posts == 6);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.7]];
        assert(board.changeCount == revision.integerValue &&
               [[board stringForType:NSPasteboardTypeString] isEqual:@"Café in Rome."]);
        assert(![Insertion copyTranscript:@""] && board.changeCount == revision.integerValue);
        [board clearContents];
        [board setString:@"other" forType:NSPasteboardTypeString];
        assert([[Insertion capture] insert:@"stale" copiedRevision:revision] && posts == 6);
        assert([[board stringForType:NSPasteboardTypeString] isEqual:@"other"]);
        [board releaseGlobally];
        puts("Insertion checks passed");
    }
}
