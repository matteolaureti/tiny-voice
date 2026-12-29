// Offscreen only. No microphone, shortcuts, clipboard or permission requests.
#import "../dictation/Overlay.mm"
#import "../dictation/Packs.h"
#import "../dictation/Setup.h"
#import "../dictation/TranslatePanel.h"
#import "../dictation/Downloads.h"
#import "../dictation/Library.h"
#import "../dictation/Strings.h"
#import <ImageIO/ImageIO.h>
#include <cassert>
#include "../dictation/DictationGesture.h"

static void checkGesture() {
    using G = DictationGesture;
    G gesture;
    assert(gesture.edge(false, 0) == G::Ignore);
    gesture.begin(1, true);
    assert(gesture.edge(true, 1.1) == G::Ignore);
    assert(gesture.edge(false, 1.3) == G::Finish); // A hold never waits for a second tap.
    gesture.begin(2, false);
    assert(gesture.edge(false, 2.04) == G::Finish);
    gesture.begin(3, true);
    assert(gesture.edge(false, 3.08) == G::Wait && gesture.waiting());
    assert(gesture.edge(true, 3.40) == G::Finish);
    gesture.begin(4, true);
    assert(gesture.edge(false, 4.12) == G::Wait);
    assert(gesture.edge(false, 4.14) == G::Ignore);
    assert(gesture.edge(true, 4.39) == G::Lock && gesture.locked() && !gesture.waiting());
    assert(gesture.edge(true, 4.41) == G::Ignore);
    assert(gesture.edge(false, 4.53) == G::Ignore && gesture.locked());
    assert(gesture.edge(true, 53) == G::Finish && !gesture.locked());
    assert(gesture.edge(false, 53.1) == G::Ignore);
    gesture.begin(54, true);
    assert(gesture.edge(false, 54.1) == G::Wait);
    gesture.reset();
    assert(!gesture.waiting() && gesture.edge(true, 54.15) == G::Ignore);
}
@interface TestSetup : VoiceSetup
@property BOOL permission;
@end
@implementation TestSetup
- (BOOL)accessAllowed {
    return self.permission;
}
@end
@interface VoiceSetup (Test)
- (void)apply:(VoiceShortcut)choice;
- (void)record:(id)sender;
- (NSEvent *)captureKey:(NSEvent *)event;
@end
static void checkLabels(NSView *view) {
    for (NSView *child in view.subviews) {
        if (child.hidden)
            continue;
        if ([child isKindOfClass:NSTextField.class]) {
            NSTextField *label = (NSTextField *)child;
            if (label.intrinsicContentSize.width > label.frame.size.width + 1) {
                fprintf(stderr, "Clipped: %s (%g > %g)\n", label.stringValue.UTF8String,
                        label.intrinsicContentSize.width, label.frame.size.width);
                abort();
            }
        }
        checkLabels(child);
    }
}
static void checkShortcut() {
    NSString *domain = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
    VoiceShortcut standard;
    assert(VoiceShortcut::read(defaults) == standard && standard.valid());
    assert((!VoiceShortcut{kVK_ANSI_C, cmdKey}.valid()));
    assert((!VoiceShortcut{kVK_ANSI_D, 0}.valid()));
    assert((VoiceShortcut{kVK_F12, 0}.valid()));
    auto changed = VoiceShortcut{kVK_ANSI_B, controlKey | optionKey | shiftKey};
    assert(changed.valid() && changed.keys().count == 4);
    changed.save(defaults);
    assert(VoiceShortcut::read(defaults) == changed);
    VoiceShortcut pair{VoiceShortcut::modifiersOnly, controlKey | optionKey};
    assert(!pair.conflicts(VoiceShortcut::translationDefault()));
    assert(standard.conflicts(pair) && pair.conflicts(standard));
    assert(!standard.conflicts(changed));
    assert(VoiceShortcut::read(defaults,true) == VoiceShortcut::translationDefault());
    pair.save(defaults,true);
    assert(VoiceShortcut::read(defaults,true) == pair && VoiceShortcut::read(defaults) == changed);
    assert(pair.valid() && [pair.title() isEqual:@"⌃ ⌥"]);
    assert((!VoiceShortcut{VoiceShortcut::modifiersOnly, controlKey}.valid()));
    assert((!VoiceShortcut{VoiceShortcut::modifiersOnly, 0}.valid()));
    assert((VoiceShortcut{kVK_LeftArrow, controlKey | optionKey}.valid()));
    pair.save(defaults);
    assert(VoiceShortcut::read(defaults) == pair);
    const UInt32 modifiers[] = {controlKey, optionKey};
    for (UInt32 first : modifiers) {
        VoiceModifierHold hold{pair.mods, 0};
        assert(!hold.update(first));
        assert(hold.update(pair.mods));
        assert(hold.update(pair.mods | shiftKey));
        assert(hold.update(pair.mods));
        assert(!hold.update(first));
        assert(!hold.update(0));
        assert(!hold.update(pair.mods | cmdKey));
        assert(!hold.update(pair.mods));
        assert(!hold.update(0));
        assert(hold.update(pair.mods));
        assert(!hold.update(0));
    }
    [defaults removePersistentDomainForName:domain];
}
// Feed the same AppKit events as the local monitor, without posting system events.
static void checkRecorder(VoiceSetup *setup) {
    auto send = [&](NSEventType type, unsigned short key, NSEventModifierFlags flags) {
        NSEvent *event = [NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
                                         timestamp:0 windowNumber:0 context:nil characters:@""
                       charactersIgnoringModifiers:@"" isARepeat:NO keyCode:key];
        [setup captureKey:event];
    };
    auto ctrl = NSEventModifierFlagControl;
    auto opt = NSEventModifierFlagOption;
    VoiceShortcut original = setup.shortcut;
    VoiceShortcut pair{VoiceShortcut::modifiersOnly, controlKey | optionKey};
    NSButton *button = [setup valueForKey:@"record"];
    [button sendAction:button.action to:button.target];
    send(NSEventTypeFlagsChanged, kVK_Control, ctrl);
    assert([button.title isEqual:@"⌃"]);
    send(NSEventTypeFlagsChanged, kVK_Option, ctrl | opt);
    assert([button.title isEqual:pair.title()] && setup.shortcut == original);
    checkLabels(setup);
    send(NSEventTypeFlagsChanged, kVK_Control, opt);
    assert(setup.shortcut == pair && ![setup valueForKey:@"monitor"]);
    [setup record:nil];
    send(NSEventTypeFlagsChanged, kVK_RightOption, opt);
    send(NSEventTypeFlagsChanged, kVK_RightControl, ctrl | opt);
    send(NSEventTypeKeyDown, kVK_ANSI_B, ctrl | opt);
    VoiceShortcut triple{kVK_ANSI_B, controlKey | optionKey};
    assert(setup.shortcut == triple);
    [setup record:nil];
    send(NSEventTypeFlagsChanged, kVK_RightOption, opt);
    send(NSEventTypeFlagsChanged, kVK_RightControl, ctrl | opt);
    send(NSEventTypeKeyDown, kVK_Escape, ctrl | opt);
    assert(setup.shortcut == triple && ![setup valueForKey:@"monitor"]);
    [setup record:nil];
    send(NSEventTypeKeyDown, kVK_F12, 0);
    assert((setup.shortcut == VoiceShortcut{kVK_F12, 0}));
    [setup apply:original];
}
static void snapshot(NSView *view, NSString *name) {
    [view layoutSubtreeIfNeeded];
    if ([view isKindOfClass:VoiceSetup.class])
        checkLabels(view);
    NSString *lang = NSBundle.mainBundle.preferredLocalizations.firstObject;
    if (lang)
        name = [NSString stringWithFormat:@"%@-%@", lang, name];
    NSBitmapImageRep *image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
    NSString *path = [NSString stringWithFormat:@".build/%@.png", name];
    assert([[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path
                                                                                     atomically:YES]);
}
static void checkLibrary(NSString *theme) {
    NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    VoicePersonal *store = [[VoicePersonal alloc] initWithDirectory:dir];
    VoiceLibrary *library = [[VoiceLibrary alloc] initWithStore:store];
    library.window.appearance = [NSAppearance appearanceNamed:theme];
    [library selectHistory:NO];
    NSTextField *from = [library valueForKey:@"from"];
    NSTextField *to = [library valueForKey:@"to"];
    NSButton *save = [library valueForKey:@"save"];
    for (NSArray *pair in @[@[@"git hub",@"GitHub"], @[@"tiny voice",@"Tiny Voice"], @[@"open ai",@"OpenAI"]]) {
        from.stringValue = pair[0];
        to.stringValue = pair[1];
        [save sendAction:save.action to:save.target];
    }
    assert(store.rules.count == 3);
    NSTableView *table = [library valueForKey:@"table"];
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    assert([to.stringValue isEqual:@"Tiny Voice"]);
    from.stringValue = @"tiny voices";
    [save sendAction:save.action to:save.target];
    assert(store.rules.count == 3 && [[store correct:@"tiny voices"] isEqual:@"Tiny Voice"]);
    snapshot(library.window.contentView,[theme stringByAppendingString:@"-dictionary"]);
    [library selectHistory:YES];
    NSPopUpButton *retention = [library valueForKey:@"retention"];
    assert(retention.indexOfSelectedItem==0);
    [retention selectItemAtIndex:2];
    [retention sendAction:retention.action to:retention.target];
    assert(store.days==7);
    [store remember:@"Send the new design to the team." language:@"en"];
    [store remember:@"The latest version of Tiny Voice is available on GitHub." language:@"en"
           original:@"La última versión de Tiny Voice está disponible en GitHub." source:@"es"];
    assert([[library valueForKey:@"rows"] count]==2);
    snapshot(library.window.contentView,[theme stringByAppendingString:@"-history"]);
    NSSearchField *search = [library valueForKey:@"search"];
    search.stringValue = @"disponible";
    [search.delegate controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:search]];
    assert([[library valueForKey:@"rows"] count]==1);
    NSSegmentedControl *version = [library valueForKey:@"version"];
    assert(!version.hidden && version.selectedSegment==1);
    assert([[[library valueForKey:@"preview"] string] containsString:@"versión"]);
    version.selectedSegment=0;
    [version sendAction:version.action to:version.target];
    assert([[[library valueForKey:@"preview"] string] containsString:@"latest"]);
    search.stringValue = @"design";
    [search.delegate controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:search]];
    assert([[library valueForKey:@"rows"] count]==1);
    NSTextView *preview = [library valueForKey:@"preview"];
    assert([preview.string containsString:@"design"]);
    [library.window close];
    [library selectHistory:YES];
    assert([[library valueForKey:@"rows"] count]==2);
    [library.window close];
    assert([NSFileManager.defaultManager removeItemAtURL:dir error:nil]);
}
// Keep the transport open until the test finishes navigating. No network
// requests, global shortcuts or real user preferences in the interface suite.
@interface DelayedPacks : TranslationPacks
@property(copy) DownloadCompletion finish;
@property ModelTransfer *transfer;
@property NSArray *pair;
@property NSArray *installed;
@property NSUInteger starts;
@end
@implementation DelayedPacks
- (void)installFrom:(NSString *)source to:(NSString *)target transfer:(ModelTransfer *)transfer
         completion:(DownloadCompletion)finish {
    assert(!_finish);
    _starts++;
    _transfer = transfer;
    _transfer.totalBytes = 10 * 1024 * 1024;
    _pair = @[source,target];
    _finish = [finish copy];
}
- (BOOL)installedFrom:(NSString *)source to:(NSString *)target {
    return [_installed isEqual:@[source,target]];
}
- (NSArray *)directions {
    return _installed ? @[[_installed componentsJoinedByString:@"-"]] : @[];
}
- (void)complete:(NSString *)error {
    DownloadCompletion callback = _finish;
    _finish = nil;
    if (!error) _installed = _pair;
    callback(error);
}
@end
@interface TranslatePanel (Test)
- (NSEvent *)captureKey:(NSEvent *)event;
- (NSMenu *)directionMenu;
@end
static void click(NSControl *control) {
    assert(control && control.enabled);
    assert([control sendAction:control.action to:control.target]);
}
static NSButton *pairButton(TranslatePanel *panel, NSArray *pair) {
    NSScrollView *list = [panel valueForKey:@"scroll"];
    for (NSView *child in [list.documentView subviews]) {
        if (![child isKindOfClass:NSButton.class]) continue;
        NSButton *button = (NSButton *)child;
        if ([[button.cell representedObject] isEqual:pair]) return button;
    }
    return nil;
}
static void checkDownloads(TranslatePanel *panel, DelayedPacks *packs, NSString *theme) {
    NSPopUpButton *target = [panel valueForKey:@"target"];
    NSPopUpButton *quick = [panel valueForKey:@"quickTarget"];
    NSSegmentedControl *tabs = [panel valueForKey:@"tabs"];
    NSSwitch *toggle = [panel valueForKey:@"quickEnabled"];
    NSButton *keys = [panel valueForKey:@"quickShortcut"];
    assert(quick.numberOfItems == 82 && toggle.state && !panel.canTranslate);
    assert([keys.title isEqual:VoiceShortcut::translationDefault().title()]);
    [quick selectItemAtIndex:[quick indexOfItemWithRepresentedObject:@"it"]];
    click(quick);
    assert([target.selectedItem.representedObject isEqual:@"it"]);
    NSMenu *menu = [panel directionMenu];
    NSInteger first = [menu indexOfItemWithRepresentedObject:@[@"en",@"it"]];
    assert(first >= 0);
    click(pairButton(panel,@[@"en",@"it"]));
    assert(packs.starts == 1 && [packs.pair isEqual:(@[@"en",@"it"])]);
    assert([pairButton(panel,@[@"en",@"it"]).title isEqual:TV(@"Cancel")]);
    assert(pairButton(panel,@[@"pt",@"it"]).enabled);
    assert(target.enabled && quick.enabled && tabs.enabled && toggle.enabled);
    assert([[panel valueForKey:@"manage"] isEnabled] && ![[panel valueForKey:@"manage"] isHidden]);
    // A stale menu item must not enqueue the same pair twice.
    [menu performActionForItemAtIndex:first];
    assert(packs.starts == 1);
    [packs.transfer setValue:@(5*1024*1024) forKey:@"completed"];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while (![[[panel valueForKey:@"rowProgress"] stringValue] containsString:@"50%"] && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
    }
    assert([[[panel valueForKey:@"rowProgress"] stringValue] containsString:@"50%"]);
    assert([[[panel valueForKey:@"quickHint"] stringValue] containsString:@"50%"]);
    checkLabels(panel.quickControls);
    checkLabels(panel.window.contentView);
    snapshot(panel.quickControls, [theme stringByAppendingString:@"-quick-progress"]);
    snapshot(panel.window.contentView, [theme stringByAppendingString:@"-translation-progress"]);
    tabs.selectedSegment = 1;
    click(tabs);
    assert(![[panel valueForKey:@"rows"] count] && ![[panel valueForKey:@"cancel"] isHidden]);
    toggle.state = NSControlStateValueOff;
    click(toggle);
    assert(![[panel valueForKey:@"enabled"] state]);
    [target selectItemAtIndex:[target indexOfItemWithRepresentedObject:@"en"]];
    click(target);
    assert([quick.selectedItem.representedObject isEqual:@"en"] && tabs.selectedSegment == 0);
    assert([[[panel valueForKey:@"quickHint"] stringValue] containsString:@"EN → IT"]);
    NSMenu *other = [panel directionMenu];
    NSInteger second = [other indexOfItemWithRepresentedObject:@[@"it",@"en"]];
    NSInteger third = [other indexOfItemWithRepresentedObject:@[@"pt",@"en"]];
    assert(second >= 0 && third >= 0);
    [other performActionForItemAtIndex:second];
    [other performActionForItemAtIndex:third];
    assert(packs.starts == 1 && !packs.transfer.cancelled);
    NSMenu *queued = [panel directionMenu];
    [queued performActionForItemAtIndex:[queued indexOfItemWithRepresentedObject:@[@"pt",@"en"]]];
    [panel close];
    assert(!packs.transfer.cancelled);
    [packs complete:nil];
    assert(packs.starts == 2 && [packs.pair isEqual:(@[@"it",@"en"])] && !panel.canTranslate);
    assert([quick.itemArray.firstObject.representedObject isEqual:@"it"] && [quick itemAtIndex:1].isSeparatorItem);
    assert([quick.selectedItem.representedObject isEqual:@"en"]);
    click(pairButton(panel,@[@"it",@"en"]));
    assert(packs.transfer.cancelled);
    [packs complete:TV(@"Cancelled")];
    assert(packs.starts == 2 && [[panel valueForKey:@"cancel"] isHidden]);
    [other performActionForItemAtIndex:second];
    [packs complete:TV(@"Download unavailable")];
    assert(!panel.canTranslate && [[[panel valueForKey:@"notice"] stringValue] containsString:TV(@"Download unavailable")]);
    [quick selectItemAtIndex:[quick indexOfItemWithRepresentedObject:@"it"]];
    click(quick);
    assert(panel.canTranslate && [target.selectedItem.representedObject isEqual:@"it"]);
    checkLabels(panel.quickControls);
    snapshot(panel.quickControls, [theme stringByAppendingString:@"-quick-off"]);
    click(keys);
    assert(panel.recording && !toggle.enabled);
    [panel captureKey:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagOption timestamp:0 windowNumber:0 context:nil characters:@"b"
        charactersIgnoringModifiers:@"b" isARepeat:NO keyCode:kVK_ANSI_B]];
    assert(!panel.recording && [keys.title isEqual:[[panel valueForKey:@"shortcut"] title]]);
    assert([keys.title isEqual:(VoiceShortcut{kVK_ANSI_B, optionKey}.title())]);
    click(keys);
    [panel captureKey:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@"\e"
        charactersIgnoringModifiers:@"\e" isARepeat:NO keyCode:kVK_Escape]];
    assert(!panel.recording && toggle.enabled);
    [panel setControlsEnabled:NO];
    assert(!toggle.enabled && !keys.enabled && !quick.enabled && !target.enabled);
    [panel setControlsEnabled:YES];
    assert(toggle.enabled && keys.enabled && quick.enabled && target.enabled);
    toggle.state = NSControlStateValueOn;
    click(toggle);
    assert([[panel valueForKey:@"enabled"] state]);
    click(keys);
    [panel captureKey:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagOption|NSEventModifierFlagControl timestamp:0 windowNumber:0
        context:nil characters:@"d" charactersIgnoringModifiers:@"d" isARepeat:NO keyCode:kVK_ANSI_D]];
    assert(!panel.recording && toggle.state && [keys.title isEqual:(VoiceShortcut{kVK_ANSI_B, optionKey}.title())]);
    assert([[[panel valueForKey:@"quickHint"] stringValue] isEqual:TV(@"Shortcut in use. Try another.")]);
    click(keys);
    NSEventModifierFlags chord[] = {NSEventModifierFlagControl | NSEventModifierFlagShift, NSEventModifierFlagControl};
    for (NSEventModifierFlags flags : chord) {
        [panel captureKey:[NSEvent keyEventWithType:NSEventTypeFlagsChanged location:NSZeroPoint
            modifierFlags:flags timestamp:0 windowNumber:0 context:nil characters:@""
            charactersIgnoringModifiers:@"" isARepeat:NO keyCode:kVK_Shift]];
    }
    assert(!panel.recording && [keys.title isEqual:(VoiceShortcut{VoiceShortcut::modifiersOnly,controlKey|shiftKey}.title())]);
    checkLabels(panel.quickControls);
    snapshot(panel.quickControls, [theme stringByAppendingString:@"-quick-on"]);
}
static void checkTranslation(NSString *theme) {
    NSString *domain = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
    NSURL *base = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:domain];
    DelayedPacks *packs = [[DelayedPacks alloc] initWithManifest:@"dictation/translate.json" base:base];
    TranslatePanel *panel = [[TranslatePanel alloc] initWithPacks:packs defaults:defaults];
    panel.window.appearance = [NSAppearance appearanceNamed:theme];
    [panel refreshWithLanguages:@[@"en",@"it",@"pt",@"es"] enabled:NO];
    __block BOOL active = NO;
    panel.apply = ^BOOL(VoiceShortcut choice, BOOL enabled) {
        if (choice.conflicts(VoiceShortcut{})) return NO;
        choice.save(defaults,true);
        [defaults setBool:enabled forKey:@"TranslateEnabled"];
        active = enabled;
        return YES;
    };
    NSPopUpButton *target = [panel valueForKey:@"target"];
    assert(target.numberOfItems == 82 && [target.selectedItem.representedObject isEqual:@"en"]);
    assert([[panel valueForKey:@"rows"] count] == 3 && ![base checkResourceIsReachableAndReturnError:nil]);
    NSButton *keys = [panel valueForKey:@"shortcut"];
    assert([keys.title isEqual:VoiceShortcut::translationDefault().title()]);
    [keys sendAction:keys.action to:keys.target];
    assert(panel.recording);
    [panel captureKey:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagOption timestamp:0 windowNumber:0 context:nil characters:@"b"
        charactersIgnoringModifiers:@"b" isARepeat:NO keyCode:kVK_ANSI_B]];
    assert(!panel.recording && (VoiceShortcut::read(defaults,true) == VoiceShortcut{kVK_ANSI_B, optionKey}));
    NSButton *reset = [panel valueForKey:@"reset"];
    [reset sendAction:reset.action to:reset.target];
    NSSwitch *toggle = [panel valueForKey:@"enabled"];
    assert(!toggle.state && !active);
    toggle.state = NSControlStateValueOn;
    [toggle sendAction:toggle.action to:toggle.target];
    assert(active);
    checkLabels(panel.window.contentView);
    snapshot(panel.window.contentView, [theme stringByAppendingString:@"-translation"]);
    NSWindow *home = [[NSWindow alloc] initWithContentRect:panel.quickControls.bounds styleMask:NSWindowStyleMaskBorderless
        backing:NSBackingStoreBuffered defer:NO];
    home.appearance = panel.window.appearance;
    home.contentView = panel.quickControls;
    checkDownloads(panel,packs,theme);
    [target selectItemAtIndex:[target indexOfItemWithRepresentedObject:@"zh"]];
    [target sendAction:target.action to:target.target];
    assert([[defaults stringForKey:@"TranslateTarget"] isEqual:@"zh"] && [[panel valueForKey:@"rows"] count] == 4);
    [panel refreshWithLanguages:@[@"zh-Hans",@"zh-Hant",@"ja",@"ja-Hira",@"ja-Kana",@"ku-Sorani",@"yue"] enabled:YES];
    assert([[panel valueForKey:@"rows"] count] == 2);
    NSSegmentedControl *tabs = [panel valueForKey:@"tabs"];
    tabs.selectedSegment = 1;
    [tabs sendAction:tabs.action to:tabs.target];
    assert([[panel valueForKey:@"rows"] isEqual:(@[@[@"en",@"it"]])]);
    packs.installed = nil;
    [panel refreshWithLanguages:@[@"zh-Hans",@"ja",@"yue"] enabled:YES];
    assert(![[panel valueForKey:@"rows"] count]);
    checkLabels(panel.window.contentView);
    [panel close];
    [defaults removePersistentDomainForName:domain];
}
static void demo(VoiceOverlay *overlay, NSView *view, Meter *meter) {
    NSURL *file = [NSURL fileURLWithPath:@".build/VoiceDemo.gif"];
    CGImageDestinationRef out =
        CGImageDestinationCreateWithURL((__bridge CFURLRef)file, CFSTR("com.compuserve.gif"), 72, nil);
    assert(out);
    CGImageDestinationSetProperties(
        out,
        (__bridge CFDictionaryRef)
            @{(NSString *)kCGImagePropertyGIFDictionary : @{(NSString *)kCGImagePropertyGIFLoopCount : @0}});
    NSArray *lines = @[
        @"", @"Tomorrow morning", @"Tomorrow morning I’m taking", @"Tomorrow morning I’m taking the train",
        @"Tomorrow morning I’m taking the train to Florence.",
        @"Tomorrow morning I’m taking the train to Florence."
    ];
    for (int i = 0; i < 72; i++)
        @autoreleasepool {
            [overlay caption:lines[i / 12]];
            if (i == 63)
                [overlay processing];
            [overlay level:.002 + .06 * pow(sin(i * .23), 4)];
            [meter animate];
            NSBitmapImageRep *image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
            [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
            CGImageDestinationAddImage(
                out, image.CGImage, (__bridge CFDictionaryRef) @{
                    (NSString *)
                    kCGImagePropertyGIFDictionary : @{(NSString *)kCGImagePropertyGIFDelayTime : @.04}
                });
        }
    assert(CGImageDestinationFinalize(out));
    CFRelease(out);
}
static void checkWritingSystems() {
    assert(([macWritingSystem(@"zh", @[@"en-US", @"zh-Hans-TW"], @"HK") isEqual:@"zh-Hans"]));
    assert(([macWritingSystem(@"zh", @[@"zh-Hant-CN", @"zh-Hans"], @"CN") isEqual:@"zh-Hant"]));
    assert([macWritingSystem(@"zh", @[@"zh_TW"], @"SG") isEqual:@"zh-Hant"]);
    assert([macWritingSystem(@"zh", @[@"zh-CN"], @"TW") isEqual:@"zh-Hans"]);
    for (NSString *region in @[@"TW", @"hk", @"MO"])
        assert([macWritingSystem(@"zh", @[@"en-US"], region) isEqual:@"zh-Hant"]);
    assert([macWritingSystem(@"zh", @[], nil) isEqual:@"zh-Hans"]);
    assert([macWritingSystem(@"ja", @[@"ja-JP"], @"JP") isEqual:@"ja"]);
    assert([macWritingSystem(@"uz", @[@"uz-Cyrl-UZ"], @"UZ") isEqual:@"uz-Cyrl"]);
    assert([macWritingSystem(@"uz", @[], @"UZ") isEqual:@"uz-Latn"]);
    assert([automaticWritingSystem(@"yue", NSUserDefaults.standardUserDefaults) isEqual:@"yue"]);
}

static void checkScriptMenu(TestSetup *settings) {
    NSSegmentedControl *tabs = [settings valueForKey:@"tabs"];
    tabs.selectedSegment = 0;
    [tabs sendAction:tabs.action to:tabs.target];
    NSPopUpButton *language = [settings valueForKey:@"scriptLanguage"];
    NSPopUpButton *choice = [settings valueForKey:@"scriptChoice"];
    assert(language.numberOfItems == 3 && choice.numberOfItems == 3);
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setObject:@"ja" forKey:@"WritingSystem.zh"];
    assert([automaticWritingSystem(@"zh-Hant", defaults)
        isEqual:macWritingSystem(@"zh", NSLocale.preferredLanguages, NSLocale.currentLocale.countryCode)]);
    [choice selectItemAtIndex:2];
    [choice sendAction:choice.action to:choice.target];
    assert([automaticWritingSystem(@"zh-Hans", defaults) isEqual:@"zh-Hant"]);
    [language selectItemAtIndex:1];
    [language sendAction:language.action to:language.target];
    assert(choice.numberOfItems == 4);
    [choice selectItemAtIndex:3];
    [choice sendAction:choice.action to:choice.target];
    assert([automaticWritingSystem(@"ja", defaults) isEqual:@"ja-Kana"]);
    [choice selectItemAtIndex:0];
    [choice sendAction:choice.action to:choice.target];
    [language selectItemAtIndex:0];
    [language sendAction:language.action to:language.target];
    assert(choice.indexOfSelectedItem == 2);
    [choice selectItemAtIndex:0];
    [choice sendAction:choice.action to:choice.target];
    assert(![defaults objectForKey:@"WritingSystem.zh"] && ![defaults objectForKey:@"WritingSystem.ja"]);
}

