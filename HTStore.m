#import "HTStore.h"
#import "HTColor.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

id HTGet(id object, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!object || ![object respondsToSelector:selector]) return nil;
    NSMethodSignature *signature = [object methodSignatureForSelector:selector];
    if (signature.numberOfArguments != 2 || signature.methodReturnType[0] != '@') return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

id HTIvar(id object, const char *name) {
    if (!object) return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar) return nil;
    const char *type = ivar_getTypeEncoding(ivar);
    return (type && type[0] == '@') ? object_getIvar(object, ivar) : nil;
}

NSString *HTString(id value) {
    if ([value isKindOfClass:NSAttributedString.class]) value = [value string];
    return ([value isKindOfClass:NSString.class] && [value length]) ? value : nil;
}

#pragma mark - Cài đặt

static BOOL sEnabled = YES, sAlwaysShow = NO, sFullWidth = YES, sGroupSender = YES, sAutoExpand = YES, sShadow = YES, sOTP = YES;
static CGFloat sIconScale = 0.7, sTopOffset = 222;
static NSInteger sStyle = HTCardStyleLine, sLines = 3, sRowMode = 1;
static CGFloat sListBottom = 142;
static UIColor *sTitleColor, *sLunarColor;
static NSInteger sFeedMode = 2, sFeedLimit = 20, sClockFont, sLunarMode = 1;
static BOOL sKeypad = YES, sAlwaysPins = YES, sDimPins = NO;
static CGFloat sKeypadBottom = 68, sClockScale = 1, sClockOffset, sLunarSize = 17, sClockTop = 76, sDateSize = 17;
static NSInteger sClockGlass = 0;
static CGFloat sClockGlassCorner = 26, sClockGlassDark = 0.15, sCardGap = 10;
static BOOL sAutoSpace = YES, sShowPin = YES;
static NSInteger sClockLayout = HTClockLayoutSides;
static BOOL sHideHint = YES;
static NSString *sClockFontName, *sCardColor;
static NSInteger sCardFill = 1;
static BOOL sLiquidAll = NO, sLiquidReal = YES;
static CGFloat sLiquidBend = 34, sLiquidBlur = 4, sLiquidDark = 0.22, sLiquidRim = 0.45, sLiquidCorner = 26, sLiquidIconCorner = 0.22;
static CGFloat sCardOpacity = 0.45;
static BOOL sCardBorder = YES;
static NSArray<NSString *> *sPins;
static HTFilter *sFilter;
static CGFloat sTitleSize = 16, sBodySize = 14, sCardIconScale = 1, sIconCorner = 0.12, sCardCorner = 10;

@implementation HTPrefs

