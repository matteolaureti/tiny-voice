#include "Endpoint.h"
#include "DictationGesture.h"
#import "Engine.h"
#import "AudioImport.h"
#import "Insertion.h"
#if TV_REPLAY_TEST
#import "../tests/TranslationInsertion.h"
#endif
#import "Library.h"
#import "Overlay.h"
#import "Setup.h"
#import "TranslatePanel.h"
#import "Downloads.h"
#import "Translation.h"
#import "Strings.h"
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#if TV_SPARKLE
#import <Sparkle/Sparkle.h>
#endif
#include <cmath>
#include <vector>

@interface HoldButton : NSButton
@property(copy) void (^press)(BOOL);
@end
@implementation HoldButton
- (void)mouseDown:(NSEvent *)event {
    if (self.enabled)
        self.press(YES);
}
- (void)mouseUp:(NSEvent *)event {
    self.press(NO);
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}
@end

static NSTextField *label(NSView *view, NSRect r, NSString *text, CGFloat size, NSFontWeight weight) {
    NSTextField *l = [NSTextField labelWithString:text];
    l.frame = r;
    l.textColor = voiceInk(NO);
    l.font = [NSFont systemFontOfSize:size weight:weight];
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    [view addSubview:l];
    return l;
}

@interface PackList : NSView
@end
@implementation PackList
- (BOOL)isFlipped {
    return YES;
}
@end

// Only global shortcuts own an insertion target and the floating overlay.
enum InputSource : NSInteger { DictateHold = 1, DictateKeys, DictateToggle, TranslateKeys, TranslateHold, TranslateToggle };
static BOOL keyboard(NSInteger source) { return source == DictateKeys || source == TranslateKeys; }
static BOOL toggle(NSInteger source) { return source == DictateToggle || source == TranslateToggle; }
static BOOL translating(NSInteger source) {
    return source == TranslateKeys || source == TranslateHold || source == TranslateToggle;
}
static constexpr CGFloat translationInset = 124;
enum State { Loading, Ready, Recording, Tail, Processing, Importing, Replaying };
@interface Controller : NSObject <NSApplicationDelegate, NSWindowDelegate, AVCaptureAudioDataOutputSampleBufferDelegate, NSMenuDelegate>
- (void)press:(BOOL)down source:(NSInteger)source;
- (void)cancelShortcut;
- (void)releasePress;
@end
static OSStatus shortcut(EventHandlerCallRef handler, EventRef event, void *context) {
    EventHotKeyID idValue = {};
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, nullptr, sizeof(idValue),
                          nullptr, &idValue) ||
        idValue.signature != 'TbIt' || (idValue.id < 1 || idValue.id > 3))
        return eventNotHandledErr;
    if (idValue.id == 2) {
        if (GetEventKind(event) == kEventHotKeyPressed)
            [(__bridge Controller *)context cancelShortcut];
        return noErr;
    }
    [(__bridge Controller *)context press:GetEventKind(event) == kEventHotKeyPressed source:idValue.id == 3 ? TranslateKeys : DictateKeys];
    return noErr;
}

#if TV_SPARKLE
@interface Controller () <SPUStandardUserDriverDelegate>
@end
#endif

@implementation Controller {
#if TV_SPARKLE
    SPUStandardUpdaterController *_updateController;
    NSMenuItem *_checkUpdates, *_automaticChecks, *_automaticInstalls;
#endif
    NSWindow *_window, *_packWindow;
    NSPanel *_notices;
    VoicePersonal *_personal;
    VoiceLibrary *_library;
    TranslationPacks *_translations;
    VoiceTranslator *_translator;
    TranslatePanel *_translatePanel;
    NSMenuItem *_translateMenu, *_copyOriginal;
    NSSegmentedControl *_version;
    NSString *_original, *_translated, *_destination;
    NSProgress *_translationJob;
    NSUInteger _translationUpdates;
#if TV_REPLAY_TEST
    NSString *_preparedSource;
    double _preparedAt;
#endif
    NSTimer *_expiry;
    VoiceSurface *_home;
    VoiceSetup *_setup;
    NSScrollView *_scroll;
    NSView *_empty;
    VoiceArt *_hero;
    NSTextField *_hint, *_subhint;
    Packs *_packs;
    NSScrollView *_packScroll;
    NSSearchField *_search;
    NSTextField *_packStatus;
    NSButton *_audioFile, *_cancelFile, *_closePacks, *_getPacks;
    BOOL _canManage;
    NSProgress *_importProgress;
    DownloadQueue<NSDictionary *> *_speechDownloads;
    NSProgressIndicator *_speechSpinner, *_homeSpinner;
    NSButton *_speechActivity;
    NSTextField *_speechProgress;
    NSString *_speechFeedback, *_statusBeforeReload;
    BOOL _needsSpeechReload;
    NSPopUpButton *_languages;
    NSButton *_copy, *_settings;
    NSMenuItem *_open, *_prefs, *_menuCopy;
    VoiceOverlay *_overlay;
    Insertion *_insertion;
    BOOL _accepting;
    Endpoint _endpoint;
    NSUInteger _updates;
    BOOL _padded;
    HoldButton *_hold, *_translateHold;
    NSTextView *_text;
    NSTextField *_status, *_latency;
    NSStatusItem *_icon;
    VoiceBinding _binding, _translationBinding;
    DictationGesture _gesture;
    EventHotKeyRef _escape;
    NSString *_previousText, *_previousLatency;
    EventHandlerRef _handler;
    dispatch_queue_t _work, _control, _capture, _translationWork;
    BeamEngine *_engine;
    AVCaptureSession *_session;
    AVCaptureAudioDataOutput *_output;
    State _state;
    NSInteger _source;
    NSUInteger _take;
    BOOL _invalid, _keepTake;
    double _released;
    NSString *_testOutput;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [NSUserDefaults.standardUserDefaults
        registerDefaults:@{@"Live" : @YES, @"Insert" : @YES, @"AutoCopy" : @YES, @"HandsFree" : @YES, @"TranslateTarget" : @"en"}];
    _overlay = [VoiceOverlay new];
    NSMenu *bar = [NSMenu new];
    NSMenuItem *app = [bar addItemWithTitle:@"" action:nil keyEquivalent:@""];
    // Keep responder-chain shortcuts available while an accessory window is key.
    NSMenu *windowActions = [NSMenu new];
    [windowActions addItemWithTitle:TV(@"Settings…") action:@selector(settings:) keyEquivalent:@","].target = self;
    [windowActions addItemWithTitle:TV(@"Transcribe Audio File…") action:@selector(choose:) keyEquivalent:@"o"].target = self;
    [windowActions addItemWithTitle:TV(@"Close") action:@selector(performClose:) keyEquivalent:@"w"];
    [windowActions addItemWithTitle:TV(@"Hide Tiny Voice") action:@selector(hide:) keyEquivalent:@"h"];
    [windowActions addItemWithTitle:TV(@"Quit Tiny Voice") action:@selector(terminate:) keyEquivalent:@"q"];
    app.submenu = windowActions;
    NSMenuItem *edit = [bar addItemWithTitle:TV(@"Edit") action:nil keyEquivalent:@""];
    NSMenu *actions = [[NSMenu alloc] initWithTitle:TV(@"Edit")];
    [actions addItemWithTitle:TV(@"Undo") action:@selector(undo:) keyEquivalent:@"z"];
    [actions addItemWithTitle:TV(@"Redo") action:@selector(redo:) keyEquivalent:@"Z"];
    [actions addItemWithTitle:TV(@"Cut") action:@selector(cut:) keyEquivalent:@"x"];
    [actions addItemWithTitle:TV(@"Copy") action:@selector(copy:) keyEquivalent:@"c"];
    [actions addItemWithTitle:TV(@"Paste") action:@selector(paste:) keyEquivalent:@"v"];
    [actions addItemWithTitle:TV(@"Select All") action:@selector(selectAll:) keyEquivalent:@"a"];
    edit.submenu = actions;
    NSApp.mainMenu = bar;
    _window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 556, 424 + translationInset)
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                            NSWindowStyleMaskFullSizeContentView
                    backing:NSBackingStoreBuffered
                      defer:NO];
    _window.titlebarAppearsTransparent = YES;
    _window.titleVisibility = NSWindowTitleHidden;
    _window.restorable = NO;
    _window.delegate = self;
    _window.title = @"Tiny Voice";
    _window.releasedWhenClosed = NO;
    [_window center];
    _home = [[VoiceSurface alloc] initWithFrame:_window.contentView.bounds];
    _window.contentView = _home;
    NSView *v = _home;
    VoiceArt *mark = [[VoiceArt alloc] initWithFrame:NSMakeRect(26, 350 + translationInset, 34, 34)];
    [v addSubview:mark];
    label(v, NSMakeRect(68, 352 + translationInset, 106, 28), @"Tiny Voice", 21, NSFontWeightBold);
    _homeSpinner = downloadSpinner(v, NSMakeRect(177,359 + translationInset,14,14));
    [_homeSpinner stopAnimation:nil];
    _speechActivity = [NSButton buttonWithTitle:@"" target:self action:@selector(showPacks:)];
    _speechActivity.frame = NSMakeRect(174,350 + translationInset,51,32);
    _speechActivity.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium];
    _speechActivity.alignment = NSTextAlignmentRight;
    _speechActivity.bordered = NO;
    _speechActivity.contentTintColor = voiceBlue();
    _speechActivity.hidden = YES;
    [v addSubview:_speechActivity];
    _languages = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(235, 349 + translationInset, 197, 36) pullsDown:NO];
    _languages.controlSize = NSControlSizeLarge;
    [_languages setAccessibilityLabel:TV(@"Dictation language")];
    _languages.target = self;
    _languages.action = @selector(languageChanged:);
    [v addSubview:_languages];
    _audioFile = [self iconButton:@"doc.badge.plus"
                             name:TV(@"Transcribe Audio File…")
                           action:@selector(choose:)
                               at:NSMakePoint(444, 349 + translationInset)
                               in:v];
    _settings = [self iconButton:@"gearshape"
                            name:TV(@"Settings")
                          action:@selector(settings:)
                              at:NSMakePoint(490, 349 + translationInset)
                              in:v];
    VoiceSurface *card = [[VoiceSurface alloc] initWithFrame:NSMakeRect(24, 98, 508, 230)];
    card.card = YES;
    [v addSubview:card];
    _empty = [[NSView alloc] initWithFrame:NSMakeRect(4, 45, 500, 180)];
    [card addSubview:_empty];
    _hero = [[VoiceArt alloc] initWithFrame:NSMakeRect(16, 64, 468, 84)];
    _hero.waves = YES;
    [_empty addSubview:_hero];
    _hint = label(_empty, NSMakeRect(12, 30, 476, 25), @"", 17, NSFontWeightSemibold);
    _hint.alignment = NSTextAlignmentCenter;
    _subhint = label(_empty, NSMakeRect(12, 8, 476, 21), @"", 13, NSFontWeightRegular);
    _subhint.alignment = NSTextAlignmentCenter;
    _subhint.textColor = voiceInk(YES);
    _scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(12, 48, 484, 168)];
    _scroll.drawsBackground = NO;
    _scroll.hasVerticalScroller = YES;
    _scroll.autohidesScrollers = YES;
    _text = [[NSTextView alloc] initWithFrame:_scroll.contentView.bounds];
    _text.editable = NO;
    _text.selectable = YES;
    _text.drawsBackground = NO;
    _text.font = [NSFont systemFontOfSize:15];
    _text.textColor = voiceInk(NO);
    _text.textContainerInset = NSMakeSize(6, 5);
    _text.textContainer.widthTracksTextView = YES;
    _text.verticallyResizable = YES;
    _text.autoresizingMask = NSViewWidthSizable;
    [_text setAccessibilityLabel:TV(@"Transcript")];
    _scroll.documentView = _text;
    [card addSubview:_scroll];
    _status = label(card, NSMakeRect(20, 16, 352, 20), TV(@"Loading…"), 12, NSFontWeightMedium);
    _status.textColor = voiceInk(YES);
    _status.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _latency = label(card, NSMakeRect(374, 16, 72, 20), @"", 12, NSFontWeightRegular);
    _latency.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    _latency.alignment = NSTextAlignmentRight;
    _latency.textColor = voiceInk(YES);
    _latency.toolTip = TV(@"Time from release to final text");
    _copy = [self iconButton:@"doc.on.doc"
                        name:TV(@"Copy transcript")
                      action:@selector(copyText:)
                          at:NSMakePoint(458, 9)
                          in:card];
    _copy.enabled = NO;
    _version = [NSSegmentedControl segmentedControlWithLabels:@[TV(@"Translation"),TV(@"Original")]
                                               trackingMode:NSSegmentSwitchTrackingSelectOne
                                                     target:self action:@selector(showVersion:)];
    _version.frame = NSMakeRect(13,10,208,32);
    _version.accessibilityLabel = TV(@"Transcript");
    _version.hidden = YES;
    [card addSubview:_version];
    _hold = [[HoldButton alloc] initWithFrame:NSMakeRect(21, 24, 514, 54)];
    _hold.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
    _hold.image = voiceSymbol(@"mic.fill", 15);
    _hold.imagePosition = NSImageLeading;
    _hold.bezelStyle = NSBezelStylePush;
    _hold.controlSize = NSControlSizeLarge;
    _hold.bezelColor = [NSColor colorWithSRGBRed:.07 green:.34 blue:.8 alpha:1];
    __weak Controller *weak = self;
    _overlay.stop = ^{
      Controller *owner = weak;
      if (owner && owner->_state == Recording && owner->_gesture.locked())
          [owner releasePress];
    };
    _overlay.cancel = ^{
      [weak cancelShortcut];
    };
    _hold.press = ^(BOOL down) {
      [weak press:down source:DictateHold];
    };
    _hold.target = self;
    _hold.action = @selector(toggleRecording:);
    _hold.accessibilityHelp = TV(@"With the keyboard, activate once to start and again to stop.");
    [v addSubview:_hold];
    _translateHold = [[HoldButton alloc] initWithFrame:NSMakeRect(283,24,252,54)];
    _translateHold.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    _translateHold.image = voiceSymbol(@"translate",15) ?: voiceSymbol(@"globe",15);
    _translateHold.imagePosition = NSImageLeading;
    _translateHold.bezelStyle = NSBezelStylePush;
    _translateHold.controlSize = NSControlSizeLarge;
    _translateHold.title = TV(@"Hold to translate");
    _translateHold.accessibilityHelp = _hold.accessibilityHelp;
    _translateHold.target = self;
    _translateHold.action = @selector(toggleRecording:);
    _translateHold.press = ^(BOOL down) { [weak press:down source:TranslateHold]; };
    [v addSubview:_translateHold];
    _cancelFile = [NSButton buttonWithTitle:TV(@"Cancel") target:self action:@selector(cancelImport:)];
    _cancelFile.frame = _hold.frame;
    _cancelFile.controlSize = NSControlSizeLarge;
    _cancelFile.keyEquivalent = @"\e";
    _cancelFile.hidden = YES;
    [v addSubview:_cancelFile];
    _getPacks = [NSButton buttonWithTitle:TV(@"Download a language…")
                                   target:self
                                   action:@selector(showPacks:)];
    _getPacks.controlSize = NSControlSizeLarge;
    _getPacks.frame = _hold.frame;
    _getPacks.bezelColor = _hold.bezelColor;
    [v addSubview:_getPacks];
    NSURL *root = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                       inDomains:NSUserDomainMask].firstObject;
