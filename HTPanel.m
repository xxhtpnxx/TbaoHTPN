#import "HTPanel.h"
#import "HTStore.h"
#import "HTSkin.h"
#import "HTLiquid.h"

static const CGFloat kFullIcon = 60;            // cỡ icon gốc trên màn hình chính
static const CGFloat kSideMargin = 16;
static const CGFloat kRowGap = 16;
static const CGFloat kFadeHeight = 34;          // phần mờ dần ở đáy danh sách
static const NSTimeInterval kFlashDuration = 4;

#pragma mark - Icon

@interface HTIconButton : UIButton
@end

@implementation HTIconButton
// Icon nhỏ nên nới vùng chạm ra mỗi bên 7pt.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -7, -7), point);
}
@end

#pragma mark - Thẻ thông báo

static const CGFloat kOTPWidth = 112;
static const NSTimeInterval kOTPAge = 30 * 60;      // mã OTP cũ hơn 30 phút thì thôi

// Tin càng cũ thì viền càng tối, nhưng vẫn giữ màu app.
static CGFloat HTBrightness(NSTimeInterval age) {
    if (age < 3600) return 1;
    if (age < 6 * 3600) return 0.7;
    if (age < 24 * 3600) return 0.45;
    return 0.28;
}

static UIColor *HTCardBase(void) { return [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:0.94]; }

// Pha màu app vào nền thẻ: amount = 1 là màu gốc, 0 là màu nền.
static UIColor *HTMix(UIColor *color, CGFloat amount) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return color;
    return [UIColor colorWithRed:0.09 + (r - 0.09) * amount
                           green:0.09 + (g - 0.09) * amount
                            blue:0.11 + (b - 0.11) * amount alpha:1];
}

@interface HTCard : UIControl
@property (nonatomic, copy) NSArray *requests;          // tin mới nhất trước; nhiều hơn 1 khi đang gộp
@property (nonatomic, copy) NSString *otp;
@property (nonatomic, assign) BOOL compact;     // dạng một dòng trong danh sách chung
@property (nonatomic, strong) UIButton *otpButton;
@property (nonatomic, assign) BOOL gather;      // thẻ gom tin nhóm
@property (nonatomic, copy) void (^onToggle)(void);         // "Xem thêm" / "Thu gọn"
@property (nonatomic, copy) void (^onToggleThread)(void);   // "Xem N tin cũ hơn" / "Gộp lại"
@end

@implementation HTCard

// Một dòng: icon, tên, nội dung, giờ.
- (instancetype)initCompactWithRequests:(NSArray *)requests group:(HTGroup *)group {
    if ((self = [super initWithFrame:CGRectZero])) {
        _requests = [requests copy];
        _compact = YES;
        id request = requests.firstObject;
        BOOL hidden = [HTStore contentHiddenFor:request];
        id content = HTGet(request, @"content");
        NSString *title = (hidden ? nil : HTString(HTGet(content, @"title"))) ?: group.name;
        NSString *message = hidden ? @"Nội dung đang ẩn" : (HTString(HTGet(content, @"message")) ?: HTString(HTGet(content, @"subtitle")) ?: @"");
        message = [[message componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        id date = HTGet(request, @"timestamp");
        NSTimeInterval age = [date isKindOfClass:NSDate.class] ? -[(NSDate *)date timeIntervalSinceNow] : 0;
        CGFloat brightness = HTBrightness(age);

        HTSkin *skin = [HTSkin skinFor:group.color brightness:brightness];
        self.layer.cornerRadius = MIN(HTPrefs.cardCorner, 20);
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [skin applyTo:self];

        UIImageView *icon = [[UIImageView alloc] initWithImage:group.squareIcon];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = UIColor.whiteColor;
        icon.layer.cornerRadius = 24 * HTPrefs.iconCorner;
        icon.layer.cornerCurve = kCACornerCurveContinuous;
        icon.clipsToBounds = YES;

        UIColor *titleColor = HTPrefs.titleColor ?: (HTPrefs.style == HTCardStyleTint || HTPrefs.style == HTCardStyleLiquid) ? skin.ink : skin.accent;
        CGFloat size = HTPrefs.bodySize;
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:title attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:size weight:UIFontWeightHeavy], NSForegroundColorAttributeName: titleColor}];
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  " stringByAppendingString:message] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:size], NSForegroundColorAttributeName: skin.ink}]];
        UILabel *label = [UILabel new];
        label.attributedText = text;
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        [label setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        UILabel *time = [HTCard label:[HTCard timeText:date] font:[UIFont systemFontOfSize:12] color:[skin.ink colorWithAlphaComponent:0.8]];
        [time setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [time setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

        UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label, time]];
        if (requests.count > 1) [line insertArrangedSubview:[HTCard countBadge:requests.count ink:skin.ink] atIndex:2];
        line.spacing = 8;
        line.alignment = UIStackViewAlignmentCenter;
        line.userInteractionEnabled = NO;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:line];
        [NSLayoutConstraint activateConstraints:@[
            [icon.widthAnchor constraintEqualToConstant:24],
            [icon.heightAnchor constraintEqualToConstant:24],
            [self.heightAnchor constraintEqualToConstant:MAX(40, ceil(size * 1.3) + 20)],
            [line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:9],
            [line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [line.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@, %@", group.name, title, message, time.text];
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

// Thẻ gom: "13 tin nhóm", chạm để mở ra các nhóm bên trong.
- (instancetype)initGatherWithRequests:(NSArray *)requests detail:(NSString *)detail open:(BOOL)open {
    if ((self = [super initWithFrame:CGRectZero])) {
        _requests = [requests copy];
        _gather = YES;
        HTSkin *skin = [HTSkin skinFor:[UIColor colorWithWhite:0.78 alpha:1] brightness:0.6];
        self.layer.cornerRadius = HTPrefs.cardCorner;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [skin applyTo:self];

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"person.3.fill"]];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = skin.ink;
        NSString *title = [NSString stringWithFormat:@"%lu tin nhóm", (unsigned long)requests.count];
        UILabel *titleLabel = [HTCard label:title font:[UIFont systemFontOfSize:HTPrefs.titleSize weight:UIFontWeightHeavy] color:skin.ink];
        UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel]];
        text.axis = UILayoutConstraintAxisVertical;
        text.spacing = 2;
        if (detail) [text addArrangedSubview:[HTCard label:detail font:[UIFont systemFontOfSize:HTPrefs.bodySize] color:[skin.ink colorWithAlphaComponent:0.85]]];
        [text setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:open ? @"chevron.up" : @"chevron.down"]];
        arrow.contentMode = UIViewContentModeScaleAspectFit;
        arrow.tintColor = skin.ink;

        UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[icon, text, arrow]];
        line.spacing = 12;
        line.alignment = UIStackViewAlignmentCenter;
        line.userInteractionEnabled = NO;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:line];
        [NSLayoutConstraint activateConstraints:@[
            [icon.widthAnchor constraintEqualToConstant:32],
            [icon.heightAnchor constraintEqualToConstant:26],
            [arrow.widthAnchor constraintEqualToConstant:16],
            [arrow.heightAnchor constraintEqualToConstant:16],
            [line.topAnchor constraintEqualToAnchor:self.topAnchor constant:11],
            [line.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-11],
            [line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@", title, detail ?: @"", open ? @"đang mở" : @"đang gộp"];
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (instancetype)initWithRequests:(NSArray *)requests total:(NSUInteger)total canOpen:(BOOL)canOpen open:(BOOL)open
                           group:(HTGroup *)group width:(CGFloat)width expanded:(BOOL)expanded {
    if ((self = [super initWithFrame:CGRectZero])) {
        _requests = [requests copy];
        id request = requests.firstObject;
        BOOL hidden = [HTStore contentHiddenFor:request];
        id content = HTGet(request, @"content");
        NSString *title = hidden ? nil : HTString(HTGet(content, @"title"));
        NSString *subtitle = hidden ? nil : HTString(HTGet(content, @"subtitle"));
        NSString *message = hidden ? @"Nội dung đang ẩn" : HTString(HTGet(content, @"message"));

        id date = HTGet(request, @"timestamp");
        NSTimeInterval age = [date isKindOfClass:NSDate.class] ? -[(NSDate *)date timeIntervalSinceNow] : 0;
        CGFloat brightness = HTBrightness(age);
        HTCardStyle style = HTPrefs.style;
        if (!hidden && HTPrefs.otp && age < kOTPAge && [HTStore deviceUnlocked]) {
            _otp = [HTStore otpInText:[@[title ?: @"", subtitle ?: @"", message ?: @""] componentsJoinedByString:@"\n"]];
        }

        // Kiểu bong bóng có khung riêng nằm cạnh icon, các kiểu khác dùng chính thẻ làm khung.
        UIView *frame = self;
        if (style == HTCardStyleBubble) {
            frame = [UIView new];
            frame.userInteractionEnabled = NO;
            frame.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:frame];
        }
        HTSkin *skin = [HTSkin skinFor:group.color brightness:brightness];
        frame.layer.cornerRadius = HTPrefs.cardCorner;
        frame.layer.cornerCurve = kCACornerCurveContinuous;
        [skin applyTo:frame];

        // Icon nằm cạnh tiêu đề (gọn) hoặc đứng riêng bên trái.
        BOOL inlineIcon = HTPrefs.fullWidth && (style == HTCardStyleLine || style == HTCardStyleTint);
        BOOL smallIcon = inlineIcon || style == HTCardStyleBand;
        CGFloat iconSize = round((smallIcon ? 26 : 40) * HTPrefs.cardIconScale);
        UIImageView *icon = [[UIImageView alloc] initWithImage:group.squareIcon];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = UIColor.whiteColor;
        icon.layer.cornerRadius = iconSize * HTPrefs.iconCorner;
        icon.layer.cornerCurve = kCACornerCurveContinuous;
        icon.clipsToBounds = YES;
        icon.translatesAutoresizingMaskIntoConstraints = NO;

        // Dải tiêu đề luôn là màu tối nên chữ trên đó luôn trắng, dù nền thẻ sáng.
        UIColor *headInk = style == HTCardStyleBand ? UIColor.whiteColor : skin.ink;
        UIColor *titleColor = HTPrefs.titleColor ?: (style == HTCardStyleBand || style == HTCardStyleTint || style == HTCardStyleLiquid) ? headInk : skin.accent;
        UILabel *titleLabel = [HTCard label:title ?: group.name font:[UIFont systemFontOfSize:HTPrefs.titleSize weight:UIFontWeightHeavy] color:titleColor];
        UILabel *timeLabel = [HTCard label:[HTCard timeText:date] font:[UIFont systemFontOfSize:12]
                                     color:[headInk colorWithAlphaComponent:0.8]];
        [timeLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [timeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIView *filler = [UIView new];
        [filler setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, filler, timeLabel]];
        top.spacing = 8;
        top.alignment = UIStackViewAlignmentCenter;
        if (total > 1) [top insertArrangedSubview:[HTCard countBadge:total ink:headInk] atIndex:1];

        BOOL cut = NO;      // tin dài hơn số dòng cho phép
        UIStackView *body = [UIStackView new];
        body.axis = UILayoutConstraintAxisVertical;
        body.spacing = 2;
        if (subtitle) [body addArrangedSubview:[HTCard label:subtitle font:[UIFont systemFontOfSize:HTPrefs.bodySize weight:UIFontWeightSemibold] color:skin.ink]];
        if (message) {
            UILabel *label = [HTCard label:message font:[UIFont systemFontOfSize:HTPrefs.bodySize] color:skin.ink];
            label.numberOfLines = expanded ? 0 : HTPrefs.lines;
            [body addArrangedSubview:label];

            // Bề ngang thật của nội dung, để biết tin có bị cắt không.
            CGFloat inset = 28;
            if (!smallIcon) inset = style == HTCardStyleColumn ? iconSize + 46 : style == HTCardStyleBubble ? iconSize + 36 : iconSize + 38;
            if (_otp) inset += kOTPWidth + 10;
            CGFloat needed = [message boundingRectWithSize:CGSizeMake(MAX(60, width - inset), CGFLOAT_MAX)
                                                   options:NSStringDrawingUsesLineFragmentOrigin
                                                attributes:@{NSFontAttributeName: label.font} context:nil].size.height;
            if (needed > label.font.lineHeight * (HTPrefs.lines + 0.5)) {
                cut = YES;
            }
        }
        // Tin nhóm vẫn được báo vì có từ khóa: nói rõ lý do.
        NSString *word = hidden ? nil : [HTStore rescueWordFor:request];
        if (word) [body addArrangedSubview:[HTCard label:[@"Có từ khóa: " stringByAppendingString:word]
                                                    font:[UIFont systemFontOfSize:MAX(11, HTPrefs.bodySize - 2) weight:UIFontWeightSemibold] color:skin.accent]];
        // Chỗ dành cho các nút chữ ở cuối thẻ.
        BOOL threadButton = canOpen && total > 1;
        UIView *moreSpace = nil;
        if (cut || threadButton) {
            moreSpace = [UIView new];
            [moreSpace.heightAnchor constraintEqualToConstant:20].active = YES;
            [body addArrangedSubview:moreSpace];
        }
        BOOL hasBody = body.arrangedSubviews.count > 0;

        if (style == HTCardStyleBand) {
            [self layoutBandWithIcon:icon top:top body:hasBody ? body : nil color:HTMix(group.color, 0.12 + 0.30 * brightness)];
        } else {
            UIView *head = top;
            if (inlineIcon) {
                UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, top]];
                row.spacing = 10;
                row.alignment = UIStackViewAlignmentCenter;
                head = row;
            }
            UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[head]];
            stack.axis = UILayoutConstraintAxisVertical;
            stack.spacing = style == HTCardStyleLine || inlineIcon ? 6 : 3;
            stack.userInteractionEnabled = NO;
            stack.translatesAutoresizingMaskIntoConstraints = NO;
            if (hasBody && style == HTCardStyleLine) {
                UIView *line = [UIView new];
                line.backgroundColor = [skin.ink colorWithAlphaComponent:0.2];
                [line.heightAnchor constraintEqualToConstant:1].active = YES;
                [stack addArrangedSubview:line];
            }
            if (hasBody) [stack addArrangedSubview:body];
            if (inlineIcon) {
                [self addSubview:stack];
                [NSLayoutConstraint activateConstraints:@[
                    [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
                    [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:moreSpace ? -8 : -11],
                    [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
                    [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
                ]];
            } else [self layoutStyle:style icon:icon stack:stack frame:frame columnColor:HTMix(group.color, 0.25 + 0.30 * brightness)];
        }
        [NSLayoutConstraint activateConstraints:@[
            [icon.widthAnchor constraintEqualToConstant:iconSize],
            [icon.heightAnchor constraintEqualToConstant:iconSize],
        ]];
        // Thẻ ôm vừa khít nội dung khi nội dung cao hơn mức tối thiểu.
        NSLayoutConstraint *hug = [self.heightAnchor constraintEqualToConstant:0];
        hug.priority = UILayoutPriorityDefaultLow;
        hug.active = YES;

        if (_otp && hasBody) [self addOTPButtonBeside:body];
        UIView *previous = nil;
        if (cut) {
            previous = [self addTextButton:expanded ? @"Thu gọn" : @"Xem thêm" action:@selector(moreTapped)
                                     space:moreSpace after:nil color:skin.accent];
        }
        if (threadButton) {
            NSString *text = open ? @"Gộp lại" : [NSString stringWithFormat:@"Xem %lu tin cũ hơn", (unsigned long)total - 1];
            [self addTextButton:text action:@selector(threadTapped) space:moreSpace after:previous color:skin.accent];
        }
    }
    return self;
}

// Nằm ngoài stack để nhận chạm riêng; phần còn lại của thẻ vẫn là mở app.
- (UIView *)addTextButton:(NSString *)title action:(SEL)action space:(UIView *)space after:(UIView *)previous color:(UIColor *)color {
    HTIconButton *button = [HTIconButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:color forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:MAX(12, HTPrefs.bodySize - 1) weight:UIFontWeightBold];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:previous ? previous.trailingAnchor : space.leadingAnchor constant:previous ? 20 : 0],
        [button.centerYAnchor constraintEqualToAnchor:space.centerYAnchor],
        [button.heightAnchor constraintEqualToConstant:26],
    ]];
    return button;
}

