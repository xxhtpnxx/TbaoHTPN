#import "HTPreferences.h"
#import "../HTFilter.h"
#import <notify.h>

#define HT_DOMAIN CFSTR("com.htpn.tbaohtpn")

// Trang "Nhóm đặt mức riêng": xem lại, đổi mức hoặc bỏ. Nhóm bị chặn hẳn chỉ gỡ được ở đây.
@interface HTFilterController : PSViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *rules;
@property (nonatomic, copy) NSArray<NSString *> *keys;
@end

@implementation HTFilterController

+ (NSArray<NSString *> *)names { return @[@"Không lọc", @"Gom lại", @"Ẩn", @"Chặn hẳn"]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Nhóm đặt mức riêng";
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
    CFPreferencesAppSynchronize(HT_DOMAIN);
    id saved = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("filterRules"), HT_DOMAIN));
    self.rules = [[HTFilter alloc] initWithMode:HTFilterOff prefixes:nil words:nil rules:saved].rules;
    self.keys = [self.rules.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [[HTFilter titleOfKey:a] localizedStandardCompare:[HTFilter titleOfKey:b]];
    }];
    [self.tableView reloadData];
}

- (void)set:(NSNumber *)level forKey:(NSString *)key {
    [self load];        // màn hình khóa có thể vừa sửa
    NSMutableDictionary *rules = [self.rules mutableCopy];
    rules[key] = level;     // nil: bỏ mức riêng
    CFPreferencesSetAppValue(CFSTR("filterRules"), (__bridge CFDictionaryRef)rules, HT_DOMAIN);
    CFPreferencesAppSynchronize(HT_DOMAIN);
    notify_post("com.htpn.tbaohtpn/reload");
    [self load];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.keys.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.keys.count ? @"Chạm để đổi mức, vuốt sang trái để bỏ mức riêng."
        : @"Chưa có nhóm nào. Trên màn hình khóa, nhấn giữ một thẻ thông báo để đặt mức cho riêng nhóm đó.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSString *key = self.keys[indexPath.row];
    cell.textLabel.text = [HTFilter titleOfKey:key];
    cell.textLabel.numberOfLines = 2;
    cell.detailTextLabel.text = [HTFilterController names][self.rules[key].integerValue];
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *key = self.keys[indexPath.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[HTFilter titleOfKey:key] message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [[HTFilterController names] enumerateObjectsUsingBlock:^(NSString *name, NSUInteger level, BOOL *stop) {
        [sheet addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf set:@(level) forKey:key];
        }]];
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Bỏ mức riêng" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [weakSelf set:nil forKey:key];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *key = self.keys[indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Bỏ"
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
        done(YES);
        [weakSelf set:nil forKey:key];
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

@end