#if TV_REPLAY_TEST
    root = [NSURL fileURLWithPath:NSTemporaryDirectory()];
    root = [root URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
#endif
    NSURL *translationRoot = [root URLByAppendingPathComponent:@"TinyVoce/Translation"];
#if TV_REPLAY_TEST
    NSString *testTranslations = [NSUserDefaults.standardUserDefaults stringForKey:@"TestTranslationPacks"];
    if (testTranslations) translationRoot = [NSURL fileURLWithPath:testTranslations isDirectory:YES];
#endif
    _translations = [[TranslationPacks alloc] initWithManifest:[NSBundle.mainBundle.resourcePath
        stringByAppendingPathComponent:@"translate.json"] base:translationRoot];
    _translator = [[VoiceTranslator alloc] initWithPacks:_translations];
    _translationWork = dispatch_queue_create("local.tinyvoce.translator",
        dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    _personal = [[VoicePersonal alloc] initWithDirectory:[root URLByAppendingPathComponent:@"TinyVoce/Personal"]];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(wake:)
                                                          name:NSWorkspaceDidWakeNotification object:nil];
    _icon = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    _icon.button.image = [NSImage imageWithSystemSymbolName:@"waveform"
                                   accessibilityDescription:@"Tiny Voice"];
    _icon.button.toolTip = @"Tiny Voice";
    _icon.menu = [self statusMenu];
    _hold.toolTip = TV(@"Hold to dictate");
#if TV_REPLAY_TEST
    _testOutput = [NSUserDefaults.standardUserDefaults stringForKey:@"TestOutput"];
#endif
    if (!_testOutput) {
        _binding.onHold = ^(BOOL down) {
          [weak press:down source:DictateKeys];
        };
        _translationBinding.onHold = ^(BOOL down) {
          [weak press:down source:TranslateKeys];
        };
        EventTypeSpec keys[] = {{kEventClassKeyboard, kEventHotKeyPressed},
                                {kEventClassKeyboard, kEventHotKeyReleased}};
        if (!InstallApplicationEventHandler(shortcut, 2, keys, (__bridge void *)self, &_handler)) {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            _binding.bind(VoiceShortcut::read(defaults));
            VoiceShortcut choice = VoiceShortcut::read(defaults, true);
            if (_translations && [defaults boolForKey:@"TranslateEnabled"] && !_binding.value().conflicts(choice))
                _translationBinding.bind(choice, 3);
        }
    }
    [self setupTranslation];
    _hero.keycaps = _binding.value().keys();
    [self controls:NO];
    if (!_testOutput) {
        if (![NSUserDefaults.standardUserDefaults boolForKey:@"SetupComplete"]) {
            [self configure:YES];
            [self show:nil];
        }
    }
    auto attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0);
    _work = dispatch_queue_create("local.tinyvoce.recognizer", attr);
    _control = dispatch_queue_create("local.tinyvoce.session", attr);
    _capture = dispatch_queue_create("local.tinyvoce.capture", attr);
    NSString *resources = NSBundle.mainBundle.resourcePath;
    NSString *folder = _testOutput ? [NSUserDefaults.standardUserDefaults stringForKey:@"TestPacks"] : nil;
    _packs = [[Packs alloc] initWithManifest:[resources stringByAppendingPathComponent:@"packs.json"]
                                   directory:folder];
    [self setupSpeechDownloads];
    dispatch_async(_work, ^{
      NSString *seedError = self->_testOutput ? nil : [self->_packs seedFromDirectory:resources];
      BeamEngine *e = [[BeamEngine alloc] initWithDirectory:resources packs:self->_packs];
      dispatch_async(dispatch_get_main_queue(), ^{
        self->_engine = e;
        if (e.failure) {
            self->_status.stringValue = e.failure;
            [self updateHome];
            return;
        }
        [self refreshLanguages];
        if (seedError) {
            self->_status.stringValue = seedError;
            [self updateHome];
        }
      });
    });
}
- (NSMenu *)statusMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Tiny Voice"];
    menu.autoenablesItems = NO;
    menu.delegate = self;
    [menu addItemWithTitle:TV(@"Show Tiny Voice") action:@selector(show:) keyEquivalent:@""].target = self;
    _menuCopy = [menu addItemWithTitle:TV(@"Copy transcript") action:@selector(copyText:) keyEquivalent:@""];
    _menuCopy.target = self;
    _copyOriginal = [menu addItemWithTitle:TV(@"Copy original") action:@selector(copyOriginal:) keyEquivalent:@""];
    _copyOriginal.target = self;
    _copyOriginal.hidden = YES;
    _translateMenu = [menu addItemWithTitle:TV(@"Dictate & Translate") action:@selector(translateSettings:) keyEquivalent:@""];
    _translateMenu.target = self;
    _translateMenu.image = voiceSymbol(@"translate",14) ?: voiceSymbol(@"globe",14);
    _open = [menu addItemWithTitle:TV(@"Transcribe Audio File…") action:@selector(choose:) keyEquivalent:@"o"];
    _open.target = self;
    _open.toolTip = TV(@"Choose an audio file to turn speech into text on this Mac.");
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *dictionary = [menu addItemWithTitle:TV(@"Personal dictionary") action:@selector(library:) keyEquivalent:@""];
    dictionary.target = self;
    dictionary.image = voiceSymbol(@"character.book.closed", 14);
    NSMenuItem *history = [menu addItemWithTitle:TV(@"History") action:@selector(library:) keyEquivalent:@""];
    history.target = self;
    history.tag = 1;
    history.image = voiceSymbol(@"clock.arrow.circlepath", 14);
    _prefs = [menu addItemWithTitle:TV(@"Settings…") action:@selector(settings:) keyEquivalent:@","];
    _prefs.target = self;
    [menu addItem:NSMenuItem.separatorItem];
