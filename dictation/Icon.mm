#import "Design.h"
#include <initializer_list>
int main(int argc, const char *argv[]) {
    if (argc != 2)
        return 2;
    for (int size : {16, 32, 128, 256, 512})
        for (int scale : {1, 2})
            @autoreleasepool {
                int n = size * scale;
                NSBitmapImageRep *bitmap =
                    [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nullptr
                                                            pixelsWide:n
                                                            pixelsHigh:n
                                                         bitsPerSample:8
                                                       samplesPerPixel:4
                                                              hasAlpha:YES
                                                              isPlanar:NO
                                                        colorSpaceName:NSCalibratedRGBColorSpace
                                                           bytesPerRow:0
                                                          bitsPerPixel:0];
                NSGraphicsContext.currentContext =
                    [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
                drawVoiceIcon(NSMakeRect(0, 0, n, n));
                NSGraphicsContext.currentContext = nil;
                NSString *file = [NSString
                    stringWithFormat:@"%s/icon_%dx%d%@.png", argv[1], size, size, scale == 2 ? @"@2x" : @""];
                if (![[bitmap representationUsingType:NSBitmapImageFileTypePNG
                                           properties:@{}] writeToFile:file atomically:YES])
                    return 1;
            }
}
