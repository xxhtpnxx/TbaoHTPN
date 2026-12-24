#import "HTClock.h"
#import "HTStore.h"
#import "HTLunar.h"
#import "HTFont.h"
#import "HTLiquid.h"
#import <CoreText/CoreText.h>
#import <objc/runtime.h>

static char kBaseFontKey, kOurFontKey, kBaseHeightKey, kSuffixKey;
static __weak UIView *sTimeView, *sSubtitleView;
static __weak UILabel *sLunarLabel, *sDateLabel;
static CGFloat sExtra, sCompactBottom;         // sCompactBottom = 0: chưa xếp được kiểu gọn
static char kDateHiddenKey;
static NSArray<UIView *> *sGlassViews;
static NSString *sGlassKey;

static const CGFloat kCompactMargin = 18, kCompactGap = 14, kGlassPad = 9, kSideMax = 116;
static void (^sOnChange)(void);

@implementation HTClock

+ (void (^)(void))onChange { return sOnChange; }
+ (void)setOnChange:(void (^)(void))block { sOnChange = [block copy]; }
+ (BOOL)compact { return HTPrefs.enabled && HTPrefs.clockCompact; }

+ (CGFloat)iconsTop {
    if ([self compact] && sCompactBottom > 0) return sCompactBottom + 18;
    return MAX(60, HTPrefs.topOffset + sExtra);
}

// Vị trí gốc của view trong một view tổ tiên, chỉ cộng khung nên không dính phép dời của tweak.
+ (CGPoint)originOf:(UIView *)view in:(UIView *)ancestor {
    CGPoint point = CGPointZero;
    for (UIView *next = view; next && next != ancestor; next = next.superview) {
        CGPoint position = next.layer.position, anchor = next.layer.anchorPoint;
        CGPoint scroll = next.superview.bounds.origin;
        point.x += position.x - anchor.x * next.bounds.size.width - scroll.x;
        point.y += position.y - anchor.y * next.bounds.size.height - scroll.y;
    }
    return point;
}

+ (UIView *)coverViewAbove:(UIView *)view {
    Class wanted = objc_getClass("CSCoverSheetView");
    for (UIView *next = view; next && wanted; next = next.superview) if ([next isKindOfClass:wanted]) return next;
    return view.superview;
}

// Mép trên và dưới thật của chữ số so với đường chân chữ. Font có viền, bóng đổ thường thò ra ngoài số đo khai báo.
+ (void)measure:(UIFont *)font top:(CGFloat *)top bottom:(CGFloat *)bottom {
    NSAttributedString *text = [[NSAttributedString alloc] initWithString:@"0123456789" attributes:@{NSFontAttributeName: font}];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
    CGRect box = line ? CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds) : CGRectNull;
    if (line) CFRelease(line);
    BOOL sane = !CGRectIsNull(box) && box.size.height > font.pointSize * 0.3 && box.size.height < font.pointSize * 2;
    *top = sane ? CGRectGetMaxY(box) : font.capHeight;
    *bottom = sane ? CGRectGetMinY(box) : 0;
}

// Kính lỏng sau lưng đồng hồ: một tấm chung, hoặc hai viên cho giờ và ngày. Chỉ dựng lại khi có thay đổi.
+ (void)placeGlassIn:(UIView *)container frames:(NSArray<NSValue *> *)frames {
    NSMutableString *key = [NSMutableString stringWithFormat:@"%p|%d|%f|%f|%f|%f|%f", container, HTPrefs.liquidReal, HTPrefs.liquidBend,
        HTPrefs.liquidBlur, HTPrefs.liquidRim, HTPrefs.clockGlassCorner, HTPrefs.clockGlassDark];
    for (NSValue *value in frames) [key appendString:NSStringFromCGRect(value.CGRectValue)];
    BOOL alive = YES;
    for (UIView *view in sGlassViews) alive &= view.superview == container;
    if (alive && sGlassViews.count == frames.count && [key isEqualToString:sGlassKey]) return;
    for (UIView *view in sGlassViews) [view removeFromSuperview];
    NSMutableArray *views = [NSMutableArray array];
    for (NSValue *value in frames) {
        HTLiquidView *glass = [[HTLiquidView alloc] initWithColors:@[[UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1]]
                                                             alpha:HTPrefs.clockGlassDark corner:HTPrefs.clockGlassCorner];
        glass.frame = value.CGRectValue;
        [container insertSubview:glass atIndex:0];
        [views addObject:glass];
    }
    sGlassViews = views;
    sGlassKey = key;
}

