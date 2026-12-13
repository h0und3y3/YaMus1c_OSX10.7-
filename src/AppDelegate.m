#import "AppDelegate.h"
#import "YMAPI.h"
#import "YMConfig.h"
#import "YMPlayer.h"
#import "YMUI.h"
#import "YMAudio.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kW = 420, kPlayerH = 180, kVizH = 84, kEqH = 152, kPlH = 316, kLoginH = 340;

static NSString *Fmt(double s) {
    if (!(s >= 0) || s > 1e7) s = 0;
    return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60];
}

/// Иконка трея (шаблонная — система сама красит под тему меню-бара)
static NSImage *TrayImage(void) {
    NSImage *img = [[[NSImage alloc] initWithSize:NSMakeSize(18, 18)] autorelease];
    [img lockFocus];
    [[NSColor blackColor] set];
    NSBezierPath *head = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(3, 2, 7.5, 6)];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:6.75 yBy:5]; [t rotateByDegrees:20]; [t translateXBy:-6.75 yBy:-5];
    [head transformUsingAffineTransform:t];
    [head fill];
    NSRectFill(NSMakeRect(9.2, 5.5, 1.7, 10.5));
    NSBezierPath *flag = [NSBezierPath bezierPath];
    [flag moveToPoint:NSMakePoint(10.9, 16)];
    [flag curveToPoint:NSMakePoint(14.8, 10.5) controlPoint1:NSMakePoint(11.5, 13.5) controlPoint2:NSMakePoint(14.8, 13.5)];
    [flag lineToPoint:NSMakePoint(14.8, 12.5)];
    [flag curveToPoint:NSMakePoint(10.9, 13.8) controlPoint1:NSMakePoint(14.8, 14.6) controlPoint2:NSMakePoint(12, 14.2)];
    [flag closePath]; [flag fill];
    [img unlockFocus];
    [img setTemplate:YES];
    return img;
}

/// Иконка в доке: обложка со скруглением и мягкой тенью
static NSImage *DockIconFromCover(NSImage *cover) {
    NSImage *out = [[[NSImage alloc] initWithSize:NSMakeSize(512, 512)] autorelease];
    [out lockFocus];
    NSRect r = NSMakeRect(36, 44, 440, 440);
    NSBezierPath *rr = [NSBezierPath bezierPathWithRoundedRect:r xRadius:84 yRadius:84];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *sh = [[[NSShadow alloc] init] autorelease];
    [sh setShadowColor:[NSColor colorWithCalibratedWhite:0 alpha:0.45]];
    [sh setShadowOffset:NSMakeSize(0, -8)]; [sh setShadowBlurRadius:14];
    [sh set];
    [[NSColor blackColor] setFill]; [rr fill];
    [NSGraphicsContext restoreGraphicsState];
    [NSGraphicsContext saveGraphicsState];
    [rr addClip];
    [cover drawInRect:r fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];
    [out unlockFocus];
    return out;
}

/// Перерисовываем обложку в чистый RGB-битмап — иначе в уведомлении бывают искажённые цвета
static NSImage *NormalizedImage(NSImage *img, CGFloat px) {
    NSImage *o = [[[NSImage alloc] initWithSize:NSMakeSize(px, px)] autorelease];
    [o lockFocus];
    [[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationHigh];
    [img drawInRect:NSMakeRect(0, 0, px, px) fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
    [o unlockFocus];
    return o;
}

static NSScrollView *DarkScroll(NSRect f, NSTableView *tv) {
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:f] autorelease];
    [sv setHasVerticalScroller:YES];
    [sv setAutohidesScrollers:YES];
    [sv setBorderType:NSNoBorder];
    [sv setDrawsBackground:YES];
    [sv setBackgroundColor:[YMTheme bg]];
    [sv setScrollerKnobStyle:[YMTheme light] ? NSScrollerKnobStyleDark : NSScrollerKnobStyleLight];
    [tv setBackgroundColor:[YMTheme bg]];
    [tv setHeaderView:nil];
    [tv setRowHeight:22];
    [tv setIntercellSpacing:NSMakeSize(0, 0)];
    [tv setGridStyleMask:NSTableViewGridNone];
    [sv setDocumentView:tv];
    return sv;
}


#pragma mark Бегущая строка и иконка поиска
@interface YMMarquee : NSTextField { CGFloat off; NSTimer *tm; int pause; }
@end
@implementation YMMarquee
- (NSDictionary *)attrs { return [NSDictionary dictionaryWithObjectsAndKeys:[self font], NSFontAttributeName, [self textColor], NSForegroundColorAttributeName, nil]; }
- (void)setStringValue:(NSString *)v { if (![v isEqualToString:[self stringValue]]) { off = 0; pause = 30; } [super setStringValue:v]; [self setNeedsDisplay:YES]; }
- (void)viewDidMoveToWindow {
    [tm invalidate]; tm = nil;
    if ([self window]) tm = [NSTimer scheduledTimerWithTimeInterval:0.04 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}
- (void)viewWillMoveToWindow:(NSWindow *)w { if (!w) { [tm invalidate]; tm = nil; } }
- (void)tick {
    NSString *t = [self stringValue];
    if (![t length]) return;
    CGFloat w = [t sizeWithAttributes:[self attrs]].width;
    if (w <= NSWidth([self bounds])) { if (off != 0) { off = 0; [self setNeedsDisplay:YES]; } return; }
    if (pause > 0) { pause--; return; }
    off += 1.0;
    if (off >= w + 40) { off = 0; pause = 30; }
    [self setNeedsDisplay:YES];
}
- (void)drawRect:(NSRect)r {
    NSString *t = [self stringValue];
    NSDictionary *a = [self attrs];
    CGFloat w = [t sizeWithAttributes:a].width, h = [t sizeWithAttributes:a].height;
    if (w <= NSWidth([self bounds])) { [super drawRect:r]; return; }
    [NSGraphicsContext saveGraphicsState];
    NSRectClip([self bounds]);
    CGFloat y = floor((NSHeight([self bounds]) - h) / 2);
    [t drawAtPoint:NSMakePoint(-off, y) withAttributes:a];
    [t drawAtPoint:NSMakePoint(-off + w + 40, y) withAttributes:a];
    [NSGraphicsContext restoreGraphicsState];
}
- (void)dealloc { [tm invalidate]; [super dealloc]; }
@end

@interface YMSearchIcon : NSView @end
@implementation YMSearchIcon
- (void)drawRect:(NSRect)r {
    [YM_DIM setStroke];
    NSBezierPath *c = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.5, 4.5, 8, 8)];
    [c setLineWidth:1.6]; [c stroke];
    NSBezierPath *h = [NSBezierPath bezierPath];
    [h moveToPoint:NSMakePoint(8, 6)]; [h lineToPoint:NSMakePoint(13, 1)];
    [h setLineWidth:1.8]; [h setLineCapStyle:NSRoundLineCapStyle]; [h stroke];
}
@end

static NSTextField *MarqueeLike(NSTextField *src) {
    YMMarquee *m = [[[YMMarquee alloc] initWithFrame:[src frame]] autorelease];
    [m setEditable:NO]; [m setSelectable:NO]; [m setBezeled:NO]; [m setBordered:NO]; [m setDrawsBackground:NO];
    [m setFont:[src font]]; [m setTextColor:[src textColor]]; [m setAlignment:[src alignment]];
    [m setStringValue:[src stringValue]];
    return m;
}


static NSInteger gMarqueeTick = 0;
@interface YMMarqueeCell : NSTextFieldCell @end
@implementation YMMarqueeCell
- (void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)v {
    NSAttributedString *as = [self attributedStringValue];
    NSRect r = [self titleRectForBounds:frame];
    CGFloat w = [as size].width, h = [as size].height;
    if (w <= NSWidth(r) || !NSWidth(r)) { [super drawInteriorWithFrame:frame inView:v]; return; }
    NSInteger pause = 25, cyc = pause + (NSInteger)w + 40 - (NSInteger)NSWidth(r) + 20;
    NSInteger t = gMarqueeTick % cyc;
    CGFloat off = t < pause ? 0 : (t - pause);
    CGFloat maxOff = w - NSWidth(r) + 20;
    if (off > maxOff) off = maxOff;      // доезжаем до конца и стоим, затем начинаем заново
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(r);
    [as drawAtPoint:NSMakePoint(r.origin.x - off, r.origin.y + floor((NSHeight(r) - h) / 2))];
    [NSGraphicsContext restoreGraphicsState];
}
@end

