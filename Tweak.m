#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <substrate.h>
#import "HTStore.h"
#import "HTPanel.h"

static HTPanel *sPanel;
static __weak UIViewController *sHost;          // CSCombinedListViewController
static NSHashTable<UIView *> *sCells;           // các ô thông báo gốc đang tồn tại
static NSHashTable<UIView *> *sHeaders;         // dòng "Trung tâm thông báo" và nút X
static BOOL sReady;                             // đủ hook bắt buộc thì tweak mới hoạt động

#pragma mark - Ẩn/hiện danh sách gốc

static id HTRequestOfCell(UIView *cell) {
    id controller = HTGet(cell, @"contentViewController") ?: HTIvar(cell, "_contentViewController");
    return HTGet(controller, @"notificationRequest") ?: HTIvar(controller, "_notificationRequest");
}

// Chỉ hiện lại những view do chính tweak này ẩn.
static void HTSetHidden(UIView *view, BOOL hide) {
    static char key;
    BOOL wasHidden = [objc_getAssociatedObject(view, &key) boolValue];
    if (hide) {
        view.hidden = YES;
        if (!wasHidden) objc_setAssociatedObject(view, &key, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (wasHidden) {
        view.hidden = NO;
        objc_setAssociatedObject(view, &key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// Chỉ ẩn ô gốc khi chắc chắn thông báo đó đang có trong hàng icon.
static void HTUpdateCell(UIView *cell) {
    BOOL hide = NO;
    if (sReady && HTPrefs.enabled && sPanel.window) {
        id request = HTRequestOfCell(cell);
        hide = request && [[HTStore shared] contains:request];
    }
    HTSetHidden(cell, hide);
}

// Hàng icon nằm đúng chỗ dòng "Trung tâm thông báo" nên ẩn dòng đó khi có icon.
static void HTUpdateHeader(UIView *header) {
    HTSetHidden(header, sReady && HTPrefs.enabled && sPanel.window && [HTStore shared].groups.count > 0);
}

static void HTUpdateAllCells(void) {
    for (UIView *cell in sCells.allObjects) HTUpdateCell(cell);
    for (UIView *header in sHeaders.allObjects) HTUpdateHeader(header);
}

#pragma mark - Vị trí

// Hàng icon nằm dưới đồng hồ. Phần bung ra dừng lại phía trên trình phát nhạc (nếu đang hiện)
// hoặc phía trên hai nút đèn pin, camera.
static void HTPositionPanel(void) {
    UIViewController *host = sHost;
    if (!sPanel || !host) return;
    CGRect bounds = host.view.bounds;
    CGFloat inset = HTPrefs.listBottom;

    UIViewController *adjunct = HTIvar(host, "_adjunctListViewController");
    if ([adjunct isKindOfClass:UIViewController.class] && adjunct.isViewLoaded) {
        UIView *view = adjunct.view;
        if (view.window && !view.hidden && view.alpha > 0.01 && view.bounds.size.height > 30) {
            CGRect frame = [view convertRect:view.bounds toView:host.view];
            CGFloat needed = CGRectGetMaxY(bounds) - CGRectGetMinY(frame) + 12;
            if (CGRectGetMinY(frame) > bounds.size.height * 0.45 && needed > inset) inset = needed;
        }
    }
    sPanel.frame = bounds;
    sPanel.topInset = HTPrefs.topOffset;
    sPanel.bottomInset = inset;
}

static void HTRefresh(void) {
    sPanel.hidden = !(sReady && HTPrefs.enabled);
    HTPositionPanel();
    [sPanel reload];
    HTUpdateAllCells();
}

#pragma mark - Hook dữ liệu

static void HTOnMain(dispatch_block_t block) {
    if (NSThread.isMainThread) block(); else dispatch_async(dispatch_get_main_queue(), block);
}

// Trả về void * để giữ nguyên giá trị trả về gốc, dù là void hay BOOL.
#define HT_REQUEST_HOOK(name, action)                                   \
    static void *(*orig_##name)(id, SEL, id);                           \
    static void *hook_##name(id self, SEL _cmd, id request) {           \
        void *result = orig_##name(self, _cmd, request);                \
        HTOnMain(^{                                                     \
            if (![HTStore shared].listController) [HTStore shared].listController = self; \
            [[HTStore shared] action:request];                          \
        });                                                             \
        return result;                                                  \
    }

HT_REQUEST_HOOK(insert, add)
HT_REQUEST_HOOK(modify, replace)
HT_REQUEST_HOOK(remove, remove)

#pragma mark - Hook giao diện

static void (*orig_listDidLoad)(id, SEL);
static void hook_listDidLoad(id self, SEL _cmd) {
    orig_listDidLoad(self, _cmd);
    [HTStore shared].listController = self;
}

static void (*orig_hostDidLoad)(UIViewController *, SEL);
static void hook_hostDidLoad(UIViewController *self, SEL _cmd) {
    orig_hostDidLoad(self, _cmd);
    sHost = self;
    [sPanel removeFromSuperview];
    sPanel = [[HTPanel alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:sPanel];
    HTRefresh();
    HTLog(@"Đã gắn hàng icon vào %@", self.class);
}

static void (*orig_hostLayout)(UIViewController *, SEL);
static void hook_hostLayout(UIViewController *self, SEL _cmd) {
    orig_hostLayout(self, _cmd);
    if (self == sHost) HTPositionPanel();
}

static void (*orig_hostAppear)(UIViewController *, SEL, BOOL);
static void hook_hostAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_hostAppear(self, _cmd, animated);
    if (self != sHost) return;
    [self.view bringSubviewToFront:sPanel];
    HTRefresh();     // cập nhật giờ và trạng thái khóa
}

static void (*orig_hostDisappear)(UIViewController *, SEL, BOOL);
static void hook_hostDisappear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_hostDisappear(self, _cmd, animated);
    if (self == sHost) [sPanel collapse];
}

static void (*orig_cellLayout)(UIView *, SEL);
static void hook_cellLayout(UIView *self, SEL _cmd) {
    orig_cellLayout(self, _cmd);
    [sCells addObject:self];
    HTUpdateCell(self);
}

static void (*orig_headerLayout)(UIView *, SEL);
static void hook_headerLayout(UIView *self, SEL _cmd) {
    orig_headerLayout(self, _cmd);
    [sHeaders addObject:self];
    HTUpdateHeader(self);
}

#pragma mark - Cài hook

// Chỉ hook khi class và hàm có thật với đúng số tham số; thiếu thì ghi log.
static BOOL HTHook(const char *className, NSString *selectorName, unsigned int arguments, IMP hook, void *original) {
    Class cls = objc_getClass(className);
    SEL selector = NSSelectorFromString(selectorName);
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!method || method_getNumberOfArguments(method) != arguments + 2) {
        HTLog(@"THIẾU: -[%s %@]", className, selectorName);
        return NO;
    }
    // Hàm kế thừa: chép vào chính class này trước, để không vô tình hook cả class cha.
    class_addMethod(cls, selector, method_getImplementation(method), method_getTypeEncoding(method));
    MSHookMessageEx(cls, selector, hook, (IMP *)original);
    return YES;
}

__attribute__((constructor)) static void HTInit(void) {
    @autoreleasepool {
        [HTPrefs reload];
        sCells = [NSHashTable weakObjectsHashTable];
        sHeaders = [NSHashTable weakObjectsHashTable];

        const char *list = "NCNotificationStructuredListViewController";
        const char *host = "CSCombinedListViewController";
        BOOL ok = HTHook(list, @"insertNotificationRequest:", 1, (IMP)hook_insert, &orig_insert);
        ok &= HTHook(list, @"removeNotificationRequest:", 1, (IMP)hook_remove, &orig_remove);
        HTHook(list, @"modifyNotificationRequest:", 1, (IMP)hook_modify, &orig_modify);
        HTHook(list, @"viewDidLoad", 0, (IMP)hook_listDidLoad, &orig_listDidLoad);

        ok &= HTHook(host, @"viewDidLoad", 0, (IMP)hook_hostDidLoad, &orig_hostDidLoad);
        HTHook(host, @"viewDidLayoutSubviews", 0, (IMP)hook_hostLayout, &orig_hostLayout);
        HTHook(host, @"viewWillAppear:", 1, (IMP)hook_hostAppear, &orig_hostAppear);
        HTHook(host, @"viewDidDisappear:", 1, (IMP)hook_hostDisappear, &orig_hostDisappear);
        HTHook("NCNotificationListCell", @"layoutSubviews", 0, (IMP)hook_cellLayout, &orig_cellLayout);
        HTHook("NCNotificationListSectionHeaderView", @"layoutSubviews", 0, (IMP)hook_headerLayout, &orig_headerLayout);

        sReady = ok;
        HTLog(@"Khởi động, sẵn sàng = %d", sReady);

        [HTStore shared].onChange = ^(NSString *newSection) {
            // Gộp nhiều thay đổi liên tiếp (ví dụ lúc respring) thành một lần vẽ.
            static BOOL scheduled;
            static NSString *pending;
            if (newSection) pending = newSection;
            if (scheduled) return;
            scheduled = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                scheduled = NO;
                NSString *section = pending;
                pending = nil;
                HTRefresh();
                if (section && HTPrefs.autoExpand && HTPrefs.enabled && sPanel.window) [sPanel flashSection:section];
            });
        };

        int token;
        notify_register_dispatch("com.htpn.tbaohtpn/reload", &token, dispatch_get_main_queue(), ^(int t) {
            [HTPrefs reload];
            HTRefresh();
        });
        // Face ID vừa nhận ra bạn, hoặc máy vừa khóa: vẽ lại để hiện/ẩn nội dung.
        notify_register_dispatch("com.apple.mobile.keybagd.lock_status", &token, dispatch_get_main_queue(), ^(int t) {
            HTRefresh();
        });
    }
}
