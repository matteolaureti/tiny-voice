#import "Design.h"
#import "Shortcut.h"
#import "TranslationPacks.h"

@interface TranslatePanel : NSWindowController <NSWindowDelegate>
- (instancetype)initWithPacks:(TranslationPacks *)packs defaults:(NSUserDefaults *)defaults;
- (void)refreshWithLanguages:(NSArray<NSString *> *)languages enabled:(BOOL)enabled;
- (void)cancelRecording;
- (void)cancelDownloads;
- (void)setControlsEnabled:(BOOL)enabled;
@property(readonly) VoiceSurface *quickControls;
@property(readonly) BOOL canTranslate;
@property(copy) void (^availabilityChanged)(void);
@property(copy) void (^openSettings)(void);
@property(readonly) BOOL recording;
@property(copy) BOOL (^apply)(VoiceShortcut candidate, BOOL enabled);
@property(copy) void (^invalidateCache)(void);
@property(copy) void (^manageSpeech)(void);
@end