@interface AppDelegate () <NSWindowDelegate, NSMenuDelegate, YMWindowKeys, NSUserNotificationCenterDelegate> {
    YMWindow *window;
    YMRootView *root;
    YMAPI *api;
    YMPlayer *player;
    NSStatusItem *statusItem;
    NSWindow *aboutWindow;

    // вход
    NSTextField *tokenField, *loginStatus, *codeLabel;
    YMButton *tokenBtn, *deviceBtn;
    int deviceGen;

    // плеер
    NSImageView *cover;
    YMGlowView *glow;
    NSImage *coverImage;
    NSColor *coverColor;
    BOOL glowOn, notifyOn, restoringSelection;
    NSTextField *titleLabel, *artistLabel, *timeLabel, *durLabel, *statusLabel;
    YMSlider *seek;
    YMButton *prevBtn, *playBtn, *nextBtn, *heartBtn, *dlBtn, *waveBtn, *plBtn, *eqBtn, *vizBtn, *modeBtn;
    NSTextField *searchField;
    NSTimer *marqueeTimer;
    NSArray *allPlaylists, *allTracks;
    BOOL searchMode;
    BOOL uploading;

    // панели
    BOOL showViz, showEQ, showPL;
    YMVizView *vizView;
    YMFlipView *eqPanel, *plPanel;
    NSMutableArray *eqSliders;
    YMButton *eqOnBtn;
    NSTextField *plStatus;
    YMButton *plDownloadBtn;
    NSTableView *plTable, *trTable;
    NSArray *playlists, *tracks;
    YMPlaylist *selectedPlaylist;

    NSString *coverShownFor;
    NSString *shownErr;
    BOOL downloading;
    BOOL inMain;
}
@end

@implementation AppDelegate

#pragma mark - Запуск
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [YMTheme loadDefaults];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    glowOn = [ud objectForKey:@"glowOn"] ? [ud boolForKey:@"glowOn"] : YES;
    notifyOn = [ud objectForKey:@"notifyOn"] ? [ud boolForKey:@"notifyOn"] : YES;
    if (NSClassFromString(@"NSUserNotificationCenter"))
        [[NSUserNotificationCenter defaultUserNotificationCenter] setDelegate:self];
    player = [[YMPlayer alloc] init];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerChanged:) name:YMPlayerChanged object:player];
    [self loadEQSettings];

    window = [[YMWindow alloc] initWithContentRect:NSMakeRect(0, 0, kW, kLoginH)
                                         styleMask:NSBorderlessWindowMask | NSMiniaturizableWindowMask
                                           backing:NSBackingStoreBuffered defer:NO];
    [window setOpaque:NO];
    [window setBackgroundColor:[NSColor clearColor]];
    [window setHasShadow:YES];
    [window setMovableByWindowBackground:YES];
    [window setReleasedWhenClosed:NO];
    [window setDelegate:self];
    [window setTitle:@"Яндекс Музыка"];

    root = [[YMRootView alloc] initWithFrame:NSMakeRect(0, 0, kW, kLoginH)];
    [root setWantsLayer:YES];
    [[root layer] setCornerRadius:10];
    [[root layer] setMasksToBounds:YES];
    [window setContentView:root];
    [window center];

    [self buildMenuBar];
    [self buildStatusItem];
    [self showLogin];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
    [window orderFrontRegardless];

    NSString *saved = [YMAPI keychainGet:@"token"];
    if ([saved length] > 0) {
        [loginStatus setStringValue:@"Восстанавливаю сессию…"];
        [self loginWithToken:saved silent:YES];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return NO; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)flag { [self showWindow:nil]; return YES; }
- (void)showWindow:(id)s {
    if ([window isMiniaturized]) [window deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

- (NSImage *)swatch:(NSColor *)c {
    NSImage *img = [[[NSImage alloc] initWithSize:NSMakeSize(12, 12)] autorelease];
    [img lockFocus];
    [c setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1, 1, 10, 10)] fill];
    [img unlockFocus];
    return img;
}

- (NSMenuItem *)menuItem:(NSString *)t action:(SEL)a tag:(NSInteger)tag in:(NSMenu *)m {
    NSMenuItem *i = [m addItemWithTitle:t action:a keyEquivalent:@""];
    [i setTarget:self]; [i setTag:tag];
    return i;
}

- (void)buildMenuBar {
    NSMenu *bar = [[[NSMenu alloc] init] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] init] autorelease];
    [bar addItem:appItem];
    NSMenu *m = [[[NSMenu alloc] initWithTitle:@"Яндекс Музыка"] autorelease];

    [self menuItem:@"О программе" action:@selector(showAbout:) tag:0 in:m];
    [m addItem:[NSMenuItem separatorItem]];
    // Настройки — в меню приложения (рядом с яблоком)
    [self menuItem:@"Свечение обложки" action:@selector(toggleGlow:) tag:0 in:m];
    [self menuItem:@"Уведомления о смене трека" action:@selector(toggleNotify:) tag:0 in:m];
    [m addItem:[NSMenuItem separatorItem]];

    NSMenuItem *themeItem = [m addItemWithTitle:@"Тема" action:nil keyEquivalent:@""];
    NSMenu *tm = [[[NSMenu alloc] initWithTitle:@"Тема"] autorelease];
    [self menuItem:@"Тёмная" action:@selector(setTheme:) tag:0 in:tm];
    [self menuItem:@"Светлая" action:@selector(setTheme:) tag:1 in:tm];
    [self menuItem:@"Скевоморфизм" action:@selector(setTheme:) tag:2 in:tm];
    [themeItem setSubmenu:tm];

    NSMenuItem *accItem = [m addItemWithTitle:@"Цвет акцента" action:nil keyEquivalent:@""];
    NSMenu *am = [[[NSMenu alloc] initWithTitle:@"Цвет акцента"] autorelease];
    NSArray *names = [YMTheme accentNames];
    for (NSUInteger i = 0; i < [names count]; i++) {
        NSMenuItem *it = [self menuItem:[names objectAtIndex:i] action:@selector(setAccent:) tag:(NSInteger)i in:am];
        [it setImage:[self swatch:[YMTheme accentColorAtIndex:(NSInteger)i]]];
    }
    [am addItem:[NSMenuItem separatorItem]];
    [self menuItem:@"Цвет обложки" action:@selector(setAccent:) tag:-1 in:am];
    [accItem setSubmenu:am];

    [m addItem:[NSMenuItem separatorItem]];
    [self menuItem:@"Выйти из аккаунта" action:@selector(logout:) tag:0 in:m];
    [m addItem:[NSMenuItem separatorItem]];
    [m addItemWithTitle:@"Скрыть" action:@selector(hide:) keyEquivalent:@"h"];
    [m addItemWithTitle:@"Завершить" action:@selector(terminate:) keyEquivalent:@"q"];
    [appItem setSubmenu:m];

    // Меню «Правка» нужно, чтобы работали ⌘V/⌘C в поле токена
    NSMenuItem *editItem = [[[NSMenuItem alloc] init] autorelease];
    [bar addItem:editItem];
    NSMenu *e = [[[NSMenu alloc] initWithTitle:@"Правка"] autorelease];
    [e addItemWithTitle:@"Вырезать" action:@selector(cut:) keyEquivalent:@"x"];
    [e addItemWithTitle:@"Копировать" action:@selector(copy:) keyEquivalent:@"c"];
    [e addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
    [e addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
    [editItem setSubmenu:e];
    [NSApp setMainMenu:bar];
}

- (BOOL)validateMenuItem:(NSMenuItem *)it {
    SEL s = [it action];
    if (s == @selector(toggleGlow:)) [it setState:glowOn ? NSOnState : NSOffState];
    else if (s == @selector(toggleNotify:)) [it setState:notifyOn ? NSOnState : NSOffState];
    else if (s == @selector(setTheme:)) [it setState:([it tag] == [YMTheme style]) ? NSOnState : NSOffState];
    else if (s == @selector(setAccent:)) [it setState:([it tag] == [YMTheme accentIndex]) ? NSOnState : NSOffState];
    return YES;
}

#pragma mark О программе
- (void)showAbout:(id)s {
    [aboutWindow close]; [aboutWindow release];
    aboutWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 360, 380)
                                              styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                backing:NSBackingStoreBuffered defer:NO];
    [aboutWindow setReleasedWhenClosed:NO];
    [aboutWindow setTitle:@"О программе"];
    [aboutWindow setBackgroundColor:[YMTheme bg]];
    NSView *v = [aboutWindow contentView];
    NSString *icp = [[NSBundle mainBundle] pathForResource:@"AppIcon" ofType:@"icns"];
    NSImage *icon = icp ? [[[NSImage alloc] initWithContentsOfFile:icp] autorelease] : nil;
    NSImageView *iv = [[[NSImageView alloc] initWithFrame:NSMakeRect(130, 262, 100, 100)] autorelease];
    [iv setImage:icon]; [iv setImageScaling:NSImageScaleProportionallyUpOrDown];
    [v addSubview:iv];
    [v addSubview:YMLabel(NSMakeRect(20, 226, 320, 26), @"Яндекс Музыка", 20, YES, [YMTheme strong], NSCenterTextAlignment)];
    [v addSubview:YMLabel(NSMakeRect(20, 202, 320, 18), [NSString stringWithFormat:@"Версия %@", YM_VERSION], 12, NO, YM_DIM, NSCenterTextAlignment)];

    NSString *txt = @"Приложение работает на исходниках автора ra11ndev\nTelegram - @YaMuPlayer\nGithub - https://github.com/onidrainn/YaMus1c\nАвтор идеи - @h0und3y3 (tg)";
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [ps setAlignment:NSCenterTextAlignment]; [ps setLineSpacing:5];
    NSMutableAttributedString *as = [[[NSMutableAttributedString alloc] initWithString:txt attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:YMFont(12, 0), NSFontAttributeName, YM_FG, NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil]] autorelease];
    NSArray *links = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects:@"@YaMuPlayer", @"https://t.me/YaMuPlayer", nil],
        [NSArray arrayWithObjects:@"https://github.com/onidrainn/YaMus1c", @"https://github.com/onidrainn/YaMus1c", nil],
        [NSArray arrayWithObjects:@"@h0und3y3", @"https://t.me/h0und3y3", nil], nil];
    for (NSArray *l in links) {
        NSRange r = [txt rangeOfString:[l objectAtIndex:0]];
        if (r.location != NSNotFound) [as addAttribute:NSLinkAttributeName value:[NSURL URLWithString:[l objectAtIndex:1]] range:r];
    }
    NSTextView *tv = [[[NSTextView alloc] initWithFrame:NSMakeRect(20, 20, 320, 150)] autorelease];
    [tv setEditable:NO]; [tv setSelectable:YES]; [tv setDrawsBackground:NO];
    [tv setLinkTextAttributes:[NSDictionary dictionaryWithObjectsAndKeys:YM_ACCENT, NSForegroundColorAttributeName,
                               [NSNumber numberWithInt:NSUnderlineStyleSingle], NSUnderlineStyleAttributeName, nil]];
    [[tv textStorage] setAttributedString:as];
    [v addSubview:tv];
    [aboutWindow center];
    [NSApp activateIgnoringOtherApps:YES];
    [aboutWindow makeKeyAndOrderFront:nil];
}

