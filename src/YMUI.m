#import "YMUI.h"
#import "YMAudio.h"
#import <Accelerate/Accelerate.h>
#import <QuartzCore/QuartzCore.h>

#pragma mark - Тема
static BOOL gLight = NO, gSkeuo = NO;
static NSInteger gAccent = 0;
static NSColor *gCoverAccent = nil;

static NSArray *AccentTable(void) {
    static NSArray *a;
    if (!a) a = [[NSArray alloc] initWithObjects:
        [NSColor colorWithCalibratedRed:1.00 green:0.80 blue:0.00 alpha:1],   // жёлтый Яндекса #FFCC00
        [NSColor colorWithCalibratedRed:1.00 green:0.52 blue:0.13 alpha:1],   // оранжевый
        [NSColor colorWithCalibratedRed:0.96 green:0.26 blue:0.26 alpha:1],   // красный
        [NSColor colorWithCalibratedRed:1.00 green:0.38 blue:0.64 alpha:1],   // розовый
        [NSColor colorWithCalibratedRed:0.66 green:0.46 blue:1.00 alpha:1],   // фиолетовый
        [NSColor colorWithCalibratedRed:0.25 green:0.62 blue:1.00 alpha:1],   // синий
        [NSColor colorWithCalibratedRed:0.18 green:0.82 blue:0.80 alpha:1],   // бирюзовый
        [NSColor colorWithCalibratedRed:0.36 green:0.84 blue:0.40 alpha:1],   // зелёный
        nil];
    return a;
}

@implementation YMTheme
+ (void)loadDefaults {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    gLight = [d boolForKey:@"themeLight"]; gSkeuo = [d boolForKey:@"themeSkeuo"]; if (gSkeuo) gLight = NO;
    gAccent = [d objectForKey:@"accentIndex"] ? [d integerForKey:@"accentIndex"] : 0;
    if (gAccent >= (NSInteger)[AccentTable() count]) gAccent = 0;
}
+ (BOOL)light { return gLight; }
+ (BOOL)skeuo { return gSkeuo; }
+ (NSInteger)style { return gSkeuo ? 2 : (gLight ? 1 : 0); }
+ (void)setStyle:(NSInteger)st {
    gSkeuo = st == 2; gLight = st == 1;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:gLight forKey:@"themeLight"]; [d setBool:gSkeuo forKey:@"themeSkeuo"];
}
+ (void)setLight:(BOOL)l { gLight = l; [[NSUserDefaults standardUserDefaults] setBool:l forKey:@"themeLight"]; }
+ (NSInteger)accentIndex { return gAccent; }
+ (void)setAccentIndex:(NSInteger)i { gAccent = i; [[NSUserDefaults standardUserDefaults] setInteger:i forKey:@"accentIndex"]; }
+ (void)setCoverAccent:(NSColor *)c { [gCoverAccent release]; gCoverAccent = [c retain]; }
+ (NSArray *)accentNames { return [NSArray arrayWithObjects:@"Жёлтый", @"Оранжевый", @"Красный", @"Розовый", @"Фиолетовый", @"Синий", @"Бирюзовый", @"Зелёный", nil]; }
+ (NSColor *)accentColorAtIndex:(NSInteger)i { return [AccentTable() objectAtIndex:(NSUInteger)MAX(0, MIN((NSInteger)[AccentTable() count] - 1, i))]; }
+ (NSColor *)accent {
    if (gAccent < 0 && gCoverAccent) return gCoverAccent;
    return [self accentColorAtIndex:MAX(0, gAccent)];
}
+ (NSColor *)fg       { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.92 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.12 : 0.93 alpha:1]; }
+ (NSColor *)dim      { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.68 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.42 : 0.55 alpha:1]; }
+ (NSColor *)strong   { if (gSkeuo) return [NSColor whiteColor]; return [NSColor colorWithCalibratedWhite:gLight ? 0.0 : 1.0 alpha:1]; }
+ (NSColor *)bg       { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.28 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.97 : 0.0 alpha:1]; }
+ (NSColor *)panel    { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.19 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.92 : 0.07 alpha:1]; }
+ (NSColor *)track    { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.07 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.80 : 0.22 alpha:1]; }
+ (NSColor *)disabled { if (gSkeuo) return [NSColor colorWithCalibratedWhite:0.42 alpha:1]; return [NSColor colorWithCalibratedWhite:gLight ? 0.75 : 0.30 alpha:1]; }
@end

