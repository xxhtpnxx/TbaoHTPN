#import "HTPanel.h"
#import "HTStore.h"

static const NSInteger kPerRow = 6;
static const NSInteger kMaxCells = 12;          // 2 hàng
static const CGFloat kFullIcon = 60;            // cỡ icon gốc trên màn hình chính
static const CGFloat kSideMargin = 16;
static const CGFloat kRowGap = 16;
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
@property (nonatomic, strong) id request;
@property (nonatomic, copy) NSString *otp;
@property (nonatomic, strong) UIButton *otpButton;
@property (nonatomic, copy) void (^onToggle)(void);     // bấm "Xem thêm" / "Thu gọn"
@end

@implementation HTCard

- (instancetype)initWithRequest:(id)request group:(HTGroup *)group width:(CGFloat)width expanded:(BOOL)expanded {
    if ((self = [super initWithFrame:CGRectZero])) {
        _request = request;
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
        frame.backgroundColor = style == HTCardStyleTint ? HTMix(group.color, 0.10 + 0.35 * brightness) : HTCardBase();
        frame.layer.cornerRadius = HTPrefs.cardCorner;
        frame.layer.cornerCurve = kCACornerCurveContinuous;
        frame.layer.borderWidth = 1.5;
        frame.layer.borderColor = HTMix(group.color, brightness).CGColor;
        frame.clipsToBounds = YES;
        if (style == HTCardStyleBubble) {
            frame.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;
        }

        // Icon nằm cạnh tiêu đề (gọn) hoặc đứng riêng bên trái.
        BOOL inlineIcon = HTPrefs.fullWidth && (style == HTCardStyleLine || style == HTCardStyleTint);
        BOOL smallIcon = inlineIcon || style == HTCardStyleBand;
        CGFloat iconSize = round((smallIcon ? 26 : 40) * HTPrefs.cardIconScale);
        UIImageView *icon = [[UIImageView alloc] initWithImage:style == HTCardStyleBubble ? group.icon : group.squareIcon];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = UIColor.whiteColor;
        icon.layer.cornerRadius = style == HTCardStyleBubble ? iconSize / 2 : iconSize * HTPrefs.iconCorner;
        icon.layer.cornerCurve = style == HTCardStyleBubble ? kCACornerCurveCircular : kCACornerCurveContinuous;
        icon.clipsToBounds = YES;
        icon.translatesAutoresizingMaskIntoConstraints = NO;

        BOOL whiteTitle = style == HTCardStyleBand || style == HTCardStyleTint;
        UIColor *titleColor = whiteTitle ? UIColor.whiteColor : HTMix(group.color, MAX(brightness, 0.85));
        UILabel *titleLabel = [HTCard label:title ?: group.name font:[UIFont systemFontOfSize:HTPrefs.titleSize weight:UIFontWeightHeavy] color:titleColor];
        UILabel *timeLabel = [HTCard label:[HTCard timeText:date] font:[UIFont systemFontOfSize:12]
                                     color:[UIColor colorWithWhite:whiteTitle ? 0.92 : 0.75 alpha:1]];
        [timeLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [timeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, timeLabel]];
        top.spacing = 8;
        top.alignment = UIStackViewAlignmentFirstBaseline;

        UIView *moreSpace = nil;     // chỗ dành cho nút "Xem thêm"
        UIStackView *body = [UIStackView new];
        body.axis = UILayoutConstraintAxisVertical;
        body.spacing = 2;
        if (subtitle) [body addArrangedSubview:[HTCard label:subtitle font:[UIFont systemFontOfSize:HTPrefs.bodySize weight:UIFontWeightSemibold] color:UIColor.whiteColor]];
        if (message) {
            UILabel *label = [HTCard label:message font:[UIFont systemFontOfSize:HTPrefs.bodySize] color:UIColor.whiteColor];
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
                moreSpace = [UIView new];
                [moreSpace.heightAnchor constraintEqualToConstant:26].active = YES;
                [body addArrangedSubview:moreSpace];
            }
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
                line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
                [line.heightAnchor constraintEqualToConstant:1].active = YES;
                [stack addArrangedSubview:line];
            }
            if (hasBody) [stack addArrangedSubview:body];
            if (inlineIcon) {
                [self addSubview:stack];
                [NSLayoutConstraint activateConstraints:@[
                    [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
                    [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-11],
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
        if (moreSpace) [self addMoreButtonOver:moreSpace expanded:expanded color:HTMix(group.color, 1)];
    }
    return self;
}

// Nằm ngoài stack để nhận chạm riêng; phần còn lại của thẻ vẫn là mở app.
- (void)addMoreButtonOver:(UIView *)space expanded:(BOOL)expanded color:(UIColor *)color {
    HTIconButton *button = [HTIconButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:expanded ? @"Thu gọn" : @"Xem thêm" forState:UIControlStateNormal];
    [button setTitleColor:color forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:MAX(12, HTPrefs.bodySize - 1) weight:UIFontWeightBold];
    [button addTarget:self action:@selector(moreTapped) forControlEvents:UIControlEventTouchUpInside];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:space.leadingAnchor],
        [button.centerYAnchor constraintEqualToAnchor:space.centerYAnchor],
        [button.heightAnchor constraintEqualToConstant:26],
    ]];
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
            [icon.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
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

- (instancetype)initWithCard:(HTCard *)card {
    if ((self = [super initWithFrame:CGRectZero])) {
        _card = card;
        _deleteButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _deleteButton.backgroundColor = UIColor.systemRedColor;
        _deleteButton.layer.cornerRadius = HTPrefs.cardCorner;
        _deleteButton.layer.cornerCurve = kCACornerCurveContinuous;
        _deleteButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [_deleteButton setTitle:@"Xóa" forState:UIControlStateNormal];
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
            [card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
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

@interface HTPanel ()
@property (nonatomic, copy) NSArray<HTGroup *> *groups;
@property (nonatomic, copy) NSString *openSection;
@property (nonatomic, assign) NSInteger page;
@property (nonatomic, assign) NSUInteger flashToken;
@property (nonatomic, strong) UIView *iconsView;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *headerLabel;
@property (nonatomic, strong) UIButton *clearButton;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, assign) BOOL confirmingClearAll;
@property (nonatomic, strong) NSMutableSet<NSString *> *expandedKeys;   // các tin đang "Xem thêm"
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *cardStack;
@end

@implementation HTPanel

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _groups = @[];
        _expandedKeys = [NSMutableSet set];
        _topInset = 222;
        _bottomInset = 125;

        _iconsView = [UIView new];
        [self addSubview:_iconsView];

        _headerView = [UIView new];
        _headerLabel = [UILabel new];
        _headerLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        _headerLabel.textColor = UIColor.whiteColor;
        [HTPanel addShadow:_headerLabel];
        _clearButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_clearButton setTitle:@"Xóa" forState:UIControlStateNormal];
        [_clearButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        _clearButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        _clearButton.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:0.94];
        _clearButton.layer.cornerRadius = 16;
        [_clearButton addTarget:self action:@selector(clearTapped) forControlEvents:UIControlEventTouchUpInside];
        _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_cancelButton setTitle:@"Hủy" forState:UIControlStateNormal];
        [_cancelButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        _cancelButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        _cancelButton.backgroundColor = HTCardBase();
        _cancelButton.layer.cornerRadius = 16;
        _cancelButton.hidden = YES;
        [_cancelButton addTarget:self action:@selector(collapse) forControlEvents:UIControlEventTouchUpInside];
        [_headerView addSubview:_cancelButton];
        _headerLabel.adjustsFontSizeToFitWidth = YES;
        _headerLabel.minimumScaleFactor = 0.7;
        [_headerView addSubview:_headerLabel];
        [_headerView addSubview:_clearButton];
        [self addSubview:_headerView];

        _scrollView = [UIScrollView new];
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _cardStack = [UIStackView new];
        _cardStack.axis = UILayoutConstraintAxisVertical;
        _cardStack.spacing = 8;
        [_scrollView addSubview:_cardStack];
        [self addSubview:_scrollView];
    }
    return self;
}

+ (void)addShadow:(UIView *)view {
    view.layer.shadowColor = UIColor.blackColor.CGColor;
    view.layer.shadowOpacity = 0.35;
    view.layer.shadowRadius = 4;
    view.layer.shadowOffset = CGSizeMake(0, 1);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self || hit == self.iconsView || hit == self.headerView) ? nil : hit;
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

#pragma mark Trạng thái

- (HTGroup *)openGroup {
    for (HTGroup *group in self.groups) {
        if ([group.section isEqualToString:self.openSection]) return group;
    }
    return nil;
}

- (void)reload {
    self.groups = [HTStore shared].groups;
    if (![self openGroup]) self.openSection = nil;
    if (self.groups.count == 0) self.confirmingClearAll = NO;
    if (self.page * (kMaxCells - 1) >= (NSInteger)self.groups.count) self.page = 0;
    [self rebuildIcons];
    [self rebuildCards];
    [self setNeedsLayout];
}

- (void)collapse {
    self.flashToken++;
    if (!self.openSection && self.page == 0 && !self.confirmingClearAll) return;
    self.confirmingClearAll = NO;
    [self.expandedKeys removeAllObjects];
    self.openSection = nil;
    self.page = 0;
    [self reload];
}

- (void)flashSection:(NSString *)section {
    // Người dùng đang xem app khác thì không cướp chỗ.
    if (self.confirmingClearAll || (self.openSection && ![self.openSection isEqualToString:section])) return;
    self.openSection = section;
    [self reload];
    NSUInteger token = ++self.flashToken;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kFlashDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf.flashToken == token) [weakSelf collapse];
    });
}