- (void)threadTapped {
    if (self.onToggleThread) self.onToggleThread();
}

+ (UIView *)countBadge:(NSUInteger)count ink:(UIColor *)ink {
    UILabel *badge = [HTCard label:[NSString stringWithFormat:@"%lu tin", (unsigned long)count]
                              font:[UIFont systemFontOfSize:12 weight:UIFontWeightSemibold] color:ink];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.backgroundColor = [ink colorWithAlphaComponent:0.2];
    badge.layer.cornerRadius = 9;
    badge.clipsToBounds = YES;
    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintEqualToConstant:ceil(badge.intrinsicContentSize.width) + 14],
        [badge.heightAnchor constraintEqualToConstant:18],
    ]];
    return badge;
}

- (void)moreTapped {
    if (self.onToggle) self.onToggle();
}

// Dải màu chứa icon, tiêu đề, giờ; nội dung nằm dưới.
- (void)layoutBandWithIcon:(UIView *)icon top:(UIView *)top body:(UIView *)body color:(UIColor *)color {
    UIView *band = [UIView new];
    band.backgroundColor = color;
    band.userInteractionEnabled = NO;
    band.translatesAutoresizingMaskIntoConstraints = NO;
    top.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:band];
    [band addSubview:icon];
    [band addSubview:top];
    [NSLayoutConstraint activateConstraints:@[
        [band.topAnchor constraintEqualToAnchor:self.topAnchor],
        [band.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [band.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [band.heightAnchor constraintGreaterThanOrEqualToConstant:36],
        [band.heightAnchor constraintGreaterThanOrEqualToAnchor:icon.heightAnchor constant:12],
        [band.heightAnchor constraintGreaterThanOrEqualToAnchor:top.heightAnchor constant:12],
        [icon.leadingAnchor constraintEqualToAnchor:band.leadingAnchor constant:11],
        [icon.centerYAnchor constraintEqualToAnchor:band.centerYAnchor],
        [top.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:10],
        [top.trailingAnchor constraintEqualToAnchor:band.trailingAnchor constant:-14],
        [top.centerYAnchor constraintEqualToAnchor:band.centerYAnchor],
    ]];
    if (!body) {
        [band.bottomAnchor constraintEqualToAnchor:self.bottomAnchor].active = YES;
        return;
    }
    body.userInteractionEnabled = NO;
    body.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:body];
    [NSLayoutConstraint activateConstraints:@[
        [body.topAnchor constraintEqualToAnchor:band.bottomAnchor constant:8],
        [body.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [body.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [body.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-11],
    ]];
}

- (void)layoutStyle:(HTCardStyle)style icon:(UIView *)icon stack:(UIView *)stack frame:(UIView *)frame columnColor:(UIColor *)columnColor {
    [self addSubview:icon];
    if (style == HTCardStyleColumn) {
        UIView *column = [UIView new];
        column.backgroundColor = columnColor;
        column.userInteractionEnabled = NO;
        column.translatesAutoresizingMaskIntoConstraints = NO;
        [self insertSubview:column belowSubview:icon];
        [NSLayoutConstraint activateConstraints:@[
            [column.topAnchor constraintEqualToAnchor:self.topAnchor],
            [column.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [column.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [column.widthAnchor constraintEqualToAnchor:icon.widthAnchor constant:20],
        ]];
    }
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.heightAnchor constraintGreaterThanOrEqualToAnchor:icon.heightAnchor constant:style == HTCardStyleBubble ? 8 : 20],
        [stack.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:10],
        [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
    ]];
    if (style == HTCardStyleBubble) {
        [NSLayoutConstraint activateConstraints:@[
            [icon.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [frame.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:8],
            [frame.topAnchor constraintEqualToAnchor:self.topAnchor],
            [frame.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [frame.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor constant:14],
        ]];
    } else {
        [NSLayoutConstraint activateConstraints:@[
            [icon.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:style == HTCardStyleColumn ? 10 : 12],
            [icon.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:style == HTCardStyleColumn ? 22 : 12],
        ]];
    }
}

+ (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    if (HTPrefs.liquid) {       // kính gần như trong suốt: thêm bóng mảnh để chữ không chìm
        label.shadowColor = [UIColor colorWithWhite:0 alpha:0.35];
        label.shadowOffset = CGSizeMake(0, 0.5);
    }
    return label;
}

// Nút nằm ngoài stack (stack không nhận chạm) và chiếm chỗ bên phải phần nội dung.
- (void)addOTPButtonBeside:(UIStackView *)body {
    static const CGFloat width = kOTPWidth, height = 34;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.backgroundColor = [UIColor colorWithRed:0.75 green:0.87 blue:0.59 alpha:1];
    button.layer.cornerRadius = height / 2;
    button.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightBold];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    [button setTitleColor:[UIColor colorWithRed:0.09 green:0.2 blue:0.02 alpha:1] forState:UIControlStateNormal];
    [button setTitle:[@"Copy " stringByAppendingString:self.otp] forState:UIControlStateNormal];
    button.accessibilityLabel = @"Copy mã xác thực";
    [button addTarget:self action:@selector(copyOTP) forControlEvents:UIControlEventTouchUpInside];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:button];
    self.otpButton = button;

    body.layoutMarginsRelativeArrangement = YES;
    body.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 0, 0, width + 10);
    [NSLayoutConstraint activateConstraints:@[
        [body.heightAnchor constraintGreaterThanOrEqualToConstant:height],
        [button.trailingAnchor constraintEqualToAnchor:body.trailingAnchor],
        [button.centerYAnchor constraintEqualToAnchor:body.centerYAnchor],
        [button.widthAnchor constraintEqualToConstant:width],
        [button.heightAnchor constraintEqualToConstant:height],
    ]];
}

// Mã chỉ nằm trên máy này và tự biến mất khỏi clipboard sau 2 phút.
- (void)copyOTP {
    [UIPasteboard.generalPasteboard setItems:@[@{@"public.utf8-plain-text": self.otp}] options:@{
        UIPasteboardOptionLocalOnly: @YES,
        UIPasteboardOptionExpirationDate: [NSDate dateWithTimeIntervalSinceNow:120],
    }];
    [self.otpButton setTitle:@"Đã copy" forState:UIControlStateNormal];
}

+ (NSString *)timeText:(id)date {
    if (![date isKindOfClass:NSDate.class]) return @"";
    NSTimeInterval age = -[(NSDate *)date timeIntervalSinceNow];
    if (age < 60) return @"Vừa xong";
    if (age < 3600) return [NSString stringWithFormat:@"%d phút", (int)(age / 60)];
    if (age < 86400) return [NSString stringWithFormat:@"%d giờ", (int)(age / 3600)];
    return [NSString stringWithFormat:@"%d ngày", (int)(age / 86400)];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

@end

#pragma mark - Hàng vuốt để xóa

static const CGFloat kDeleteWidth = 84;

@interface HTRow : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, strong) HTCard *card;
@property (nonatomic, strong) UIButton *deleteButton;
@property (nonatomic, assign) BOOL open;
@property (nonatomic, assign) CGFloat startX;
@property (nonatomic, copy) void (^willOpen)(HTRow *row);
@property (nonatomic, copy) void (^onDelete)(HTRow *row);
@end

@implementation HTRow

- (instancetype)initWithCard:(HTCard *)card indent:(CGFloat)indent {
    if ((self = [super initWithFrame:CGRectZero])) {
        _card = card;
        _deleteButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _deleteButton.backgroundColor = UIColor.systemRedColor;
        _deleteButton.layer.cornerRadius = HTPrefs.cardCorner;
        _deleteButton.layer.cornerCurve = kCACornerCurveContinuous;
        _deleteButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [_deleteButton setTitle:card.requests.count > 1 ? [NSString stringWithFormat:@"Xóa %lu", (unsigned long)card.requests.count] : @"Xóa" forState:UIControlStateNormal];
        _deleteButton.accessibilityLabel = @"Xóa thông báo này";
        _deleteButton.alpha = 0;
        [_deleteButton addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
        _deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
        card.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_deleteButton];
        [self addSubview:card];
        [NSLayoutConstraint activateConstraints:@[
            [card.topAnchor constraintEqualToAnchor:self.topAnchor],
            [card.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:indent],
            [card.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_deleteButton.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_deleteButton.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_deleteButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_deleteButton.widthAnchor constraintEqualToConstant:kDeleteWidth - 8],
        ]];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        pan.maximumNumberOfTouches = 1;
        pan.delegate = self;
        [self addGestureRecognizer:pan];

        // VoiceOver không vuốt được nên có thêm hành động "Xóa".
        __weak typeof(self) weakSelf = self;
        card.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:@"Xóa" actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
            [weakSelf deleteTapped];
            return YES;
        }]];
    }
    return self;
}

