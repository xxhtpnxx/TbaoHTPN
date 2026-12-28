#import <Foundation/Foundation.h>

// Bộ lọc thông báo nhóm. Chỉ dùng Foundation để chạy thử được trên máy Mac (test/filter_test.m).
typedef NS_ENUM(NSInteger, HTFilterMode) {
    HTFilterOff = 0,
    HTFilterGather,     // dồn vào một thẻ ở cuối danh sách
    HTFilterHide,       // không có trong danh sách chung, bấm icon mới thấy
    HTFilterBlock,      // bỏ luôn, không kêu không rung
};

// Không đổi sau khi tạo, nên đọc được từ mọi luồng.
@interface HTFilter : NSObject
@property (nonatomic, readonly) HTFilterMode mode;                                  // mức chung cho tin Cộng đồng
@property (nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *rules;        // "app|tiêu đề" -> mức riêng
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *ownWords;     // từ khóa riêng, thay cho danh sách chung
@property (nonatomic, readonly) NSSet<NSString *> *strict;                          // nhóm bỏ qua mọi từ khóa
- (instancetype)initWithMode:(HTFilterMode)mode prefixes:(NSString *)prefixes words:(NSString *)words rules:(NSDictionary *)rules
                    ownWords:(NSDictionary *)ownWords strict:(NSArray *)strict;
+ (NSString *)keyFor:(NSString *)section title:(NSString *)title;
+ (NSString *)titleOfKey:(NSString *)key;
- (BOOL)isGroupTitle:(NSString *)title;                                             // tiêu đề bắt đầu bằng "Cộng đồng:"
- (HTFilterMode)modeFor:(NSString *)section title:(NSString *)title;                // chưa xét từ khóa
- (NSString *)wordInText:(NSString *)text section:(NSString *)section title:(NSString *)title;                                          // từ khóa tìm thấy, hoặc nil
- (NSDictionary *)rulesBySetting:(HTFilterMode)mode section:(NSString *)section title:(NSString *)title;
@end
