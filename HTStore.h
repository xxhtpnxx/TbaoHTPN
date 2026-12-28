#import <UIKit/UIKit.h>
#import "HTFilter.h"

#define HTLog(fmt, ...) NSLog(@"[TbaoHTPN] " fmt, ##__VA_ARGS__)

// Gọi getter private một cách an toàn: không có hàm thì trả nil thay vì crash.
id HTGet(id object, NSString *selectorName);
id HTIvar(id object, const char *name);
NSString *HTString(id value);

#pragma mark - Cài đặt

typedef NS_ENUM(NSInteger, HTClockLayout) {
    HTClockLayoutOriginal = 0,  // như iOS: ngày trên, giờ giữa, âm lịch dưới
    HTClockLayoutLeft,          // giờ trái, ngày phải
    HTClockLayoutSides,         // giờ giữa, ngày bên trái, âm lịch bên phải
    HTClockLayoutLine,          // giờ giữa, một dòng ngày bên dưới
};

@interface HTPrefs : NSObject
@property (class, nonatomic, readonly) BOOL enabled;
@property (class, nonatomic, readonly) BOOL alwaysShow;         // hiện nội dung cả khi còn khóa
@property (class, nonatomic, readonly) BOOL autoExpand;
@property (class, nonatomic, readonly) BOOL shadow;
@property (class, nonatomic, readonly) CGFloat iconScale;       // 0.6 - 1.0
@property (class, nonatomic, readonly) BOOL otp;
@property (class, nonatomic, readonly) BOOL fullWidth;          // icon lên cạnh tiêu đề, chữ hết chiều ngang
@property (class, nonatomic, readonly) BOOL groupSender;        // gộp tin cùng người gửi
@property (class, nonatomic, readonly) NSInteger rowMode;       // 0: 6 icon, 1: 7 icon, 2: một hàng vuốt ngang
@property (class, nonatomic, readonly) CGFloat listBottom;      // danh sách dừng cách đáy bao nhiêu
@property (class, nonatomic, readonly) NSArray<NSString *> *pins;       // app ưu tiên, theo thứ tự từ trái
@property (class, nonatomic, readonly) BOOL alwaysPins;         // app ghim luôn hiện, kể cả khi không có thông báo
@property (class, nonatomic, readonly) BOOL dimPins;            // làm mờ app ghim khi không có tin
@property (class, nonatomic, readonly) NSInteger feedMode;      // 0: ẩn, 1: một dòng, 2: thẻ đầy đủ
@property (class, nonatomic, readonly) NSInteger feedLimit;
@property (class, nonatomic, readonly) BOOL keypad;
@property (class, nonatomic, readonly) CGFloat keypadBottom;    // tâm nút cách đáy màn hình
@property (class, nonatomic, readonly) NSInteger clockFont;     // 0: gốc, 1-6: có sẵn, 7: font ngoài
@property (class, nonatomic, readonly) NSString *clockFontName;
@property (class, nonatomic, readonly) CGFloat clockScale;
@property (class, nonatomic, readonly) CGFloat clockOffset;
@property (class, nonatomic, readonly) NSInteger clockLayout;
@property (class, nonatomic, readonly) BOOL clockCompact;       // mọi kiểu trừ kiểu gốc
@property (class, nonatomic, readonly) CGFloat clockTop;        // kiểu gọn: mép trên chữ số cách đỉnh màn hình
@property (class, nonatomic, readonly) CGFloat dateSize;
@property (class, nonatomic, readonly) NSInteger clockGlass;    // 0: tắt, 1: một tấm, 2: hai viên (chỉ kiểu gọn)
@property (class, nonatomic, readonly) CGFloat clockGlassCorner;
@property (class, nonatomic, readonly) CGFloat clockGlassDark;
@property (class, nonatomic, readonly) BOOL autoSpace;          // ít tin thì giãn khoảng cách cho thoáng
@property (class, nonatomic, readonly) CGFloat cardGap;
@property (class, nonatomic, readonly) BOOL showPin;
@property (class, nonatomic, readonly) BOOL hideHint;           // ẩn chữ "Vuốt lên để mở"
@property (class, nonatomic, readonly) NSInteger lunarMode;     // 0: tắt, 1: đầy đủ, 2: ngắn, 3: cùng dòng ngày dương
@property (class, nonatomic, readonly) CGFloat lunarSize;
@property (class, nonatomic, readonly) UIColor *lunarColor;
@property (class, nonatomic, readonly) NSInteger lines;
@property (class, nonatomic, readonly) CGFloat titleSize;
@property (class, nonatomic, readonly) CGFloat bodySize;
@property (class, nonatomic, readonly) UIColor *titleColor;     // nil: theo màu app
@property (class, nonatomic, readonly) CGFloat cardIconScale;   // 0.6 - 1.5
@property (class, nonatomic, readonly) CGFloat iconCorner;      // tỉ lệ bo so với cạnh icon
@property (class, nonatomic, readonly) CGFloat cardCorner;
@property (class, nonatomic, readonly) NSInteger cardFill;      // 0: đặc, 1: kính tối, 2: kính sáng
@property (class, nonatomic, readonly) CGFloat cardOpacity;     // 0.1 - 0.9
@property (class, nonatomic, readonly) BOOL cardBorder;
@property (class, nonatomic, readonly) BOOL liquid;             // đang dùng kính lỏng (kiểu Kính lỏng hoặc bật cho mọi kiểu)
@property (class, nonatomic, readonly) BOOL liquidReal;         // bẻ cong hình nền ở mép
@property (class, nonatomic, readonly) CGFloat liquidBend;
@property (class, nonatomic, readonly) CGFloat liquidBlur;
@property (class, nonatomic, readonly) CGFloat liquidDark;      // 0 - 0.8
@property (class, nonatomic, readonly) CGFloat liquidRim;       // 0 - 1
@property (class, nonatomic, readonly) NSString *cardColor;     // xem HTColor.h
@property (class, nonatomic, readonly) NSInteger style;         // HTCardStyle
@property (class, nonatomic, readonly) CGFloat topOffset;       // vị trí hàng icon, tính từ đỉnh màn hình
+ (void)reload;
@property (class, atomic, readonly) HTFilter *filter;        // bộ lọc tin nhóm, đọc được từ mọi luồng
+ (void)setFilterMode:(HTFilterMode)mode;                   // mức chung cho tin Cộng đồng
+ (void)setFilterMode:(HTFilterMode)mode section:(NSString *)section title:(NSString *)title;
+ (void)togglePin:(NSString *)section;
+ (void)swapPin:(NSString *)first with:(NSString *)second;
@end

