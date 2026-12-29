#import "Engine.h"
#import "ModelData.h"
#include <cassert>
int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        Packs *packs = [[Packs alloc] initWithManifest:@"dictation/packs.json" directory:dir];
        assert(packs.all.count == 38);
        BeamEngine *engine = [[BeamEngine alloc] initWithDirectory:@".build/models" packs:packs];
        assert(!engine.failure && !engine.languages.count);
        NSLog(@"LID %@", [engine.lidCodes componentsJoinedByString:@","]);
        NSDictionary *it = nil, *de = nil;
        for (NSDictionary *p in packs.all) {
            if ([p[@"name"] isEqual:@"en-es-it-pt"])
                it = p;
            if ([p[@"name"] isEqual:@"fr-de"])
                de = p;
        }
        assert(it && de);
        NSMutableData *data = [NSMutableData dataWithContentsOfFile:@".build/models/en-es-it-pt.tzf.gz"];
        assert(![packs seedFromDirectory:@".build/models"] && [packs verifiedPath:it]);
        assert([packs remove:it]);
        assert(![packs seedFromDirectory:@".build/models"] && ![packs installed:it]);
        assert(![packs install:it gzip:data]);
        ((uint8_t *)data.mutableBytes)[42] ^= 1;
        assert([packs install:it gzip:data] && [packs verifiedPath:it]);
        [engine reload];
        assert(engine.languages.count == 4 && [engine prepare:@"auto"]);
        assert([engine begin:@"auto"]);
        float silence[16000] = {};
        for (int i = 0; i < 9; i++)
            [engine feed:silence count:16000];
        assert(![engine finish].length && !engine.failure && !engine.selected && engine.samples == 144000);
        if (argc > 1 && !strcmp(argv[1], "--network")) {
            __block BOOL done = NO;
            [packs download:de transfer:[ModelTransfer new]
                 completion:^(NSString *error) {
                   if (error)
                       NSLog(@"%@", error);
                   assert(!error);
                   done = YES;
                 }];
            while (!done)
                [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
            [engine reload];
            assert(engine.languages.count == 6);
            for (NSString *l in @[ @"fr", @"it", @"de", @"es" ]) {
                assert([engine begin:l]);
                [engine cancel];
            }
            assert([packs remove:de]);
        }
        assert([packs remove:it]);
        [engine reload];
        assert(!engine.languages.count && ![engine begin:@"it"]);
        assert([NSFileManager.defaultManager removeItemAtPath:dir error:nil]);
        puts("OK");
    }
}
