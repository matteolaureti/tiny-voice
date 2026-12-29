// Included only in the isolated replay app. Exercise the real status menu
// without registering a shortcut or touching the production preferences.
- (void)checkStatusMenuThen:(void (^)(void))resume {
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

    NSCAssert(_translateMenu.enabled && !_translationBinding.active(), @"Translation must be opt-in");
    [menu performActionForItemAtIndex:[menu indexOfItem:_translateMenu]];
    NSCAssert(_translatePanel.window.visible && !_setup && _copyOriginal.hidden, @"Translation menu");
    [_translatePanel.window performClose:nil];
    for (NSString *title in @[TV(@"Personal dictionary"), TV(@"History")]) {
        [menu performActionForItemAtIndex:[menu indexOfItemWithTitle:title]];
        NSCAssert(_library.window.visible && [_library.window.title isEqual:title], @"Library menu route");
        [_library.window performClose:nil];
    }
    NSCAssert(!_personal.days && !_personal.entries.count, @"History must be opt-in");
    // Exercise the controller without opening the microphone or posting real keys.
    NSCAssert([NSUserDefaults.standardUserDefaults boolForKey:@"HandsFree"], @"Default should allow double taps");
    NSInteger clipboard = NSPasteboard.generalPasteboard.changeCount;
    _previousText = @"Before";
    _text.string = @"Unfinished draft";
    _source = 4;
    _destination = @"it";
    _translationJob = [NSProgress discreteProgressWithTotalUnitCount:1];
    _state = Recording;
    ++_take;
    [_overlay show];
    _gesture.begin(clockSeconds(), true);
    [self press:NO source:2];
    NSCAssert(!_gesture.waiting() && _state == Recording, @"Wrong shortcut stopped translation");
    [self press:NO source:4];
    NSCAssert(_gesture.waiting(), @"Short tap should arm the shortcut");
    EventRef down = nullptr;
    EventHotKeyID translationID = {'TbIt',3};
    NSCAssert(CreateEvent(nullptr, kEventClassKeyboard, kEventHotKeyPressed, GetCurrentEventTime(),
                          kEventAttributeNone, &down) == noErr, @"Cannot create translation event");
    SetEventParameter(down,kEventParamDirectObject,typeEventHotKeyID,sizeof(translationID),&translationID);
    NSCAssert(shortcut(nullptr,down,(__bridge void *)self)==noErr, @"Translation shortcut missing");
    ReleaseEvent(down);
    [self press:NO source:4];
    NSCAssert(_gesture.locked() && _state == Recording, @"Second release must not stop recording");
    NSCAssert(![[_overlay valueForKey:@"panel"] ignoresMouseEvents], @"Missing floating controls");
    EventRef escape = nullptr;
    EventHotKeyID hotID = {'TbIt', 2};
    OSStatus created = CreateEvent(nullptr, kEventClassKeyboard, kEventHotKeyPressed, GetCurrentEventTime(),
                                   kEventAttributeNone, &escape);
    NSCAssert(created == noErr, @"Could not create Escape event");
    SetEventParameter(escape, kEventParamDirectObject, typeEventHotKeyID, sizeof(hotID), &hotID);
    shortcut(nullptr, escape, (__bridge void *)self);
    ReleaseEvent(escape);
    NSCAssert(_state == Tail && !_gesture.locked(), @"Escape did not stop the gesture");
    // Run after the cancellation has crossed the control and engine queues.
    // The main queue must be free to deliver the final completion.
    dispatch_async(_control, ^{
      dispatch_async(self->_work, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
          NSCAssert(self->_state == Ready && [self->_text.string isEqual:@"Before"], @"Discard failed");
          NSCAssert(NSPasteboard.generalPasteboard.changeCount == clipboard, @"Discard changed the clipboard");
          NSCAssert([[self->_overlay valueForKey:@"panel"] ignoresMouseEvents], @"Overlay retained clicks");
          [self checkTranslationDelivery];
          self->_text.string = @"";
          self->_copy.enabled = NO;
          resume();
        });
      });
    });
}
- (void)checkTranslationDelivery {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSDictionary *old = [defaults volatileDomainForName:NSArgumentDomain];
    NSMutableDictionary *test = [old mutableCopy];
    test[@"AutoCopy"] = @NO;
    [defaults setVolatileDomain:test forName:NSArgumentDomain];
    NSCAssert(![defaults boolForKey:@"AutoCopy"], @"Unexpected clipboard setting");
    NSInteger clipboard = NSPasteboard.generalPasteboard.changeCount;
    NSString *output = _testOutput;
    _testOutput = nil;
    _released = clockSeconds();
    _source = 4;
    _destination = @"it";
    _translationJob = [NSProgress discreteProgressWithTotalUnitCount:1];
    _state = Processing;
    TranslationInsertion *target = [TranslationInsertion new];
    _insertion = target;
    [self deliver:@"Buongiorno" original:@"Good morning" issue:nil end:_released replay:NO];
    [self menuNeedsUpdate:_icon.menu];
    NSCAssert([target.inserted isEqual:@"Buongiorno"] && !_copyOriginal.hidden && !_version.hidden,
              @"Only the translation should be delivered");
    _previousText = _text.string;
    _source = 4;
    _destination = @"it";
    _translationJob = [NSProgress discreteProgressWithTotalUnitCount:1];
    _state = Processing;
    target = [TranslationInsertion new];
    _insertion = target;
    [self cancelShortcut];
    [self deliver:@"Ignored" original:@"Discard" issue:nil end:_released replay:NO];
    NSCAssert(!target.inserted && [_text.string isEqual:@"Buongiorno"] && _state == Ready, @"Late cancellation");
    _source = 4;
    _destination = @"it";
    _translationJob = [NSProgress discreteProgressWithTotalUnitCount:1];
    _state = Processing;
    _insertion = target;
    [self deliver:@"Keep source" original:nil issue:@"Missing pack" end:_released replay:NO];
    NSCAssert(!target.inserted && [_text.string isEqual:@"Keep source"] && _version.hidden, @"Unsafe fallback");
    NSCAssert(clipboard==NSPasteboard.generalPasteboard.changeCount && !_personal.entries.count, @"Unexpected write");
    [defaults setVolatileDomain:old forName:NSArgumentDomain];
    _testOutput = output;
}
- (void)runReplayTests {
    NSString *input = [NSUserDefaults.standardUserDefaults stringForKey:@"TestAudio"];
    NSString *sample = [NSUserDefaults.standardUserDefaults stringForKey:@"TestWav"];
    if (input)
        [self transcribeFile:[NSURL fileURLWithPath:input] using:nil];
    else if (sample)
        [self replay:[NSURL fileURLWithPath:sample]];
}
