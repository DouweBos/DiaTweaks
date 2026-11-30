#import "Patches/LittleDiaExtras/Extras.h"
#import "Settings/Settings.h"

NSString *DPTextListText(NSString *key) {
    id saved = [DPSettingsDefaults() objectForKey:key];
    return [saved isKindOfClass:NSString.class] ? saved : @"";
}

NSArray<NSString *> *DPTextListLines(NSString *text) {
    NSMutableArray *lines = [NSMutableArray new];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (line.length && ![line hasPrefix:@"#"]) [lines addObject:line];
    }
    return lines;
}

@interface DPTextListView : NSStackView <NSTextViewDelegate>
@property (nonatomic, copy) NSString *key, *help;
@property (nonatomic) NSString *(*problem)(NSString *text);
@property (nonatomic) NSTextView *text;
@property (nonatomic) NSTextField *status;
@end

@implementation DPTextListView

- (instancetype)initWithKey:(NSString *)key title:(NSString *)title help:(NSString *)help {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _key = key;
    _help = help;
    self.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.alignment = NSLayoutAttributeLeading;
    self.spacing = 6;

    NSScrollView *scroll = [NSTextView scrollableTextView];
    scroll.borderType = NSBezelBorder;
    _text = scroll.documentView;
    _text.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    _text.richText = _text.automaticQuoteSubstitutionEnabled = _text.automaticDashSubstitutionEnabled = NO;
    _text.automaticLinkDetectionEnabled = _text.continuousSpellCheckingEnabled = _text.automaticTextReplacementEnabled = NO;
    _text.allowsUndo = YES;
    _text.textContainerInset = NSMakeSize(2, 4);
    _text.accessibilityLabel = title;
    _text.string = DPTextListText(key);
    _text.delegate = self;

    _status = DPLabel(@"", 11, NSFontWeightRegular, NSColor.secondaryLabelColor);
    _status.lineBreakMode = NSLineBreakByWordWrapping;
    _status.maximumNumberOfLines = 0;
    [_status setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    [self setViews:@[ DPLabel(title, 13, NSFontWeightRegular, NSColor.labelColor), scroll, _status ] inGravity:NSStackViewGravityTop];
    [scroll.widthAnchor constraintEqualToAnchor:self.widthAnchor].active = YES;
    [scroll.heightAnchor constraintEqualToConstant:76].active = YES;
    [_status.widthAnchor constraintEqualToAnchor:self.widthAnchor].active = YES;
    return self;
}

- (void)dealloc { _text.delegate = nil; }

- (void)refresh {
    NSString *problem = self.problem ? self.problem(_text.string ?: @"") : nil;
    _status.stringValue = problem ?: self.help;
    _status.textColor = problem ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
}

- (void)save {
    NSString *text = [_text.string ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([text isEqualToString:DPTextListText(_key)]) return;
    if (text.length) [DPSettingsDefaults() setObject:text forKey:_key];
    else [DPSettingsDefaults() removeObjectForKey:_key];
}

- (void)textDidChange:(NSNotification *)note { [self refresh]; }
- (void)textDidEndEditing:(NSNotification *)note { [self save]; }

- (void)viewWillMoveToWindow:(NSWindow *)window {
    if (!window) [self save];
    [super viewWillMoveToWindow:window];
}

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)command {
    if (command == @selector(insertTab:)) return [textView.window selectNextKeyView:textView], YES;
    if (command == @selector(insertBacktab:)) return [textView.window selectPreviousKeyView:textView], YES;
    return NO;
}

@end

NSView *DPTextListRow(NSString *key, NSString *title, NSString *help, NSString *(*problem)(NSString *text)) {
    DPTextListView *row = [[DPTextListView alloc] initWithKey:key title:title help:help];
    row.problem = problem;
    [row refresh];
    return row;
}
