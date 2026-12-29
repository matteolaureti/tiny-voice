#import "../dictation/Personal.h"
#include <cassert>
#include <sys/stat.h>

static void checkMode(NSURL *url, int mode) {
    struct stat s;
    assert(!stat(url.fileSystemRepresentation, &s) && (s.st_mode & 0777) == mode);
}
int main() {
    @autoreleasepool {
        NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSURL *history = [dir URLByAppendingPathComponent:@"History.plist"];
        NSURL *dict = [dir URLByAppendingPathComponent:@"Dictionary.plist"];
        VoicePersonal *store = [[VoicePersonal alloc] initWithDirectory:dir];
        assert(!store.rulesUnavailable && !store.historyUnavailable);
        assert(!store.days && [store remember:@"private" language:@"en"]);
        assert(![dir checkResourceIsReachableAndReturnError:nil]);
        NSArray *rules = @[@{@"from":@"git", @"to":@"Git"},
                           @{@"from":@"git hub", @"to":@"GitHub"},
                           @{@"from":@"github", @"to":@"other"},
                           @{@"from":@"c++", @"to":@"$1"},
                           @{@"from":@"café", @"to":@"Café"},
                           @{@"from":@"台北", @"to":@"臺北"}];
        assert([store saveRules:rules]);
        assert([[store correct:@"GIT   HUB, git! GIT\nhub (C++), cafe\u0301, 台北。"] isEqual:@"GitHub, Git! Git\nhub ($1), Café, 臺北。"]);
        assert([[store correct:@"agit git2 _git GitHub"] isEqual:@"agit git2 _git other"]);
        assert((![store saveRules:@[rules[0],@{@"from":@"GIT ", @"to":@"x"}]]));
        assert((![store saveRules:@[@{@"from":@" ", @"to":@"x"}]]));
        assert((![store saveRules:@[@{@"from":@"git", @"to":@""}]]));
        assert([[store correct:@"git hub"] isEqual:@"GitHub"]);
        checkMode(dir,0700);
        checkMode(dict,0600);
        assert(![store retainDays:2]);
        assert([store retainDays:7]);
        assert([store remember:@"" language:@"en"] && !store.entries.count);
        assert([store remember:[store correct:@"Git hub"] language:@"en"]);
        checkMode(history,0600);
        store = [[VoicePersonal alloc] initWithDirectory:dir];
        assert(store.days == 7 && [store.entries.firstObject[@"text"] isEqual:@"GitHub"]);
        assert([[store correct:@"git hub"] isEqual:@"GitHub"]);
        assert([store removeEntry:store.entries.firstObject] && !store.entries.count);
        assert([store remember:@"Tomorrow" language:@"en" original:@"Mañana" source:@"es"]);
        assert([store remember:@"Ordinary dictation." language:@"en"]);
        store = [[VoicePersonal alloc] initWithDirectory:dir];
        assert(store.entries.count==2 && !store.entries.firstObject[@"original"]);
        assert([store.entries.lastObject[@"source"] isEqual:@"es"] &&
               [store.entries.lastObject[@"original"] isEqual:@"Mañana"]);
        assert([store removeEntry:store.entries.lastObject] && store.entries.count==1);
        for (int i=0; i<102; ++i)
            assert([store remember:@(i).stringValue language:@"en"]);
        assert(store.entries.count==100 && [store.entries.lastObject[@"text"] isEqual:@"2"]);
        assert([store removeEntry:nil] && !store.entries.count && store.days==7);
        assert([store retainDays:0] && ![history checkResourceIsReachableAndReturnError:nil]);
        NSDictionary *old = @{@"date":[NSDate dateWithTimeIntervalSinceNow:-8*86400],
                              @"language":@"en", @"text":@"expired"};
        NSDictionary *record = @{@"entries":@[old],@"days":@7};
        assert([record writeToURL:history atomically:YES]);
        store = [[VoicePersonal alloc] initWithDirectory:dir];
        assert(!store.entries.count && store.days==7);
        assert(![[NSDictionary dictionaryWithContentsOfURL:history][@"entries"] count]);
        assert([store saveRules:@[]] && ![dict checkResourceIsReachableAndReturnError:nil]);
        NSData *broken = [@"unreadable" dataUsingEncoding:NSUTF8StringEncoding];
        assert([broken writeToURL:dict atomically:YES] && [broken writeToURL:history atomically:YES]);
        store = [[VoicePersonal alloc] initWithDirectory:dir];
        assert(store.rulesUnavailable && store.historyUnavailable && !store.days);
        assert(![store retainDays:7] && [[NSData dataWithContentsOfURL:history] isEqual:broken]);
        assert([store retainDays:0]);
        assert([NSFileManager.defaultManager removeItemAtURL:dir error:nil]);
        puts("Personal dictionary and history checks passed");
    }
}
