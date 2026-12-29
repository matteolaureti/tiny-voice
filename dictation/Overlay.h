#import <AppKit/AppKit.h>
@interface VoiceOverlay : NSObject
@property(copy) void (^stop)(void);
@property(copy) void (^cancel)(void);
- (void)show;
- (void)target:(NSString *)code;
- (void)lock;
- (void)level:(float)amplitude;
- (void)caption:(NSString *)text;
- (void)processing;
- (void)completeTranslation:(NSString *)text;
- (void)end:(NSString *)message;
@end
