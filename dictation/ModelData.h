#import <Foundation/Foundation.h>

// Both speech and translation catalogs pin compressed and expanded bytes.
BOOL matchesModelData(NSData *data, NSNumber *size, NSString *sha256);
NSString *unpackModelData(NSData *compressed, NSDictionary *part, NSString *directory, NSString *path);
