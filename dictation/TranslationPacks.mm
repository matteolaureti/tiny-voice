#import "TranslationPacks.h"
#import "ModelData.h"
#import "Strings.h"
#include <sys/stat.h>

static NSString *direction(NSString *source, NSString *target) {
    return [NSString stringWithFormat:@"%@-%@", source, target];
}
static NSArray *parts(NSString *source, NSString *target) {
    return @[@"core", source, [source stringByAppendingString:@"_in"],
             target, [target stringByAppendingString:@"_out"]];
}

@implementation TranslationPacks {
    NSString *_revision, *_directory, *_index;
    NSDictionary *_catalog;
    ModelTransfer *_transfer;
}
- (instancetype)initWithManifest:(NSString *)manifest base:(NSURL *)base {
    if ((self = [super init])) {
        NSData *data = [NSData dataWithContentsOfFile:manifest];
        NSDictionary *catalog = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        _revision = catalog[@"revision"];
        _languages = catalog[@"languages"];
        _catalog = catalog[@"parts"];
        if (!_languages.count || !_catalog[@"core"] || _revision.length != 40 || !base.isFileURL)
            return nil;
        _directory = [base URLByAppendingPathComponent:_revision].path;
        _index = [_directory stringByAppendingPathComponent:@"directions.plist"];
        NSMutableOrderedSet *pairs = [NSMutableOrderedSet orderedSet];
        for (id pair in [NSArray arrayWithContentsOfFile:_index]) {
            if (![pair isKindOfClass:NSString.class]) continue;
            NSArray *codes = [pair componentsSeparatedByString:@"-"];
            if (codes.count == 2 && [self valid:codes[0] target:codes[1]]) [pairs addObject:pair];
        }
        _directions = pairs.array;
    }
    return self;
}
- (NSString *)sourceForSpeech:(NSString *)code {
    // The upstream ku pack is Kurmanji. Cantonese has its own yue pack.
    if (!code.length || [code isEqual:@"ku-Sorani"]) return nil;
    NSString *base = [code componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@"-_"]].firstObject;
    return [_languages containsObject:base] ? base : nil;
}
- (BOOL)valid:(NSString *)source target:(NSString *)target {
    return source && target && ![source isEqual:target] &&
        [_languages containsObject:source] && [_languages containsObject:target];
}
- (NSString *)path:(NSString *)key {
    return [_directory stringByAppendingPathComponent:[key stringByAppendingString:@".ttpack"]];
}
- (BOOL)present:(NSString *)key {
    struct stat st;
    return _catalog[key] && !lstat([self path:key].fileSystemRepresentation, &st) &&
        S_ISREG(st.st_mode) && st.st_size == [_catalog[key][@"bytes"] longLongValue];
}
- (NSData *)verifiedPart:(NSString *)key {
    if (![self present:key]) return nil;
    NSData *data = [NSData dataWithContentsOfFile:[self path:key] options:NSDataReadingMappedIfSafe error:nil];
    return matchesModelData(data, _catalog[key][@"bytes"], _catalog[key][@"sha256"]) ? data : nil;
}
- (BOOL)installedFrom:(NSString *)source to:(NSString *)target {
    if (![self valid:source target:target] || ![_directions containsObject:direction(source, target)]) return NO;
    for (NSString *key in parts(source, target))
        if (![self present:key]) return NO;
    return YES;
}
- (NSUInteger)downloadBytesFrom:(NSString *)source to:(NSString *)target {
    if (![self valid:source target:target]) return 0;
    NSUInteger bytes = 0;
    for (NSString *key in parts(source, target))
        if (![self present:key]) bytes += [_catalog[key][@"download"] unsignedIntegerValue];
    return bytes;
}
- (NSSet *)usedParts {
    NSMutableSet *used = [NSMutableSet set];
    for (NSString *pair in _directions) {
        NSArray *codes = [pair componentsSeparatedByString:@"-"];
        [used addObjectsFromArray:parts(codes[0], codes[1])];
    }
    return used;
}
- (NSUInteger)installedBytes {
    NSUInteger bytes = 0;
    for (NSString *key in [self usedParts])
        if ([self present:key]) bytes += [_catalog[key][@"bytes"] unsignedIntegerValue];
    return bytes;
}
- (BOOL)save:(NSArray *)pairs {
    if (![pairs writeToFile:_index atomically:YES]) return NO;
    _directions = [pairs copy];
    return YES;
}
- (BOOL)prune:(NSArray *)candidates {
    NSSet *used = [self usedParts];
    BOOL ok = YES;
    for (NSString *key in candidates) {
        if ([used containsObject:key]) continue;
        // Never recursively remove a directory in place of a weight.
        if (unlink([self path:key].fileSystemRepresentation) && errno != ENOENT) ok = NO;
    }
    return ok;
}
- (BOOL)removeFrom:(NSString *)source to:(NSString *)target {
    if (_busy || ![self valid:source target:target]) return NO;
    NSMutableArray *pairs = [_directions mutableCopy];
    [pairs removeObject:direction(source, target)];
    return [self save:pairs] && [self prune:parts(source, target)];
}
- (void)fetch:(NSString *)key completion:(void (^)(NSString *))done {
    NSString *url = [NSString stringWithFormat:
        @"https://raw.githubusercontent.com/dkaraush/tinytranslate/%@/models/%@.ttpack.gz", _revision, key];
    [_transfer fetchURL:[NSURL URLWithString:url] part:_catalog[key] directory:_directory
                   path:[self path:key] completion:done];
}
- (void)fetchMissing:(NSArray *)keys index:(NSUInteger)i completion:(void (^)(NSString *))done {
    if (_transfer.cancelled || i == keys.count) {
        done(nil);
        return;
    }
    [self fetch:keys[i] completion:^(NSString *failure) {
        if (failure) done(failure);
        else [self fetchMissing:keys index:i+1 completion:done];
    }];
}
- (BOOL)prepareDirectory {
    NSFileManager *fm = NSFileManager.defaultManager;
    struct stat info;
    if (![fm createDirectoryAtPath:_directory withIntermediateDirectories:YES
                        attributes:@{NSFilePosixPermissions:@0700} error:nil] ||
        lstat(_directory.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode) || info.st_uid != getuid())
        return NO;
    [[NSURL fileURLWithPath:_directory] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    return YES;
}
- (void)installFrom:(NSString *)source to:(NSString *)target
           transfer:(ModelTransfer *)transfer completion:(void (^)(NSString *))done {
    if (_busy || !transfer || ![self valid:source target:target]) {
        done(TV(@"Unknown pack"));
        return;
    }
    _busy = YES;
    _transfer = transfer;
    NSArray *all = parts(source, target);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL ready = [self prepareDirectory];
        NSMutableArray *missing = [NSMutableArray array];
        NSUInteger bytes = 0;
        for (NSString *key in all) @autoreleasepool {
            if (!ready || transfer.cancelled) break;
            if (![self verifiedPart:key]) {
                [missing addObject:key];
                bytes += [self->_catalog[key][@"download"] unsignedIntegerValue];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            transfer.totalBytes = bytes;
            void (^finish)(NSString *) = ^(NSString *failure) {
                NSString *pair = direction(source, target);
                if (transfer.cancelled) failure = TV(@"Cancelled");
                if (!failure && ![self->_directions containsObject:pair] &&
                    ![self save:[self->_directions arrayByAddingObject:pair]])
                    failure = TV(@"Could not save file");
                if (failure) [self prune:missing];
                self->_transfer = nil;
                self->_busy = NO;
                done(failure);
            };
            if (ready) [self fetchMissing:missing index:0 completion:finish];
            else finish(TV(@"Could not save file"));
        });
    });
}
@end