// Chỉ nhận vuốt ngang: sang trái để mở, sang phải để đóng. Vuốt dọc vẫn cuộn danh sách.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (![gesture isKindOfClass:UIPanGestureRecognizer.class]) return [super gestureRecognizerShouldBegin:gesture];
    CGPoint velocity = [(UIPanGestureRecognizer *)gesture velocityInView:self];
    if (fabs(velocity.x) < fabs(velocity.y) * 1.2) return NO;
    return self.open || velocity.x < 0;
}

// Vuốt trái trên màn hình khóa vốn mở camera: bắt cử chỉ đó chờ cử chỉ của thẻ trước.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other isKindOfClass:UIPanGestureRecognizer.class];
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.startX = self.open ? -kDeleteWidth : 0;
        if (self.willOpen) self.willOpen(self);
    }
    CGFloat x = MIN(0, self.startX + [pan translationInView:self].x);
    if (x < -kDeleteWidth) x = -kDeleteWidth + (x + kDeleteWidth) * 0.25;     // ghì lại khi kéo quá
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged:
            self.card.transform = CGAffineTransformMakeTranslation(x, 0);
            self.deleteButton.alpha = MIN(1, -x / (kDeleteWidth * 0.6));
            break;
        case UIGestureRecognizerStateEnded: {
            CGFloat velocity = [pan velocityInView:self].x;
            [self setOpen:velocity < -300 || (velocity < 300 && x < -kDeleteWidth / 2) animated:YES];
            break;
        }
        default:
            [self setOpen:NO animated:YES];
    }
}

- (void)setOpen:(BOOL)open animated:(BOOL)animated {
    _open = open;
    [UIView animateWithDuration:animated ? 0.22 : 0 delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.card.transform = open ? CGAffineTransformMakeTranslation(-kDeleteWidth, 0) : CGAffineTransformIdentity;
        self.deleteButton.alpha = open ? 1 : 0;
    } completion:nil];
}

- (void)deleteTapped {
    if (self.onDelete) self.onDelete(self);
}

@end

#pragma mark - Panel

// Danh sách cuộn được kể cả khi ngón tay đặt lên nút hoặc thẻ, và được ưu tiên hơn cử chỉ của màn hình khóa.
@interface HTScrollView : UIScrollView
@property (nonatomic, assign) BOOL claimsPan;
@end

@implementation HTScrollView
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return self.claimsPan && self.scrollEnabled && gesture == self.panGestureRecognizer
        && [other isKindOfClass:UIPanGestureRecognizer.class] && ![other.view isDescendantOfView:self];
}
@end

// Các tin cùng app, cùng người gửi.
@interface HTThread : NSObject
@property (nonatomic, strong) HTGroup *group;
@property (nonatomic, copy) NSString *key;      // app + người gửi, để nhớ nhóm nào đang mở
@property (nonatomic, assign) BOOL contentHidden;
@property (nonatomic, assign) HTFilterMode mode;
@property (nonatomic, strong) NSMutableArray *requests;
@end

@implementation HTThread
@end

