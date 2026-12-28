#import "HTLiquid.h"
#import "HTStore.h"
#import <objc/runtime.h>
#import <objc/message.h>

static const CGFloat kEdge = 20;        // bề rộng phần mép bị bẻ cong

#pragma mark - Lưới biến dạng

typedef struct { CGFloat x, y, z; } HTPoint3D;
typedef struct { CGPoint from; HTPoint3D to; } HTMeshVertex;        // from: lấy hình ở đâu, to: đặt vào đâu (0-1)
typedef struct { unsigned int indices[4]; float w[4]; } HTMeshFace;

// Lớp private: chỉ dùng khi kiểu dữ liệu iOS khai báo trùng khớp với cấu trúc ở trên.
static BOOL HTMeshUsable(void) {
    static BOOL usable;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class mesh = objc_getClass("CAMutableMeshTransform");
        Method vertex = class_getInstanceMethod(mesh, NSSelectorFromString(@"addVertex:"));
        Method face = class_getInstanceMethod(mesh, NSSelectorFromString(@"addFace:"));
        if (!vertex || !face || ![mesh respondsToSelector:NSSelectorFromString(@"meshTransform")]
            || ![CALayer instancesRespondToSelector:NSSelectorFromString(@"setMeshTransform:")]) {
            HTLog(@"THIẾU: lưới biến dạng, dùng kính lỏng nhẹ");
            return;
        }
        char vertexType[256] = {0}, faceType[256] = {0};
        method_getArgumentType(vertex, 2, vertexType, sizeof(vertexType));
        method_getArgumentType(face, 2, faceType, sizeof(faceType));
        usable = strstr(vertexType, "{CGPoint=dd}{") && strstr(vertexType, "=ddd}") && strstr(faceType, "[4I][4f]");
        HTLog(@"Kính lỏng thật: %d (%s, %s)", usable, vertexType, faceType);
    });
    return usable;
}

// Các vạch lưới: dày ở mép, thưa ở giữa.
static int HTGridLines(CGFloat length, CGFloat band, CGFloat *lines) {
    enum { STEPS = 11 };
    band = MIN(band, length / 2);
    int count = 0;
    for (int i = 0; i <= STEPS; i++) lines[count++] = band * i / STEPS;
    if (length - 2 * band > 1) lines[count++] = length / 2;
    for (int i = STEPS; i >= 0; i--) {
        CGFloat value = length - band * i / STEPS;
        if (value > lines[count - 1] + 0.01) lines[count++] = value;
    }
    return count;
}