+ (NSNumber *)number:(NSString *)key {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.htpn.tbaohtpn")));
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

+ (CGFloat)value:(NSString *)key fallback:(CGFloat)fallback min:(CGFloat)min max:(CGFloat)max {
    NSNumber *number = [self number:key];
    return number ? MIN(MAX(number.doubleValue, min), max) : fallback;
}

+ (void)reload {
    CFPreferencesAppSynchronize(CFSTR("com.htpn.tbaohtpn"));
    sEnabled = [([self number:@"enabled"] ?: @YES) boolValue];
    // Bản cũ dùng công tắc "privacy": tắt nghĩa là luôn hiện.
    NSNumber *show = [self number:@"showContent"];
    sAlwaysShow = show ? show.integerValue == 1 : ![([self number:@"privacy"] ?: @YES) boolValue];
    sFullWidth = [([self number:@"fullWidth"] ?: @YES) boolValue];
    sGroupSender = [([self number:@"groupSender"] ?: @YES) boolValue];
    sRowMode = lround([self value:@"rowMode" fallback:1 min:0 max:2]);
    sListBottom = [self value:@"listBottom" fallback:142 min:90 max:320];
    id pins = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("pinned"), CFSTR("com.htpn.tbaohtpn")));
    NSMutableArray *valid = [NSMutableArray array];
    if ([pins isKindOfClass:NSArray.class]) for (id pin in pins) if ([pin isKindOfClass:NSString.class]) [valid addObject:pin];
    sPins = valid.copy;
    sTitleColor = [self readTitleColor];
    [self readFilter];
    sFeedMode = lround([self value:@"feedMode" fallback:2 min:0 max:2]);
    sFeedLimit = lround([self value:@"feedLimit" fallback:20 min:5 max:50]);
    sCardFill = lround([self value:@"cardFill" fallback:1 min:0 max:2]);
    sCardOpacity = [self value:@"cardOpacity" fallback:45 min:10 max:90] / 100;
    sCardBorder = [([self number:@"cardBorder"] ?: @YES) boolValue];
    sCardColor = [self string:@"cardColor"];
    sDimPins = [([self number:@"dimPins"] ?: @NO) boolValue];
    sAlwaysPins = [([self number:@"alwaysPins"] ?: @YES) boolValue];
    sKeypad = [([self number:@"keypad"] ?: @YES) boolValue];
    sKeypadBottom = [self value:@"keypadBottom" fallback:68 min:40 max:220];
    sClockFont = lround([self value:@"clockFont" fallback:0 min:0 max:7]);
    sClockFontName = [self string:@"clockFontName"];
    sClockScale = [self value:@"clockPercent" fallback:100 min:50 max:150] / 100;
    sClockOffset = [self value:@"clockOffset" fallback:0 min:-40 max:300];
    sClockLayout = lround([self value:@"clockLayout" fallback:HTClockLayoutSides min:0 max:3]);
    sClockGlass = lround([self value:@"clockGlass" fallback:0 min:0 max:2]);
    sClockGlassCorner = [self value:@"clockGlassCorner" fallback:26 min:0 max:40];
    sClockGlassDark = [self value:@"clockGlassDark" fallback:15 min:0 max:80] / 100;
    sAutoSpace = [([self number:@"autoSpace"] ?: @YES) boolValue];
    sCardGap = [self value:@"cardGap" fallback:10 min:4 max:24];
    sShowPin = [([self number:@"showPin"] ?: @YES) boolValue];
    sClockTop = [self value:@"clockTop" fallback:76 min:40 max:200];
    sDateSize = [self value:@"dateSize" fallback:17 min:11 max:26];
    sHideHint = [([self number:@"hideHint"] ?: @YES) boolValue];
    sLunarMode = lround([self value:@"lunarMode" fallback:1 min:0 max:3]);
    sLunarSize = [self value:@"lunarSize" fallback:17 min:11 max:28];
    NSInteger lunarColor = lround([self value:@"lunarColor" fallback:2 min:1 max:9]);
    sLunarColor = HTColorFromHex([self presetColors][lunarColor]);
    sLines = lround([self value:@"lines" fallback:3 min:2 max:10]);
    sTitleSize = round([self value:@"titleSize" fallback:16 min:12 max:22]);
    sBodySize = round([self value:@"bodySize" fallback:14 min:11 max:18]);
    sCardIconScale = [self value:@"cardIconPercent" fallback:100 min:60 max:150] / 100;
    sIconCorner = [self value:@"iconCorner" fallback:12 min:0 max:50] / 100;
    sCardCorner = [self value:@"cardCorner" fallback:10 min:0 max:24];
    sAutoExpand = [([self number:@"autoExpand"] ?: @YES) boolValue];
    sShadow = [([self number:@"shadow"] ?: @YES) boolValue];
    sIconScale = MIN(MAX([([self number:@"iconPercent"] ?: @70) doubleValue], 60), 100) / 100.0;
    sStyle = MIN(MAX([([self number:@"style"] ?: @0) integerValue], HTCardStyleLine), HTCardStyleLiquid);
    sLiquidAll = [([self number:@"liquidAll"] ?: @NO) boolValue];
    sLiquidReal = lround([self value:@"liquidKind" fallback:1 min:0 max:1]) == 1;
    sLiquidBend = [self value:@"liquidBend" fallback:34 min:0 max:60];
    sLiquidBlur = [self value:@"liquidBlur" fallback:4 min:0 max:16];
    sLiquidDark = [self value:@"liquidDark" fallback:22 min:0 max:80] / 100;
    sLiquidCorner = [self value:@"liquidCorner" fallback:26 min:0 max:40];
    sLiquidIconCorner = [self value:@"liquidIconCorner" fallback:22 min:0 max:50] / 100;
    sLiquidRim = [self value:@"liquidRim" fallback:45 min:0 max:100] / 100;
    sOTP = [([self number:@"otp"] ?: @YES) boolValue];
    sTopOffset = MIN(MAX([([self number:@"topOffset"] ?: @222) doubleValue], 120), 500);
}

