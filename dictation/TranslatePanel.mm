#import "TranslatePanel.h"
#import "Packs.h"
#import "Downloads.h"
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
    NSPopUpButton *_target, *_quickTarget;
    NSButton *_quickShortcut, *_directions, *_details, *_recorder;
    NSSwitch *_quickEnabled;
    NSTextField *_quickState, *_quickHint, *_rowProgress;
    NSProgressIndicator *_spinner, *_quickSpinner;
    DownloadQueue<NSArray *> *_downloads;
    NSMutableDictionary<NSArray *, NSString *> *_errors;
    NSString *_feedback, *_shortcutMessage;
    NSArray *_readySources;
    NSSet *_readyTargets;
    BOOL _editable;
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
        _editable = YES;
        _errors = [NSMutableDictionary dictionary];
        _downloads = [[DownloadQueue alloc] initWithStart:^(NSArray *pair, ModelTransfer *transfer, DownloadCompletion finish) {
            [packs installFrom:pair[0] to:pair[1] transfer:transfer completion:finish];
        }];
        __weak TranslatePanel *weak = self;
        _downloads.changed = ^{ [weak rebuild:nil]; };
        _downloads.progress = ^{ [weak showProgress]; };
        _downloads.finished = ^(NSArray *pair, NSString *failure) {
            [weak finished:pair error:failure];
        };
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
        for (NSString *code in sortedCodes(packs.languages)) {
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:languageTitle(code) action:nil keyEquivalent:@""];
            item.representedObject = code;
            [_target.menu addItem:item];
        }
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
        _spinner = downloadSpinner(surface, NSMakeRect(30,35,16,16));
        _cancel = [NSButton buttonWithTitle:TV(@"Cancel") target:self action:@selector(cancelDownload:)];
        _manage = [NSButton buttonWithTitle:TV(@"Language packs") target:self action:@selector(speech:)];
        for (NSButton *button in @[_manage, _cancel]) {
            button.frame = NSMakeRect(403,22,166,38);
            button.controlSize = NSControlSizeLarge;
            [surface addSubview:button];
        }
        _cancel.frame = NSMakeRect(306,22,95,38);
        [self buildQuickControls];
        [self refreshWithLanguages:@[] enabled:NO];
    }
    return self;
}
// Two views of the same settings. Only the controls are duplicated. Both
// surfaces use the same recorder, binding, target and installation queue.
- (void)buildQuickControls {
    _quickControls = [[VoiceSurface alloc] initWithFrame:NSMakeRect(0,0,508,108)];
    _quickControls.card = YES;
    NSImageView *image = [NSImageView imageViewWithImage:voiceSymbol(@"translate",16) ?: voiceSymbol(@"globe",16)];
    image.frame = NSMakeRect(19,77,22,20);
    image.contentTintColor = voiceBlue();
    [image setAccessibilityElement:NO];
    [_quickControls addSubview:image];
    line(_quickControls,NSMakeRect(47,76,184,21),TV(@"Translate into"),14);
    _quickTarget = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(16,35,216,36) pullsDown:NO];
    _quickTarget.controlSize = NSControlSizeLarge;
    _quickTarget.accessibilityLabel = TV(@"Translate into");
    _quickTarget.target = self;
    _quickTarget.action = @selector(changeTarget:);
    [_quickControls addSubview:_quickTarget];
    line(_quickControls,NSMakeRect(253,76,238,21),TV(@"Translation shortcut"),14);
    _quickShortcut = [NSButton buttonWithTitle:@"" target:self action:@selector(record:)];
    _quickShortcut.frame = NSMakeRect(250,35,106,36);
    _quickShortcut.controlSize = NSControlSizeLarge;
    [_quickControls addSubview:_quickShortcut];
    _quickState = line(_quickControls, NSMakeRect(358,41,74,21), @"", 12, YES);
    _quickState.alignment = NSTextAlignmentRight;
    _quickEnabled = [[NSSwitch alloc] initWithFrame:NSMakeRect(447,39,44,29)];
    _quickEnabled.accessibilityLabel = TV(@"Translation shortcut");
    _quickEnabled.target = self;
    _quickEnabled.action = @selector(enable:);
    [_quickControls addSubview:_quickEnabled];
    _quickHint = line(_quickControls,NSMakeRect(20,9,276,19),@"",12,YES);
    _quickSpinner = downloadSpinner(_quickControls, NSMakeRect(20,12,15,15));
    _directions = [NSButton buttonWithTitle:TV(@"Speech languages") target:self action:@selector(showDirections:)];
    _directions.bordered = NO;
    _directions.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    _directions.image = voiceSymbol(@"chevron.down",10);
    _directions.imagePosition = NSImageTrailing;
    _directions.contentTintColor = voiceBlue();
    _directions.toolTip = TV(@"Download a direction to translate offline.");
    CGFloat width = MIN(157, _directions.intrinsicContentSize.width + 5);
    _directions.frame = NSMakeRect(450-width,5,width,27);
    [_quickControls addSubview:_directions];
    _details = [NSButton buttonWithImage:voiceSymbol(@"ellipsis.circle",16) target:self action:@selector(details:)];
    _details.frame = NSMakeRect(455,4,36,29);
    _details.bordered = NO;
    _details.contentTintColor = voiceInk(YES);
    _details.accessibilityLabel = _details.toolTip = TV(@"Dictate & Translate");
    [_quickControls addSubview:_details];
}
- (void)details:(id)sender {
    [self cancelRecording];
    if (_openSettings) _openSettings();
}
- (void)refreshWithLanguages:(NSArray *)languages enabled:(BOOL)enabled {
    _active = enabled;
    _choice = VoiceShortcut::read(_defaults, true);
    NSString *code = [_defaults stringForKey:@"TranslateTarget"] ?: @"en";
    NSInteger index = MAX(0, [_target indexOfItemWithRepresentedObject:[_packs.languages containsObject:code] ? code : @"en"]);
    [_target selectItemAtIndex:index];
    NSMutableSet *sources = [NSMutableSet set];
    for (NSString *language in languages) {
        NSString *source = [_packs sourceForSpeech:language];
        if (source) [sources addObject:source];
    }
    _sources = sortedCodes(sources.allObjects);
    [self shortcutState:nil];
    [self rebuild:nil];
}
- (void)setControlsEnabled:(BOOL)enabled {
    if (_editable == enabled) return;
    _editable = enabled;
    if (!enabled) [self cancelRecording];
    _target.enabled = _quickTarget.enabled = _directions.enabled = _details.enabled = enabled;
    _manage.enabled = enabled;
    [self shortcutState:nil];
    for (NSView *child in [_scroll.documentView subviews]) {
        if (![child isKindOfClass:NSButton.class]) continue;
        NSButton *button = (NSButton *)child;
        if (button.action == @selector(remove:)) button.enabled = enabled && !_downloads.active;
    }
}
- (void)shortcutState:(NSString *)message {
    _shortcutMessage = message;
    _enabled.state = _quickEnabled.state = _active ? NSControlStateValueOn : NSControlStateValueOff;
    _enabled.enabled = _quickEnabled.enabled = _editable && !_monitor;
    _quickState.stringValue = _active ? TV(@"On") : TV(@"Off");
    _quickState.textColor = _active ? voiceBlue() : voiceInk(YES);
    for (NSButton *button in @[_shortcut, _quickShortcut]) {
        button.enabled = _editable;
        button.title = button != _recorder ? _choice.title() : _held ? VoiceShortcut{VoiceShortcut::modifiersOnly,_held}.title()
                                                                    : TV(@"Press keys…");
        button.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@", TV(@"Change shortcut"), button.title];
        button.toolTip = TV(@"Change shortcut");
    }
    if (!_recorder && _quickShortcut.intrinsicContentSize.width > 106)
        _quickShortcut.title = [_choice.keys() componentsJoinedByString:@""];
    BOOL wide = _recorder == _quickShortcut;
    _quickState.hidden = wide;
    [_quickShortcut setFrameSize:NSMakeSize(wide ? 182 : 106,36)];
    _reset.enabled = _editable && !_monitor && !(_choice == VoiceShortcut::translationDefault());
    _hint.stringValue = message ?: (_active ? TV(@"Hold the shortcut while you speak.") :
        [_defaults boolForKey:@"TranslateEnabled"] ? TV(@"Shortcut unavailable") : TV(@"Off"));
    _hint.toolTip = _shortcut.accessibilityHelp = _hint.stringValue;
    [self updateHint];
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
    [self applyChoice:_choice enabled:[sender state] == NSControlStateValueOn];
}
- (void)reset:(id)sender {
    [self applyChoice:VoiceShortcut::translationDefault() enabled:_active];
}
- (BOOL)recording { return _monitor != nil; }
- (void)cancelRecording {
    if (!_monitor) return;
    [NSEvent removeMonitor:_monitor];
    _monitor = nil;
    _recorder = nil;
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
    if (!_editable) return;
    if (_monitor) { [self cancelRecording]; return; }
    _recorder = sender;
    __weak TranslatePanel *weak = self;
    _monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskFlagsChanged
        handler:^NSEvent *(NSEvent *event) {
            TranslatePanel *panel = weak;
            return panel && panel->_recorder.window.isKeyWindow ? [panel captureKey:event] : event;
        }];
    [self shortcutState:TV(@"Esc to cancel")];
}
- (void)changeTarget:(NSPopUpButton *)sender {
    [self cancelRecording];
    NSString *code = sender.selectedItem.representedObject;
    if (![_packs.languages containsObject:code]) return;
    [_target selectItemAtIndex:[_target indexOfItemWithRepresentedObject:code]];
    [_defaults setObject:_target.selectedItem.representedObject forKey:@"TranslateTarget"];
    _tabs.selectedSegment = 0;
    if (_invalidateCache) _invalidateCache();
    [self shortcutState:nil];
    [self rebuild:sender];
}
// Keep usable destinations at the top of the home picker. The settings
// picker stays alphabetical, so synchronize by language code, never by row.
- (void)updateTargets {
    NSMutableSet *ready = [NSMutableSet set];
    for (NSString *direction in _packs.directions) {
        NSArray *pair = [direction componentsSeparatedByString:@"-"];
        if (![ready containsObject:pair[1]] && [_sources containsObject:pair[0]] &&
            [_packs installedFrom:pair[0] to:pair[1]]) [ready addObject:pair[1]];
    }
    if (![_readyTargets isEqual:ready]) {
        _readyTargets = [ready copy];
        [_quickTarget removeAllItems];
        for (NSInteger group = 1; group >= 0; --group) {
            if (!group && ready.count && ready.count < _packs.languages.count)
                [_quickTarget.menu addItem:NSMenuItem.separatorItem];
            for (NSMenuItem *item in _target.itemArray) {
                if ([ready containsObject:item.representedObject] != group) continue;
                NSMenuItem *entry = [[NSMenuItem alloc] initWithTitle:item.title action:nil keyEquivalent:@""];
                entry.representedObject = item.representedObject;
                if (group) {
                    entry.image = voiceSymbol(@"checkmark.circle",13);
                    entry.toolTip = TV(@"Installed");
                }
                [_quickTarget.menu addItem:entry];
            }
        }
    }
    [_quickTarget selectItemAtIndex:[_quickTarget indexOfItemWithRepresentedObject:_target.selectedItem.representedObject]];
}
- (void)message:(NSString *)text {
    _notice.stringValue = text;
    _notice.toolTip = text;
}
- (void)finished:(NSArray *)pair error:(NSString *)failure {
    if (failure && !_downloads.transfer.cancelled) _errors[pair] = failure;
    _feedback = [NSString stringWithFormat:@"%@ · %@", pairTitle(pair[0],pair[1]), failure ?: TV(@"Installed")];
}
- (void)updateHint {
    NSString *target = _target.selectedItem.representedObject;
    NSString *text = _shortcutMessage;
    if (!text && !_active && [_defaults boolForKey:@"TranslateEnabled"]) text = TV(@"Shortcut unavailable");
    BOOL downloading = _downloads.active && !text;
    if (downloading) {
        NSArray *pair = _downloads.active;
        text = [NSString stringWithFormat:@"%@ → %@ · %@",[pair[0] uppercaseString],
                [pair[1] uppercaseString], _downloads.progressText];
        [_quickSpinner startAnimation:nil];
    } else {
        [_quickSpinner stopAnimation:nil];
    }
    if (!text && _readySources.count) {
        if (_readySources.count == 1) text = pairTitle(_readySources.firstObject,target);
        else text = [NSString stringWithFormat:@"%@ → %@", [[_readySources componentsJoinedByString:@", "] uppercaseString],
                     target.uppercaseString];
    }
    if (!text) {
        for (NSString *source in _sources) {
            text = _errors[@[source,target]];
            if (text) break;
        }
    }
    if (!text) text = _sources.count > (NSUInteger)[_sources containsObject:target] ?
        TV(@"Choose a language to translate from.") : TV(@"Download another speech language");
    _quickHint.frame = downloading ? NSMakeRect(41,9,253,19) : NSMakeRect(20,9,274,19);
    _quickHint.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _quickHint.stringValue = text;
    _quickHint.toolTip = _quickShortcut.accessibilityHelp = text;
}
- (void)showProgress {
    NSArray *pair = _downloads.active;
    if (!pair) return;
    NSString *progress = _downloads.progressText;
    _rowProgress.stringValue = progress;
    BOOL visible = _rowProgress && NSContainsRect(_scroll.documentVisibleRect, _rowProgress.frame);
    _cancel.hidden = visible;
    if (visible) {
        [_spinner stopAnimation:nil];
        _notice.frame = NSMakeRect(29,29,371,25);
        [self message:TV(@"Downloads continue when you close this window.")];
    } else {
        [_spinner startAnimation:nil];
        _notice.frame = NSMakeRect(53,29,250,25);
        [self message:[NSString stringWithFormat:@"%@ → %@ · %@", [pair[0] uppercaseString],
                       [pair[1] uppercaseString], progress]];
    }
    [self updateHint];
}
- (void)rebuild:(id)sender {
    if (sender) [self cancelRecording];
    BOOL busy = _downloads.active != nil;
    _cancel.hidden = !busy;
    _cancel.enabled = !_downloads.transfer.cancelled;
    if (!busy) {
        _notice.frame = NSMakeRect(29,29,371,25);
        [_spinner stopAnimation:nil];
    }
    _storage.stringValue = sizeTitle(_packs.installedBytes);
    NSString *target = _target.selectedItem.representedObject;
    [self updateTargets];
    _target.toolTip = _quickTarget.toolTip = languageTitle(target);
    NSMutableArray *rows = [NSMutableArray array], *ready = [NSMutableArray array];
    BOOL installed = _tabs.selectedSegment == 1;
    for (NSString *source in _sources) {
        if ([source isEqual:target]) continue;
        if ([_packs installedFrom:source to:target]) [ready addObject:source];
        if (!installed) [rows addObject:@[source, target]];
    }
    if (installed) {
        for (NSString *pair in _packs.directions)
            [rows addObject:[pair componentsSeparatedByString:@"-"]];
    }
    _readySources = [ready copy];
    _canTranslate = ready.count > 0;
    _rows = [rows copy];
    if (sender) _feedback = nil;
    if (!busy) [self message:_feedback ?: (installed ? TV(@"Shared files are kept while another pack needs them.") :
                                       TV(@"Download a direction to translate offline."))];
    _rowProgress = nil;
    [self updateHint];
    if (_availabilityChanged) _availabilityChanged();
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
        NSArray *pair = _rows[i];
        BOOL downloading = [pair isEqual:_downloads.active];
        BOOL pending = [_downloads contains:pair];
        NSString *detail = downloading ? _downloads.progressText : pending ? TV(@"Queued") :
            ready ? TV(@"Installed") : _errors[pair] ?: (bytes ? sizeTitle(bytes) : TV(@"Available"));
        CGFloat inset = downloading ? 21 : 0;
        NSTextField *state = line(body,NSMakeRect(13+inset,y+27,width-179-inset,18),detail,12,YES);
        if (downloading) {
            downloadSpinner(body,NSMakeRect(13,y+27,15,15));
            _rowProgress = state;
        } else if (ready) state.textColor = NSColor.systemGreenColor;
        BOOL remove = !pending && (ready || installed);
        NSButton *btn = [NSButton buttonWithTitle:pending ? TV(@"Cancel") : remove ? TV(@"Remove") : TV(@"Download")
            target:self action:pending ? @selector(cancelRow:) : remove ? @selector(remove:) : @selector(download:)];
        [btn.cell setRepresentedObject:pair];
        btn.frame = NSMakeRect(width-153,y+10,134,34);
        btn.controlSize = NSControlSizeLarge;
        btn.autoresizingMask = NSViewMinXMargin;
        btn.enabled = remove ? (!busy && _editable) : !(downloading && _downloads.transfer.cancelled);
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
    [self showProgress];
    [self.window recalculateKeyViewLoop];
}
- (void)speech:(id)sender {
    if (_manageSpeech) _manageSpeech();
}
- (void)cancelDownloads { [_downloads cancelAll]; }
- (void)cancelDownload:(id)sender { [_downloads cancel:_downloads.active]; }
- (void)cancelRow:(NSButton *)sender { [_downloads cancel:[sender.cell representedObject]]; }
- (void)downloadPair:(NSArray *)pair {
    [self cancelRecording];
    if ([_packs installedFrom:pair[0] to:pair[1]]) return;
    [_errors removeObjectForKey:pair];
    _feedback = nil;
    [self shortcutState:nil];
    [_downloads enqueue:pair];
}
- (void)download:(NSButton *)sender { [self downloadPair:[sender.cell representedObject]]; }
- (void)quickDownload:(NSMenuItem *)item { [self downloadPair:item.representedObject]; }
- (void)quickCancel:(NSMenuItem *)item { [_downloads cancel:item.representedObject]; }
- (NSMenu *)directionMenu {
    NSString *target = _target.selectedItem.representedObject;
    NSMenu *menu = [[NSMenu alloc] initWithTitle:TV(@"Speech languages")];
    menu.autoenablesItems = NO;
    NSArray *current = _downloads.active;
    if (current && ![current[1] isEqual:target]) {
        NSMenuItem *stop = [menu addItemWithTitle:[NSString stringWithFormat:@"%@ · %@",TV(@"Cancel"),
            pairTitle(current[0],current[1])] action:@selector(quickCancel:) keyEquivalent:@""];
        stop.target = self;
        stop.representedObject = current;
        [menu addItem:NSMenuItem.separatorItem];
    }
    for (NSString *source in _sources) {
        if ([source isEqual:target]) continue;
        NSArray *pair = @[source,target];
        BOOL ready = [_readySources containsObject:source];
        BOOL pending = [_downloads contains:pair];
        NSString *name = pairTitle(source,target);
        NSString *title;
        if (pending) {
            NSString *detail = [pair isEqual:current] ? _downloads.progressText : TV(@"Queued");
            title = [NSString stringWithFormat:@"%@ · %@ · %@",TV(@"Cancel"),name,detail];
        } else if (ready) title = name;
        else {
            NSUInteger bytes = [_packs downloadBytesFrom:source to:target];
            title = [NSString stringWithFormat:@"%@ · %@ · %@", TV(@"Download"), name,
                     bytes ? sizeTitle(bytes) : TV(@"Available")];
        }
        NSMenuItem *item = [menu addItemWithTitle:title action:pending ? @selector(quickCancel:) : @selector(quickDownload:)
                                    keyEquivalent:@""];
        item.target = self;
        item.representedObject = pair;
        item.enabled = !ready;
        item.state = ready ? NSControlStateValueOn : NSControlStateValueOff;
        item.toolTip = _errors[pair];
    }
    if (menu.numberOfItems) [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:TV(@"Language packs") action:@selector(speech:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:TV(@"Dictate & Translate") action:@selector(details:) keyEquivalent:@""].target = self;
    return menu;
}
- (void)showDirections:(NSButton *)sender {
    [self cancelRecording];
    [[self directionMenu] popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,-3) inView:sender];
}
- (void)remove:(NSButton *)sender {
    if (!_editable || _downloads.active) return;
    [self cancelRecording];
    NSArray *row = [sender.cell representedObject];
    NSAlert *alert = [NSAlert new];
    alert.messageText = TV(@"Remove this pack from your Mac?");
    alert.informativeText = [NSString stringWithFormat:TV(@"%@. You can download these languages again."),
                             pairTitle(row[0],row[1])];
    [alert addButtonWithTitle:TV(@"Cancel")];
    [alert addButtonWithTitle:TV(@"Remove pack")].hasDestructiveAction = YES;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSAlertSecondButtonReturn || !self->_editable || self->_downloads.active) return;
        self->_feedback = nil;
        BOOL ok = [self->_packs removeFrom:row[0] to:row[1]];
        if (self->_invalidateCache) self->_invalidateCache();
        [self rebuild:nil];
        if (!ok) [self message:TV(@"Could not remove the pack. Try again.")];
    }];
}
@end