#pragma mark Настройки
- (void)toggleGlow:(id)s {
    glowOn = !glowOn;
    [[NSUserDefaults standardUserDefaults] setBool:glowOn forKey:@"glowOn"];
    [self updateGlow];
}
- (void)toggleNotify:(id)s {
    notifyOn = !notifyOn;
    [[NSUserDefaults standardUserDefaults] setBool:notifyOn forKey:@"notifyOn"];
}
- (void)setTheme:(NSMenuItem *)it {
    [YMTheme setStyle:[it tag]];
    [self rebuildUI];
}
- (void)setAccent:(NSMenuItem *)it {
    [YMTheme setAccentIndex:[it tag]];
    if ([it tag] < 0 && coverColor) [YMTheme setCoverAccent:coverColor];
    [self rebuildUI];
}

/// Пересобираем интерфейс заново (тема/акцент меняют все цвета)
- (void)rebuildUI {
    if (inMain) [self showMain]; else [self showLogin];
    [root setNeedsDisplay:YES];
    [window display];
}
- (void)redrawTree:(NSView *)v {
    [v setNeedsDisplay:YES];
    for (NSView *c in [v subviews]) [self redrawTree:c];
}

- (void)updateGlow {
    [glow setGlowColor:coverColor ?: [YMTheme accent] animated:NO];
    [glow setGlowEnabled:(glowOn && coverImage != nil)];
}