#pragma mark - Шрифт и цвета
NSFont *YMFont(CGFloat size, int weight) {
    static NSString *names[3] = {@"YandexSansText-Regular", @"YandexSansText-Medium", @"YandexSansText-Bold"};
    NSFont *f = [NSFont fontWithName:names[MAX(0, MIN(2, weight))] size:size];
    if (!f) f = weight >= 2 ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    return f;
}

CGColorRef YMCreateCGColor(NSColor *c, CGFloat alpha) {
    NSColor *rgb = [c colorUsingColorSpaceName:NSCalibratedRGBColorSpace] ?: [NSColor grayColor];
    return CGColorCreateGenericRGB([rgb redComponent], [rgb greenComponent], [rgb blueComponent], alpha);
}

NSColor *YMDominantColor(NSImage *img) {
    CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
    if (!cg) return nil;
    enum { N = 32 };
    uint8_t px[N * N * 4];
    memset(px, 0, sizeof(px));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, N, N, 8, N * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextDrawImage(ctx, CGRectMake(0, 0, N, N), cg);
    CGContextRelease(ctx);

    double w[12] = {0}, sr[12] = {0}, sg[12] = {0}, sb[12] = {0};
    for (int i = 0; i < N * N; i++) {
        double r = px[i * 4] / 255.0, g = px[i * 4 + 1] / 255.0, b = px[i * 4 + 2] / 255.0;
        double mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), d = mx - mn;
        if (mx < 0.16) continue;                               // почти чёрные пиксели не считаем
        double s = mx > 0 ? d / mx : 0, h = 0;
        if (d > 0.0001) {
            if (mx == r) h = fmod((g - b) / d, 6.0); else if (mx == g) h = (b - r) / d + 2; else h = (r - g) / d + 4;
            h *= 60; if (h < 0) h += 360;
        }
        int k = ((int)(h / 30.0)) % 12;
        double wt = (0.04 + s * s) * (0.4 + 0.6 * mx);         // яркие насыщенные цвета весят больше
        w[k] += wt; sr[k] += r * wt; sg[k] += g * wt; sb[k] += b * wt;
    }
    int best = 0;
    for (int k = 1; k < 12; k++) if (w[k] > w[best]) best = k;
    if (w[best] <= 0) return nil;
    NSColor *c = [NSColor colorWithCalibratedRed:sr[best] / w[best] green:sg[best] / w[best] blue:sb[best] / w[best] alpha:1];
    CGFloat hh, ss, bb, aa;
    [c getHue:&hh saturation:&ss brightness:&bb alpha:&aa];
    ss = ss > 0.12 ? MIN(1.0, ss * 1.25 + 0.1) : ss;           // серые обложки остаются сероватыми
    bb = MAX(bb, 0.88);                                         // свечение должно быть заметным
    return [NSColor colorWithCalibratedHue:hh saturation:ss brightness:bb alpha:1];
}

NSTextField *YMLabel(NSRect f, NSString *s, CGFloat size, BOOL bold, NSColor *color, NSTextAlignment al) {
    NSTextField *l = [[[NSTextField alloc] initWithFrame:f] autorelease];
    [l setStringValue:s ?: @""];
    [l setBezeled:NO];
    [l setDrawsBackground:NO];
    [l setEditable:NO];
    [l setSelectable:NO];
    [l setFont:YMFont(size, bold ? 2 : 0)];
    [l setTextColor:color ?: YM_FG];
    [l setAlignment:al];
    [[l cell] setLineBreakMode:NSLineBreakByTruncatingTail];
    if ([YMTheme skeuo]) {   // «тиснение»: тёмная тень под светлым текстом
        [l setWantsLayer:YES];
        CGColorRef sc = CGColorCreateGenericGray(0, 1);
        [[l layer] setShadowColor:sc]; CGColorRelease(sc);
        [[l layer] setShadowOpacity:0.85]; [[l layer] setShadowRadius:0]; [[l layer] setShadowOffset:CGSizeMake(0, -1)];
    }
    return l;
}

@implementation YMWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
- (void)keyDown:(NSEvent *)e {
    id d = [self delegate];
    if ([d respondsToSelector:@selector(windowKeyDown:)] && [(id<YMWindowKeys>)d windowKeyDown:e]) return;
    [super keyDown:e];
}
@end