@interface HTPanel ()
@property (nonatomic, strong) UIButton *keypadButton;
@property (nonatomic, strong) UIImageView *keypadIcon;
@property (nonatomic, strong) UIView *keypadGlass;      // nền kính mờ thường
@property (nonatomic, strong) NSMutableSet<NSString *> *openedLines;    // dòng gọn đã bấm để mở thành thẻ
@property (nonatomic, copy) NSArray<HTGroup *> *groups;
@property (nonatomic, copy) NSString *openSection;
@property (nonatomic, copy) NSString *menuSection;      // app đang mở menu nhấn giữ
@property (nonatomic, assign) BOOL confirmingClearAll;
@property (nonatomic, assign) NSInteger page;
@property (nonatomic, assign) NSUInteger flashToken;
@property (nonatomic, strong) HTScrollView *iconsView;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *headerLabel;
@property (nonatomic, strong) UIButton *mainButton;     // Thu gọn / Xong / Xóa hết
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIStackView *actionBar;
@property (nonatomic, assign) BOOL filtering;           // đang mở menu lọc
@property (nonatomic, assign) BOOL filterAll;           // đang chỉnh mức chung, không phải riêng một nhóm
@property (nonatomic, copy) NSString *filterSection;
@property (nonatomic, copy) NSString *filterTitle;      // nil khi mở từ thẻ gom
@property (nonatomic, strong) UIStackView *scopeBar;    // "Nhóm này" / "Mọi tin nhóm"
@property (nonatomic, strong) UILabel *noteLabel;       // giải thích mức đang chọn
@property (nonatomic, strong) NSMutableSet<NSString *> *expandedKeys;       // các tin đang "Xem thêm"
@property (nonatomic, strong) NSMutableSet<NSString *> *expandedSenders;    // các người gửi đang mở tin cũ
@property (nonatomic, strong) UIView *listClip;         // giữ phần mờ dần ở đáy, đứng yên khi cuộn
@property (nonatomic, strong) CAGradientLayer *fade;
@property (nonatomic, strong) HTScrollView *scrollView;
@property (nonatomic, strong) UIStackView *cardStack;
@end

static BOOL sCanBlock;
static NSUInteger sBlockedCount;

@implementation HTPanel

+ (BOOL)canBlock { return sCanBlock; }
+ (void)setCanBlock:(BOOL)canBlock { sCanBlock = canBlock; }
+ (NSUInteger)blockedCount { return sBlockedCount; }
+ (void)setBlockedCount:(NSUInteger)blockedCount { sBlockedCount = blockedCount; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _groups = @[];
        _expandedKeys = [NSMutableSet set];
        _expandedSenders = [NSMutableSet set];
        _openedLines = [NSMutableSet set];
        _topInset = 222;
        _bottomInset = 142;

        // Nhấn giữ trên icon hoặc thẻ không được mở màn hình đổi hình nền. Chỗ trống vẫn như cũ,
        // vì hitTest trả nil ở đó nên cử chỉ này không nhận chạm.
        UILongPressGestureRecognizer *guard = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(guardFired:)];
        guard.minimumPressDuration = 0.15;
        guard.cancelsTouchesInView = NO;
        guard.delaysTouchesEnded = NO;
        guard.delegate = self;
        [self addGestureRecognizer:guard];

        _iconsView = [HTScrollView new];
        _iconsView.clipsToBounds = NO;      // số đếm nhô ra ngoài icon
        _iconsView.showsHorizontalScrollIndicator = NO;
        _iconsView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _iconsView.claimsPan = YES;
        [self addSubview:_iconsView];

        _headerView = [UIView new];
        _headerView.hidden = YES;
        _headerLabel = [UILabel new];
        _headerLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        _headerLabel.textColor = UIColor.whiteColor;
        _headerLabel.adjustsFontSizeToFitWidth = YES;
        _headerLabel.minimumScaleFactor = 0.7;
        [HTPanel addShadow:_headerLabel];
        _mainButton = [HTPanel pill:@"Thu gọn" target:self action:@selector(mainTapped)];
        _cancelButton = [HTPanel pill:@"Hủy" target:self action:@selector(secondTapped)];
        _actionBar = [UIStackView new];
        _actionBar.spacing = 8;
        _actionBar.distribution = UIStackViewDistributionFillProportionally;
        [_headerView addSubview:_headerLabel];
        [_headerView addSubview:_mainButton];
        [_headerView addSubview:_cancelButton];
        [_headerView addSubview:_actionBar];
        _scopeBar = [UIStackView new];
        _scopeBar.spacing = 8;
        _scopeBar.distribution = UIStackViewDistributionFillEqually;
        _scopeBar.hidden = YES;
        [_headerView addSubview:_scopeBar];
        _noteLabel = [UILabel new];
        _noteLabel.font = [UIFont systemFontOfSize:14];
        _noteLabel.textColor = UIColor.whiteColor;
        _noteLabel.numberOfLines = 3;
        _noteLabel.hidden = YES;
        [HTPanel addShadow:_noteLabel];
        [_headerView addSubview:_noteLabel];
        [self addSubview:_headerView];

        _listClip = [UIView new];
        _listClip.hidden = YES;
        _fade = [CAGradientLayer layer];
        _fade.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
        _scrollView = [HTScrollView new];
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.delegate = self;
        _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _cardStack = [UIStackView new];
        _cardStack.axis = UILayoutConstraintAxisVertical;
        _cardStack.spacing = 8;
        [_scrollView addSubview:_cardStack];
        [_listClip addSubview:_scrollView];
        [self addSubview:_listClip];
        [self buildKeypadButton];
    }
    return self;
}

- (void)buildKeypadButton {
    static const CGFloat size = 56;
    UIButton *button = [HTIconButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(0, 0, size, size);
    UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    glass.frame = button.bounds;
    glass.userInteractionEnabled = NO;
    glass.layer.cornerRadius = size / 2;
    glass.layer.borderWidth = 1;
    glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    glass.clipsToBounds = YES;
    [button addSubview:glass];
    _keypadGlass = glass;
    _keypadIcon = [[UIImageView alloc] initWithFrame:button.bounds];
    _keypadIcon.contentMode = UIViewContentModeCenter;
    _keypadIcon.tintColor = UIColor.whiteColor;
    [button addSubview:_keypadIcon];
    [button addTarget:self action:@selector(keypadDown) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [button addTarget:self action:@selector(keypadUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [button addTarget:self action:@selector(keypadTapped) forControlEvents:UIControlEventTouchUpInside];
    _keypadButton = button;
    [self addSubview:button];
    [self updateKeypadButton];
}

// Còn khóa: hình bàn phím số. Đã nhận Face ID: hình ổ khóa mở.
// Thay nền nút bằng mảnh kính lỏng, hoặc gỡ ra khi tắt. Trả về YES nếu đang dùng kính lỏng.
+ (BOOL)dress:(UIButton *)button corner:(CGFloat)corner color:(UIColor *)color alpha:(CGFloat)alpha {
    for (UIView *view in button.subviews.copy) if ([view isKindOfClass:HTLiquidView.class]) [view removeFromSuperview];
    if (!HTPrefs.liquid) return NO;
    HTLiquidView *glass = [[HTLiquidView alloc] initWithColors:@[color] alpha:alpha corner:corner];
    glass.frame = button.bounds;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [button insertSubview:glass atIndex:0];
    return YES;
}

+ (void)paint:(UIButton *)button danger:(BOOL)danger {
    UIColor *color = danger ? UIColor.systemRedColor : [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1];
    BOOL liquid = [self dress:button corner:16 color:color alpha:danger ? 0.7 : HTPrefs.liquidDark];
    button.backgroundColor = liquid ? UIColor.clearColor : danger ? UIColor.systemRedColor : HTCardBase();
}

- (void)updateKeypadButton {
    self.keypadGlass.hidden = [HTPanel dress:self.keypadButton corner:28 color:[UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1] alpha:HTPrefs.liquidDark];
    BOOL unlocked = [HTStore deviceUnlocked];
    self.keypadButton.hidden = !HTPrefs.keypad;
    self.keypadButton.accessibilityLabel = unlocked ? @"Mở máy" : @"Nhập mật mã";
    self.keypadIcon.image = [UIImage systemImageNamed:unlocked ? @"lock.open.fill" : @"circle.grid.3x3.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:unlocked ? 21 : 23 weight:UIImageSymbolWeightMedium]];
}

- (void)keypadDown {
    [UIView animateWithDuration:0.12 animations:^{ self.keypadButton.transform = CGAffineTransformMakeScale(0.9, 0.9); }];
}

- (void)keypadUp {
    [UIView animateWithDuration:0.2 animations:^{ self.keypadButton.transform = CGAffineTransformIdentity; }];
}

- (void)keypadTapped {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (self.onKeypad) self.onKeypad();
}

+ (UIButton *)pill:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    button.layer.cornerRadius = 16;
    [HTPanel paint:button danger:NO];
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

+ (void)addShadow:(UIView *)view {
    view.layer.shadowColor = UIColor.blackColor.CGColor;
    view.layer.shadowOpacity = 0.35;
    view.layer.shadowRadius = 4;
    view.layer.shadowOffset = CGSizeMake(0, 1);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self.iconsView && self.iconsView.scrollEnabled) return hit;
    return (hit == self || hit == self.iconsView || hit == self.headerView || hit == self.listClip || hit == self.actionBar || hit == self.scopeBar) ? nil : hit;
}

// Vừa lên màn hình: tính lại xem ô thông báo gốc nào cần ẩn.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && [HTStore shared].onChange) [HTStore shared].onChange(nil);
}

- (void)setTopInset:(CGFloat)topInset {
    if (fabs(_topInset - topInset) < 0.5) return;
    _topInset = topInset;
    [self setNeedsLayout];
}

- (void)setBottomInset:(CGFloat)bottomInset {
    if (fabs(_bottomInset - bottomInset) < 0.5) return;
    _bottomInset = bottomInset;
    [self setNeedsLayout];
}

- (BOOL)isWallpaperGesture:(UIGestureRecognizer *)gesture {
    return gesture && self.wallpaperGesture && gesture == self.wallpaperGesture();
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return ![self isWallpaperGesture:other];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [self isWallpaperGesture:other];
}

// Tắt rồi bật lại ngay để hủy lần nhấn đang được iOS theo dõi.
- (void)guardFired:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan || !self.wallpaperGesture) return;
    UIGestureRecognizer *gesture = self.wallpaperGesture();
    if (!gesture.enabled) return;
    gesture.enabled = NO;
    gesture.enabled = YES;
}

- (CGFloat)panelWidth {
    return self.bounds.size.width > 100 ? self.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
}

#pragma mark Trạng thái

- (HTGroup *)groupFor:(NSString *)section {
    if (!section) return nil;
    for (HTGroup *group in self.groups) {
        if ([group.section isEqualToString:section]) return group;
    }
    return nil;
}

// Không kể tin bị chặn hẳn.
- (NSUInteger)totalCount {
    NSUInteger total = 0;
    for (HTGroup *group in self.groups) total += group.requests.count;
    return total;
}

// Tin "Ẩn" không vào danh sách chung.
- (BOOL)hasFeed {
    for (HTGroup *group in self.groups) {
        for (id request in group.requests) if ([HTStore filterModeFor:request] != HTFilterHide) return YES;
    }
    return NO;
}

- (void)reload {
    self.groups = [HTStore shared].groups;
    // Máy vừa khóa lại: đóng menu lọc vì nó có tên nhóm.
    if (self.filtering && !self.filterAll && !HTPrefs.alwaysShow && ![HTStore deviceUnlocked]) self.filtering = NO;
    if ([self groupFor:self.openSection].requests.count == 0) self.openSection = nil;
    if (![self groupFor:self.menuSection]) self.menuSection = nil;
    if ([self totalCount] == 0) self.confirmingClearAll = NO;
    if (![self paged] || self.page * ([self maxCells] - 1) >= (NSInteger)self.groups.count) self.page = 0;
    [self rebuildIcons];
    [self rebuildCards];
    [self updateKeypadButton];
    [self setNeedsLayout];
}

- (void)collapse {
    self.flashToken++;
    self.confirmingClearAll = NO;
    self.filtering = NO;
    self.menuSection = nil;
    self.openSection = nil;
    [self.expandedKeys removeAllObjects];
    [self.expandedSenders removeAllObjects];
    [self.openedLines removeAllObjects];
    self.scrollView.contentOffset = CGPointZero;
    self.page = 0;
    [self reload];
}

// Tự thu lại nếu sau một lúc không ai chạm vào.
- (void)collapseAfter:(NSTimeInterval)delay {
    NSUInteger token = ++self.flashToken;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf.flashToken == token) [weakSelf collapse];
    });
}

