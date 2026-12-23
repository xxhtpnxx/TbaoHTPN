#import "HTFont.h"
#import <CoreText/CoreText.h>

NSArray<NSString *> *HTFontPresetNames(void) {
    return @[@"Mặc định", @"Bo tròn", @"Có chân", @"Đều nét", @"Hẹp", @"Mảnh", @"Siêu đậm"];
}

UIFont *HTFontPreset(NSInteger index, CGFloat size) {
    UIFontDescriptorSystemDesign design = nil;
    UIFontWeight weight = UIFontWeightRegular;
    switch (index) {
        case 1: design = UIFontDescriptorSystemDesignRounded; weight = UIFontWeightBold; break;
        case 2: design = UIFontDescriptorSystemDesignSerif; weight = UIFontWeightMedium; break;
        case 3: design = UIFontDescriptorSystemDesignMonospaced; weight = UIFontWeightMedium; break;
        case 4: return [UIFont fontWithName:@"AvenirNextCondensed-Bold" size:size];
        case 5: return [UIFont systemFontOfSize:size weight:UIFontWeightThin];
        case 6: return [UIFont systemFontOfSize:size weight:UIFontWeightBlack];
        default: return nil;
    }
    UIFont *system = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *descriptor = [system.fontDescriptor fontDescriptorWithDesign:design];
    return descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : system;
}

NSArray<NSString *> *HTFontFolders(void) {
    return @[@"/var/mobile/Documents/TbaoHTPN", @"/var/mobile/Library/TbaoHTPN", @"/var/mobile/Library/Preferences/TbaoHTPN"];
}

NSArray<NSString *> *HTFontFiles(void) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *folder in HTFontFolders()) {
        for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
            NSString *lower = name.lowercaseString;
            if ([lower hasPrefix:@"."] || ![@[@"ttf", @"otf", @"ttc"] containsObject:lower.pathExtension] || [seen containsObject:lower]) continue;
            [seen addObject:lower];
            [paths addObject:[folder stringByAppendingPathComponent:name]];
        }
    }
    [paths sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }];
    return paths;
}

NSString *HTFontPathNamed(NSString *name) {
    NSArray<NSString *> *files = HTFontFiles();
    NSString *wanted = name.lastPathComponent.lowercaseString;
    if (!wanted.length) return files.firstObject;
    for (NSString *path in files) {
        NSString *lower = path.lastPathComponent.lowercaseString;
        if ([lower isEqualToString:wanted] || [lower.stringByDeletingPathExtension isEqualToString:wanted]) return path;
    }
    return nil;
}

UIFont *HTFontFromFile(NSString *path, CGFloat size) {
    if (!path) return nil;
    NSDictionary *info = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    unsigned long long bytes = info.fileSize;
    if (bytes == 0 || bytes > 30ull * 1024 * 1024) return nil;
    // Nhớ mô tả font đã đọc, đọc lại khi tệp bị thay.
    static NSMutableDictionary<NSString *, id> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%@|%llu|%f", path, bytes, info.fileModificationDate.timeIntervalSince1970];
    id descriptor = cache[key];
    if (!descriptor) {
        NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]));
        descriptor = descriptors.firstObject;
        if (!descriptor) return nil;
        cache[key] = descriptor;
    }
    return CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)descriptor, size, NULL));
}

BOOL HTFontHasDigits(UIFont *font) {
    unichar characters[11];
    [@"0123456789:" getCharacters:characters range:NSMakeRange(0, 11)];
    CGGlyph glyphs[11];
    return font && CTFontGetGlyphsForCharacters((__bridge CTFontRef)font, characters, glyphs, 11);
}
