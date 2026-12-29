#pragma once
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

struct VoiceShortcut {
    // Outside the hardware key-code range. Existing saved key codes are unchanged.
    static constexpr UInt32 modifiersOnly = 0xffff;
    UInt32 key = kVK_ANSI_D;
    UInt32 mods = controlKey | optionKey;
    static VoiceShortcut translationDefault() { return {kVK_ANSI_T, controlKey | shiftKey}; }
    static VoiceShortcut read(NSUserDefaults *defaults, bool translate = false);
    bool conflicts(VoiceShortcut other) const {
        return *this == other || (key == modifiersOnly && (other.mods & mods) == mods) ||
               (other.key == modifiersOnly && (mods & other.mods) == other.mods);
    }
    void save(NSUserDefaults *defaults, bool translate = false) const;
    static VoiceShortcut fromEvent(NSEvent *event);
    bool valid() const;
    NSArray<NSString *> *keys() const;
    NSString *title() const;
    bool operator==(const VoiceShortcut &other) const { return key == other.key && mods == other.mods; }
};

// Keep a hold latched until a required key is released. An unrelated
// modifier going up must never start dictation.
struct VoiceModifierHold {
    UInt32 required, previous;
    bool down = false;
    bool update(UInt32 flags) {
        if (down)
            down = (flags & required) == required;
        else
            down = flags == required && (flags & ~previous);
        previous = flags;
        return down;
    }
};

@class VoiceModifierMonitor;
class VoiceBinding {
    VoiceModifierMonitor *monitor = nil;
    EventHotKeyRef hot = nullptr;
    VoiceShortcut selected;

  public:
    void (^onHold)(BOOL) = nil;
    bool bind(VoiceShortcut candidate, UInt32 identifier = 1);
    bool active() const { return hot != nullptr || monitor != nil; }
    VoiceShortcut value() const { return selected; }
    void close();
};

// Shared by the dictation and translation shortcut recorders.
NSEvent *recordShortcutKey(NSEvent *event, UInt32 &held, void (^apply)(VoiceShortcut),
                           void (^cancel)(void), void (^hint)(BOOL chord));