+ (NSString *)dateWithTemplate:(NSString *)template {
    static NSMutableDictionary<NSString *, NSDateFormatter *> *formatters;
    if (!formatters) formatters = [NSMutableDictionary dictionary];
    NSDateFormatter *formatter = formatters[template];
    if (!formatter) {
        formatter = [NSDateFormatter new];
        [formatter setLocalizedDateFormatFromTemplate:template];
        formatters[template] = formatter;
    }
    NSString *text = [formatter stringFromDate:NSDate.date];
    return text.length ? [[text substringToIndex:1].localizedUppercaseString stringByAppendingString:[text substringFromIndex:1]] : @"";
}

+ (NSString *)dateText { return [self dateWithTemplate:@"EEEEdMMMM"]; }

// Chữ hai bên giờ. Tắt âm lịch thì thứ nằm bên trái, ngày nằm bên phải.
+ (NSString *)sideText:(BOOL)right {
    NSString *weekday = [self dateWithTemplate:@"EEEE"], *day = [self dateWithTemplate:@"dMMMM"];
    if (HTPrefs.lunarMode == 0) return right ? day : weekday;
    if (!right) return [NSString stringWithFormat:@"%@\n%@", weekday, day];
    NSArray<NSString *> *parts = [[self longLunar] componentsSeparatedByString:@", "];
    return [NSString stringWithFormat:@"%@\n%@", parts.firstObject, HTPrefs.lunarMode == 1 ? parts.lastObject : @"Âm lịch"];
}

+ (UIFont *)sideFont:(BOOL)right {
    CGFloat size = right && HTPrefs.lunarMode != 0 ? HTPrefs.lunarSize : HTPrefs.dateSize;
    UIFont *font = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    CGFloat width = [self widthOf:[self sideText:right] font:font];
    return width > kSideMax ? [font fontWithSize:floor(size * kSideMax / width * 2) / 2] : font;
}

+ (CGFloat)widthOf:(NSString *)text font:(UIFont *)font {
    return ceil([text sizeWithAttributes:@{NSFontAttributeName: font}].width);     // nhiều dòng thì lấy dòng dài nhất
}

+ (void)prepareFontFolder {
    [NSFileManager.defaultManager createDirectoryAtPath:HTFontFolders().firstObject withIntermediateDirectories:YES attributes:nil error:nil];
}

#pragma mark Font