- (void)flashSection:(NSString *)section {
    // Người dùng đang xem app khác hoặc đang mở menu thì không cướp chỗ.
    if (self.confirmingClearAll || self.menuSection || self.filtering) return;
    if (HTPrefs.feedMode != 0) return;      // danh sách chung đã đưa tin mới lên đầu
    if (self.openSection && ![self.openSection isEqualToString:section]) return;
    BOOL alreadyReading = self.openSection != nil;
    self.openSection = section;
    [self reload];
    if (!alreadyReading) [self collapseAfter:kFlashDuration];
}

#pragma mark Hàng icon

- (BOOL)swipeMode { return HTPrefs.rowMode == 2; }
- (NSInteger)perRow { return HTPrefs.rowMode == 0 ? 6 : 7; }
- (NSInteger)maxCells { return [self perRow] * 2; }
- (BOOL)paged { return ![self swipeMode] && (NSInteger)self.groups.count > [self maxCells]; }

- (CGFloat)iconSize {
    CGFloat size = round(kFullIcon * HTPrefs.iconScale);
    if ([self swipeMode]) return size;
    // Icon to quá thì tự co lại cho đủ số icon một hàng.
    NSInteger perRow = [self perRow];
    return MIN(size, floor(([self panelWidth] - 2 * kSideMargin - (perRow - 1) * 8) / perRow));
}

