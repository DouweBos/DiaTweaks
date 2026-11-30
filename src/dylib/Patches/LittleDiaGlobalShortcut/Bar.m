// The floating command bar: a non-activating panel, so it takes typing over the current app without activating Dia
// (which would raise every Dia window). Picking a result grows the panel into the Little Dia window that opens there.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"

static const CGFloat DPWidth = 560, DPHeaderHeight = 64, DPRowHeight = 50, DPListInset = 8;

@class DPBar;

@interface DPBarPanel : NSPanel
@end

@implementation DPBarPanel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@interface DPBarBackground : NSVisualEffectView
@end

@implementation DPBarBackground
- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateBorder];
}

- (void)updateBorder {
    self.wantsLayer = YES;
    self.layer.cornerRadius = 14;
    self.layer.masksToBounds = YES;
    self.layer.borderWidth = 1;
    __block NSColor *border;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        border = [NSColor.separatorColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    }];
    self.layer.borderColor = border.CGColor;
}
@end

// A label on a rounded fill: the keyword chip and the "Tab" key cap.
@interface DPBarPill : NSView
@property (nonatomic, strong) NSTextField *label;
@property (nonatomic, strong) NSColor *fill;
@end

@implementation DPBarPill
- (instancetype)initWithFont:(NSFont *)font {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _label = [NSTextField labelWithString:@""];
    _label.font = font;
    [self addSubview:_label];
    return self;
}

- (void)setText:(NSString *)text {
    self.label.stringValue = text;
    [self.label sizeToFit];
    NSSize size = self.label.frame.size;
    [self setFrameSize:NSMakeSize(ceil(size.width) + 16, 26)];
    self.label.frameOrigin = NSMakePoint(8, round((26 - size.height) / 2));
}

- (void)drawRect:(NSRect)dirty {
    [self.fill setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:6 yRadius:6] fill];
}
@end

@interface DPBarRow : NSView
@property (nonatomic, strong) DPBarItem *item;
@property (nonatomic, weak) DPBar *owner;
@property (nonatomic) NSUInteger index;
@property (nonatomic) BOOL selected;
@property (nonatomic, strong) NSImageView *icon;
@property (nonatomic, strong) NSTextField *text;
@end

@interface DPBar : NSObject <NSTextFieldDelegate, NSWindowDelegate>
@property (nonatomic, strong) DPBarPanel *panel;
@property (nonatomic, strong) NSView *header, *divider, *list, *sheet;
@property (nonatomic, strong) NSImageView *icon;
@property (nonatomic, strong) NSTextField *field, *accessory;
@property (nonatomic, strong) DPBarPill *chip, *keycap;
@property (nonatomic, strong) NSArray<DPBarItem *> *items;
@property (nonatomic, strong) NSMutableArray<DPBarRow *> *rows;
@property (nonatomic) NSUInteger selected, generation;
@property (nonatomic, copy) NSString *typed;
@property (nonatomic, strong) NSDictionary *engine, *candidate;  // keyword mode / what Tab would enter
@property (nonatomic) NSPoint anchor;  // top-left; the bar grows downward from here
@property (nonatomic) NSPoint restingMouse;  // where the pointer was when the rows were last rebuilt
@property (nonatomic) BOOL fresh, morphing;
@property (nonatomic, strong) NSTimer *veil;
@property (nonatomic, strong) NSHashTable<NSWindow *> *known, *veiled;
- (void)select:(NSUInteger)index;
- (void)openRow:(NSUInteger)index;
@end

@implementation DPBarRow

