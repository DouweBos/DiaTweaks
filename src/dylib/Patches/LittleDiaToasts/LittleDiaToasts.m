// Little Dia Toasts — a DiaTweaks local tweak.
// Dia's own toasts are Swift-only and its popup Copy URL does nothing, so Little Dia only flashed its address text.
// This shows a toast styled like Dia's "Copied Current URL" one instead.

#import "StdPatch/StdPatch.h"
#import "Patches/LittleDia/LittleDia.h"

#define DPDiaPopupController "_TtC5Popup29PlatformPopupWindowController"

extern DPPatch DPLittleDiaToasts;

static const CGFloat DPToastHeight = 38, DPToastGap = 10, DPToastDrop = 8;
static const NSTimeInterval DPToastFade = 0.2, DPToastHold = 1.6;
static char DPToastKey;

@interface DPLittleToast : NSView
@property (nonatomic, strong) NSTextField *label;
@property (nonatomic, strong) NSTimer *hideTimer;
@end

@implementation DPLittleToast

- (instancetype)init {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.wantsLayer = YES;
    self.layer.backgroundColor = [NSColor colorWithSRGBRed:0.17 green:0.29 blue:0.21 alpha:0.97].CGColor;
    self.layer.borderColor = [NSColor colorWithSRGBRed:0.33 green:0.50 blue:0.38 alpha:1].CGColor;
    self.layer.borderWidth = 1;
    self.layer.cornerRadius = DPToastHeight / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.shadowOpacity = 0.3;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, -2);
    self.alphaValue = 0;

    NSImageSymbolConfiguration *symbol = [[NSImageSymbolConfiguration configurationWithPointSize:16 weight:NSFontWeightSemibold]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[
            [NSColor colorWithSRGBRed:0.17 green:0.29 blue:0.21 alpha:1], NSColor.whiteColor ]]];
    NSImageView *icon = [NSImageView imageViewWithImage:[[NSImage imageWithSystemSymbolName:@"checkmark.circle.fill" accessibilityDescription:nil]
                                                           imageWithSymbolConfiguration:symbol]];
    self.label = [NSTextField labelWithString:@""];
    self.label.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    self.label.textColor = NSColor.whiteColor;
    NSStackView *stack = [NSStackView stackViewWithViews:@[ icon, self.label ]];
    stack.spacing = 8;
    stack.edgeInsets = NSEdgeInsetsMake(0, 12, 0, 16);
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
    ]];
    return self;
}

- (void)dealloc { [_hideTimer invalidate]; }

- (NSView *)hitTest:(NSPoint)point { return nil; }

// Just under Little Dia's top bar, centered.
- (NSRect)frameIn:(NSView *)root drop:(CGFloat)drop {
    NSView *bar = DPFindView(root, ^BOOL(NSView *view) { return [view isKindOfClass:objc_getClass(DPDiaPopupBar)]; });
    CGFloat barBottom = bar ? NSMinY([bar convertRect:bar.bounds toView:root]) : NSHeight(root.bounds) - 40;
    CGFloat width = ceil(self.fittingSize.width);
    return NSMakeRect(round(NSMidX(root.bounds) - width / 2), barBottom - DPToastGap - DPToastHeight + drop, width, DPToastHeight);
}

- (void)animateTo:(BOOL)shown in:(NSView *)root completion:(void (^)(void))completion {
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = DPToastFade;
        context.timingFunction = [CAMediaTimingFunction functionWithName:shown ? kCAMediaTimingFunctionEaseOut : kCAMediaTimingFunctionEaseIn];
        self.animator.alphaValue = shown;
        self.animator.frame = [self frameIn:root drop:shown ? 0 : DPToastDrop];
    } completionHandler:completion];
}

- (void)show:(NSString *)message in:(NSView *)root {
    self.label.stringValue = message;
    [self.hideTimer invalidate];
    if (self.superview != root) self.frame = [self frameIn:root drop:DPToastDrop];
    [root addSubview:self positioned:NSWindowAbove relativeTo:nil];
    [self animateTo:YES in:root completion:nil];
    __weak DPLittleToast *weakSelf = self;
    self.hideTimer = [NSTimer scheduledTimerWithTimeInterval:DPToastFade + DPToastHold repeats:NO block:^(NSTimer *timer) {
        [weakSelf animateTo:NO in:root completion:^{
            if (weakSelf.alphaValue == 0) [weakSelf removeFromSuperview];
        }];
    }];
}
@end

static void DPShowLittleToast(NSWindow *window, NSString *message) {
    NSView *root = window.contentView.superview ?: window.contentView;
    DPLittleToast *toast = DPGet(window, &DPToastKey);
    if (!toast) DPSet(window, &DPToastKey, toast = [DPLittleToast new]);
    [toast show:message in:root];
}

static BOOL DPToastsOn(NSWindow *window) { return DPLittleDiaToasts.on && DPLittleDia.on && DPIsLittleDiaWindow(window); }

// Little Dia's own copy runs first; toast only if it actually put something on the pasteboard.
static void DPPopup_copy(NSWindowController *self, SEL _cmd, id sender) {
    NSInteger before = NSPasteboard.generalPasteboard.changeCount;
    DPCallOriginal(DPPopup_copy, self, sender);
    if (!DPToastsOn(self.window) || NSPasteboard.generalPasteboard.changeCount == before) return;
    DPShowLittleToast(self.window, _cmd == NSSelectorFromString(@"copyCurrentURLAsMarkdown:") ? @"Copied URL as Markdown" : @"Copied Current URL");
}

// The toast replaces Little Dia's "Copied…" address-bar text rather than doubling it.
static void DPAddress_setNotice(NSView *self, SEL _cmd, NSString *notice) {
    if (DPToastsOn(self.window) && [notice hasPrefix:@"Copied"]) notice = nil;
    DPCallOriginal(DPAddress_setNotice, self, notice);
}

static void DPInstallLittleDiaToasts(void) {
    DPHook(DPDiaPopupController, NSSelectorFromString(@"copyCurrentURL:"), (IMP)DPPopup_copy);
    DPHook(DPDiaPopupController, NSSelectorFromString(@"copyCurrentURLAsMarkdown:"), (IMP)DPPopup_copy);
    DPHook("DPAddressView", @selector(setNotice:), (IMP)DPAddress_setNotice);
}

DP_PATCH(DPLittleDiaToasts) {
    .key = @"littleDiaToasts",
    .defaultOn = YES,
    .title = @"Little Dia Toasts",
    .detail = @"Show Dia’s \"Copied Current URL\" toast in Little Dia instead of flashing the address.",
    .symbol = @"checkmark.circle",
    .tint = @"systemMintColor",
    .order = 104,
    .section = @"Links",
    .requires = @"littleDia",
    .install = DPInstallLittleDiaToasts,
};