- (void)rebuildIcons {
    for (UIView *view in self.iconsView.subviews.copy) [view removeFromSuperview];

    NSInteger count = self.groups.count;
    BOOL paged = [self paged];
    NSInteger pageSize = paged ? [self maxCells] - 1 : count;
    NSInteger start = paged ? self.page * pageSize : 0;
    NSInteger end = MIN(start + pageSize, count);

    for (NSInteger i = start; i < end; i++) [self.iconsView addSubview:[self iconForGroup:self.groups[i]]];
    if (paged) {
        NSInteger left = count - end;
        HTIconButton *more = [HTIconButton buttonWithType:UIButtonTypeCustom];
        more.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
        more.layer.cornerRadius = [self iconSize] * 0.225;
        more.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        [more setTitle:left > 0 ? [NSString stringWithFormat:@"+%ld", (long)left] : @"‹" forState:UIControlStateNormal];
        more.accessibilityLabel = left > 0 ? @"Xem thêm app" : @"Về trang đầu";
        [more addTarget:self action:@selector(moreTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.iconsView addSubview:more];
    }
}

- (UIView *)iconForGroup:(HTGroup *)group {
    CGFloat size = [self iconSize];
    HTIconButton *button = [HTIconButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityIdentifier = group.section;
    NSUInteger count = group.requests.count;
    button.accessibilityLabel = count == 0 ? [NSString stringWithFormat:@"%@, đã ghim, không có thông báo, chạm để mở app", group.name]
        : [NSString stringWithFormat:@"%@, %lu thông báo%@", group.name, (unsigned long)count, group.pinned ? @", đã ghim" : @""];
    [button addTarget:self action:@selector(iconTapped:) forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(iconPressed:)];
    press.minimumPressDuration = 0.4;
    [button addGestureRecognizer:press];
    if (HTPrefs.shadow) [HTPanel addShadow:button];

    UIImageView *image = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    image.image = group.icon;
    image.contentMode = UIViewContentModeScaleAspectFit;
    image.tintColor = UIColor.whiteColor;
    image.layer.cornerRadius = size * 0.225;
    image.layer.cornerCurve = kCACornerCurveContinuous;
    image.clipsToBounds = YES;
    if ([group.section isEqualToString:self.menuSection ?: self.openSection]) {
        image.layer.borderWidth = 2;
        image.layer.borderColor = UIColor.whiteColor.CGColor;
    }
    image.alpha = count == 0 && HTPrefs.dimPins ? 0.6 : 1;
    [button addSubview:image];

    UILabel *badge = [UILabel new];
    badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    badge.text = count > 99 ? @"99+" : [NSString stringWithFormat:@"%lu", (unsigned long)count];
    badge.textColor = UIColor.whiteColor;
    badge.textAlignment = NSTextAlignmentCenter;
    badge.backgroundColor = UIColor.systemRedColor;
    CGFloat width = MAX(18, ceil(badge.intrinsicContentSize.width) + 9);
    badge.frame = CGRectMake(size - width + 6, -6, width, 18);
    badge.layer.cornerRadius = 9;
    badge.clipsToBounds = YES;
    if (count > 0) [button addSubview:badge];

    if (group.pinned && HTPrefs.showPin) {
        UIImageView *pin = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pin.fill"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:6 weight:UIImageSymbolWeightBold]]];
        pin.contentMode = UIViewContentModeCenter;
        pin.tintColor = [UIColor colorWithRed:0.25 green:0.14 blue:0.01 alpha:1];
        pin.backgroundColor = [UIColor colorWithRed:0.98 green:0.78 blue:0.46 alpha:1];
        pin.frame = CGRectMake(-3, size - 9, 12, 12);
        pin.layer.cornerRadius = 6;
        pin.clipsToBounds = YES;
        [button addSubview:pin];
    }
    return button;
}

#pragma mark Tiêu đề, menu, danh sách thẻ

- (void)rebuildCards {
    for (UIView *view in self.cardStack.arrangedSubviews.copy) [view removeFromSuperview];
    for (UIView *view in self.actionBar.arrangedSubviews.copy) [view removeFromSuperview];
    HTGroup *menu = [self groupFor:self.menuSection];
    HTGroup *group = [self groupFor:self.openSection];
    BOOL confirming = self.confirmingClearAll;

    for (UIView *view in self.scopeBar.arrangedSubviews.copy) [view removeFromSuperview];
    self.scopeBar.hidden = self.noteLabel.hidden = YES;
    if (self.filtering && !menu && !confirming) { [self buildFilterMenu]; return; }

    BOOL feed = !group && !menu && !confirming && HTPrefs.feedMode != 0 && [self hasFeed];
    // Kiểu đồng hồ gọn bỏ luôn dòng "Tất cả" để thẻ lên cao hơn.
    self.headerView.hidden = !group && !menu && !confirming && (!feed || HTPrefs.clockCompact);
    self.listClip.hidden = (!group && !feed) || menu || confirming;
    self.mainButton.hidden = feed;
    self.cancelButton.hidden = feed || (menu && !confirming);
    [self.cancelButton setTitle:confirming ? @"Hủy" : @"⋯" forState:UIControlStateNormal];
    self.cancelButton.accessibilityLabel = confirming ? @"Hủy" : @"Ghim, đổi thứ tự, xóa";
    self.actionBar.hidden = !menu || confirming;
    [self.mainButton setTitle:confirming ? @"Xóa hết" : menu ? @"Xong" : @"Thu gọn" forState:UIControlStateNormal];
    [HTPanel paint:self.mainButton danger:confirming];
    [HTPanel paint:self.cancelButton danger:NO];

    if (confirming) {
        self.headerLabel.text = [NSString stringWithFormat:@"Xóa hết %lu thông báo?", (unsigned long)[self totalCount]];
        return;
    }
    if (menu) {
        self.headerLabel.text = menu.name;
        [self buildMenuFor:menu];
        return;
    }
    if (!group && !feed) return;

    NSArray<HTThread *> *threads;
    if (feed) {
        self.headerLabel.text = [NSString stringWithFormat:@"Tất cả · %lu", (unsigned long)[self totalCount]];
        threads = [self threadsOf:self.groups];
    } else {
        self.headerLabel.text = group.name;
        threads = [self threadsOf:@[group]];
    }

    CGFloat cardWidth = [self panelWidth] - 2 * kSideMargin;
    NSInteger shown = 0, limit = feed ? HTPrefs.feedLimit : 30;
    NSMutableArray<HTThread *> *gathered = [NSMutableArray array];
    for (HTThread *thread in threads) {
        // Bấm icon thì tin "Ẩn" cũng xem được, nằm trong thẻ gom.
        if (thread.mode == HTFilterGather || (thread.mode == HTFilterHide && !feed)) [gathered addObject:thread];
        else if (thread.mode == HTFilterOff && shown < limit) {
            shown++;
            [self addThread:thread feed:feed width:cardWidth indent:0];
        }
    }
    if (gathered.count) [self addGather:gathered feed:feed width:cardWidth openByDefault:!feed && shown == 0];
}

- (void)addThread:(HTThread *)thread feed:(BOOL)feed width:(CGFloat)width indent:(CGFloat)indent {
    NSArray *requests = thread.requests;
    BOOL open = requests.count > 1 && !thread.contentHidden && [self.expandedSenders containsObject:thread.key];
    if (feed && HTPrefs.feedMode == 1 && !open && ![self.openedLines containsObject:thread.key]) {
        [self addRowWithCard:[[HTCard alloc] initCompactWithRequests:requests group:thread.group] thread:thread indent:indent];
        return;
    }
    // Đang gộp: thẻ đại diện cho cả nhóm. Đang mở: mỗi tin một thẻ, vuốt xóa được từng tin.
    [self addCardFor:open ? @[requests.firstObject] : requests total:requests.count canOpen:!thread.contentHidden
                open:open thread:thread width:width indent:indent];
    if (!open) return;
    for (NSUInteger i = 1; i < MIN(requests.count, 20u); i++) {
        [self addCardFor:@[requests[i]] total:1 canOpen:NO open:NO thread:thread width:width indent:indent + 16];
    }
}

// Một thẻ cho mọi tin nhóm, nằm cuối danh sách. App chỉ có tin nhóm thì mở sẵn.
- (void)addGather:(NSArray<HTThread *> *)threads feed:(BOOL)feed width:(CGFloat)width openByDefault:(BOOL)openByDefault {
    NSMutableArray *requests = [NSMutableArray array];
    BOOL hidden = NO;
    for (HTThread *thread in threads) {
        [requests addObjectsFromArray:thread.requests];
        hidden |= thread.contentHidden;
    }
    NSString *key = feed ? @"#gom" : [@"#gom|" stringByAppendingString:self.openSection ?: @""];
    BOOL open = [self.expandedSenders containsObject:key] != openByDefault;
    // Đang ẩn nội dung thì không để lộ có bao nhiêu nhóm.
    NSString *detail = hidden ? nil : [NSString stringWithFormat:@"Từ %lu nhóm", (unsigned long)threads.count];
    HTCard *card = [[HTCard alloc] initGatherWithRequests:requests detail:detail open:open];
    __weak typeof(self) weakSelf = self;
    card.onToggle = ^{ [weakSelf toggle:key in:weakSelf.expandedSenders]; };
    [self addRowWithCard:card thread:nil indent:0];
    if (!open) return;
    for (HTThread *thread in [threads subarrayWithRange:NSMakeRange(0, MIN(threads.count, 30u))]) {
        [self addThread:thread feed:feed width:width indent:12];
    }
}

- (NSDate *)dateOf:(id)request {
    id date = HTGet(request, @"timestamp");
    return [date isKindOfClass:NSDate.class] ? date : NSDate.distantPast;
}

// Gộp theo người gửi rồi xếp nhóm có tin mới nhất lên trước, không phân biệt app hay ghim.
// Tin đang ẩn nội dung thì gộp chung theo app, không để lộ có bao nhiêu người gửi.
- (NSArray<HTThread *> *)threadsOf:(NSArray<HTGroup *> *)groups {
    NSMutableArray<HTThread *> *threads = [NSMutableArray array];
    for (HTGroup *group in groups) {
        NSMutableDictionary<NSString *, HTThread *> *bySender = [NSMutableDictionary dictionary];
        for (id request in group.requests) {
            BOOL hidden = [HTStore contentHiddenFor:request];
            NSString *sender = hidden ? @"" : (HTString(HTGet(HTGet(request, @"content"), @"title")) ?: @"");
            BOOL merge = HTPrefs.groupSender && (hidden || sender.length > 0);
            // Tin có từ khóa đứng riêng, không lẫn vào thẻ đã lọc của cùng nhóm.
            HTFilterMode mode = [HTStore filterModeFor:request];
            NSString *mergeKey = hidden ? @"#ẩn" : sender;
            if (mode != HTFilterOff) mergeKey = [NSString stringWithFormat:@"#lọc%ld|%@", (long)mode, mergeKey];
            HTThread *thread = merge ? bySender[mergeKey] : nil;
            if (!thread) {
                thread = [HTThread new];
                thread.group = group;
                thread.contentHidden = hidden;
                thread.mode = mode;
                thread.requests = [NSMutableArray array];
                thread.key = [NSString stringWithFormat:@"%@|%@", group.section,
                    merge ? mergeKey : ([[HTStore shared] keyOf:request] ?: @"")];
                [threads addObject:thread];
                if (merge) bySender[mergeKey] = thread;
            }
            [thread.requests addObject:request];
        }
    }
    [threads sortUsingComparator:^NSComparisonResult(HTThread *a, HTThread *b) {
        return [[self dateOf:b.requests.firstObject] compare:[self dateOf:a.requests.firstObject]];
    }];
    return threads;
}

- (void)addCardFor:(NSArray *)requests total:(NSUInteger)total canOpen:(BOOL)canOpen open:(BOOL)open
            thread:(HTThread *)thread width:(CGFloat)width indent:(CGFloat)indent {
    NSString *key = [[HTStore shared] keyOf:requests.firstObject] ?: @"";
    HTCard *card = [[HTCard alloc] initWithRequests:requests total:total canOpen:canOpen open:open group:thread.group
                                              width:width - indent expanded:[self.expandedKeys containsObject:key]];
    __weak typeof(self) weakSelf = self;
    NSString *threadKey = thread.key;
    card.onToggle = ^{ [weakSelf toggle:key in:weakSelf.expandedKeys]; };
    card.onToggleThread = ^{ [weakSelf toggle:threadKey in:weakSelf.expandedSenders]; };
    [self addRowWithCard:card thread:thread indent:indent];
}

- (void)addRowWithCard:(HTCard *)card thread:(HTThread *)thread indent:(CGFloat)indent {
    __weak typeof(self) weakSelf = self;
    if (card.compact) {
        NSString *threadKey = thread.key;
        card.onToggle = ^{ [weakSelf toggle:threadKey in:weakSelf.openedLines]; };
    }
    [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
    // Nhấn giữ thẻ để đặt mức lọc. Đang ẩn nội dung thì không mở, vì menu có tên nhóm.
    if (card.gather || !thread.contentHidden) {
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(cardPressed:)];
        press.minimumPressDuration = 0.45;
        [card addGestureRecognizer:press];
    }
    HTRow *row = [[HTRow alloc] initWithCard:card indent:indent];
    row.willOpen = ^(HTRow *opening) {
        weakSelf.flashToken++;      // đang thao tác thì đừng tự thu lại
        [weakSelf closeRowsExcept:opening];
    };
    row.onDelete = ^(HTRow *deleting) { [weakSelf clear:deleting.card.requests]; };
    [self.cardStack addArrangedSubview:row];
}

- (void)buildMenuFor:(HTGroup *)group {
    NSMutableArray<NSString *> *visiblePins = [NSMutableArray array];
    for (HTGroup *item in self.groups) if (item.pinned) [visiblePins addObject:item.section];
    NSUInteger index = [visiblePins indexOfObject:group.section];
    if (group.pinned && index > 0) [self addAction:@"←" label:@"Đưa sang trái" selector:@selector(moveLeft)];
    if (group.pinned && index + 1 < visiblePins.count) [self addAction:@"→" label:@"Đưa sang phải" selector:@selector(moveRight)];
    [self addAction:group.pinned ? @"Bỏ ghim" : @"Ghim lên đầu" label:nil selector:@selector(togglePin)];
    if (group.requests.count) [self addAction:[NSString stringWithFormat:@"Xóa %lu tin", (unsigned long)group.requests.count] label:nil selector:@selector(clearApp)];
    if ([self totalCount]) [self addAction:@"Xóa hết app" label:@"Xóa hết thông báo của mọi app" selector:@selector(askClearAll)];
}

#pragma mark Menu lọc

- (void)cardPressed:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan || ![press.view isKindOfClass:HTCard.class]) return;
    HTCard *card = (HTCard *)press.view;
    id request = card.requests.firstObject;
    self.filterTitle = card.gather ? nil : HTString(HTGet(HTGet(request, @"content"), @"title"));
    self.filterSection = HTString(HTGet(request, @"sectionIdentifier"));
    if (!card.gather && (!self.filterTitle || !self.filterSection)) return;     // tin không có tiêu đề thì không biết là nhóm nào
    self.filterAll = card.gather;
    self.filtering = YES;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [self reload];
    [self collapseAfter:20];
}