+ (BOOL)enabled { return sEnabled; }
+ (BOOL)alwaysShow { return sAlwaysShow; }
+ (BOOL)fullWidth { return sFullWidth; }
+ (UIColor *)titleColor { return sTitleColor; }
+ (NSInteger)feedMode { return sFeedMode; }
+ (BOOL)alwaysPins { return sAlwaysPins; }
+ (BOOL)dimPins { return sDimPins; }
+ (NSInteger)feedLimit { return sFeedLimit; }
+ (BOOL)keypad { return sKeypad; }
+ (CGFloat)keypadBottom { return sKeypadBottom; }
+ (NSInteger)clockFont { return sClockFont; }
+ (NSString *)clockFontName { return sClockFontName; }
+ (CGFloat)clockScale { return sClockScale; }
+ (CGFloat)clockOffset { return sClockOffset; }
+ (NSInteger)clockLayout { return sClockLayout; }
+ (BOOL)clockCompact { return sClockLayout != HTClockLayoutOriginal; }
+ (CGFloat)clockTop { return sClockTop; }
+ (NSInteger)clockGlass { return sClockGlass; }
+ (CGFloat)clockGlassCorner { return sClockGlassCorner; }
+ (CGFloat)clockGlassDark { return sClockGlassDark; }
+ (BOOL)autoSpace { return sAutoSpace; }
+ (CGFloat)cardGap { return sCardGap; }
+ (BOOL)showPin { return sShowPin; }
+ (CGFloat)dateSize { return sDateSize; }
+ (BOOL)hideHint { return sHideHint; }
+ (NSInteger)lunarMode { return sLunarMode; }
+ (CGFloat)lunarSize { return sLunarSize; }
+ (UIColor *)lunarColor { return sLunarColor ?: UIColor.whiteColor; }

+ (NSString *)string:(NSString *)key {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.htpn.tbaohtpn")));
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length ? text : nil;
}

+ (NSArray<NSString *> *)presetColors {
    return @[@"", @"FFFFFF", @"FFD60A", @"FF9F0A", @"FF6961", @"FF7EB6", @"C39BFF", @"64B5FF", @"5EEAD4", @"6EE787"];
}

+ (UIColor *)readTitleColor {
    NSArray<NSString *> *presets = [self presetColors];
    NSInteger index = [self number:@"titleColor"].integerValue;
    if (index > 0 && index < (NSInteger)presets.count) return HTColorFromHex(presets[index]);
    if (index != (NSInteger)presets.count) return nil;      // mục cuối là mã tự nhập
    id text = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("titleHex"), CFSTR("com.htpn.tbaohtpn")));
    return [text isKindOfClass:NSString.class] ? HTColorFromHex(text) : nil;    // mã sai thì về màu app
}

+ (NSInteger)lines { return sLines; }
+ (BOOL)groupSender { return sGroupSender; }
+ (NSInteger)rowMode { return sRowMode; }
+ (CGFloat)listBottom { return sListBottom; }
+ (NSArray<NSString *> *)pins { return sPins ?: @[]; }

+ (HTFilter *)filter {
    @synchronized (HTFilter.class) { return sFilter; }
}

+ (void)readFilter {
    id rules = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("filterRules"), CFSTR("com.htpn.tbaohtpn")));
    id ownWords = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("filterOwnWords"), CFSTR("com.htpn.tbaohtpn")));
    id strict = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("filterStrict"), CFSTR("com.htpn.tbaohtpn")));
    HTFilter *filter = [[HTFilter alloc] initWithMode:lround([self value:@"filterMode" fallback:HTFilterGather min:0 max:3])
                                             prefixes:[self string:@"filterPrefixes"] ?: @"Cộng đồng:"
                                                words:[self string:@"filterWords"] rules:rules
                                             ownWords:ownWords strict:strict];
    @synchronized (HTFilter.class) { sFilter = filter; }
}

+ (void)saveFilter:(NSString *)key value:(id)value {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CFSTR("com.htpn.tbaohtpn"));
    CFPreferencesAppSynchronize(CFSTR("com.htpn.tbaohtpn"));
    [self readFilter];
}

