#import <AppKit/AppKit.h>
@interface VoiceOverlay : NSObject
- (void)show;
- (void)level:(float)amplitude;
- (void)caption:(NSString *)text;
- (void)processing;
- (void)end:(NSString *)message;
@end
