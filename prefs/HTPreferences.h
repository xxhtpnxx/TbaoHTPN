#import <UIKit/UIKit.h>
// Phần nhỏ của framework Preferences mà trang cài đặt cần.
@class PSSpecifier;
@interface PSViewController : UIViewController
@end
@interface PSListController : PSViewController {
    NSMutableArray *_specifiers;
}
- (NSMutableArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end