#pragma mark Dựng giao diện

- (CGFloat)iconSize { return round(kFullIcon * HTPrefs.iconScale); }

- (void)rebuildIcons {
    for (UIView *view in self.iconsView.subviews.copy) [view removeFromSuperview];

    NSInteger count = self.groups.count;
    BOOL paged = count > kMaxCells;
    NSInteger pageSize = paged ? kMaxCells - 1 : kMaxCells;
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
    button.accessibilityLabel = [NSString stringWithFormat:@"%@, %lu thông báo", group.name, (unsigned long)group.requests.count];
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
    if ([group.section isEqualToString:self.openSection]) {
        image.layer.borderWidth = 2;
        image.layer.borderColor = UIColor.whiteColor.CGColor;
    }
    [button addSubview:image];

    NSUInteger count = group.requests.count;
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
    [button addSubview:badge];
    return button;
}

- (void)rebuildCards {
    for (UIView *view in self.cardStack.arrangedSubviews.copy) [view removeFromSuperview];
    HTGroup *group = [self openGroup];
    BOOL confirming = self.confirmingClearAll;
    self.headerView.hidden = !group && !confirming;
    self.scrollView.hidden = !group || confirming;
    self.cancelButton.hidden = !confirming;
    [self.clearButton setTitle:confirming ? @"Xóa hết" : @"Xóa" forState:UIControlStateNormal];
    self.clearButton.backgroundColor = confirming ? UIColor.systemRedColor : HTCardBase();
    if (confirming) {
        NSUInteger total = 0;
        for (HTGroup *item in self.groups) total += item.requests.count;
        self.headerLabel.text = [NSString stringWithFormat:@"Xóa hết %lu thông báo?", (unsigned long)total];
        return;
    }
    if (!group) return;
    self.headerLabel.text = group.name;
    NSUInteger shown = 0;
    CGFloat panelWidth = self.bounds.size.width > 100 ? self.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
    CGFloat cardWidth = panelWidth - 2 * kSideMargin;
    for (id request in group.requests) {
        if (++shown > 30) break;
        NSString *key = [[HTStore shared] keyOf:request] ?: @"";
        HTCard *card = [[HTCard alloc] initWithRequest:request group:group width:cardWidth
                                              expanded:[self.expandedKeys containsObject:key]];
        __weak typeof(self) weakSelf = self;
        card.onToggle = ^{ [weakSelf toggleExpanded:key]; };
        [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
        HTRow *row = [[HTRow alloc] initWithCard:card];
        row.willOpen = ^(HTRow *opening) {
            weakSelf.flashToken++;      // đang thao tác thì đừng tự thu lại
            [weakSelf closeRowsExcept:opening];
        };
        row.onDelete = ^(HTRow *deleting) { [weakSelf clear:@[deleting.card.request]]; };
        [self.cardStack addArrangedSubview:row];
    }
}

#pragma mark Bố cục

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (width < 100 || height < 100) return;

    // Icon: tối đa 6 cái một hàng, hàng cuối cân giữa.
    CGFloat size = [self iconSize];
    CGFloat available = width - 2 * kSideMargin;
    CGFloat gap = MIN(20, (available - kPerRow * size) / (kPerRow - 1));
    NSArray<UIView *> *icons = self.iconsView.subviews;
    NSInteger count = icons.count, rows = (count + kPerRow - 1) / kPerRow;
    CGFloat iconsHeight = rows > 0 ? rows * size + (rows - 1) * kRowGap : 0;
    CGFloat iconsTop = self.topInset;
    self.iconsView.frame = CGRectMake(0, iconsTop, width, iconsHeight);
    for (NSInteger i = 0; i < count; i++) {
        NSInteger row = i / kPerRow, column = i % kPerRow;
        NSInteger inRow = MIN(kPerRow, count - row * kPerRow);
        CGFloat rowWidth = inRow * size + (inRow - 1) * gap;
        icons[i].frame = CGRectMake((width - rowWidth) / 2 + column * (size + gap), row * (size + kRowGap), size, size);
    }

    CGFloat cardsWidth = width - 2 * kSideMargin;
    CGFloat headerTop = iconsTop + iconsHeight + 14;
    CGFloat clearWidth = self.confirmingClearAll ? 80 : 60;
    CGFloat cancelWidth = self.confirmingClearAll ? 64 : 0;     // gồm cả khoảng hở 8pt
    self.headerView.frame = CGRectMake(kSideMargin, headerTop, cardsWidth, 32);
    self.clearButton.frame = CGRectMake(cardsWidth - clearWidth, 0, clearWidth, 32);
    self.cancelButton.frame = CGRectMake(cardsWidth - clearWidth - cancelWidth, 0, 56, 32);
    self.headerLabel.frame = CGRectMake(4, 0, cardsWidth - clearWidth - cancelWidth - 16, 32);
    if (self.scrollView.hidden) return;
    CGFloat contentHeight = [self.cardStack systemLayoutSizeFittingSize:CGSizeMake(cardsWidth, 0)
                                          withHorizontalFittingPriority:UILayoutPriorityRequired
                                                verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    CGFloat cardsTop = headerTop + 40;
    CGFloat cardsHeight = MIN(contentHeight, MAX(80, height - self.bottomInset - cardsTop));
    self.cardStack.frame = CGRectMake(0, 0, cardsWidth, contentHeight);
    self.scrollView.contentSize = CGSizeMake(cardsWidth, contentHeight);
    self.scrollView.scrollEnabled = contentHeight > cardsHeight + 1;
    self.scrollView.frame = CGRectMake(kSideMargin, cardsTop, cardsWidth, cardsHeight);
}

#pragma mark Chạm

- (void)iconTapped:(UIButton *)button {
    self.flashToken++;
    NSString *section = button.accessibilityIdentifier;
    self.confirmingClearAll = NO;
    self.openSection = [section isEqualToString:self.openSection] ? nil : section;
    self.scrollView.contentOffset = CGPointZero;
    [self reload];
}

- (void)moreTapped {
    self.flashToken++;
    self.confirmingClearAll = NO;
    self.openSection = nil;
    self.page++;        // reload tự quay về 0 khi hết trang
    [self reload];
}

// Nhấn giữ icon: hỏi lại rồi mới xóa hết, thay cho nút X của iOS.
- (void)iconPressed:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSUInteger token = ++self.flashToken;
    self.confirmingClearAll = YES;
    // Chờ cử chỉ kết thúc mới dựng lại icon, vì icon đang giữ cử chỉ này.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self rebuildCards];
        [self setNeedsLayout];
    });
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (weakSelf.flashToken == token) [weakSelf collapse];
    });
}

