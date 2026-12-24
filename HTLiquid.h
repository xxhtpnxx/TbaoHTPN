#import <UIKit/UIKit.h>

// Một mảnh kính lỏng: nền phía sau được làm mờ nhẹ, bẻ cong ở mép (loại "thật"), phủ màu và viền sáng.
@interface HTLiquidView : UIView
- (instancetype)initWithColors:(NSArray<UIColor *> *)colors alpha:(CGFloat)alpha corner:(CGFloat)corner;
@end
