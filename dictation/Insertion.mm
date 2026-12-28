#import "Insertion.h"
#import "Strings.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

static id attribute(AXUIElementRef el, CFStringRef name) {
    CFTypeRef value = nullptr;
    if (!el || AXUIElementCopyAttributeValue(el, name, &value) != kAXErrorSuccess)
        return nil;
    return CFBridgingRelease(value);
}
static bool direct(AXUIElementRef el) {
    Boolean yes = false;
    return AXUIElementIsAttributeSettable(el, kAXSelectedTextAttribute, &yes) == kAXErrorSuccess && yes;
}
static id focused(pid_t pid, float timeout = .15, AXError *failure = nullptr) {
    if (pid <= 0 || pid == getpid())
        return nil;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, timeout);
    CFTypeRef value = nullptr;
    AXError status = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute, &value);
    CFRelease(app);
    if (failure)
        *failure = status;
    if (status != kAXErrorSuccess)
        return nil;
    id element = CFBridgingRelease(value);
    if (!element || CFGetTypeID((__bridge CFTypeRef)element) != AXUIElementGetTypeID())
        return nil;
    AXUIElementRef target = (__bridge AXUIElementRef)element;
    AXUIElementSetMessagingTimeout(target, .15);
    pid_t owner = 0;
    if (AXUIElementGetPid(target, &owner) != kAXErrorSuccess || owner != pid)
        return nil;
    NSString *role = attribute(target, kAXRoleAttribute);
    NSString *sub = attribute(target, kAXSubroleAttribute);
    if (!role || [sub isEqual:@"AXSecureTextField"] || [role isEqual:@"AXSecureTextField"] ||
        [attribute(target, CFSTR("AXProtectedContent")) boolValue])
        return nil;
    if (!direct(target)) {
        BOOL textRole =
            [role isEqual:@"AXTextArea"] || [role isEqual:@"AXTextField"] || [role isEqual:@"AXComboBox"];
        if (!textRole || !attribute(target, kAXSelectedTextRangeAttribute))
            return nil;
    }
    return element;
}
// AppKit and browser fields can expose a selection without an AX setter.
// Do not replace promised, rich, file or concealed clipboard data.
static BOOL pastePlain(pid_t pid, id original, NSString *text, NSNumber *revision) {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    NSInteger before = pb.changeCount;
    if (revision && revision.integerValue != before)
        return NO;
    if (!revision && pb.pasteboardItems.count > 1)
        return NO;
    NSPasteboardItem *saved = [NSPasteboardItem new];
    for (NSString *type in (revision ? @[] : pb.types)) {
        // AppKit lists an obsolete alias alongside the real UTI. The alias
        // is not valid for NSPasteboardItem and is restored automatically.
        if ([type isEqual:@"NSStringPboardType"] && [pb.types containsObject:NSPasteboardTypeString])
            continue;
        if (![type isEqual:NSPasteboardTypeString] && ![type isEqual:@"public.utf16-plain-text"] &&
            ![type isEqual:@"public.utf16-external-plain-text"])
            return NO;
        NSData *bytes = [pb dataForType:type];
        if (!bytes || bytes.length > 1024 * 1024 || ![saved setData:bytes forType:type])
            return NO;
    }
    CGEventRef down = CGEventCreateKeyboardEvent(nullptr, kVK_ANSI_V, true);
    CGEventRef up = CGEventCreateKeyboardEvent(nullptr, kVK_ANSI_V, false);
    BOOL sent = NO;
    id current = focused(pid);
    if (down && up && current && CFEqual((__bridge CFTypeRef)current, (__bridge CFTypeRef)original) &&
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid &&
        pb.changeCount == before) {
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        if (!revision)
            [pb clearContents];
        if (revision || [pb setString:text forType:NSPasteboardTypeString]) {
            CGEventPostToPid(pid, down);
            CGEventPostToPid(pid, up);
            sent = YES;
        }
        NSInteger ourChange = pb.changeCount;
        if (!revision)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC), dispatch_get_main_queue(),
                           ^{
                             if (pb.changeCount != ourChange)
                                 return;
                             [pb clearContents];
                             if (saved.types.count)
                                 [pb writeObjects:@[ saved ]];
                           });
    }
    if (down)
        CFRelease(down);
    if (up)
        CFRelease(up);
    return sent;
}
@implementation Insertion {
    pid_t _pid;
    id _field;
    BOOL _used, _pending;
    dispatch_block_t _ready;
}
+ (BOOL)trusted {
    return AXIsProcessTrusted();
}
+ (void)requestPermission {
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)
                                      @{(__bridge NSString *)kAXTrustedCheckOptionPrompt : @YES});
}
+ (instancetype)capture {
    Insertion *out = [Insertion new];
    out->_pid = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if (![self trusted])
        return out;
    AXError status = kAXErrorSuccess;
    pid_t pid = out->_pid;
    out->_field = focused(pid, .15, &status);
    // Cold accessibility bridges can time out on first contact. Retry only
    // this read, during dictation, without blocking shortcut releases.
    if (status == kAXErrorCannotComplete &&
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid) {
        out->_pending = YES;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
          id field = focused(pid, 1.2);
          dispatch_async(dispatch_get_main_queue(), ^{
            if (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid)
                out->_field = field;
            out->_pending = NO;
            dispatch_block_t ready = out->_ready;
            out->_ready = nil;
            if (ready)
                ready();
          });
        });
    }
    return out;
}
- (void)whenReady:(dispatch_block_t)action {
    if (_pending)
        _ready = [action copy];
    else
        action();
}
+ (NSNumber *)copyTranscript:(NSString *)text {
    if (!text.length)
        return nil;
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSInteger change = [board clearContents];
    if (![board setString:text forType:NSPasteboardTypeString] || board.changeCount != change)
        return nil;
    return @(change);
}
- (NSString *)insert:(NSString *)text copiedRevision:(NSNumber *)revision {
    if (_used || !text.length)
        return TV(@"Nothing inserted");
    _used = YES;
    if (_pid == getpid())
        return nil;
    if (![Insertion trusted])
        return TV(@"Allow Accessibility in Settings");
    if (!_field)
        return TV(@"Field unavailable");
    if (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != _pid)
        return TV(@"App changed");
    id field = focused(_pid);
    if (!field || !CFEqual((__bridge CFTypeRef)field, (__bridge CFTypeRef)_field) ||
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != _pid)
        return TV(@"Field changed");
    // Web editors can advertise a writable AXSelectedText without updating
    // the editor's document model. Let the app handle Paste when we own the
    // copied transcript. Never try both paths after dispatching a paste.
    if (revision || !direct((__bridge AXUIElementRef)field))
        return pastePlain(_pid, field, text, revision) ? nil : TV(@"Use Copy for this field");
    AXError err = AXUIElementSetAttributeValue((__bridge AXUIElementRef)field, kAXSelectedTextAttribute,
                                               (__bridge CFStringRef)text);
    return err == kAXErrorSuccess ? nil : TV(@"Insertion not confirmed");
}
@end
