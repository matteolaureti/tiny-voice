#import "Design.h"
#include <cmath>

static NSColor *rgb(int code) {
    return [NSColor colorWithSRGBRed:((code >> 16) & 255) / 255.
                               green:((code >> 8) & 255) / 255.
                                blue:(code & 255) / 255.
                               alpha:1];
}
static NSColor *adaptive(int light, int dark) {
    return [NSColor colorWithName:nil
                  dynamicProvider:^NSColor *(NSAppearance *appearance) {
                    return rgb([[appearance bestMatchFromAppearancesWithNames:@[
                        NSAppearanceNameAqua, NSAppearanceNameDarkAqua
                    ]] isEqual:NSAppearanceNameDarkAqua]
                                   ? dark
                                   : light);
                  }];
}
NSColor *voiceInk(BOOL secondary) {
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast)
        return NSColor.labelColor;
    return secondary ? adaptive(0x505e74, 0xb7c4d9) : adaptive(0x0f1b34, 0xf4f8ff);
}
NSColor *voiceBlue() { return adaptive(0x1759c8, 0x86c8ff); }
NSImage *voiceSymbol(NSString *name, CGFloat points) {
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration
                                         configurationWithPointSize:points
                                                             weight:NSFontWeightMedium]];
}
static void facet(NSPoint a, NSPoint b, NSPoint c, int start, int end, CGFloat angle) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:a];
    [path lineToPoint:b];
    [path lineToPoint:c];
    [path closePath];
    [[[NSGradient alloc] initWithStartingColor:rgb(start) endingColor:rgb(end)] drawInBezierPath:path
                                                                                           angle:angle];
}
void drawVoiceMark(NSRect rect, CGFloat energy, BOOL luminous) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:rect.origin.x yBy:rect.origin.y];
    [t scaleXBy:rect.size.width / 100. yBy:rect.size.height / 100.];
    [t concat];
    // Two folded ribbons share the vertex of a V. The crease opens with speech.
    NSPoint vertex = {45, 6}, left = {2, 76 + energy * 7}, fold = {35 - energy * 3, 67},
            center = {45, 43 - energy * 4};
    NSPoint tip = {98, 94 + energy * 5}, wing = {56, 74}, edge = {71 + energy * 5, 35};
    facet(left, vertex, center, luminous ? 0x25aaff : 0x1464ec, 0x6050fa, -65);
    facet(left, center, fold, luminous ? 0xf1ffff : 0x39e3ff, 0x249bff, -62);
    facet(wing, vertex, edge, 0x5442f4, 0x158fff, 80);
    facet(wing, edge, tip, 0x0693fb, luminous ? 0xe2ffff : 0x2aebff, 62);
    facet(wing, center, vertex, 0x1349d6, 0x2d20a7, -85);
    facet(wing, center, tip, luminous ? 0x67eaff : 0x2084fb, luminous ? 0xffffff : 0x27dbfb, 58);
    [NSGraphicsContext restoreGraphicsState];
}
void drawVoiceIcon(NSRect b) {
    [NSGraphicsContext saveGraphicsState];
    CGFloat s = b.size.width;
    NSRect tile = NSInsetRect(b, s * .09375, s * .09375);
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:tile xRadius:s * .188 yRadius:s * .188];
    NSShadow *shadow = [NSShadow new];
    shadow.shadowColor = [NSColor colorWithWhite:0 alpha:.28];
    shadow.shadowOffset = NSMakeSize(0, -s * .014);
    shadow.shadowBlurRadius = s * .023;
    [shadow set];
    [rgb(0x101944) setFill];
    [p fill];
    [NSGraphicsContext restoreGraphicsState];
    [NSGraphicsContext saveGraphicsState];
    [p addClip];
    [[[NSGradient alloc] initWithColors:@[ rgb(0x20218f), rgb(0x0c1846), rgb(0x144788) ]] drawInRect:tile
                                                                                               angle:72];
    [[[NSGradient alloc] initWithStartingColor:[rgb(0x058fff) colorWithAlphaComponent:.56]
                                   endingColor:[rgb(0x058fff) colorWithAlphaComponent:0]]
                    drawInRect:tile
        relativeCenterPosition:NSMakePoint(.87, .86)];
    p.lineWidth = .014 * s;
    [[NSColor colorWithWhite:1 alpha:.22] setStroke];
    [p stroke];
    drawVoiceMark(NSMakeRect(s * .179, s * .163, s * .642, s * .642), 0, YES);
    [NSGraphicsContext restoreGraphicsState];
}
@implementation VoiceSurface
- (void)drawRect:(NSRect)dirty {
    if (self.card) {
        [adaptive(0xffffff, 0x242a36) setFill];
        NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, .5, .5)
                                                          xRadius:19
                                                          yRadius:19];
        [p fill];
        [[voiceInk(NO) colorWithAlphaComponent:.085] setStroke];
        [p stroke];
    } else {
        [[[NSGradient alloc] initWithColors:@[
            adaptive(0xf5f7fb, 0x141820), adaptive(0xf5f7fb, 0x141820), adaptive(0xe4f0ff, 0x16263d)
        ]] drawInRect:self.bounds angle:90];
    }
}
@end
@implementation VoiceArt
- (void)drawRect:(NSRect)dirty {
    CGFloat x = NSMidX(self.bounds), y = NSMidY(self.bounds), side = MIN(x, y) * 2;
    if (self.waves) {
        // Fine contour lines follow the same envelope on each side of the mark.
        for (int i = 0; i < 17; i++) {
            NSBezierPath *line = [NSBezierPath bezierPath];
            for (int j = 0; j <= x * 2; j += 2) {
                double a = (j - x) / x;
                CGFloat h = sin(8 * a + .11 * i) * (.61 + cos(4 * a) * .28) + .046 * (i - 8);
                NSPoint pt = NSMakePoint(j, y + y * (1 - a * a) * h);
                if (j)
                    [line lineToPoint:pt];
                else
                    [line moveToPoint:pt];
            }
            line.lineWidth = .85;
            [[[NSColor colorWithSRGBRed:.1 + i * .012 green:.7 - .025 * i blue:1
                                  alpha:1] colorWithAlphaComponent:.19] setStroke];
            [line stroke];
        }
        side *= .79;
    }
    NSRect rect = NSMakeRect(x - side / 2, y - side / 2, side, side);
    if (_keys) {
        NSArray *keys = _keycaps;
        NSDictionary *style = @{
            NSFontAttributeName : [NSFont systemFontOfSize:20 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName : voiceInk(NO)
        };
        for (NSInteger i = 0; i < keys.count; i++) {
            NSRect key = NSMakeRect(x - 23 + (i - (keys.count - 1) / 2.) * 54, y - 20, 46, 42);
            NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:key xRadius:10 yRadius:10];
            [NSGraphicsContext saveGraphicsState];
            NSShadow *shadow = [NSShadow new];
            shadow.shadowOffset = NSMakeSize(0, -3);
            shadow.shadowBlurRadius = 1;
            shadow.shadowColor = adaptive(0xbdcee4, 0x101827);
            [shadow set];
            [adaptive(0xf8fbff, 0x303e55) setFill];
            [path fill];
            [NSGraphicsContext restoreGraphicsState];
            [[voiceInk(NO) colorWithAlphaComponent:.15] setStroke];
            [path stroke];
            NSSize size = [keys[i] sizeWithAttributes:style];
            [keys[i] drawAtPoint:NSMakePoint(NSMidX(key) - size.width / 2, NSMidY(key) - size.height / 2)
                  withAttributes:style];
        }
    } else if (_symbol) {
        [[voiceBlue() colorWithAlphaComponent:.10] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:rect] fill];
        NSImage *img = voiceSymbol(_symbol, side * .44);
        [NSGraphicsContext saveGraphicsState];
        NSRect target =
            NSMakeRect(x - img.size.width / 2, y - img.size.height / 2, img.size.width, img.size.height);
        NSImage *tinted = [img copy];
        [tinted setTemplate:NO];
        [tinted lockFocus];
        [voiceBlue() setFill];
        NSRectFillUsingOperation(NSMakeRect(0, 0, img.size.width, img.size.height),
                                 NSCompositingOperationSourceAtop);
        [tinted unlockFocus];
        [tinted drawInRect:target];
        [NSGraphicsContext restoreGraphicsState];
    } else
        drawVoiceMark(rect, 0, NO);
}
@end