#pragma mark - Скевоморфизм
static void SkGrad(NSRect r, CGFloat topW, CGFloat botW, BOOL flipped) {
    NSGradient *g = [[[NSGradient alloc] initWithStartingColor:[NSColor colorWithCalibratedWhite:flipped ? topW : botW alpha:1]
                                                   endingColor:[NSColor colorWithCalibratedWhite:flipped ? botW : topW alpha:1]] autorelease];
    [g drawInRect:r angle:90];
}
static void SkBrushed(NSRect r, CGFloat alpha) {
    for (CGFloat y = NSMinY(r); y < NSMaxY(r); y += 2) {
        [[NSColor colorWithCalibratedWhite:(((int)y / 2) % 3 == 0) ? 1 : 0 alpha:alpha] setFill];
        NSRectFillUsingOperation(NSMakeRect(NSMinX(r), y, NSWidth(r), 1), NSCompositeSourceOver);
    }
}

@implementation YMRootView
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)r {
    if ([YMTheme skeuo]) {
        NSRect b = [self bounds];
        SkGrad(b, 0.42, 0.22, YES);
        SkBrushed(b, 0.035);
        [[NSColor colorWithCalibratedWhite:1 alpha:0.28] setFill]; NSRectFillUsingOperation(NSMakeRect(0, 0, b.size.width, 1), NSCompositeSourceOver);
        return;
    }
    [[YMTheme bg] setFill]; NSRectFill(r);
}
@end

@implementation YMFlipView
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)r {
    if ([YMTheme skeuo]) {
        NSRect b = [self bounds];
        SkGrad(b, 0.23, 0.13, YES);
        [[NSColor colorWithCalibratedWhite:0 alpha:0.7] setFill]; NSRectFillUsingOperation(NSMakeRect(0, 0, b.size.width, 1), NSCompositeSourceOver);
        [[NSColor colorWithCalibratedWhite:1 alpha:0.12] setFill]; NSRectFillUsingOperation(NSMakeRect(0, 1, b.size.width, 1), NSCompositeSourceOver);
        return;
    }
    [YM_PANEL setFill]; NSRectFill(r);
}
@end

#pragma mark - Иконки
static NSBezierPath *HeartPath(NSRect r) {
    CGFloat w = r.size.width, h = r.size.height, x = r.origin.x, y = r.origin.y;
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(x + w * 0.5, y + h * 0.05)];
    [p curveToPoint:NSMakePoint(x + w * 0.02, y + h * 0.62)
      controlPoint1:NSMakePoint(x + w * 0.30, y + h * 0.20) controlPoint2:NSMakePoint(x + w * 0.02, y + h * 0.38)];
    [p curveToPoint:NSMakePoint(x + w * 0.5, y + h * 0.80)
      controlPoint1:NSMakePoint(x + w * 0.02, y + h * 0.88) controlPoint2:NSMakePoint(x + w * 0.40, y + h * 0.95)];
    [p curveToPoint:NSMakePoint(x + w * 0.98, y + h * 0.62)
      controlPoint1:NSMakePoint(x + w * 0.60, y + h * 0.95) controlPoint2:NSMakePoint(x + w * 0.98, y + h * 0.88)];
    [p curveToPoint:NSMakePoint(x + w * 0.5, y + h * 0.05)
      controlPoint1:NSMakePoint(x + w * 0.98, y + h * 0.38) controlPoint2:NSMakePoint(x + w * 0.70, y + h * 0.20)];
    [p closePath];
    return p;
}