#pragma mark - Трей и док
- (void)buildStatusItem {
    // NSStatusItem.button появился только в 10.10 — на 10.9 работаем с image/menu самого item
    statusItem = [[[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength] retain];
    [statusItem setImage:TrayImage()];
    [statusItem setHighlightMode:YES];
    [statusItem setToolTip:@"Яндекс Музыка"];
    NSMenu *m = [[[NSMenu alloc] init] autorelease];
    [m setDelegate:self];
    [statusItem setMenu:m];
}

- (void)menuNeedsUpdate:(NSMenu *)menu { [self fillControlMenu:menu]; }

- (NSMenu *)applicationDockMenu:(NSApplication *)sender {
    NSMenu *m = [[[NSMenu alloc] init] autorelease];
    [self fillControlMenu:m];
    return m;
}

- (NSMenuItem *)item:(NSString *)t action:(SEL)a menu:(NSMenu *)m {
    NSMenuItem *i = [m addItemWithTitle:t action:a keyEquivalent:@""];
    [i setTarget:self];
    return i;
}

- (void)fillControlMenu:(NSMenu *)m {
    [m removeAllItems];
    [m setAutoenablesItems:NO];
    YMTrack *t = [player current];
    if (t) {
        NSMenuItem *h = [m addItemWithTitle:[t title] action:nil keyEquivalent:@""];
        NSMutableAttributedString *as = [[[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@\n%@", [t title], [t artist]]] autorelease];
        [as addAttribute:NSFontAttributeName value:YMFont(13, 2) range:NSMakeRange(0, [[t title] length])];
        [as addAttribute:NSFontAttributeName value:YMFont(11, 0) range:NSMakeRange([[t title] length] + 1, [[t artist] length])];
        [h setAttributedTitle:as];
        [h setEnabled:NO];
        [m addItem:[NSMenuItem separatorItem]];
    }
    BOOL has = (t != nil);
    [[self item:[player playing] ? @"Пауза" : @"Играть" action:@selector(playPause:) menu:m] setEnabled:has];
    [[self item:@"Следующий трек" action:@selector(next:) menu:m] setEnabled:has];
    [[self item:@"Предыдущий трек" action:@selector(prev:) menu:m] setEnabled:has];
    [[self item:[player isCurrentLiked] ? @"Убрать из «Мне нравится»" : @"Нравится" action:@selector(toggleLike:) menu:m] setEnabled:has];
    [m addItem:[NSMenuItem separatorItem]];
    [[self item:[player wave] ? @"Остановить мою волну" : @"Включить мою волну" action:@selector(toggleWave:) menu:m] setEnabled:api != nil];
    [[self item:@"Скачать текущий трек…" action:@selector(downloadCurrent:) menu:m] setEnabled:has];
    [m addItem:[NSMenuItem separatorItem]];
    [self item:@"Показать плеер" action:@selector(showWindow:) menu:m];
    [[self item:@"Плейлисты" action:@selector(togglePL:) menu:m] setState:showPL ? NSOnState : NSOffState];
    [[self item:@"Визуализатор" action:@selector(toggleViz:) menu:m] setState:showViz ? NSOnState : NSOffState];
    [[self item:@"Эквалайзер" action:@selector(toggleEQ:) menu:m] setState:showEQ ? NSOnState : NSOffState];
    [m addItem:[NSMenuItem separatorItem]];
    [self item:@"Выйти из аккаунта" action:@selector(logout:) menu:m];
    NSMenuItem *q = [m addItemWithTitle:@"Завершить" action:@selector(terminate:) keyEquivalent:@""];
    [q setTarget:NSApp];
}

#pragma mark - Окно
- (void)windowWillClose:(NSNotification *)n {}

- (BOOL)windowKeyDown:(NSEvent *)e {
    if (!inMain) return NO;
    NSString *c = [e charactersIgnoringModifiers];
    if ([c isEqualToString:@" "]) { [player togglePlayPause]; return YES; }
    return NO;
}

- (void)closeWindow:(id)s { [window orderOut:nil]; }
- (void)minimizeWindow:(id)s { [window miniaturize:nil]; }

- (void)clearRoot {
    [vizView stopAnimating];
    for (NSView *v in [[[root subviews] copy] autorelease]) [v removeFromSuperview];
    // вью принадлежат root; после удаления ссылки становятся висячими — обнуляем
    tokenField = nil; loginStatus = nil; codeLabel = nil; tokenBtn = nil; deviceBtn = nil;
    cover = nil; titleLabel = nil; artistLabel = nil; timeLabel = nil; durLabel = nil; statusLabel = nil; seek = nil;
    prevBtn = nil; playBtn = nil; nextBtn = nil; heartBtn = nil; dlBtn = nil; waveBtn = nil; modeBtn = nil; searchField = nil; plBtn = nil; eqBtn = nil; vizBtn = nil;
    vizView = nil; eqPanel = nil; plPanel = nil; eqOnBtn = nil; plStatus = nil; plDownloadBtn = nil; plTable = nil; trTable = nil;
    [eqSliders release]; eqSliders = nil;
}

- (void)addWindowDots {
    YMButton *c = [YMButton buttonWithFrame:NSMakeRect(12, 9, 13, 13) icon:YMIconClose title:nil target:self action:@selector(closeWindow:)];
    YMButton *mn = [YMButton buttonWithFrame:NSMakeRect(31, 9, 13, 13) icon:YMIconMinimize title:nil target:self action:@selector(minimizeWindow:)];
    [root addSubview:c]; [root addSubview:mn];
}

- (void)setWindowHeight:(CGFloat)h animate:(BOOL)anim {
    NSRect f = [window frame];
    NSRect nf = NSMakeRect(f.origin.x, NSMaxY(f) - h, kW, h);
    NSScreen *sc = [window screen] ?: [NSScreen mainScreen];
    NSRect vis = [sc visibleFrame];
    if (nf.origin.y < vis.origin.y) nf.origin.y = vis.origin.y;     // не уезжаем под край экрана
    [window setFrame:nf display:YES animate:anim];
    [window invalidateShadow];
}

#pragma mark - Вход
- (void)showLogin {
    inMain = NO;
    [self clearRoot];
    [self setWindowHeight:kLoginH animate:NO];
    [self addWindowDots];
    CGFloat cx = kW / 2;

    [root addSubview:YMLabel(NSMakeRect(20, 52, kW - 40, 32), @"Яндекс Музыка", 24, YES, [YMTheme strong], NSCenterTextAlignment)];
    [root addSubview:YMLabel(NSMakeRect(20, 88, kW - 40, 18), @"Войдите, чтобы слушать Мою волну и плейлисты", 12, NO, YM_DIM, NSCenterTextAlignment)];

    tokenField = [[[NSSecureTextField alloc] initWithFrame:NSMakeRect(cx - 160, 130, 320, 26)] autorelease];
    [[tokenField cell] setPlaceholderString:@"OAuth-токен"];    // именно через cell: у NSTextField метод только с 10.10
    [tokenField setBezeled:YES];
    [tokenField setBezelStyle:NSTextFieldRoundedBezel];
    [tokenField setTarget:self];
    [tokenField setAction:@selector(tokenLogin:)];
    [root addSubview:tokenField];

    tokenBtn = [YMButton buttonWithFrame:NSMakeRect(cx - 100, 170, 200, 28) icon:YMIconNone title:@"Войти по токену" target:self action:@selector(tokenLogin:)];
    tokenBtn.pill = YES;
    [root addSubview:tokenBtn];
    [root addSubview:YMLabel(NSMakeRect(cx - 30, 206, 60, 14), @"или", 10, NO, YM_DIM, NSCenterTextAlignment)];
    deviceBtn = [YMButton buttonWithFrame:NSMakeRect(cx - 140, 226, 280, 28) icon:YMIconNone title:@"Войти через код на ya.ru/device" target:self action:@selector(deviceLogin:)];
    deviceBtn.pill = YES;
    [root addSubview:deviceBtn];

    codeLabel = YMLabel(NSMakeRect(20, 262, kW - 40, 34), @"", 26, YES, YM_ACCENT, NSCenterTextAlignment);
    [codeLabel setFont:[NSFont fontWithName:@"Menlo-Bold" size:26] ?: YMFont(26, 2)];
    [codeLabel setSelectable:YES];
    [root addSubview:codeLabel];
    loginStatus = YMLabel(NSMakeRect(24, 298, kW - 48, 34), @"", 11, NO, YM_DIM, NSCenterTextAlignment);
    [[loginStatus cell] setWraps:YES];
    [[loginStatus cell] setLineBreakMode:NSLineBreakByWordWrapping];
    [root addSubview:loginStatus];
    [window makeFirstResponder:tokenField];
}

- (void)setBusy:(BOOL)busy {
    [tokenBtn setEnabled:!busy]; [deviceBtn setEnabled:!busy]; [tokenField setEnabled:!busy];
}

- (void)tokenLogin:(id)sender {
    NSString *t = [[tokenField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([t length] == 0) { [loginStatus setStringValue:@"Вставьте токен"]; return; }
    [self loginWithToken:t silent:NO];
}

// Client(token).init() -> /account/status
- (void)loginWithToken:(NSString *)token silent:(BOOL)silent {
    [self setBusy:YES];
    [loginStatus setStringValue:@"Проверяю токен…"];
    YMAPI *candidate = [[[YMAPI alloc] initWithToken:token] autorelease];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *e = nil;
        NSString *uid = [candidate uid:&e];
        if (uid) [candidate refreshLikes:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setBusy:NO];
            if (!uid) {
                [codeLabel setStringValue:@""];
                [loginStatus setStringValue:[NSString stringWithFormat:@"%@%@", silent ? @"Сессия не восстановлена: " : @"", [e localizedDescription] ?: @"ошибка"]];
                if ([e localizedDescription] && [[e localizedDescription] rangeOfString:@"Токен"].location != NSNotFound) [YMAPI keychainDelete:@"token"];
                return;
            }
            [YMAPI keychainSet:@"token" value:token];
            [api release]; api = [candidate retain];
            [player setApi:api];
            [self showMain];
        });
    });
}

- (void)deviceLogin:(id)sender {
    [self setBusy:YES];
    [loginStatus setStringValue:@"Запрашиваю код…"];
    int g = ++deviceGen;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *e = nil;
        NSDictionary *d = [YMAPI startDeviceAuth:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!d) { [self setBusy:NO]; [loginStatus setStringValue:[e localizedDescription] ?: @"ошибка"]; return; }
            NSString *url = [d objectForKey:@"verification_url"] ?: @"https://ya.ru/device";
            [codeLabel setStringValue:[d objectForKey:@"user_code"] ?: @""];
            [loginStatus setStringValue:[NSString stringWithFormat:@"Откройте %@ и введите код", url]];
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:url]];
            [self pollDevice:[d objectForKey:@"device_code"]
                    interval:MAX(2, [[d objectForKey:@"interval"] intValue])
                    deadline:[NSDate dateWithTimeIntervalSinceNow:300] gen:g];
        });
    });
}

- (void)pollDevice:(NSString *)code interval:(int)iv deadline:(NSDate *)dl gen:(int)g {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)iv * NSEC_PER_SEC), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        if (g != deviceGen) return;
        BOOL pending = NO; NSError *e = nil;
        NSString *tok = [YMAPI pollDeviceAuth:code pending:&pending error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (g != deviceGen) return;
            if (tok) { [self loginWithToken:tok silent:NO]; return; }
            if ((pending || (!e && !tok)) && [dl timeIntervalSinceNow] > 0) { [self pollDevice:code interval:iv deadline:dl gen:g]; return; }
            [self setBusy:NO];
            [codeLabel setStringValue:@""];
            [loginStatus setStringValue:[e localizedDescription] ?: @"Время ожидания истекло"];
        });
    });
}

- (void)logout:(id)sender {
    deviceGen++;
    [player stop]; [player stopWave]; [player setApi:nil];
    [YMAPI keychainDelete:@"token"];
    [api release]; api = nil;
    [playlists release]; playlists = nil; [allPlaylists release]; allPlaylists = nil; [allTracks release]; allTracks = nil;
    [tracks release]; tracks = nil;
    [coverShownFor release]; coverShownFor = nil;
    [coverImage release]; coverImage = nil;
    [coverColor release]; coverColor = nil;
    [YMTheme setCoverAccent:nil];
    [selectedPlaylist release]; selectedPlaylist = nil;
    [NSApp setApplicationIconImage:nil];
    [self showLogin];
    [self showWindow:nil];
}

#pragma mark - Главное окно
- (YMButton *)addButton:(YMIcon)icon title:(NSString *)t frame:(NSRect)f action:(SEL)a {
    YMButton *b = [YMButton buttonWithFrame:f icon:icon title:t target:self action:a];
    [root addSubview:b];
    return b;
}

