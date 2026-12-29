#import "Shortcut.h"

static NSString *functionKey(UInt32 code) {
    constexpr UInt32 codes[] = {kVK_F1,  kVK_F2,  kVK_F3,  kVK_F4,  kVK_F5,  kVK_F6,  kVK_F7,
                                kVK_F8,  kVK_F9,  kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14,
                                kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20};
    for (unsigned i = 0; i < sizeof(codes) / sizeof(*codes); i++)
        if (code == codes[i])
            return [NSString stringWithFormat:@"F%u", i + 1];
    return nil;
}
static NSString *keyName(UInt32 code) {
    if (code == kVK_Space)
        return @"␣";
    if (NSString *f = functionKey(code))
        return f;
    switch (code) {
        case kVK_LeftArrow: return @"←";
        case kVK_RightArrow: return @"→";
        case kVK_UpArrow: return @"↑";
        case kVK_DownArrow: return @"↓";
        case kVK_Delete: return @"⌫";
        case kVK_ForwardDelete: return @"⌦";
        case kVK_Return: return @"↩";
        case kVK_Home: return @"↖";
        case kVK_End: return @"↘";
        case kVK_PageUp: return @"⇞";
        case kVK_PageDown: return @"⇟";
        case kVK_ANSI_KeypadEnter: return @"⌤";
    }
    if (code > kVK_ANSI_Period && code != kVK_ANSI_Slash && code != kVK_ANSI_N && code != kVK_ANSI_M &&
        code != kVK_ANSI_Grave)
        return nil;
    if (code == kVK_Tab)
        return nil;
    TISInputSourceRef layout = TISCopyCurrentKeyboardLayoutInputSource();
    if (!layout)
        return nil;
    auto data = (CFDataRef)TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData);
    NSString *name = nil;
    if (data) {
        UInt32 state = 0;
        UniChar chars[8] = {};
        UniCharCount length = 0;
        OSStatus result =
            UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(data), code, kUCKeyActionDisplay, 0,
                           LMGetKbdType(), kUCKeyTranslateNoDeadKeysMask, &state, 8, &length, chars);
        if (!result && length && length <= 3)
            name = [[NSString stringWithCharacters:chars length:length] uppercaseString];
    }
    CFRelease(layout);
    return name;
}
bool VoiceShortcut::valid() const {
    if (mods & ~(shiftKey | cmdKey | controlKey | optionKey))
        return false;
    if (key == modifiersOnly)
        return (mods & (mods - 1)) != 0; // At least two distinct modifiers.
    if (functionKey(key))
        return true;
    if (!(mods & (controlKey | optionKey | cmdKey)) || mods == cmdKey)
        return false;
    if (key == kVK_Space && (mods == controlKey || mods == (cmdKey | optionKey)))
        return false;
    return keyName(key).length > 0;
}
VoiceShortcut VoiceShortcut::read(NSUserDefaults *defaults, bool translate) {
    VoiceShortcut fallback = translate ? translationDefault() : VoiceShortcut{};
    NSDictionary *d = [defaults dictionaryForKey:translate ? @"TranslateShortcut" : @"VoiceShortcut"];
    if (![d[@"key"] isKindOfClass:NSNumber.class] || ![d[@"mods"] isKindOfClass:NSNumber.class])
        return fallback;
    VoiceShortcut choice{[d[@"key"] unsignedIntValue], [d[@"mods"] unsignedIntValue]};
    return choice.valid() ? choice : fallback;
}
void VoiceShortcut::save(NSUserDefaults *defaults, bool translate) const {
    [defaults setObject:@{@"key" : @(key), @"mods" : @(mods)} forKey:translate ? @"TranslateShortcut" : @"VoiceShortcut"];
}
static UInt32 carbonFlags(NSEventModifierFlags modifiers) {
    UInt32 flags = 0;
    if (modifiers & NSEventModifierFlagControl)
        flags |= controlKey;
    if (modifiers & NSEventModifierFlagOption)
        flags |= optionKey;
    if (modifiers & NSEventModifierFlagShift)
        flags |= shiftKey;
    if (modifiers & NSEventModifierFlagCommand)
        flags |= cmdKey;
    return flags;
}
VoiceShortcut VoiceShortcut::fromEvent(NSEvent *event) {
    return {event.type == NSEventTypeFlagsChanged ? modifiersOnly : event.keyCode,
            carbonFlags(event.modifierFlags)};
}
NSArray<NSString *> *VoiceShortcut::keys() const {
    NSMutableArray *out = [NSMutableArray array];
    if (mods & controlKey)
        [out addObject:@"⌃"];
    if (mods & optionKey)
        [out addObject:@"⌥"];
    if (mods & shiftKey)
        [out addObject:@"⇧"];
    if (mods & cmdKey)
        [out addObject:@"⌘"];
    if (key != modifiersOnly)
        [out addObject:keyName(key) ?: @"?"];
    return out;
}
NSString *VoiceShortcut::title() const { return [keys() componentsJoinedByString:@" "]; }
// Carbon hot keys require a physical key. For modifier-only shortcuts observe
// just the four modifier bits, never the keys typed in other applications.
@interface VoiceModifierMonitor : NSObject
- (instancetype)initWithFlags:(UInt32)flags action:(void (^)(BOOL))action;
@end

