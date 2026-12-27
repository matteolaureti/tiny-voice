// Included only in the isolated replay app. Exercise the real status menu
// without registering a shortcut or touching the production preferences.
- (void)checkStatusMenu {
    NSMenu *menu = _icon.menu;
    NSCAssert(NSApp.activationPolicy == NSApplicationActivationPolicyAccessory, @"Unexpected Dock icon");
    NSCAssert(menu && !_window.visible && !_setup, @"Expected a menu-only launch");
    [self menuNeedsUpdate:menu];
    NSCAssert(_open.enabled && _prefs.enabled && _audioFile.enabled && !_menuCopy.enabled, @"Menu state");
    NSCAssert([_open.title isEqual:TV(@"Transcribe Audio File…")] &&
              _open.action == @selector(choose:) && _audioFile.action == _open.action, @"File import missing");
    NSCAssert([menu itemWithTitle:TV(@"Quit Tiny Voice")].target == NSApp, @"Missing Quit");
    [menu performActionForItemAtIndex:[menu indexOfItem:_prefs]];
    NSCAssert(_window.visible && _setup && !_open.enabled, @"Settings did not open");
    [_window performClose:nil];
    NSCAssert(!_window.visible && !_setup && _open.enabled, @"Settings still blocking dictation");
    [menu performActionForItemAtIndex:[menu indexOfItemWithTitle:TV(@"Show Tiny Voice")]];
    NSCAssert(_window.visible && _window.contentView == _home, @"Cannot reopen Tiny Voice");
    [_settings performClick:nil];
    NSCAssert(_setup && !_sheet && _window.contentView == _setup, @"Gear must open settings directly");
    [_window performClose:nil];
    NSCAssert(NSApp.activationPolicy == NSApplicationActivationPolicyAccessory, @"Dock icon after close");
#if TV_SPARKLE
    [self menuNeedsUpdate:menu];
    NSCAssert(_automaticChecks.menu && _automaticInstalls.menu && !_automaticInstalls.enabled,
              @"Automatic installs must require automatic checks");
    NSCAssert(_checkUpdates.target == _updateController, @"Manual update route missing");
#endif
}
