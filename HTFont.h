#import <UIKit/UIKit.h>
// Dùng chung cho tweak (SpringBoard) và trang Cài đặt.

#define HT_FONT_EXTERNAL 7      // giá trị clockFont khi dùng font tự thêm

NSArray<NSString *> *HTFontPresetNames(void);                   // 0-6
UIFont *HTFontPreset(NSInteger index, CGFloat size);            // nil với 0: font gốc của iOS
NSArray<NSString *> *HTFontFolders(void);                       // nơi chứa font, ưu tiên từ đầu
NSArray<NSString *> *HTFontFiles(void);                         // đường dẫn đầy đủ
NSString *HTFontPathNamed(NSString *name);                      // tên trống: tệp đầu tiên
UIFont *HTFontFromFile(NSString *path, CGFloat size);
BOOL HTFontHasDigits(UIFont *font);
