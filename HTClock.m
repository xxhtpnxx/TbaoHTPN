#import "HTClock.h"
#import "HTStore.h"
#import "HTLunar.h"
#import <CoreText/CoreText.h>
#import <objc/runtime.h>

// Dùng Filza chép font .ttf/.otf vào đây.
static NSString *const kFontFolder = @"/var/mobile/Documents/TbaoHTPN";

static char kBaseFontKey, kOurFontKey, kBaseHeightKey, kSuffixKey;
static __weak UIView *sTimeView, *sSubtitleView;
static __weak UILabel *sLunarLabel;
static CGFloat sExtra;
static void (^sOnChange)(void);

@implementation HTClock

+ (void (^)(void))onChange { return sOnChange; }
+ (void)setOnChange:(void (^)(void))block { sOnChange = [block copy]; }
+ (CGFloat)extraHeight { return sExtra; }

+ (void)prepareFontFolder {
    [NSFileManager.defaultManager createDirectoryAtPath:kFontFolder withIntermediateDirectories:YES attributes:nil error:nil];
}

#pragma mark Font

+ (NSString *)externalFontPath {
    NSFileManager *files = NSFileManager.defaultManager;
    NSArray *names = [[files contentsOfDirectoryAtPath:kFontFolder error:nil] sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    NSString *wanted = HTPrefs.clockFontName.lastPathComponent.lowercaseString;
    for (NSString *name in names) {
        NSString *lower = name.lowercaseString;
        if (![@[@"ttf", @"otf", @"ttc"] containsObject:lower.pathExtension]) continue;
        if (wanted.length && ![lower isEqualToString:wanted] && ![lower.stringByDeletingPathExtension isEqualToString:wanted]) continue;
        return [kFontFolder stringByAppendingPathComponent:name];
    }
    return nil;
}

+ (UIFont *)externalFontOfSize:(CGFloat)size {
    NSString *path = [self externalFontPath];
    if (path) {
        NSNumber *bytes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFileSize];
        if (bytes.unsignedLongLongValue > 0 && bytes.unsignedLongLongValue < 30ull * 1024 * 1024) {
            NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]));
            if (descriptors.count) {
                return CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)descriptors.firstObject, size, NULL));
            }
        }
        HTLog(@"Không đọc được font %@", path);
    }
    // Không có tệp: thử coi như tên một font đã cài trong máy.
    return HTPrefs.clockFontName.length ? [UIFont fontWithName:HTPrefs.clockFontName size:size] : nil;
}

// nil: giữ font gốc.
+ (UIFont *)fontOfSize:(CGFloat)size {
    UIFontDescriptorSystemDesign design = nil;
    UIFontWeight weight = UIFontWeightRegular;
    switch (HTPrefs.clockFont) {
        case 1: design = UIFontDescriptorSystemDesignRounded; weight = UIFontWeightBold; break;
        case 2: design = UIFontDescriptorSystemDesignSerif; weight = UIFontWeightMedium; break;
        case 3: design = UIFontDescriptorSystemDesignMonospaced; weight = UIFontWeightMedium; break;
        case 4: return [UIFont fontWithName:@"AvenirNextCondensed-Bold" size:size];
        case 5: return [UIFont systemFontOfSize:size weight:UIFontWeightThin];
        case 6: return [UIFont systemFontOfSize:size weight:UIFontWeightBlack];
        case 7: return [self externalFontOfSize:size];
        default: return nil;
    }
    UIFont *system = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *descriptor = [system.fontDescriptor fontDescriptorWithDesign:design];
    return descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : system;
}

#pragma mark Đồng hồ

// Nhãn số có thể là _UIAnimatingLabel nên chỉ dựa vào các hàm nó có.
+ (UIView *)labelOf:(UIView *)view {
    UIView *label = HTIvar(view, "_textLabel");
    return [label isKindOfClass:UIView.class] && [label respondsToSelector:@selector(setFont:)]
        && [label respondsToSelector:@selector(font)] && [label respondsToSelector:@selector(text)] ? label : nil;
}

