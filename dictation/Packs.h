#import <Foundation/Foundation.h>

NSString *languageTitle(NSString *code);
@interface Packs : NSObject
@property(readonly) NSArray<NSDictionary *> *all;
@property(readonly) NSString *directory;
- (instancetype)initWithManifest:(NSString *)manifest directory:(NSString *)directory;
- (NSString *)seedFromDirectory:(NSString *)resources;
- (BOOL)installed:(NSDictionary *)pack;
- (NSDictionary<NSString *, NSDictionary *> *)routes;
- (NSString *)verifiedPath:(NSDictionary *)pack;
- (NSString *)install:(NSDictionary *)pack gzip:(NSData *)data;
- (void)download:(NSDictionary *)pack completion:(void (^)(NSString *error))done;
- (BOOL)remove:(NSDictionary *)pack;
@end