- (instancetype)initWithItem:(DPBarItem *)item {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _item = item;
    _icon = [[NSImageView alloc] initWithFrame:NSMakeRect(14, 15, 20, 20)];
    _icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    _icon.image = item.icon ?: [NSImage imageWithSystemSymbolName:item.symbol ?: @"globe" accessibilityDescription:nil];
    _text = [NSTextField labelWithString:@""];
    _text.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_icon];
    [self addSubview:_text];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                       options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect
                                                         owner:self
                                                      userInfo:nil]];
    if (!item.icon && !item.symbol && item.url) {
        __weak DPBarRow *weakSelf = self;
        DPBarIcon(item.url, ^(NSImage *image) {
            if (image && weakSelf.item == item) weakSelf.icon.image = item.icon = image;
        });
    }
    return self;
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    NSColor *primary = selected ? NSColor.whiteColor : NSColor.labelColor;
    NSColor *secondary = selected ? [NSColor colorWithWhite:1 alpha:0.7] : NSColor.secondaryLabelColor;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:self.item.title ?: @""
            attributes:@{NSFontAttributeName : [NSFont systemFontOfSize:15 weight:NSFontWeightMedium], NSForegroundColorAttributeName : primary}];
    if (self.item.detail.length)
        [text appendAttributedString:[[NSAttributedString alloc]
                                         initWithString:[@" — " stringByAppendingString:self.item.detail]
                                             attributes:@{NSFontAttributeName : [NSFont systemFontOfSize:15], NSForegroundColorAttributeName : secondary}]];
    self.text.attributedStringValue = text;
    self.icon.contentTintColor = self.item.icon ? nil : secondary;
    self.needsDisplay = YES;
}

- (void)layout {
    [super layout];
    self.text.frame = NSMakeRect(46, round((NSHeight(self.bounds) - 20) / 2), NSWidth(self.bounds) - 46 - 14, 20);
}

- (void)drawRect:(NSRect)dirty {
    if (!self.selected) return;
    [NSColor.controlAccentColor setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:10 yRadius:10] fill];
}

// Rows are rebuilt under a resting pointer on every keystroke; only a real mouse move should steal the selection.
- (void)mouseEntered:(NSEvent *)event {
    if (NSEqualPoints(NSEvent.mouseLocation, self.owner.restingMouse)) return;
    [self.owner select:self.index];
}
- (void)mouseDown:(NSEvent *)event { [self.owner openRow:self.index]; }
@end

static DPBar *gBar;

@implementation DPBar

- (void)makePanel {
    DPBarPanel *panel = [[DPBarPanel alloc] initWithContentRect:NSMakeRect(0, 0, DPWidth, DPHeaderHeight)
                                                      styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                        backing:NSBackingStoreBuffered
                                                          defer:NO];
    panel.level = NSStatusWindowLevel;
    panel.hidesOnDeactivate = NO;  // Dia is never active while the bar is up.
    panel.hasShadow = YES;
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                               NSWindowCollectionBehaviorTransient;
    panel.delegate = self;

    DPBarBackground *background = [[DPBarBackground alloc] initWithFrame:NSMakeRect(0, 0, DPWidth, DPHeaderHeight)];
    background.material = NSVisualEffectMaterialHUDWindow;
    background.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    background.state = NSVisualEffectStateActive;
    background.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [background updateBorder];

    // Stands in for the page while the bar grows into Little Dia.
    self.sheet = [[NSView alloc] initWithFrame:background.bounds];
    self.sheet.wantsLayer = YES;
    self.sheet.layer.backgroundColor = NSColor.textBackgroundColor.CGColor;
    self.sheet.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.sheet.alphaValue = 0;

    self.header = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, DPWidth, DPHeaderHeight)];
    self.header.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.icon = [[NSImageView alloc] initWithFrame:NSMakeRect(20, 21, 22, 22)];
    self.icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    self.chip = [[DPBarPill alloc] initWithFont:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]];
    self.chip.fill = [NSColor.controlAccentColor colorWithAlphaComponent:0.35];
    self.field = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.field.bezeled = NO;
    self.field.drawsBackground = NO;
    self.field.focusRingType = NSFocusRingTypeNone;
    self.field.font = [NSFont systemFontOfSize:20];
    self.field.delegate = self;
    self.field.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    self.accessory = [NSTextField labelWithString:@""];
    self.accessory.font = [NSFont systemFontOfSize:15];
    self.accessory.textColor = NSColor.secondaryLabelColor;
    self.keycap = [[DPBarPill alloc] initWithFont:[NSFont systemFontOfSize:14 weight:NSFontWeightMedium]];
    self.keycap.fill = [NSColor.labelColor colorWithAlphaComponent:0.1];
    [self.keycap setText:@"Tab"];
    for (NSView *view in @[ self.icon, self.chip, self.field, self.accessory, self.keycap ]) [self.header addSubview:view];

    self.divider = [[NSView alloc] initWithFrame:NSZeroRect];
    self.divider.wantsLayer = YES;
    self.divider.layer.backgroundColor = [NSColor.labelColor colorWithAlphaComponent:0.1].CGColor;
    self.divider.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.list = [[NSView alloc] initWithFrame:NSZeroRect];
    self.list.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;

    for (NSView *view in @[ self.list, self.divider, self.sheet, self.header ]) [background addSubview:view];
    panel.contentView = background;
    panel.initialFirstResponder = self.field;
    self.panel = panel;
    self.rows = [NSMutableArray new];
}