typedef NS_ENUM(NSInteger, HTCardStyle) {
    HTCardStyleLine = 0,    // đường kẻ
    HTCardStyleBand,        // tiêu đề có dải nền
    HTCardStyleTint,        // nhuộm màu cả thẻ
    HTCardStyleColumn,      // cột icon liền khối
    HTCardStyleBubble,      // bong bóng chat
    HTCardStyleLiquid,      // kính lỏng, bố cục giống iOS
};

#pragma mark - Dữ liệu

@interface HTGroup : NSObject
@property (nonatomic, copy) NSString *section;      // thường là bundle id
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL pinned;
@property (nonatomic, strong) UIImage *icon;
@property (nonatomic, strong) UIImage *squareIcon;  // icon chưa bị bo góc sẵn, để tự bo
@property (nonatomic, strong) UIColor *color;       // màu chủ đạo của icon, đã làm sáng cho dễ đọc trên nền tối
@property (nonatomic, strong) NSMutableArray *requests;     // NCNotificationRequest, mới nhất trước
@end

@interface HTStore : NSObject
@property (nonatomic, weak) id listController;      // NCNotificationStructuredListViewController
@property (nonatomic, copy) void (^onChange)(NSString *newSection);     // khác nil khi có thông báo vừa tới
+ (instancetype)shared;
- (NSArray<HTGroup *> *)groups;
- (BOOL)contains:(id)request;
- (NSString *)keyOf:(id)request;
- (void)add:(id)request;
- (void)replace:(id)request;
- (void)remove:(id)request;
- (void)syncWith:(NSArray *)requests;               // thay toàn bộ bằng danh sách đọc từ iOS
@property (nonatomic, copy) void (^syncNow)(void);
- (void)clearRequests:(NSArray *)requests;
@property (nonatomic, copy) NSString *lastError;    // lý do lần xóa gần nhất không gọi được
- (void)open:(id)request;
- (void)openApp:(NSString *)bundleID;
- (NSUInteger)requestCount;                         // kể cả tin bị chặn

+ (HTFilterMode)filterModeFor:(id)request;          // đã xét từ khóa
+ (NSString *)rescueWordFor:(id)request;            // từ khóa giúp tin nhóm này không bị lọc

+ (BOOL)deviceUnlocked;
+ (BOOL)contentHiddenFor:(id)request;
+ (NSString *)otpInText:(NSString *)text;           // nil nếu không có mã xác thực
@end
