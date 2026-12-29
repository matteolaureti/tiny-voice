#import "Packs.h"
#import "ModelData.h"
#import "Strings.h"
#include <CommonCrypto/CommonDigest.h>
#include <zlib.h>

NSArray<NSString *> *writingSystems(NSString *language) {
    if ([language isEqual:@"zh"])
        return @[@"zh-Hans", @"zh-Hant"];
    if ([language isEqual:@"ja"])
        return @[@"ja", @"ja-Hira", @"ja-Kana"];
    if ([language isEqual:@"uz"])
        return @[@"uz-Latn", @"uz-Cyrl", @"uz-Latin-Russian"];
    return nil;
}

NSString *writingSystemTitle(NSString *code) {
    if ([code isEqual:@"zh-Hans"]) return @"简体中文";
    if ([code isEqual:@"zh-Hant"]) return @"繁體中文";
    if ([code isEqual:@"ja"]) return @"日本語";
    if ([code isEqual:@"ja-Hira"]) return @"ひらがな";
    if ([code isEqual:@"ja-Kana"]) return @"カタカナ";
    if ([code isEqual:@"uz-Latn"]) return @"Lotin";
    if ([code isEqual:@"uz-Cyrl"]) return @"Кирилл";
    if ([code isEqual:@"uz-Latin-Russian"]) return @"Lotin + Русский";
    return nil;
}

NSString *macWritingSystem(NSString *language, NSArray<NSString *> *preferred, NSString *region) {
    NSArray *options = writingSystems(language);
    if (!options) return nil;
    // The highest-priority matching language wins. An explicit script on
    // that language takes precedence over its region and the Mac's region.
    for (NSString *identifier in preferred) {
        NSLocale *locale = [NSLocale localeWithLocaleIdentifier:identifier];
        if (![locale.languageCode isEqual:language]) continue;
        if (locale.scriptCode.length) {
            NSString *choice = [NSString stringWithFormat:@"%@-%@", language, locale.scriptCode];
            if ([options containsObject:choice]) return choice;
        }
        if (locale.countryCode.length) region = locale.countryCode;
        break;
    }
    if ([language isEqual:@"zh"] && region.length && [@[@"TW", @"HK", @"MO"] containsObject:region.uppercaseString])
        return @"zh-Hant";
    return options.firstObject;
}

NSString *automaticWritingSystem(NSString *code, NSUserDefaults *defaults) {
    NSString *base = [code componentsSeparatedByString:@"-"].firstObject;
    NSArray *options = writingSystems(base);
    if (!options) return code;
    NSString *choice = [defaults stringForKey:[@"WritingSystem." stringByAppendingString:base]];
    if (choice && [options containsObject:choice]) return choice;
    return macWritingSystem(base, NSLocale.preferredLanguages, NSLocale.autoupdatingCurrentLocale.countryCode);
}

NSString *languageTitle(NSString *code) {
    if ([code isEqual:@"auto"])
        return TV(@"Automatic");
    NSString *base =
        [code componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]]
            .firstObject;
    NSLocale *ui =
        [NSLocale localeWithLocaleIdentifier:NSBundle.mainBundle.preferredLocalizations.firstObject ?: @"en"];
    NSString *name = [[ui localizedStringForLanguageCode:base] capitalizedStringWithLocale:ui] ?: base;
    if ([base isEqual:code])
        return name;
    return [NSString stringWithFormat:@"%@ · %@", name, writingSystemTitle(code) ?: [code substringFromIndex:base.length + 1]];
}
BOOL matchesModelData(NSData *data, NSNumber *size, NSString *hash) {
    if (!data || data.length != size.unsignedLongLongValue || data.length > UINT32_MAX)
        return NO;
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
    NSMutableString *digest = [NSMutableString string];
    for (unsigned char c : bytes)
        [digest appendFormat:@"%02x", c];
    return [hash isEqual:digest];
}
static NSString *unpack(NSData *compressed, NSDictionary *p, NSString *directory, NSString *path,
                        ModelTransfer *transfer) {
    if (!matchesModelData(compressed, p[@"download"], p[@"compressed"]))
        return TV(@"Incomplete or invalid download");
    NSMutableData *raw = [NSMutableData dataWithLength:[p[@"bytes"] unsignedIntegerValue]];
    z_stream s = {};
    s.next_in = (Bytef *)compressed.bytes;
    s.avail_in = (uInt)compressed.length;
    s.next_out = (Bytef *)raw.mutableBytes;
    s.avail_out = (uInt)raw.length;
    if (inflateInit2(&s, 16 + MAX_WBITS) != Z_OK)
        return TV(@"Unable to decompress");
    int status = inflate(&s, Z_FINISH);
    inflateEnd(&s);
    if (status != Z_STREAM_END || s.total_out != raw.length || !matchesModelData(raw, p[@"bytes"], p[@"sha256"]))
        return TV(@"Model integrity check failed");
    if (transfer.cancelled) return TV(@"Cancelled");
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:directory
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:&error] ||
        ![raw writeToFile:path options:NSDataWritingAtomic error:&error])
        return error.localizedDescription ?: TV(@"Could not save file");
    return nil;
}
NSString *unpackModelData(NSData *compressed, NSDictionary *p, NSString *directory, NSString *path) {
    return unpack(compressed, p, directory, path, nil);
}