- (void)clearTapped {
    self.flashToken++;
    if (self.confirmingClearAll) {
        NSMutableArray *all = [NSMutableArray array];
        for (HTGroup *group in self.groups) [all addObjectsFromArray:group.requests];
        self.confirmingClearAll = NO;
        [self clear:all];
        [self rebuildCards];
        [self setNeedsLayout];
        return;
    }
    HTGroup *group = [self openGroup];
    if (group) [self clear:group.requests.copy];
}

- (void)clear:(NSArray *)requests {
    HTStore *store = [HTStore shared];
    [store clearRequests:requests];
    // iOS không xóa thì báo ngay trên màn hình, khỏi phải đọc log.
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL remains = NO;
        for (id request in requests) remains |= [store contains:request];
        if (!remains) return;
        weakSelf.headerView.hidden = NO;
        weakSelf.headerLabel.text = [@"Chưa xóa được: " stringByAppendingString:store.lastError ?: @"iOS không phản hồi"];
        [weakSelf setNeedsLayout];
    });
}

- (void)toggleExpanded:(NSString *)key {
    self.flashToken++;      // đang đọc thì đừng tự thu lại
    if ([self.expandedKeys containsObject:key]) [self.expandedKeys removeObject:key]; else [self.expandedKeys addObject:key];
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
    [[HTStore shared] open:card.request];
}

@end