static void DrawIcon(YMIcon icon, NSRect r, NSColor *c, BOOL up, BOOL filled) {
    [c setFill]; [c setStroke];
    CGFloat x = r.origin.x, y = r.origin.y, w = r.size.width, h = r.size.height;
    NSBezierPath *p = [NSBezierPath bezierPath];
    switch (icon) {
        case YMIconPlay:
            [p moveToPoint:NSMakePoint(x + w * 0.20, y)]; [p lineToPoint:NSMakePoint(x + w * 0.20, y + h)];
            [p lineToPoint:NSMakePoint(x + w * 0.95, y + h / 2)]; [p closePath]; [p fill]; break;
        case YMIconPause:
            [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * 0.18, y, w * 0.25, h)] fill];
            [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * 0.57, y, w * 0.25, h)] fill]; break;
        case YMIconPrev:
            [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * 0.08, y, w * 0.14, h)] fill];
            [p moveToPoint:NSMakePoint(x + w * 0.92, y)]; [p lineToPoint:NSMakePoint(x + w * 0.92, y + h)];
            [p lineToPoint:NSMakePoint(x + w * 0.28, y + h / 2)]; [p closePath]; [p fill]; break;
        case YMIconNext:
            [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * 0.78, y, w * 0.14, h)] fill];
            [p moveToPoint:NSMakePoint(x + w * 0.08, y)]; [p lineToPoint:NSMakePoint(x + w * 0.08, y + h)];
            [p lineToPoint:NSMakePoint(x + w * 0.72, y + h / 2)]; [p closePath]; [p fill]; break;
        case YMIconHeart:
            p = HeartPath(r);
            if (filled) [p fill]; else { [p setLineWidth:1.4]; [p stroke]; } break;
        case YMIconDownload:
            [p setLineWidth:1.6]; [p setLineCapStyle:NSRoundLineCapStyle]; [p setLineJoinStyle:NSRoundLineJoinStyle];
            [p moveToPoint:NSMakePoint(x + w / 2, y + h * 0.95)]; [p lineToPoint:NSMakePoint(x + w / 2, y + h * 0.32)];
            [p moveToPoint:NSMakePoint(x + w * 0.22, y + h * 0.55)]; [p lineToPoint:NSMakePoint(x + w / 2, y + h * 0.28)];
            [p lineToPoint:NSMakePoint(x + w * 0.78, y + h * 0.55)];
            [p moveToPoint:NSMakePoint(x + w * 0.12, y + h * 0.05)]; [p lineToPoint:NSMakePoint(x + w * 0.88, y + h * 0.05)];
            [p stroke]; break;
        case YMIconWave: {   // «волна»: вертикальные полоски разной высоты
            CGFloat hs[5] = {0.35, 0.75, 1.0, 0.6, 0.3};
            for (int i = 0; i < 5; i++) {
                CGFloat bh = h * hs[i], bx = x + w * (0.06 + i * 0.19);
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(bx, y + (h - bh) / 2, w * 0.11, bh) xRadius:1.5 yRadius:1.5] fill];
            } break; }
        case YMIconList:
            for (int i = 0; i < 3; i++)
                [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * 0.05, y + h * (0.10 + i * 0.34), w * 0.90, h * 0.14)] fill];
            break;
        case YMIconEQ:
            [p setLineWidth:1.4];
            for (int i = 0; i < 3; i++) {
                CGFloat bx = x + w * (0.18 + i * 0.32);
                [p moveToPoint:NSMakePoint(bx, y)]; [p lineToPoint:NSMakePoint(bx, y + h)];
            }
            [p stroke];
            { CGFloat ky[3] = {0.65, 0.30, 0.50};
              for (int i = 0; i < 3; i++)
                  [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x + w * (0.18 + i * 0.32) - 2.5, y + h * ky[i] - 2.5, 5, 5)] fill]; }
            break;
        case YMIconViz: {
            CGFloat hs[5] = {0.5, 0.9, 0.65, 1.0, 0.4};
            for (int i = 0; i < 5; i++)
                [[NSBezierPath bezierPathWithRect:NSMakeRect(x + w * (0.04 + i * 0.20), y, w * 0.13, h * hs[i])] fill];
            break; }
        case YMIconChevron:
            [p setLineWidth:1.8]; [p setLineCapStyle:NSRoundLineCapStyle]; [p setLineJoinStyle:NSRoundLineJoinStyle];
            if (up) { [p moveToPoint:NSMakePoint(x + w * 0.1, y + h * 0.2)]; [p lineToPoint:NSMakePoint(x + w / 2, y + h * 0.8)]; [p lineToPoint:NSMakePoint(x + w * 0.9, y + h * 0.2)]; }
            else    { [p moveToPoint:NSMakePoint(x + w * 0.1, y + h * 0.8)]; [p lineToPoint:NSMakePoint(x + w / 2, y + h * 0.2)]; [p lineToPoint:NSMakePoint(x + w * 0.9, y + h * 0.8)]; }
            [p stroke]; break;
        default: break;
    }
}

#pragma mark - Кнопка
@interface YMButton () { BOOL hover; NSTrackingArea *area; BOOL pressed; }
@end
@implementation YMButton
@synthesize icon, title, toggled, pill, chevronUp, enabled, target, action;

