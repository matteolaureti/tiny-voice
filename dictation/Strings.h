#import <Foundation/Foundation.h>
// Use English when running the command-line tools without a resource bundle.
static inline NSString *TV(NSString *key) {
    return [NSBundle.mainBundle localizedStringForKey:key value:key table:nil];
}
