#import "HTSkin.h"
#import "HTStore.h"
#import "HTColor.h"
#import "HTLiquid.h"

@interface HTGradientView : UIView
@end
@implementation HTGradientView
+ (Class)layerClass { return CAGradientLayer.class; }
@end

@implementation HTSkin {
    UIColor *_appColor, *_average;
    NSArray<UIColor *> *_colors;
    CGFloat _brightness, _alpha;
}

+ (BOOL)glass { return HTPrefs.liquid || HTPrefs.cardFill != 0; }

+ (instancetype)skinFor:(UIColor *)appColor brightness:(CGFloat)brightness {
    HTSkin *skin = [HTSkin new];
    [skin setupWith:appColor brightness:brightness];
    return skin;
}

- (void)setupWith:(UIColor *)appColor brightness:(CGFloat)brightness {
    _appColor = appColor;
    _brightness = brightness;
    NSInteger fill = HTPrefs.cardFill;
    BOOL liquid = HTPrefs.liquid, light = !liquid && fill == 2;
    UIColor *base = light ? [UIColor colorWithRed:0.94 green:0.94 blue:0.96 alpha:1] : [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1];

    NSString *choice = HTPrefs.cardColor;
    _colors = HTColorsFromString(choice);
    if (_colors.count == 0) {
        BOOL byApp = [choice isEqualToString:@"app"] || HTPrefs.style == HTCardStyleTint;
        _colors = @[byApp ? HTBlend(base, appColor, light ? 0.45 : 0.10 + 0.35 * brightness) : base];
    }

    // Kính sáng cần dày hơn một chút thì chữ đen mới đọc được trên hình nền tối.
    _alpha = liquid ? HTPrefs.liquidDark : fill == 0 ? 0.94 : light ? MIN(0.95, HTPrefs.cardOpacity + 0.25) : HTPrefs.cardOpacity;
    UIColor *middle = HTBlend(_colors.firstObject, _colors.lastObject, 0.5);
    UIColor *behind = [UIColor colorWithWhite:light ? 0.8 : liquid ? 0.3 : 0.16 alpha:1];
    _average = HTBlend(behind, middle, _alpha);
    UIColor *dark = [UIColor colorWithRed:0.08 green:0.08 blue:0.1 alpha:1];
    _ink = HTContrast(UIColor.whiteColor, _average) >= 3.6 || HTContrast(UIColor.whiteColor, _average) >= HTContrast(dark, _average)
        ? UIColor.whiteColor : dark;
}

- (UIColor *)accent {
    BOOL onDark = _ink == UIColor.whiteColor;
    UIColor *target = onDark ? UIColor.whiteColor : UIColor.blackColor;
    UIColor *color = _appColor;
    // Đẩy dần về trắng hoặc đen tới khi đủ tương phản với nền.
    for (int i = 0; i < 12 && HTContrast(color, _average) < 4; i++) color = HTBlend(color, target, 0.15);
    return HTContrast(color, _average) < 3 ? _ink : color;
}

- (void)applyTo:(UIView *)frame {
    frame.backgroundColor = UIColor.clearColor;
    frame.clipsToBounds = YES;
    if (HTPrefs.liquid) {
        HTLiquidView *glass = [[HTLiquidView alloc] initWithColors:_colors alpha:_alpha corner:frame.layer.cornerRadius];
        glass.layer.maskedCorners = frame.layer.maskedCorners;
        glass.translatesAutoresizingMaskIntoConstraints = NO;
        [frame insertSubview:glass atIndex:0];
        [NSLayoutConstraint activateConstraints:@[
            [glass.topAnchor constraintEqualToAnchor:frame.topAnchor], [glass.bottomAnchor constraintEqualToAnchor:frame.bottomAnchor],
            [glass.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor], [glass.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor],
        ]];
        // Kiểu Kính lỏng chỉ có viền sáng của kính; các kiểu khác vẫn giữ viền màu app nếu đang bật.
        BOOL colored = HTPrefs.cardBorder && HTPrefs.style != HTCardStyleLiquid;
        frame.layer.borderWidth = colored ? 1.5 : 0;
        frame.layer.borderColor = [_appColor colorWithAlphaComponent:MAX(0.3, _brightness)].CGColor;
        return;
    }
    NSMutableArray<UIView *> *layers = [NSMutableArray array];
    if (HTPrefs.cardFill != 0) {
        UIBlurEffectStyle style = HTPrefs.cardFill == 2 ? UIBlurEffectStyleSystemUltraThinMaterialLight : UIBlurEffectStyleSystemUltraThinMaterialDark;
        [layers addObject:[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]]];
    }
    HTGradientView *tint = [HTGradientView new];
    CAGradientLayer *gradient = (CAGradientLayer *)tint.layer;
    NSMutableArray *stops = [NSMutableArray array];
    for (UIColor *color in _colors) [stops addObject:(id)color.CGColor];
    if (stops.count == 1) [stops addObject:stops.firstObject];
    gradient.colors = stops;
    gradient.startPoint = CGPointMake(0, 0.5);
    gradient.endPoint = CGPointMake(1, 0.5);
    gradient.opacity = _alpha;
    [layers addObject:tint];

    NSUInteger index = 0;
    for (UIView *view in layers) {
        view.userInteractionEnabled = NO;
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [frame insertSubview:view atIndex:index++];
        [NSLayoutConstraint activateConstraints:@[
            [view.topAnchor constraintEqualToAnchor:frame.topAnchor], [view.bottomAnchor constraintEqualToAnchor:frame.bottomAnchor],
            [view.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor], [view.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor],
        ]];
    }

    // Viền theo màu app, tin càng cũ càng nhạt; tắt đi thì còn một nét mảnh như iOS.
    BOOL border = HTPrefs.cardBorder;
    frame.layer.borderWidth = border ? 1.5 : 0.5;
    UIColor *line = !border ? [_ink colorWithAlphaComponent:0.18]
        : HTPrefs.cardFill == 0 && _ink == UIColor.whiteColor ? HTBlend([UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1], _appColor, _brightness)
        : [_appColor colorWithAlphaComponent:MAX(0.3, _brightness)];
    frame.layer.borderColor = line.CGColor;
}

@end
