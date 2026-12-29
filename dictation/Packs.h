#import <Foundation/Foundation.h>

// Only these packs offer multiple writing systems for the same spoken language.
NSArray<NSString *> *writingSystems(NSString *language);
NSString *macWritingSystem(NSString *language, NSArray<NSString *> *preferred, NSString *region);
NSString *automaticWritingSystem(NSString *code, NSUserDefaults *defaults);
NSString *writingSystemTitle(NSString *code);
NSString *languageTitle(NSString *code);
@class ModelTransfer;
@interface Packs : NSObject
@property(readonly) NSArray<NSDictionary *> *all;
@property(readonly) NSString *directory;
- (instancetype)initWithManifest:(NSString *)manifest directory:(NSString *)directory;
- (NSString *)seedFromDirectory:(NSString *)resources;
- (BOOL)installed:(NSDictionary *)pack;
- (NSDictionary<NSString *, NSDictionary *> *)routes;
- (NSString *)verifiedPath:(NSDictionary *)pack;
- (NSString *)install:(NSDictionary *)pack gzip:(NSData *)data;
- (void)download:(NSDictionary *)pack transfer:(ModelTransfer *)transfer completion:(void (^)(NSString *error))done;
- (BOOL)remove:(NSDictionary *)pack;
@end