- (void)showMain {
    inMain = YES;
    [self clearRoot];
    [self addWindowDots];

    glow = [[[YMGlowView alloc] initWithFrame:NSMakeRect(0, 40, 124, 116)] autorelease];   // под обложкой
    [glow setGlowRect:NSMakeRect(16, 14, 92, 92)];
    [root addSubview:glow];

    cover = [[[NSImageView alloc] initWithFrame:NSMakeRect(16, 50, 92, 92)] autorelease];
    [cover setImageScaling:NSImageScaleProportionallyUpOrDown];
    [cover setImageFrameStyle:NSImageFrameNone];
    [cover setWantsLayer:YES];
    [[cover layer] setCornerRadius:6]; [[cover layer] setMasksToBounds:YES];
    { CGColorRef cc = YMCreateCGColor([YMTheme panel], 1.0); [[cover layer] setBackgroundColor:cc]; CGColorRelease(cc); }
    [root addSubview:cover];
    [cover setImage:coverImage];
    [self updateGlow];

    titleLabel = YMLabel(NSMakeRect(120, 50, kW - 136, 20), @"Ничего не играет", 14, YES, [YMTheme strong], NSLeftTextAlignment);
    artistLabel = YMLabel(NSMakeRect(120, 70, kW - 136, 16), @"", 12, NO, YM_DIM, NSLeftTextAlignment);
    titleLabel = MarqueeLike(titleLabel); artistLabel = MarqueeLike(artistLabel);
    [root addSubview:titleLabel]; [root addSubview:artistLabel];

    seek = [[[YMSlider alloc] initWithFrame:NSMakeRect(114, 92, kW - 126, 16)] autorelease];
    [seek setTarget:self]; [seek setAction:@selector(seekChanged:)];
    [root addSubview:seek];
    timeLabel = YMLabel(NSMakeRect(120, 110, 60, 14), @"0:00", 10, NO, YM_DIM, NSLeftTextAlignment);
    durLabel = YMLabel(NSMakeRect(kW - 76, 110, 60, 14), @"0:00", 10, NO, YM_DIM, NSRightTextAlignment);
    [root addSubview:timeLabel]; [root addSubview:durLabel];

    prevBtn  = [self addButton:YMIconPrev title:nil frame:NSMakeRect(118, 128, 32, 26) action:@selector(prev:)];
    playBtn  = [self addButton:YMIconPlay title:nil frame:NSMakeRect(154, 125, 38, 32) action:@selector(playPause:)];
    nextBtn  = [self addButton:YMIconNext title:nil frame:NSMakeRect(196, 128, 32, 26) action:@selector(next:)];
    heartBtn = [self addButton:YMIconHeart title:nil frame:NSMakeRect(238, 128, 30, 26) action:@selector(toggleLike:)];
    dlBtn    = [self addButton:YMIconDownload title:nil frame:NSMakeRect(272, 128, 30, 26) action:@selector(downloadCurrent:)];
    statusLabel = YMLabel(NSMakeRect(306, 134, kW - 318, 14), @"", 10, NO, YM_DIM, NSLeftTextAlignment);
    [root addSubview:statusLabel];

    // Нижняя полоса: «Моя волна» стоит рядом с кнопкой разворота панели плейлистов
    waveBtn = [self addButton:YMIconWave title:@"Моя волна" frame:NSMakeRect(12, 157, 104, 22) action:@selector(toggleWave:)];
    waveBtn.pill = YES;
    {   NSString *wm = [[NSUserDefaults standardUserDefaults] stringForKey:@"waveMode"] ?: @"default";
        api.waveMode = wm;
        modeBtn = [self addButton:YMIconNone title:[self waveModeTitle:wm] frame:NSMakeRect(232, 157, 104, 22) action:@selector(chooseWaveMode:)];
        modeBtn.pill = YES; }
    plBtn = [self addButton:YMIconChevron title:@"Плейлисты" frame:NSMakeRect(122, 157, 104, 22) action:@selector(togglePL:)];
    plBtn.pill = YES;
    eqBtn  = [self addButton:YMIconEQ title:nil frame:NSMakeRect(kW - 78, 157, 30, 22) action:@selector(toggleEQ:)];
    vizBtn = [self addButton:YMIconViz title:nil frame:NSMakeRect(kW - 44, 157, 30, 22) action:@selector(toggleViz:)];

    [self buildPanels];
    [self relayoutAnimated:NO];
    [self playerChanged:nil];
    if (allPlaylists) {      // после смены темы не перезапрашиваем плейлисты
        searchMode = NO; [self applyFilter];
        NSUInteger idx = selectedPlaylist ? [playlists indexOfObject:selectedPlaylist] : NSNotFound;
        if (idx != NSNotFound) { restoringSelection = YES; [plTable selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO]; restoringSelection = NO; }
    } else [self loadPlaylists];
}

#pragma mark Панели
- (void)marqueeTick {
    if (!inMain || !showPL) return;
    gMarqueeTick++;
    [plTable setNeedsDisplay:YES]; [trTable setNeedsDisplay:YES];
}
- (void)buildPanels {
    if (!marqueeTimer) marqueeTimer = [NSTimer scheduledTimerWithTimeInterval:0.04 target:self selector:@selector(marqueeTick) userInfo:nil repeats:YES];
    // Визуализатор
    vizView = [[[YMVizView alloc] initWithFrame:NSMakeRect(0, kPlayerH, kW, kVizH)] autorelease];
    [vizView setHidden:YES];
    [root addSubview:vizView];

    // Эквалайзер
    eqPanel = [[[YMFlipView alloc] initWithFrame:NSMakeRect(0, 0, kW, kEqH)] autorelease];
    [eqPanel setHidden:YES];
    [root addSubview:eqPanel];
    [eqPanel addSubview:YMLabel(NSMakeRect(12, 6, 100, 16), @"Эквалайзер", 11, YES, [YMTheme strong], NSLeftTextAlignment)];
    eqOnBtn = [YMButton buttonWithFrame:NSMakeRect(kW - 62, 5, 50, 18) icon:YMIconNone title:@"Вкл" target:self action:@selector(eqToggleOn:)];
    eqOnBtn.pill = YES; eqOnBtn.toggled = [YMAudio eqEnabled];
    [eqPanel addSubview:eqOnBtn];
    NSArray *names = [NSArray arrayWithObjects:@"Flat", @"Bass", @"Rock", @"Vocal", @"Treble", nil];
    for (NSUInteger i = 0; i < [names count]; i++) {
        YMButton *pb = [YMButton buttonWithFrame:NSMakeRect(104 + i * 54, 5, 48, 18) icon:YMIconNone title:[names objectAtIndex:i] target:self action:@selector(eqPreset:)];
        pb.pill = YES;
        [eqPanel addSubview:pb];
    }
    eqSliders = [[NSMutableArray alloc] init];
    const float *fr = [YMAudio bandFrequencies];
    for (int i = 0; i < YM_EQ_BANDS; i++) {
        CGFloat x = 14 + i * 39;
        YMSlider *s = [[[YMSlider alloc] initWithFrame:NSMakeRect(x, 30, 34, 90)] autorelease];
        s.vertical = YES; s.minValue = -12; s.maxValue = 12; s.continuous = YES;
        s.value = [YMAudio gainForBand:i];
        [s setTarget:self]; [s setAction:@selector(eqSlider:)];
        [eqPanel addSubview:s]; [eqSliders addObject:s];
        NSString *lab = fr[i] >= 1000 ? [NSString stringWithFormat:@"%gk", fr[i] / 1000] : [NSString stringWithFormat:@"%g", fr[i]];
        [eqPanel addSubview:YMLabel(NSMakeRect(x - 2, 124, 38, 14), lab, 9, NO, YM_DIM, NSCenterTextAlignment)];
    }

    // Плейлисты
    plPanel = [[[YMFlipView alloc] initWithFrame:NSMakeRect(0, 0, kW, kPlH)] autorelease];
    [plPanel setHidden:YES];
    [root addSubview:plPanel];
    [plPanel addSubview:YMLabel(NSMakeRect(12, 6, 90, 16), @"Плейлисты", 11, YES, [YMTheme strong], NSLeftTextAlignment)];
    plStatus = YMLabel(NSMakeRect(104, 7, kW - 104 - 106, 14), @"", 10, NO, YM_DIM, NSLeftTextAlignment);
    [plPanel addSubview:plStatus];
    plDownloadBtn = [YMButton buttonWithFrame:NSMakeRect(kW - 98, 5, 86, 18) icon:YMIconDownload title:@"Скачать всё" target:self action:@selector(downloadAll:)];
    plDownloadBtn.pill = YES;
    [plPanel addSubview:plDownloadBtn];
    YMButton *upBtn = [YMButton buttonWithFrame:NSMakeRect(kW - 190, 5, 86, 18) icon:YMIconNone title:@"Загрузить…" target:self action:@selector(uploadToPlaylist:)];
    upBtn.pill = YES;
    [plPanel addSubview:upBtn];
    [plStatus setFrame:NSMakeRect(104, 7, kW - 104 - 196, 14)];

    YMSearchIcon *si = [[[YMSearchIcon alloc] initWithFrame:NSMakeRect(12, 30, 15, 16)] autorelease];
    [plPanel addSubview:si];
    searchField = [[[NSTextField alloc] initWithFrame:NSMakeRect(32, 28, kW - 40, 20)] autorelease];
    [[searchField cell] setPlaceholderString:@"Поиск по плейлистам и трекам (Enter — искать в Яндекс Музыке)"];
    [searchField setFont:YMFont(11, 0)];
    [searchField setTextColor:YM_FG];
    [searchField setDrawsBackground:YES];
    [searchField setBackgroundColor:[YMTheme light] ? [NSColor colorWithCalibratedWhite:0.93 alpha:1] : [NSColor colorWithCalibratedWhite:0.16 alpha:1]];
    [searchField setBezeled:NO]; [searchField setBordered:NO];
    [searchField setFocusRingType:NSFocusRingTypeNone];
    [searchField setDelegate:self];
    [searchField setTarget:self]; [searchField setAction:@selector(searchEnter:)];
    [[searchField cell] setSendsActionOnEndEditing:NO];
    [plPanel addSubview:searchField];

    CGFloat top = 52, h = kPlH - top;
    plTable = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 140, h)] autorelease];
    NSTableColumn *pc = [[[NSTableColumn alloc] initWithIdentifier:@"pl"] autorelease];
    [pc setWidth:138];
    [pc setDataCell:[[[YMMarqueeCell alloc] initTextCell:@""] autorelease]];
    [plTable addTableColumn:pc];
    [plTable setDataSource:self]; [plTable setDelegate:self];
    [plPanel addSubview:DarkScroll(NSMakeRect(0, top, 140, h), plTable)];

    trTable = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, kW - 141, h)] autorelease];
    NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier:@"title"] autorelease];
    [c1 setWidth:kW - 141 - 52];
    [c1 setDataCell:[[[YMMarqueeCell alloc] initTextCell:@""] autorelease]];
    NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier:@"dur"] autorelease];
    [c2 setWidth:44];
    [trTable addTableColumn:c1]; [trTable addTableColumn:c2];
    [trTable setAllowsMultipleSelection:YES];
    [trTable setDataSource:self]; [trTable setDelegate:self];
    [trTable setTarget:self]; [trTable setDoubleAction:@selector(playClickedTrack:)];
    NSMenu *cm = [[[NSMenu alloc] init] autorelease];
    [[cm addItemWithTitle:@"Играть" action:@selector(playClickedTrack:) keyEquivalent:@""] setTarget:self];
    [[cm addItemWithTitle:@"Скачать…" action:@selector(downloadSelected:) keyEquivalent:@""] setTarget:self];
    [trTable setMenu:cm];
    [plPanel addSubview:DarkScroll(NSMakeRect(141, top, kW - 141, h), trTable)];
    NSView *sep = [[[YMFlipView alloc] initWithFrame:NSMakeRect(140, top, 1, h)] autorelease];
    [plPanel addSubview:sep];
}