+ (YMButton *)buttonWithFrame:(NSRect)f icon:(YMIcon)icon title:(NSString *)title target:(id)t action:(SEL)a {
    YMButton *b = [[[YMButton alloc] initWithFrame:f] autorelease];
    b.icon = icon; b.title = title; b.target = t; b.action = a; b.enabled = YES;
    return b;
}
- (void)dealloc { [title release]; [area release]; [super dealloc]; }
- (BOOL)isFlipped { return NO; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)setToggled:(BOOL)v { if (toggled != v) { toggled = v; [self setNeedsDisplay:YES]; } }
- (void)setTitle:(NSString *)t { if (![title isEqualToString:t]) { [title release]; title = [t copy]; [self setNeedsDisplay:YES]; } }
- (void)setIcon:(YMIcon)i { if (icon != i) { icon = i; [self setNeedsDisplay:YES]; } }
- (void)setEnabled:(BOOL)e { if (enabled != e) { enabled = e; [self setNeedsDisplay:YES]; } }
- (void)setChevronUp:(BOOL)u { if (chevronUp != u) { chevronUp = u; [self setNeedsDisplay:YES]; } }

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (area) { [self removeTrackingArea:area]; [area release]; }
    area = [[NSTrackingArea alloc] initWithRect:[self bounds]
                                        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways
                                          owner:self userInfo:nil];
    [self addTrackingArea:area];
}
- (void)mouseEntered:(NSEvent *)e { hover = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)e { hover = NO; pressed = NO; [self setNeedsDisplay:YES]; }
- (void)mouseDown:(NSEvent *)e { if (!enabled) return; pressed = YES; [self setNeedsDisplay:YES]; }
- (void)mouseUp:(NSEvent *)e {
    BOOL inside = NSPointInRect([self convertPoint:[e locationInWindow] fromView:nil], [self bounds]);
    BOOL fire = pressed && inside && enabled;
    pressed = NO; [self setNeedsDisplay:YES];
    if (fire && target && action) [NSApp sendAction:action to:target from:self];
}

- (void)drawRect:(NSRect)dirty {
    NSRect b = [self bounds];
    BOOL sk = [YMTheme skeuo];
    BOOL fl = [self isFlipped];
    NSColor *c = !enabled ? [YMTheme disabled]
               : toggled ? YM_ACCENT
               : (hover || pressed) ? [YMTheme strong] : YM_DIM;
    if (sk && enabled && icon != YMIconClose && icon != YMIconMinimize) c = (toggled || hover || pressed) ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite:0.88 alpha:1];

    if (icon == YMIconClose || icon == YMIconMinimize) {
        NSColor *dot = icon == YMIconClose ? [NSColor colorWithCalibratedRed:1 green:0.37 blue:0.34 alpha:1]
                                           : [NSColor colorWithCalibratedRed:1 green:0.78 blue:0.2 alpha:1];
        if (!hover && !sk) dot = [dot colorWithAlphaComponent:0.55];
        CGFloat d = MIN(b.size.width, b.size.height) - 2;
        NSRect dr = NSMakeRect(b.origin.x + (b.size.width - d) / 2, b.origin.y + (b.size.height - d) / 2, d, d);
        NSBezierPath *dp = [NSBezierPath bezierPathWithOvalInRect:dr];
        if (sk) {
            NSGradient *g = [[[NSGradient alloc] initWithStartingColor:[dot blendedColorWithFraction:0.55 ofColor:[NSColor whiteColor]] endingColor:[dot shadowWithLevel:0.35]] autorelease];
            [g drawInBezierPath:dp angle:fl ? 90 : -90];
            [[NSColor colorWithCalibratedWhite:0 alpha:0.6] setStroke]; [dp setLineWidth:1]; [dp stroke];
        } else { [dot setFill]; [dp fill]; }
        return;
    }
    if (sk) {
        NSRect br = NSInsetRect(b, 1, 1.5);
        CGFloat rad = pill ? br.size.height / 2 : MIN(6, br.size.height / 2);
        NSBezierPath *bp = [NSBezierPath bezierPathWithRoundedRect:br xRadius:rad yRadius:rad];
        CGFloat tw = pressed ? 0.22 : (hover ? 0.56 : 0.50), bw = pressed ? 0.32 : 0.27;
        [NSGraphicsContext saveGraphicsState];
        [bp addClip];
        if (toggled && enabled) {
            NSColor *a = YM_ACCENT;
            NSGradient *g = [[[NSGradient alloc] initWithStartingColor:[a blendedColorWithFraction:0.35 ofColor:[NSColor whiteColor]] endingColor:[a shadowWithLevel:0.4]] autorelease];
            [g drawInRect:br angle:fl ? 90 : -90];
        } else SkGrad(br, tw, bw, fl);
        if (!pressed) {   // глянцевый блик на верхней половине
            NSRect gl = br; gl.size.height /= 2; if (!fl) gl.origin.y += br.size.height / 2;
            [[NSColor colorWithCalibratedWhite:1 alpha:0.10] setFill]; NSRectFillUsingOperation(gl, NSCompositeSourceOver);
        }
        [NSGraphicsContext restoreGraphicsState];
        [[NSColor colorWithCalibratedWhite:0 alpha:0.75] setStroke];
        NSBezierPath *ob = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(br, 0.5, 0.5) xRadius:rad yRadius:rad];
        [ob setLineWidth:1]; [ob stroke];
        [[NSColor colorWithCalibratedWhite:1 alpha:pressed ? 0.05 : 0.30] setStroke];
        NSBezierPath *ib = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(br, 1.5, 1.5) xRadius:rad - 1 yRadius:rad - 1];
        [ib setLineWidth:1]; [ib stroke];
    } else if (pill) {
        NSBezierPath *r = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(b, 0.5, 0.5) xRadius:b.size.height / 2 yRadius:b.size.height / 2];
        [c setStroke]; [r setLineWidth:1]; [r stroke];
    }
    CGFloat isz = MIN(b.size.height - 8, 16);
    if (icon == YMIconPlay || icon == YMIconPause) isz = MIN(b.size.height - 6, 18);
    BOOL hasTitle = title.length > 0;
    NSSize ts = hasTitle ? [title sizeWithAttributes:@{NSFontAttributeName: YMFont(11, 1)}] : NSZeroSize;
    CGFloat gap = (icon != YMIconNone && hasTitle) ? 5 : 0;
    CGFloat iw = icon != YMIconNone ? isz : 0;
    CGFloat total = iw + gap + ts.width;
    CGFloat sx = b.origin.x + (b.size.width - total) / 2;
    for (int pass = sk ? 0 : 1; pass < 2; pass++) {
        NSColor *pc = pass == 0 ? [NSColor colorWithCalibratedWhite:0 alpha:0.7] : c;
        CGFloat dy = pass == 0 ? (fl ? 1 : -1) : 0;
        NSDictionary *attr = @{NSFontAttributeName: YMFont(11, 1), NSForegroundColorAttributeName: pc};
        if (icon != YMIconNone) {
            NSRect ir = NSMakeRect(sx, b.origin.y + (b.size.height - isz) / 2 + dy, isz, isz);
            DrawIcon(icon, ir, pc, chevronUp, icon == YMIconHeart ? toggled : NO);
        }
        if (hasTitle) [title drawAtPoint:NSMakePoint(sx + iw + gap, b.origin.y + (b.size.height - ts.height) / 2 + dy) withAttributes:attr];
    }
}
@end

