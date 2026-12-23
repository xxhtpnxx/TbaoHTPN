#import "HTPreferences.h"
#import "../HTColor.h"
#import <notify.h>

#define HT_DOMAIN CFSTR("com.htpn.tbaohtpn")

@interface HTSwatch : UIView
@end
@implementation HTSwatch
+ (Class)layerClass { return CAGradientLayer.class; }
@end

// Trang "Màu nền thông báo": màu tùy ý, màu có sẵn, dải chuyển màu.
@interface HTColorController : PSViewController <UITableViewDataSource, UITableViewDelegate, UIColorPickerViewControllerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;
@end

@implementation HTColorController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Màu nền thông báo";
    self.sections = @[
        @{@"title": @"Chung", @"rows": @[@[@"Mặc định", @""], @[@"Theo màu từng app", @"app"]]},
        @{@"title": @"Tùy ý", @"rows": @[@[@"Chọn từ bảng màu…", @"pick"]]},
        @{@"title": @"Dải chuyển màu", @"rows": @[@[@"Đêm tím", @"1B1035-5B2BD6"], @[@"Hoàng hôn", @"7A1F5C-E0662F"], @[@"Đại dương", @"0B2A4A-128C9E"],
            @[@"Rừng", @"12301F-4E9A3B"], @[@"Hồng tím", @"8E2A6B-5A3FC0"], @[@"Than hồng", @"2A0E0E-B3261E"], @[@"Cực quang", @"0E3B43-6A3FC4"], @[@"Bạc", @"5A6270-AEB6C2"]]},
        @{@"title": @"Một màu", @"rows": @[@[@"Đen", @"000000"], @[@"Xám", @"3A3A40"], @[@"Xanh đêm", @"12264A"], @[@"Xanh ngọc", @"0C4A4E"], @[@"Xanh lá", @"1E4620"],
            @[@"Tím", @"3B1F66"], @[@"Hồng", @"6B1F45"], @[@"Đỏ rượu", @"5A1420"], @[@"Cam đất", @"6E3410"], @[@"Trắng", @"FFFFFF"]]},
    ];
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 52;
    [self.view addSubview:self.tableView];
}

- (NSString *)current {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("cardColor"), HT_DOMAIN));
    return [value isKindOfClass:NSString.class] ? value : @"";
}

- (void)save:(NSString *)value {
    CFPreferencesSetAppValue(CFSTR("cardColor"), (__bridge CFStringRef)value, HT_DOMAIN);
    CFPreferencesAppSynchronize(HT_DOMAIN);
    notify_post("com.htpn.tbaohtpn/reload");
    [self.tableView reloadData];
}

// Màu đang dùng không nằm trong danh sách có sẵn, tức là màu tự chọn.
- (BOOL)isCustom:(NSString *)value {
    if (HTColorsFromString(value).count == 0) return NO;
    for (NSDictionary *section in self.sections) for (NSArray *row in section[@"rows"]) if ([row[1] isEqualToString:value]) return NO;
    return YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self.sections[section][@"rows"] count]; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.sections[section][@"title"]; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 0 ? @"Với nền kính, màu chỉ phủ nhẹ lên hình nền; kéo \"Độ đậm nền\" lên để màu rõ hơn. Chữ tự đổi đen hoặc trắng cho dễ đọc." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSArray *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    NSString *current = [self current];
    BOOL pick = [row[1] isEqualToString:@"pick"], custom = pick && [self isCustom:current];
    cell.textLabel.text = custom ? [@"Màu của bạn: #" stringByAppendingString:current] : row[0];
    if (pick) cell.textLabel.textColor = UIColor.systemBlueColor;

    NSArray<UIColor *> *colors = HTColorsFromString(custom ? current : row[1]);
    BOOL selected = custom || (!pick && [row[1] isEqualToString:current]);
    UIView *accessory = [[UIView alloc] initWithFrame:CGRectMake(0, 0, colors.count ? 116 : 28, 28)];
    if (colors.count) {
        HTSwatch *swatch = [[HTSwatch alloc] initWithFrame:CGRectMake(0, 0, 80, 28)];
        CAGradientLayer *layer = (CAGradientLayer *)swatch.layer;
        layer.colors = @[(id)colors.firstObject.CGColor, (id)colors.lastObject.CGColor];
        layer.startPoint = CGPointMake(0, 0.5);
        layer.endPoint = CGPointMake(1, 0.5);
        layer.cornerRadius = 7;
        layer.borderWidth = 0.5;
        layer.borderColor = UIColor.separatorColor.CGColor;
        [accessory addSubview:swatch];
    }
    if (selected) {
        UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
        check.contentMode = UIViewContentModeCenter;
        check.frame = CGRectMake(accessory.bounds.size.width - 28, 0, 28, 28);
        [accessory addSubview:check];
        cell.accessibilityTraits |= UIAccessibilityTraitSelected;
    }
    cell.accessoryView = accessory;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *value = self.sections[indexPath.section][@"rows"][indexPath.row][1];
    if (![value isEqualToString:@"pick"]) { [self save:value]; return; }
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.title = @"Màu nền thông báo";
    picker.supportsAlpha = NO;      // độ trong chỉnh bằng thanh riêng
    picker.selectedColor = HTColorsFromString([self current]).firstObject ?: UIColor.systemIndigoColor;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewController:(UIColorPickerViewController *)picker didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self save:HTHexFromColor(color)];
}

@end