- (void)buildFilterMenu {
    self.headerView.hidden = NO;
    self.listClip.hidden = YES;
    self.actionBar.hidden = self.mainButton.hidden = self.noteLabel.hidden = NO;
    self.cancelButton.hidden = YES;
    [self.mainButton setTitle:@"Xong" forState:UIControlStateNormal];
    [HTPanel paint:self.mainButton danger:NO];

    HTFilter *filter = HTPrefs.filter;
    // Tin riêng (không phải nhóm Cộng đồng) thì chỉ đặt được cho riêng người đó.
    if (self.filterTitle && [filter isGroupTitle:self.filterTitle]) {
        self.scopeBar.hidden = NO;
        [self addChoice:@"Nhóm này" tag:0 selected:!self.filterAll action:@selector(scopeChosen:) to:self.scopeBar];
        [self addChoice:@"Mọi tin nhóm" tag:1 selected:self.filterAll action:@selector(scopeChosen:) to:self.scopeBar];
    }
    self.headerLabel.text = self.filterAll ? @"Lọc mọi tin nhóm" : [@"Lọc: " stringByAppendingString:self.filterTitle ?: @""];
    HTFilterMode mode = self.filterAll ? filter.mode : [filter modeFor:self.filterSection title:self.filterTitle];
    NSArray<NSString *> *names = @[@"Không lọc", @"Gom lại", @"Ẩn", @"Chặn hẳn"];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        [self addChoice:names[i] tag:i selected:i == mode action:@selector(filterChosen:) to:self.actionBar];
    }
    NSString *blocked = !HTPanel.canBlock ? @"Máy này chưa chặn được tiếng: tin chỉ bị ẩn, máy vẫn kêu."
        : HTPanel.blockedCount ? [NSString stringWithFormat:@"Không hiện, không kêu, không rung. Đã chặn %lu tin từ lần respring gần nhất. Đổi lại trong Cài đặt.", (unsigned long)HTPanel.blockedCount]
        : @"Không hiện, không kêu, không rung. Đổi lại, nhập từ khóa riêng trong Cài đặt > TbaoHTPN.";
    self.noteLabel.text = @[@"Hiện như thông báo thường.", @"Dồn vào một thẻ ở cuối danh sách. Máy vẫn kêu.",
        @"Không có trong danh sách, bấm icon app để xem. Máy vẫn kêu.", blocked][mode];
}

- (void)addChoice:(NSString *)title tag:(NSInteger)tag selected:(BOOL)selected action:(SEL)action to:(UIStackView *)bar {
    UIButton *button = [HTPanel pill:title target:self action:action];
    button.tag = tag;
    if (selected) {
        button.layer.borderWidth = 2;
        button.layer.borderColor = UIColor.whiteColor.CGColor;
        button.accessibilityTraits |= UIAccessibilityTraitSelected;
    }
    [bar addArrangedSubview:button];
}

- (void)scopeChosen:(UIButton *)button {
    self.filterAll = button.tag == 1;
    [self reload];
    [self collapseAfter:20];
}

- (void)filterChosen:(UIButton *)button {
    if (self.filterAll) [HTPrefs setFilterMode:button.tag];
    else [HTPrefs setFilterMode:button.tag section:self.filterSection title:self.filterTitle];
    [self reload];
    [self collapseAfter:20];
}

- (void)addAction:(NSString *)title label:(NSString *)label selector:(SEL)selector {
    UIButton *button = [HTPanel pill:title target:self action:selector];
    if (label) button.accessibilityLabel = label;
    [self.actionBar addArrangedSubview:button];
}

#pragma mark Bố cục

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (width < 100 || height < 100) return;

    CGFloat size = [self iconSize];
    NSArray<UIView *> *icons = self.iconsView.subviews;
    NSInteger count = icons.count;
    CGFloat iconsHeight = 0;
    if ([self swipeMode]) {
        // Một hàng: vừa màn hình thì cân giữa, dài hơn thì vuốt ngang.
        // Chỉ dư một chút thì khít lại cho vừa, khỏi để icon cuối sát mép.
        CGFloat gap = 18, side = kSideMargin + 6;
        if (count > 1) {
            CGFloat tight = (width - 2 * side - count * size) / (count - 1);
            if (tight < gap) gap = MAX(14, tight);      // vẫn dư thì để icon cuối ló ra, vuốt ngang để xem
        }
        CGFloat total = count > 0 ? count * size + (count - 1) * gap : 0;
        CGFloat left = MAX(side, (width - total) / 2);
        for (NSInteger i = 0; i < count; i++) icons[i].frame = CGRectMake(left + i * (size + gap), 0, size, size);
        iconsHeight = count > 0 ? size : 0;
        CGFloat contentWidth = MAX(width, total + 2 * left);
        self.iconsView.contentSize = CGSizeMake(contentWidth, iconsHeight);
        self.iconsView.scrollEnabled = contentWidth > width + 1;
    } else {
        // Hàng cuối cân giữa.
        NSInteger perRow = [self perRow], rows = (count + perRow - 1) / perRow;
        CGFloat gap = MIN(20, (width - 2 * kSideMargin - perRow * size) / (perRow - 1));
        iconsHeight = rows > 0 ? rows * size + (rows - 1) * kRowGap : 0;
        for (NSInteger i = 0; i < count; i++) {
            NSInteger row = i / perRow, column = i % perRow, inRow = MIN(perRow, count - row * perRow);
            CGFloat rowWidth = inRow * size + (inRow - 1) * gap;
            icons[i].frame = CGRectMake((width - rowWidth) / 2 + column * (size + gap), row * (size + kRowGap), size, size);
        }
        self.iconsView.contentSize = CGSizeMake(width, iconsHeight);
        self.iconsView.scrollEnabled = NO;
    }

    // Tự giãn: còn dư chỗ thì chia vào các khe, nhiều tin thì khít lại. slack = 0 đến 1.
    CGFloat cardsWidth = width - 2 * kSideMargin, contentHeight = 0, slack = 0;
    NSInteger rowGaps = MAX(0, (NSInteger)self.cardStack.arrangedSubviews.count - 1);
    if (!self.listClip.hidden) {
        // Đo với khe hiện có rồi trừ ra, để không phải đổi khe qua lại mỗi lần tính bố cục.
        contentHeight = [self.cardStack systemLayoutSizeFittingSize:CGSizeMake(cardsWidth, 0)
                                      withHorizontalFittingPriority:UILayoutPriorityRequired
                                            verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height
            - rowGaps * (self.cardStack.spacing - HTPrefs.cardGap);
        if (HTPrefs.autoSpace) {
            CGFloat used = self.topInset + iconsHeight + 14 + (self.headerView.hidden ? 0 : 40) + contentHeight;
            slack = MIN(1, MAX(0, (height - self.bottomInset - used) / (10 + 12 + rowGaps * 7.0)));
        }
        CGFloat spacing = HTPrefs.cardGap + 7 * slack;
        if (fabs(self.cardStack.spacing - spacing) > 0.1) self.cardStack.spacing = spacing;
        contentHeight += rowGaps * (self.cardStack.spacing - HTPrefs.cardGap);
    } else if (HTPrefs.autoSpace) slack = 1;
    CGFloat iconsTop = self.topInset + 10 * slack;
    self.iconsView.frame = CGRectMake(0, iconsTop, width, iconsHeight);
    CGFloat maxOffset = MAX(0, self.iconsView.contentSize.width - width);
    if (!self.iconsView.isDragging && !self.iconsView.isDecelerating && self.iconsView.contentOffset.x > maxOffset) {
        self.iconsView.contentOffset = CGPointMake(maxOffset, 0);
    }

    self.keypadButton.center = CGPointMake(width / 2, height - HTPrefs.keypadBottom);

    CGFloat headerTop = iconsTop + iconsHeight + 14 + 12 * slack;
    CGFloat mainWidth = self.mainButton.hidden ? 0 : 80, cancelWidth = self.cancelButton.hidden ? 0 : 64;     // gồm cả khoảng hở 8pt
    CGFloat actionTop = self.scopeBar.hidden ? 42 : 84;
    self.headerView.frame = CGRectMake(kSideMargin, headerTop, cardsWidth,
                                       self.actionBar.hidden ? 32 : actionTop + 34 + (self.noteLabel.hidden ? 0 : 64));
    self.scopeBar.frame = CGRectMake(0, 42, cardsWidth, 34);
    self.noteLabel.frame = CGRectMake(4, actionTop + 42, cardsWidth - 8, 56);
    self.mainButton.frame = CGRectMake(cardsWidth - mainWidth, 0, mainWidth, 32);
    self.cancelButton.frame = CGRectMake(cardsWidth - mainWidth - cancelWidth, 0, 56, 32);
    self.headerLabel.frame = CGRectMake(4, 0, cardsWidth - mainWidth - cancelWidth - 16, 32);
    self.actionBar.frame = CGRectMake(0, actionTop, cardsWidth, 34);

    if (self.listClip.hidden) return;
    CGFloat cardsTop = headerTop + (self.headerView.hidden ? 0 : 40);
    CGFloat room = MAX(80, height - self.bottomInset - cardsTop);
    BOOL scrolls = contentHeight > room + 1;
    CGFloat cardsHeight = scrolls ? room : contentHeight;
    self.cardStack.frame = CGRectMake(0, 0, cardsWidth, contentHeight);
    self.listClip.frame = CGRectMake(kSideMargin, cardsTop, cardsWidth, cardsHeight);
    self.scrollView.frame = self.listClip.bounds;
    [self.cardStack layoutIfNeeded];     // cần vị trí từng thẻ để làm mờ đáy
    // Chừa thêm đáy để thẻ cuối cuộn lên khỏi phần mờ.
    self.scrollView.contentSize = CGSizeMake(cardsWidth, contentHeight + (scrolls ? kFadeHeight : 0));
    self.scrollView.scrollEnabled = scrolls;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fade.frame = self.listClip.bounds;
    self.fade.locations = @[@0, @(1 - kFadeHeight / MAX(cardsHeight, kFadeHeight + 1)), @1];
    // Mask làm hỏng hiệu ứng kính mờ, nên với nền kính thì làm mờ từng thẻ ở đáy.
    self.listClip.layer.mask = scrolls && ![HTSkin glass] ? self.fade : nil;
    [CATransaction commit];
    self.listClip.clipsToBounds = YES;
    [self fadeRowsAtBottom];
}