#pragma mark - Слайдер
static void SkKnob(NSRect r) {
    NSBezierPath *p = [NSBezierPath bezierPathWithOvalInRect:r];
    NSGradient *g = [[[NSGradient alloc] initWithStartingColor:[NSColor colorWithCalibratedWhite:0.55 alpha:1] endingColor:[NSColor colorWithCalibratedWhite:0.98 alpha:1]] autorelease];
    [g drawInBezierPath:p angle:90];
    [[NSColor colorWithCalibratedWhite:0 alpha:0.8] setStroke]; [p setLineWidth:1]; [p stroke];
}
@implementation YMSlider
@synthesize minValue, maxValue, value, vertical, continuous, dragging, target, action;
- (instancetype)initWithFrame:(NSRect)f { if ((self = [super initWithFrame:f])) { maxValue = 1; } return self; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)setValue:(double)v {
    if (dragging) return;
    v = MAX(minValue, MIN(maxValue, v));
    if (v != value) { value = v; [self setNeedsDisplay:YES]; }
}
- (double)fraction { return maxValue > minValue ? (value - minValue) / (maxValue - minValue) : 0; }

- (void)handle:(NSEvent *)e fire:(BOOL)fire {
    NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
    NSRect b = [self bounds];
    CGFloat pad = 6;
    double f = vertical ? (p.y - pad) / (b.size.height - 2 * pad) : (p.x - pad) / (b.size.width - 2 * pad);
    f = MAX(0, MIN(1, f));
    value = minValue + f * (maxValue - minValue);
    [self setNeedsDisplay:YES];
    if (fire && target && action) [NSApp sendAction:action to:target from:self];
}
- (void)mouseDown:(NSEvent *)e { dragging = YES; [self handle:e fire:continuous]; }
- (void)mouseDragged:(NSEvent *)e { [self handle:e fire:continuous]; }
- (void)mouseUp:(NSEvent *)e { [self handle:e fire:YES]; dragging = NO; }
- (void)scrollWheel:(NSEvent *)e {
    double step = (maxValue - minValue) / 24.0;
    value = MAX(minValue, MIN(maxValue, value + ([e deltaY] > 0 ? step : -step)));
    [self setNeedsDisplay:YES];
    if (target && action) [NSApp sendAction:action to:target from:self];
}