+ (void)setFilterMode:(HTFilterMode)mode { [self saveFilter:@"filterMode" value:@(mode)]; }

+ (void)setFilterMode:(HTFilterMode)mode section:(NSString *)section title:(NSString *)title {
    [self saveFilter:@"filterRules" value:[self.filter rulesBySetting:mode section:section title:title]];
}

+ (void)savePins:(NSArray<NSString *> *)pins {
    sPins = pins.copy;
    CFPreferencesSetAppValue(CFSTR("pinned"), (__bridge CFArrayRef)sPins, CFSTR("com.htpn.tbaohtpn"));
    CFPreferencesAppSynchronize(CFSTR("com.htpn.tbaohtpn"));
}

+ (void)togglePin:(NSString *)section {
    if (!section) return;
    NSMutableArray *pins = self.pins.mutableCopy;
    if ([pins containsObject:section]) [pins removeObject:section]; else [pins addObject:section];
    [self savePins:pins];
}

+ (void)swapPin:(NSString *)first with:(NSString *)second {
    NSMutableArray *pins = self.pins.mutableCopy;
    NSUInteger a = [pins indexOfObject:first], b = [pins indexOfObject:second];
    if (a == NSNotFound || b == NSNotFound) return;
    [pins exchangeObjectAtIndex:a withObjectAtIndex:b];
    [self savePins:pins];
}
+ (CGFloat)titleSize { return sTitleSize; }
+ (CGFloat)bodySize { return sBodySize; }
+ (CGFloat)cardIconScale { return sCardIconScale; }
// Kính lỏng có độ bo riêng, tách khỏi các kiểu thẻ thường.
+ (CGFloat)iconCorner { return self.liquid ? sLiquidIconCorner : sIconCorner; }
+ (CGFloat)cardCorner { return self.liquid ? sLiquidCorner : sCardCorner; }
+ (NSInteger)cardFill { return sCardFill; }
+ (CGFloat)cardOpacity { return sCardOpacity; }
+ (BOOL)cardBorder { return sCardBorder; }
+ (BOOL)liquid { return sLiquidAll || sStyle == HTCardStyleLiquid; }
+ (BOOL)liquidReal { return sLiquidReal; }
+ (CGFloat)liquidBend { return sLiquidBend; }
+ (CGFloat)liquidBlur { return sLiquidBlur; }
+ (CGFloat)liquidDark { return sLiquidDark; }
+ (CGFloat)liquidRim { return sLiquidRim; }
+ (NSString *)cardColor { return sCardColor; }
+ (BOOL)autoExpand { return sAutoExpand; }
+ (BOOL)shadow { return sShadow; }
+ (CGFloat)iconScale { return sIconScale; }
+ (BOOL)otp { return sOTP; }
+ (NSInteger)style { return sStyle; }
+ (CGFloat)topOffset { return sTopOffset; }

@end

#pragma mark - Dữ liệu

@implementation HTGroup
@end

@interface HTStore ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *requests;    // khóa -> request
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray *> *appInfo;  // section -> @[tên, icon, màu, icon vuông]
@end

@implementation HTStore

+ (instancetype)shared {
    static HTStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [HTStore new];
        store.requests = [NSMutableDictionary dictionary];
        store.appInfo = [NSMutableDictionary dictionary];
    });
    return store;
}

- (NSString *)sectionOf:(id)request {
    return HTString(HTGet(request, @"sectionIdentifier")) ?: @"?";
}

- (NSString *)keyOf:(id)request {
    NSString *identifier = HTString(HTGet(request, @"notificationIdentifier"));
    return identifier ? [NSString stringWithFormat:@"%@|%@", [self sectionOf:request], identifier] : nil;
}

- (NSDate *)dateOf:(id)request {
    id date = HTGet(request, @"timestamp");
    return [date isKindOfClass:NSDate.class] ? date : NSDate.distantPast;
}

- (BOOL)contains:(id)request {
    NSString *key = [self keyOf:request];
    return key && self.requests[key] != nil;
}

- (void)add:(id)request {
    NSString *key = [self keyOf:request];
    if (!key) return;       // không nhận diện được: để iOS tự hiện như gốc
    BOOL isNew = self.requests[key] == nil;
    self.requests[key] = request;
    BOOL recent = fabs([self dateOf:request].timeIntervalSinceNow) < 10;
    if (self.onChange) self.onChange(isNew && recent && [HTStore filterModeFor:request] == HTFilterOff ? [self sectionOf:request] : nil);
}

