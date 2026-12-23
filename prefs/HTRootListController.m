#import "HTPreferences.h"

@interface HTRootListController : PSListController
@end

@implementation HTRootListController

- (NSMutableArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

@end
