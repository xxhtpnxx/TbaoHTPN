#import "HTColor.h"

UIColor *HTColorFromHex(NSString *text) {
    NSString *hex = [[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
        stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (hex.length == 3) {
        unichar c[3];
        [hex getCharacters:c range:NSMakeRange(0, 3)];
        hex = [NSString stringWithFormat:@"%C%C%C%C%C%C", c[0], c[0], c[1], c[1], c[2], c[2]];
    }
    NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet;
    if (hex.length != 6 || [hex rangeOfCharacterFromSet:other].location != NSNotFound) return nil;
    unsigned int value = 0;
    [[NSScanner scannerWithString:hex] scanHexInt:&value];
    return [UIColor colorWithRed:((value >> 16) & 255) / 255.0 green:((value >> 8) & 255) / 255.0 blue:(value & 255) / 255.0 alpha:1];
}

static void components(UIColor *color, CGFloat out[3]) {
    CGFloat alpha, white;
    out[0] = out[1] = out[2] = 0;
    if (![color getRed:&out[0] green:&out[1] blue:&out[2] alpha:&alpha] && [color getWhite:&white alpha:&alpha]) {
        out[0] = out[1] = out[2] = white;
    }
    for (int i = 0; i < 3; i++) out[i] = MIN(MAX(out[i], 0), 1);    // bảng màu có thể trả màu ngoài sRGB
}

NSString *HTHexFromColor(UIColor *color) {
    CGFloat c[3];
    components(color, c);
    return [NSString stringWithFormat:@"%02X%02X%02X", (int)lround(c[0] * 255), (int)lround(c[1] * 255), (int)lround(c[2] * 255)];
}

NSArray<UIColor *> *HTColorsFromString(NSString *text) {
    NSMutableArray<UIColor *> *colors = [NSMutableArray array];
    for (NSString *part in [text componentsSeparatedByString:@"-"]) {
        UIColor *color = HTColorFromHex(part);
        if (!color) return @[];
        [colors addObject:color];
    }
    return colors;
}

CGFloat HTLuminance(UIColor *color) {
    CGFloat c[3];
    components(color, c);
    for (int i = 0; i < 3; i++) c[i] = c[i] <= 0.04045 ? c[i] / 12.92 : pow((c[i] + 0.055) / 1.055, 2.4);
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
}

CGFloat HTContrast(UIColor *a, UIColor *b) {
    CGFloat x = HTLuminance(a), y = HTLuminance(b);
    return (MAX(x, y) + 0.05) / (MIN(x, y) + 0.05);
}

UIColor *HTBlend(UIColor *from, UIColor *to, CGFloat amount) {
    CGFloat a[3], b[3];
    components(from, a);
    components(to, b);
    return [UIColor colorWithRed:a[0] + (b[0] - a[0]) * amount green:a[1] + (b[1] - a[1]) * amount blue:a[2] + (b[2] - a[2]) * amount alpha:1];
}