#pragma mark Layout

- (void)layoutHeader {
    BOOL keyword = self.engine != nil, offer = !keyword && self.candidate != nil;
    self.chip.hidden = !keyword;
    self.accessory.hidden = self.keycap.hidden = !offer;
    CGFloat x = 54, right = DPWidth - 18;
    if (keyword) {
        [self.chip setText:self.engine[@"name"]];
        self.chip.frameOrigin = NSMakePoint(x, 19);
        x = NSMaxX(self.chip.frame) + 8;
    }
    if (offer) {
        self.accessory.stringValue = [NSString stringWithFormat:@"Search %@", self.candidate[@"name"]];
        [self.accessory sizeToFit];
        self.keycap.frameOrigin = NSMakePoint(right - NSWidth(self.keycap.frame), 19);
        self.accessory.frameOrigin = NSMakePoint(NSMinX(self.keycap.frame) - 8 - NSWidth(self.accessory.frame),
                                                 round(32 - NSHeight(self.accessory.frame) / 2));
        right = NSMinX(self.accessory.frame) - 12;
    }
    self.field.frame = NSMakeRect(x, 18, right - x, 28);
    self.field.placeholderString = keyword ? [NSString stringWithFormat:@"Search %@…", self.engine[@"name"]] : @"Search or Enter URL…";
}

- (void)layoutPanel {
    NSUInteger count = self.items.count;
    CGFloat listHeight = count ? DPListInset * 2 + count * DPRowHeight : 0;
    CGFloat height = DPHeaderHeight + (count ? 1 + listHeight : 0);
    [self.panel setFrame:NSMakeRect(self.anchor.x, self.anchor.y - height, DPWidth, height) display:YES];
    self.header.frame = NSMakeRect(0, height - DPHeaderHeight, DPWidth, DPHeaderHeight);
    self.divider.frame = NSMakeRect(16, height - DPHeaderHeight - 1, DPWidth - 32, 1);
    self.divider.hidden = !count;
    self.list.frame = NSMakeRect(0, 0, DPWidth, listHeight);
    self.restingMouse = NSEvent.mouseLocation;
    [self.rows makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [self.rows removeAllObjects];
    for (NSUInteger i = 0; i < count; i++) {
        DPBarRow *row = [[DPBarRow alloc] initWithItem:self.items[i]];
        row.owner = self;
        row.index = i;
        row.frame = NSMakeRect(DPListInset, listHeight - DPListInset - (i + 1) * DPRowHeight, DPWidth - DPListInset * 2, DPRowHeight);
        row.selected = i == self.selected;
        [self.list addSubview:row];
        [self.rows addObject:row];
    }
    [self layoutHeader];
}

- (void)setItems:(NSArray<DPBarItem *> *)items {
    _items = items;
    self.selected = 0;
    [self layoutPanel];
}

- (void)select:(NSUInteger)index {
    if (index >= self.rows.count) return;
    self.selected = index;
    for (DPBarRow *row in self.rows) row.selected = row.index == index;
}

#pragma mark Showing

- (void)show {
    if (!self.panel) [self makePanel];
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *each in NSScreen.screens)
        if (NSMouseInRect(NSEvent.mouseLocation, each.frame, NO)) screen = each;
    NSRect visible = screen.visibleFrame;
    self.anchor = NSMakePoint(round(NSMidX(visible) - DPWidth / 2), round(NSMaxY(visible) - NSHeight(visible) * 0.22));
    self.engine = self.candidate = nil;
    self.typed = @"";
    self.fresh = YES;
    self.field.stringValue = @"";
    self.icon.image = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil];
    self.icon.contentTintColor = NSColor.secondaryLabelColor;
    self.items = @[];
    self.panel.alphaValue = 1;
    [self.panel makeKeyAndOrderFront:nil];
    [self.panel makeFirstResponder:self.field];
    [self refresh:YES];
}

