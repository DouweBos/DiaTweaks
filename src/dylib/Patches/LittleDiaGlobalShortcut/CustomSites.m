// Sites the user adds for tab-to-search in the floating bar, edited in the tweak's Settings rows.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"
#import "Settings/Settings.h"

NSString *const DPBarCustomSitesKey = @"littleDiaCustomSites";

static NSString *DPCustomSitesText(void) {
    id saved = [DPSettingsDefaults() objectForKey:DPBarCustomSitesKey];
    return [saved isKindOfClass:NSString.class] ? saved : @"";
}

// One site per line: "Name, https://site.com/search?q=%s". The name is optional; # starts a comment.
static NSArray<NSDictionary *> *DPParseCustomSites(NSString *text, NSString **problem) {
    NSMutableArray *engines = [NSMutableArray new];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!line.length || [line hasPrefix:@"#"]) continue;
        NSString *name = nil, *url = line;
        NSRange comma = [line rangeOfString:@","];
        if (comma.location != NSNotFound && ![[line substringToIndex:comma.location] containsString:@"://"]) {
            name = [[line substringToIndex:comma.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            url = [[line substringFromIndex:NSMaxRange(comma)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        }
        url = [url stringByReplacingOccurrencesOfString:@"%s" withString:@"{searchTerms}"];
        NSString *host = [NSURL URLWithString:[url stringByReplacingOccurrencesOfString:@"{searchTerms}" withString:@"x"]].host.lowercaseString;
        NSString *bad = nil;
        if (![url hasPrefix:@"https://"] && ![url hasPrefix:@"http://"]) bad = @"doesn’t start with https://";
        else if (![url containsString:@"{searchTerms}"]) bad = @"has no %s where the search goes";
        else if (!host.length) bad = @"isn’t a valid address";
        if (bad) {
            if (problem && !*problem) *problem = [NSString stringWithFormat:@"“%@” %@", line, bad];
            continue;
        }
        if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
        [engines addObject:@{@"name" : name.length ? name : host, @"keyword" : host, @"host" : host, @"url" : url}];
    }
    return engines;
}

NSArray<NSDictionary *> *DPBarCustomEngines(void) { return DPParseCustomSites(DPCustomSitesText(), nil); }

NSString *DPBarCustomSitesProblem(NSString *text) {
    NSString *problem = nil;
    DPParseCustomSites(text, &problem);
    return problem;
}

@interface DPCustomSitesRow : NSStackView <NSTextViewDelegate>
@property (nonatomic) NSTextView *text;
@property (nonatomic) NSTextField *status;
@end

@implementation DPCustomSitesRow

- (instancetype)init {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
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
    _text.accessibilityLabel = @"Custom search sites";
    _text.string = DPCustomSitesText();
    _text.delegate = self;

    _status = DPLabel(@"", 11, NSFontWeightRegular, NSColor.secondaryLabelColor);
    _status.lineBreakMode = NSLineBreakByWordWrapping;
    _status.maximumNumberOfLines = 0;
    [_status setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    [self setViews:@[ DPLabel(@"Custom Search Sites", 13, NSFontWeightRegular, NSColor.labelColor), scroll, _status ] inGravity:NSStackViewGravityTop];
    [scroll.widthAnchor constraintEqualToAnchor:self.widthAnchor].active = YES;
    [scroll.heightAnchor constraintEqualToConstant:76].active = YES;
    [_status.widthAnchor constraintEqualToAnchor:self.widthAnchor].active = YES;
    [self refresh];
    return self;
}

- (void)dealloc { _text.delegate = nil; }

- (void)refresh {
    NSString *problem = DPBarCustomSitesProblem(_text.string ?: @"");
    _status.stringValue = problem ?: @"One per line, like “Name, https://site.com/search?q=%s”. Type the site in the bar, then press Tab to search it.";
    _status.textColor = problem ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
}

- (void)save {
    NSString *text = [_text.string ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([text isEqualToString:DPCustomSitesText()]) return;
    if (text.length) [DPSettingsDefaults() setObject:text forKey:DPBarCustomSitesKey];
    else [DPSettingsDefaults() removeObjectForKey:DPBarCustomSitesKey];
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

NSArray<NSView *> *DPBarCustomSitesRows(void) { return @[ [DPCustomSitesRow new] ]; }
