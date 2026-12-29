#import "Personal.h"
#include <sys/stat.h>

static NSString *phrase(NSString *string) {
    static NSRegularExpression *spaces = [NSRegularExpression regularExpressionWithPattern:@"\\h+"
                                                                                 options:0 error:nil];
    NSString *trimmed = [string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return [[spaces stringByReplacingMatchesInString:trimmed options:0 range:NSMakeRange(0, trimmed.length)
                                       withTemplate:@" "] precomposedStringWithCanonicalMapping];
}
static BOOL validField(id value) {
    return [value isKindOfClass:NSString.class] && [value length] && [value length] <= 160 &&
           [value rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location == NSNotFound;
}

@implementation VoicePersonal {
    NSURL *_directory, *_dictionary, *_history;
    NSDictionary *_spellings;
    NSRegularExpression *_pattern;
    NSTimer *_expiry;
}
- (id)read:(NSURL *)url fallback:(id)fallback {
    NSError *error = nil;
    NSData *bytes = [NSData dataWithContentsOfURL:url options:0 error:&error];
    if (!bytes) return [error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileReadNoSuchFileError
                         ? fallback : nil;
    return [NSPropertyListSerialization propertyListWithData:bytes options:NSPropertyListImmutable
                                                     format:nil error:nil];
}
- (BOOL)write:(id)object to:(NSURL *)url {
    NSFileManager *fm = NSFileManager.defaultManager;
    if (!object) {
        NSError *error = nil;
        return [fm removeItemAtURL:url error:&error] ||
               ([error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileNoSuchFileError);
    }
    if (![fm createDirectoryAtURL:_directory withIntermediateDirectories:YES
                       attributes:@{NSFilePosixPermissions:@0700} error:nil]) return NO;
    struct stat info;
    if (lstat(_directory.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode) ||
        info.st_uid != getuid() || chmod(_directory.fileSystemRepresentation, 0700)) return NO;
    if (![_directory setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil]) return NO;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:object format:NSPropertyListBinaryFormat_v1_0
                                                            options:0 error:nil];
    NSURL *tmp = [_directory URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    if (!data || ![data writeToURL:tmp options:NSDataWritingWithoutOverwriting error:nil] ||
        chmod(tmp.fileSystemRepresentation, 0600) || rename(tmp.fileSystemRepresentation, url.fileSystemRepresentation)) {
        [fm removeItemAtURL:tmp error:nil];
        return NO;
    }
    return YES;
}
- (instancetype)initWithDirectory:(NSURL *)directory {
    if ((self = [super init])) {
        _directory = directory;
        _dictionary = [directory URLByAppendingPathComponent:@"Dictionary.plist"];
        _history = [directory URLByAppendingPathComponent:@"History.plist"];
        _rules = _entries = @[];
        _rulesUnavailable = ![self compile:[self read:_dictionary fallback:@[]] persist:NO];
        id record = [self read:_history fallback:@{@"days":@0, @"entries":@[]}];
        if (![record isKindOfClass:NSDictionary.class] ||
            ![@[@0,@1,@7,@30] containsObject:record[@"days"]] ||
            ![record[@"entries"] isKindOfClass:NSArray.class]) {
            _historyUnavailable = YES;
            return self;
        }
        for (id row in record[@"entries"]) {
            if (![row isKindOfClass:NSDictionary.class] || ![row[@"date"] isKindOfClass:NSDate.class] ||
                ![row[@"text"] isKindOfClass:NSString.class] || ![row[@"language"] isKindOfClass:NSString.class] ||
                ((row[@"original"] || row[@"source"]) && (![row[@"original"] isKindOfClass:NSString.class] ||
                                                         ![row[@"source"] isKindOfClass:NSString.class]))) {
                _historyUnavailable = YES;
                return self;
            }
        }
        _days = [record[@"days"] integerValue];
        _entries = record[@"entries"];
        [self purge];
    }
    return self;
}
- (BOOL)compile:(NSArray *)rules persist:(BOOL)persist {
    if (![rules isKindOfClass:NSArray.class] || rules.count > 500) return NO;
    NSMutableDictionary *lookup = [NSMutableDictionary dictionary];
    NSMutableArray *clean = [NSMutableArray array];
    for (id item in rules) {
        if (![item isKindOfClass:NSDictionary.class] || !validField(item[@"from"]) || !validField(item[@"to"]))
            return NO;
        NSString *from = phrase(item[@"from"]), *to = phrase(item[@"to"]);
        NSString *key = from.lowercaseString;
        if (!key.length || !to.length || lookup[key]) return NO;
        lookup[key] = to;
        [clean addObject:@{@"from":from, @"to":to}];
    }
    // Longest phrase wins. Escape metacharacters and never match inside words.
    NSArray *keys = [lookup.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [@(b.length) compare:@(a.length)];
    }];
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *key in keys) {
        NSMutableArray *words = [NSMutableArray array];
        for (NSString *part in [key componentsSeparatedByString:@" "])
            [words addObject:[NSRegularExpression escapedPatternForString:part]];
        [parts addObject:[words componentsJoinedByString:@"\\h+"]];
    }
    NSRegularExpression *pattern = nil;
    if (parts.count) {
        NSString *regex = [NSString stringWithFormat:@"(?<![\\p{L}\\p{M}\\p{N}_])(?:%@)(?![\\p{L}\\p{M}\\p{N}_])",
                                                       [parts componentsJoinedByString:@"|"]];
        pattern = [NSRegularExpression regularExpressionWithPattern:regex
                                                            options:NSRegularExpressionCaseInsensitive error:nil];
        if (!pattern) return NO;
    }
    if (persist && ![self write:clean.count ? clean : nil to:_dictionary]) return NO;
    _rules = [clean copy];
    _spellings = [lookup copy];
    _pattern = pattern;
    _rulesUnavailable = NO;
    return YES;
}
- (BOOL)saveRules:(NSArray *)rules {
    return [self compile:rules persist:YES];
}
- (NSString *)correct:(NSString *)text {
    if (!_pattern || !text.length) return text;
    NSString *source = text.precomposedStringWithCanonicalMapping;
    NSMutableString *result = [NSMutableString string];
    __block NSUInteger start = 0;
    [_pattern enumerateMatchesInString:source options:0 range:NSMakeRange(0,source.length)
                            usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        if (!match) return;
        NSString *replacement = self->_spellings[phrase([source substringWithRange:match.range]).lowercaseString];
        if (!replacement) return;
        [result appendString:[source substringWithRange:NSMakeRange(start,match.range.location-start)]];
        [result appendString:replacement];
        start = NSMaxRange(match.range);
    }];
    if (!start) return text;
    [result appendString:[source substringFromIndex:start]];
    return result;
}
- (void)scheduleExpiry {
    [_expiry invalidate];
    _expiry = nil;
    if (!_entries.count) return;
    NSTimeInterval delay = [_entries.lastObject[@"date"] timeIntervalSinceNow] + _days * 86400.;
    __weak VoicePersonal *owner = self;
    _expiry = [NSTimer scheduledTimerWithTimeInterval:MAX(1., delay) repeats:NO block:^(NSTimer *timer) {
        [owner purge];
    }];
}
- (BOOL)update:(NSArray *)entries days:(NSInteger)days {
    if (![@[@0,@1,@7,@30] containsObject:@(days)]) return NO;
    NSMutableArray *kept = [NSMutableArray array];
    NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-days * 86400.];
    for (NSDictionary *row in entries) {
        if (!days || kept.count == 100) break;
        if ([row[@"date"] compare:cutoff] == NSOrderedDescending) [kept addObject:row];
    }
    BOOL changed = days != _days || ![kept isEqual:_entries] || _historyUnavailable;
    if (changed && ![self write:days ? @{@"days":@(days), @"entries":kept} : nil to:_history]) return NO;
    _historyUnavailable = NO;
    _days = days;
    _entries = [kept copy];
    [self scheduleExpiry];
    if (changed && self.historyChanged) self.historyChanged();
    return YES;
}
- (BOOL)purge {
    if (_historyUnavailable) return NO;
    if ([self update:_entries days:_days]) return YES;
    _historyUnavailable = YES;
    _entries = @[];
    if (self.historyChanged) self.historyChanged();
    return NO;
}
- (BOOL)retainDays:(NSInteger)days {
    return (!_historyUnavailable || !days) && [self update:_entries days:days];
}
- (BOOL)remember:(NSString *)text language:(NSString *)language {
    return [self remember:text language:language original:nil source:nil];
}
- (BOOL)remember:(NSString *)text language:(NSString *)language original:(NSString *)original source:(NSString *)source {
    if (!_days || !text.length) return YES;
    if (_historyUnavailable) return NO;
    NSMutableArray *rows = [_entries mutableCopy];
    NSMutableDictionary *row = [@{@"text":text, @"language":language ?: @"auto", @"date":[NSDate date]} mutableCopy];
    if (original.length && source.length) {
        row[@"original"] = original;
        row[@"source"] = source;
    }
    [rows insertObject:[row copy] atIndex:0];
    return [self update:rows days:_days];
}
- (BOOL)removeEntry:(NSDictionary *)entry {
    if (_historyUnavailable) return NO;
    NSMutableArray *rows = entry ? [_entries mutableCopy] : [NSMutableArray array];
    if (entry) [rows removeObjectIdenticalTo:entry];
    return [self update:rows days:_days];
}
- (void)dealloc {
    [_expiry invalidate];
}
@end