- (void)close {
    if (self.morphing) return;
    self.generation++;
    [self.panel orderOut:nil];
}

- (BOOL)visible { return self.panel.visible; }

#pragma mark Suggestions

- (void)refresh:(BOOL)preventInline {
    NSUInteger generation = ++self.generation;
    __weak DPBar *weakSelf = self;
    NSString *typed = self.typed;
    BOOL fresh = self.fresh;
    self.fresh = NO;

    if (self.engine) {
        NSDictionary *engine = self.engine;
        if (!typed.length) return (void)(self.items = @[]);
        DPBarItem *search = [DPBarItem new];
        search.title = typed;
        search.detail = [NSString stringWithFormat:@"Search %@", engine[@"name"]];
        search.symbol = @"magnifyingglass";
        search.url = DPBarEngineURL(engine, typed);
        self.items = @[ search ];
        // The default engine's query suggestions, sent to this site instead.
        DPBarSuggest(typed, YES, fresh, ^(NSArray<DPBarItem *> *items, NSString *inlineCompletion) {
            DPBar *bar = weakSelf;
            if (!bar || generation != bar.generation) return;
            NSMutableArray *rows = [NSMutableArray arrayWithObject:search];
            for (DPBarItem *item in items) {
                if (![item.symbol isEqualToString:@"magnifyingglass"] || [item.title caseInsensitiveCompare:typed] == NSOrderedSame) continue;
                if ([item.title rangeOfString:typed options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
                DPBarItem *query = [DPBarItem new];
                query.title = item.title;
                query.symbol = @"magnifyingglass";
                query.url = DPBarEngineURL(engine, item.title);
                [rows addObject:query];
            }
            bar.items = rows;
        });
        return;
    }

    if (!typed.length) {
        self.candidate = nil;
        DPBarTopSites(^(NSArray<DPBarItem *> *items, NSString *inlineCompletion) {
            DPBar *bar = weakSelf;
            if (bar && generation == bar.generation) bar.items = items;
        });
        self.items = @[];
        return;
    }

    NSString *answer = DPBarCalculate(typed);
    DPBarItem *calculation = nil;
    if (answer) {
        calculation = [DPBarItem new];
        calculation.title = [@"= " stringByAppendingString:answer];
        calculation.detail = @"Copy";
        calculation.symbol = @"equal.circle";
        calculation.clipboardText = answer;
        self.items = @[ calculation ];
    }
    DPBarSuggest(typed, preventInline, fresh, ^(NSArray<DPBarItem *> *items, NSString *inlineCompletion) {
        DPBar *bar = weakSelf;
        if (!bar || generation != bar.generation) return;
        if (calculation) {
            // Dia suggests "2+2 = 4" too, but as a search; the answer row already says it.
            NSString *same = [@" = " stringByAppendingString:answer];
            NSPredicate *notSame = [NSPredicate predicateWithBlock:^BOOL(DPBarItem *item, id bindings) { return ![item.title hasSuffix:same]; }];
            items = [@[ calculation ] arrayByAddingObjectsFromArray:[items filteredArrayUsingPredicate:notSame]];
        }
        NSTextView *editor = (NSTextView *)bar.field.currentEditor;
        if (!preventInline && !calculation && inlineCompletion && [editor.string isEqualToString:typed]) {
            editor.string = [typed stringByAppendingString:inlineCompletion];
            editor.selectedRange = NSMakeRange(typed.length, inlineCompletion.length);
        }
        bar.candidate = DPBarEngineFor(typed, editor.string);
        bar.items = items;
    });
}

- (void)enterKeyword:(NSDictionary *)engine {
    self.engine = engine;
    self.candidate = nil;
    self.typed = @"";
    self.field.stringValue = @"";
    self.icon.image = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil];
    NSURL *site = [NSURL URLWithString:[@"https://" stringByAppendingString:engine[@"host"]]];
    __weak DPBar *weakSelf = self;
    DPBarIcon(site, ^(NSImage *image) {
        if (image && weakSelf.engine == engine) {
            weakSelf.icon.image = image;
            weakSelf.icon.contentTintColor = nil;
        }
    });
    [self refresh:YES];
    [self layoutHeader];
}

- (void)leaveKeyword {
    NSString *host = self.engine[@"host"];
    self.engine = nil;
    self.icon.image = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil];
    self.icon.contentTintColor = NSColor.secondaryLabelColor;
    self.field.stringValue = host ?: @"";
    self.typed = self.field.stringValue;
    ((NSTextView *)self.field.currentEditor).selectedRange = NSMakeRange(self.typed.length, 0);
    [self refresh:YES];
    [self layoutHeader];
}

