#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <substrate.h>
#import "HTStore.h"
#import "HTPanel.h"
#import "HTClock.h"

static HTPanel *sPanel;
static __weak UIViewController *sHost;          // CSCombinedListViewController
static NSHashTable<UIView *> *sCells;           // các ô thông báo gốc đang tồn tại
static NSHashTable<UIView *> *sHeaders;         // dòng "Trung tâm thông báo" và nút X
static NSHashTable<UIView *> *sObstacles;       // nhạc, Live Activity, khung gợi ý... cần né
static BOOL sReady;                             // đủ hook bắt buộc thì tweak mới hoạt động

#pragma mark - Ẩn/hiện danh sách gốc

static id HTRequestOfCell(UIView *cell) {
    id controller = HTGet(cell, @"contentViewController") ?: HTIvar(cell, "_contentViewController");
    return HTGet(controller, @"notificationRequest") ?: HTIvar(controller, "_notificationRequest");
}

static char kHiddenKey;      // đánh dấu view do chính tweak này ẩn

static void HTSetHidden(UIView *view, BOOL hide) {
    BOOL wasHidden = objc_getAssociatedObject(view, &kHiddenKey) != nil;
    if (hide) {
        if (!wasHidden) objc_setAssociatedObject(view, &kHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
    } else if (wasHidden) {
        // Gỡ dấu trước, vì hook setHidden: giữ view ẩn khi còn dấu.
        objc_setAssociatedObject(view, &kHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = NO;
    }
}

static void HTScheduleSync(void);

// Chỉ ẩn ô gốc khi thông báo đó đang có trong hàng icon, hoặc ô chỉ là khung rỗng của xấp thông báo.
static void HTUpdateCell(UIView *cell) {
    BOOL hide = NO;
    if (sReady && HTPrefs.enabled && sPanel.window) {
        HTStore *store = [HTStore shared];
        id request = HTRequestOfCell(cell);
        if (request) {
            hide = [store contains:request];
            if (!hide) HTScheduleSync();        // iOS đang hiện tin mà tweak chưa có: đọc lại danh sách
        } else {
            id controller = HTIvar(cell, "_contentViewController");
            Class noticeClass = objc_getClass("NCNotificationViewController");
            hide = store.requestCount > 0 && (!controller || (noticeClass && [controller isKindOfClass:noticeClass]));
        }
    }
    HTSetHidden(cell, hide);
}

// Hàng icon nằm đúng chỗ dòng "Trung tâm thông báo" nên ẩn dòng đó khi có icon.
static void HTUpdateHeader(UIView *header) {
    HTSetHidden(header, sReady && HTPrefs.enabled && sPanel.window && ([HTStore shared].groups.count > 0 || [HTStore shared].requestCount > 0));
}

static void HTUpdateAllCells(void) {
    for (UIView *cell in sCells.allObjects) HTUpdateCell(cell);
    for (UIView *header in sHeaders.allObjects) HTUpdateHeader(header);
}

#pragma mark - Vị trí

// Hàng icon nằm dưới đồng hồ. Khung nào của iOS đang ở nửa trên thì icon lùi xuống dưới nó,
// khung ở nửa dưới (thường là trình phát nhạc) thì danh sách dừng lại phía trên.
static void HTPositionPanel(void) {
    UIViewController *host = sHost;
    if (!sPanel || !host) return;
    CGRect bounds = host.view.bounds;
    CGFloat height = bounds.size.height;
    // Đồng hồ to ra, dời xuống hay có thêm dòng âm lịch thì hàng icon chạy theo.
    CGFloat clockBottom = HTClock.iconsTop;
    CGFloat top = clockBottom, bottom = HTPrefs.listBottom;

    for (UIView *view in sObstacles.allObjects) {
        if (!view.window || view.window != host.view.window || view.hidden || view.alpha < 0.05) continue;
        CGRect frame = CGRectIntersection([view convertRect:view.bounds toView:host.view], bounds);
        if (CGRectIsNull(frame) || frame.size.height < 30 || frame.size.width < 100 || frame.size.height > height * 0.6) continue;
        if (CGRectGetMidY(frame) < height * 0.45) {
            if (CGRectGetMaxY(frame) > clockBottom - 12) top = MAX(top, CGRectGetMaxY(frame) + 16);
        } else {
            bottom = MAX(bottom, height - CGRectGetMinY(frame) + 12);
        }
    }
    sPanel.frame = bounds;
    sPanel.topInset = MIN(top, height * 0.55);
    sPanel.bottomInset = MIN(bottom, height * 0.6);
}

static void HTSchedulePosition(void) {
    static BOOL scheduled;
    if (scheduled) return;
    scheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        scheduled = NO;
        HTPositionPanel();
    });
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

// Đi theo cấu trúc của iOS 16: danh sách chính > mục > nhóm > thông báo.
static BOOL sUnreadable;     // có nhóm nhưng không đọc được tin bên trong

static void HTCollectSection(id section, NSMutableArray *result, int depth) {
    if (!section || depth > 3) return;
    NSArray *groups = HTIvar(section, "_notificationGroups");
    if ([groups isKindOfClass:NSArray.class]) {
        for (id group in groups.copy) {
            NSArray *requests = HTIvar(group, "_orderedRequests");
            if ([requests isKindOfClass:NSArray.class]) [result addObjectsFromArray:requests.copy];
            else sUnreadable = YES;
        }
    }
    NSArray *children = HTIvar(section, "_sectionLists");
    if ([children isKindOfClass:NSArray.class]) for (id child in children.copy) HTCollectSection(child, result, depth + 1);
}

// Trả nil khi không đọc được cấu trúc; khi đó tweak dựa vào các hook bên dưới.
static NSArray *HTCollectRequests(void) {
    id master = HTIvar([HTStore shared].listController, "_masterList");
    NSArray *sections = HTIvar(master, "_notificationSections");
    if (![sections isKindOfClass:NSArray.class] || sections.count == 0) return nil;
    // Bản tóm tắt theo lịch chưa tới giờ thì iOS chưa hiện, tweak cũng không hiện.
    id upcomingDigest = HTIvar(master, "_upcomingDigestSectionList"), upcomingMissed = HTIvar(master, "_upcomingMissedSectionList");
    NSMutableArray *result = [NSMutableArray array];
    sUnreadable = NO;
    for (id section in sections.copy) {
        if (section != upcomingDigest && section != upcomingMissed) HTCollectSection(section, result, 0);
    }
    return sUnreadable ? nil : result;
}

static void HTSyncNow(void) {
    NSArray *requests = HTCollectRequests();
    if (requests) [[HTStore shared] syncWith:requests];
}

static void HTScheduleSync(void) {
    static BOOL scheduled;
    if (scheduled) return;
    scheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        scheduled = NO;
        HTSyncNow();
    });
}

