#import <Foundation/Foundation.h>

// Main queue only. Keep the dictionary and opt-in history independent.
@interface VoicePersonal : NSObject
- (instancetype)initWithDirectory:(NSURL *)directory;
@property(readonly) NSArray<NSDictionary *> *rules, *entries;
@property(readonly) NSInteger days;
@property(readonly) BOOL rulesUnavailable, historyUnavailable;
@property(copy) void (^historyChanged)(void);
- (BOOL)saveRules:(NSArray<NSDictionary *> *)rules;
- (NSString *)correct:(NSString *)text;
- (BOOL)retainDays:(NSInteger)days;
- (BOOL)remember:(NSString *)text language:(NSString *)language;
- (BOOL)remember:(NSString *)text language:(NSString *)language original:(NSString *)original source:(NSString *)source;
- (BOOL)removeEntry:(NSDictionary *)entry;
- (BOOL)purge;
@end