#pragma mark Typing

- (void)controlTextDidChange:(NSNotification *)note {
    if (self.morphing) return;
    NSString *text = self.field.stringValue;
    // "github.com " enters keyword mode, like Tab.
    if (!self.engine && [text hasSuffix:@" "]) {
        NSString *word = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSDictionary *engine = DPBarEngineWithKeyword(word);
        if (engine && ![word containsString:@" "]) return [self enterKeyword:engine];
    }
    BOOL deleted = text.length <= self.typed.length;
    self.typed = text;
    [self refresh:deleted];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)command {
    if (self.morphing) return YES;
    if (command == @selector(insertNewline:)) return [self submit], YES;
    if (command == @selector(moveDown:)) return [self select:MIN(self.selected + 1, self.rows.count - 1)], YES;
    if (command == @selector(moveUp:)) return [self select:self.selected ? self.selected - 1 : 0], YES;
    if (command == @selector(insertTab:)) {
        if (self.candidate) return [self enterKeyword:self.candidate], YES;
        // Accept the inline completion.
        textView.selectedRange = NSMakeRange(textView.string.length, 0);
        self.typed = textView.string;
        return YES;
    }
    if (command == @selector(cancelOperation:)) {
        if (self.engine) [self leaveKeyword];
        else [self close];
        return YES;
    }
    if (command == @selector(deleteBackward:) && self.engine && !textView.string.length) return [self leaveKeyword], YES;
    return NO;
}

- (void)windowDidResignKey:(NSNotification *)notification {
    [self close];
}

#pragma mark Opening

- (void)submit {
    if (self.selected < self.items.count) return [self openRow:self.selected];
    NSString *text = [self.field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURL *url = !text.length ? nil : self.engine ? DPBarEngineURL(self.engine, text) : (DPAddressURL(text) ?: DPLittleDiaSearchURL(text));
    if (!url) return NSBeep();
    [self morphInto:url];
}

- (void)openRow:(NSUInteger)index {
    if (!self.morphing && index < self.items.count && self.items[index].clipboardText) {
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:self.items[index].clipboardText forType:NSPasteboardTypeString];
        return [self close];
    }
    if (self.morphing || index >= self.items.count || !self.items[index].url) return;
    [self morphInto:self.items[index].url];
}

