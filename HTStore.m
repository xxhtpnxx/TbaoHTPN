#import "HTStore.h"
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

static BOOL sEnabled = YES, sPrivacy = YES, sAutoExpand = YES, sShadow = YES;
static CGFloat sIconScale = 0.7, sBottomOffset = 125;

@implementation HTPrefs

+ (NSNumber *)number:(NSString *)key {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.htpn.tbaohtpn")));
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

+ (void)reload {
    CFPreferencesAppSynchronize(CFSTR("com.htpn.tbaohtpn"));
    sEnabled = [([self number:@"enabled"] ?: @YES) boolValue];
    sPrivacy = [([self number:@"privacy"] ?: @YES) boolValue];
    sAutoExpand = [([self number:@"autoExpand"] ?: @YES) boolValue];
    sShadow = [([self number:@"shadow"] ?: @YES) boolValue];
    sIconScale = MIN(MAX([([self number:@"iconPercent"] ?: @70) doubleValue], 60), 100) / 100.0;
    sBottomOffset = MIN(MAX([([self number:@"bottomOffset"] ?: @125) doubleValue], 40), 400);
}

+ (BOOL)enabled { return sEnabled; }
+ (BOOL)privacy { return sPrivacy; }
+ (BOOL)autoExpand { return sAutoExpand; }
+ (BOOL)shadow { return sShadow; }
+ (CGFloat)iconScale { return sIconScale; }
+ (CGFloat)bottomOffset { return sBottomOffset; }

@end

#pragma mark - Dữ liệu

@implementation HTGroup
@end

@interface HTStore ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *requests;    // khóa -> request
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray *> *appInfo;  // section -> @[tên, icon]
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
    if (self.onChange) self.onChange(isNew && recent ? [self sectionOf:request] : nil);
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

- (NSArray<HTGroup *> *)groups {
    NSArray *sorted = [self.requests.allValues sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        return [[self dateOf:b] compare:[self dateOf:a]];
    }];
    NSMutableArray<HTGroup *> *groups = [NSMutableArray array];
    NSMutableDictionary<NSString *, HTGroup *> *bySection = [NSMutableDictionary dictionary];
    for (id request in sorted) {
        NSString *section = [self sectionOf:request];
        HTGroup *group = bySection[section];
        if (!group) {
            group = [HTGroup new];
            group.section = section;
            group.requests = [NSMutableArray array];
            NSArray *info = [self infoFor:section request:request];
            group.name = info[0];
            group.icon = info[1];
            bySection[section] = group;
            [groups addObject:group];
        }
        [group.requests addObject:request];
    }
    return groups;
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

    NSArray *info = @[name, icon ?: [UIImage new]];
    self.appInfo[section] = info;
    return info;
}

#pragma mark Hành động

// Nhờ chính iOS xóa. Danh sách của tweak chỉ đổi khi iOS báo lại là đã xóa.
- (void)clear:(HTGroup *)group {
    id controller = self.listController;
    id delegate = HTGet(controller, @"delegate");
    SEL selector = NSSelectorFromString(@"notificationStructuredListViewController:requestsClearingNotificationRequests:");
    if (![delegate respondsToSelector:selector]) {
        HTLog(@"Không xóa được: %@ không có %@", [delegate class], NSStringFromSelector(selector));
        return;
    }
    NSArray *requests = group.requests.copy;
    @try {
        ((void (*)(id, SEL, id, id))objc_msgSend)(delegate, selector, controller, requests);
    } @catch (NSException *exception) {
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
    return HTPrefs.privacy && ![self deviceUnlocked];
}

@end