- (void)replace:(id)request {
    NSString *key = [self keyOf:request];
    if (!key || !self.requests[key]) return;
    self.requests[key] = request;
    if (self.onChange) self.onChange(nil);
}

- (void)remove:(id)request {
    NSString *key = [self keyOf:request];
    if (!key || !self.requests[key]) return;
    [self.requests removeObjectForKey:key];
    if (self.onChange) self.onChange(nil);
}

- (void)syncWith:(NSArray *)requests {
    NSMutableDictionary<NSString *, id> *fresh = [NSMutableDictionary dictionary];
    NSString *newSection = nil;
    BOOL changed = NO;
    for (id request in requests) {
        NSString *key = [self keyOf:request];
        if (!key || fresh[key]) continue;
        fresh[key] = request;
        id old = self.requests[key];
        if (old != request) changed = YES;
        if (!old && fabs([self dateOf:request].timeIntervalSinceNow) < 10 && [HTStore filterModeFor:request] == HTFilterOff) newSection = [self sectionOf:request];
    }
    if (!changed && fresh.count == self.requests.count) return;
    self.requests = fresh;
    if (self.onChange) self.onChange(newSection);
}

- (NSUInteger)requestCount { return self.requests.count; }

+ (HTFilterMode)rawModeFor:(id)request filter:(HTFilter *)filter {
    return [filter modeFor:HTString(HTGet(request, @"sectionIdentifier")) title:HTString(HTGet(HTGet(request, @"content"), @"title"))];
}

+ (NSString *)wordFor:(id)request filter:(HTFilter *)filter {
    id content = HTGet(request, @"content");
    NSMutableArray *parts = [NSMutableArray array];
    // Không xét tên nhóm, nếu không cả nhóm sẽ lọt lưới.
    for (NSString *name in @[@"subtitle", @"message"]) {
        NSString *part = HTString(HTGet(content, name));
        if (part) [parts addObject:part];
    }
    return [filter wordInText:[parts componentsJoinedByString:@"\n"] section:HTString(HTGet(request, @"sectionIdentifier"))
                        title:HTString(HTGet(content, @"title"))];
}

+ (HTFilterMode)filterModeFor:(id)request {
    HTFilter *filter = HTPrefs.filter;
    HTFilterMode mode = [self rawModeFor:request filter:filter];
    return mode != HTFilterOff && [self wordFor:request filter:filter] ? HTFilterOff : mode;
}

+ (NSString *)rescueWordFor:(id)request {
    HTFilter *filter = HTPrefs.filter;
    return [self rawModeFor:request filter:filter] != HTFilterOff ? [self wordFor:request filter:filter] : nil;
}

- (HTGroup *)groupFor:(NSString *)section request:(id)request {
    NSArray *info = [self infoFor:section request:request];
    HTGroup *group = [HTGroup new];
    group.section = section;
    group.requests = [NSMutableArray array];
    group.name = info[0];
    group.icon = info[1];
    group.color = info[2];
    group.squareIcon = info[3];
    return group;
}

- (NSArray<HTGroup *> *)groups {
    NSArray *sorted = [self.requests.allValues sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        return [[self dateOf:b] compare:[self dateOf:a]];
    }];
    NSMutableArray<HTGroup *> *groups = [NSMutableArray array];
    NSMutableDictionary<NSString *, HTGroup *> *bySection = [NSMutableDictionary dictionary];
    for (id request in sorted) {
        if ([HTStore filterModeFor:request] == HTFilterBlock) continue;     // không hiện, không đếm
        NSString *section = [self sectionOf:request];
        HTGroup *group = bySection[section];
        if (!group) {
            group = [self groupFor:section request:request];
            bySection[section] = group;
            [groups addObject:group];
        }
        [group.requests addObject:request];
    }
    // App ghim đứng đầu theo thứ tự đã xếp; còn lại giữ thứ tự mới nhất trước.
    NSMutableArray<HTGroup *> *ordered = [NSMutableArray array];
    for (NSString *pin in HTPrefs.pins) {
        HTGroup *group = bySection[pin];
        if (!group && HTPrefs.alwaysPins) {
            group = [self groupFor:pin request:nil];
            if ([group.name isEqualToString:pin]) {     // không lấy được tên: app đã gỡ
                [self.appInfo removeObjectForKey:pin];
                continue;
            }
            bySection[pin] = group;
        }
        if (!group || group.pinned) continue;
        group.pinned = YES;
        [ordered addObject:group];
    }
    for (HTGroup *group in groups) if (!group.pinned) [ordered addObject:group];
    return ordered;
}