@implementation VoiceModifierMonitor {
    VoiceModifierHold _hold;
    void (^_action)(BOOL);
    id _local, _global;
    NSTimer *_timer;
}
- (void)update:(NSEventModifierFlags)flags {
    bool wasDown = _hold.down;
    if (_hold.update(carbonFlags(flags)) != wasDown)
        _action(_hold.down);
}
- (instancetype)initWithFlags:(UInt32)flags action:(void (^)(BOOL))action {
    if ((self = [super init])) {
        _hold = {flags, carbonFlags(NSEvent.modifierFlags)};
        _action = [action copy];
        __weak VoiceModifierMonitor *weak = self;
        _local = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskFlagsChanged
                                                      handler:^NSEvent *(NSEvent *event) {
          [weak update:event.modifierFlags];
          return event;
        }];
        if (AXIsProcessTrusted()) {
            _global = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskFlagsChanged
                                                             handler:^(NSEvent *event) {
              [weak update:event.modifierFlags];
            }];
        }
        // Reconcile missed releases, including focus changes. Without Accessibility
        // access the current modifier state also works outside Tiny Voice.
        _timer = [NSTimer timerWithTimeInterval:_global ? 0.25 : 0.025 repeats:YES block:^(NSTimer *) {
          [weak update:NSEvent.modifierFlags];
        }];
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    }
    return self;
}
- (void)dealloc {
    [_timer invalidate];
    if (_local)
        [NSEvent removeMonitor:_local];
    if (_global)
        [NSEvent removeMonitor:_global];
}
@end

bool VoiceBinding::bind(VoiceShortcut candidate, UInt32 identifier) {
    if (!candidate.valid())
        return false;
    if (active() && candidate == selected)
        return true;
    if (!active())
        selected = candidate;
    EventHotKeyRef next = nullptr;
    VoiceModifierMonitor *nextMonitor = nil;
    if (candidate.key == VoiceShortcut::modifiersOnly) {
        if (!onHold)
            return false;
        nextMonitor = [[VoiceModifierMonitor alloc] initWithFlags:candidate.mods action:onHold];
    } else if (RegisterEventHotKey(candidate.key, candidate.mods, {'TbIt', identifier}, GetApplicationEventTarget(),
                                   kEventHotKeyExclusive, &next) != noErr) {
        return false;
    }
    if (hot && UnregisterEventHotKey(hot) != noErr) {
        if (next)
            UnregisterEventHotKey(next);
        return false;
    }
    selected = candidate;
    hot = next;
    monitor = nextMonitor;
    return true;
}
void VoiceBinding::close() {
    if (hot)
        UnregisterEventHotKey(hot);
    hot = nullptr;
    monitor = nil;
}

NSEvent *recordShortcutKey(NSEvent *event, UInt32 &held, void (^apply)(VoiceShortcut),
                           void (^cancel)(void), void (^hint)(BOOL chord)) {
    if (event.type == NSEventTypeFlagsChanged) {
        UInt32 flags = VoiceShortcut::fromEvent(event).mods;
        VoiceShortcut chord{VoiceShortcut::modifiersOnly, held};
        if ((held & ~flags) && chord.valid()) {
            // A regular key pressed before release takes precedence over the chord.
            apply(chord);
        } else {
            held = flags;
            hint(VoiceShortcut{VoiceShortcut::modifiersOnly, flags}.valid());
        }
        return event;
    }
    if (event.isARepeat)
        return nil;
    if (event.keyCode == kVK_Escape || event.keyCode == kVK_Tab) {
        cancel();
        return event.keyCode == kVK_Tab ? event : nil;
    }
    apply(VoiceShortcut::fromEvent(event));
    return nil;
}
