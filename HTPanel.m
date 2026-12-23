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

static const NSTimeInterval kOldAge = 6 * 3600;     // quá 6 giờ thì làm mờ
static const NSTimeInterval kOTPAge = 30 * 60;      // mã OTP cũ hơn 30 phút thì thôi

@interface HTCard : UIControl
@property (nonatomic, strong) id request;
@property (nonatomic, copy) NSString *otp;
@property (nonatomic, strong) UIButton *otpButton;
@end

@implementation HTCard

- (instancetype)initWithRequest:(id)request group:(HTGroup *)group {
    if ((self = [super initWithFrame:CGRectZero])) {
        _request = request;
        BOOL hidden = [HTStore contentHiddenFor:request];
        id content = HTGet(request, @"content");
        NSString *title = hidden ? nil : HTString(HTGet(content, @"title"));
        NSString *subtitle = hidden ? nil : HTString(HTGet(content, @"subtitle"));
        NSString *message = hidden ? @"Nội dung đang ẩn" : HTString(HTGet(content, @"message"));

        id date = HTGet(request, @"timestamp");
        NSTimeInterval age = [date isKindOfClass:NSDate.class] ? -[(NSDate *)date timeIntervalSinceNow] : 0;
        BOOL old = age > kOldAge;
        UIColor *tint = old ? [UIColor colorWithWhite:0.82 alpha:1] : group.color;
        if (!hidden && HTPrefs.otp && age < kOTPAge) {
            _otp = [HTStore otpInText:[@[title ?: @"", subtitle ?: @"", message ?: @""] componentsJoinedByString:@"\n"]];
        }

        self.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:0.94];
        self.layer.cornerRadius = 18;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.5;
        self.layer.borderColor = (old ? [UIColor colorWithWhite:0.32 alpha:1] : group.color).CGColor;

        UIImageView *icon = [[UIImageView alloc] initWithImage:group.icon];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = UIColor.whiteColor;
        icon.layer.cornerRadius = 40 * 0.225;
        icon.layer.cornerCurve = kCACornerCurveContinuous;
        icon.clipsToBounds = YES;
        icon.alpha = old ? 0.7 : 1;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:icon];

        UILabel *titleLabel = [HTCard label:title ?: group.name font:[UIFont systemFontOfSize:16 weight:UIFontWeightHeavy] color:tint];
        UILabel *timeLabel = [HTCard label:[HTCard timeText:date] font:[UIFont systemFontOfSize:12]
                                     color:age < 60 ? tint : [UIColor colorWithWhite:0.72 alpha:1]];
        [timeLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [timeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, timeLabel]];
        top.spacing = 8;
        top.alignment = UIStackViewAlignmentFirstBaseline;

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[top]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 6;
        stack.userInteractionEnabled = NO;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:stack];

        UIStackView *body = [UIStackView new];
        body.axis = UILayoutConstraintAxisVertical;
        body.spacing = 2;
        UIColor *bodyColor = old ? [UIColor colorWithWhite:0.8 alpha:1] : UIColor.whiteColor;
        if (subtitle) [body addArrangedSubview:[HTCard label:subtitle font:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold] color:bodyColor]];
        if (message) {
            UILabel *label = [HTCard label:message font:[UIFont systemFontOfSize:14] color:bodyColor];
            label.numberOfLines = 3;
            [body addArrangedSubview:label];
        }
        if (body.arrangedSubviews.count) {
            UIView *line = [UIView new];
            line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
            [line.heightAnchor constraintEqualToConstant:1].active = YES;
            [stack addArrangedSubview:line];
            [stack addArrangedSubview:body];
        }

        [NSLayoutConstraint activateConstraints:@[
            [icon.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
            [icon.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:40],
            [icon.heightAnchor constraintEqualToConstant:40],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:62],
            [stack.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:10],
            [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
            [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        ]];
        // Thẻ ôm vừa khít nội dung khi nội dung cao hơn mức tối thiểu.
        NSLayoutConstraint *hug = [self.heightAnchor constraintEqualToConstant:0];
        hug.priority = UILayoutPriorityDefaultLow;
        hug.active = YES;

        if (_otp) [self addOTPButtonBeside:body];
    }
    return self;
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
    static const CGFloat width = 112, height = 34;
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
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *cardStack;
@end

@implementation HTPanel

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _groups = @[];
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
    if (self.page * (kMaxCells - 1) >= (NSInteger)self.groups.count) self.page = 0;
    [self rebuildIcons];
    [self rebuildCards];
    [self setNeedsLayout];
}

- (void)collapse {
    self.flashToken++;
    if (!self.openSection && self.page == 0) return;
    self.openSection = nil;
    self.page = 0;
    [self reload];
}

- (void)flashSection:(NSString *)section {
    // Người dùng đang xem app khác thì không cướp chỗ.
    if (self.openSection && ![self.openSection isEqualToString:section]) return;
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
    self.headerView.hidden = self.scrollView.hidden = (group == nil);
    if (!group) return;
    self.headerLabel.text = group.name;
    NSUInteger shown = 0;
    for (id request in group.requests) {
        if (++shown > 30) break;
        HTCard *card = [[HTCard alloc] initWithRequest:request group:group];
        [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.cardStack addArrangedSubview:card];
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

    if (self.scrollView.hidden) return;
    CGFloat cardsWidth = width - 2 * kSideMargin;
    CGFloat contentHeight = [self.cardStack systemLayoutSizeFittingSize:CGSizeMake(cardsWidth, 0)
                                          withHorizontalFittingPriority:UILayoutPriorityRequired
                                                verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    CGFloat headerTop = iconsTop + iconsHeight + 14;
    CGFloat cardsTop = headerTop + 40;
    CGFloat cardsHeight = MIN(contentHeight, MAX(80, height - self.bottomInset - cardsTop));
    self.cardStack.frame = CGRectMake(0, 0, cardsWidth, contentHeight);
    self.scrollView.contentSize = CGSizeMake(cardsWidth, contentHeight);
    self.scrollView.scrollEnabled = contentHeight > cardsHeight + 1;
    self.headerView.frame = CGRectMake(kSideMargin, headerTop, cardsWidth, 32);
    self.scrollView.frame = CGRectMake(kSideMargin, cardsTop, cardsWidth, cardsHeight);
    self.clearButton.frame = CGRectMake(cardsWidth - 60, 0, 60, 32);
    self.headerLabel.frame = CGRectMake(4, 0, cardsWidth - 76, 32);
}

#pragma mark Chạm

- (void)iconTapped:(UIButton *)button {
    self.flashToken++;
    NSString *section = button.accessibilityIdentifier;
    self.openSection = [section isEqualToString:self.openSection] ? nil : section;
    self.scrollView.contentOffset = CGPointZero;
    [self reload];
}

- (void)moreTapped {
    self.flashToken++;
    self.openSection = nil;
    self.page++;        // reload tự quay về 0 khi hết trang
    [self reload];
}

- (void)clearTapped {
    HTGroup *group = [self openGroup];
    if (group) [[HTStore shared] clear:group];
}

- (void)cardTapped:(HTCard *)card {
    self.flashToken++;
    [[HTStore shared] open:card.request];
}

@end
