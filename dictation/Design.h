#import <AppKit/AppKit.h>

NSColor *voiceInk(BOOL secondary);
NSColor *voiceBlue(void);
NSImage *voiceSymbol(NSString *name, CGFloat points);
void drawVoiceMark(NSRect rect, CGFloat energy, BOOL luminous);
void drawVoiceIcon(NSRect bounds);
@interface VoiceSurface : NSView
@property BOOL card;
@end
@interface VoiceArt : NSView
@property BOOL waves, keys;
@property(copy) NSArray<NSString *> *keycaps;
@property(copy) NSString *symbol;
@end