+ (UIView *)dateViewAbove:(UIView *)view {
    Class wanted = objc_getClass("SBFLockScreenDateView");
    for (UIView *next = view; next && wanted; next = next.superview) if ([next isKindOfClass:wanted]) return next;
    return nil;
}

+ (void)styleTimeView:(UIView *)timeView {
    UIView *container = [self dateViewAbove:timeView];
    UILabel *label = (UILabel *)[self labelOf:timeView];
    if (!container || !label || !label.font || timeView.bounds.size.height < 20) return;
    sTimeView = timeView;

    // Font hiện tại không phải của tweak thì đó là font gốc iOS vừa đặt.
    UIFont *ours = objc_getAssociatedObject(label, &kOurFontKey);
    if (!ours || ![label.font isEqual:ours]) {
        objc_setAssociatedObject(label, &kBaseFontKey, label.font, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kBaseHeightKey, @(timeView.bounds.size.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIFont *base = objc_getAssociatedObject(label, &kBaseFontKey);
    CGFloat baseHeight = [objc_getAssociatedObject(label, &kBaseHeightKey) doubleValue];
    CGFloat size = base.pointSize * HTPrefs.clockScale;
    BOOL custom = HTPrefs.enabled && (HTPrefs.clockFont != 0 || fabs(HTPrefs.clockScale - 1) > 0.005);
    UIFont *font = custom ? ([self fontOfSize:size] ?: [base fontWithSize:size]) : base;

    // Mép trên của chữ số giữ nguyên chỗ cũ, đồng hồ to ra thì nở xuống dưới.
    CGFloat baseTop = (baseHeight - base.lineHeight) / 2;
    CGFloat digitTop = baseTop + base.ascender - base.capHeight;
    CGFloat baseBottom = baseTop + base.ascender;
    CGFloat bottom = baseBottom;
    if (custom) {
        objc_setAssociatedObject(label, &kOurFontKey, font, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![label.font isEqual:font]) label.font = font;
        CGSize fit = [label.text sizeWithAttributes:@{NSFontAttributeName: font}];
        CGFloat width = ceil(fit.width) + 8, height = ceil(MAX(fit.height, font.lineHeight));
        CGFloat top = digitTop - (font.ascender - font.capHeight);
        CGRect frame = CGRectMake((timeView.bounds.size.width - width) / 2, top, width, height);
        if ([label respondsToSelector:@selector(setTextAlignment:)]) label.textAlignment = NSTextAlignmentCenter;
        if (fabs(frame.origin.x - label.frame.origin.x) + fabs(frame.origin.y - label.frame.origin.y)
            + fabs(frame.size.width - label.frame.size.width) + fabs(frame.size.height - label.frame.size.height) > 1) label.frame = frame;
        bottom = digitTop + font.capHeight;
    } else if (ours) {
        objc_setAssociatedObject(label, &kOurFontKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        label.font = base;
        [timeView setNeedsLayout];
    }

    // Dời cả cụm bằng sublayerTransform: iOS tính lại bố cục cũng không làm mất.
    CGFloat offset = HTPrefs.enabled ? HTPrefs.clockOffset : 0;
    CATransform3D transform = CATransform3DMakeTranslation(0, offset, 0);
    if (!CATransform3DEqualToTransform(container.layer.sublayerTransform, transform)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        container.layer.sublayerTransform = transform;
        [CATransaction commit];
    }

    CGFloat digitBottom = [timeView convertPoint:CGPointMake(0, bottom) toView:container].y - offset;
    CGFloat lunar = [self placeLunarIn:container below:digitBottom];
    CGFloat extra = offset + (bottom - baseBottom) + lunar;
    if (fabs(extra - sExtra) > 0.5) {
        sExtra = extra;
        if (sOnChange) sOnChange();
    }
}

#pragma mark Âm lịch

+ (HTLunarDate)today {
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *now = [calendar components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear fromDate:NSDate.date];
    return HTSolarToLunar((int)now.day, (int)now.month, (int)now.year);
}

+ (NSString *)shortLunar {
    HTLunarDate date = [self today];
    return [NSString stringWithFormat:@"%d/%d%@ ÂL", date.day, date.month, date.leap ? @"N" : @""];
}

+ (NSString *)longLunar {
    NSArray *stems = @[@"Giáp", @"Ất", @"Bính", @"Đinh", @"Mậu", @"Kỷ", @"Canh", @"Tân", @"Nhâm", @"Quý"];
    NSArray *branches = @[@"Tý", @"Sửu", @"Dần", @"Mão", @"Thìn", @"Tỵ", @"Ngọ", @"Mùi", @"Thân", @"Dậu", @"Tuất", @"Hợi"];
    HTLunarDate date = [self today];
    return [NSString stringWithFormat:@"%d tháng %d%@, %@ %@", date.day, date.month, date.leap ? @" nhuận" : @"",
        stems[(date.year + 6) % 10], branches[(date.year + 8) % 12]];
}

// Trả về chiều cao dòng âm lịch chiếm thêm dưới đồng hồ.
+ (CGFloat)placeLunarIn:(UIView *)container below:(CGFloat)y {
    NSInteger mode = HTPrefs.enabled ? HTPrefs.lunarMode : 0;
    UILabel *label = sLunarLabel;
    if (mode != 1 && mode != 2) {
        [label removeFromSuperview];
        return 0;
    }
    if (label.superview != container) {
        [label removeFromSuperview];
        label = [UILabel new];
        label.textAlignment = NSTextAlignmentCenter;
        label.layer.shadowColor = UIColor.blackColor.CGColor;
        label.layer.shadowOpacity = 0.35;
        label.layer.shadowRadius = 3;
        label.layer.shadowOffset = CGSizeMake(0, 1);
        [container addSubview:label];
        sLunarLabel = label;
    }
    label.text = mode == 1 ? [self longLunar] : [self shortLunar];
    label.font = [UIFont systemFontOfSize:HTPrefs.lunarSize weight:UIFontWeightSemibold];
    label.textColor = HTPrefs.lunarColor;
    CGFloat height = ceil(label.font.lineHeight);
    label.frame = CGRectMake(0, y + 8, container.bounds.size.width, height);
    return height + 6;
}

// Kiểu "cùng dòng": nối âm lịch vào sau ngày dương của iOS.
+ (void)styleDateView:(UIView *)dateView {
    UILabel *label = (UILabel *)[self labelOf:dateView];
    if (!label || ![self dateViewAbove:dateView]) return;
    sSubtitleView = dateView;
    NSString *old = objc_getAssociatedObject(label, &kSuffixKey);
    NSString *text = label.text ?: @"";
    BOOL has = old.length && [text hasSuffix:old];
    NSString *plain = has ? [text substringToIndex:text.length - old.length] : text;
    NSString *suffix = HTPrefs.enabled && HTPrefs.lunarMode == 3 && plain.length ? [@" · " stringByAppendingString:[self shortLunar]] : nil;
    if (!suffix && !has) return;
    NSString *wanted = [plain stringByAppendingString:suffix ?: @""];
    objc_setAssociatedObject(label, &kSuffixKey, suffix, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (![text isEqualToString:wanted]) label.text = wanted;
    CGSize fit = [label sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGRect frame = label.frame;
    if (fabs(frame.size.width - ceil(fit.width)) > 1) {
        CGFloat middle = CGRectGetMidX(dateView.bounds);
        label.frame = CGRectMake(middle - ceil(fit.width) / 2, frame.origin.y, ceil(fit.width), frame.size.height);
    }
}

+ (void)refresh {
    [sTimeView setNeedsLayout];
    [sSubtitleView setNeedsLayout];
}

@end