- (void)drawRect:(NSRect)dirty {
    NSRect b = [self bounds];
    CGFloat pad = 6;
    double f = [self fraction];
    BOOL sk = [YMTheme skeuo];
    [[YMTheme track] setFill];
    if (vertical) {
        CGFloat x = b.size.width / 2 - 1, len = b.size.height - 2 * pad, ky = pad + f * len;
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, pad, 2, len) xRadius:1 yRadius:1] fill];
        [YM_ACCENT setFill];
        NSRect fill = minValue < 0 ? NSMakeRect(x, MIN(ky, pad + len / 2), 2, fabs(ky - (pad + len / 2))) : NSMakeRect(x, pad, 2, ky - pad);
        NSRectFill(fill);
        if (sk) SkKnob(NSMakeRect(b.size.width / 2 - 6, ky - 6, 12, 12));
        else { [[YMTheme strong] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(b.size.width / 2 - 4, ky - 4, 8, 8)] fill]; }
    } else {
        CGFloat y = b.size.height / 2 - 1.5, len = b.size.width - 2 * pad, kx = pad + f * len;
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(pad, y, len, 3) xRadius:1.5 yRadius:1.5] fill];
        [YM_ACCENT setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(pad, y, kx - pad, 3) xRadius:1.5 yRadius:1.5] fill];
        if (sk) SkKnob(NSMakeRect(kx - 6, b.size.height / 2 - 6, 12, 12));
        else { [[YMTheme strong] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(kx - 4, b.size.height / 2 - 4, 8, 8)] fill]; }
    }
}
@end

#pragma mark - Визуализатор
#define VN 1024
#define BARS 40

@interface YMVizView () {
    NSTimer *timer;
    FFTSetup fft;
    float hann[VN];
    float samples[VN], windowed[VN], re[VN / 2], im[VN / 2], mags[VN / 2];
    float bars[BARS], peaks[BARS];
    float scope[VN];
    uint32_t lastWrite;
    int idle;
    BOOL scopeMode;
}
@end

@implementation YMVizView
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        fft = vDSP_create_fftsetup(10, kFFTRadix2);
        vDSP_hann_window(hann, VN, vDSP_HANN_NORM);
    }
    return self;
}
- (void)dealloc { [self stopAnimating]; if (fft) vDSP_destroy_fftsetup(fft); [super dealloc]; }
- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)mouseDown:(NSEvent *)e { scopeMode = !scopeMode; [self setNeedsDisplay:YES]; }

- (void)startAnimating {
    if (timer) return;
    timer = [[NSTimer timerWithTimeInterval:1.0 / 30 target:self selector:@selector(tick:) userInfo:nil repeats:YES] retain];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
}
- (void)stopAnimating { [timer invalidate]; [timer release]; timer = nil; }

- (void)tick:(NSTimer *)t {
    uint32_t w = [YMAudio copyLatestSamples:samples count:VN];
    BOOL active = (w != lastWrite);
    lastWrite = w;
    idle = active ? 0 : idle + 1;
    if (idle > 3) memset(samples, 0, sizeof(samples));     // пауза — затухаем
    memcpy(scope, samples, sizeof(scope));

    vDSP_vmul(samples, 1, hann, 1, windowed, 1, VN);
    DSPSplitComplex sp = {re, im};
    vDSP_ctoz((DSPComplex *)windowed, 2, &sp, 1, VN / 2);
    vDSP_fft_zrip(fft, &sp, 1, 10, kFFTDirection_Forward);
    vDSP_zvmags(&sp, 1, mags, 1, VN / 2);

    double rate = [YMAudio sampleRate]; if (rate < 8000) rate = 44100;
    double binHz = rate / VN, fmin = 40, fmax = MIN(16000.0, rate / 2 * 0.95);
    for (int i = 0; i < BARS; i++) {
        double lo = fmin * pow(fmax / fmin, (double)i / BARS), hi = fmin * pow(fmax / fmin, (double)(i + 1) / BARS);
        int a = MAX(1, (int)floor(lo / binHz)), z = MAX(a, (int)ceil(hi / binHz));
        float m = 0;
        for (int k = a; k <= z && k < VN / 2; k++) m = MAX(m, mags[k]);
        float amp = sqrtf(m) / (VN / 2);
        float db = 20 * log10f(amp + 1e-7f);
        float v = MAX(0, MIN(1, (db + 62) / 52));
        bars[i] = v > bars[i] ? bars[i] * 0.4f + v * 0.6f : bars[i] * 0.86f;
        peaks[i] = bars[i] > peaks[i] ? bars[i] : MAX(0, peaks[i] - 0.012f);
    }
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirty {
    NSRect b = [self bounds];
    [[YMTheme bg] setFill]; NSRectFill(b);
    CGFloat pad = 10, bw = (b.size.width - 2 * pad) / BARS;
    if (scopeMode) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        for (int i = 0; i < VN; i += 4) {
            CGFloat x = pad + (b.size.width - 2 * pad) * i / VN, y = b.size.height / 2 + scope[i] * b.size.height * 0.45;
            if (i == 0) [p moveToPoint:NSMakePoint(x, y)]; else [p lineToPoint:NSMakePoint(x, y)];
        }
        [YM_ACCENT setStroke]; [p setLineWidth:1.5]; [p stroke];
        return;
    }
    CGFloat maxH = b.size.height - 12;
    for (int i = 0; i < BARS; i++) {
        CGFloat h = MAX(1.5, bars[i] * maxH), x = pad + i * bw;
        NSColor *bc = [YM_ACCENT blendedColorWithFraction:MIN(0.55f, bars[i] * 0.6f) ofColor:[YMTheme strong]] ?: YM_ACCENT;
        [bc setFill];
        NSRectFill(NSMakeRect(x + 1, 6, MAX(1, bw - 2), h));
        [[[YMTheme strong] colorWithAlphaComponent:0.85] setFill];
        NSRectFill(NSMakeRect(x + 1, 6 + MAX(2, peaks[i] * maxH), MAX(1, bw - 2), 1.5));
    }
}
@end