// iOS có thể xếp thông báo vào nhóm trễ một nhịp nên đọc lại lần nữa sau 1 giây.
static void HTListChanged(void) {
    HTScheduleSync();
    static BOOL late;
    if (late) return;
    late = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        late = NO;
        HTSyncNow();
    });
}

// Trả về void * để giữ nguyên giá trị trả về gốc, dù là void hay BOOL.
#define HT_REQUEST_HOOK(name, action)                                   \
    static void *(*orig_##name)(id, SEL, id);                           \
    static void *hook_##name(id self, SEL _cmd, id request) {           \
        void *result = orig_##name(self, _cmd, request);                \
        HTOnMain(^{                                                     \
            if (![HTStore shared].listController) [HTStore shared].listController = self; \
            if (!HTCollectRequests()) [[HTStore shared] action:request]; \
            HTListChanged();                                            \
        });                                                             \
        return result;                                                  \
    }

HT_REQUEST_HOOK(insert, add)
HT_REQUEST_HOOK(modify, replace)
HT_REQUEST_HOOK(remove, remove)

// Tin mới có thể đi thẳng vào từng nhóm, không qua các hàm trên.
#define HT_GROUP_HOOK(name)                                             \
    static void *(*orig_##name)(id, SEL, id);                           \
    static void *hook_##name(id self, SEL _cmd, id request) {           \
        void *result = orig_##name(self, _cmd, request);                \
        HTOnMain(^{ HTListChanged(); });                                \
        return result;                                                  \
    }

HT_GROUP_HOOK(groupInsert)
HT_GROUP_HOOK(groupModify)
HT_GROUP_HOOK(groupRemove)

#pragma mark - Chặn hẳn tin nhóm

// Bỏ thông báo ngay cửa vào của SpringBoard, trước khi iOS phát tiếng, rung hay sáng màn hình.
// Mọi trường hợp không chắc chắn thì cho đi qua như gốc.
static BOOL HTShouldBlock(id request) {
    @try {
        if (!sReady || !HTPrefs.enabled || !request) return NO;
        return [HTStore filterModeFor:request] == HTFilterBlock;
    } @catch (NSException *exception) {
        HTLog(@"Bộ lọc lỗi: %@", exception);
        return NO;
    }
}

