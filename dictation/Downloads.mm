#import "Downloads.h"
#import "Strings.h"

@implementation DownloadQueue {
    DownloadStart _start;
    NSMutableArray *_items;
    NSTimer *_timer;
}
- (instancetype)initWithStart:(DownloadStart)start {
    if ((self = [super init])) {
        _start = [start copy];
        _items = [NSMutableArray array];
    }
    return self;
}
- (void)dealloc {
    [_timer invalidate];
    [_transfer cancel];
}
- (id)active { return _items.firstObject; }
- (BOOL)contains:(id)item { return [_items containsObject:item]; }
- (NSString *)percent {
    NSUInteger bytes = _transfer.receivedBytes, total = _transfer.totalBytes;
    if (_transfer.cancelled || !total || bytes >= total) return nil;
    return [NSString localizedStringWithFormat:@"%lu%%", (unsigned long)(100 * bytes / total)];
}
- (NSString *)progressText {
    if (!_transfer) return @"";
    if (_transfer.cancelled) return TV(@"Cancelling…");
    if (!_transfer.totalBytes) return TV(@"Downloading…");
    NSString *percent = self.percent;
    if (!percent) return TV(@"Verifying…");
    return [NSString localizedStringWithFormat:@"%@ · %.1f / %.1f MiB",
            percent, _transfer.receivedBytes / 1048576., _transfer.totalBytes / 1048576.];
}
- (void)enqueue:(id)item {
    if (!item || [self contains:item]) return;
    [_items addObject:item];
    if (!_transfer) [self startNext];
    else if (_changed) _changed();
}
- (void)cancel:(id)item {
    if (!item || ![self contains:item]) return;
    if ([self.active isEqual:item]) [_transfer cancel];
    else [_items removeObject:item];
    if (_changed) _changed();
}
- (void)cancelAll {
    if (_items.count > 1) [_items removeObjectsInRange:NSMakeRange(1,_items.count-1)];
    [_transfer cancel];
}
- (void)startNext {
    id item = self.active;
    if (!item) {
        if (_changed) _changed();
        return;
    }
    _transfer = [ModelTransfer new];
    if (_changed) _changed();
    // Update labels at a bounded rate, also during menu tracking. Do not
    // rebuild the list or replace its focused controls on each network packet.
    __weak DownloadQueue *weak = self;
    _timer = [NSTimer timerWithTimeInterval:.1 repeats:YES block:^(NSTimer *timer) {
        DownloadQueue *queue = weak;
        if (queue.progress) queue.progress();
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    ModelTransfer *transfer = _transfer;
    _start(item, transfer, ^(NSString *failure) {
        DownloadQueue *queue = weak;
        if (!queue || queue.transfer != transfer) return;
        [queue->_timer invalidate];
        queue->_timer = nil;
        [queue->_items removeObjectAtIndex:0];
        if (queue.finished) queue.finished(item, failure);
        queue->_transfer = nil;
        [queue startNext];
    });
}
@end

NSProgressIndicator *downloadSpinner(NSView *view, NSRect frame) {
    NSProgressIndicator *spinner = [[NSProgressIndicator alloc] initWithFrame:frame];
    spinner.style = NSProgressIndicatorStyleSpinning;
    spinner.controlSize = NSControlSizeSmall;
    spinner.indeterminate = YES;
    spinner.displayedWhenStopped = NO;
    spinner.accessibilityLabel = TV(@"Downloading…");
    [view addSubview:spinner];
    [spinner startAnimation:nil];
    return spinner;
}