/// Панели стоят друг под другом под плеером; окно «выезжает» вниз под их суммарную высоту.
- (void)relayoutAnimated:(BOOL)anim {
    CGFloat y = kPlayerH;
    if (showViz) { [vizView setFrame:NSMakeRect(0, y, kW, kVizH)]; y += kVizH; }
    if (showEQ)  { [eqPanel setFrame:NSMakeRect(0, y, kW, kEqH)]; y += kEqH; }
    if (showPL)  { [plPanel setFrame:NSMakeRect(0, y, kW, kPlH)]; y += kPlH; }
    [vizView setHidden:!showViz]; [eqPanel setHidden:!showEQ]; [plPanel setHidden:!showPL];
    if (showViz) [vizView startAnimating]; else [vizView stopAnimating];
    vizBtn.toggled = showViz; eqBtn.toggled = showEQ;
    plBtn.toggled = showPL; plBtn.chevronUp = showPL;
    [self setWindowHeight:y animate:anim];
}

- (void)toggleViz:(id)s { showViz = !showViz; [self relayoutAnimated:YES]; }
- (void)toggleEQ:(id)s  { showEQ = !showEQ;   [self relayoutAnimated:YES]; }
- (void)togglePL:(id)s  { showPL = !showPL;   [self relayoutAnimated:YES]; }

#pragma mark Эквалайзер
- (void)loadEQSettings {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSArray *g = [d arrayForKey:@"eqGains"];
    for (int i = 0; i < YM_EQ_BANDS && i < (int)[g count]; i++) [YMAudio setGain:[[g objectAtIndex:i] floatValue] forBand:i];
    if ([d objectForKey:@"eqOn"]) [YMAudio setEQEnabled:[d boolForKey:@"eqOn"]];
}
- (void)saveEQSettings {
    NSMutableArray *g = [NSMutableArray array];
    for (int i = 0; i < YM_EQ_BANDS; i++) [g addObject:[NSNumber numberWithFloat:[YMAudio gainForBand:i]]];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:g forKey:@"eqGains"]; [d setBool:[YMAudio eqEnabled] forKey:@"eqOn"];
}
- (void)eqSlider:(YMSlider *)s {
    NSUInteger i = [eqSliders indexOfObject:s];
    if (i == NSNotFound) return;
    float v = (float)[s value];
    if (fabsf(v) < 0.6f) v = 0;       // «магнит» к нулю
    [YMAudio setGain:v forBand:(int)i];
    [self saveEQSettings];
}
- (void)eqToggleOn:(id)s { [YMAudio setEQEnabled:![YMAudio eqEnabled]]; eqOnBtn.toggled = [YMAudio eqEnabled]; [self saveEQSettings]; }
- (void)eqPreset:(YMButton *)b {
    static const float P[5][YM_EQ_BANDS] = {
        {0,0,0,0,0,0,0,0,0,0}, {6,5,4,2,0,0,0,0,0,0}, {5,3,1,-1,-2,0,2,4,5,5},
        {-2,-2,-1,1,3,4,3,1,0,-1}, {0,0,0,0,0,0,2,4,5,6}};
    NSArray *names = [NSArray arrayWithObjects:@"Flat", @"Bass", @"Rock", @"Vocal", @"Treble", nil];
    NSUInteger k = [names indexOfObject:[b title]];
    if (k == NSNotFound) return;
    for (int i = 0; i < YM_EQ_BANDS; i++) {
        [YMAudio setGain:P[k][i] forBand:i];
        YMSlider *s = [eqSliders objectAtIndex:i]; s.value = P[k][i];
    }
    [YMAudio setEQEnabled:YES]; eqOnBtn.toggled = YES;
    [self saveEQSettings];
}

#pragma mark Действия плеера
- (void)toggleWave:(id)s {
    if ([player wave]) { [player stopWave]; [player stop]; } else [player startWave];
}
- (void)playPause:(id)s { [player togglePlayPause]; }
- (void)next:(id)s { [player next]; }
- (void)prev:(id)s { [player previous]; }
- (void)toggleLike:(id)s { [player toggleLike]; }
- (void)seekChanged:(id)s { [player seek:[seek value] * MAX([player duration], 1)]; }

- (void)setStatus:(NSString *)t {
    if (!inMain) return;
    [statusLabel setStringValue:t ?: @""];
    [plStatus setStringValue:t ?: @""];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(clearStatus) object:nil];
    if ([t length]) [self performSelector:@selector(clearStatus) withObject:nil afterDelay:6];
}
- (void)clearStatus { if (!inMain) return; [statusLabel setStringValue:@""]; [plStatus setStringValue:@""]; }

#pragma mark Плейлисты
- (void)loadPlaylists {
    [plStatus setStringValue:@"Загрузка…"];
    YMAPI *a = api;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *e = nil;
        NSArray *list = [a playlists:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (a != api) return;
            [allPlaylists release]; allPlaylists = [list retain];
            [self applyFilter];
            [plStatus setStringValue:list ? @"" : ([e localizedDescription] ?: @"ошибка")];
        });
    });
}

