#import "HTPreferences.h"
#import "../HTFilter.h"
#import <notify.h>

#define HT_DOMAIN CFSTR("com.htpn.tbaohtpn")

static id HTRead(CFStringRef key) { return CFBridgingRelease(CFPreferencesCopyAppValue(key, HT_DOMAIN)); }

static HTFilter *HTLoadFilter(void) {
    CFPreferencesAppSynchronize(HT_DOMAIN);     // màn hình khóa có thể vừa sửa
    return [[HTFilter alloc] initWithMode:HTFilterOff prefixes:nil words:nil rules:HTRead(CFSTR("filterRules"))
                                 ownWords:HTRead(CFSTR("filterOwnWords")) strict:HTRead(CFSTR("filterStrict"))];
}

static void HTSave(CFStringRef key, id value) {
    CFPreferencesSetAppValue(key, (__bridge CFPropertyListRef)value, HT_DOMAIN);
    CFPreferencesAppSynchronize(HT_DOMAIN);
    notify_post("com.htpn.tbaohtpn/reload");
}

static void HTSaveLevel(NSString *key, NSNumber *level) {
    NSMutableDictionary *rules = [HTLoadFilter().rules mutableCopy];
    rules[key] = level;     // nil: bỏ
    HTSave(CFSTR("filterRules"), rules);
}

static void HTSaveWords(NSString *key, NSString *words) {
    NSMutableDictionary *all = [HTLoadFilter().ownWords mutableCopy];
    NSString *clean = [words stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *value = clean.length ? clean : nil;
    if (value == all[key] || [value isEqualToString:all[key]]) return;
    all[key] = value;
    HTSave(CFSTR("filterOwnWords"), all);
}

static void HTSaveStrict(NSString *key, BOOL on) {
    NSMutableSet *all = [HTLoadFilter().strict mutableCopy];
    if (on) [all addObject:key]; else [all removeObject:key];
    HTSave(CFSTR("filterStrict"), all.allObjects);
}

static NSArray<NSString *> *HTLevelNames(void) { return @[@"Không lọc", @"Gom lại", @"Ẩn", @"Chặn hẳn"]; }

#pragma mark - Một nhóm

@interface HTFilterGroupController : PSViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) UISwitch *strictSwitch;
@property (nonatomic, assign) BOOL removed;
@end

@implementation HTFilterGroupController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [HTFilter titleOfKey:self.key];
    HTFilter *filter = HTLoadFilter();
    self.field = [UITextField new];
    self.field.text = filter.ownWords[self.key];
    self.field.placeholder = @"để trống: dùng danh sách chung";
    self.field.autocorrectionType = UITextAutocorrectionTypeNo;
    self.field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.field.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.field.returnKeyType = UIReturnKeyDone;
    self.field.accessibilityLabel = @"Từ khóa riêng của nhóm này";
    self.field.delegate = self;
    self.strictSwitch = [UISwitch new];
    self.strictSwitch.on = [filter.strict containsObject:self.key];
    [self.strictSwitch addTarget:self action:@selector(strictChanged) forControlEvents:UIControlEventValueChanged];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (!self.removed) HTSaveWords(self.key, self.field.text);
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    if (!self.removed) HTSaveWords(self.key, textField.text);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)strictChanged { HTSaveStrict(self.key, self.strictSwitch.on); }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 4; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? HTLevelNames().count : 1; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"Mức lọc", @"Từ khóa riêng", @"", @""][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"Cách nhau bằng dấu phẩy. Tin của nhóm này có một trong các từ này trong nội dung thì vẫn báo. Có nhập ở đây thì nhóm không dùng danh sách chung nữa.";
    if (section == 2) return @"Bật lên thì có từ khóa cũng không báo, áp dụng cho cả từ khóa chung lẫn riêng.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (indexPath.section == 0) {
        NSNumber *level = HTLoadFilter().rules[self.key];
        cell.textLabel.text = HTLevelNames()[indexPath.row];
        cell.accessoryType = level && level.integerValue == indexPath.row ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        self.field.frame = CGRectInset(cell.contentView.bounds, 16, 0);
        self.field.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:self.field];
    } else if (indexPath.section == 2) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Tuyệt đối, bỏ qua từ khóa";
        cell.accessoryView = self.strictSwitch;
    } else {
        cell.textLabel.text = @"Bỏ cài đặt riêng của nhóm";
        cell.textLabel.textColor = UIColor.systemRedColor;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        HTSaveLevel(self.key, @(indexPath.row));
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
    } else if (indexPath.section == 3) {
        self.removed = YES;
        HTSaveWords(self.key, nil);
        HTSaveStrict(self.key, NO);
        HTSaveLevel(self.key, nil);
        [self.navigationController popViewControllerAnimated:YES];
    }
}

@end

#pragma mark - Danh sách nhóm

// Nhóm bị chặn hẳn chỉ gỡ được ở đây, vì trên màn hình khóa không còn thẻ để nhấn giữ.
@interface HTFilterController : PSViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) HTFilter *filter;
@property (nonatomic, copy) NSArray<NSString *> *keys;
@end

@implementation HTFilterController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Từng nhóm";
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self load];
}

- (void)load {
    self.filter = HTLoadFilter();
    self.keys = [self.filter.rules.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [[HTFilter titleOfKey:a] localizedStandardCompare:[HTFilter titleOfKey:b]];
    }];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.keys.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.keys.count ? @"Chạm vào nhóm để đổi mức và nhập từ khóa riêng. Muốn thêm nhóm: trên màn hình khóa, nhấn giữ thẻ của nhóm đó, chọn \"Nhóm này\" rồi chọn mức."
        : @"Chưa có nhóm nào. Trên màn hình khóa, nhấn giữ thẻ của nhóm, chọn \"Nhóm này\" rồi chọn mức. Nhóm sẽ hiện ở đây để nhập từ khóa riêng.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSString *key = self.keys[indexPath.row], *words = self.filter.ownWords[key];
    cell.textLabel.text = [HTFilter titleOfKey:key];
    cell.textLabel.numberOfLines = 2;
    NSString *detail = HTLevelNames()[self.filter.rules[key].integerValue];
    if ([self.filter.strict containsObject:key]) detail = [detail stringByAppendingString:@" · tuyệt đối"];
    else if (words) detail = [detail stringByAppendingFormat:@" · trừ: %@", words];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    HTFilterGroupController *page = [HTFilterGroupController new];
    page.key = self.keys[indexPath.row];
    [self.navigationController pushViewController:page animated:YES];
}

@end
