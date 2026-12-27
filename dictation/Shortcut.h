#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

struct VoiceShortcut {
    UInt32 key = kVK_ANSI_D;
    UInt32 mods = controlKey | optionKey;
    static VoiceShortcut read(NSUserDefaults *defaults);
    void save(NSUserDefaults *defaults) const;
    static VoiceShortcut fromEvent(NSEvent *event);
    bool valid() const;
    NSArray<NSString *> *keys() const;
    NSString *title() const;
    bool operator==(const VoiceShortcut &other) const { return key == other.key && mods == other.mods; }
};

class VoiceBinding {
    EventHotKeyRef hot = nullptr;
    VoiceShortcut selected;

  public:
    bool bind(VoiceShortcut candidate);
    bool active() const { return hot != nullptr; }
    VoiceShortcut value() const { return selected; }
    void close();
};