- (NSArray *)infoFor:(NSString *)section request:(id)request {
    NSArray *cached = self.appInfo[section];
    if (cached) return cached;

    id content = HTGet(request, @"content");
    NSString *name = nil;
    Class proxyClass = objc_getClass("LSApplicationProxy");
    SEL proxySelector = NSSelectorFromString(@"applicationProxyForIdentifier:");
    if ([proxyClass respondsToSelector:proxySelector]) {
        id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyClass, proxySelector, section);
        name = HTString(HTGet(proxy, @"localizedName"));
    }
    name = name ?: HTString(HTGet(content, @"header")) ?: HTString(HTGet(content, @"defaultHeader")) ?: section;

    UIImage *icon = nil;
    SEL iconSelector = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    if ([UIImage respondsToSelector:iconSelector]) {
        icon = ((UIImage *(*)(id, SEL, id, int, CGFloat))objc_msgSend)(UIImage.class, iconSelector, section, 2, UIScreen.mainScreen.scale);
    }
    if (!icon) icon = HTGet(content, @"icon");
    if (![icon isKindOfClass:UIImage.class]) icon = [UIImage systemImageNamed:@"bell.badge.fill"];

    NSArray *info = @[name, icon ?: [UIImage new], [HTStore colorOfIcon:icon], [HTStore squareIconFor:section icon:icon]];
    self.appInfo[section] = info;
    return info;
}

// iOS trả icon đã bo góc sẵn. Xin bản chưa bo; không có thì phóng nhẹ để góc bo nằm ngoài khung.
+ (UIImage *)squareIconFor:(NSString *)section icon:(UIImage *)icon {
    if (!icon) return [UIImage new];
    if (icon.isSymbolImage) return icon;
    SEL selector = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:roundedCorners:format:scale:");
    if ([UIImage respondsToSelector:selector] && [UIImage methodSignatureForSelector:selector].numberOfArguments == 6) {
        UIImage *square = ((UIImage *(*)(id, SEL, id, BOOL, int, CGFloat))objc_msgSend)(UIImage.class, selector, section, NO, 2, UIScreen.mainScreen.scale);
        if ([square isKindOfClass:UIImage.class] && square.size.width > 0) return square;
    }
    CGSize size = icon.size;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [icon drawInRect:CGRectInset(CGRectMake(0, 0, size.width, size.height), -size.width * 0.055, -size.height * 0.055)];
    }];
}

// Màu chủ đạo: gom các điểm ảnh có màu theo sắc độ, lấy nhóm lớn nhất. Icon đen trắng thì trả xám sáng.
+ (UIColor *)colorOfIcon:(UIImage *)icon {
    UIColor *gray = [UIColor colorWithWhite:0.78 alpha:1];
    if (!icon) return gray;
    enum { N = 32, BINS = 24 };
    static uint8_t pixels[N * N * 4];       // chỉ gọi trên main thread
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, N, N, 8, N * 4, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!context) return gray;
    UIGraphicsPushContext(context);
    [icon drawInRect:CGRectMake(0, 0, N, N)];
    UIGraphicsPopContext();
    CGContextRelease(context);

    CGFloat weight[BINS] = {0}, red[BINS] = {0}, green[BINS] = {0}, blue[BINS] = {0};
    int opaque = 0, count[BINS] = {0};
    for (int i = 0; i < N * N; i++) {
        uint8_t *p = pixels + i * 4;
        if (p[3] < 200) continue;
        opaque++;
        CGFloat r = p[0] / 255.0, g = p[1] / 255.0, b = p[2] / 255.0;
        CGFloat high = MAX(r, MAX(g, b)), low = MIN(r, MIN(g, b)), delta = high - low;
        if (high < 0.25 || delta / high < 0.3) continue;    // gần đen, trắng, xám
        CGFloat hue = high == r ? (g - b) / delta : high == g ? 2 + (b - r) / delta : 4 + (r - g) / delta;
        if (hue < 0) hue += 6;
        int bin = MIN((int)(hue / 6 * BINS), BINS - 1);
        CGFloat w = delta;
        weight[bin] += w; red[bin] += r * w; green[bin] += g * w; blue[bin] += b * w;
        count[bin]++;
    }
    int best = 0;
    for (int i = 1; i < BINS; i++) if (weight[i] > weight[best]) best = i;
    if (opaque == 0 || count[best] < opaque * 0.06) return gray;

    CGFloat r = red[best] / weight[best], g = green[best] / weight[best], b = blue[best] / weight[best];
    // Pha thêm trắng tới khi đủ sáng để đọc chữ trên nền thẻ tối.
    for (int i = 0; i < 20 && [self luminanceR:r g:g b:b] < 0.32; i++) {
        r += (1 - r) * 0.08; g += (1 - g) * 0.08; b += (1 - b) * 0.08;
    }
    return [UIColor colorWithRed:r green:g blue:b alpha:1];
}