// Chromium shows the new window, slightly larger than asked, well before the bar finishes growing over it;
// keep any new window invisible until Little Dia has claimed and sized it.
- (void)veilNewWindows {
    self.known = [NSHashTable weakObjectsHashTable];
    self.veiled = [NSHashTable weakObjectsHashTable];
    for (NSWindow *window in NSApp.windows) [self.known addObject:window];
    __weak DPBar *weakSelf = self;
    self.veil = [NSTimer timerWithTimeInterval:1.0 / 120 repeats:YES block:^(NSTimer *timer) {
        DPBar *bar = weakSelf;
        for (NSWindow *window in NSApp.windows) {
            if ([bar.known containsObject:window] || window == bar.panel || !window.visible || window.level != NSNormalWindowLevel) continue;
            [bar.known addObject:window];
            [bar.veiled addObject:window];
            window.alphaValue = 0;
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:self.veil forMode:NSRunLoopCommonModes];
}

- (void)unveil {
    [self.veil invalidate];
    self.veil = nil;
    for (NSWindow *window in self.veiled) window.alphaValue = 1;
    [self.veiled removeAllObjects];
}

- (void)resetAfterMorph {
    [self unveil];
    self.morphing = NO;
    self.panel.alphaValue = 1;
    self.list.alphaValue = self.divider.alphaValue = 1;
    self.sheet.alphaValue = 0;
    self.field.editable = YES;
}

- (void)morphInto:(NSURL *)url {
    // Taken while the other app is still in front, so only the Little Dia window comes up over it.
    NSDictionary *noted = DPNoteStackForLink();
    NSRect from = self.panel.frame, to = DPBarLittleDiaFrame();
    __weak DPBar *weakSelf = self;
    if (DPLittleDiaReady()) [self veilNewWindows];
    BOOL opened = DPLittleDiaReady() && DPBarOpenFramed(url, to, noted, ^{ [weakSelf morphMissed:from]; }, ^(NSWindow *window) { [weakSelf morphClaimed]; });
    if (!opened) {
        [self unveil];
        [self close];
        DPOpenLinkInLittleDia(url);
        return;
    }
    self.morphing = YES;
    self.generation++;
    self.field.editable = NO;
    self.field.stringValue = url.host ?: url.absoluteString;
    self.candidate = nil;
    [self layoutHeader];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = 0.3;
        context.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1];
        [self.panel.animator setFrame:to display:YES];
        self.list.animator.alphaValue = 0;
        self.divider.animator.alphaValue = 0;
        self.sheet.animator.alphaValue = 1;
    }];
}

// The panel sits above the real window at the same frame; reveal it once Little Dia's 300 ms frame reassert is done.
- (void)morphClaimed {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [self unveil];  // Sized by now, and still fully under the bar.
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.15;
            self.panel.animator.alphaValue = 0;
        } completionHandler:^{
            [self.panel orderOut:nil];
            [self resetAfterMorph];
        }];
    });
}

- (void)morphMissed:(NSRect)from {
    [self unveil];
    NSBeep();
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = 0.2;
        [self.panel.animator setFrame:from display:YES];
        self.list.animator.alphaValue = 1;
        self.divider.animator.alphaValue = 1;
        self.sheet.animator.alphaValue = 0;
    } completionHandler:^{
        [self resetAfterMorph];
        self.field.stringValue = self.typed ?: @"";
        [self.panel makeKeyAndOrderFront:nil];
        [self.panel makeFirstResponder:self.field];
    }];
}

@end

void DPToggleFloatingBar(void) {
    gBar = gBar ?: [DPBar new];
    if (gBar.morphing) return;
    if (gBar.visible) [gBar close];
    else [gBar show];
}

void DPCloseFloatingBar(void) { [gBar close]; }

BOOL DPFloatingBarVisible(void) { return gBar.visible; }