// nil: giữ font gốc.
+ (UIFont *)fontOfSize:(CGFloat)size {
    if (HTPrefs.clockFont != HT_FONT_EXTERNAL) return HTFontPreset(HTPrefs.clockFont, size);
    UIFont *font = HTFontFromFile(HTFontPathNamed(HTPrefs.clockFontName), size);
    if (!font) HTLog(@"Không đọc được font %@", HTPrefs.clockFontName);
    return font;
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
    BOOL compact = [self compact];
    BOOL custom = HTPrefs.enabled && (compact || HTPrefs.clockFont != 0 || fabs(HTPrefs.clockScale - 1) > 0.005);
    UIFont *font = custom ? ([self fontOfSize:size] ?: [base fontWithSize:size]) : base;

    // Chừa đủ chỗ cho ngày và âm lịch, giờ to quá thì tự co lại.
    CGFloat dateWidth = 0;
    HTClockLayout layout = HTPrefs.clockLayout;
    if (compact) {
        CGFloat full = container.bounds.size.width - 2 * kCompactMargin, room = full;
        if (layout == HTClockLayoutLeft) {
            dateWidth = [self widthOf:[self dateText] font:[UIFont systemFontOfSize:HTPrefs.dateSize weight:UIFontWeightSemibold]];
            NSString *lunarText = [self compactLunarText];
            if (lunarText) dateWidth = MAX(dateWidth, [self widthOf:lunarText font:[UIFont systemFontOfSize:HTPrefs.lunarSize weight:UIFontWeightSemibold]]);
            room = full - kCompactGap - dateWidth;
        } else if (layout == HTClockLayoutSides) {
            // Hai bên chừa bằng nhau để giờ nằm đúng giữa.
            dateWidth = MAX([self widthOf:[self sideText:NO] font:[self sideFont:NO]], [self widthOf:[self sideText:YES] font:[self sideFont:YES]]);
            room = full - 2 * (dateWidth + 10);
        }
        CGFloat wide = [label.text sizeWithAttributes:@{NSFontAttributeName: font}].width;
        room = MAX(110, room);
        if (wide > room) font = [font fontWithSize:floor(font.pointSize * room / wide)];
    }
    CGPoint inContainer = [self originOf:timeView in:container];

    // Mép trên của chữ số giữ nguyên chỗ cũ, đồng hồ to ra thì nở xuống dưới.
    CGFloat baseTop = (baseHeight - base.lineHeight) / 2;
    CGFloat digitTop = baseTop + base.ascender - base.capHeight;
    CGFloat baseBottom = baseTop + base.ascender;
    CGFloat bottom = baseBottom;
    CGFloat glyphTop = font.capHeight, glyphBottom = 0;
    if (compact) [self measure:font top:&glyphTop bottom:&glyphBottom];
    if (custom) {
        objc_setAssociatedObject(label, &kOurFontKey, font, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![label.font isEqual:font]) label.font = font;
        CGSize fit = [label.text sizeWithAttributes:@{NSFontAttributeName: font}];
        CGFloat width = ceil(fit.width) + 8, height = ceil(MAX(fit.height, font.lineHeight));
        CGFloat top = digitTop - (font.ascender - glyphTop);
        CGFloat left = (timeView.bounds.size.width - width) / 2;
        if (compact) {
            CGFloat screenLeft = -inContainer.x - [self originOf:container in:[self coverViewAbove:container]].x;
            left = screenLeft + (layout == HTClockLayoutLeft ? kCompactMargin - 4 : ([self coverViewAbove:container].bounds.size.width - width) / 2);
        }
        CGRect frame = CGRectMake(left, top, width, height);
        if ([label respondsToSelector:@selector(setTextAlignment:)]) label.textAlignment = NSTextAlignmentCenter;
        if (fabs(frame.origin.x - label.frame.origin.x) + fabs(frame.origin.y - label.frame.origin.y)
            + fabs(frame.size.width - label.frame.size.width) + fabs(frame.size.height - label.frame.size.height) > 1) label.frame = frame;
        bottom = digitTop + glyphTop - glyphBottom;
    } else if (ours) {
        objc_setAssociatedObject(label, &kOurFontKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        label.font = base;
        [timeView setNeedsLayout];
    }

    // Dời cả cụm bằng sublayerTransform: iOS tính lại bố cục cũng không làm mất.
    CGFloat offset = HTPrefs.enabled ? HTPrefs.clockOffset : 0;
    if (compact) {
        // Nhớ vị trí gốc của cụm đồng hồ lúc đứng yên, bỏ qua lúc iOS đang trượt màn hình khóa.
        static CGFloat containerTop = 0;
        CGFloat now = [self originOf:container in:[self coverViewAbove:container]].y;
        if (now >= -1 && now <= 160 && container.layer.animationKeys.count == 0) containerTop = now;
        offset = HTPrefs.clockTop + (HTPrefs.clockGlass ? kGlassPad : 0) - (containerTop + inContainer.y + digitTop);
    }
    CATransform3D transform = CATransform3DMakeTranslation(0, offset, 0);
    if (!CATransform3DEqualToTransform(container.layer.sublayerTransform, transform)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        container.layer.sublayerTransform = transform;
        [CATransaction commit];
    }

    if (compact) {
        CGFloat clockRight = kCompactMargin - 4 + label.bounds.size.width, digits = bottom - digitTop;
        CGFloat middle = inContainer.y + (digitTop + bottom) / 2;
        // Phần chữ có thể cao hơn chữ số (thò đều trên dưới) hoặc nằm hẳn bên dưới.
        CGFloat above = 0, below = 0;
        if (layout == HTClockLayoutLine) below = 8 + [self placeLineIn:container top:inContainer.y + bottom + 8];
        else {
            CGFloat height = layout == HTClockLayoutSides ? [self placeSidesIn:container width:dateWidth middle:middle]
                : [self placeCompactIn:container left:clockRight + kCompactGap - 4 width:dateWidth middle:middle];
            above = below = MAX(0, height - digits) / 2;
        }
        CGFloat pad = HTPrefs.clockGlass ? kGlassPad : 0;
        CGFloat blockBottom = HTPrefs.clockTop + pad + digits + below + pad;
        NSMutableArray<NSValue *> *frames = [NSMutableArray array];
        if (HTPrefs.clockGlass) {
            CGFloat shift = [self originOf:container in:[self coverViewAbove:container]].x;
            CGFloat edge = 8 - shift, width = container.bounds.size.width + 2 * shift - 16;
            CGRect whole = CGRectMake(edge, inContainer.y + digitTop - above - pad, width, digits + above + below + 2 * pad);
            if (HTPrefs.clockGlass == 1 || layout != HTClockLayoutLeft) [frames addObject:@(whole)];
            else {
                CGFloat split = clockRight + kCompactGap / 2 - 2 - 8;       // giữa giờ và ngày
                CGRect left, right;
                CGRectDivide(whole, &left, &right, split, CGRectMinXEdge);
                left.size.width -= 2.5;
                right.origin.x += 2.5; right.size.width -= 2.5;
                [frames addObject:@(left)];
                [frames addObject:@(right)];
            }
        }
        [self placeGlassIn:container frames:frames];
        if (fabs(blockBottom - sCompactBottom) > 0.5) {
            sCompactBottom = blockBottom;
            if (sOnChange) sOnChange();
        }
        return;
    }
    [sDateLabel removeFromSuperview];
    [self placeGlassIn:container frames:@[]];
    if (sCompactBottom > 0) {
        sCompactBottom = 0;
        if (sOnChange) sOnChange();
    }

    CGFloat digitBottom = inContainer.y + bottom;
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

+ (NSString *)compactLunarText {
    NSInteger mode = HTPrefs.lunarMode;
    return mode == 0 ? nil : mode == 1 ? [self longLunar] : [self shortLunar];
}

+ (UILabel *)addLabelTo:(UIView *)container {
    UILabel *label = [UILabel new];
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOpacity = 0.35;
    label.layer.shadowRadius = 3;
    label.layer.shadowOffset = CGSizeMake(0, 1);
    [container addSubview:label];
    return label;
}

// Hai nhãn dùng chung cho các kiểu, đặt lại hết thuộc tính vì kiểu trước có thể đã đổi.
+ (UILabel *)label:(BOOL)lunar in:(UIView *)container {
    UILabel *label = lunar ? sLunarLabel : sDateLabel;
    if (label.superview != container) {
        [label removeFromSuperview];
        label = [self addLabelTo:container];
        if (lunar) sLunarLabel = label; else sDateLabel = label;
    }
    label.numberOfLines = 1;
    label.adjustsFontSizeToFitWidth = NO;
    label.textAlignment = NSTextAlignmentLeft;
    label.textColor = lunar ? HTPrefs.lunarColor : UIColor.whiteColor;
    return label;
}

// Giờ giữa: ngày dương sát lề trái, âm lịch sát lề phải, cân giữa theo chữ số. Trả về chiều cao phần chữ.
+ (CGFloat)placeSidesIn:(UIView *)container width:(CGFloat)width middle:(CGFloat)middle {
    UIView *cover = [self coverViewAbove:container];
    CGFloat shift = [self originOf:container in:cover].x, tallest = 0;
    for (int side = 0; side < 2; side++) {
        BOOL right = side == 1;
        UILabel *label = [self label:right in:container];
        if (right && HTPrefs.lunarMode == 0) label.textColor = UIColor.whiteColor;
        label.numberOfLines = 2;
        label.textAlignment = right ? NSTextAlignmentRight : NSTextAlignmentLeft;
        label.text = [self sideText:right];
        label.font = [self sideFont:right];
        CGFloat height = ceil([label sizeThatFits:CGSizeMake(width + 2, CGFLOAT_MAX)].height);
        CGFloat x = right ? cover.bounds.size.width - kCompactMargin - width - 2 : kCompactMargin;
        label.frame = CGRectMake(x - shift, middle - height / 2, width + 2, height);
        tallest = MAX(tallest, height);
    }
    return tallest;
}

// Giờ giữa: một dòng ngày và âm lịch bên dưới. Trả về chiều cao dòng.
+ (CGFloat)placeLineIn:(UIView *)container top:(CGFloat)top {
    UIView *cover = [self coverViewAbove:container];
    [sLunarLabel removeFromSuperview];
    UILabel *label = [self label:NO in:container];
    UIFont *font = [UIFont systemFontOfSize:HTPrefs.dateSize weight:UIFontWeightSemibold];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:[self dateText]
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: UIColor.whiteColor}];
    if ([self compactLunarText]) {
        NSString *lunar = HTPrefs.lunarMode == 1 ? [NSString stringWithFormat:@"%@ %@", [[self shortLunar] stringByReplacingOccurrencesOfString:@" ÂL" withString:@""],
            [[self longLunar] componentsSeparatedByString:@", "].lastObject] : [self shortLunar];
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  ·  " stringByAppendingString:lunar]
            attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: HTPrefs.lunarColor}]];
    }
    label.attributedText = text;
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.6;
    CGFloat height = ceil(font.lineHeight);
    label.frame = CGRectMake(kCompactMargin - [self originOf:container in:cover].x, top, cover.bounds.size.width - 2 * kCompactMargin, height);
    return height;
}