+ (CGFloat)luminanceR:(CGFloat)r g:(CGFloat)g b:(CGFloat)b {
    return 0.2126 * pow(r, 2.2) + 0.7152 * pow(g, 2.2) + 0.0722 * pow(b, 2.2);
}

#pragma mark Hành động

// Nhờ chính iOS xóa. Danh sách của tweak chỉ đổi khi iOS báo lại là đã xóa.
- (void)clearRequests:(NSArray *)requests {
    self.lastError = nil;
    if (requests.count == 0) return;
    id controller = self.listController;
    id delegate = HTGet(controller, @"delegate");
    SEL selector = NSSelectorFromString(@"notificationStructuredListViewController:requestsClearingNotificationRequests:");
    if (![delegate respondsToSelector:selector]) {
        self.lastError = [NSString stringWithFormat:@"thiếu hàm ở %@", delegate ? NSStringFromClass([delegate class]) : @"(trống)"];
        HTLog(@"Không xóa được: %@ không có %@", [delegate class], NSStringFromSelector(selector));
        return;
    }
    @try {
        ((void (*)(id, SEL, id, id))objc_msgSend)(delegate, selector, controller, requests);
    } @catch (NSException *exception) {
        self.lastError = exception.name;
        HTLog(@"Xóa lỗi: %@", exception);
    }
}

// Mở thông báo. iOS tự hỏi Face ID/mật mã khi cần.
- (void)open:(id)request {
    id controller = self.listController;
    id delegate = HTGet(controller, @"delegate");
    id action = HTGet(request, @"defaultAction");
    SEL selector = NSSelectorFromString(@"notificationStructuredListViewController:requestsExecuteAction:forNotificationRequest:requestAuthentication:withParameters:completion:");
    if (!action || ![delegate respondsToSelector:selector]) {
        HTLog(@"Không mở được: action=%@ delegate=%@", action, [delegate class]);
        return;
    }
    void (^completion)(BOOL) = ^(BOOL success) { HTLog(@"Mở thông báo: %d", success); };
    @try {
        ((void (*)(id, SEL, id, id, id, BOOL, id, id))objc_msgSend)(delegate, selector, controller, action, request, YES, @{}, completion);
    } @catch (NSException *exception) {
        HTLog(@"Mở lỗi: %@", exception);
    }
}