static id HTMakeMesh(CGSize size, CGFloat corner, CGFloat bend) {
    static NSCache *cache;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 40; }
    NSString *key = [NSString stringWithFormat:@"%.1f|%.1f|%.1f|%.1f", size.width, size.height, corner, bend];
    id mesh = [cache objectForKey:key];
    if (mesh) return mesh;

    mesh = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("CAMutableMeshTransform"), NSSelectorFromString(@"meshTransform"));
    if (!mesh) return nil;
    CGFloat w = size.width, h = size.height;
    corner = MIN(corner, MIN(w, h) / 2);
    CGFloat edge = MIN(kEdge, MIN(w, h) / 2), band = MAX(edge, corner);
    bend = MIN(bend, MIN(w, h) * 0.45);
    CGFloat xs[32], ys[32];
    int columns = HTGridLines(w, band, xs), rows = HTGridLines(h, band, ys);

    SEL addVertex = NSSelectorFromString(@"addVertex:"), addFace = NSSelectorFromString(@"addFace:");
    for (int j = 0; j < rows; j++) {
        for (int i = 0; i < columns; i++) {
            CGFloat x = xs[i], y = ys[j];
            // Khoảng cách tới mép hình chữ nhật bo góc và hướng ra ngoài.
            CGFloat px = x - w / 2, py = y - h / 2;
            CGFloat dx = fabs(px) - w / 2 + corner, dy = fabs(py) - h / 2 + corner;
            CGFloat distance, nx, ny;
            if (dx > 0 && dy > 0) {
                CGFloat length = MAX(hypot(dx, dy), 0.001);
                distance = length - corner;
                nx = dx / length; ny = dy / length;
            } else if (dx > dy) { distance = dx - corner; nx = 1; ny = 0; }
            else { distance = dy - corner; nx = 0; ny = 1; }
            CGFloat e = MIN(MAX(1 + distance / edge, 0), 1), shift = e * e * e * bend;
            HTMeshVertex vertex;
            vertex.from.x = MIN(MAX((x - copysign(nx, px) * shift) / w, 0), 1);
            vertex.from.y = MIN(MAX((y - copysign(ny, py) * shift) / h, 0), 1);
            vertex.to.x = x / w; vertex.to.y = y / h; vertex.to.z = 0;
            ((void (*)(id, SEL, HTMeshVertex))objc_msgSend)(mesh, addVertex, vertex);
        }
    }
    for (int j = 0; j + 1 < rows; j++) {
        for (int i = 0; i + 1 < columns; i++) {
            unsigned int a = j * columns + i;
            HTMeshFace face = {{a, a + 1, a + columns + 1, a + columns}, {0, 0, 0, 0}};
            ((void (*)(id, SEL, HTMeshFace))objc_msgSend)(mesh, addFace, face);
        }
    }
    SEL depth = NSSelectorFromString(@"setDepthNormalization:"), steps = NSSelectorFromString(@"setSubdivisionSteps:");
    if ([mesh respondsToSelector:depth]) ((void (*)(id, SEL, id))objc_msgSend)(mesh, depth, @"none");
    if ([mesh respondsToSelector:steps]) ((void (*)(id, SEL, int))objc_msgSend)(mesh, steps, 0);
    [cache setObject:mesh forKey:key];
    return mesh;
}

#pragma mark - Lớp chụp nền

static Class HTBackdropClass(void) {
    Class backdrop = objc_getClass("UICABackdropLayer") ?: objc_getClass("CABackdropLayer");
    return [backdrop isSubclassOfClass:CALayer.class] && objc_getClass("CAFilter") ? backdrop : Nil;
}

@interface HTBackdropView : UIView
@end
@implementation HTBackdropView
+ (Class)layerClass { return HTBackdropClass() ?: CALayer.class; }
@end

static id HTMakeFilter(NSString *type, NSDictionary *values) {
    SEL make = NSSelectorFromString(@"filterWithType:");
    Class filterClass = objc_getClass("CAFilter");
    if (![filterClass respondsToSelector:make]) return nil;
    id filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, make, type);
    for (NSString *key in values) [filter setValue:values[key] forKey:key];
    return filter;
}

static void HTSetBool(id object, NSString *setter, BOOL value) {
    SEL selector = NSSelectorFromString(setter);
    if ([object respondsToSelector:selector]) ((void (*)(id, SEL, BOOL))objc_msgSend)(object, selector, value);
}

#pragma mark - Mảnh kính

@implementation HTLiquidView {
    UIView *_backdrop;
    CAGradientLayer *_tint, *_rim;
    CAShapeLayer *_rimMask;
    NSArray<CAShapeLayer *> *_softGlow;
    CGFloat _corner;
    CGSize _builtSize;
}

