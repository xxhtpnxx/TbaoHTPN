#import <UIKit/UIKit.h>
// Dùng chung cho tweak và trang Cài đặt.
// Chuỗi màu nền: "" mặc định, "app" theo màu app, "RRGGBB" một màu, "RRGGBB-RRGGBB" dải chuyển màu.

UIColor *HTColorFromHex(NSString *text);                    // nil nếu sai
NSString *HTHexFromColor(UIColor *color);
NSArray<UIColor *> *HTColorsFromString(NSString *text);     // rỗng nếu là "", "app" hoặc sai
CGFloat HTLuminance(UIColor *color);
CGFloat HTContrast(UIColor *a, UIColor *b);
UIColor *HTBlend(UIColor *from, UIColor *to, CGFloat amount);   // 0: from, 1: to
