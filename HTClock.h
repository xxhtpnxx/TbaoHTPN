#import <UIKit/UIKit.h>

// Font, cỡ, vị trí của đồng hồ màn hình khóa và dòng âm lịch.
@interface HTClock : NSObject
+ (void)prepareFontFolder;
+ (void)styleTimeView:(UIView *)timeView;       // CSProminentTimeView, gọi sau layoutSubviews gốc
+ (void)styleDateView:(UIView *)dateView;       // CSProminentSubtitleDateView, gọi sau layoutSubviews gốc
+ (void)refresh;                                // cài đặt đổi hoặc qua ngày mới
+ (CGFloat)extraHeight;                         // cụm đồng hồ dài thêm bao nhiêu so với bản gốc
@property (class, nonatomic, copy) void (^onChange)(void);
@end