- (void)loadTracksFor:(YMPlaylist *)pl {
    [selectedPlaylist release]; selectedPlaylist = [pl retain];
    searchMode = NO;
    [allTracks release]; allTracks = nil;
    [tracks release]; tracks = nil;
    [trTable reloadData];
    [plStatus setStringValue:@"Загрузка треков…"];
    YMAPI *a = api;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *e = nil;
        NSArray *list = [a tracksOfPlaylist:pl error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (selectedPlaylist != pl || a != api) return;
            [allTracks release]; allTracks = [list retain];
            [self applyFilter];
            [plStatus setStringValue:list ? [NSString stringWithFormat:@"%lu треков", (unsigned long)[list count]] : ([e localizedDescription] ?: @"ошибка")];
        });
    });
}

- (void)playClickedTrack:(id)s {
    NSInteger r = [trTable clickedRow];
    if (r < 0) r = [trTable selectedRow];
    if (r >= 0 && r < (NSInteger)[tracks count]) [player playQueue:tracks start:r];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return t == plTable ? [playlists count] : [tracks count]; }

- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r {
    if (t == plTable) {
        YMPlaylist *p = [playlists objectAtIndex:r];
        return [p trackCount] > 0 ? [NSString stringWithFormat:@"%@ (%ld)", [p title], (long)[p trackCount]] : [p title];
    }
    YMTrack *tr = [tracks objectAtIndex:r];
    if ([[c identifier] isEqualToString:@"title"]) return [NSString stringWithFormat:@"%@ — %@", [tr artist], [tr title]];
    return Fmt([tr duration]);
}

- (void)tableView:(NSTableView *)t willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)c row:(NSInteger)r {
    if (![cell isKindOfClass:[NSTextFieldCell class]]) return;
    BOOL sel = [[t selectedRowIndexes] containsIndex:r];
    NSColor *main = sel ? [NSColor whiteColor] : YM_FG;
    NSColor *sub = sel ? [NSColor colorWithCalibratedWhite:1 alpha:0.8] : YM_DIM;
    [cell setLineBreakMode:NSLineBreakByTruncatingTail];
    if (t == trTable && [[c identifier] isEqualToString:@"title"] && r < (NSInteger)[tracks count]) {
        // название трека — жирным, исполнитель — обычным и приглушённым
        YMTrack *tr = [tracks objectAtIndex:r];
        NSString *full = [NSString stringWithFormat:@"%@  %@", [tr title], [tr artist]];
        NSMutableAttributedString *as = [[[NSMutableAttributedString alloc] initWithString:full] autorelease];
        NSUInteger tl = [[tr title] length];
        [as addAttribute:NSFontAttributeName value:YMFont(11, 0) range:NSMakeRange(0, [full length])];
        [as addAttribute:NSForegroundColorAttributeName value:sub range:NSMakeRange(0, [full length])];
        [as addAttribute:NSFontAttributeName value:YMFont(11, 2) range:NSMakeRange(0, tl)];
        [as addAttribute:NSForegroundColorAttributeName value:main range:NSMakeRange(0, tl)];
        [cell setAttributedStringValue:as];
        return;
    }
    [cell setFont:YMFont(11, t == plTable ? 1 : 0)];
    [cell setTextColor:[[c identifier] isEqualToString:@"dur"] ? sub : main];
}

- (BOOL)tableView:(NSTableView *)t shouldEditTableColumn:(NSTableColumn *)c row:(NSInteger)r { return NO; }

- (void)tableViewSelectionDidChange:(NSNotification *)n {
    if ([n object] != plTable || restoringSelection) return;
    NSInteger r = [plTable selectedRow];
    if (r >= 0 && r < (NSInteger)[playlists count]) [self loadTracksFor:[playlists objectAtIndex:r]];
}

#pragma mark Режим волны
- (NSString *)waveModeTitle:(NSString *)m {
    if ([m isEqualToString:@"favorite"]) return @"Любимое";
    if ([m isEqualToString:@"discover"]) return @"Незнакомое";
    if ([m isEqualToString:@"popular"]) return @"Популярное";
    return @"Любое";
}
- (void)chooseWaveMode:(id)s {
    NSMenu *m = [[[NSMenu alloc] initWithTitle:@""] autorelease];
    NSString *cur = [api waveMode] ?: @"default";
    NSArray *ids = [NSArray arrayWithObjects:@"default", @"favorite", @"discover", @"popular", nil];
    for (NSString *i in ids) {
        NSMenuItem *it = [m addItemWithTitle:[self waveModeTitle:i] action:@selector(setWaveMode:) keyEquivalent:@""];
        [it setTarget:self]; [it setRepresentedObject:i];
        [it setState:[i isEqualToString:cur] ? NSOnState : NSOffState];
    }
    [NSMenu popUpContextMenu:m withEvent:[NSApp currentEvent] forView:modeBtn];
}
- (void)setWaveMode:(NSMenuItem *)it {
    NSString *m = [it representedObject];
    [[NSUserDefaults standardUserDefaults] setObject:m forKey:@"waveMode"];
    api.waveMode = m;
    [modeBtn setTitle:[self waveModeTitle:m]];
    if ([player wave]) [player startWave];      // перезапуск волны в новом режиме
}

#pragma mark Поиск
- (void)applyFilter {
    if (!inMain || !plTable) return;
    NSString *q = [[searchField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *pl = [NSMutableArray array];
    for (YMPlaylist *p in allPlaylists) if (![q length] || [[p title] rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [pl addObject:p];
    [playlists release]; playlists = [pl retain];
    if (!searchMode) {
        NSMutableArray *tr = [NSMutableArray array];
        for (YMTrack *t in allTracks) {
            if (![q length] || [[t title] rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound
                || [[t artist] rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [tr addObject:t];
        }
        [tracks release]; tracks = allTracks ? [tr retain] : nil;
    }
    restoringSelection = YES;
    [plTable reloadData]; [trTable reloadData];
    NSUInteger idx = (selectedPlaylist && !searchMode) ? [playlists indexOfObject:selectedPlaylist] : NSNotFound;
    if (idx != NSNotFound) [plTable selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO];
    restoringSelection = NO;
}
- (void)controlTextDidChange:(NSNotification *)n {
    if ([n object] != searchField) return;
    if (searchMode) searchMode = NO;      // правка текста возвращает локальный фильтр
    [self applyFilter];
}
- (void)searchEnter:(id)s {
    NSString *q = [[searchField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![q length] || !api) { searchMode = NO; [self applyFilter]; return; }
    [plStatus setStringValue:@"Поиск…"];
    YMAPI *a = api;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *e = nil;
        NSArray *list = [a searchTracks:q error:&e];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (a != api || !inMain) return;
            if (!list) { [plStatus setStringValue:[e localizedDescription] ?: @"ошибка поиска"]; return; }
            searchMode = YES;
            [tracks release]; tracks = [list retain];
            [trTable reloadData];
            [plStatus setStringValue:[NSString stringWithFormat:@"Найдено треков: %lu", (unsigned long)[list count]]];
        });
    });
}

#pragma mark Загрузка своих треков в плейлист
- (void)uploadToPlaylist:(id)s {
    YMPlaylist *pl = selectedPlaylist;
    if (!pl || [pl isLikes]) { [self setStatus:@"Выберите свой плейлист слева"]; return; }
    if (uploading || !api) return;
    [NSApp activateIgnoringOtherApps:YES];
    NSOpenPanel *p = [NSOpenPanel openPanel];
    [p setCanChooseFiles:YES]; [p setCanChooseDirectories:NO];
    [p setAllowsMultipleSelection:YES];
    [p setAllowedFileTypes:[NSArray arrayWithObjects:@"mp3", @"m4a", @"flac", @"ogg", @"oga", @"opus", @"wav", @"aac", @"aif", @"aiff", @"wma", @"alac", @"ape", @"wv", nil]];
    [p setPrompt:@"Загрузить"];
    [p setMessage:[NSString stringWithFormat:@"Треки для плейлиста «%@»", [pl title]]];
    if ([p runModal] != NSFileHandlingPanelOKButton || ![[p URLs] count]) return;
    NSMutableArray *paths = [NSMutableArray array];
    for (NSURL *u in [p URLs]) [paths addObject:[u path]];
    uploading = YES;
    YMAPI *a = api;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSUInteger ok = 0; NSString *lastErr = nil;
        for (NSUInteger i = 0; i < [paths count]; i++) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [plStatus setStringValue:[NSString stringWithFormat:@"Загрузка %lu/%lu…", (unsigned long)i + 1, (unsigned long)[paths count]]];
            });
            NSError *e = nil;
            if ([a uploadFile:[paths objectAtIndex:i] toPlaylist:pl error:&e]) ok++; else lastErr = [e localizedDescription];
        }
        [NSThread sleepForTimeInterval:ok ? 6 : 0];      // сервер обрабатывает файл несколько секунд
        NSArray *pls = ok ? [a playlists:nil] : nil;
        NSArray *trs = ok ? [a tracksOfPlaylist:pl error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            uploading = NO;
            if (a != api || !inMain) return;
            if (pls) { [allPlaylists release]; allPlaylists = [pls retain]; }
            if (trs && selectedPlaylist == pl) { [allTracks release]; allTracks = [trs retain]; searchMode = NO; }
            [self applyFilter];
            [self setStatus:ok ? [NSString stringWithFormat:@"Загружено: %lu из %lu", (unsigned long)ok, (unsigned long)[paths count]]
                               : [NSString stringWithFormat:@"Не загружено: %@", lastErr ?: @"ошибка"]];
        });
    });
}

