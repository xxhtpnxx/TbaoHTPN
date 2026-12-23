#import "HTPreferences.h"
#import "../HTFont.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <notify.h>

#define HT_DOMAIN CFSTR("com.htpn.tbaohtpn")

// Trang "Font đồng hồ": xem trước, chọn, thêm font từ app Tệp, vuốt để xóa.
@interface HTFontController : PSViewController <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *preview;
@property (nonatomic, copy) NSArray<NSString *> *files;
@end

@implementation HTFontController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Font đồng hồ";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                          target:self action:@selector(addFont)];
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 56;
    [self.view addSubview:self.tableView];

    self.preview = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 0, 130)];
    self.preview.textAlignment = NSTextAlignmentCenter;
    self.preview.adjustsFontSizeToFitWidth = YES;
    self.tableView.tableHeaderView = self.preview;
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];      // có thể vừa chép thêm font bằng Filza
}

#pragma mark Cài đặt

- (id)valueFor:(CFStringRef)key {
    return CFBridgingRelease(CFPreferencesCopyAppValue(key, HT_DOMAIN));
}

- (NSInteger)selectedPreset {
    id value = [self valueFor:CFSTR("clockFont")];
    return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
}

- (NSString *)selectedPath {
    if ([self selectedPreset] != HT_FONT_EXTERNAL) return nil;
    id name = [self valueFor:CFSTR("clockFontName")];
    return HTFontPathNamed([name isKindOfClass:NSString.class] ? name : nil);
}

- (void)selectPreset:(NSInteger)preset file:(NSString *)path {
    CFPreferencesSetAppValue(CFSTR("clockFont"), (__bridge CFNumberRef)@(preset), HT_DOMAIN);
    if (path) CFPreferencesSetAppValue(CFSTR("clockFontName"), (__bridge CFStringRef)path.lastPathComponent, HT_DOMAIN);
    CFPreferencesAppSynchronize(HT_DOMAIN);
    notify_post("com.htpn.tbaohtpn/reload");
    [self reload];
}

- (void)reload {
    CFPreferencesAppSynchronize(HT_DOMAIN);
    self.files = HTFontFiles();
    static NSDateFormatter *clock;
    if (!clock) { clock = [NSDateFormatter new]; clock.dateFormat = @"HH:mm"; }
    self.preview.text = [clock stringFromDate:NSDate.date];
    NSString *path = [self selectedPath];
    self.preview.font = (path ? HTFontFromFile(path, 84) : HTFontPreset([self selectedPreset], 84))
        ?: [UIFont systemFontOfSize:84 weight:UIFontWeightSemibold];
    [self.tableView reloadData];
}

#pragma mark Bảng

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? self.files.count + 1 : HTFontPresetNames().count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Font của bạn" : @"Có sẵn";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 0 ? @"Nhận tệp .ttf, .otf, .ttc. Vuốt sang trái để xóa font." : nil;
}

- (BOOL)isAddRow:(NSIndexPath *)path { return path.section == 0 && path.row == (NSInteger)self.files.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isAddRow:indexPath]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"add"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"add"];
        cell.textLabel.text = @"Thêm font từ app Tệp…";
        cell.textLabel.textColor = UIColor.systemBlueColor;
        cell.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"font"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"font"];
    UIFont *font;
    BOOL selected;
    if (indexPath.section == 0) {
        NSString *path = self.files[indexPath.row];
        font = HTFontFromFile(path, 28);
        selected = [path isEqualToString:[self selectedPath]];
        cell.textLabel.text = path.lastPathComponent.stringByDeletingPathExtension;
    } else {
        font = HTFontPreset(indexPath.row, 28);
        selected = [self selectedPreset] == indexPath.row;
        cell.textLabel.text = HTFontPresetNames()[indexPath.row];
    }
    BOOL broken = indexPath.section == 0 && !font;
    cell.detailTextLabel.text = broken ? @"Tệp lỗi" : @"12:34";
    cell.detailTextLabel.font = font ?: [UIFont systemFontOfSize:broken ? 15 : 28 weight:broken ? UIFontWeightRegular : UIFontWeightSemibold];
    cell.detailTextLabel.textColor = broken ? UIColor.systemRedColor : UIColor.labelColor;
    cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self isAddRow:indexPath]) { [self addFont]; return; }
    if (indexPath.section == 1) { [self selectPreset:indexPath.row file:nil]; return; }
    NSString *path = self.files[indexPath.row];
    if (HTFontFromFile(path, 28)) [self selectPreset:HT_FONT_EXTERNAL file:path];
    else [self show:@"Không đọc được font này" message:@"Tệp có thể bị hỏng. Vuốt sang trái để xóa."];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 && ![self isAddRow:indexPath];
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath { return @"Xóa"; }

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSString *path = self.files[indexPath.row];
    BOOL wasSelected = [path isEqualToString:[self selectedPath]];
    NSError *error = nil;
    if (![NSFileManager.defaultManager removeItemAtPath:path error:&error]) {
        [self show:@"Chưa xóa được" message:error.localizedDescription];
        return;
    }
    if (wasSelected) [self selectPreset:0 file:nil]; else [self reload];
}

#pragma mark Thêm font

- (void)addFont {
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObject:UTTypeFont];
    for (NSString *extension in @[@"ttf", @"otf", @"ttc"]) {
        UTType *type = [UTType typeWithFilenameExtension:extension];
        if (type) [types addObject:type];
    }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.allowsMultipleSelection = YES;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSString *added = nil;
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    for (NSURL *url in urls) {
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSString *name = url.lastPathComponent, *problem = nil;
        UIFont *font = HTFontFromFile(url.path, 28);
        if (!font) problem = @"không phải font hợp lệ hoặc lớn hơn 30 MB";
        else if (!HTFontHasDigits(font)) problem = @"font này không có đủ chữ số và dấu hai chấm";
        NSData *data = problem ? nil : [NSData dataWithContentsOfURL:url];
        if (scoped) [url stopAccessingSecurityScopedResource];
        if (!problem) {
            NSString *path = [self store:data name:name problem:&problem];
            if (path) added = path;
        }
        if (problem) [problems addObject:[NSString stringWithFormat:@"%@: %@", name, problem]];
    }
    // Thêm xong thì dùng luôn font vừa thêm.
    if (added) [self selectPreset:HT_FONT_EXTERNAL file:added];
    if (problems.count) [self show:@"Có font chưa thêm được" message:[problems componentsJoinedByString:@"\n"]];
}

// Thử lần lượt các thư mục mà màn hình khóa đọc được.
- (NSString *)store:(NSData *)data name:(NSString *)name problem:(NSString **)problem {
    NSError *error = nil;
    for (NSString *folder in HTFontFolders()) {
        [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *path = [folder stringByAppendingPathComponent:name];
        if (data.length && [data writeToFile:path options:NSDataWritingAtomic error:&error]) {
            [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0644} ofItemAtPath:path error:nil];
            return path;
        }
    }
    *problem = error.localizedDescription ?: @"không ghi được tệp";
    return nil;
}

- (void)show:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
