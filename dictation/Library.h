#import <AppKit/AppKit.h>
#import "Personal.h"

@interface VoiceLibrary : NSWindowController
- (instancetype)initWithStore:(VoicePersonal *)store;
- (void)selectHistory:(BOOL)history;
@end
