// Isolated AX and event doubles. Never read or modify the general clipboard,
// post a real keystroke or request Accessibility during these tests.
#import "../dictation/Insertion.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#include <cassert>
static bool allowed = true, writable = true, secure = false;
static pid_t front = 12345;
static int identity = 1, posts = 0, writes = 0, transientFailures = 0;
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
        if (transientFailures > 0) {
            --transientFailures;
            return kAXErrorCannotComplete;
        }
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

static void waitForFocus(Insertion *session) {
    __block int callbacks = 0;
    [session whenReady:^{
      assert(NSThread.isMainThread);
      ++callbacks;
    }];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while (!callbacks && deadline.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    assert(callbacks == 1);
}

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
        // Web editors can advertise a writable selection but require Paste.
        writable = true;
        revision = [Insertion copyTranscript:@"native paste"];
        assert(revision);
        transientFailures = 1;
        d = [Insertion capture];
        waitForFocus(d);
        assert(![d insert:@"native paste" copiedRevision:revision] && posts == 8 && writes == 1);
        assert([d insert:@"duplicate" copiedRevision:revision] && posts == 8);
        assert(board.changeCount == revision.integerValue);
        transientFailures = 2;
        d = [Insertion capture];
        waitForFocus(d);
        assert([d insert:@"no target" copiedRevision:revision] && posts == 8);
        transientFailures = 1;
        d = [Insertion capture];
        waitForFocus(d);
        ++identity;
        assert([d insert:@"new field" copiedRevision:revision] && posts == 8);
        d = [Insertion capture];
        secure = true;
        assert([d insert:@"secure" copiedRevision:revision] && posts == 8);
        secure = false;
        d = [Insertion capture];
        [board clearContents];
        assert([d insert:@"stale" copiedRevision:revision] && posts == 8 && writes == 1);
        [board releaseGlobally];
        puts("Insertion checks passed");
    }
}