- (instancetype)initWithColors:(NSArray<UIColor *> *)colors alpha:(CGFloat)alpha corner:(CGFloat)corner {
    if ((self = [super initWithFrame:CGRectZero])) {
        _corner = corner;
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.layer.cornerRadius = corner;
        self.layer.cornerCurve = kCACornerCurveContinuous;

        if (HTBackdropClass()) {
            _backdrop = [HTBackdropView new];
            CALayer *layer = _backdrop.layer;
            @try {
                // Lấy cả hình nền nằm ở cửa sổ phía sau, và giữ nét vì kính này gần như trong suốt.
                HTSetBool(layer, @"setWindowServerAware:", YES);
                SEL scale = NSSelectorFromString(@"setScale:");
                if ([layer respondsToSelector:scale]) ((void (*)(id, SEL, CGFloat))objc_msgSend)(layer, scale, HTPrefs.liquidBlur > 8 ? 0.5 : 1);
                NSMutableArray *filters = [NSMutableArray array];
                id blur = HTPrefs.liquidBlur > 0.5 ? HTMakeFilter(@"gaussianBlur", @{@"inputRadius": @(HTPrefs.liquidBlur), @"inputNormalizeEdges": @YES}) : nil;
                id saturate = HTMakeFilter(@"colorSaturate", @{@"inputAmount": @1.3});
                if (blur) [filters addObject:blur];
                if (saturate) [filters addObject:saturate];
                layer.filters = filters;
            } @catch (NSException *exception) {
                HTLog(@"Kính lỏng: %@", exception);
            }
        } else {
            _backdrop = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        }
        _backdrop.userInteractionEnabled = NO;
        [self addSubview:_backdrop];

        _tint = [CAGradientLayer layer];
        NSMutableArray *stops = [NSMutableArray array];
        for (UIColor *color in colors) [stops addObject:(id)color.CGColor];
        if (stops.count == 1) [stops addObject:stops.firstObject];
        _tint.colors = stops;
        _tint.startPoint = CGPointMake(0, 0.5);
        _tint.endPoint = CGPointMake(1, 0.5);
        _tint.opacity = alpha;
        [self.layer addSublayer:_tint];

        // Ánh sáng mờ dọc mép trong, rồi tới viền sáng ở góc trên trái và dưới phải.
        CGFloat rim = HTPrefs.liquidRim;
        // Chồng nhiều nét mỏng dần để ánh sáng tan vào trong, không thành một đường viền thứ hai.
        NSMutableArray *glow = [NSMutableArray array];
        for (int i = 1; i <= 8; i++) {
            CAShapeLayer *layer = [CAShapeLayer layer];
            layer.fillColor = nil;
            layer.lineWidth = i * 2.5;
            layer.strokeColor = [UIColor colorWithWhite:1 alpha:0.016 * rim].CGColor;
            [self.layer addSublayer:layer];
            [glow addObject:layer];
        }
        _softGlow = glow;
        _rim = [CAGradientLayer layer];
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:rim].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.18 * rim].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.18 * rim].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.75 * rim].CGColor];
        _rim.locations = @[@0, @0.35, @0.65, @1];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = nil;
        _rimMask.lineWidth = 1.5;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    if (size.width < 4 || size.height < 4 || CGSizeEqualToSize(size, _builtSize)) return;
    _builtSize = size;
    CGFloat corner = MIN(_corner, MIN(size.width, size.height) / 2);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _backdrop.frame = self.bounds;
    _tint.frame = _rim.frame = self.bounds;
    _rimMask.frame = self.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.75, 0.75) cornerRadius:MAX(0, corner - 0.75)];
    _rimMask.path = path.CGPath;
    for (CAShapeLayer *layer in _softGlow) {
        layer.frame = self.bounds;
        layer.path = path.CGPath;
    }
    if (HTPrefs.liquidReal && HTPrefs.liquidBend > 0.5 && HTBackdropClass() && HTMeshUsable()) {
        @try {
            id mesh = HTMakeMesh(size, corner, HTPrefs.liquidBend);
            if (mesh) ((void (*)(id, SEL, id))objc_msgSend)(_backdrop.layer, NSSelectorFromString(@"setMeshTransform:"), mesh);
        } @catch (NSException *exception) {
            HTLog(@"Kính lỏng thật lỗi: %@", exception);
        }
    }
    [CATransaction commit];
}

@end