static void *(*orig_post)(id, SEL, id);
static void *hook_post(id self, SEL _cmd, id request) {
    if (!HTShouldBlock(request)) return orig_post(self, _cmd, request);
    HTOnMain(^{ HTPanel.blockedCount++; });
    return NULL;
}

// Tin đã chặn mà app sửa lại nội dung: cũng bỏ, để không lọt vào bằng đường này.
static void *(*orig_postModify)(id, SEL, id);
static void *hook_postModify(id self, SEL _cmd, id request) {
    return HTShouldBlock(request) ? NULL : orig_postModify(self, _cmd, request);
}

#pragma mark - Hook giao diện

static void (*orig_listDidLoad)(id, SEL);
static void hook_listDidLoad(id self, SEL _cmd) {
    orig_listDidLoad(self, _cmd);
    [HTStore shared].listController = self;
}

static UIViewController *HTCoverController(void) {
    Class cover = objc_getClass("CSCoverSheetViewController");
    for (UIResponder *next = sHost; next && cover; next = next.nextResponder) {
        if ([next isKindOfClass:cover]) return (UIViewController *)next;
    }
    return nil;
}

// Cử chỉ đổi hình nền nằm ở màn hình khóa bao ngoài host.
static UIGestureRecognizer *HTWallpaperGesture(void) {
    id gesture = HTIvar(HTCoverController(), "_posterSwitcherGestureRecognizer");
    return [gesture isKindOfClass:UIGestureRecognizer.class] ? gesture : nil;
}

static BOOL HTTakes(id object, SEL selector, NSUInteger arguments) {
    return [object respondsToSelector:selector] && [object methodSignatureForSelector:selector].numberOfArguments == arguments + 2;
}

// Chỉ nhờ iOS hiện màn hình nhập mật mã của chính nó; tweak không vẽ bàn phím và không thấy mật mã.
static void HTShowPasscode(void) {
    @try {
        id cover = HTCoverController();
        SEL full = NSSelectorFromString(@"setPasscodeLockVisible:animated:completion:");
        SEL brief = NSSelectorFromString(@"setPasscodeLockVisible:animated:");
        if (![HTStore deviceUnlocked]) {
            if (HTTakes(cover, full, 3)) {
                ((void (*)(id, SEL, BOOL, BOOL, id))objc_msgSend)(cover, full, YES, YES, nil);
                return;
            }
            if (HTTakes(cover, brief, 2)) {
                ((void (*)(id, SEL, BOOL, BOOL))objc_msgSend)(cover, brief, YES, YES);
                return;
            }
        }
        // Đã nhận Face ID thì vào máy luôn; còn khóa thì iOS tự hỏi mật mã.
        Class managerClass = objc_getClass("SBLockScreenManager");
        id manager = HTGet((id)managerClass, @"sharedInstance");
        SEL unlock = NSSelectorFromString(@"unlockUIFromSource:withOptions:");
        if (HTTakes(manager, unlock, 2)) {
            ((BOOL (*)(id, SEL, int, id))objc_msgSend)(manager, unlock, 17, nil);
            return;
        }
        HTLog(@"THIẾU: không có hàm mở bàn phím mật mã (%@, %@)", cover, manager);
    } @catch (NSException *exception) {
        HTLog(@"Mở bàn phím lỗi: %@", exception);
    }
}