#if TV_SPARKLE
    _updateController = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO
                                                                     updaterDelegate:nil
                                                                  userDriverDelegate:self];
    _checkUpdates = [menu addItemWithTitle:TV(@"Check for Updates…") action:@selector(checkForUpdates:)
                             keyEquivalent:@""];
    _checkUpdates.target = _updateController;
    NSMenuItem *options = [menu addItemWithTitle:TV(@"Automatic updates") action:nil keyEquivalent:@""];
    NSMenu *updates = [[NSMenu alloc] initWithTitle:options.title];
    options.submenu = updates;
    updates.delegate = self;
    updates.autoenablesItems = NO;
    _automaticChecks = [updates addItemWithTitle:TV(@"Check for Updates Automatically")
                                          action:@selector(toggleUpdates:) keyEquivalent:@""];
    _automaticChecks.target = self;
    _automaticInstalls = [updates addItemWithTitle:TV(@"Install Updates Automatically")
                                            action:@selector(toggleInstalls:) keyEquivalent:@""];
    _automaticInstalls.target = self;
    [_updateController startUpdater];
    [menu addItem:NSMenuItem.separatorItem];
#endif
    [menu addItemWithTitle:TV(@"About Tiny Voice") action:@selector(about:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:TV(@"License and notices") action:@selector(notices:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:TV(@"Quit Tiny Voice") action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
    return menu;
}
- (void)about:(id)sender {
    [NSApp activate];
    [NSApp orderFrontStandardAboutPanel:sender];
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    _menuCopy.enabled = _state != Importing && _copy.enabled && _text.string.length > 0;
    _copyOriginal.hidden = !_original.length || _state != Ready;
    _menuCopy.title = _copyOriginal.hidden ? TV(@"Copy transcript") : TV(@"Copy translation");
    _translateMenu.state = _translationBinding.active() ? NSControlStateValueOn : NSControlStateValueOff;
    _translateMenu.title = _translationBinding.active() ?
        [NSString stringWithFormat:@"%@ → %@   %@", TV(@"Dictate & Translate"),
         languageTitle([self translationTarget]), _translationBinding.value().title()] : TV(@"Dictate & Translate");
    _translateMenu.enabled = _translations && (_state == Ready || _canManage) &&
        (!_setup || [NSUserDefaults.standardUserDefaults boolForKey:@"SetupComplete"]);
    _prefs.enabled = _setup || _settings.enabled;
#if TV_SPARKLE
    _checkUpdates.enabled = _updateController.updater.canCheckForUpdates;
    _automaticChecks.state = _updateController.updater.automaticallyChecksForUpdates
        ? NSControlStateValueOn : NSControlStateValueOff;
    SPUUpdater *updater = _updateController.updater;
    _automaticInstalls.enabled = updater.automaticallyChecksForUpdates && updater.allowsAutomaticUpdates;
    _automaticInstalls.state = _automaticInstalls.enabled && updater.automaticallyDownloadsUpdates
        ? NSControlStateValueOn : NSControlStateValueOff;
#endif
}
#if TV_SPARKLE
// An accessory app has no Dock tile. Keep background updates discoverable
// without interrupting dictation or taking focus from the destination app.
- (BOOL)supportsGentleScheduledUpdateReminders {
    return YES;
}
- (void)standardUserDriverWillHandleShowingUpdate:(BOOL)handled
                                       forUpdate:(SUAppcastItem *)update
                                           state:(SPUUserUpdateState *)state {
    if (!state.userInitiated) {
        _checkUpdates.title = TV(@"Update available…");
        _icon.button.toolTip = _checkUpdates.title;
        _checkUpdates.image = [NSImage imageWithSystemSymbolName:@"arrow.down.circle.fill"
                                       accessibilityDescription:nil];
    }
}
- (void)standardUserDriverWillFinishUpdateSession {
    _checkUpdates.title = TV(@"Check for Updates…");
    _checkUpdates.image = nil;
    _icon.button.toolTip = @"Tiny Voice";
}
- (void)toggleInstalls:(id)sender {
    SPUUpdater *updater = _updateController.updater;
    if (updater.automaticallyChecksForUpdates && updater.allowsAutomaticUpdates)
        updater.automaticallyDownloadsUpdates = !updater.automaticallyDownloadsUpdates;
}
- (void)toggleUpdates:(id)sender {
    _updateController.updater.automaticallyChecksForUpdates = !_updateController.updater.automaticallyChecksForUpdates;
}
#endif
- (void)notices:(id)sender {
    [NSApp activate];
    if (_notices) {
        [_notices makeKeyAndOrderFront:nil];
        return;
    }
    NSString *dir = NSBundle.mainBundle.resourcePath;
    NSMutableString *content = [NSMutableString string];
    for (NSString *file in
         @[ @"THIRD_PARTY.md", @"Silero-LICENSE.txt", @"Whisper-LICENSE.txt", @"Sparkle-LICENSE.txt", @"TinyTranslate-LICENSE-EXCEPTION.md", @"LICENSE" ]) {
        NSString *text = [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:file]
                                                   encoding:NSUTF8StringEncoding
                                                      error:nil];
        if (text)
            [content appendFormat:@"%@\n\n", text];
    }
    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, 600, 460)
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    _notices = panel;
    panel.releasedWhenClosed = NO;
    panel.title = TV(@"License and notices");
    NSScrollView *scroll = [NSTextView scrollableTextView];
    NSTextView *text = (NSTextView *)scroll.documentView;
    text.editable = NO;
    text.font = [NSFont systemFontOfSize:14];
    text.textContainerInset = NSMakeSize(16, 16);
    text.string = content;
    panel.contentView = scroll;
    [panel center];
    [panel makeKeyAndOrderFront:nil];
}
- (void)refreshLanguages {
    [_translatePanel refreshWithLanguages:_engine.languages enabled:_translationBinding.active()];
    NSString *preferred =
        _testOutput ? @"auto" : [NSUserDefaults.standardUserDefaults stringForKey:@"Language"];
    [_languages removeAllItems];
    if (!_engine.languages.count) {
        _state = Loading;
        [self controls:NO];
        _canManage = YES;
        _status.stringValue = TV(@"Download a language pack");
        _statusBeforeReload = nil;
        [self updateHome];
        [self reloadSpeechWhenIdle];
        return;
    }
    NSMutableArray *codes = [NSMutableArray arrayWithObject:@"auto"];
    [codes addObjectsFromArray:[_engine.languages
                                   sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                                     return
                                         [languageTitle(a) localizedCaseInsensitiveCompare:languageTitle(b)];
                                   }]];
    for (NSString *code in codes) {
        [_languages addItemWithTitle:languageTitle(code)];
        _languages.lastItem.representedObject = code;
    }
    if (preferred && [codes containsObject:preferred])
        [_languages selectItemAtIndex:[codes indexOfObject:preferred]];
    else
        [_languages selectItemAtIndex:0];
    [self languageChanged:nil];
}
#if TV_REPLAY_TEST
#include "../tests/status.inc"
#endif
- (void)languageChanged:(id)sender {
    NSString *lang = _languages.selectedItem.representedObject;
    if (sender && !_testOutput)
        [NSUserDefaults.standardUserDefaults setObject:lang forKey:@"Language"];
    _state = Loading;
    [self controls:NO];
    _status.stringValue = TV(@"Loading…");
    [self updateHome];
    dispatch_async(_work, ^{
      BOOL ok = [self->_engine prepare:lang];
      dispatch_async(dispatch_get_main_queue(), ^{
        if (!ok) {
            self->_status.stringValue = self->_engine.failure ?: TV(@"Model unavailable");
            self->_canManage = self->_languages.enabled = YES;
            self->_settings.enabled = self->_prefs.enabled = !self->_setup;
            self->_statusBeforeReload = nil;
            [self updateHome];
            [self reloadSpeechWhenIdle];
            return;
        }
        NSString *previous = self->_statusBeforeReload;
        self->_statusBeforeReload = nil;
        [self ready:previous ?: @""];
#if TV_REPLAY_TEST
        if (self->_testOutput && [NSUserDefaults.standardUserDefaults boolForKey:@"TestMenu"])
            [self checkStatusMenuThen:^{ [self runReplayTests]; }];
        else if (self->_testOutput)
            [self runReplayTests];
#endif
      });
    });
}
- (NSButton *)iconButton:(NSString *)icon
                    name:(NSString *)name
                  action:(SEL)action
                      at:(NSPoint)pt
                      in:(NSView *)view {
    NSButton *btn = [NSButton buttonWithImage:voiceSymbol(icon, 16) target:self action:action];
    btn.frame = NSMakeRect(pt.x, pt.y, 38, 36);
    btn.toolTip = name;
    btn.accessibilityLabel = name;
    btn.bordered = NO;
    btn.contentTintColor = voiceInk(NO);
    [view addSubview:btn];
    return btn;
}
- (void)toggleRecording:(id)sender {
    if (_state == Recording && _gesture.locked())
        [self releasePress];
    else
        [self press:_state != Recording source:sender == _translateHold ? TranslateToggle : DictateToggle];
}
- (void)updateHome {
    BOOL blank = _state == Importing || !_text.string.length;
    _scroll.hidden = blank;
    _empty.hidden = !blank;
    _copy.hidden = blank;
    _version.hidden = blank || _state != Ready || !_original.length;
    _status.frame = _version.hidden ? NSMakeRect(20,16,352,20) : NSMakeRect(228,16,144,20);
    _getPacks.hidden = _languages.numberOfItems > 0 || !_canManage;
    _cancelFile.hidden = _state != Importing;
    _hold.hidden = !_getPacks.hidden || !_cancelFile.hidden;
    [_translatePanel setControlsEnabled:(_canManage || _state == Ready)];
    [self updateTranslationButtons];
    _status.toolTip = _status.stringValue;
    BOOL keys = _binding.active() && _state == Ready;
    if (_hero.keys != keys) {
        _hero.keys = keys;
        _hero.needsDisplay = YES;
    }
    _hint.accessibilityLabel = nil;
    if (_state == Importing) {
        _hint.stringValue = TV(@"Transcribing…");
        _subhint.stringValue = @"";
    } else if (_state == Loading && !_canManage) {
        _hint.stringValue = TV(@"Loading…");
        _subhint.stringValue = @"";
    } else if (_state == Processing) {
        _hint.stringValue = TV(@"Translating…");
        _subhint.stringValue = keyboard(_source) ? TV(@"Esc to cancel") : @"";
    } else if (_state == Recording || _state == Replaying || _state == Tail) {
        _hint.stringValue = _state == Recording ? TV(@"Listening…") : TV(@"Transcribing…");
        _subhint.stringValue = _state == Recording
                                   ? ((toggle(_source) || _gesture.locked()) ? TV(@"Press again to stop.") : TV(@"Release to finish."))
                                   : @"";
    } else if (!_languages.numberOfItems) {
        _hint.stringValue = TV(@"Choose a language");
        _subhint.stringValue = TV(@"Download a pack to start dictating.");
    } else {
        _hint.stringValue =
            _binding.active() ? TV(@"Hold the keys to dictate") : TV(@"Hold the microphone button");
        _subhint.stringValue =
            _binding.active() ? TV(@"Release to insert the text.") : TV(@"Release to finish.");
        if (_binding.active() &&
            (![NSUserDefaults.standardUserDefaults boolForKey:@"Insert"] || ![Insertion trusted]))
            _subhint.stringValue = TV(@"Release the keys to finish.");
        _hint.accessibilityLabel = _binding.active() ? [NSString stringWithFormat:TV(@"Hold %@ to dictate."),
                                                                                  _binding.value().title()]
                                                     : _hint.stringValue;
    }
    [_setup updateLanguages:_languages canManage:_canManage status:_status.stringValue];
    if (_speechActivity.enabled != _canManage) {
        _speechActivity.enabled = _canManage;
        for (NSView *child in [_packScroll.documentView subviews]) {
            if ([child isKindOfClass:NSButton.class] && [(NSButton *)child action] == @selector(removeSpeechPack:))
                [(NSButton *)child setEnabled:_canManage];
        }
    }
}
- (void)updateTranslationButtons {
    // A background install must not move a button under a held mouse.
    BOOL available = _state == Recording && !_destination ? !_translateHold.hidden :
        (_translatePanel.canTranslate || _destination);
    _translateHold.hidden = _hold.hidden || !available;
    CGFloat width = available ? 252 : 514;
    if (_hold.frame.size.width != width) {
        [_hold setFrameSize:NSMakeSize(width,54)];
        _hold.font = [NSFont systemFontOfSize:available ? 14 : 15 weight:NSFontWeightSemibold];
    }
    BOOL recording = _state == Recording;
    BOOL translate = _destination != nil;
    _hold.enabled = _state == Ready || (recording && !translate);
    _translateHold.enabled = available && (_state == Ready || (recording && translate));
    NSString *activeTitle = nil;
    if (recording) activeTitle = toggle(_source) || _gesture.locked() ? TV(@"Stop dictation") : TV(@"Release");
    else if (_state == Tail) activeTitle = TV(@"Transcribing…");
    else if (_state == Processing) activeTitle = TV(@"Translating…");
    _hold.title = activeTitle && !translate ? activeTitle : TV(@"Hold to dictate");
    _translateHold.title = activeTitle && translate ? activeTitle : TV(@"Hold to translate");
    _hold.accessibilityLabel = _hold.title;
    _translateHold.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@", _translateHold.title,
                                        languageTitle(_destination ?: [self translationTarget])];
    _translateHold.toolTip = _translateHold.accessibilityLabel;
}
- (void)controls:(BOOL)on {
    _languages.enabled = _canManage = on;
    _open.enabled = _audioFile.enabled = on && !_setup;
    _settings.enabled = _prefs.enabled = !_setup && (on || !_languages.numberOfItems);
    [self updateHome];
}
- (void)wake:(NSNotification *)note {
    [_personal purge];
}
- (void)library:(id)sender {
    [self openLibrary:[sender tag] == 1];
}
- (void)openLibrary:(BOOL)history {
    [_setup cancelRecording];
    if (!_library) _library = [[VoiceLibrary alloc] initWithStore:_personal];
    [_library selectHistory:history];
    [NSApp activate];
    [_library showWindow:nil];
}
- (void)dropTranslationCache {
    [_expiry invalidate];
    _expiry = nil;
    dispatch_async(_translationWork, ^{ [self->_translator unload]; });
}
- (void)expireTranslationCache {
    [_expiry invalidate];
    __weak Controller *weak = self;
    _expiry = [NSTimer scheduledTimerWithTimeInterval:90 repeats:NO block:^(NSTimer *) {
        [weak dropTranslationCache];
    }];
    _expiry.tolerance = 5;
}
- (NSString *)translationTarget {
    NSString *code = [NSUserDefaults.standardUserDefaults stringForKey:@"TranslateTarget"];
    return code && [_translations.languages containsObject:code] ? code : @"en";
}
- (void)setupTranslation {
    if (!_translations) return;
    _translatePanel = [[TranslatePanel alloc] initWithPacks:_translations defaults:NSUserDefaults.standardUserDefaults];
    __weak Controller *weak = self;
    _translatePanel.apply = ^BOOL(VoiceShortcut candidate, BOOL enabled) {
        Controller *owner = weak;
        if (!owner || !owner->_handler || candidate.conflicts(owner->_binding.value())) return NO;
        if (enabled) {
            if (!owner->_translationBinding.bind(candidate,3)) return NO;
        } else {
            owner->_translationBinding.close();
            [owner dropTranslationCache];
        }
        candidate.save(NSUserDefaults.standardUserDefaults, true);
        [NSUserDefaults.standardUserDefaults setBool:enabled forKey:@"TranslateEnabled"];
        return YES;
    };
    _translatePanel.invalidateCache = ^{ [weak dropTranslationCache]; };
    _translatePanel.availabilityChanged = ^{ [weak updateTranslationButtons]; };
    _translatePanel.openSettings = ^{ [weak translateSettings:nil]; };
    _translatePanel.manageSpeech = ^{
        Controller *owner = weak;
        if (!owner || !owner->_canManage) return;
        [owner showPacks:nil];
    };
    VoiceSurface *quick = _translatePanel.quickControls;
    [quick setFrameOrigin:NSMakePoint(24,344)];
    [_home addSubview:quick positioned:NSWindowBelow relativeTo:_languages];
}
- (void)translateSettings:(id)sender {
    if (!_translations || (_state != Ready && !_canManage)) return;
    if (_setup) {
        if (![NSUserDefaults.standardUserDefaults boolForKey:@"SetupComplete"]) return;
        [self finishSetup];
    }
    [_translatePanel refreshWithLanguages:_engine.languages enabled:_translationBinding.active()];
    [NSApp activate];
    [_translatePanel showWindow:nil];
}
- (void)settings:(id)sender {
    if (!_setup && !_settings.enabled)
        return;
    if (!_setup)
        [self configure:NO];
    [self show:nil];
}
- (void)configure:(BOOL)guide {
    __weak Controller *weak = self;
    [_translatePanel cancelRecording];
    _setup = [[VoiceSetup alloc] initWithFrame:NSMakeRect(0,0,556,424) guide:guide];
    _setup.shortcut = _binding.value();
    _setup.shortcutActive = _binding.active();
    _setup.applyShortcut = ^BOOL(VoiceShortcut candidate) {
      Controller *owner = weak;
      if (!owner || !owner->_handler ||
          (owner->_translationBinding.active() && owner->_translationBinding.value().conflicts(candidate)) ||
          !owner->_binding.bind(candidate))
          return NO;
      candidate.save(NSUserDefaults.standardUserDefaults);
      owner->_hero.keycaps = candidate.keys();
      owner->_hero.needsDisplay = YES;
      if ([owner->_status.stringValue isEqual:TV(@"Shortcut unavailable")])
          owner->_status.stringValue = @"";
      return YES;
    };
    _setup.translate = ^{
      [weak translateSettings:nil];
    };
    _setup.library = ^(BOOL history) {
      [weak openLibrary:history];
    };
    _setup.manage = ^{
      [weak showPacks:nil];
    };
    _setup.language = ^(NSInteger idx) {
      Controller *owner = weak;
      if (!owner || !owner->_languages.enabled || idx < 0 || idx >= owner->_languages.numberOfItems)
          return;
      [owner->_languages selectItemAtIndex:idx];
      [owner languageChanged:owner->_languages];
    };
    _setup.complete = ^{
      [weak finishSetup];
    };
    _open.enabled = _audioFile.enabled = _prefs.enabled = NO;
    _window.contentView = _setup;
    [_window setContentSize:NSMakeSize(556,424)];
    [self updateHome];
    [_setup focus];
}
- (void)finishSetup {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"SetupComplete"];
    [_setup cancelRecording];
    _setup = nil;
    _window.contentView = _home;
    [_window setContentSize:NSMakeSize(556,424 + translationInset)];
    _settings.enabled = _prefs.enabled = _canManage || _state == Ready;
    _open.enabled = _audioFile.enabled = _state == Ready;
    [self updateHome];
    [_window recalculateKeyViewLoop];
    [_window makeFirstResponder:_hold.enabled ? _hold : _getPacks];
}
- (void)applicationDidBecomeActive:(NSNotification *)note {
    [_setup refreshAccess];
    _hero.keycaps = _binding.value().keys();
    _hero.needsDisplay = YES;
    if (_state == Ready && !_setup)
        [self updateHome];
}
- (void)showPacks:(id)sender {
    if (!_canManage) return;
    [_setup cancelRecording];
    [_translatePanel cancelRecording];
    if (_packWindow) {
        [_packWindow makeKeyAndOrderFront:nil];
        return;
    }
    _packWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 550, 480)
                                         styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
    _packWindow.delegate = self;
    _packWindow.restorable = NO;
    [_packWindow center];
    _packWindow.releasedWhenClosed = NO;
    _packWindow.title = TV(@"Language packs");
    _packWindow.contentView = [[VoiceSurface alloc] initWithFrame:_packWindow.contentView.bounds];
    NSView *v = _packWindow.contentView;
    label(v, NSMakeRect(20, 432, 510, 26), TV(@"Language packs on this Mac"), 20, NSFontWeightSemibold);
    label(v, NSMakeRect(20, 405, 510, 21), TV(@"Download only the languages you use from GitHub."), 13,
          NSFontWeightRegular);
    _search = [[NSSearchField alloc] initWithFrame:NSMakeRect(18, 362, 514, 31)];
    _search.placeholderString = TV(@"Search by language or code");
    _search.accessibilityLabel = TV(@"Search by language or code");
    _search.target = self;
    _search.action = @selector(packRows:);
    _search.sendsSearchStringImmediately = YES;
    [v addSubview:_search];
    _packScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(18, 67, 514, 282)];
    _packScroll.backgroundColor = NSColor.textBackgroundColor;
    _packScroll.hasVerticalScroller = YES;
    _packScroll.wantsLayer = YES;
    _packScroll.layer.cornerRadius = 14;
    _packScroll.layer.masksToBounds = YES;
    [v addSubview:_packScroll];
    _packStatus = label(v, NSMakeRect(20, 21, 390, 24), @"", 13, NSFontWeightRegular);
    _speechSpinner = downloadSpinner(v, NSMakeRect(21,26,16,16));
    _closePacks = [NSButton buttonWithTitle:TV(@"Done") target:self action:@selector(closePacks:)];
    _closePacks.frame = NSMakeRect(424, 15, 108, 36);
    _closePacks.keyEquivalent = @"\r";
    _closePacks.controlSize = NSControlSizeLarge;
    _closePacks.bezelColor = _hold.bezelColor;
    [v addSubview:_closePacks];
    [self packRows:nil];
    [_packWindow makeKeyAndOrderFront:nil];
    [_packWindow makeFirstResponder:_search];
}
- (void)packRows:(id)sender {
    if (!_packWindow) return;
    _speechProgress = nil;
    CGFloat width = _packScroll.contentSize.width;
    PackList *list = [[PackList alloc] initWithFrame:NSMakeRect(0, 0, width, 282)];
    CGFloat y = 0;
    NSUInteger installed = 0;
    double used = 0;
    NSMutableSet *localPacks = [NSMutableSet set];
    for (NSDictionary *pack in _packs.all)
        if (![_speechDownloads contains:pack] && [_packs installed:pack])
            [localPacks addObject:pack];
    NSArray *ordered =
        [_packs.all sortedArrayWithOptions:NSSortStable
                           usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                             auto rank = ^(NSDictionary *pack) {
                               return [localPacks containsObject:pack]         ? 0
                                      : [pack[@"name"] isEqual:@"en-es-it-pt"] ? 1
                                                                               : 2;
                             };
                             return [@(rank(a)) compare:@(rank(b))];
                           }];
    NSInteger group = -1;
    for (NSDictionary *p in ordered) {
        BOOL local = [localPacks containsObject:p];
        if (local) {
            installed++;
            used += [p[@"bytes"] doubleValue];
        }
        NSMutableOrderedSet *labels = [NSMutableOrderedSet orderedSet];
        for (NSString *code in p[@"languages"]) {
            NSString *base =
                [code componentsSeparatedByCharactersInSet:[NSCharacterSet
                                                               characterSetWithCharactersInString:@"-_"]]
                    .firstObject;
            [labels addObject:languageTitle(base)];
        }
        NSString *name = [labels.array componentsJoinedByString:@", "];
        NSString *search = [NSString stringWithFormat:@"%@ %@", name, p[@"name"]];
        if (_search.stringValue.length && ![search localizedStandardContainsString:_search.stringValue])
            continue;
        if (group != local) {
            group = local;
            if (y)
                y += 8;
            label(list, NSMakeRect(14, y + 8, width - 28, 19),
                  local ? TV(@"Installed packs") : TV(@"Available to download"), 13, NSFontWeightSemibold)
                .textColor = voiceInk(YES);
            y += 32;
        }
        BOOL downloading = [_speechDownloads.active isEqual:p];
        BOOL pending = [_speechDownloads contains:p];
        if (downloading) {
            downloadSpinner(list, NSMakeRect(16,y+19,16,16));
        } else {
            NSImageView *icon = [NSImageView imageViewWithImage:voiceSymbol(local ? @"checkmark.circle.fill"
                                                 : pending ? @"clock" : @"arrow.down.circle", 18)];
            icon.frame = NSMakeRect(12, y + 15, 24, 24);
            icon.contentTintColor = local ? NSColor.systemGreenColor : voiceInk(YES);
            [icon setAccessibilityElement:NO];
            [list addSubview:icon];
        }
        NSTextField *title =
            label(list, NSMakeRect(44, y + 7, width - 188, 21), name, 14, NSFontWeightMedium);
        title.toolTip = name;
        NSString *state = local ? TV(@"Installed") : downloading ? TV(@"Downloading…") : pending ? TV(@"Queued") : TV(@"Available");
        NSString *subtitle = [NSString
            localizedStringWithFormat:@"%@  ·  %.1f MiB  ·  %@", state,
                                      [p[local ? @"bytes" : @"download"] doubleValue] / 1048576., p[@"name"]];
        NSTextField *detail = label(list, NSMakeRect(44, y + 29, width - 188, 18), subtitle, 12, NSFontWeightRegular);
        detail.textColor = voiceInk(YES);
        if (downloading) _speechProgress = detail;
        NSButton *btn = [NSButton buttonWithTitle:local ? TV(@"Remove") : pending ? TV(@"Cancel") : TV(@"Download")
                                           target:self
                                           action:@selector(togglePack:)];
        btn.controlSize = NSControlSizeLarge;
        btn.tag = [_packs.all indexOfObjectIdenticalTo:p];
        btn.frame = NSMakeRect(width - 140, y + 10, 130, 34);
        btn.toolTip = name;
        btn.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@ · %@", btn.title, name, state];
        btn.enabled = local ? _canManage : !(downloading && _speechDownloads.transfer.cancelled);
        if (local) btn.action = @selector(removeSpeechPack:);
        else if (pending) btn.action = @selector(cancelSpeechPack:);
        [list addSubview:btn];
        y += 56;
    }
    if (!y)
        label(list, NSMakeRect(12, 15, 420, 22), TV(@"No matching languages"), 14, NSFontWeightRegular);
    [list setFrameSize:NSMakeSize(width, MAX(282, y))];
    CGFloat offset = sender ? 0 : _packScroll.contentView.bounds.origin.y;
    _packScroll.documentView = list;
    [_packScroll.contentView scrollToPoint:NSMakePoint(0, offset)];
    [_packScroll reflectScrolledClipView:_packScroll.contentView];
    if (_speechDownloads.active) {
        [_speechSpinner startAnimation:nil];
        _packStatus.frame = NSMakeRect(45,21,366,24);
        [self updateSpeechProgress];
    } else {
        [_speechSpinner stopAnimation:nil];
        _packStatus.frame = NSMakeRect(20,21,390,24);
        _packStatus.stringValue = _speechFeedback ?:
            [NSString localizedStringWithFormat:TV(@"%lu of %lu packs  ·  %.1f MiB on this Mac"), installed,
                                                _packs.all.count, used / 1048576.];
        _packStatus.toolTip = _packStatus.stringValue;
    }
}
- (void)setupSpeechDownloads {
    __weak Controller *weak = self;
    Packs *packs = _packs;
    _speechDownloads = [[DownloadQueue alloc] initWithStart:^(NSDictionary *pack, ModelTransfer *transfer, DownloadCompletion finish) {
        [packs download:pack transfer:transfer completion:finish];
    }];
    _speechDownloads.changed = ^{
        [weak packRows:nil];
        [weak updateSpeechProgress];
    };
    _speechDownloads.progress = ^{ [weak updateSpeechProgress]; };
    _speechDownloads.finished = ^(NSDictionary *pack, NSString *error) {
        Controller *owner = weak;
        if (!owner) return;
        owner->_speechFeedback = error ? [NSString stringWithFormat:@"%@ · %@", pack[@"name"], error] : nil;
        if (!error) {
            owner->_needsSpeechReload = YES;
            [owner reloadSpeechWhenIdle];
        }
    };
}
- (void)updateSpeechProgress {
    if (!_speechDownloads.active) {
        _speechActivity.hidden = YES;
        [_homeSpinner stopAnimation:nil];
        return;
    }
    if (_speechActivity.hidden) {
        _speechActivity.hidden = NO;
        [_homeSpinner startAnimation:nil];
    }
    NSString *progress = _speechDownloads.progressText;
    NSString *detail = [NSString stringWithFormat:@"%@ · %@", _speechDownloads.active[@"name"], progress];
    _speechActivity.title = _speechDownloads.percent ?: @"…";
    _speechActivity.accessibilityLabel = _speechActivity.toolTip =
        [NSString stringWithFormat:@"%@ · %@", TV(@"Language packs"), detail];
    if (!_packWindow) return;
    _speechProgress.stringValue = progress;
    _packStatus.stringValue = detail;
    _packStatus.toolTip = _packStatus.stringValue;
}
- (void)reloadSpeechWhenIdle {
    // Publishing a new language must never interrupt a take, file import,
    // microphone prompt or language change. ready: retries at the next idle point.
    if (!_needsSpeechReload || !_canManage) return;
    _needsSpeechReload = NO;
    _statusBeforeReload = _state == Ready ? _status.stringValue : nil;
    _state = Loading;
    [self controls:NO];
    dispatch_async(_work, ^{
        [self->_engine reload];
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshLanguages]; });
    });
}
- (void)removeSpeechPack:(NSButton *)sender {
    if (!_canManage) return;
    NSDictionary *pack = _packs.all[sender.tag];
    NSAlert *confirm = [NSAlert new];
    confirm.messageText = TV(@"Remove this pack from your Mac?");
    confirm.informativeText =
        [NSString stringWithFormat:TV(@"%@. You can download these languages again."), sender.toolTip];
    [confirm addButtonWithTitle:TV(@"Cancel")];
    [confirm addButtonWithTitle:TV(@"Remove pack")].hasDestructiveAction = YES;
    [confirm beginSheetModalForWindow:_packWindow completionHandler:^(NSModalResponse result) {
        if (result != NSAlertSecondButtonReturn || !self->_canManage) return;
        if ([self->_packs remove:pack]) {
            self->_speechFeedback = nil;
            self->_needsSpeechReload = YES;
            [self reloadSpeechWhenIdle];
            [self packRows:nil];
        } else self->_packStatus.stringValue = TV(@"Could not remove the pack. Try again.");
    }];
}
- (void)togglePack:(NSButton *)sender {
    NSDictionary *pack = _packs.all[sender.tag];
    if ([_packs installed:pack]) return;
    _speechFeedback = nil;
    [_speechDownloads enqueue:pack];
}
- (void)cancelSpeechPack:(NSButton *)sender { [_speechDownloads cancel:_packs.all[sender.tag]]; }
- (void)closePacks:(id)sender { [_packWindow performClose:nil]; }
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
    return NO;
}
- (void)windowDidResignKey:(NSNotification *)note {
    if (note.object == _window) {
        [_setup cancelRecording];
        [_translatePanel cancelRecording];
    }
}
- (void)windowWillClose:(NSNotification *)note {
    if (note.object == _packWindow) {
        _packWindow = nil;
        _packScroll = nil;
        _closePacks = nil;
        _packStatus = _speechProgress = nil;
        _speechSpinner = nil;
        _search = nil;
        [_setup focus];
        return;
    }
    if (note.object != _window) return;
    if (_state == Importing)
        [self cancelImport:nil];
    [_setup cancelRecording];
    [_translatePanel cancelRecording];
    // Closing settings must not leave the global shortcut disabled.
    if (_setup && [NSUserDefaults.standardUserDefaults boolForKey:@"SetupComplete"])
        [self finishSetup];
    if (_state == Recording && !keyboard(_source))
        [self releasePress];
}
- (void)show:(id)sender {
    [NSApp activate];
    [_window makeKeyAndOrderFront:nil];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
    [self show:nil];
    return YES;
}
- (void)ready:(NSString *)status {
    if (_translationJob) {
        [self resetShortcut];
        _translationJob = nil;
        _destination = nil;
        _engine.identified = nil;
        [self expireTranslationCache];
    }
    _state = Ready;
    _source = 0;
    [self controls:YES];
    _status.stringValue =
        !status.length && !_binding.active() && !_testOutput ? TV(@"Shortcut unavailable") : status;
    _icon.button.title = @"";
    [self updateHome];
    [self reloadSpeechWhenIdle];
}
- (void)showVersion:(id)sender {
    if (!_original.length || _state != Ready) return;
    _text.string = _version.selectedSegment == 1 ? _original : _translated;
    [_text scrollRangeToVisible:NSMakeRange(0,0)];
}
- (void)copyOriginal:(id)sender {
    if (_state == Ready && _original.length) {
        _status.stringValue = [Insertion copyTranscript:_original] ? TV(@"Copied") : TV(@"Copy failed. Try again.");
        _status.toolTip = _status.stringValue;
    }
}
- (void)copyText:(id)sender {
    if (!_text.string.length || !_copy.enabled)
        return;
    NSString *value = sender == _menuCopy && _translated.length ? _translated : _text.string;
    _status.stringValue = [Insertion copyTranscript:value] ? TV(@"Copied") : TV(@"Copy failed. Try again.");
    _status.toolTip = _status.stringValue;
}
- (void)setupPreview {
    NSUInteger token = _take;
    _updates = 0;
    _padded = NO;
    _latency.stringValue = @"";
    _copy.enabled = NO;
    _text.string = @"";
    [self updateHome];
    _engine.preview = nil;
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"Live"])
        return;
    __weak Controller *weak = self;
    _engine.preview = ^(NSString *draft) {
      dispatch_async(dispatch_get_main_queue(), ^{
        Controller *owner = weak;
        if (!owner || token != owner->_take || (owner->_state != Recording && owner->_state != Replaying))
            return;
        ++owner->_updates;
        BOOL visibilityChanged = (owner->_text.string.length == 0) != (draft.length == 0);
        owner->_text.string = draft;
        if (visibilityChanged) [owner updateHome];
        [owner->_text scrollRangeToVisible:NSMakeRange(draft.length, 0)];
        if (keyboard(owner->_source) || owner->_testOutput)
            [owner->_overlay caption:draft];
      });
    };
}
- (void)press:(BOOL)down source:(NSInteger)source {
    if (keyboard(source) && _source == source && _state == Recording) {
        switch (_gesture.edge(down, clockSeconds())) {
        case DictationGesture::Wait: {
            NSUInteger token = _take;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(DictationGesture::gapLimit * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
              if (token == self->_take && self->_state == Recording && self->_gesture.waiting())
                  [self releasePress];
            });
            break;
        }
        case DictationGesture::Lock:
            [_overlay lock];
            [self updateHome];
            break;
        case DictationGesture::Finish:
            [self releasePress];
            break;
        case DictationGesture::Ignore:
            break;
        }
        return;
    }
    if (down && _state == Recording && (source == DictateHold || source == TranslateHold) &&
        (toggle(_source) || _gesture.locked())) {
        [self releasePress];
        return;
    }
    if (!down) {
        if (_state == Recording && _source == source)
            [self releasePress];
        return;
    }
    // The current modifier shortcut may be the prefix of a new shortcut.
    // Carbon consumes the current regular hot key before the recorder sees it.
    if (keyboard(source)) {
        VoiceShortcut active = source == TranslateKeys ? _translationBinding.value() : _binding.value();
        if (_translatePanel.recording) {
            if (active.key != VoiceShortcut::modifiersOnly) [_translatePanel cancelRecording];
            return;
        }
        if (_setup && active.key != VoiceShortcut::modifiersOnly) [_setup cancelRecording];
    }
    if (_setup && !_window.visible)
        [self show:nil];
    if (_state != Ready || _setup || _packWindow.attachedSheet || _translatePanel.window.attachedSheet)
        return;
    [_translatePanel cancelRecording];
    if (translating(source)) {
        if (source == TranslateKeys && !_translationBinding.active()) return;
        if (![self preferredSourceForTarget:[self translationTarget]]) {
            [self translateSettings:nil];
            return;
        }
    }
    auto auth = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (auth != AVAuthorizationStatusAuthorized) {
        [self show:nil];
        if (auth == AVAuthorizationStatusNotDetermined) {
            _state = Loading;
            [self controls:NO];
            _status.stringValue = TV(@"Allow microphone access to dictate");
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio
                                     completionHandler:^(BOOL ok) {
                                       dispatch_async(dispatch_get_main_queue(), ^{
                                         [self ready:ok ? TV(@"Microphone allowed. Press again to dictate.")
                                                        : TV(@"Microphone off. Check Privacy & Security.")];
                                       });
                                     }];
        } else
            _status.stringValue = TV(@"Allow Tiny Voice in Privacy & Security → Microphone");
        return;
    }
    if (keyboard(source)) {
        _gesture.begin(clockSeconds(), [NSUserDefaults.standardUserDefaults boolForKey:@"HandsFree"]);
        _previousText = [_text.string copy];
        _previousLatency = [_latency.stringValue copy];
        // Escape is reserved only for the lifetime of a keyboard dictation.
        if (RegisterEventHotKey(kVK_Escape, 0, {'TbIt', 2}, GetApplicationEventTarget(),
                                kEventHotKeyExclusive, &_escape) != noErr)
            _escape = nullptr;
    }
    _source = source;
    if (translating(source)) [self beginTranslation:[self translationTarget]];
    _keepTake = _personal.days > 0;
    _state = Recording;
    ++_take;
    NSUInteger token = _take;
    _settings.enabled = _prefs.enabled = _open.enabled = _audioFile.enabled = _languages.enabled = _canManage = NO;
    [self setupPreview];
    if (keyboard(source)) {
        [_overlay show];
        if (_destination) [_overlay target:_destination];
    }
    _status.stringValue = TV(@"Starting…");
    _icon.button.title = @" REC";
    NSString *language = _destination ? @"auto" : _languages.selectedItem.representedObject;
    dispatch_async(_work, ^{
      self->_invalid = ![self->_engine begin:language];
    });
    dispatch_async(_control, ^{
      if (!self->_session) {
          AVCaptureSession *session = [AVCaptureSession new];
          AVCaptureDevice *dev = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
          AVCaptureDeviceInput *input =
              dev ? [AVCaptureDeviceInput deviceInputWithDevice:dev error:nil] : nil;
          AVCaptureAudioDataOutput *output = [AVCaptureAudioDataOutput new];
          if (input && [session canAddInput:input]) {
              [session addInput:input];
              if ([session canAddOutput:output]) {
                  [session addOutput:output];
                  output.audioSettings = @{
                      AVFormatIDKey : @(kAudioFormatLinearPCM),
                      AVSampleRateKey : @16000,
                      AVNumberOfChannelsKey : @1,
                      AVLinearPCMBitDepthKey : @32,
                      AVLinearPCMIsFloatKey : @YES,
                      AVLinearPCMIsBigEndianKey : @NO,
                      AVLinearPCMIsNonInterleaved : @NO
                  };
                  self->_session = session;
                  self->_output = output;
              }
          }
      }
      dispatch_sync(self->_capture, ^{
        self->_endpoint = Endpoint{};
        self->_accepting = YES;
      });
      [self->_output setSampleBufferDelegate:self queue:self->_capture];
      [self->_session startRunning];
      BOOL ok = self->_session.isRunning;
      dispatch_async(dispatch_get_main_queue(), ^{
        if (token != self->_take || self->_state != Recording)
            return;
        if (ok)
            self->_status.stringValue = TV(@"Listening…");
        else
            [self releasePress];
      });
    });
    // Start capture before waiting on a potentially busy external AX app.
    if (keyboard(source) && [NSUserDefaults.standardUserDefaults boolForKey:@"Insert"] && [Insertion trusted])
        _insertion = [Insertion capture];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      if (token == self->_take && self->_state == Recording)
          [self releasePress];
    });
}
- (void)captureOutput:(AVCaptureOutput *)output
    didOutputSampleBuffer:(CMSampleBufferRef)sample
           fromConnection:(AVCaptureConnection *)connection {
    if (!_accepting)
        return;
    auto fmt = CMAudioFormatDescriptionGetStreamBasicDescription(CMSampleBufferGetFormatDescription(sample));
    CMBlockBufferRef block = CMSampleBufferGetDataBuffer(sample);
    size_t n = block ? CMBlockBufferGetDataLength(block) : 0;
    if (!fmt || fmt->mFormatID != kAudioFormatLinearPCM || !(fmt->mFormatFlags & kAudioFormatFlagIsFloat) ||
        fmt->mSampleRate != 16000 || fmt->mChannelsPerFrame != 1 || fmt->mBitsPerChannel != 32 ||
        n != CMSampleBufferGetNumSamples(sample) * sizeof(float)) {
        dispatch_async(_work, ^{
          self->_invalid = YES;
        });
        return;
    }
    if (!n)
        return;
    NSMutableData *data = [NSMutableData dataWithLength:n];
    if (CMBlockBufferCopyDataBytes(block, 0, n, data.mutableBytes) != noErr) {
        dispatch_async(_work, ^{
          self->_invalid = YES;
        });
        return;
    }
    const float *pcm = (const float *)data.bytes;
    _endpoint.push(pcm, n / sizeof(float));
    double energy = 0;
    for (size_t i = 0; i < n / sizeof(float); i++)
        energy += pcm[i] * pcm[i];
    float amplitude = sqrt(energy / (n / sizeof(float)));
    dispatch_async(dispatch_get_main_queue(), ^{
      if (keyboard(self->_source) && self->_state == Recording)
          [self->_overlay level:amplitude];
    });
    dispatch_async(_work, ^{
      @autoreleasepool {
          if (!self->_invalid)
              [self->_engine feed:(const float *)data.bytes count:n / sizeof(float)];
      }
    });
}
- (void)resetShortcut {
    if (_escape)
        UnregisterEventHotKey(_escape);
    _escape = nullptr;
    _gesture.reset();
    _previousText = _previousLatency = nil;
}
- (void)cancelShortcut {
    if (_translationJob && (_state == Processing || _state == Tail)) {
        [_translationJob cancel];
        _insertion = nil;
        [_overlay end:nil];
        return;
    }
    if (_state != Recording || !keyboard(_source))
        return;
    _state = Tail;
    ++_take; // Invalidate queued previews, startup callbacks and tap deadlines.
    _insertion = nil;
    _text.string = _previousText ?: @"";
    _latency.stringValue = _previousLatency ?: @"";
    _copy.enabled = _text.string.length > 0;
    [self resetShortcut];
    [_overlay end:nil];
    _icon.button.title = @"";
    [self updateHome];
    // Drain in capture order. Cancellation never invokes finish, paste or copy.
    dispatch_async(_control, ^{
      [self->_output setSampleBufferDelegate:nil queue:NULL];
      dispatch_sync(self->_capture, ^{
        self->_accepting = NO;
      });
      [self->_session stopRunning];
      dispatch_async(self->_work, ^{
        [self->_engine cancel];
        dispatch_async(dispatch_get_main_queue(), ^{
          [self ready:@""];
        });
      });
    });
}
- (void)releasePress {
    if (_state != Recording)
        return;
    _released = clockSeconds();
    if (_translationJob)
        _gesture.reset(); // Keep Escape available until translation is delivered.
    else
        [self resetShortcut];
    _state = Tail;
    _status.stringValue = TV(@"Transcribing…");
    [self updateHome];
    if (keyboard(_source))
        [_overlay processing];
    dispatch_async(_work, ^{
      [self->_engine stopPreview];
    });
    dispatch_async(_capture, ^{
      BOOL early = self->_accepting && self->_endpoint.quiet();
      if (early)
          self->_accepting = NO;
      double wait = early ? 0 : fmax(0, self->_released + audioTail - clockSeconds());
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), self->_control, ^{
        if (!early)
            [self->_session stopRunning];
        [self->_output setSampleBufferDelegate:nil queue:NULL];
        dispatch_async(self->_capture, ^{
          self->_accepting = NO;
          if (early)
              dispatch_async(self->_work, ^{
                [self->_engine padTail];
              });
          [self finishAt:clockSeconds() replay:NO];
        });
        if (early)
            [self->_session stopRunning];
      });
    });
}
- (NSString *)preferredSourceForTarget:(NSString *)target {
    NSString *last = [_engine.languages containsObject:_engine.selected] ?
        [_translations sourceForSpeech:_engine.selected] : nil;
    if ([_translations installedFrom:last to:target]) return last;
    for (NSString *preferred in NSLocale.preferredLanguages) {
        NSString *code = [NSLocale localeWithLocaleIdentifier:preferred].languageCode;
        if (![_translations installedFrom:code to:target]) continue;
        for (NSString *language in _engine.languages)
            if ([[_translations sourceForSpeech:language] isEqual:code]) return code;
    }
    for (NSString *language in _engine.languages) {
        NSString *source = [_translations sourceForSpeech:language];
        if ([_translations installedFrom:source to:target]) return source;
    }
    return nil;
}
- (void)beginTranslation:(NSString *)target {
    _destination = [target copy];
    _translationJob = [NSProgress discreteProgressWithTotalUnitCount:1];
    _translationUpdates = 0;
    [_expiry invalidate];
    // Warm one likely pair. As soon as TinyLID resolves the spoken language,
    // start preparing the actual direction while the speaker is still talking.
    NSString *guess = [self preferredSourceForTarget:target];
    NSProgress *job = _translationJob;
    if (guess) [self prepareTranslationFrom:guess to:target job:job];
    __weak Controller *weak = self;
    _engine.identified = ^(NSString *language) {
        dispatch_async(dispatch_get_main_queue(), ^{
            Controller *owner = weak;
            if (!owner || owner->_translationJob != job || job.cancelled) return;
            NSString *source = [owner->_translations sourceForSpeech:language];
            if (![source isEqual:guess] && [owner->_translations installedFrom:source to:target])
                [owner prepareTranslationFrom:source to:target job:job];
        });
    };
}
- (void)prepareTranslationFrom:(NSString *)source to:(NSString *)target job:(NSProgress *)job {
    dispatch_async(_translationWork, ^{
        @autoreleasepool {
            if (job.cancelled) return;
            [self->_translator prepare:source to:target];
#if TV_REPLAY_TEST
            double ready = clockSeconds();
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_translationJob == job) {
                    self->_preparedSource = source;
                    self->_preparedAt = ready;
                }
            });
#endif
        }
    });
}
- (void)finishAt:(double)end replay:(BOOL)replay {
    dispatch_async(_work, ^{
        NSString *raw = [self->_engine finish];
        BOOL bad = self->_invalid || self->_engine.failure || !self->_engine.samples;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *text = bad ? @"" : [self->_personal correct:raw];
            NSString *error = bad ? (self->_engine.failure ?: TV(@"Audio unavailable")) :
                              text.length ? nil : TV(@"No speech detected");
            if (!error && self->_destination)
                [self translateFinal:text end:end replay:replay];
            else
                [self deliver:text original:nil issue:error end:end replay:replay];
        });
    });
}
- (void)translateFinal:(NSString *)text end:(double)end replay:(BOOL)replay {
    NSString *source = [_translations sourceForSpeech:_engine.selected];
    NSString *target = _destination;
    NSProgress *job = _translationJob;
    if (job.cancelled || [source isEqual:target]) {
        [self deliver:text original:nil issue:nil end:end replay:replay];
        return;
    }
    if (![_translations installedFrom:source to:target]) {
        NSString *message = source ? [NSString stringWithFormat:TV(@"Download %@ → %@ in Tiny Voice"),
            source.uppercaseString,target.uppercaseString] : TV(@"Translation unavailable for this language");
        [self deliver:text original:nil issue:message end:end replay:replay];
        return;
    }
    _state = Processing;
    _status.stringValue = TV(@"Translating…");
    if (keyboard(_source) || _testOutput) [_overlay caption:_status.stringValue];
    [self updateHome];
    NSArray *rules = _personal.rules;
    BOOL live = [NSUserDefaults.standardUserDefaults boolForKey:@"Live"];
    void (^preview)(NSString *) = ^(NSString *draft) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self->_translationJob != job || job.cancelled || self->_state != Processing) return;
            self->_translationUpdates++;
            BOOL visibilityChanged = (self->_text.string.length == 0) != (draft.length == 0);
            self->_text.string = draft;
            [self->_text scrollRangeToVisible:NSMakeRange(draft.length,0)];
            if (keyboard(self->_source) || self->_testOutput) [self->_overlay caption:draft];
            if (visibilityChanged) [self updateHome];
        });
    };
    if (!live) preview = nil;
    dispatch_async(_translationWork, ^{
        @autoreleasepool {
            NSString *failure = nil;
            NSString *result = [self->_translator translate:text from:source to:target rules:rules
                                                       job:job preview:preview error:&failure];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_translationJob != job) return;
                NSString *issue = result.length ? nil : (failure ?: TV(@"Check the original in Tiny Voice"));
                [self deliver:result.length ? result : text original:result.length ? text : nil
                        issue:issue end:end replay:replay];
            });
        }
    });
}
- (void)deliver:(NSString *)text original:(NSString *)original issue:(NSString *)issue
            end:(double)end replay:(BOOL)replay {
    dispatch_block_t deliver = ^{
        if (self->_translationJob.cancelled) {
            self->_insertion = nil;
            self->_text.string = self->_previousText ?: @"";
            self->_latency.stringValue = self->_previousLatency ?: @"";
            self->_copy.enabled = self->_text.string.length > 0;
            [self ready:@""];
            return;
        }
        self->_original = original;
        self->_translated = original ? text : nil;
        self->_version.selectedSegment = 0;
        self->_text.string = text;
        self->_copy.enabled = text.length > 0;
        double done = clockSeconds();
        double elapsed = 1000 * (done - self->_released);
        self->_latency.stringValue = [NSString stringWithFormat:@"%.0f ms", elapsed];
        NSString *error = issue;
        NSString *source = self->_engine.selected ?: @"auto";
        NSString *language = original ? self->_destination : source;
        BOOL copied = NO;
        if (!replay && !error) {
            BOOL autoCopy = [NSUserDefaults.standardUserDefaults boolForKey:@"AutoCopy"];
            NSNumber *revision = autoCopy ? [Insertion copyTranscript:text] : nil;
            copied = revision != nil;
            if (keyboard(self->_source) && self->_insertion)
                error = [self->_insertion insert:text copiedRevision:revision];
            if (self->_keepTake && ![self->_personal remember:text language:language original:original source:source] && !error)
                error = TV(@"Could not update local data.");
            if (autoCopy && !copied) error = TV(@"Copy failed. Try again.");
            else if (copied && error)
                error = [error stringByAppendingString:[@" · " stringByAppendingString:TV(@"Copied")]];
        }
        self->_insertion = nil;
        if (keyboard(self->_source) || self->_testOutput) {
            if (original && !error && [NSUserDefaults.standardUserDefaults boolForKey:@"Live"])
                [self->_overlay completeTranslation:text];
            else
                [self->_overlay end:error];
        }
        NSString *lang = original ? [NSString stringWithFormat:@"%@ → %@",
            [self->_translations sourceForSpeech:source].uppercaseString, language.uppercaseString] : languageTitle(source);
        if (copied) lang = [lang stringByAppendingString:[@" · " stringByAppendingString:TV(@"Copied")]];
        [self ready:error ?: lang];
#if TV_REPLAY_TEST
        if (self->_testOutput) {
            if ([NSUserDefaults.standardUserDefaults stringForKey:@"TestAudio"]) {
                NSCAssert([text containsString:@"TestCity"], @"Final correction missing");
                NSCAssert(!self->_personal.entries.count, @"Replay added to history");
                NSCAssert([self->_personal retainDays:0] && [self->_personal saveRules:@[]], @"Test cleanup");
            }
            if (original) {
                NSCAssert(!self->_version.hidden, @"Translation controls missing");
                self->_version.selectedSegment = 1;
                [self showVersion:nil];
                NSCAssert([self->_text.string isEqual:original], @"Could not recover original");
                self->_version.selectedSegment = 0;
                [self showVersion:nil];
                NSCAssert([self->_text.string isEqual:text], @"Could not recover translation");
            }
            NSDictionary *summary = @{
                @"ok" : @(!issue && text.length > 0),
                @"key_ms" : @(elapsed),
                @"after_ms" : @((done - end) * 1000),
                @"language" : source,
                @"languages" : self->_engine.languages,
                @"partials" : @(self->_updates),
                @"translated" : @(original.length > 0),
                @"translation_partials" : @(self->_translationUpdates),
                @"prepared_before_release" : @(self->_preparedAt < self->_released &&
                    [self->_preparedSource isEqual:[self->_translations sourceForSpeech:source]]),
                @"output_language" : language,
                @"early" : @(self->_padded)
            };
            [[NSJSONSerialization dataWithJSONObject:summary options:0
                                               error:nil] writeToFile:self->_testOutput atomically:YES];
            [NSApp terminate:nil];
        }
#endif
    };
    if (!replay && !issue && text.length && self->_insertion)
        [self->_insertion whenReady:deliver];
    else
        deliver();
}
- (void)choose:(id)sender {
    if (!_open.enabled || _setup || _state != Ready)
        return;
    [self show:nil];
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.title = TV(@"Transcribe Audio File…");
    panel.message = TV(@"Choose an audio file to turn speech into text on this Mac.");
    panel.prompt = TV(@"Transcribe");
    panel.allowedContentTypes = audioFileTypes();
    panel.allowsMultipleSelection = NO;
    panel.canChooseDirectories = NO;
    NSString *previous = _status.stringValue;
    _state = Loading;
    [self controls:NO];
    [panel beginSheetModalForWindow:_window
                  completionHandler:^(NSModalResponse result) {
                    if (result == NSModalResponseOK && panel.URL)
                        [self transcribeFile:panel.URL using:nil];
                    else
                        [self ready:previous];
                  }];
}
- (void)cancelImport:(id)sender {
    [_importProgress cancel];
    _cancelFile.enabled = NO;
}
- (void)transcribeFile:(NSURL *)url using:(NSURL *)program {
    _state = Importing;
    ++_take;
    NSProgress *job = [NSProgress discreteProgressWithTotalUnitCount:100];
    _importProgress = job;
    _cancelFile.enabled = YES;
    _latency.stringValue = @"";
    _status.stringValue = url.lastPathComponent;
    [self controls:NO];
    NSString *language = _languages.selectedItem.representedObject;
    dispatch_async(_work, ^{
      BeamEngine *engine = self->_engine;
      engine.preview = nil;
      BOOL started = [engine begin:language];
      __block double last = 0;
      AudioConsumer feed = ^BOOL(const float *pcm, size_t count, double fraction) {
        if (job.cancelled)
            return NO;
        [engine feed:pcm count:count];
        if (fraction >= 0 && clockSeconds() - last >= .15) {
            last = clockSeconds();
            int percent = (int)(100 * fraction);
            dispatch_async(dispatch_get_main_queue(), ^{
              if (self->_importProgress == job && !job.cancelled)
                  self->_status.stringValue = [NSString stringWithFormat:@"%d%% · %@", percent, url.lastPathComponent];
            });
        }
        return !engine.failure && !job.cancelled;
      };
      BOOL read = started && (program ? readAudioWithFFmpeg(program, url, job, feed) : readAudioFile(url, feed));
      NSString *text = nil;
      if (read && !job.cancelled)
          text = [engine finish];
      else
          [engine cancel];
      NSString *failure = engine.failure;
      NSString *selected = engine.selected;
      dispatch_async(dispatch_get_main_queue(), ^{
        self->_importProgress = nil;
#if TV_REPLAY_TEST
        if (self->_testOutput) {
            NSCAssert(read && !failure && text.length && [selected isEqual:@"en"], @"Audio import failed");
            NSCAssert([self->_personal retainDays:1], @"Isolated history");
            NSArray *rules = @[@{@"from":@"London", @"to":@"TestCity"}];
            NSCAssert([self->_personal saveRules:rules], @"Isolated dictionary");
        }
#endif
        if (job.cancelled) {
            [self ready:@""];
        } else if (failure) {
            [self ready:failure];
        } else if (!read) {
            NSURL *fallback = program ? nil : localFFmpeg();
            if (!fallback || !self->_window.visible) {
                [self ready:TV(@"Cannot read this audio file.")];
                return;
            }
            NSAlert *alert = [NSAlert new];
            alert.messageText = TV(@"Try opening this file with FFmpeg?");
            alert.informativeText = [NSString
                stringWithFormat:TV(@"macOS could not read the audio. Use the local copy of FFmpeg at %@?"),
                                 fallback.path];
            [alert addButtonWithTitle:TV(@"Transcribe")];
            [alert addButtonWithTitle:TV(@"Cancel")];
            [alert beginSheetModalForWindow:self->_window completionHandler:^(NSModalResponse response) {
              if (response == NSAlertFirstButtonReturn)
                  [self transcribeFile:url using:fallback];
              else
                  [self ready:@""];
            }];
        } else if (!text.length) {
            [self ready:TV(@"No speech detected")];
        } else {
            // File imports stay in the window. Never paste into another app.
            self->_translated = self->_original = nil;
            self->_text.string = [self->_personal correct:text];
            [self->_text scrollRangeToVisible:NSMakeRange(0, 0)];
            self->_copy.enabled = YES;
            [self ready:[NSString stringWithFormat:@"%@ · %@", languageTitle(selected ?: language),
                                                   url.lastPathComponent]];
#if TV_REPLAY_TEST
            if (self->_testOutput) {
                NSCAssert([self->_text.string containsString:@"TestCity"], @"Import correction missing");
                NSCAssert(!self->_personal.entries.count, @"Import added to history");
                NSString *sample = [NSUserDefaults.standardUserDefaults stringForKey:@"TestWav"];
                if (sample) [self replay:[NSURL fileURLWithPath:sample]];
            }
#endif
        }
      });
    });
}
#if TV_REPLAY_TEST
- (void)replay:(NSURL *)url {
    NSString *target = [NSUserDefaults.standardUserDefaults stringForKey:@"TestTranslate"];
    if (target.length) [self beginTranslation:target];
    _state = Replaying;
    [self controls:NO];
    ++_take;
    if (_testOutput) {
        [_overlay show];
        if (_destination) [_overlay target:_destination];
    }
    _status.stringValue = TV(@"Transcribing…");
    [self setupPreview];
    NSString *language = _languages.selectedItem.representedObject;
    dispatch_async(_control, ^{
      AVAudioFile *file = [[AVAudioFile alloc] initForReading:url error:nil];
      if (!file || file.processingFormat.channelCount != 1 || file.processingFormat.sampleRate != 16000 ||
          file.length < 3200 || file.length > 16000 * 300) {
          dispatch_async(dispatch_get_main_queue(), ^{
            [self ready:TV(@"Audio unavailable")];
          });
          return;
      }
      dispatch_sync(self->_work, ^{
        self->_invalid = ![self->_engine begin:language];
      });
      double start = clockSeconds();
      Endpoint endpoint;
      AVAudioFramePosition cut = file.length - Endpoint::tail;
      BOOL released = NO;
      while (file.framePosition < file.length)
          @autoreleasepool {
              if (!released && file.framePosition == cut) {
                  self->_released = clockSeconds();
                  released = YES;
                  if (self->_testOutput)
                      dispatch_async(dispatch_get_main_queue(), ^{
                        [self->_overlay processing];
                      });
                  BOOL early = endpoint.quiet();
                  dispatch_async(self->_work, ^{
                    [self->_engine stopPreview];
                    if (early) {
                        self->_padded = YES;
                        [self->_engine padTail];
                    }
                  });
                  if (early)
                      break;
              }
              AVAudioFrameCount k = MIN(640, (released ? file.length : cut) - file.framePosition);
              AVAudioPCMBuffer *buf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat
                                                                    frameCapacity:k];
              if (![file readIntoBuffer:buf error:nil] || !buf.frameLength) {
                  dispatch_async(self->_work, ^{
                    self->_invalid = YES;
                  });
                  break;
              }
              double due = start + file.framePosition / 16000.;
              [NSThread sleepForTimeInterval:fmax(0., due - clockSeconds())];
              endpoint.push(buf.floatChannelData[0], buf.frameLength);
              if (self->_testOutput) {
                  double level = 0;
                  for (unsigned j = 0; j < buf.frameLength; j++)
                      level += pow(buf.floatChannelData[0][j], 2);
                  float amplitude = sqrt(level / buf.frameLength);
                  dispatch_async(dispatch_get_main_queue(), ^{
                    [self->_overlay level:amplitude];
                  });
              }
              dispatch_async(self->_work, ^{
                @autoreleasepool {
                    [self->_engine feed:buf.floatChannelData[0] count:buf.frameLength];
                }
              });
          }
      if (!released)
          self->_released = clockSeconds();
      [self finishAt:clockSeconds() replay:YES];
    });
}
#endif
- (void)applicationWillTerminate:(NSNotification *)notification {
    [_importProgress cancel];
    [self resetShortcut];
    [_expiry invalidate];
    [_translatePanel cancelDownloads];
    [_speechDownloads cancelAll];
    [_translationJob cancel];
    _translationBinding.close();
    _binding.close();
    if (_handler)
        RemoveEventHandler(_handler);
}
@end
int main() {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        Controller *controller = [Controller new];
        app.delegate = controller;
        [app run];
        (void)controller;
    }
}