int main() {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSUserDefaults.standardUserDefaults registerDefaults:@{
            @"AutoCopy" : @YES,
            @"Live" : @YES,
            @"HandsFree" : @YES,
            @"Insert" : @YES
        }];
        checkWritingSystems();
        checkGesture();
        checkShortcut();
        NSString *expected = [NSUserDefaults.standardUserDefaults stringForKey:@"Expected"];
        if (expected) {
            assert([NSBundle.mainBundle.preferredLocalizations.firstObject isEqual:expected]);
            printf("%s %s %s\n", expected.UTF8String, TV(@"Permissions").UTF8String,
                   languageTitle(@"it").UTF8String);
        }
        NSRect bounds = NSMakeRect(0, 0, 556, 424);
        NSWindow *window = [[NSWindow alloc] initWithContentRect:bounds
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        for (NSString *theme in @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]) {
            window.appearance = [NSAppearance appearanceNamed:theme];
            TestSetup *setup = [[TestSetup alloc] initWithFrame:bounds guide:YES];
            setup.shortcutActive = YES;
            setup.applyShortcut = ^BOOL(VoiceShortcut choice) {
              return choice.key != kVK_ANSI_C;
            };
            window.contentView = setup;
            TestSetup *settings = [[TestSetup alloc] initWithFrame:bounds guide:NO];
            settings.applyShortcut = setup.applyShortcut;
            settings.shortcutActive = YES;
            checkRecorder(settings);
            checkLibrary(theme);
            checkTranslation(theme);
            window.contentView = settings;
            snapshot(settings, [theme stringByAppendingString:@"-settings"]);
            checkScriptMenu(settings);
            snapshot(settings, [theme stringByAppendingString:@"-scripts"]);
            window.contentView = setup;
            NSPopUpButton *source = [NSPopUpButton new];
            source.enabled = NO;
            [setup updateLanguages:source canManage:YES status:TV(@"Download a language pack")];
            assert(![[setup valueForKey:@"languages"] isEnabled] && [[setup valueForKey:@"packs"] isEnabled]);
            snapshot(setup, [theme stringByAppendingString:@"-empty"]);
            [source addItemsWithTitles:@[
                languageTitle(@"auto"), languageTitle(@"en"), languageTitle(@"it"), languageTitle(@"pt"),
                languageTitle(@"es")
            ]];
            source.enabled = YES;
            [setup updateLanguages:source canManage:YES status:@""];
            assert([[setup valueForKey:@"languages"] numberOfItems] == 5);
            __block BOOL done = NO;
            setup.complete = ^{
              done = YES;
            };
            NSButton *next = [setup valueForKey:@"next"], *back = [setup valueForKey:@"back"];
            for (int page = 0; page < 3; page++) {
                snapshot(setup, [NSString stringWithFormat:@"%@-%d", theme, page]);
                assert([[setup valueForKey:@"step"] intValue] == page);
                if (page == 1) {
                    assert([setup valueForKey:@"poll"]);
                    NSButton *verify = [setup valueForKey:@"check"];
                    NSButton *access = [setup valueForKey:@"access"];
                    NSTextField *info = [setup valueForKey:@"permissionHelp"];
                    assert(verify && access.enabled);
                    [verify sendAction:verify.action to:verify.target];
                    [setup refreshAccess];
                    assert(info.stringValue.length > 0);
                    checkLabels(setup);
                    setup.permission = YES;
                    [setup refreshAccess];
                    assert(!access.enabled && [info.stringValue isEqual:TV(@"Accessibility is enabled")]);
                    snapshot(setup, [theme stringByAppendingString:@"-allowed"]);
                    setup.permission = NO;
                    [setup refreshAccess];
                    assert(access.enabled);
                    assert(![info.stringValue isEqual:TV(@"Accessibility is enabled")]);
                }
                if (page == 2) {
                    assert(![setup valueForKey:@"check"]);
                    checkRecorder(setup);
                    VoiceShortcut previous = setup.shortcut;
                    [setup apply:VoiceShortcut{kVK_ANSI_C, optionKey | controlKey}];
                    assert(setup.shortcut == previous);
                    [setup apply:VoiceShortcut{kVK_ANSI_A, 0}];
                    assert(setup.shortcut == previous);
                    checkLabels(setup);
                    auto custom = VoiceShortcut{kVK_ANSI_B, optionKey | controlKey | shiftKey};
                    [setup apply:custom];
                    assert(setup.shortcut == custom);
                    NSButton *reset = [setup valueForKey:@"reset"];
                    [reset sendAction:reset.action to:reset.target];
                    assert(setup.shortcut == previous);
                }
                [next sendAction:next.action to:next.target];
            }
            assert(done);
            [back sendAction:back.action to:back.target];
            assert([[setup valueForKey:@"step"] intValue] == 1);
            VoiceArt *art = [[VoiceArt alloc] initWithFrame:NSMakeRect(0, 0, 468, 84)];
            art.keycaps = VoiceShortcut{}.keys();
            art.keys = art.waves = YES;
            [setup addSubview:art];
            snapshot(art, [theme stringByAppendingString:@"-keys"]);
        }
        if (expected && ![expected isEqual:@"it"])
            return 0;
        VoiceOverlay *overlay = [VoiceOverlay new];
        NSPanel *panel = [overlay valueForKey:@"panel"];
        assert(!panel.canBecomeKeyWindow && !panel.canBecomeMainWindow && panel.ignoresMouseEvents);
        [overlay caption:@"Tomorrow morning I’m taking the train to Florence."];
        Meter *meter = [overlay valueForKey:@"meter"];
        NSTextField *caption = [overlay valueForKey:@"caption"];
        assert(caption.font.pointSize == 12 && caption.maximumNumberOfLines == 1);
        for (int i = 0; i < 20; i++) {
            [overlay level:.06];
            [meter animate];
        }
        snapshot(panel.contentView, @"VoicePreview");
        [overlay caption:[@"Beginning " stringByPaddingToLength:300
                                                     withString:@"hello 🌱, "
                                                startingAtIndex:0]];
        assert(caption.stringValue.length < 110 && [caption.stringValue hasPrefix:@"…"]);
        snapshot(panel.contentView, @"VoiceLong");
        __block int stops = 0, cancels = 0;
        overlay.stop = ^{ ++stops; };
        overlay.cancel = ^{ ++cancels; };
        [overlay setValue:@(NSProcessInfo.processInfo.systemUptime - 83) forKey:@"started"];
        [overlay lock];
        assert(!panel.ignoresMouseEvents && !panel.canBecomeKeyWindow);
        assert([[[overlay valueForKey:@"elapsed"] stringValue] isEqual:@"1:23"]);
        [overlay caption:@""];
        assert(![[overlay valueForKey:@"controls"] isHidden]);
        [overlay caption:@"Let’s go over the notes from the meeting."];
        snapshot(panel.contentView, @"HandsFree");
        NSButton *stop = [overlay valueForKey:@"stopButton"];
        NSButton *cancel = [overlay valueForKey:@"cancelButton"];
        assert([stop acceptsFirstMouse:nil] && [cancel acceptsFirstMouse:nil]);
        [stop performClick:nil];
        [cancel performClick:nil];
        assert(stops == 1 && cancels == 1);
        [overlay processing];
        assert(panel.ignoresMouseEvents && ![overlay valueForKey:@"clock"]);
        for (int i = 0; i < 12; i++)
            [meter animate];
        assert(meter.processing);
        snapshot(panel.contentView, @"VoiceProcessing");
        [overlay target:@"en"];
        [overlay caption:@"Please send the updated file to the team."];
        assert([[[overlay valueForKey:@"badge"] stringValue] isEqual:@"→ EN"]);
        snapshot(panel.contentView, @"VoiceTranslating");
        [overlay target:nil];
        meter.processing = NO;
        [meter reset];
        demo(overlay, panel.contentView, meter);
        puts("OK setup, language availability, progress, back, completion, caption, focus, meter");
    }
}
