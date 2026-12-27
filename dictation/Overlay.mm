#import "Overlay.h"
#import "Design.h"
#include <cmath>

@interface Meter : NSView
@property float input;
@property BOOL processing;
- (void)animate;
@end
@implementation Meter {
    CGFloat _bars[16], _power;
    double _phase;
}
- (void)reset {
    _phase = _power = 0;
    for (CGFloat &h : _bars)
        h = 0;
}
- (void)animate {
    BOOL reduce = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    _phase += .19;
    _power += ((_processing || reduce ? 0 : _input) - _power) * .42;
    for (int i = 0; i < 16; i++) {
        double d = i % 8;
        double wave = .6 + .22 * sin(_phase - i) + .18 * cos(i * 1.6 + _phase * .73);
        double h = 2.5 + (1 - d / 9.) * (reduce ? 11 : (4 + _power * 24) * wave);
        if (_processing)
            h = d < 3 ? 3.5 : 0;
        _bars[i] += (h - _bars[i]) * (reduce ? 1 : h > _bars[i] ? .7 : .35);
    }
    _input *= .84;
    self.needsDisplay = YES;
}
- (void)drawRect:(NSRect)dirty {
    CGFloat x = NSMidX(self.bounds), y = NSMidY(self.bounds);
    NSColor *glow = [NSColor colorWithSRGBRed:.1 green:.47 blue:1 alpha:1];
    [[[NSGradient alloc] initWithStartingColor:[glow colorWithAlphaComponent:.23 + _power * .36]
                                   endingColor:[glow colorWithAlphaComponent:0]]
        drawFromCenter:NSMakePoint(x, y)
                radius:0
              toCenter:NSMakePoint(x, y)
                radius:52
               options:0];
    CGFloat size = 28 + 6 * _power;
    drawVoiceMark(NSMakeRect(x - size / 2, y - size / 2, size, size), _power, YES);
    for (int i = 0; i < 16; i++) {
        CGFloat d = i % 8, h = _bars[i];
        if (h < 1)
            continue;
        CGFloat bx = x + (i < 8 ? -1 : 1) * (23 + 5 * d);
        [[NSColor colorWithSRGBRed:.35 + .043 * d green:.87 - .05 * d blue:1 alpha:1 - .055 * d] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(bx - 1.4, y - h / 2, 2.8, h)
                                         xRadius:1.4
                                         yRadius:1.4] fill];
    }
}
@end

@interface PassivePanel : NSPanel
@end
@implementation PassivePanel
- (BOOL)canBecomeKeyWindow {
    return NO;
}
- (BOOL)canBecomeMainWindow {
    return NO;
}
@end

@implementation VoiceOverlay {
    NSPanel *_panel;
    Meter *_meter;
    NSTextField *_caption;
    NSView *_bubble;
    NSTimer *_timer;
    NSUInteger _generation;
}
- (instancetype)init {
    if ((self = [super init])) {
        _panel = [[PassivePanel alloc]
            initWithContentRect:NSMakeRect(0, 0, 360, 92)
                      styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                        backing:NSBackingStoreBuffered
                          defer:NO];
        _panel.backgroundColor = NSColor.clearColor;
        _panel.opaque = NO;
        _panel.hasShadow = NO;
        _panel.ignoresMouseEvents = YES;
        _panel.level = NSStatusWindowLevel;
        _panel.hidesOnDeactivate = NO;
        _panel.releasedWhenClosed = NO;
        _panel.sharingType = NSWindowSharingNone;
        _panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary |
                                    NSWindowCollectionBehaviorIgnoresCycle;
        _meter = [[Meter alloc] initWithFrame:NSMakeRect(108, 4, 144, 44)];
        _caption = [NSTextField labelWithString:@""];
        _caption.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _caption.textColor = NSColor.whiteColor;
        _caption.alignment = NSTextAlignmentCenter;
        _caption.maximumNumberOfLines = 1;
        _caption.lineBreakMode = NSLineBreakByTruncatingHead;
        _bubble = [NSView new];
        [_bubble addSubview:_caption];
        for (NSView *view in @[ _meter, _bubble ]) {
            view.wantsLayer = YES;
            view.layer.backgroundColor = [NSColor colorWithSRGBRed:.07 green:.09 blue:.15 alpha:1].CGColor;
            view.layer.cornerRadius = view == _meter ? 22 : 14;
            view.layer.borderWidth = .7;
            view.layer.borderColor = [NSColor colorWithWhite:1 alpha:.20].CGColor;
            [_panel.contentView addSubview:view];
        }
    }
    return self;
}
- (void)show {
    ++_generation;
    [_timer invalidate];
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *s in NSScreen.screens)
        if (NSPointInRect(NSEvent.mouseLocation, s.frame)) {
            screen = s;
            break;
        }
    NSRect r = screen.visibleFrame;
    [_panel setFrameOrigin:NSMakePoint(NSMidX(r) - 180, NSMinY(r) + 24)];
    [_meter reset];
    _meter.processing = NO;
    _meter.input = .25;
    _bubble.hidden = YES;
    _caption.stringValue = @"";
    _panel.alphaValue = 0;
    [_panel orderFrontRegardless];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
      ctx.duration = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion ? 0 : .14;
      self->_panel.animator.alphaValue = 1;
    }];
    [_meter animate];
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)
        return;
    _timer = [NSTimer timerWithTimeInterval:1. / 30
                                     target:_meter
                                   selector:@selector(animate)
                                   userInfo:nil
                                    repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)level:(float)a {
    _meter.input = fmax(_meter.input, fmin(1, sqrtf(a * 14)));
}
- (void)caption:(NSString *)text {
    if (!text.length) {
        _bubble.hidden = YES;
        return;
    }
    // The full draft stays in the main window. AppKit truncates the leading edge.
    NSString *line = [text stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    NSUInteger count = MIN(100, line.length);
    NSRange range = [line rangeOfComposedCharacterSequencesForRange:NSMakeRange(line.length - count, count)];
    NSString *tail = [line substringWithRange:range];
    if (range.location)
        tail = [@"…" stringByAppendingString:tail];
    CGFloat width = ceil([tail sizeWithAttributes:@{NSFontAttributeName : _caption.font}].width);
    _caption.stringValue = tail;
    CGFloat w = MIN(354, width + 30);
    _bubble.frame = NSMakeRect(floor(180 - w / 2), 56, w, 30);
    _caption.frame = NSMakeRect(11, 7, w - 22, 16);
    _bubble.hidden = NO;
}
- (void)processing {
    _meter.processing = YES;
    [_meter animate];
}
- (void)end:(NSString *)message {
    NSUInteger gen = _generation;
    if (message.length)
        [self caption:message];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, message.length ? 1500 * NSEC_PER_MSEC : 0),
                   dispatch_get_main_queue(), ^{
                     if (self->_generation != gen)
                         return;
                     [self->_timer invalidate];
                     self->_timer = nil;
                     [NSAnimationContext
                         runAnimationGroup:^(NSAnimationContext *ctx) {
                           ctx.duration =
                               NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion ? 0 : .13;
                           self->_panel.animator.alphaValue = 0;
                         }
                         completionHandler:^{
                           if (self->_generation == gen) {
                               [self->_panel orderOut:nil];
                               self->_caption.stringValue = @"";
                           }
                         }];
                   });
}
@end
