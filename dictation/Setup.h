#import "Design.h"
#import "Shortcut.h"

@interface VoiceSetup : VoiceSurface
@property(copy) BOOL (^applyShortcut)(VoiceShortcut candidate);
@property VoiceShortcut shortcut;
@property BOOL shortcutActive;
- (void)cancelRecording;
@property(copy) void (^complete)(void);
@property(copy) void (^translate)(void);
@property(copy) void (^manage)(void);
@property(copy) void (^library)(BOOL history);
@property(copy) void (^language)(NSInteger index);
- (instancetype)initWithFrame:(NSRect)frame guide:(BOOL)guide;
- (void)updateLanguages:(NSPopUpButton *)source canManage:(BOOL)manage status:(NSString *)status;
- (void)refreshAccess;
- (void)focus;
@end
