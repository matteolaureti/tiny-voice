#import <Foundation/Foundation.h>

// Both speech and translation catalogs pin compressed and expanded bytes.
BOOL matchesModelData(NSData *data, NSNumber *size, NSString *sha256);
NSString *unpackModelData(NSData *compressed, NSDictionary *part, NSString *directory, NSString *path);

// One install may span several files. The main thread owns the counters and
// current task. The URL session verifies and expands each part off-main.
@interface ModelTransfer : NSObject
@property NSUInteger totalBytes;
@property(readonly) NSUInteger receivedBytes;
@property(atomic, readonly) BOOL cancelled;
- (void)cancel;
- (void)fetchURL:(NSURL *)url part:(NSDictionary *)part directory:(NSString *)directory
            path:(NSString *)path completion:(void (^)(NSString *failure))done;
@end
