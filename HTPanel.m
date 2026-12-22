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

@interface HTCard : UIControl
@property (nonatomic, strong) id request;
@end

@implementation HTCard

- (instancetype)initWithRequest:(id)request appName:(NSString *)appName {
    if ((self = [super initWithFrame:CGRectZero])) {
        _request = request;
        BOOL hidden = [HTStore contentHiddenFor:request];
        id content = HTGet(request, @"content");
        NSString *title = hidden ? nil : HTString(HTGet(content, @"title"));
        NSString *subtitle = hidden ? nil : HTString(HTGet(content, @"subtitle"));
        NSString *message = hidden ? @"Nội dung đang ẩn" : HTString(HTGet(content, @"message"));

        UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
        blur.userInteractionEnabled = NO;
        blur.layer.cornerRadius = 18;
        blur.layer.cornerCurve = kCACornerCurveContinuous;
        blur.clipsToBounds = YES;
        blur.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:blur];

        UILabel *titleLabel = [UILabel new];
        titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        titleLabel.text = title ?: appName;

        UILabel *timeLabel = [UILabel new];
        timeLabel.font = [UIFont systemFontOfSize:12];
        timeLabel.textColor = UIColor.secondaryLabelColor;
        timeLabel.text = [HTCard timeText:HTGet(request, @"timestamp")];
        [timeLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [timeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, timeLabel]];
        top.spacing = 8;
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[top]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 2;
        stack.userInteractionEnabled = NO;
        stack.translatesAutoresizingMaskIntoConstraints = NO;

        if (subtitle) {
            UILabel *label = [UILabel new];
            label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
            label.text = subtitle;
            [stack addArrangedSubview:label];
        }
        if (message) {
            UILabel *label = [UILabel new];
            label.font = [UIFont systemFontOfSize:14];
            label.numberOfLines = 3;
            label.text = message;
            [stack addArrangedSubview:label];
        }
        [self addSubview:stack];

        [NSLayoutConstraint activateConstraints:@[
            [blur.topAnchor constraintEqualToAnchor:self.topAnchor],
            [blur.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [blur.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [blur.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:11],
            [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-11],
            [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        ]];
    }
    return self;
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
        _clearButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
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
        HTCard *card = [[HTCard alloc] initWithRequest:request appName:group.name];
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
    CGFloat iconsTop = height - self.bottomInset - iconsHeight;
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
    CGFloat bottom = iconsTop - 16;
    CGFloat limit = MAX(80, bottom - 40 - height * 0.33);      // chừa phần đồng hồ
    CGFloat cardsHeight = MIN(contentHeight, limit);
    self.cardStack.frame = CGRectMake(0, 0, cardsWidth, contentHeight);
    self.scrollView.contentSize = CGSizeMake(cardsWidth, contentHeight);
    self.scrollView.scrollEnabled = contentHeight > cardsHeight + 1;
    self.scrollView.frame = CGRectMake(kSideMargin, bottom - cardsHeight, cardsWidth, cardsHeight);
    self.headerView.frame = CGRectMake(kSideMargin, bottom - cardsHeight - 40, cardsWidth, 32);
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
