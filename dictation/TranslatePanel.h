#import "Design.h"
#import "Shortcut.h"
#import "TranslationPacks.h"

@interface TranslatePanel : NSWindowController <NSWindowDelegate>
- (instancetype)initWithPacks:(TranslationPacks *)packs defaults:(NSUserDefaults *)defaults;
- (void)refreshWithLanguages:(NSArray<NSString *> *)languages enabled:(BOOL)enabled;
- (void)cancelRecording;
@property(readonly) BOOL recording;
@property(copy) BOOL (^apply)(VoiceShortcut candidate, BOOL enabled);
@property(copy) void (^invalidateCache)(void);
@property(copy) void (^manageSpeech)(void);
@end
