#import "Library.h"
#import "Design.h"
#import "Insertion.h"
#import "Packs.h"
#import "Strings.h"

static NSTextField *caption(NSView *parent, NSRect frame, NSString *text, BOOL secondary = NO) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.textColor = voiceInk(secondary);
    label.font = [NSFont systemFontOfSize:secondary ? 12 : 13
                                 weight:secondary ? NSFontWeightRegular : NSFontWeightSemibold];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [parent addSubview:label];
    return label;
}
static void configureField(NSTextField *field, NSRect frame, NSString *name) {
    field.frame = frame;
    field.accessibilityLabel = name;
    field.placeholderString = name;
    field.controlSize = NSControlSizeLarge;
    field.usesSingleLineMode = YES;
    field.lineBreakMode = NSLineBreakByTruncatingTail;
}

@interface VoiceLibrary () <NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate, NSSearchFieldDelegate>
@end

@implementation VoiceLibrary {
    VoicePersonal *_store;
    BOOL _history, _refreshing;
    NSSegmentedControl *_tabs, *_version;
    VoiceSurface *_surface;
    NSArray<NSDictionary *> *_rows;
    NSTableView *_table;
    NSTextField *_from, *_to, *_notice, *_empty;
    NSSearchField *_search;
    NSTextView *_preview;
    NSPopUpButton *_retention;
    NSButton *_save, *_remove, *_clear, *_copy, *_cancel;
}
- (instancetype)initWithStore:(VoicePersonal *)store {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,640,500)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    if ((self = [super initWithWindow:window])) {
        _store = store;
        window.delegate = self;
        window.titleVisibility = NSWindowTitleHidden;
        window.titlebarAppearsTransparent = YES;
        window.restorable = NO;
        window.releasedWhenClosed = NO;
        [window center];
        __weak VoiceLibrary *owner = self;
        store.historyChanged = ^{
            VoiceLibrary *library = owner;
            if (library && library->_history && library->_surface && library->_table) [library refresh];
        };
    }
    return self;
}
- (NSButton *)button:(NSString *)title frame:(NSRect)frame action:(SEL)action {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.frame = frame;
    button.controlSize = NSControlSizeLarge;
    [_surface addSubview:button];
    return button;
}
- (void)windowWillClose:(NSNotification *)note {
    self.window.contentView = nil;
    _rows = nil;
    _preview = nil;
    _table = nil;
    _surface = nil;
    _search = nil;
    _from = _to = nil;
}
- (void)tab:(id)sender {
    [self selectHistory:_tabs.selectedSegment == 1];
}
- (void)selectHistory:(BOOL)history {
    if (self.window.attachedSheet) return;
    if (_surface && _history == history) return;
    _table = nil;
    _history = history;
    _surface = [[VoiceSurface alloc] initWithFrame:NSMakeRect(0,0,640,500)];
    self.window.contentView = _surface;
    self.window.title = history ? TV(@"History") : TV(@"Personal dictionary");
    _tabs = [NSSegmentedControl segmentedControlWithLabels:@[TV(@"Personal dictionary"),TV(@"History")]
                                             trackingMode:NSSegmentSwitchTrackingSelectOne
                                                   target:self action:@selector(tab:)];
    _tabs.frame = NSMakeRect(110,433,420,34);
    _tabs.controlSize = NSControlSizeLarge;
    _tabs.selectedSegment = history ? 1 : 0;
    [_surface addSubview:_tabs];
    _notice = caption(_surface,NSMakeRect(26,22,588,21),@"",YES);
    _notice.alignment = NSTextAlignmentCenter;
    _rows = @[];
    _preview = nil;
    _from = _to = nil;
    _search = nil;
    _save = _copy = _cancel = _clear = nil;
    _retention = nil;
    _version = nil;
    if (history) {
        [_store purge];
        caption(_surface,NSMakeRect(28,391,315,21),TV(@"Keep dictations on this Mac"));
        _retention = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(347,385,132,34) pullsDown:NO];
        _retention.accessibilityLabel = TV(@"Keep dictations on this Mac");
        [_retention addItemsWithTitles:@[TV(@"Off"),TV(@"1 day"),TV(@"7 days"),TV(@"30 days")]];
        _retention.target = self;
        _retention.action = @selector(changeRetention:);
        [_surface addSubview:_retention];
        _clear = [self button:TV(@"Clear all") frame:NSMakeRect(481,385,134,34) action:@selector(clear:)];
        caption(_surface,NSMakeRect(28,361,584,19),TV(@"Last 100 microphone transcripts only. No audio or imported files."),YES);
        _search = [NSSearchField new];
        configureField(_search,NSMakeRect(26,318,588,32),TV(@"Search dictations"));
        _search.delegate = self;
        _search.sendsSearchStringImmediately = YES;
        [_surface addSubview:_search];
        NSScrollView *box = [NSTextView scrollableTextView];
        VoiceSurface *detail = [[VoiceSurface alloc] initWithFrame:NSMakeRect(24,93,592,80)];
        detail.card = YES;
        [_surface addSubview:detail];
        box.frame = NSInsetRect(detail.bounds,8,6);
        box.drawsBackground = NO;
        _preview = box.documentView;
        _preview.drawsBackground = NO;
        _preview.textColor = voiceInk(NO);
        _preview.editable = NO;
        _preview.richText = NO;
        _preview.font = [NSFont systemFontOfSize:14];
        _preview.textContainerInset = NSMakeSize(7,6);
        _preview.accessibilityLabel = TV(@"History");
        [detail addSubview:box];
        _version = [NSSegmentedControl segmentedControlWithLabels:@[TV(@"Translation"),TV(@"Original")]
                                                   trackingMode:NSSegmentSwitchTrackingSelectOne
                                                         target:self action:@selector(showVersion:)];
        _version.frame = NSMakeRect(174,50,294,36);
        _version.controlSize = NSControlSizeLarge;
        _version.accessibilityLabel = TV(@"Transcript");
        [_surface addSubview:_version];
        _copy = [self button:TV(@"Copy") frame:NSMakeRect(480,50,136,36) action:@selector(copySelected:)];
        _copy.bezelColor = NSColor.controlAccentColor;
    } else {
        caption(_surface,NSMakeRect(28,391,252,22),TV(@"Recognized text"));
        caption(_surface,NSMakeRect(340,391,272,22),TV(@"Write as"));
        _from = [NSTextField new];
        _to = [NSTextField new];
        configureField(_from,NSMakeRect(27,351,272,33),TV(@"Recognized text"));
        configureField(_to,NSMakeRect(340,351,273,33),TV(@"Write as"));
        _from.placeholderString = @"git hub";
        _to.placeholderString = @"GitHub";
        _from.delegate = _to.delegate = self;
        [_surface addSubview:_from];
        [_surface addSubview:_to];
        NSImageView *arrow = [NSImageView imageViewWithImage:voiceSymbol(@"arrow.right",16)];
        arrow.frame = NSMakeRect(306,355,26,26);
        arrow.contentTintColor = voiceBlue();
        [_surface addSubview:arrow];
        caption(_surface,NSMakeRect(28,320,584,20),TV(@"Replaces whole words in final dictations and imported transcripts."),YES);
        _cancel = [self button:TV(@"Cancel") frame:NSMakeRect(342,50,134,36) action:@selector(reset:)];
        _save = [self button:TV(@"Add") frame:NSMakeRect(480,50,136,36) action:@selector(save:)];
        _save.keyEquivalent = @"\r";
    }
    _remove = [self button:TV(@"Remove") frame:NSMakeRect(23,50,140,36) action:@selector(remove:)];
    VoiceSurface *card = [[VoiceSurface alloc] initWithFrame:history ? NSMakeRect(24,181,592,127)
                                                                     : NSMakeRect(24,96,592,213)];
    card.card = YES;
    [_surface addSubview:card];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSInsetRect(card.bounds,8,7)];
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    _table = [[NSTableView alloc] initWithFrame:scroll.contentView.bounds];
    _table.backgroundColor = NSColor.clearColor;
    _table.headerView = nil;
    _table.rowHeight = history ? 50 : 36;
    _table.allowsEmptySelection = YES;
    _table.style = NSTableViewStylePlain;
    _table.accessibilityLabel = self.window.title;
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"entry"];
    column.width = scroll.contentView.bounds.size.width - 6;
    [_table addTableColumn:column];
    _table.delegate = self;
    _table.dataSource = self;
    scroll.documentView = _table;
    [card addSubview:scroll];
    _empty = caption(card,NSMakeRect(16,NSMidY(card.bounds)-10,560,22),@"",YES);
    _empty.alignment = NSTextAlignmentCenter;
    [self refresh];
    [self.window recalculateKeyViewLoop];
    NSView *focus = history ? (_search.enabled ? (NSView *)_search : _retention) : _from;
    [self.window makeFirstResponder:focus];
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return _rows.count;
}
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)col row:(NSInteger)row {
    NSDictionary *entry = _rows[row];
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0,0,col.width,table.rowHeight)];
    if (_history) {
        NSString *stamp = [NSDateFormatter localizedStringFromDate:entry[@"date"]
            dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle];
        NSString *name = languageTitle(entry[@"language"]);
        if (entry[@"source"]) name = [NSString stringWithFormat:@"%@ → %@", languageTitle(entry[@"source"]), name];
        caption(view,NSMakeRect(9,27,col.width-22,18),[NSString stringWithFormat:@"%@ · %@",stamp,name],YES);
        caption(view,NSMakeRect(9,4,col.width-22,21),entry[@"text"]);
    } else {
        caption(view,NSMakeRect(9,7,250,21),entry[@"from"],YES);
        caption(view,NSMakeRect(272,7,24,21),@"→",YES);
        caption(view,NSMakeRect(304,7,col.width-318,21),entry[@"to"]);
    }
    return view;
}
- (NSDictionary *)selected {
    NSInteger row = _table.selectedRow;
    return row >= 0 && row < (NSInteger)_rows.count ? _rows[row] : nil;
}
- (void)refresh {
    NSDictionary *chosen = [self selected];
    NSMutableArray *rows = [NSMutableArray array];
    if (_history) {
        [_retention selectItemAtIndex:[@[@0,@1,@7,@30] indexOfObject:@(_store.days)]];
        _retention.enabled = !_store.historyUnavailable;
        _clear.enabled = _store.entries.count || _store.historyUnavailable;
        _search.enabled = _store.days && !_store.historyUnavailable;
        if (!_search.enabled) _search.stringValue = @"";
        for (NSDictionary *entry in _store.entries)
            if (!_search.stringValue.length || [entry[@"text"] localizedStandardContainsString:_search.stringValue] ||
                [entry[@"original"] localizedStandardContainsString:_search.stringValue])
                [rows addObject:entry];
        _empty.stringValue = !_store.days ? TV(@"Choose a duration to enable history.") :
            _search.stringValue.length ? TV(@"No results") : TV(@"No dictations yet");
    } else {
        [rows addObjectsFromArray:_store.rules];
        _empty.stringValue = TV(@"Add a spelling above. Select a row to edit it.");
    }
    _refreshing = YES;
    [_table deselectAll:nil];
    _rows = rows;
    [_table reloadData];
    NSUInteger index = chosen ? [_rows indexOfObjectIdenticalTo:chosen] : NSNotFound;
    if (_history && index == NSNotFound && rows.count) index = 0;
    if (index != NSNotFound)
        [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
    _refreshing = NO;
    _empty.hidden = rows.count > 0;
    [self updateSelection];
    if (_history ? _store.historyUnavailable : _store.rulesUnavailable) {
        _empty.stringValue = TV(@"Could not read local data.");
        _save.enabled = NO;
    }
}
- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    [self updateSelection];
}
- (void)updateSelection {
    if (_refreshing) return;
    NSDictionary *entry = [self selected];
    _notice.stringValue = @"";
    _remove.enabled = entry != nil;
    if (_history) {
        _preview.enclosingScrollView.superview.hidden = !entry;
        _version.hidden = !entry[@"original"];
        _version.selectedSegment = entry[@"original"] && _search.stringValue.length &&
            ![entry[@"text"] localizedStandardContainsString:_search.stringValue] ? 1 : 0;
        [self showVersion:nil];
        _copy.enabled = entry != nil;
    } else {
        _from.stringValue = entry[@"from"] ?: @"";
        _to.stringValue = entry[@"to"] ?: @"";
        _save.title = entry ? TV(@"Save") : TV(@"Add");
        _cancel.hidden = !entry;
        [self updateSave];
    }
}
- (void)controlTextDidBeginEditing:(NSNotification *)notification {
    NSText *fieldEditor = [notification.object currentEditor];
    if (![fieldEditor isKindOfClass:NSTextView.class]) return;
    NSTextView *editor = (NSTextView *)fieldEditor;
    editor.automaticQuoteSubstitutionEnabled = NO;
    editor.automaticDashSubstitutionEnabled = NO;
    editor.automaticTextReplacementEnabled = NO;
    editor.automaticSpellingCorrectionEnabled = NO;
}
- (void)controlTextDidChange:(NSNotification *)notification {
    if (_history) [self refresh];
    else [self updateSave];
}
- (void)updateSave {
    _notice.stringValue = @"";
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    _save.enabled = !_store.rulesUnavailable &&
                    [_from.stringValue stringByTrimmingCharactersInSet:space].length &&
                    [_to.stringValue stringByTrimmingCharactersInSet:space].length;
}
- (void)reset:(id)sender {
    [_table deselectAll:nil];
    [self updateSelection];
    [self.window makeFirstResponder:_from];
}
- (void)save:(id)sender {
    if (_store.rulesUnavailable) return;
    NSMutableArray *items = [_store.rules mutableCopy];
    NSDictionary *entry = @{@"from":_from.stringValue, @"to":_to.stringValue};
    if ([self selected]) items[_table.selectedRow] = entry;
    else [items addObject:entry];
    if (![_store saveRules:items]) {
        _notice.stringValue = TV(@"Check for duplicates or long entries. Could not save.");
        return;
    }
    [self refresh];
    [self reset:nil];
}
- (void)showVersion:(id)sender {
    NSDictionary *entry = [self selected];
    _preview.string = (_version.selectedSegment == 1 ? entry[@"original"] : entry[@"text"]) ?: @"";
    [_preview scrollRangeToVisible:NSMakeRange(0,0)];
    _notice.stringValue = @"";
}
- (void)copySelected:(id)sender {
    NSString *text = _preview.string;
    if (text.length) _notice.stringValue = [Insertion copyTranscript:text] ? TV(@"Copied") : TV(@"Copy failed. Try again.");
}
- (void)confirm:(NSString *)message perform:(BOOL (^)(void))action {
    NSAlert *alert = [NSAlert new];
    alert.messageText = message;
    [alert addButtonWithTitle:TV(@"Cancel")];
    [alert addButtonWithTitle:TV(@"Remove")].hasDestructiveAction = YES;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        BOOL failed = response == NSAlertSecondButtonReturn && !action();
        [self refresh];
        if (failed) self->_notice.stringValue = TV(@"Could not update local data.");
    }];
}
- (void)remove:(id)sender {
    NSDictionary *entry = [self selected];
    if (!entry) return;
    [self confirm:TV(@"Remove this entry?") perform:^BOOL{
        if (self->_history) return [self->_store removeEntry:entry];
        NSMutableArray *rules = [self->_store.rules mutableCopy];
        [rules removeObjectIdenticalTo:entry];
        return [self->_store saveRules:rules];
    }];
}
- (void)clear:(id)sender {
    [self confirm:TV(@"Delete all saved dictations?") perform:^BOOL{
        return self->_store.historyUnavailable ? [self->_store retainDays:0] : [self->_store removeEntry:nil];
    }];
}
- (void)changeRetention:(id)sender {
    NSInteger days = [@[@0,@1,@7,@30][_retention.indexOfSelectedItem] integerValue];
    if (days < _store.days && _store.entries.count) {
        [self confirm:days ? TV(@"Delete dictations older than this limit?") : TV(@"Turn off history and delete all dictations?")
              perform:^BOOL{ return [self->_store retainDays:days]; }];
    } else if (![_store retainDays:days]) {
        [self refresh];
        _notice.stringValue = TV(@"Could not update local data.");
    }
}
@end