// Mở app như một lối tắt. Máy còn khóa thì iOS tự hỏi Face ID hoặc mật mã trước.
- (void)openApp:(NSString *)bundleID {
    if (!bundleID) return;
    void *handle = dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_LAZY);
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    for (NSString *name in @[@"FBSOpenApplicationOptionKeyPromptUnlockDevice", @"FBSOpenApplicationOptionKeyUnlockDevice"]) {
        NSString *const __unsafe_unretained *key = handle ? (NSString *const __unsafe_unretained *)dlsym(handle, name.UTF8String) : NULL;
        if (key && *key) options[*key] = @YES;
    }
    @try {
        id service = HTGet((id)objc_getClass("FBSSystemService"), @"sharedService");
        SEL open = NSSelectorFromString(@"openApplication:options:withResult:");
        if ([service respondsToSelector:open] && [service methodSignatureForSelector:open].numberOfArguments == 5) {
            void (^result)(NSError *) = ^(NSError *error) { if (error) HTLog(@"Mở %@ lỗi: %@", bundleID, error); };
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(service, open, bundleID, options, result);
            return;
        }
        id workspace = HTGet((id)objc_getClass("LSApplicationWorkspace"), @"defaultWorkspace");
        SEL simple = NSSelectorFromString(@"openApplicationWithBundleID:");
        if ([workspace respondsToSelector:simple]) ((BOOL (*)(id, SEL, id))objc_msgSend)(workspace, simple, bundleID);
        else HTLog(@"THIẾU: không có hàm mở app");
    } @catch (NSException *exception) {
        HTLog(@"Mở %@ lỗi: %@", bundleID, exception);
    }
}

#pragma mark Mã OTP

// Cần có từ khóa về mã xác thực; nếu có nhiều số thì lấy số gần từ khóa nhất.
+ (NSString *)otpInText:(NSString *)text {
    if (text.length == 0 || text.length > 1000) return nil;
    static NSRegularExpression *keyword, *number;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keyword = [NSRegularExpression regularExpressionWithPattern:
            @"\\b(?:otp|passcode|verification|security code|login code|code)\\b|mã (?:otp|xác|bảo mật|đăng nhập|kích hoạt|của bạn|là)|xác (?:thực|minh)|ma (?:otp|xac|bao mat|dang nhap|kich hoat)|验证码|認証コード|인증번호"
            options:NSRegularExpressionCaseInsensitive error:nil];
        number = [NSRegularExpression regularExpressionWithPattern:
            @"(?<![\\d.,/:*#+])(?:\\d{3}[ -]\\d{3}|\\d{4,8})(?!\\d|[ -]\\d|[.,/:]\\d|\\s*(?:đ|vnd|vnđ|usd|%))"
            options:NSRegularExpressionCaseInsensitive error:nil];
    });
    text = text.precomposedStringWithCanonicalMapping;
    NSRange all = NSMakeRange(0, text.length);
    NSArray<NSTextCheckingResult *> *keys = [keyword matchesInString:text options:0 range:all];
    if (keys.count == 0) return nil;
    NSString *best = nil;
    NSInteger bestDistance = NSIntegerMax;
    for (NSTextCheckingResult *match in [number matchesInString:text options:0 range:all]) {
        for (NSTextCheckingResult *key in keys) {
            NSInteger distance = match.range.location >= NSMaxRange(key.range)
                ? (NSInteger)(match.range.location - NSMaxRange(key.range))
                : (NSInteger)(key.range.location - MIN(NSMaxRange(match.range), key.range.location));
            if (distance < bestDistance) {
                bestDistance = distance;
                best = [text substringWithRange:match.range];
            }
        }
    }
    best = [best stringByReplacingOccurrencesOfString:@" " withString:@""];
    return [best stringByReplacingOccurrencesOfString:@"-" withString:@""];
}

#pragma mark Riêng tư

// Chỉ đọc trạng thái khóa, không can thiệp vào xác thực. Không đọc được thì coi như còn khóa.
+ (BOOL)deviceUnlocked {
    static int (*lockState)(CFDictionaryRef);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *handle = dlopen("/System/Library/PrivateFrameworks/MobileKeyBag.framework/MobileKeyBag", RTLD_LAZY);
        if (handle) lockState = (int (*)(CFDictionaryRef))dlsym(handle, "MKBGetDeviceLockState");
    });
    if (!lockState) return NO;
    int state = lockState(NULL);
    return state == 0 || state == 3;    // 0: đã mở khóa, 3: máy không đặt mật mã
}

+ (BOOL)contentHiddenFor:(id)request {
    // Tôn trọng Cài đặt > Thông báo > Hiện bản xem trước > Không bao giờ (giá trị 2).
    id options = HTGet(request, @"options");
    SEL selector = NSSelectorFromString(@"contentPreviewSetting");
    if ([options respondsToSelector:selector]) {
        NSInteger setting = ((NSInteger (*)(id, SEL))objc_msgSend)(options, selector);
        if (setting == 2) return YES;
    }
    return !HTPrefs.alwaysShow && ![self deviceUnlocked];
}

@end
