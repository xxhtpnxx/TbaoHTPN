#import <UIKit/UIKit.h>

// Hàng icon + danh sách bung ra. Chỗ trống không chặn chạm của màn hình khóa.
@interface HTPanel : UIView
@property (nonatomic, assign) CGFloat bottomInset;      // khoảng cách từ đáy, đã tính trình phát nhạc
- (void)reload;
- (void)collapse;
- (void)flashSection:(NSString *)section;               // bung thông báo mới vài giây
@end
