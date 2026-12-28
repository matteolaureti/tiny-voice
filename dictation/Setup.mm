#import "Setup.h"
#import "Insertion.h"
#import "Packs.h"
#import "Strings.h"
#import <AVFoundation/AVFoundation.h>

@implementation VoiceSetup {
    NSInteger _step;
    BOOL _guide, _checkedAccess, _requestedHere;
    NSButton *_record, *_reset, *_check;
    NSTextField *_shortcutHint, *_micStatus, *_axStatus, *_permissionHelp, *_insertHint;
    NSTimer *_poll;
    id _monitor;
    UInt32 _held;
    NSSegmentedControl *_tabs;
    NSView *_body;
    NSButton *_next, *_back, *_mic, *_access, *_packs;
    NSPopUpButton *_languages, *_scriptLanguage, *_scriptChoice;
    NSTextField *_detail, *_counter;
    __weak NSPopUpButton *_source;
    BOOL _canManage;
    NSString *_status;
}
static NSTextField *line(NSView *v, NSRect frame, NSString *string, CGFloat size, BOOL secondary) {
    NSTextField *l = [NSTextField labelWithString:string];
    l.frame = frame;
    l.font = [NSFont systemFontOfSize:size weight:secondary ? NSFontWeightRegular : NSFontWeightSemibold];
    l.textColor = voiceInk(secondary);
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    [v addSubview:l];
    return l;
}
- (NSButton *)button:(NSString *)title frame:(NSRect)r action:(SEL)a in:(NSView *)v {
    NSButton *btn = [NSButton buttonWithTitle:title target:self action:a];
    btn.controlSize = NSControlSizeLarge;
    btn.frame = r;
    [v addSubview:btn];
    return btn;
}
- (instancetype)initWithFrame:(NSRect)frame guide:(BOOL)guide {
    if ((self = [super initWithFrame:frame])) {
        _guide = guide;
        _step = guide ? 0 : 2;
        _body = [[NSView alloc] initWithFrame:self.bounds];
        [self addSubview:_body];
        _tabs = [NSSegmentedControl
            segmentedControlWithLabels:@[ TV(@"Language"), TV(@"Permissions"), TV(@"Dictation") ]
                          trackingMode:NSSegmentSwitchTrackingSelectOne
                                target:self
                                action:@selector(tab:)];
        _tabs.frame = NSMakeRect(73, 356, 410, 32);
        _tabs.controlSize = NSControlSizeLarge;
        _tabs.accessibilityLabel = TV(@"Settings");
        [self addSubview:_tabs];
        _counter = line(self, NSMakeRect(26, 36, 94, 18), @"", 13, YES);
        _back = [self button:@"" frame:NSMakeRect(218, 24, 124, 40) action:@selector(back:) in:self];

        _next = [self button:@"" frame:NSMakeRect(350, 24, 176, 40) action:@selector(next:) in:self];
        _next.keyEquivalent = @"\r";
        [self render];
    }
    return self;
}
- (void)tab:(id)sender {
    _step = _tabs.selectedSegment;
    [self render];
}
- (void)next:(id)sender {
    if (_guide && _step < 2) {
        _step++;
        [self render];
        return;
    }
    self.complete();
}
- (void)back:(id)sender {
    if (!_guide) {
        _guide = YES;
        _step = 0;
    } else if (_step)
        _step--;
    else {
        self.complete();
        return;
    }
    [self render];
}
- (void)cancelOperation:(id)sender {
    if (_guide && _step)
        [self back:nil];
    else
        self.complete();
}
- (void)focus {
    [self shortcutState:nil];
    [self.window recalculateKeyViewLoop];
    [self.window makeFirstResponder:_guide ? (NSView *)_next : _tabs];
}
- (void)openLibrary:(NSButton *)sender {
    if (self.library) self.library(sender.tag == 1);
}
- (void)render {
    [self cancelRecording];
    [_poll invalidate];
    _poll = nil;
    _checkedAccess = NO;
    [_check removeFromSuperview];
    _record = _reset = _check = nil;
    _shortcutHint = _micStatus = _axStatus = _permissionHelp = _insertHint = nil;
    _body.subviews = @[];
    if (!_guide) {
        for (NSInteger i = 0; i < 2; ++i) {
            NSString *title = i ? TV(@"History") : TV(@"Personal dictionary");
            NSButton *button = [NSButton buttonWithImage:voiceSymbol(i ? @"clock.arrow.circlepath" : @"character.book.closed", 17)
                                                 target:self action:@selector(openLibrary:)];
            button.frame = NSMakeRect(32 + 44*i, 26, 40, 36);
            button.bezelStyle = NSBezelStyleAccessoryBarAction;
            button.accessibilityLabel = button.toolTip = title;
            button.contentTintColor = voiceBlue();
            button.tag = i;
            [_body addSubview:button];
        }
    }
    _tabs.hidden = _guide;
    _tabs.selectedSegment = _step;
    _next.bezelColor = [NSColor colorWithSRGBRed:.07 green:.34 blue:.8 alpha:1];
    _next.title = !_guide ? TV(@"Done") : _step == 2 ? TV(@"Open Tiny Voice") : TV(@"Continue");
    _back.keyEquivalent = _guide ? @"\e" : @"";
    _back.title = !_guide ? TV(@"Show guide") : _step ? TV(@"Back") : TV(@"Skip");
    _counter.hidden = !_guide;
    _counter.stringValue = [NSString stringWithFormat:TV(@"Step %ld of 3"), _step + 1];
    _mic = _access = _packs = nil;
    _languages = _scriptLanguage = _scriptChoice = nil;
    _detail = nil;
    if (_guide && _step != 2) {
        VoiceArt *art =
            [[VoiceArt alloc] initWithFrame:NSMakeRect(0, _step ? 328 : 300, 556, _step ? 68 : 104)];
        art.waves = YES;
        art.symbol = !_step ? nil : (_step == 1 ? @"hand.raised.fill" : @"waveform");
        [_body addSubview:art];
    }
    NSString *title =
        _guide ? @[ @"Tiny Voice", TV(@"Permissions"), TV(@"How would you like to dictate?") ][_step]
               : @[ TV(@"Dictation language"), TV(@"Permissions"), TV(@"Dictation") ][_step];
    CGFloat top = _step == 2 ? (_guide ? 329 : 303) : (_step == 0 && _guide) ? 257 : _guide ? 274 : 268;
    line(_body, NSMakeRect(28, top, 500, 40), title, _step == 0 && _guide ? 32 : 25, NO).alignment =
        NSTextAlignmentCenter;
    if (_guide && _step == 2) {
        VoiceArt *art = [[VoiceArt alloc] initWithFrame:NSMakeRect(0, 366, 556, 40)];
        art.waves = YES;
        art.symbol = @"waveform";
        [_body addSubview:art];
    }
    NSString *subtitle = @[
        TV(@"Your voice is transcribed on this Mac."), TV(@"You can grant access later."),
        TV(@"Hold the shortcut while you speak.")
    ][_step];
    if (_guide || _step == 1)
        line(_body, NSMakeRect(20, top - 16, 516, 21), subtitle, 14, YES).alignment = NSTextAlignmentCenter;
    CGFloat h = _step == 2 ? 218 : _step == 1 ? 148 : _guide ? 134 : 184;
    VoiceSurface *card = [[VoiceSurface alloc] initWithFrame:NSMakeRect(32, _step == 2 ? 78 : 84, 492, h)];
    card.card = YES;
    [_body addSubview:card];
    if (_step == 0) {
        CGFloat shift = _guide ? 0 : 50;
        [self row:card y:99 + shift icon:@"globe" title:TV(@"Language") hint:@""];
        _languages = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(232, 82 + shift, 244, 34) pullsDown:NO];
        _languages.target = self;
        _languages.action = @selector(change:);
        _languages.accessibilityLabel = TV(@"Dictation language");
        [card addSubview:_languages];
        if (!_guide) {
            NSTextField *hint = [self row:card y:91 icon:@"character.book.closed"
                                    title:TV(@"Writing system") hint:TV(@"For automatic detection")];
            hint.frame = NSMakeRect(56, 72, 179, 18);
            _scriptLanguage = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(231, 73, 108, 34) pullsDown:NO];
            _scriptChoice = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(344, 73, 132, 34) pullsDown:NO];
            _scriptLanguage.accessibilityLabel = TV(@"Language");
            _scriptChoice.accessibilityLabel = TV(@"Writing system");
            _scriptChoice.accessibilityHelp = hint.stringValue;
            for (NSString *code in @[@"zh", @"ja", @"uz"]) {
                [_scriptLanguage addItemWithTitle:languageTitle(code)];
                _scriptLanguage.lastItem.representedObject = code;
            }
            _scriptLanguage.target = _scriptChoice.target = self;
            _scriptLanguage.action = @selector(refreshScripts:);
            _scriptChoice.action = @selector(saveScript:);
            [card addSubview:_scriptLanguage];
            [card addSubview:_scriptChoice];
            [self refreshScripts:nil];
        }
        _detail = [self row:card y:36 icon:@"shippingbox" title:TV(@"Language packs") hint:TV(@"Loading…")];
        _packs = [self button:TV(@"Manage…")
                        frame:NSMakeRect(338, 17, 138, 38)
                       action:@selector(packs:)
                           in:card];
        [self updateLanguages:_source canManage:_canManage status:_status];
    } else if (_step == 1) {
        _micStatus = [self row:card y:111 icon:@"mic" title:TV(@"Microphone") hint:@"…"];
        _mic = [self button:@"" frame:NSMakeRect(308, 92, 168, 38) action:@selector(microphone:) in:card];
        _axStatus = [self row:card y:43 icon:@"accessibility" title:TV(@"Accessibility") hint:@"…"];
        _access = [self button:@"" frame:NSMakeRect(308, 24, 168, 38) action:@selector(access:) in:card];
        _permissionHelp = line(_body, NSMakeRect(20, 235, 516, 18), @"", 12, YES);
        _permissionHelp.alignment = NSTextAlignmentCenter;
        _check = [self button:TV(@"Check")
                        frame:NSMakeRect(120, 24, 92, 40)
                       action:@selector(check:)
                           in:self];
        _check.controlSize = NSControlSizeRegular;
        _check.toolTip = TV(@"Check permissions");
        _check.accessibilityLabel = _check.toolTip;
        [self refreshAccess];
    } else {
        _shortcutHint = [self row:card y:191 icon:@"keyboard" title:TV(@"Shortcut") hint:@"…"];
        _shortcutHint.frame = NSMakeRect(56, 172, 238, 18);
        _record = [self button:@"" frame:NSMakeRect(294, 172, 144, 38) action:@selector(record:) in:card];
        _reset = [NSButton buttonWithImage:voiceSymbol(@"arrow.counterclockwise", 15)
                                    target:self
                                    action:@selector(reset:)];
        _reset.frame = NSMakeRect(440, 173, 38, 36);
        _reset.toolTip = TV(@"Reset shortcut");
        _reset.accessibilityLabel = _reset.toolTip;
        [card addSubview:_reset];
        for (int i = 0; i < 4; i++) {
            CGFloat y = 148 - 42 * i;
            NSString *key = @[ @"AutoCopy", @"Insert", @"Live", @"HandsFree" ][i];
            NSString *name =
                @[ TV(@"Copy to clipboard"), TV(@"Insert into the active app"),
                   TV(@"Live transcription"), TV(@"Hands-free dictation") ][i];
            NSString *hint = @[
                TV(@"Each dictation replaces the clipboard contents."),
                TV(@"Requires the shortcut and Accessibility access."), TV(@"Show a preview while you speak."),
                TV(@"Double-tap to start. Press once to finish.")
            ][i];
            NSTextField *detail = [self row:card
                                          y:y
                                       icon:@[ @"doc.on.doc", @"text.cursor", @"captions.bubble", @"lock" ][i]
                                      title:name
                                       hint:hint];
            if (i == 1)
                _insertHint = detail;
            NSSwitch *toggle = [[NSSwitch alloc] initWithFrame:NSMakeRect(427, y - 14, 46, 28)];
            toggle.identifier = key;
            toggle.accessibilityLabel = name;
            toggle.accessibilityHelp = hint;
            toggle.state = [NSUserDefaults.standardUserDefaults boolForKey:key] ? NSControlStateValueOn
                                                                                : NSControlStateValueOff;
            toggle.target = self;
            toggle.action = @selector(preference:);
            [card addSubview:toggle];
        }
    }
    [self focus];
    [self trackAccess];
}
- (NSTextField *)row:(NSView *)v
                   y:(CGFloat)y
                icon:(NSString *)icon
               title:(NSString *)title
                hint:(NSString *)hint {
    NSImageView *image = [NSImageView imageViewWithImage:voiceSymbol(icon, 17)];
    [image setAccessibilityElement:NO];
    image.contentTintColor = voiceBlue();
    image.frame = NSMakeRect(17, y - 14, 28, 28);
    [v addSubview:image];
    line(v, NSMakeRect(56, y + (hint.length ? 0 : -10), 270, 20), title, 14, NO);
    return line(v, NSMakeRect(56, y - 19, (_step == 2 ? 355 : _step == 1 ? 249 : 270), 18), hint, 12, YES);
}
- (void)refreshScripts:(id)sender {
    NSString *base = _scriptLanguage.selectedItem.representedObject;
    if (!base) return;
    NSArray *scripts = writingSystems(base);
    NSString *system = macWritingSystem(base, NSLocale.preferredLanguages, NSLocale.autoupdatingCurrentLocale.countryCode);
    NSString *key = [@"WritingSystem." stringByAppendingString:base];
    NSString *choice = [NSUserDefaults.standardUserDefaults stringForKey:key];
    [_scriptChoice removeAllItems];
    [_scriptChoice addItemWithTitle:[@"Mac · " stringByAppendingString:writingSystemTitle(system)]];
    for (NSString *script in scripts) {
        [_scriptChoice addItemWithTitle:writingSystemTitle(script)];
        _scriptChoice.lastItem.representedObject = script;
    }
    [_scriptChoice selectItemAtIndex:choice && [scripts containsObject:choice] ? 1 + [scripts indexOfObject:choice] : 0];
    _scriptChoice.toolTip = _scriptChoice.title;
}
- (void)saveScript:(NSPopUpButton *)sender {
    NSString *base = _scriptLanguage.selectedItem.representedObject;
    NSString *key = [@"WritingSystem." stringByAppendingString:base];
    NSString *script = sender.selectedItem.representedObject;
    if (script && [writingSystems(base) containsObject:script])
        [NSUserDefaults.standardUserDefaults setObject:script forKey:key];
    else
        [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    sender.toolTip = sender.title;
}
- (void)preference:(NSSwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.state == NSControlStateValueOn
                                          forKey:sender.identifier];
}
- (void)packs:(id)sender {
    self.manage();
}
- (void)change:(id)sender {
    self.language(_languages.indexOfSelectedItem);
}
- (void)updateLanguages:(NSPopUpButton *)source canManage:(BOOL)manage status:(NSString *)status {
    _source = source;
    _canManage = manage;
    _status = status;
    if (!_languages)
        return;
    [_languages removeAllItems];
    if (source.numberOfItems)
        [_languages addItemsWithTitles:source.itemTitles];
    if (source.numberOfItems)
        [_languages selectItemAtIndex:source.indexOfSelectedItem];
    else
        [_languages addItemWithTitle:TV(@"No languages")];
    _languages.enabled = source.enabled;
    _packs.enabled = manage;
    _packs.title = source.numberOfItems ? TV(@"Manage…") : TV(@"Download…");
    NSInteger count = source.numberOfItems - 1;
    _detail.stringValue = !source.enabled ? (status.length ? status : TV(@"Loading…"))
                          : count == 1    ? TV(@"1 language installed")
                                          : [NSString stringWithFormat:TV(@"%ld languages installed"), count];
    _detail.toolTip = _detail.stringValue;
}
- (void)trackAccess {
    [_poll invalidate];
    _poll = nil;
    if (!self.window || (!_mic && !_insertHint))
        return;
    [self refreshAccess];
    __weak VoiceSetup *weak = self;
    _poll = [NSTimer scheduledTimerWithTimeInterval:.8
                                            repeats:YES
                                              block:^(NSTimer *timer) {
                                                VoiceSetup *view = weak;
                                                if (!view) {
                                                    [timer invalidate];
                                                    return;
                                                }
                                                if (view.window.visible && !view.window.miniaturized)
                                                    [view refreshAccess];
                                              }];
    _poll.tolerance = .1;
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSWindowDidResignKeyNotification object:nil];
    if (self.window)
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(lostFocus:)
                                                   name:NSWindowDidResignKeyNotification
                                                 object:self.window];
    else
        [self cancelRecording];
    [self trackAccess];
}
- (void)lostFocus:(NSNotification *)note {
    [self cancelRecording];
}
- (void)check:(id)sender {
    _checkedAccess = YES;
    [self refreshAccess];
    NSAccessibilityPostNotificationWithUserInfo(self, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey : _permissionHelp.stringValue,
        NSAccessibilityPriorityKey : @(NSAccessibilityPriorityMedium)
    });
}
- (BOOL)accessAllowed {
    return [Insertion trusted];
}
- (void)refreshAccess {
    if (!_mic && !_insertHint)
        return;
    BOOL trusted = [self accessAllowed];
    if (_insertHint) {
        _insertHint.stringValue = trusted ? TV(@"Inserts the text when you release the keys.")
                                          : TV(@"Enable Accessibility under Permissions.");
        return;
    }
    auto status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    BOOL granted = status == AVAuthorizationStatusAuthorized;
    BOOL first = status == AVAuthorizationStatusNotDetermined;
    BOOL requested = _requestedHere;
    _mic.enabled = !granted;
    _access.enabled = !trusted;
    _mic.title = granted ? TV(@"✓ Allowed") : first ? TV(@"Allow…") : TV(@"Settings…");
    _access.title = trusted ? TV(@"✓ Enabled") : requested ? TV(@"Settings…") : TV(@"Grant access…");
    _micStatus.stringValue = granted ? TV(@"Enabled for dictation")
                             : first ? TV(@"Allow access to dictate")
                                     : TV(@"Access denied");
    _axStatus.stringValue = trusted ? TV(@"Enabled for text insertion") : TV(@"Not allowed · Optional");
    _micStatus.textColor = voiceInk(!granted);
    _axStatus.textColor = voiceInk(!trusted);
    _mic.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@", TV(@"Microphone"), _mic.title];
    _access.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@", TV(@"Accessibility"), _access.title];
    if (_checkedAccess)
        _permissionHelp.stringValue =
            trusted ? TV(@"Accessibility is enabled")
                    : TV(@"If already enabled, check the Tiny Voice version and reopen the app.");
    else
        _permissionHelp.stringValue =
            !trusted && requested ? TV(@"Enable Tiny Voice in Accessibility to type in other apps.") : @"";
    _permissionHelp.toolTip = _permissionHelp.stringValue;
}
- (void)shortcutState:(NSString *)message {
    if (!_record)
        return;
    _record.title = !_monitor ? _shortcut.title()
                             : _held ? VoiceShortcut{VoiceShortcut::modifiersOnly, _held}.title()
                                     : TV(@"Press keys…");
    _record.accessibilityLabel =
        [NSString stringWithFormat:@"%@ · %@", TV(@"Change shortcut"), _record.title];
    _record.toolTip = TV(@"Change shortcut");
    _shortcutHint.stringValue =
        message ?: (_shortcutActive ? TV(@"Select the keys to change them.") : TV(@"Shortcut unavailable"));
    _shortcutHint.toolTip = _shortcutHint.stringValue;
    _record.accessibilityHelp = _shortcutHint.stringValue;
    _reset.enabled = !_monitor && (!_shortcutActive || !(_shortcut == VoiceShortcut{}));
}
- (void)cancelRecording {
    if (!_monitor)
        return;
    [NSEvent removeMonitor:_monitor];
    _monitor = nil;
    _held = 0;
    [self shortcutState:nil];
}
- (void)apply:(VoiceShortcut)choice {
    [self cancelRecording];
    if (!choice.valid()) {
        [self shortcutState:TV(@"Try ⌃ ⌥, ⌥ D or F1–F20.")];
        return;
    }
    if (!_applyShortcut || !_applyShortcut(choice)) {
        [self shortcutState:TV(@"Shortcut in use. Try another.")];
        return;
    }
    _shortcut = choice;
    _shortcutActive = YES;
    [self shortcutState:nil];
}
- (void)reset:(id)sender {
    [self apply:VoiceShortcut{}];
}
- (NSEvent *)captureKey:(NSEvent *)event {
    if (event.type == NSEventTypeFlagsChanged) {
        UInt32 flags = VoiceShortcut::fromEvent(event).mods;
        VoiceShortcut chord{VoiceShortcut::modifiersOnly, _held};
        if ((_held & ~flags) && chord.valid()) {
            // A regular key pressed before release takes precedence over the chord.
            [self apply:chord];
        } else {
            _held = flags;
            [self shortcutState:VoiceShortcut{VoiceShortcut::modifiersOnly, flags}.valid()
                                    ? TV(@"Release to save · Esc to cancel")
                                    : TV(@"Esc to cancel")];
        }
        return event;
    }
    if (event.isARepeat)
        return nil;
    if (event.keyCode == kVK_Escape || event.keyCode == kVK_Tab) {
        [self cancelRecording];
        return event.keyCode == kVK_Tab ? event : nil;
    }
    [self apply:VoiceShortcut::fromEvent(event)];
    return nil;
}
- (void)record:(id)sender {
    if (_monitor) {
        [self cancelRecording];
        return;
    }
    __weak VoiceSetup *weak = self;
    _monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskFlagsChanged
                                                     handler:^NSEvent *(NSEvent *event) {
      VoiceSetup *view = weak;
      if (!view.window.isKeyWindow)
          return event;
      return [view captureKey:event];
    }];
    [self shortcutState:TV(@"Esc to cancel")];
}
- (void)dealloc {
    [_poll invalidate];
    if (_monitor)
        [NSEvent removeMonitor:_monitor];
}
- (void)microphone:(id)sender {
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] ==
        AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio
                                 completionHandler:^(BOOL granted) {
                                   dispatch_async(dispatch_get_main_queue(), ^{
                                     [self refreshAccess];
                                   });
                                 }];
    } else
        [NSWorkspace.sharedWorkspace
            openURL:[NSURL
                        URLWithString:
                            @"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"]];
}
- (void)access:(id)sender {
    // A previous build may have requested access under a different ad hoc signature.
    // Ask only from an explicit click, then link directly to the system pane.
    _checkedAccess = NO;
    if (!_requestedHere) {
        _requestedHere = YES;
        [Insertion requestPermission];
        [self refreshAccess];
    } else
        [NSWorkspace.sharedWorkspace
            openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_"
                                         @"Accessibility"]];
}
@end
