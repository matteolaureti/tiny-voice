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
    NSURLSessionDownloadTask *_task;
    BOOL _cancelled;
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
- (void)cancel {
    _cancelled = YES;
    [_task cancel];
}
- (void)fetch:(NSString *)key completion:(void (^)(NSString *))done {
    NSString *url = [NSString stringWithFormat:
        @"https://raw.githubusercontent.com/dkaraush/tinytranslate/%@/models/%@.ttpack.gz", _revision, key];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForResource = 180;
    config.HTTPCookieStorage = nil;
    config.URLCache = nil;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    _task = [session downloadTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSURL *file, NSURLResponse *response, NSError *error) {
            NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
            NSString *failure = TV(@"Download unavailable");
            if (!error && http.statusCode == 200 && file) {
                NSData *gzip = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
                failure = unpackModelData(gzip, self->_catalog[key], self->_directory, [self path:key]);
            }
            dispatch_async(dispatch_get_main_queue(), ^{ done(failure); });
        }];
    [_task resume];
    [session finishTasksAndInvalidate];
}
- (void)fetchMissing:(NSArray *)keys index:(NSUInteger)i
            progress:(void (^)(NSUInteger, NSUInteger))progress
          completion:(void (^)(NSString *))done {
    if (_cancelled || i == keys.count) {
        done(nil);
        return;
    }
    if (progress) progress(i + 1, keys.count);
    [self fetch:keys[i] completion:^(NSString *failure) {
        self->_task = nil;
        if (failure) done(failure);
        else [self fetchMissing:keys index:i+1 progress:progress completion:done];
    }];
}
- (void)installFrom:(NSString *)source to:(NSString *)target
           progress:(void (^)(NSUInteger, NSUInteger))progress
         completion:(void (^)(NSString *))done {
    if (_busy || ![self valid:source target:target]) {
        done(TV(@"Unknown pack"));
        return;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    struct stat info;
    if (![fm createDirectoryAtPath:_directory withIntermediateDirectories:YES
                        attributes:@{NSFilePosixPermissions:@0700} error:nil] ||
        lstat(_directory.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode) || info.st_uid != getuid()) {
        done(TV(@"Could not save file"));
        return;
    }
    [[NSURL fileURLWithPath:_directory] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    _busy = YES;
    _cancelled = NO;
    NSArray *all = parts(source, target);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableArray *missing = [NSMutableArray array];
        for (NSString *key in all) @autoreleasepool {
            if (![self verifiedPart:key]) [missing addObject:key];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self fetchMissing:missing index:0 progress:progress completion:^(NSString *failure) {
                NSString *pair = direction(source, target);
                if (self->_cancelled) failure = TV(@"Cancelled");
                if (!failure && ![self->_directions containsObject:pair] &&
                    ![self save:[self->_directions arrayByAddingObject:pair]])
                    failure = TV(@"Could not save file");
                if (failure) [self prune:missing];
                self->_busy = NO;
                done(failure);
            }];
        });
    });
}
@end
