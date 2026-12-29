#import <AppKit/AppKit.h>
#import "ModelData.h"

// Enqueue stable catalog entries, never row indexes. Each store has its own
// serial queue so a second direction can reuse files from the first one.
typedef void (^DownloadCompletion)(NSString *failure);
typedef void (^DownloadStart)(id item, ModelTransfer *transfer, DownloadCompletion finish);
@interface DownloadQueue<Item> : NSObject
- (instancetype)initWithStart:(DownloadStart)start;
@property(readonly) Item active;
@property(readonly) ModelTransfer *transfer;
@property(readonly) NSString *percent, *progressText;
@property(copy) void (^changed)(void);
@property(copy) void (^progress)(void);
@property(copy) void (^finished)(Item item, NSString *failure);
- (BOOL)contains:(Item)item;
- (void)enqueue:(Item)item;
- (void)cancel:(Item)item;
- (void)cancelAll;
@end

NSProgressIndicator *downloadSpinner(NSView *view, NSRect frame);
