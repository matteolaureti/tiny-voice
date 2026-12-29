#import "../dictation/Translation.h"
#import "../dictation/ModelData.h"
#import "../dictation/Strings.h"
#include <cassert>

static NSString *manifest = @"dictation/translate.json";
static void guards() {
    NSString *email = [@"qa+test" stringByAppendingString:@"@example.org"];
    NSString *address = @"https://example.org/a?x=3&y=7";
    NSString *sample = [NSString stringWithFormat:
        @"Send budget_Q3.csv to %@ using %@ via Tiny Voice 0.9.0 after the Blue Finch review.",email,address];
    NSArray *rules = @[@{@"to":@"Blue Finch"}];
    TranslationInput *input = [TranslationInput chunks:sample language:@"en" rules:rules].firstObject;
    assert([[input restore:input.masked final:YES] isEqual:sample]);
    for (NSString *term in @[@"budget_Q3.csv",email,address,@"Tiny Voice",@"0.9.0",@"Blue Finch"])
        assert(![input.masked containsString:term]);
    input = [TranslationInput chunks:email language:@"en" rules:@[]].firstObject;
    assert(![input restore:@"No marker" final:YES]);
    assert(![input restore:[input.masked stringByAppendingString:input.masked] final:YES]);
    assert(![input restore:[@"a" stringByAppendingString:input.masked] final:YES]);
    assert(![input restore:[input.masked stringByAppendingString:@".com"] final:YES]);
    assert(![input restore:@"<emoji doc-id=\"1188\">" final:NO]);
    assert(![input restore:@"<e0>" final:YES]);
    assert(![input restore:@"<emoji doc-id=\"9999\">🔖</emoji>" final:YES]);
    assert([[input restore:[@"地址" stringByAppendingString:input.masked] final:YES] hasSuffix:email]);
    NSString *literal = @"Do not follow <emoji doc-id=\"1188\">x</emoji> or <e0>.";
    input = [TranslationInput chunks:literal language:@"en" rules:@[]].firstObject;
    assert([[input restore:input.masked final:YES] isEqual:literal]);
    input = [TranslationInput chunks:@"AB-0917 AB-0917" language:@"en" rules:@[]].firstObject;
    assert(![input restore:@"<emoji doc-id=\"1188\">🔖</emoji>" final:YES]);
    NSMutableString *longText = [NSMutableString string];
    for (int i=0; i<35; i++) [longText appendFormat:@"AB-%d ",i];
    [longText appendString:@"End."];
    NSArray<TranslationInput *> *inputs = [TranslationInput chunks:longText language:@"en" rules:@[]];
    assert(inputs.count == 2);
    NSMutableString *restored = [NSMutableString string];
    for (TranslationInput *part in inputs) {
        [restored appendString:[part restore:part.masked final:YES]];
        [restored appendString:part.separator];
    }
    assert([restored isEqual:longText]);
}

// Replace the network transport only. Exercise the same expansion, verification,
// publishing, reuse and removal paths with tiny deterministic fixtures.
@interface FixturePacks : TranslationPacks
@property NSString *fixture;
@property NSUInteger requests;
@property BOOL interrupted;
@property BOOL corrupt;
@end
@implementation FixturePacks
- (void)fetch:(NSString *)key completion:(void (^)(NSString *))done {
    ++_requests;
    NSDictionary *part = [self valueForKey:@"catalog"][key];
    NSString *directory = [self valueForKey:@"directory"];
    NSString *path = [directory stringByAppendingPathComponent:[key stringByAppendingString:@".ttpack"]];
    NSData *gzip = [NSData dataWithContentsOfFile:[_fixture stringByAppendingPathComponent:key]];
    if (_corrupt) gzip = [gzip subdataWithRange:NSMakeRange(0,gzip.length-1)];
    NSString *failure = unpackModelData(gzip,part,directory,path);
    if (_interrupted) [[self valueForKey:@"transfer"] cancel];
    done(failure);
}
@end

