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
    if (code > kVK_ANSI_Period && code != kVK_ANSI_Slash && code != kVK_ANSI_N && code != kVK_ANSI_M &&
        code != kVK_ANSI_Grave)
        return nil;
    if (code == kVK_Return || code == kVK_Tab)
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
    if (functionKey(key))
        return true;
    if (!(mods & (controlKey | optionKey | cmdKey)) || mods == cmdKey)
        return false;
    if (key == kVK_Space && (mods == controlKey || mods == (cmdKey | optionKey)))
        return false;
    return keyName(key).length > 0;
}
VoiceShortcut VoiceShortcut::read(NSUserDefaults *defaults) {
    NSDictionary *d = [defaults dictionaryForKey:@"VoiceShortcut"];
    if (![d[@"key"] isKindOfClass:NSNumber.class] || ![d[@"mods"] isKindOfClass:NSNumber.class])
        return {};
    VoiceShortcut choice{[d[@"key"] unsignedIntValue], [d[@"mods"] unsignedIntValue]};
    return choice.valid() ? choice : VoiceShortcut{};
}
void VoiceShortcut::save(NSUserDefaults *defaults) const {
    [defaults setObject:@{@"key" : @(key), @"mods" : @(mods)} forKey:@"VoiceShortcut"];
}
VoiceShortcut VoiceShortcut::fromEvent(NSEvent *event) {
    UInt32 flags = 0;
    if (event.modifierFlags & NSEventModifierFlagControl)
        flags |= controlKey;
    if (event.modifierFlags & NSEventModifierFlagOption)
        flags |= optionKey;
    if (event.modifierFlags & NSEventModifierFlagShift)
        flags |= shiftKey;
    if (event.modifierFlags & NSEventModifierFlagCommand)
        flags |= cmdKey;
    return {event.keyCode, flags};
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
    [out addObject:keyName(key) ?: @"?"];
    return out;
}
NSString *VoiceShortcut::title() const { return [keys() componentsJoinedByString:@" "]; }
bool VoiceBinding::bind(VoiceShortcut candidate) {
    if (!candidate.valid())
        return false;
    if (hot && candidate == selected)
        return true;
    EventHotKeyRef next = nullptr;
    if (!hot)
        selected = candidate;
    if (RegisterEventHotKey(candidate.key, candidate.mods, {'TbIt', 1}, GetApplicationEventTarget(),
                            kEventHotKeyExclusive, &next) != noErr)
        return false;
    if (hot && UnregisterEventHotKey(hot) != noErr) {
        UnregisterEventHotKey(next);
        return false;
    }
    selected = candidate;
    hot = next;
    return true;
}
void VoiceBinding::close() {
    if (hot)
        UnregisterEventHotKey(hot);
    hot = nullptr;
}