#pragma mark Скачивание
- (void)downloadCurrent:(id)s { YMTrack *t = [player current]; if (t) [self downloadTracks:[NSArray arrayWithObject:t]]; }
- (void)downloadAll:(id)s { if ([tracks count]) [self downloadTracks:tracks]; else [self setStatus:@"Выберите плейлист"]; }
- (void)downloadSelected:(id)s {
    NSMutableIndexSet *rows = [[[trTable selectedRowIndexes] mutableCopy] autorelease];
    NSInteger cr = [trTable clickedRow];
    if (cr >= 0 && ![rows containsIndex:cr]) { [rows removeAllIndexes]; [rows addIndex:cr]; }
    NSArray *list = [tracks objectsAtIndexes:rows];
    if ([list count]) [self downloadTracks:list];
}

- (void)downloadTracks:(NSArray *)list {
    if (![list count] || !api) return;
    if (downloading) { [self setStatus:@"Скачивание уже идёт"]; return; }
    [NSApp activateIgnoringOtherApps:YES];
    NSOpenPanel *p = [NSOpenPanel openPanel];
    [p setCanChooseFiles:NO];
    [p setCanChooseDirectories:YES];
    [p setCanCreateDirectories:YES];
    [p setAllowsMultipleSelection:NO];
    [p setPrompt:@"Скачать сюда"];
    [p setMessage:[NSString stringWithFormat:@"Куда скачать (%lu)?", (unsigned long)[list count]]];
    NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey:@"dlDir"];
    [p setDirectoryURL:[NSURL fileURLWithPath:last ?: [@"~/Music" stringByExpandingTildeInPath]]];
    if ([p runModal] != NSFileHandlingPanelOKButton || ![[p URLs] count]) return;
    NSString *dir = [[[p URLs] objectAtIndex:0] path];
    [[NSUserDefaults standardUserDefaults] setObject:dir forKey:@"dlDir"];

    downloading = YES;
    YMAPI *a = api;
    NSUInteger total = [list count];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSUInteger ok = 0, fail = 0; NSString *lastErr = nil;
        for (NSUInteger i = 0; i < total; i++) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSString *m = [NSString stringWithFormat:@"Скачивание %lu/%lu…", (unsigned long)i + 1, (unsigned long)total];
                [statusLabel setStringValue:m]; [plStatus setStringValue:m];
            });
            NSError *e = nil;
            NSString *path = [a downloadTrack:[list objectAtIndex:i] toDirectory:dir error:&e];
            if (path) ok++; else { fail++; lastErr = [e localizedDescription]; }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            downloading = NO;
            NSString *msg = fail ? [NSString stringWithFormat:@"Скачано %lu, ошибок %lu: %@", (unsigned long)ok, (unsigned long)fail, lastErr ?: @""]
                                 : [NSString stringWithFormat:@"Скачано: %lu", (unsigned long)ok];
            [self setStatus:msg];
            if (ok) [[NSWorkspace sharedWorkspace] selectFile:nil inFileViewerRootedAtPath:dir];
        });
    });
}

#pragma mark Состояние плеера
- (void)playerChanged:(NSNotification *)n {
    if (!inMain || !titleLabel) return;
    YMTrack *t = [player current];
    [titleLabel setStringValue:t ? [t title] : @"Ничего не играет"];
    [artistLabel setStringValue:t ? [t artist] : @""];
    playBtn.icon = [player playing] ? YMIconPause : YMIconPlay;
    waveBtn.toggled = [player wave];
    [waveBtn setTitle:[player wave] ? @"Волна играет" : ([player loading] ? @"Загрузка…" : @"Моя волна")];
    heartBtn.toggled = [player isCurrentLiked];
    heartBtn.enabled = (t != nil); dlBtn.enabled = (t != nil);
    prevBtn.enabled = nextBtn.enabled = playBtn.enabled = (t != nil);
    [timeLabel setStringValue:Fmt([player time])];
    [durLabel setStringValue:Fmt([player duration])];
    if (![seek dragging]) [seek setValue:[player duration] > 0 ? MIN(1.0, [player time] / [player duration]) : 0];
    NSString *err = [player errorText];
    if (err && ![err isEqualToString:shownErr]) { [shownErr release]; shownErr = [err copy]; [self setStatus:err]; }
    else if (!err && shownErr) { [shownErr release]; shownErr = nil; }
    [statusItem setToolTip:t ? [NSString stringWithFormat:@"%@ — %@", [t artist], [t title]] : @"Яндекс Музыка"];

    if (t && ![coverShownFor isEqualToString:[t tid]]) {
        [coverShownFor release]; coverShownFor = [[t tid] copy];
        [cover setImage:nil];
        NSURL *u = [t coverURLWithSize:400];
        NSString *tid = [t tid];
        YMAPI *a = api;
        if (u && a) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                NSData *d = [a loadDataAtURL:u];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (![coverShownFor isEqualToString:tid]) return;     // уже другой трек
                    NSImage *img = d ? [[[NSImage alloc] initWithData:d] autorelease] : nil;
                    [self coverLoaded:img forTrack:t];
                });
            });
        } else {
            [self coverLoaded:nil forTrack:t];
        }
    }
}

/// Обложка пришла (или её нет): картинка, свечение, акцент, иконка дока, уведомление
- (void)coverLoaded:(NSImage *)img forTrack:(YMTrack *)t {
    [coverImage release]; coverImage = [img retain];
    [coverColor release]; coverColor = [(img ? YMDominantColor(img) : nil) retain];
    [cover setImage:img];
    if (coverColor) [YMTheme setCoverAccent:coverColor];
    [glow setGlowColor:coverColor ?: [YMTheme accent] animated:YES];
    [glow setGlowEnabled:(glowOn && img != nil)];
    if ([YMTheme accentIndex] < 0) [self redrawTree:root];       // акцент «по обложке» меняется вместе с треком
    [NSApp setApplicationIconImage:img ? DockIconFromCover(img) : nil];   // обложка вместо иконки в доке
    [self postNotificationForTrack:t image:img];
}

#pragma mark Уведомления
- (void)postNotificationForTrack:(YMTrack *)t image:(NSImage *)img {
    if (!notifyOn || !t) return;
    if (!NSClassFromString(@"NSUserNotificationCenter")) return;      // до 10.8 центра уведомлений нет
    NSUserNotification *n = [[[NSUserNotification alloc] init] autorelease];
    [n setTitle:[t title]];
    [n setSubtitle:[t artist]];
    [n setInformativeText:[[t album] length] ? [t album] : @"Сейчас играет"];
    if (img && [n respondsToSelector:@selector(setContentImage:)]) [n setContentImage:NormalizedImage(img, 256)];   // с 10.9
    // Левая иконка уведомления = значок приложения (а он подменён обложкой). Ставим постоянный логотип.
    NSString *icp = [[NSBundle mainBundle] pathForResource:@"AppIcon" ofType:@"png"];
    NSImage *logo = icp ? [[[NSImage alloc] initWithContentsOfFile:icp] autorelease] : nil;
    if (logo) { @try { [n setValue:NormalizedImage(logo, 128) forKey:@"_identityImage"]; [n setValue:[NSNumber numberWithBool:NO] forKey:@"_identityImageHasBorder"]; } @catch (NSException *ex) {} }
    NSUserNotificationCenter *c = [NSUserNotificationCenter defaultUserNotificationCenter];
    [c removeAllDeliveredNotifications];                              // чтобы не копились
    [c deliverNotification:n];
}

// По умолчанию система НЕ показывает уведомление, пока приложение активно — разрешаем всегда
- (BOOL)userNotificationCenter:(NSUserNotificationCenter *)c shouldPresentNotification:(NSUserNotification *)n { return YES; }
- (void)userNotificationCenter:(NSUserNotificationCenter *)c didActivateNotification:(NSUserNotification *)n { [self showWindow:nil]; }
@end