static void (*orig_hostDidLoad)(UIViewController *, SEL);
static void hook_hostDidLoad(UIViewController *self, SEL _cmd) {
    orig_hostDidLoad(self, _cmd);
    sHost = self;
    [sPanel removeFromSuperview];
    sPanel = [[HTPanel alloc] initWithFrame:self.view.bounds];
    sPanel.onKeypad = ^{ HTShowPasscode(); };
    sPanel.wallpaperGesture = ^{ return HTWallpaperGesture(); };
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
    HTSyncNow();
    [HTClock refresh];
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

// Danh sách gốc có thể tự bật lại ô đã ẩn khi dùng lại ô đó.
static void (*orig_cellSetHidden)(UIView *, SEL, BOOL);
static void hook_cellSetHidden(UIView *self, SEL _cmd, BOOL hidden) {
    orig_cellSetHidden(self, _cmd, hidden || objc_getAssociatedObject(self, &kHiddenKey) != nil);
}

static void (*orig_timeLayout)(UIView *, SEL);
static void hook_timeLayout(UIView *self, SEL _cmd) {
    orig_timeLayout(self, _cmd);
    [HTClock styleTimeView:self];
}

static void (*orig_dateLayout)(UIView *, SEL);
static void hook_dateLayout(UIView *self, SEL _cmd) {
    orig_dateLayout(self, _cmd);
    [HTClock styleDateView:self];
}

// Chữ "Vuốt lên để mở" nằm đúng chỗ nút bàn phím.
static __weak UIView *sHintView;
static void HTUpdateHint(UIView *view) {
    BOOL hide = HTPrefs.enabled && HTPrefs.hideHint;
    for (NSString *name in @[@"_callToActionLabelContainerView", @"_callToActionLabel"]) {
        UIView *part = HTIvar(view, name.UTF8String);
        if ([part isKindOfClass:UIView.class]) HTSetHidden(part, hide);
    }
}

static void (*orig_hintLayout)(UIView *, SEL);
static void hook_hintLayout(UIView *self, SEL _cmd) {
    orig_hintLayout(self, _cmd);
    sHintView = self;
    HTUpdateHint(self);
}

static void HTTrackObstacle(UIView *view) {
    [sObstacles addObject:view];
    HTSchedulePosition();
}

static void (*orig_supplementLayout)(UIView *, SEL);
static void hook_supplementLayout(UIView *self, SEL _cmd) {
    orig_supplementLayout(self, _cmd);
    HTTrackObstacle(self);
}

static void (*orig_adjunctLayout)(UIView *, SEL);
static void hook_adjunctLayout(UIView *self, SEL _cmd) {
    orig_adjunctLayout(self, _cmd);
    HTTrackObstacle(self);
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
        sObstacles = [NSHashTable weakObjectsHashTable];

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
        HTHook("NCNotificationListCell", @"setHidden:", 1, (IMP)hook_cellSetHidden, &orig_cellSetHidden);
        HTHook("NCNotificationListSupplementaryHostingView", @"layoutSubviews", 0, (IMP)hook_supplementLayout, &orig_supplementLayout);
        HTHook("CSTeachableMomentsContainerView", @"layoutSubviews", 0, (IMP)hook_hintLayout, &orig_hintLayout);
        HTHook("CSProminentTimeView", @"layoutSubviews", 0, (IMP)hook_timeLayout, &orig_timeLayout);
        HTHook("CSProminentSubtitleDateView", @"layoutSubviews", 0, (IMP)hook_dateLayout, &orig_dateLayout);
        HTHook("CSAdjunctItemView", @"layoutSubviews", 0, (IMP)hook_adjunctLayout, &orig_adjunctLayout);
        HTHook("NCNotificationGroupList", @"insertNotificationRequest:", 1, (IMP)hook_groupInsert, &orig_groupInsert);
        HTHook("NCNotificationGroupList", @"modifyNotificationRequest:", 1, (IMP)hook_groupModify, &orig_groupModify);
        HTHook("NCNotificationGroupList", @"removeNotificationRequest:", 1, (IMP)hook_groupRemove, &orig_groupRemove);

        HTPanel.canBlock = HTHook("NCNotificationDispatcher", @"postNotificationWithRequest:", 1, (IMP)hook_post, &orig_post);
        HTHook("NCNotificationDispatcher", @"modifyNotificationWithRequest:", 1, (IMP)hook_postModify, &orig_postModify);

        sReady = ok;
        HTLog(@"Khởi động, sẵn sàng = %d", sReady);

        [HTStore shared].syncNow = ^{ HTSyncNow(); };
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

        HTClock.onChange = ^{ HTSchedulePosition(); };
        dispatch_async(dispatch_get_main_queue(), ^{ [HTClock prepareFontFolder]; });
        [NSNotificationCenter.defaultCenter addObserverForName:NSCalendarDayChangedNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            [HTClock refresh];
        }];

        int token;
        notify_register_dispatch("com.htpn.tbaohtpn/reload", &token, dispatch_get_main_queue(), ^(int t) {
            [HTPrefs reload];
            [HTClock refresh];
            if (sHintView) HTUpdateHint(sHintView);
            HTRefresh();
        });
        // Face ID vừa nhận ra bạn, hoặc máy vừa khóa: vẽ lại để hiện/ẩn nội dung.
        notify_register_dispatch("com.apple.mobile.keybagd.lock_status", &token, dispatch_get_main_queue(), ^(int t) {
            HTRefresh();
        });
    }
}