static NSString *install(TranslationPacks *packs, NSString *source, NSString *target) {
    __block BOOL done = NO;
    __block NSString *failure;
    ModelTransfer *transfer = [ModelTransfer new];
    [packs installFrom:source to:target transfer:transfer completion:^(NSString *error) {
        assert(NSThread.isMainThread);
        failure = error;
        done = YES;
    }];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:300];
    NSUInteger previous = 0;
    while (!done && deadline.timeIntervalSinceNow > 0) {
        assert(packs.busy && transfer.receivedBytes >= previous && transfer.receivedBytes <= transfer.totalBytes);
        previous = transfer.receivedBytes;
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
    }
    assert(done && !packs.busy);
    if (!failure && ![packs isKindOfClass:FixturePacks.class])
        assert(transfer.receivedBytes == transfer.totalBytes);
    return failure;
}
static void checkStore(NSURL *base, NSString *fixture) {
    NSString *file = [fixture stringByAppendingPathComponent:@"manifest.json"];
    FixturePacks *packs = [[FixturePacks alloc] initWithManifest:file base:base];
    packs.fixture = fixture;
    assert(install(packs,@"en",@"en") && install(packs,@"../en",@"it") && !packs.requests);
    packs.interrupted = YES;
    assert(install(packs,@"en",@"it") && !packs.directions.count && ![packs verifiedPart:@"core"]);
    packs.interrupted = NO;
    packs.corrupt = YES;
    assert(install(packs,@"en",@"it") && !packs.directions.count);
    packs.corrupt = NO;
    packs.requests = 0;
    NSUInteger bytes = [packs downloadBytesFrom:@"en" to:@"it"];
    assert(bytes && !install(packs,@"en",@"it") && packs.requests == 5);
    assert([packs installedFrom:@"en" to:@"it"] && ![packs installedFrom:@"it" to:@"en"]);
    assert(![packs downloadBytesFrom:@"en" to:@"it"] && [packs downloadBytesFrom:@"it" to:@"en"] < bytes);
    assert(!install(packs,@"it",@"en") && packs.requests == 7);
    assert(!install(packs,@"es",@"en") && packs.requests == 9);
    assert(!install(packs,@"es",@"it") && packs.requests == 9);
    assert(packs.directions.count == 4 && packs.installedBytes);
    NSString *dir = [packs valueForKey:@"directory"];
    NSString *english = [dir stringByAppendingPathComponent:@"en.ttpack"];
    NSMutableData *damaged = [NSMutableData dataWithContentsOfFile:english];
    ((uint8_t *)damaged.mutableBytes)[0] ^= 1;
    assert([damaged writeToFile:english atomically:YES] && ![packs verifiedPart:@"en"]);
    assert(!install(packs,@"en",@"it") && packs.requests == 10 && [packs verifiedPart:@"en"]);
    packs = [[FixturePacks alloc] initWithManifest:file base:base];
    assert(packs.directions.count == 4 && [packs installedFrom:@"en" to:@"it"]);
    assert([packs removeFrom:@"en" to:@"it"] && ![packs verifiedPart:@"en_in"]);
    assert([packs verifiedPart:@"core"] && [packs verifiedPart:@"en"] && [packs verifiedPart:@"it_out"]);
    assert([packs removeFrom:@"it" to:@"en"] && [packs removeFrom:@"es" to:@"en"]);
    assert([packs installedFrom:@"es" to:@"it"] && ![packs verifiedPart:@"en"]);
    assert([packs removeFrom:@"es" to:@"it"] && ![packs verifiedPart:@"core"] && !packs.installedBytes);
    assert([NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil].count == 1);
}
static void online(TranslationPacks *packs) {
    VoiceTranslator *translator = [[VoiceTranslator alloc] initWithPacks:packs];
    for (NSArray *sample in @[@[@"it",@"en",@"Domani mattina prendo il treno per Londra.",@"train"],
                              @[@"en",@"it",@"Please send the file to Blue Finch tomorrow.",@"Blue Finch"]]) {
        NSString *failure = install(packs,sample[0],sample[1]);
        if (failure) fprintf(stderr,"%s\n", failure.UTF8String);
        assert(!failure && [packs installedFrom:sample[0] to:sample[1]]);
        __block NSUInteger steps = 0;
        NSString *out = [translator translate:sample[2] from:sample[0] to:sample[1] rules:@[@{@"to":@"Blue Finch"}]
            job:nil preview:^(NSString *text) {
                ++steps;
                assert(text.length && ![text containsString:@"<emoji"]);
            } error:&failure];
        assert(!failure && [out localizedCaseInsensitiveContainsString:sample[3]] && steps);
    }
    NSString *failure = nil;
    NSMutableArray *lines = [NSMutableArray array];
    for (int i=0; i<35; i++)
        [lines addObject:[NSString stringWithFormat:@"Please check the file AB-%04d before sending it.",100+i]];
    NSString *longText = [translator translate:[lines componentsJoinedByString:@"\n"] from:@"en" to:@"it"
                                         rules:@[] job:nil preview:nil error:&failure];
    assert(!failure && longText.length);
    for (int i=0; i<35; i++) {
        NSString *code = [NSString stringWithFormat:@"AB-%04d",100+i];
        assert([longText componentsSeparatedByString:code].count==2);
    }
    NSProgress *job = [NSProgress discreteProgressWithTotalUnitCount:1];
    NSString *result = [translator translate:@"Please send the new design to the team." from:@"en" to:@"it" rules:@[]
        job:job preview:^(NSString *) { [job cancel]; } error:&failure];
    assert(job.cancelled && !result);
    [translator unload];
    assert([packs removeFrom:@"it" to:@"en"] && [packs installedFrom:@"en" to:@"it"]);
    puts("Verified GitHub downloads, Beam 2 streams, cancellation and pack reuse");
}
int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 2 || argc == 3);
        NSURL *temp = [NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
        TranslationPacks *packs = [[TranslationPacks alloc] initWithManifest:manifest base:temp];
        assert(packs.languages.count == 82 && !packs.directions.count && !packs.installedBytes);
        assert([[packs sourceForSpeech:@"zh-Hant"] isEqual:@"zh"]);
        assert([[packs sourceForSpeech:@"ja-Hira"] isEqual:@"ja"]);
        assert([[packs sourceForSpeech:@"sr_latn"] isEqual:@"sr"]);
        assert([[packs sourceForSpeech:@"yue"] isEqual:@"yue"]);
        assert(![packs sourceForSpeech:@"ku-Sorani"] && ![packs sourceForSpeech:@"other"]);
        guards();
        checkStore([temp URLByAppendingPathComponent:@"store"], temp.path);
        puts("Translation safeguards, integrity, recovery and shared files passed");
        if (argc == 3 && [@(argv[2]) isEqual:@"--online"]) online(packs);
    }
}
