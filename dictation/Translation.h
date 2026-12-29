#import "TranslationPacks.h"

@interface TranslationInput : NSObject
// The model sees only the placeholders. Missing or repeated protected items
// invalidate a final result. An invalid result must never reach the clipboard.
+ (NSArray<TranslationInput *> *)chunks:(NSString *)text language:(NSString *)language rules:(NSArray *)rules;
@property(readonly) NSString *original, *separator;
@property(readonly) NSString *masked;
- (NSString *)restore:(NSString *)output final:(BOOL)final;
@end

// All model calls are serialized on the recognizer queue. Own at most one pair.
@interface VoiceTranslator : NSObject
- (instancetype)initWithPacks:(TranslationPacks *)packs;
- (NSString *)translate:(NSString *)text from:(NSString *)source to:(NSString *)target
                  rules:(NSArray *)rules job:(NSProgress *)job preview:(void (^)(NSString *draft))preview
                  error:(NSString **)error;
- (void)prepare:(NSString *)source to:(NSString *)target;
- (void)unload;
@end