@interface ModelTransfer ()
@property(atomic, readwrite) BOOL cancelled;
@end

@implementation ModelTransfer {
    NSURLSessionDownloadTask *_task;
    NSUInteger _completed;
}
- (NSUInteger)receivedBytes {
    return MIN(_totalBytes, _completed + (NSUInteger)MAX(0LL, _task.countOfBytesReceived));
}
- (void)cancel {
    self.cancelled = YES;
    [_task cancel];
}
- (void)fetchURL:(NSURL *)url part:(NSDictionary *)part directory:(NSString *)directory
            path:(NSString *)path completion:(void (^)(NSString *))done {
    if (self.cancelled) {
        done(TV(@"Cancelled"));
        return;
    }
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForResource = 180;
    config.HTTPCookieStorage = nil;
    config.URLCache = nil;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    _task = [session downloadTaskWithURL:url completionHandler:^(NSURL *file, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
        NSString *failure = TV(@"Download unavailable");
        if (self.cancelled) failure = TV(@"Cancelled");
        else if (!error && http.statusCode == 200 && file) {
            NSData *gzip = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
            failure = unpack(gzip, part, directory, path, self);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!failure) self->_completed += [part[@"download"] unsignedIntegerValue];
            self->_task = nil;
            done(failure);
        });
    }];
    [_task resume];
    [session finishTasksAndInvalidate];
}
@end

@implementation Packs {
    NSString *_revision;
}
- (instancetype)initWithManifest:(NSString *)manifest directory:(NSString *)directory {
    if ((self = [super init])) {
        NSData *data = [NSData dataWithContentsOfFile:manifest];
        NSDictionary *catalog =
            data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        _revision = catalog[@"revision"];
        _all = catalog[@"packs"];
        if (!_revision.length || !_all.count)
            return nil;
        _directory =
            directory
                ?: [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)
                           .firstObject stringByAppendingPathComponent:@"TinyVoce/Models"];
    }
    return self;
}
- (NSString *)path:(NSDictionary *)p {
    return [_directory stringByAppendingPathComponent:[p[@"name"] stringByAppendingString:@".tzf"]];
}
// Only bootstrap a brand-new installation. Removing the last language leaves
// the directory in place, so an update never silently reinstalls it.
- (NSString *)seedFromDirectory:(NSString *)resources {
    if ([NSFileManager.defaultManager fileExistsAtPath:_directory])
        return nil;
    NSString *file = [resources stringByAppendingPathComponent:@"en-es-it-pt.tzf.gz"];
    if (![NSFileManager.defaultManager fileExistsAtPath:file])
        return nil;
    for (NSDictionary *p in _all)
        if ([p[@"name"] isEqual:@"en-es-it-pt"])
            return [self install:p
                            gzip:[NSData dataWithContentsOfFile:file
                                                        options:NSDataReadingMappedIfSafe
                                                          error:nil]];
    return TV(@"Unknown pack");
}
- (BOOL)installed:(NSDictionary *)p {
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:[self path:p] error:nil];
    return [attrs[NSFileType] isEqual:NSFileTypeRegular] && [attrs[NSFileSize] isEqual:p[@"bytes"]];
}
- (NSString *)verifiedPath:(NSDictionary *)p {
    if (![self installed:p])
        return nil;
    NSString *file = [self path:p];
    NSData *raw = [NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil];
    return matchesModelData(raw, p[@"bytes"], p[@"sha256"]) ? file : nil;
}
- (NSDictionary *)routes {
    NSMutableDictionary *routes = [NSMutableDictionary dictionary];
    for (NSDictionary *p in _all) {
        if (![self installed:p])
            continue;
        for (NSString *l in p[@"languages"]) {
            // Preserve the validated English pack and prefer a dedicated pack for fa/bn.
            if (!routes[l] || [p[@"name"] isEqual:l] || [p[@"name"] isEqual:@"en-es-it-pt"])
                routes[l] = p;
        }
    }
    return routes;
}
- (NSString *)install:(NSDictionary *)p gzip:(NSData *)compressed {
    if (![_all containsObject:p]) return TV(@"Unknown pack");
    return unpackModelData(compressed, p, _directory, [self path:p]);
}
- (void)download:(NSDictionary *)p transfer:(ModelTransfer *)transfer completion:(void (^)(NSString *))done {
    if (![_all containsObject:p]) {
        done(TV(@"Unknown pack"));
        return;
    }
    NSString *url =
        [NSString stringWithFormat:@"https://raw.githubusercontent.com/dkaraush/tinyasr/%@/models/%@.tzf.gz",
                                   _revision, p[@"name"]];
    transfer.totalBytes = [p[@"download"] unsignedIntegerValue];
    [transfer fetchURL:[NSURL URLWithString:url] part:p directory:_directory path:[self path:p] completion:done];
}
- (BOOL)remove:(NSDictionary *)p {
    return [_all containsObject:p] && [NSFileManager.defaultManager removeItemAtPath:[self path:p] error:nil];
}
@end
