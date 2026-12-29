#import "Translation.h"
#import "Packs.h"
#import "Strings.h"
#import <NaturalLanguage/NaturalLanguage.h>
#include "tinytranslate.h"

static NSRegularExpression *pattern(NSString *source) {
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:source options:0 error:&error];
    NSCAssert(regex, @"Invalid expression: %@", error);
    return regex;
}
static void protectMatches(NSString *text, NSRegularExpression *regex, NSMutableIndexSet *ranges) {
    [regex enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length)
        usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags, BOOL *) {
            if (result) [ranges addIndexesInRange:result.range];
        }];
}
static NSIndexSet *protectedRanges(NSString *text, NSString *language, NSArray *rules) {
    NSMutableIndexSet *ranges = [NSMutableIndexSet indexSet];
    // Match whole literal addresses, then identifiers and technical phrases.
    // Avoid swallowing sentence punctuation, including CJK punctuation.
    static NSRegularExpression *addresses = pattern(@(R"rx((?i)(?:https?://|www\.)[^\s<>"，。！？、；]+(?<![.,!?:;')\]])|[a-z0-9._%+\-]+@(?:[a-z0-9\-]+\.)+[a-z]{2,}|(?<![a-z0-9])(?:~?/[a-z0-9._%+\-]+)+(?<!\.)|[a-z0-9_\-]+(?:\.[a-z0-9_\-]+)+(?:/[a-z0-9._%+\-/?&=#:]+(?<![.,!?]))?)rx"));
    static NSRegularExpression *identifiers = pattern(@(R"rx((?<![A-Za-z0-9_])(?:[A-Za-z][A-Za-z0-9]*_[A-Za-z0-9_]+|[A-Za-z]+[-_]?\d+(?:[-._]\d+)*|[A-Za-z]*[a-z][A-Z][A-Za-z0-9]*|[A-Z]{2,}[A-Za-z0-9]*|[0-9]+(?:[.,:/\-][0-9]+)*%?|[@#][A-Za-z0-9_]+)(?![A-Za-z0-9_])|<emoji [^<>\n]*>[^<>\n]*</emoji>|<[^<>\n]*>|[<>]|&(?:[a-zA-Z]+|#\d+);)rx"));
    static NSRegularExpression *terms = pattern(@(R"rx((?i)(?<![A-Za-z0-9_])(?:Tiny Voice|TinyASR|TinyTranslate|Telegram|GitHub|macOS|Codex|OpenAI|Apple Silicon|git (?:status|pull|push|commit|diff)|code review|deploy|staging|(?:Control|Option|Command|Shift)(?:\h*\+\h*(?:Control|Option|Command|Shift))+)(?![A-Za-z0-9_]))rx"));
    protectMatches(text, addresses, ranges);
    protectMatches(text, identifiers, ranges);
    protectMatches(text, terms, ranges);
    if (rules.count) {
        NSMutableArray *terms = [NSMutableArray array];
        for (NSDictionary *row in rules) {
            NSString *term = row[@"to"];
            if (term.length) [terms addObject:[NSRegularExpression escapedPatternForString:term]];
        }
        [terms sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            return [@(b.length) compare:@(a.length)];
        }];
        if (terms.count) {
            NSString *expr = [NSString stringWithFormat:
                @"(?i)(?<![\\p{Latin}\\p{M}0-9_])(?:%@)(?![\\p{Latin}\\p{M}0-9_])", [terms componentsJoinedByString:@"|"]];
            protectMatches(text, pattern(expr), ranges);
        }
    }
    // Only use the name tagger when already available on this Mac. Never ask
    // the OS to fetch language assets or send text to a translation service.
    NSArray *schemes = [NLTagger availableTagSchemesForUnit:NLTokenUnitWord language:language];
    if ([schemes containsObject:NLTagSchemeNameType]) {
        NLTagger *tagger = [[NLTagger alloc] initWithTagSchemes:@[NLTagSchemeNameType]];
        tagger.string = text;
        NSRange full = NSMakeRange(0, text.length);
        [tagger setLanguage:language range:full];
        [tagger enumerateTagsInRange:full unit:NLTokenUnitWord scheme:NLTagSchemeNameType
            options:NLTaggerOmitWhitespace | NLTaggerOmitPunctuation | NLTaggerJoinNames
            usingBlock:^(NLTag tag, NSRange range, BOOL *) {
                if (([tag isEqual:NLTagPersonalName] || [tag isEqual:NLTagOrganizationName]) &&
                    ![ranges intersectsIndexesInRange:range])
                    [ranges addIndexesInRange:range];
            }];
    }
    return ranges;
}
static NSString *marker(NSUInteger i) {
    return [NSString stringWithFormat:@"<emoji doc-id=\"%lu\">🔖</emoji>", (unsigned long)(1188+i)];
}
static BOOL joined(NSString *raw, NSRange range, NSString *value) {
    // Reject a placeholder that was glued to an ASCII identifier by the
    // decoder. CJK text can correctly adjoin a Latin name without spaces.
    static NSCharacterSet *word = [NSCharacterSet characterSetWithCharactersInString:
        @"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"];
    BOOL email = [value containsString:@"@"];
    BOOL url = [value containsString:@"/"] || [value hasPrefix:@"www."];
    BOOL dotted = [value containsString:@"."];
    if (range.location) {
        unichar c = [raw characterAtIndex:range.location-1];
        if ([word characterIsMember:c] || ((email || url) && c < 128 && strchr("+.%/-", (int)c))) return YES;
    }
    NSUInteger end = NSMaxRange(range);
    if (end < raw.length) {
        unichar c = [raw characterAtIndex:end];
        if ([word characterIsMember:c] || (url && c < 128 && strchr("/?&=+#%-", (int)c))) return YES;
        if ((email || url || dotted) && (c == '-' || (c == '.' && end+1 < raw.length &&
            [word characterIsMember:[raw characterAtIndex:end+1]]))) return YES;
    }
    return NO;
}

@implementation TranslationInput {
    NSArray<NSString *> *_values;
}
// TinyTranslate has 32 atomic slots per chunk. Prefer a sentence boundary,
// then whitespace. Never split inside a protected range, even a multiword one.
+ (NSArray<TranslationInput *> *)chunks:(NSString *)text language:(NSString *)language rules:(NSArray *)rules {
    NSMutableArray<NSValue *> *spans = [NSMutableArray array];
    [protectedRanges(text, language, rules) enumerateRangesUsingBlock:^(NSRange range, BOOL *) {
        [spans addObject:[NSValue valueWithRange:range]];
    }];
    NSMutableArray *chunks = [NSMutableArray array];
    NSUInteger offset = 0, first = 0;
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSCharacterSet *endings = [NSCharacterSet characterSetWithCharactersInString:@".?!。！？"];
    do {
        NSUInteger end = text.length, limit = spans.count;
        if (limit-first > 32) {
            limit = first;
            for (NSUInteger i = first+32; i > first; --i) {
                NSUInteger left = NSMaxRange(spans[i-1].rangeValue), right = spans[i].rangeValue.location;
                NSRange gap = NSMakeRange(left,right-left);
                NSRange period = [text rangeOfCharacterFromSet:endings options:NSBackwardsSearch range:gap];
                if (period.location != NSNotFound) {
                    limit = i;
                    end = NSMaxRange(period);
                    break;
                }
                if (limit == first) {
                    NSRange space = [text rangeOfCharacterFromSet:spaces options:NSBackwardsSearch range:gap];
                    if (space.location != NSNotFound) {
                        limit = i;
                        end = space.location;
                    }
                }
            }
            if (limit == first) return nil;
        }
        TranslationInput *input = [TranslationInput new];
        NSMutableArray *values = [NSMutableArray array];
        NSMutableString *masked = [NSMutableString string];
        NSUInteger pos = offset;
        for (NSUInteger i = first; i < limit; ++i) {
            NSRange span = spans[i].rangeValue;
            [masked appendString:[text substringWithRange:NSMakeRange(pos,span.location-pos)]];
            [masked appendString:marker(values.count)];
            [values addObject:[text substringWithRange:span]];
            pos = NSMaxRange(span);
        }
        [masked appendString:[text substringWithRange:NSMakeRange(pos,end-pos)]];
        input->_masked = [masked copy];
        input->_values = [values copy];
        input->_original = [text substringWithRange:NSMakeRange(offset,end-offset)];
        offset = end;
        while (offset < text.length && [spaces characterIsMember:[text characterAtIndex:offset]]) ++offset;
        input->_separator = [text substringWithRange:NSMakeRange(end,offset-end)];
        [chunks addObject:input];
        first = limit;
    } while (offset < text.length);
    return chunks;
}
// A second pass without markers can recover an inflected or reordered phrase.
// Check the exact text, number of occurrences and boundaries before accepting it.
- (BOOL)containsLiterals:(NSString *)plain {
    if (![plain stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ||
        [plain containsString:@"<"] || [plain containsString:@">"]) return NO;
    NSCountedSet *expected = [[NSCountedSet alloc] initWithArray:_values];
    for (NSString *value in expected) {
        NSRange rest = NSMakeRange(0,plain.length);
        NSUInteger count = 0;
        while (rest.length) {
            NSRange found = [plain rangeOfString:value options:NSLiteralSearch range:rest];
            if (found.location == NSNotFound) break;
            if (!joined(plain, found, value)) ++count;
            rest = NSMakeRange(NSMaxRange(found), plain.length-NSMaxRange(found));
        }
        if (count != [expected countForObject:value]) return NO;
    }
    return YES;
}
- (NSString *)restore:(NSString *)output final:(BOOL)final {
    if (!output.length) return nil;
    static NSRegularExpression *markers = pattern(@"<emoji doc-id=\"([0-9]{4})\">🔖</emoji>");
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    NSMutableString *clean = [NSMutableString string];
    NSUInteger start = 0;
    for (NSTextCheckingResult *match in [markers matchesInString:output options:0 range:NSMakeRange(0,output.length)]) {
        NSString *prefix = [output substringWithRange:NSMakeRange(start,match.range.location-start)];
        if ([prefix containsString:@"<"] || [prefix containsString:@">"]) return nil;
        NSUInteger index = [[output substringWithRange:[match rangeAtIndex:1]] integerValue]-1188;
        if (index >= _values.count || [seen containsIndex:index] ||
            (final && joined(output, match.range, _values[index]))) return nil;
        [seen addIndex:index];
        [clean appendString:prefix];
        [clean appendString:_values[index]];
        start = NSMaxRange(match.range);
    }
    NSString *tail = [output substringFromIndex:start];
    if ([tail containsString:@"<"] || [tail containsString:@">"] || (final && seen.count != _values.count))
        return nil;
    [clean appendString:tail];
    return [clean stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
@end

@implementation VoiceTranslator {
    TranslationPacks *_packs;
    tinytranslate_core *_core;
    tinytranslate_translator *_pair;
    NSString *_from, *_to;
}
- (instancetype)initWithPacks:(TranslationPacks *)packs {
    if ((self = [super init])) _packs = packs;
    return self;
}
- (void)unload {
    tinytranslate_free(_pair);
    tinytranslate_core_free(_core);
    _pair = nullptr;
    _core = nullptr;
    _from = _to = nil;
}
- (void)dealloc {
    [self unload];
}
- (BOOL)load:(NSString *)source to:(NSString *)target {
    if (_pair && [_from isEqual:source] && [_to isEqual:target]) return YES;
    tinytranslate_free(_pair);
    _pair = nullptr;
    if (!_core) @autoreleasepool {
        NSData *core = [_packs verifiedPart:@"core"];
        if (!core) return NO;
        _core = tinytranslate_core_load((const uint8_t *)core.bytes, core.length, nullptr, 0);
        if (!_core) return NO;
    }
    NSData *src = [_packs verifiedPart:source];
    NSData *inPart = [_packs verifiedPart:[source stringByAppendingString:@"_in"]];
    NSData *dst = [_packs verifiedPart:target];
    NSData *outPart = [_packs verifiedPart:[target stringByAppendingString:@"_out"]];
    if (!src || !inPart || !dst || !outPart) return NO;
    _pair = tinytranslate_load(_core, (const uint8_t *)src.bytes, src.length,
        (const uint8_t *)inPart.bytes, inPart.length, (const uint8_t *)dst.bytes, dst.length,
        (const uint8_t *)outPart.bytes, outPart.length, nullptr, 0);
    if (!_pair) return NO;
    tinytranslate_set_threads(_pair, 2);
    _from = [source copy];
    _to = [target copy];
    return YES;
}
- (void)prepare:(NSString *)source to:(NSString *)target {
    if (_pair && [_from isEqual:source] && [_to isEqual:target]) return;
    if ([self load:source to:target]) {
        // Initialize the local name tagger and token patterns during capture.
        // No partial transcript is used to prepare a language direction.
        TranslationInput *warm = [TranslationInput chunks:@"Tiny Voice" language:source rules:@[]].firstObject;
        [warm restore:warm.masked final:YES];
    }
}
- (NSString *)translate:(NSString *)text from:(NSString *)source to:(NSString *)target
                  rules:(NSArray *)rules job:(NSProgress *)job preview:(void (^)(NSString *))preview
                  error:(NSString **)error {
    if (job.cancelled) return nil;
    if (!text.length || !source.length || !target.length) {
        *error = TV(@"Model unavailable");
        return nil;
    }
    if ([source isEqual:target]) return text;
    if (![self load:source to:target]) {
        [self unload];
        *error = TV(@"Invalid model. Remove it and download it again.");
        return nil;
    }
    NSArray<TranslationInput *> *inputs = [TranslationInput chunks:text language:source rules:rules];
    if (!inputs.count) {
        *error = TV(@"Check the original in Tiny Voice");
        return nil;
    }
    uint16_t flags = 0;
    if ([@[@"zh", @"uz"] containsObject:target]) {
        NSString *script = automaticWritingSystem(target, NSUserDefaults.standardUserDefaults);
        if ([script isEqual:@"zh-Hant"] || [script isEqual:@"uz-Cyrl"]) flags = TINYTRANSLATE_CTRL_VARIANT(1);
    }
    NSMutableString *complete = [NSMutableString string];
    for (TranslationInput *input in inputs) @autoreleasepool {
        if (job.cancelled) return nil;
        void (^update)(NSString *) = ^(NSString *draft) {
            preview([complete stringByAppendingString:draft]);
        };
        if (!preview) update = nil;
        NSString *output = [self decode:input.masked mask:input flags:flags job:job preview:update];
        if (job.cancelled) return nil;
        NSString *result = [input restore:output final:YES];
        if (!result.length && ![input.original containsString:@"<"] && ![input.original containsString:@">"]) {
            NSString *retry = [self decode:input.original mask:nil flags:flags job:job preview:nil];
            if ([input containsLiterals:retry]) result = retry;
        }
        if (job.cancelled) return nil;
        if (!result.length) {
            *error = TV(@"Check the original in Tiny Voice");
            return nil;
        }
        [complete appendString:result];
        [complete appendString:input.separator];
    }
    return [complete copy];
}
- (NSString *)decode:(NSString *)text mask:(TranslationInput *)input flags:(uint16_t)flags
                 job:(NSProgress *)job preview:(void (^)(NSString *))preview {
    NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
    auto stream = tinytranslate_stream_new(_pair, (const char *)utf8.bytes, utf8.length, input ? 1 : 0, 2, flags);
    if (!stream) return nil;
    NSString *output = nil;
    double next = 0;
    while (!job.cancelled) @autoreleasepool {
        const char *step = tinytranslate_stream_next(stream);
        if (!step) break;
        output = [NSString stringWithUTF8String:step];
        if (preview && output.length && NSProcessInfo.processInfo.systemUptime >= next) {
            NSString *draft = [input restore:output final:NO];
            if (draft.length) {
                preview(draft);
                next = NSProcessInfo.processInfo.systemUptime + .055;
            }
        }
    }
    tinytranslate_stream_free(stream);
    return job.cancelled ? nil : output;
}
@end
