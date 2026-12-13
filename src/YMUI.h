#import <Cocoa/Cocoa.h>

#import <QuartzCore/QuartzCore.h>

/// Тема: тёмная/светлая + цвет акцента (одна из палитры или «по обложке»).
@interface YMTheme : NSObject
+ (void)loadDefaults;
+ (BOOL)light;
+ (BOOL)skeuo;
+ (NSInteger)style;                      // 0 тёмная, 1 светлая, 2 скевоморфизм
+ (void)setStyle:(NSInteger)st;
+ (void)setLight:(BOOL)light;
+ (NSInteger)accentIndex;                 // 0…N-1 — из палитры, -1 — цвет обложки
+ (void)setAccentIndex:(NSInteger)i;
+ (void)setCoverAccent:(NSColor *)c;      // доминантный цвет текущей обложки
+ (NSArray *)accentNames;
+ (NSColor *)accentColorAtIndex:(NSInteger)i;
+ (NSColor *)accent;
+ (NSColor *)fg;
+ (NSColor *)dim;
+ (NSColor *)strong;
+ (NSColor *)bg;
+ (NSColor *)panel;
+ (NSColor *)track;
+ (NSColor *)disabled;
@end

#define YM_ACCENT [YMTheme accent]
#define YM_FG     [YMTheme fg]
#define YM_DIM    [YMTheme dim]
#define YM_PANEL  [YMTheme panel]

/// Шрифт Yandex Sans Text (лежит в Resources/Fonts, подключается через ATSApplicationFontsPath).
/// weight: 0 — Regular, 1 — Medium, 2 — Bold. Если шрифта нет — системный.
NSFont *YMFont(CGFloat size, int weight);
/// Доминантный «яркий» цвет изображения (для свечения и акцента).
NSColor *YMDominantColor(NSImage *img);
/// CGColor без NSColor.CGColor (его нет до 10.8): вызывающий делает CGColorRelease.
CGColorRef YMCreateCGColor(NSColor *c, CGFloat alpha);

typedef NS_ENUM(NSInteger, YMIcon) {
    YMIconNone, YMIconPrev, YMIconNext, YMIconPlay, YMIconPause, YMIconHeart, YMIconDownload,
    YMIconWave, YMIconList, YMIconEQ, YMIconViz, YMIconClose, YMIconMinimize, YMIconChevron
};

@protocol YMWindowKeys <NSObject>
- (BOOL)windowKeyDown:(NSEvent *)e;
@end

/// Окно без рамки, которое умеет становиться key (нужно для текстовых полей).
@interface YMWindow : NSWindow
@end

/// Векторная кнопка: иконка и/или текст, режим «переключателя».
@interface YMButton : NSView
@property (nonatomic, assign) YMIcon icon;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL toggled;        // подсвечивается акцентом
@property (nonatomic, assign) BOOL pill;           // рамка вокруг (текстовая кнопка)
@property (nonatomic, assign) BOOL chevronUp;      // направление для YMIconChevron
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) id target;
@property (nonatomic, assign) SEL action;
+ (YMButton *)buttonWithFrame:(NSRect)f icon:(YMIcon)icon title:(NSString *)title target:(id)t action:(SEL)a;
@end

/// Тонкий слайдер (горизонтальный или вертикальный).
@interface YMSlider : NSView
@property (nonatomic, assign) double minValue, maxValue, value;
@property (nonatomic, assign) BOOL vertical;
@property (nonatomic, assign) BOOL continuous;     // слать action во время перетаскивания
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) id target;
@property (nonatomic, assign) SEL action;
@end

/// Визуализатор: спектр / осциллограф (клик переключает).
@interface YMVizView : NSView
- (void)startAnimating;
- (void)stopAnimating;
@end

/// Корневое представление с чёрным фоном (координаты сверху вниз).
@interface YMRootView : NSView
@end

/// Свечение обложки: мягкий ореол цвета обложки, слегка пульсирует в такт громкости.
@interface YMGlowView : NSView
- (void)setGlowColor:(NSColor *)c animated:(BOOL)animated;
- (void)setGlowEnabled:(BOOL)on;
- (void)setGlowRect:(NSRect)r;     // прямоугольник обложки внутри view
@end

/// Контейнер панели: координаты сверху вниз, чёрный фон.
@interface YMFlipView : NSView
@end

NSTextField *YMLabel(NSRect f, NSString *s, CGFloat size, BOOL bold, NSColor *color, NSTextAlignment al);