#pragma mark - Свечение обложки
@interface YMGlowView () {
    CALayer *glow;
    NSTimer *timer;
    uint32_t lastWrite;
    float level;
    int idle;
    BOOL on;
}
@end

@implementation YMGlowView
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        [self setWantsLayer:YES];
        glow = [[CALayer layer] retain];
        glow.cornerRadius = 8;
        glow.shadowOffset = CGSizeZero;
        glow.shadowRadius = 12;
        glow.shadowOpacity = 0.6;
        glow.opacity = 0;
        [[self layer] addSublayer:glow];
        [self setGlowColor:[YMTheme accent] animated:NO];
    }
    return self;
}
- (void)dealloc { [self stopTimer]; [glow release]; [super dealloc]; }
- (BOOL)isOpaque { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return NO; }
- (NSView *)hitTest:(NSPoint)p { return nil; }       // не перехватывает клики

- (void)setGlowRect:(NSRect)r {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    glow.frame = NSRectToCGRect(r);
    [CATransaction commit];
}

- (void)setGlowColor:(NSColor *)c animated:(BOOL)animated {
    CGColorRef col = YMCreateCGColor(c ?: [YMTheme accent], 1.0);
    [CATransaction begin];
    if (animated) [CATransaction setAnimationDuration:0.8]; else [CATransaction setDisableActions:YES];
    glow.backgroundColor = col;
    glow.shadowColor = col;
    [CATransaction commit];
    CGColorRelease(col);
}

- (void)setGlowEnabled:(BOOL)enabled {
    on = enabled;
    [CATransaction begin]; [CATransaction setAnimationDuration:0.4];
    glow.opacity = enabled ? 1.0 : 0.0;
    [CATransaction commit];
    if (enabled) [self startTimer]; else [self stopTimer];
}

- (void)startTimer {
    if (timer) return;
    timer = [[NSTimer timerWithTimeInterval:1.0 / 24 target:self selector:@selector(tick:) userInfo:nil repeats:YES] retain];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
}
- (void)stopTimer { [timer invalidate]; [timer release]; timer = nil; }

/// Пульсация: громкость последних сэмплов слегка раздувает и подсвечивает ореол
- (void)tick:(NSTimer *)t {
    float buf[512];
    uint32_t w = [YMAudio copyLatestSamples:buf count:512];
    BOOL active = (w != lastWrite); lastWrite = w;
    idle = active ? 0 : idle + 1;
    float target = 0;
    if (idle <= 3) {
        double sum = 0; for (int i = 0; i < 512; i++) sum += buf[i] * buf[i];
        target = MIN(1.0f, (float)sqrt(sum / 512) * 4.2f);
    }
    level = target > level ? level * 0.55f + target * 0.45f : level * 0.9f + target * 0.1f;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    glow.shadowRadius = 9 + 11 * level;
    glow.shadowOpacity = 0.45 + 0.5 * level;
    [CATransaction commit];
}
@end
