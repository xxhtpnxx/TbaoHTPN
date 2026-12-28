// Chạy trên máy Mac của GitHub trước khi build: clang -fobjc-arc -framework Foundation test/filter_test.m HTFilter.m
#import "../HTFilter.h"

static int failures;
#define CHECK(x) do { if (!(x)) { failures++; printf("SAI dòng %d: %s\n", __LINE__, #x); } } while (0)

int main(void) {
    @autoreleasepool {
        NSString *app = @"app.chat", *group = @"Cộng đồng: Nhóm A";
        HTFilter *f = [[HTFilter alloc] initWithMode:HTFilterGather prefixes:@"Cộng đồng:, Nhóm:" words:@"báo giá, @Vinh, an" rules:nil];
        CHECK([f modeFor:app title:group] == HTFilterGather);
        CHECK([f modeFor:app title:group.decomposedStringWithCanonicalMapping] == HTFilterGather);
        CHECK([f modeFor:app title:@"  cộng đồng: b"] == HTFilterGather);
        CHECK([f modeFor:app title:@"nhóm: x"] == HTFilterGather);
        CHECK([f modeFor:app title:@"Minh"] == HTFilterOff);
        CHECK([f modeFor:app title:@"Tin Cộng đồng: x"] == HTFilterOff);
        CHECK([f modeFor:app title:nil] == HTFilterOff);
        CHECK([f modeFor:app title:@""] == HTFilterOff);

        CHECK([[f wordInText:@"Gửi anh BÁO GIÁ mới"] isEqualToString:@"báo giá"]);
        CHECK([f wordInText:@"nhờ @vinh xem giúp"] != nil);
        CHECK([f wordInText:@"@Vinh2 ơi"] == nil);
        CHECK([f wordInText:@"cái bàn, chị Lan"] == nil);
        CHECK([f wordInText:@"Lan bảo An, nhé"] != nil);
        CHECK([f wordInText:@"báo giáo viên"] == nil);
        CHECK([f wordInText:nil] == nil);
        CHECK([f wordInText:@"BÁO GIÁ".decomposedStringWithCanonicalMapping] != nil);
        HTFilter *none = [[HTFilter alloc] initWithMode:HTFilterOff prefixes:nil words:@" , ," rules:(id)@[@1]];
        CHECK([none wordInText:@"gì cũng được, , "] == nil);
        CHECK(none.rules.count == 0 && [none modeFor:app title:group] == HTFilterOff);

        // Mức riêng thắng mức chung, kể cả khi bỏ lọc.
        f = [[HTFilter alloc] initWithMode:HTFilterGather prefixes:@"Cộng đồng:" words:nil rules:[f rulesBySetting:HTFilterBlock section:app title:group]];
        CHECK([f modeFor:app title:group] == HTFilterBlock);
        CHECK([f modeFor:@"khac" title:group] == HTFilterGather);
        CHECK([[f rulesBySetting:HTFilterOff section:app title:group].allValues isEqual:@[@0]]);
        CHECK([f rulesBySetting:HTFilterGather section:app title:group].count == 0);
        CHECK([f rulesBySetting:HTFilterHide section:app title:@"Bạn B"].count == 2);
        CHECK([f rulesBySetting:HTFilterHide section:app title:nil].count == 1);
        CHECK([[HTFilter titleOfKey:[HTFilter keyFor:app title:@"a|b"]] isEqualToString:@"a|b"]);
        HTFilter *odd = [[HTFilter alloc] initWithMode:99 prefixes:nil words:nil rules:@{@"a|b": @9, @"a|c": @"x", @"a|d": @2}];
        CHECK(odd.mode == HTFilterBlock && odd.rules.count == 1);
    }
    printf(failures ? "Bộ lọc: %d lỗi\n" : "Bộ lọc: đạt hết\n", failures);
    return failures != 0;
}
