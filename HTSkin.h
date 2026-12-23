#import <UIKit/UIKit.h>

// Nền và màu chữ của một thẻ, tính từ cài đặt, màu app và tuổi của tin.
@interface HTSkin : NSObject
@property (nonatomic, readonly) UIColor *ink;       // màu chữ chính, tự chọn đen hay trắng theo nền
+ (instancetype)skinFor:(UIColor *)appColor brightness:(CGFloat)brightness;
+ (BOOL)glass;
- (void)applyTo:(UIView *)frame;                    // vẽ nền, viền vào khung (đã bo góc sẵn)
- (UIColor *)accent;                                // màu app đọc được trên nền này
@end
