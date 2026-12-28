#import <UIKit/UIKit.h>

// Hàng icon + danh sách bung ra. Chỗ trống không chặn chạm của màn hình khóa.
@interface HTPanel : UIView <UIGestureRecognizerDelegate, UIScrollViewDelegate>
@property (nonatomic, copy) UIGestureRecognizer *(^wallpaperGesture)(void);     // cử chỉ nhấn giữ đổi hình nền của iOS
@property (nonatomic, assign) CGFloat topInset;         // đỉnh hàng icon
@property (nonatomic, assign) CGFloat bottomInset;      // phần đáy phải chừa, đã tính trình phát nhạc
@property (nonatomic, copy) void (^onKeypad)(void);     // bấm nút tròn mở bàn phím mật mã
@property (class, nonatomic, assign) BOOL canBlock;             // iOS máy này có hàm để chặn hẳn
@property (class, nonatomic, assign) NSUInteger blockedCount;   // số tin đã chặn từ lần respring gần nhất
- (void)reload;
- (void)collapse;
- (void)flashSection:(NSString *)section;               // bung thông báo mới vài giây
@end
