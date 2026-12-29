#import <Foundation/Foundation.h>

// Selection and mutations run on the main queue. A direction is published only
// after all five parts have been checked. The model reader can run off-main.
@interface TranslationPacks : NSObject
- (instancetype)initWithManifest:(NSString *)manifest base:(NSURL *)base;
@property(readonly) NSArray<NSString *> *languages;
@property(readonly) NSArray<NSString *> *directions;
@property(readonly) BOOL busy;
@property(readonly) NSUInteger installedBytes;
- (NSString *)sourceForSpeech:(NSString *)code;
- (BOOL)installedFrom:(NSString *)source to:(NSString *)target;
- (NSUInteger)downloadBytesFrom:(NSString *)source to:(NSString *)target;
- (void)installFrom:(NSString *)source to:(NSString *)target
           progress:(void (^)(NSUInteger step, NSUInteger total))progress
         completion:(void (^)(NSString *error))completion;
- (void)cancel;
- (BOOL)removeFrom:(NSString *)source to:(NSString *)target;
- (NSData *)verifiedPart:(NSString *)key;
@end
