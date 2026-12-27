#import "Packs.h"
#import "Strings.h"
#include <CommonCrypto/CommonDigest.h>
#include <zlib.h>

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
    return [NSString stringWithFormat:@"%@ · %@", name, [code substringFromIndex:base.length + 1]];
}
static BOOL matches(NSData *data, NSNumber *size, NSString *hash) {
    if (!data || data.length != size.unsignedLongLongValue || data.length > UINT32_MAX)
        return NO;
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
    NSMutableString *digest = [NSMutableString string];
    for (unsigned char c : bytes)
        [digest appendFormat:@"%02x", c];
    return [hash isEqual:digest];
}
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
    return matches(raw, p[@"bytes"], p[@"sha256"]) ? file : nil;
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
    if (![_all containsObject:p] || !matches(compressed, p[@"download"], p[@"compressed"]))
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
    if (status != Z_STREAM_END || s.total_out != raw.length || !matches(raw, p[@"bytes"], p[@"sha256"]))
        return TV(@"Model integrity check failed");
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:_directory
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:&error] ||
        ![raw writeToFile:[self path:p] options:NSDataWritingAtomic error:&error])
        return error.localizedDescription ?: TV(@"Could not save file");
    return nil;
}
- (void)download:(NSDictionary *)p completion:(void (^)(NSString *))done {
    if (![_all containsObject:p]) {
        done(TV(@"Unknown pack"));
        return;
    }
    NSString *url =
        [NSString stringWithFormat:@"https://raw.githubusercontent.com/dkaraush/tinyasr/%@/models/%@.tzf.gz",
                                   _revision, p[@"name"]];
    auto conf = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    conf.timeoutIntervalForResource = 180;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:conf];
    [[session downloadTaskWithURL:[NSURL URLWithString:url]
                completionHandler:^(NSURL *file, NSURLResponse *r, NSError *error) {
                  NSString *failure = error.localizedDescription;
                  if (!failure) {
                      if ([(NSHTTPURLResponse *)r statusCode] != 200 || !file)
                          failure = TV(@"Download unavailable");
                      else
                          failure = [self install:p
                                             gzip:[NSData dataWithContentsOfURL:file
                                                                        options:NSDataReadingMappedIfSafe
                                                                          error:nil]];
                  }
                  dispatch_async(dispatch_get_main_queue(), ^{
                    done(failure);
                  });
                }] resume];
    [session finishTasksAndInvalidate];
}
- (BOOL)remove:(NSDictionary *)p {
    return [_all containsObject:p] && [NSFileManager.defaultManager removeItemAtPath:[self path:p] error:nil];
}
@end
