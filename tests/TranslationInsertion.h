// The isolated test bundle has no access to the user's target application.
@interface TranslationInsertion : Insertion
@property (copy) NSString *inserted;
@end
@implementation TranslationInsertion
- (void)whenReady:(dispatch_block_t)action { action(); }
- (NSString *)insert:(NSString *)text copiedRevision:(NSNumber *)revision {
    NSCAssert(!_inserted && !revision, @"Expected a single insert with auto-copy disabled");
    _inserted = [text copy];
    return nil;
}
@end