// Giờ trái: ngày dương và âm lịch hai dòng bên phải giờ, cân giữa theo chiều cao chữ số. Trả về chiều cao hai dòng.
+ (CGFloat)placeCompactIn:(UIView *)container left:(CGFloat)left width:(CGFloat)wanted middle:(CGFloat)middle {
    CGFloat shift = [self originOf:container in:[self coverViewAbove:container]].x;
    CGFloat x = left - shift, width = MIN(wanted, container.bounds.size.width - kCompactMargin - x);
    UILabel *date = [self label:NO in:container];
    date.text = [self dateText];
    date.font = [UIFont systemFontOfSize:HTPrefs.dateSize weight:UIFontWeightSemibold];
    date.adjustsFontSizeToFitWidth = YES;
    date.minimumScaleFactor = 0.6;

    NSString *lunarText = [self compactLunarText];
    UILabel *lunar = nil;
    if (!lunarText) [sLunarLabel removeFromSuperview];
    else {
        lunar = [self label:YES in:container];
        lunar.text = lunarText;
        lunar.font = [UIFont systemFontOfSize:HTPrefs.lunarSize weight:UIFontWeightSemibold];
        lunar.adjustsFontSizeToFitWidth = YES;
        lunar.minimumScaleFactor = 0.6;
    }
    CGFloat dateHeight = ceil(date.font.lineHeight), lunarHeight = lunar ? ceil(lunar.font.lineHeight) : 0;
    CGFloat total = dateHeight + (lunar ? 3 + lunarHeight : 0), y = middle - total / 2;
    date.frame = CGRectMake(x, y, width, dateHeight);
    lunar.frame = CGRectMake(x, y + dateHeight + 3, width, lunarHeight);
    return total;
}

// Trả về chiều cao dòng âm lịch chiếm thêm dưới đồng hồ.
+ (CGFloat)placeLunarIn:(UIView *)container below:(CGFloat)y {
    NSInteger mode = HTPrefs.enabled ? HTPrefs.lunarMode : 0;
    UILabel *label = sLunarLabel;
    if (mode != 1 && mode != 2) {
        [label removeFromSuperview];
        return 0;
    }
    label = [self label:YES in:container];
    label.textAlignment = NSTextAlignmentCenter;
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
    // Kiểu gọn có dòng ngày riêng nên ẩn dòng ngày gốc.
    BOOL hiddenByUs = objc_getAssociatedObject(label, &kDateHiddenKey) != nil;
    if ([self compact]) {
        label.hidden = YES;
        if (!hiddenByUs) objc_setAssociatedObject(label, &kDateHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (hiddenByUs) {
        label.hidden = NO;
        objc_setAssociatedObject(label, &kDateHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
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
