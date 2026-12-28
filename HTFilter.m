#import "HTFilter.h"

// Chữ Việt có thể được gõ dạng tổ hợp; đưa về một dạng, chữ thường, để so sánh.
static NSString *HTNormal(NSString *text) {
    return text.precomposedStringWithCanonicalMapping.lowercaseString;
}

static NSArray<NSString *> *HTList(NSString *text) {
    NSMutableArray *list = [NSMutableArray array];
    for (NSString *part in [text ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",;\n"]]) {
        NSString *item = [HTNormal(part) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (item.length) [list addObject:item];
    }
    return list;
}

@interface HTFilter ()
@property (nonatomic, copy) NSArray<NSString *> *prefixes, *words;
@property (nonatomic, copy) NSDictionary<NSString *, NSArray<NSString *> *> *ownLists;
@end

@implementation HTFilter

- (instancetype)initWithMode:(HTFilterMode)mode prefixes:(NSString *)prefixes words:(NSString *)words rules:(NSDictionary *)rules
                    ownWords:(NSDictionary *)ownWords strict:(NSArray *)strict {
    if ((self = [super init])) {
        _mode = MIN(MAX(mode, HTFilterOff), HTFilterBlock);
        _prefixes = [HTList(prefixes) copy];
        _words = [HTList(words) copy];
        NSMutableDictionary *valid = [NSMutableDictionary dictionary];
        if ([rules isKindOfClass:NSDictionary.class]) {
            [rules enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
                if (![key isKindOfClass:NSString.class] || ![value isKindOfClass:NSNumber.class]) return;
                NSInteger level = [value integerValue];
                if (level >= HTFilterOff && level <= HTFilterBlock) valid[key] = @(level);
            }];
        }
        _rules = [valid copy];

        NSMutableDictionary *texts = [NSMutableDictionary dictionary], *lists = [NSMutableDictionary dictionary];
        if ([ownWords isKindOfClass:NSDictionary.class]) {
            [ownWords enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
                if (![key isKindOfClass:NSString.class] || ![value isKindOfClass:NSString.class]) return;
                NSArray *list = HTList(value);
                if (!list.count) return;        // để trống thì dùng danh sách chung
                texts[key] = value;
                lists[key] = list;
            }];
        }
        _ownWords = [texts copy];
        _ownLists = [lists copy];
        NSMutableSet *keys = [NSMutableSet set];
        if ([strict isKindOfClass:NSArray.class]) for (id key in strict) if ([key isKindOfClass:NSString.class]) [keys addObject:key];
        _strict = [keys copy];
    }
    return self;
}

+ (NSString *)keyFor:(NSString *)section title:(NSString *)title {
    NSString *clean = [title.precomposedStringWithCanonicalMapping stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return section.length && clean.length ? [NSString stringWithFormat:@"%@|%@", section, clean] : nil;
}

+ (NSString *)titleOfKey:(NSString *)key {
    NSRange bar = [key rangeOfString:@"|"];
    return bar.location == NSNotFound ? key : [key substringFromIndex:NSMaxRange(bar)];
}

- (BOOL)isGroupTitle:(NSString *)title {
    if (!title.length) return NO;
    NSString *text = [HTNormal(title) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSString *prefix in self.prefixes) if ([text hasPrefix:prefix]) return YES;
    return NO;
}

- (HTFilterMode)modeFor:(NSString *)section title:(NSString *)title {
    NSString *key = [HTFilter keyFor:section title:title];
    NSNumber *own = key ? self.rules[key] : nil;
    if (own) return own.integerValue;
    return [self isGroupTitle:title] ? self.mode : HTFilterOff;
}

// Phải là cả từ: từ khóa "an" không khớp với "bàn" hay "lan".
- (NSString *)wordInText:(NSString *)text section:(NSString *)section title:(NSString *)title {
    NSString *key = [HTFilter keyFor:section title:title];
    if (key && [self.strict containsObject:key]) return nil;
    NSArray<NSString *> *words = (key ? self.ownLists[key] : nil) ?: self.words;
    if (!text.length || !words.count) return nil;
    NSString *all = HTNormal(text);
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet;
    for (NSString *word in words) {
        NSRange rest = NSMakeRange(0, all.length);
        while (rest.length) {
            NSRange found = [all rangeOfString:word options:NSLiteralSearch range:rest];
            if (found.location == NSNotFound) break;
            NSUInteger end = NSMaxRange(found);
            BOOL startsInside = found.location > 0 && [letters characterIsMember:[all characterAtIndex:found.location - 1]]
                && [letters characterIsMember:[word characterAtIndex:0]];
            BOOL endsInside = end < all.length && [letters characterIsMember:[all characterAtIndex:end]]
                && [letters characterIsMember:[word characterAtIndex:word.length - 1]];
            if (!startsInside && !endsInside) return word;
            rest = NSMakeRange(found.location + 1, all.length - found.location - 1);
        }
    }
    return nil;
}

// Luôn lưu, kể cả khi trùng mức chung, để nhóm có mặt trong Cài đặt mà nhập từ khóa riêng.
- (NSDictionary *)rulesBySetting:(HTFilterMode)mode section:(NSString *)section title:(NSString *)title {
    NSMutableDictionary *rules = [self.rules mutableCopy];
    NSString *key = [HTFilter keyFor:section title:title];
    if (key) rules[key] = @(mode);
    return rules;
}

@end