// Nền kính: thẻ chạm đáy thì nép xuống dưới thẻ trên, nhỏ lại và mờ dần, không bị cắt ngang.
- (void)fadeRowsAtBottom {
    BOOL active = [HTSkin glass] && self.scrollView.scrollEnabled;
    CGFloat visibleBottom = self.scrollView.contentOffset.y + self.scrollView.bounds.size.height;
    NSInteger index = 0;
    for (UIView *row in self.cardStack.arrangedSubviews) {
        CGFloat height = MAX(1, row.bounds.size.height), top = row.center.y - height / 2;
        CGFloat shown = active ? MIN(1, MAX(0, (visibleBottom - top) / height)) : 1;
        CGFloat alpha = MIN(1, MAX(0, (shown - 0.4) / 0.6));
        CGAffineTransform transform = CGAffineTransformIdentity;
        if (shown < 1) {
            CGFloat scale = 0.92 + 0.08 * shown;
            transform = CGAffineTransformMakeTranslation(0, -(1 - shown) * height + height * (1 - scale) / 2);
            transform = CGAffineTransformScale(transform, scale, scale);
        }
        if (row.alpha != alpha) row.alpha = alpha;
        if (!CGAffineTransformEqualToTransform(row.transform, transform)) row.transform = transform;
        CGFloat depth = active ? -index : 0;        // thẻ dưới nằm sau thẻ trên
        if (row.layer.zPosition != depth) row.layer.zPosition = depth;
        index++;
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == self.scrollView) [self fadeRowsAtBottom];
}

#pragma mark Chạm

- (void)iconTapped:(UIButton *)button {
    self.flashToken++;
    NSString *section = button.accessibilityIdentifier;
    BOOL wasMenu = self.menuSection != nil || self.confirmingClearAll || self.filtering;
    self.confirmingClearAll = NO;
    self.filtering = NO;
    self.menuSection = nil;
    // App ghim không có thông báo: icon là lối tắt mở app. Đang mở menu thì chỉ đóng menu.
    if ([self groupFor:section].requests.count == 0) {
        [self reload];
        if (!wasMenu) [[HTStore shared] openApp:section];
        return;
    }
    self.openSection = !wasMenu && [section isEqualToString:self.openSection] ? nil : section;
    self.scrollView.contentOffset = CGPointZero;
    [self reload];
}

- (void)moreTapped {
    self.flashToken++;
    self.confirmingClearAll = NO;
    self.menuSection = nil;
    self.openSection = nil;
    self.page++;        // reload tự quay về 0 khi hết trang
    [self reload];
}

// Nhấn giữ icon: ghim, đổi chỗ, xóa.
- (void)iconPressed:(UILongPressGestureRecognizer *)press {
    if (press.state == UIGestureRecognizerStateBegan) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        self.confirmingClearAll = NO;
        self.filtering = NO;
        self.menuSection = press.view.accessibilityIdentifier;
        [self rebuildCards];
        [self setNeedsLayout];
        [self collapseAfter:10];
    } else if (press.state == UIGestureRecognizerStateEnded || press.state == UIGestureRecognizerStateCancelled) {
        // Nhấc tay rồi mới dựng lại icon, vì icon đang giữ cử chỉ này.
        dispatch_async(dispatch_get_main_queue(), ^{ [self reload]; });
    }
}

// "Hủy" khi đang hỏi xóa hết, còn lại là "⋯" mở menu của app đang xem.
- (void)secondTapped {
    if (self.confirmingClearAll || !self.openSection) { [self collapse]; return; }
    self.menuSection = self.openSection;
    [self reload];
    [self collapseAfter:10];
}

- (void)togglePin {
    [HTPrefs togglePin:self.menuSection];
    [self reload];
    [self collapseAfter:10];
}

- (void)moveLeft { [self movePinBy:-1]; }
- (void)moveRight { [self movePinBy:1]; }

// Đổi chỗ với app ghim đang hiện kế bên; app ghim đang vắng mặt giữ nguyên vị trí.
- (void)movePinBy:(NSInteger)step {
    NSMutableArray<NSString *> *visible = [NSMutableArray array];
    for (HTGroup *group in self.groups) if (group.pinned) [visible addObject:group.section];
    NSUInteger index = self.menuSection ? [visible indexOfObject:self.menuSection] : NSNotFound;
    if (index == NSNotFound) return;
    NSInteger target = (NSInteger)index + step;
    if (target < 0 || target >= (NSInteger)visible.count) return;
    [HTPrefs swapPin:self.menuSection with:visible[target]];
    [self reload];
    [self collapseAfter:10];
}

- (void)clearApp {
    HTGroup *group = [self groupFor:self.menuSection];
    self.menuSection = nil;
    self.openSection = nil;
    if (group) [self clear:group.requests.copy];
    [self reload];
}

- (void)askClearAll {
    self.menuSection = nil;
    self.confirmingClearAll = YES;
    [self reload];
    [self collapseAfter:8];
}

- (void)mainTapped {
    self.flashToken++;
    if (self.confirmingClearAll) {
        NSMutableArray *all = [NSMutableArray array];
        for (HTGroup *group in self.groups) [all addObjectsFromArray:group.requests];
        self.confirmingClearAll = NO;
        self.openSection = nil;
        [self clear:all];
        [self reload];
    } else if (self.filtering) {
        self.filtering = NO;
        [self reload];
    } else if (self.menuSection) {
        self.menuSection = nil;     // quay lại app đang xem dở, nếu có
        [self reload];
    } else {
        [self collapse];
    }
}

- (void)clear:(NSArray *)requests {
    HTStore *store = [HTStore shared];
    [store clearRequests:requests];
    // iOS không xóa thì báo ngay trên màn hình, khỏi phải đọc log.
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (store.syncNow) store.syncNow();
        BOOL remains = NO;
        for (id request in requests) remains |= [store contains:request];
        if (!remains) return;
        weakSelf.headerView.hidden = NO;
        weakSelf.mainButton.hidden = NO;     // "Thu gọn" để tắt dòng báo này
        weakSelf.headerLabel.text = [@"Chưa xóa được: " stringByAppendingString:store.lastError ?: @"iOS không phản hồi"];
        [weakSelf setNeedsLayout];
    });
}

- (void)toggle:(NSString *)key in:(NSMutableSet<NSString *> *)set {
    if (!key) return;
    self.flashToken++;      // đang đọc thì đừng tự thu lại
    if ([set containsObject:key]) [set removeObject:key]; else [set addObject:key];
    [self rebuildCards];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    // Thu gọn làm danh sách ngắn lại: kéo về để không lộ khoảng trống.
    CGFloat limit = MAX(0, self.scrollView.contentSize.height - self.scrollView.bounds.size.height);
    if (self.scrollView.contentOffset.y > limit) self.scrollView.contentOffset = CGPointMake(0, limit);
}

- (void)closeRowsExcept:(HTRow *)except {
    for (UIView *view in self.cardStack.arrangedSubviews) {
        if (view != except && [view isKindOfClass:HTRow.class] && ((HTRow *)view).open) [(HTRow *)view setOpen:NO animated:YES];
    }
}

- (void)cardTapped:(HTCard *)card {
    self.flashToken++;
    // Đang lộ nút Xóa thì chạm thẻ chỉ để đóng lại.
    if ([card.superview isKindOfClass:HTRow.class] && ((HTRow *)card.superview).open) {
        [(HTRow *)card.superview setOpen:NO animated:YES];
        return;
    }
    // Dòng gọn: chạm lần đầu để mở thành thẻ đầy đủ, chạm thẻ mới mở app.
    if (card.compact || card.gather) {
        if (card.onToggle) card.onToggle();
        return;
    }
    [[HTStore shared] open:card.requests.firstObject];
}

@end
