#import "TranslatePanel.h"
#import "Packs.h"
#import "Strings.h"

@interface TranslationList : NSView
@end
@implementation TranslationList
- (BOOL)isFlipped { return YES; }
@end

static NSTextField *line(NSView *view, NSRect frame, NSString *text, CGFloat size, BOOL secondary = NO) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.textColor = voiceInk(secondary);
    label.font = [NSFont systemFontOfSize:size weight:secondary ? NSFontWeightRegular : NSFontWeightSemibold];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [view addSubview:label];
    return label;
}
static NSArray *sortedCodes(NSArray *codes) {
    return [codes sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [languageTitle(a) localizedCaseInsensitiveCompare:languageTitle(b)];
    }];
}
static NSString *pairTitle(NSString *source, NSString *target) {
    return [NSString stringWithFormat:@"%@ → %@", languageTitle(source), languageTitle(target)];
}
static NSString *sizeTitle(NSUInteger bytes) {
    return [NSString localizedStringWithFormat:@"%.1f MiB", bytes / 1048576.];
}

@implementation TranslatePanel {
    TranslationPacks *_packs;
    NSUserDefaults *_defaults;
    NSArray *_sources;
    NSArray<NSArray *> *_rows;
    NSPopUpButton *_target;
    NSSegmentedControl *_tabs;
    NSSwitch *_enabled;
    NSButton *_shortcut, *_reset, *_cancel, *_manage;
    NSScrollView *_scroll;
    NSTextField *_notice, *_hint, *_storage;
    VoiceShortcut _choice;
    id _monitor;
    UInt32 _held;
    BOOL _active;
}
- (instancetype)initWithPacks:(TranslationPacks *)packs defaults:(NSUserDefaults *)defaults {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,594,526)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    if ((self = [super initWithWindow:window])) {
        _packs = packs;
        _defaults = defaults;
        window.delegate = self;
        window.title = TV(@"Dictate & Translate");
        window.titleVisibility = NSWindowTitleHidden;
        window.titlebarAppearsTransparent = YES;
        window.releasedWhenClosed = NO;
        window.restorable = NO;
        [window center];
        VoiceSurface *surface = [[VoiceSurface alloc] initWithFrame:NSMakeRect(0,0,594,526)];
        window.contentView = surface;
        NSImageView *image = [NSImageView imageViewWithImage:voiceSymbol(@"translate",23) ?: voiceSymbol(@"globe",23)];
        image.frame = NSMakeRect(27,451,32,34);
        image.contentTintColor = voiceBlue();
        [surface addSubview:image];
        line(surface, NSMakeRect(67,451,405,34), window.title, 24);
        NSTextField *beta = line(surface, NSMakeRect(488,458,76,20), @"BETA", 12);
        beta.alignment = NSTextAlignmentRight;
        beta.textColor = voiceBlue();
        line(surface, NSMakeRect(29,423,538,22), TV(@"Automatic language detection. Translation stays on this Mac."), 13, YES);

        VoiceSurface *card = [[VoiceSurface alloc] initWithFrame:NSMakeRect(24,299,546,114)];
        card.card = YES;
        [surface addSubview:card];
        line(card, NSMakeRect(19,72,212,24), TV(@"Translate into"), 14);
        _target = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(233,66,294,36) pullsDown:NO];
        _target.controlSize = NSControlSizeLarge;
        _target.accessibilityLabel = TV(@"Translate into");
        _target.target = self;
        _target.action = @selector(changeTarget:);
        NSString *selected = [defaults stringForKey:@"TranslateTarget"] ?: @"en";
        for (NSString *code in sortedCodes(packs.languages)) {
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:languageTitle(code) action:nil keyEquivalent:@""];
            item.representedObject = code;
            [_target.menu addItem:item];
        }
        [_target selectItemAtIndex:MAX(0, [_target indexOfItemWithRepresentedObject:
            [packs.languages containsObject:selected] ? selected : @"en"])];
        [card addSubview:_target];
        line(card, NSMakeRect(19,31,264,22), TV(@"Translation shortcut"), 14);
        _hint = line(card, NSMakeRect(19,12,271,19), @"", 12, YES);
        _shortcut = [NSButton buttonWithTitle:@"" target:self action:@selector(record:)];
        _shortcut.frame = NSMakeRect(292,15,142,38);
        _shortcut.controlSize = NSControlSizeLarge;
        [card addSubview:_shortcut];
        _reset = [NSButton buttonWithImage:voiceSymbol(@"arrow.counterclockwise",15) target:self action:@selector(reset:)];
        _reset.frame = NSMakeRect(436,16,38,36);
        _reset.accessibilityLabel = _reset.toolTip = TV(@"Reset shortcut");
        [card addSubview:_reset];
        _enabled = [[NSSwitch alloc] initWithFrame:NSMakeRect(481,19,46,29)];
        _enabled.accessibilityLabel = TV(@"Translation shortcut");
        _enabled.target = self;
        _enabled.action = @selector(enable:);
        [card addSubview:_enabled];

        _tabs = [NSSegmentedControl segmentedControlWithLabels:@[TV(@"Speech languages"), TV(@"Installed packs")]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(rebuild:)];
        _tabs.selectedSegment = 0;
        _tabs.frame = NSMakeRect(23,252,385,34);
        _tabs.accessibilityLabel = TV(@"Language packs");
        [surface addSubview:_tabs];
        _storage = line(surface,NSMakeRect(420,259,144,20), @"",12,YES);
        _storage.alignment = NSTextAlignmentRight;
        VoiceSurface *list = [[VoiceSurface alloc] initWithFrame:NSMakeRect(24,74,546,170)];
        list.card = YES;
        [surface addSubview:list];
        _scroll = [[NSScrollView alloc] initWithFrame:NSInsetRect(list.bounds,7,5)];
        _scroll.drawsBackground = NO;
        _scroll.hasVerticalScroller = YES;
        _scroll.autohidesScrollers = YES;
        [list addSubview:_scroll];
        _notice = line(surface, NSMakeRect(29,29,371,25), @"", 12, YES);
        _cancel = [NSButton buttonWithTitle:TV(@"Cancel") target:self action:@selector(cancelDownload:)];
        _manage = [NSButton buttonWithTitle:TV(@"Language packs") target:self action:@selector(speech:)];
        for (NSButton *button in @[_manage, _cancel]) {
            button.frame = NSMakeRect(403,22,166,38);
            button.controlSize = NSControlSizeLarge;
            [surface addSubview:button];
        }
        [self refreshWithLanguages:@[] enabled:NO];
    }
    return self;
}
- (void)refreshWithLanguages:(NSArray *)languages enabled:(BOOL)enabled {
    _active = enabled;
    _choice = VoiceShortcut::read(_defaults, true);
    NSMutableSet *sources = [NSMutableSet set];
    for (NSString *language in languages) {
        NSString *source = [_packs sourceForSpeech:language];
        if (source) [sources addObject:source];
    }
    _sources = sortedCodes(sources.allObjects);
    [self shortcutState:nil];
    [self rebuild:nil];
}
- (void)shortcutState:(NSString *)message {
    _enabled.state = _active ? NSControlStateValueOn : NSControlStateValueOff;
    _enabled.enabled = !_monitor;
    _shortcut.title = !_monitor ? _choice.title() : _held ? VoiceShortcut{VoiceShortcut::modifiersOnly,_held}.title()
                                                           : TV(@"Press keys…");
    _shortcut.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@", TV(@"Change shortcut"), _shortcut.title];
    _shortcut.toolTip = TV(@"Change shortcut");
    _reset.enabled = !_monitor && !(_choice == VoiceShortcut::translationDefault());
    _hint.stringValue = message ?: (_active ? TV(@"Hold the shortcut while you speak.") :
        [_defaults boolForKey:@"TranslateEnabled"] ? TV(@"Shortcut unavailable") : TV(@"Off"));
    _hint.toolTip = _shortcut.accessibilityHelp = _hint.stringValue;
}
- (void)applyChoice:(VoiceShortcut)choice enabled:(BOOL)enabled {
    [self cancelRecording];
    if (!choice.valid()) {
        [self shortcutState:TV(@"Try ⌃ ⌥, ⌥ D or F1–F20.")];
        return;
    }
    if (!_apply || !_apply(choice, enabled)) {
        [self shortcutState:TV(@"Shortcut in use. Try another.")];
        return;
    }
    _active = enabled;
    _choice = choice;
    [self shortcutState:nil];
}
- (void)enable:(id)sender {
    [self applyChoice:_choice enabled:_enabled.state == NSControlStateValueOn];
}
- (void)reset:(id)sender {
    [self applyChoice:VoiceShortcut::translationDefault() enabled:_active];
}
- (BOOL)recording { return _monitor != nil; }
- (void)cancelRecording {
    if (!_monitor) return;
    [NSEvent removeMonitor:_monitor];
    _monitor = nil;
    _held = 0;
    [self shortcutState:nil];
}
- (void)windowDidResignKey:(NSNotification *)note { [self cancelRecording]; }
- (void)windowWillClose:(NSNotification *)note { [self cancelRecording]; }
- (void)dealloc {
    if (_monitor) [NSEvent removeMonitor:_monitor];
}
- (NSEvent *)captureKey:(NSEvent *)event {
    return recordShortcutKey(event, _held, ^(VoiceShortcut choice) { [self applyChoice:choice enabled:self->_active]; },
        ^{ [self cancelRecording]; }, ^(BOOL chord) {
            [self shortcutState:chord ? TV(@"Release to save · Esc to cancel") : TV(@"Esc to cancel")];
        });
}
- (void)record:(id)sender {
    if (_monitor) { [self cancelRecording]; return; }
    __weak TranslatePanel *weak = self;
    _monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskFlagsChanged
        handler:^NSEvent *(NSEvent *event) {
            TranslatePanel *panel = weak;
            return panel.window.isKeyWindow ? [panel captureKey:event] : event;
        }];
    [self shortcutState:TV(@"Esc to cancel")];
}
- (void)changeTarget:(id)sender {
    [_defaults setObject:_target.selectedItem.representedObject forKey:@"TranslateTarget"];
    _tabs.selectedSegment = 0;
    if (_invalidateCache) _invalidateCache();
    [self rebuild:sender];
}
- (void)message:(NSString *)text {
    _notice.stringValue = text;
    _notice.toolTip = text;
}
- (void)rebuild:(id)sender {
    if (sender) [self cancelRecording];
    BOOL busy = _packs.busy;
    _target.enabled = _tabs.enabled = !busy;
    _cancel.hidden = !busy;
    _manage.hidden = busy;
    _storage.stringValue = sizeTitle(_packs.installedBytes);
    NSString *target = _target.selectedItem.representedObject;
    NSMutableArray *rows = [NSMutableArray array];
    BOOL installed = _tabs.selectedSegment == 1;
    if (installed) {
        for (NSString *pair in _packs.directions)
            [rows addObject:[pair componentsSeparatedByString:@"-"]];
    } else {
        for (NSString *source in _sources)
            if (![source isEqual:target]) [rows addObject:@[source, target]];
    }
    _rows = [rows copy];
    if (!busy) [self message:installed ? TV(@"Shared files are kept while another pack needs them.") :
                                       TV(@"Download a direction to translate offline.")];
    CGFloat width = _scroll.contentView.bounds.size.width;
    TranslationList *body = [[TranslationList alloc] initWithFrame:NSMakeRect(0,0,width,MAX(160,_rows.count*53))];
    body.autoresizingMask = NSViewWidthSizable;
    if (!_rows.count) {
        NSString *empty = installed ? TV(@"No translation packs installed") : TV(@"Download another speech language");
        line(body,NSMakeRect(10,65,width-20,25),empty,13,YES).alignment = NSTextAlignmentCenter;
    }
    for (NSUInteger i = 0; i < _rows.count; i++) {
        NSString *source = _rows[i][0], *dest = _rows[i][1];
        NSString *name = pairTitle(source, dest);
        BOOL ready = [_packs installedFrom:source to:dest];
        NSUInteger bytes = [_packs downloadBytesFrom:source to:dest];
        CGFloat y = i * 53;
        NSTextField *title = line(body,NSMakeRect(13,y+6,width-179,22),name,14);
        title.toolTip = name;
        NSString *detail = ready ? TV(@"Installed") : bytes ? sizeTitle(bytes) : TV(@"Available");
        NSTextField *state = line(body,NSMakeRect(13,y+27,width-179,18),detail,12,YES);
        if (ready) state.textColor = NSColor.systemGreenColor;
        BOOL remove = ready || installed;
        NSButton *btn = [NSButton buttonWithTitle:remove ? TV(@"Remove") : TV(@"Download")
            target:self action:remove ? @selector(remove:) : @selector(download:)];
        btn.tag = i;
        btn.frame = NSMakeRect(width-153,y+10,134,34);
        btn.controlSize = NSControlSizeLarge;
        btn.autoresizingMask = NSViewMinXMargin;
        btn.enabled = !busy;
        btn.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@ · %@",btn.title, name, detail];
        [body addSubview:btn];
        if (i) {
            NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(13,y,width-33,1)];
            divider.boxType = NSBoxSeparator;
            [body addSubview:divider];
        }
    }
    NSPoint pos = sender ? NSZeroPoint : _scroll.contentView.bounds.origin;
    _scroll.documentView = body;
    [body scrollPoint:pos];
    [self.window recalculateKeyViewLoop];
}
- (void)speech:(id)sender {
    if (_manageSpeech) _manageSpeech();
}
- (void)cancelDownload:(id)sender { [_packs cancel]; }
- (void)download:(NSButton *)sender {
    if (_packs.busy) return;
    [self cancelRecording];
    NSArray *row = _rows[sender.tag];
    NSString *name = pairTitle(row[0], row[1]);
    [self message:TV(@"Downloading…")];
    [_packs installFrom:row[0] to:row[1] progress:^(NSUInteger step, NSUInteger total) {
        [self message:[NSString stringWithFormat:@"%@ · %lu/%lu",name,(unsigned long)step,(unsigned long)total]];
    } completion:^(NSString *error) {
        [self rebuild:nil];
        [self message:error ?: [NSString stringWithFormat:@"%@ · %@", name, TV(@"Installed")]];
        if (self->_invalidateCache) self->_invalidateCache();
    }];
    if (_packs.busy) [self rebuild:nil];
}
- (void)remove:(NSButton *)sender {
    if (_packs.busy) return;
    [self cancelRecording];
    NSArray *row = _rows[sender.tag];
    NSAlert *alert = [NSAlert new];
    alert.messageText = TV(@"Remove this pack from your Mac?");
    alert.informativeText = [NSString stringWithFormat:TV(@"%@. You can download these languages again."),
                             pairTitle(row[0],row[1])];
    [alert addButtonWithTitle:TV(@"Cancel")];
    [alert addButtonWithTitle:TV(@"Remove pack")].hasDestructiveAction = YES;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSAlertSecondButtonReturn) return;
        BOOL ok = [self->_packs removeFrom:row[0] to:row[1]];
        if (self->_invalidateCache) self->_invalidateCache();
        [self rebuild:nil];
        if (!ok) [self message:TV(@"Could not remove the pack. Try again.")];
    }];
}
@end
