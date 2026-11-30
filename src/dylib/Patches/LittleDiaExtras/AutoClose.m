// Closes Little Dia windows left unused for a while, like Little Arc's auto-archive, and reopens closed ones with a shortcut.

#import "Patches/LittleDiaExtras/Extras.h"
#import <Carbon/Carbon.h>

static char DPUnusedSinceKey;
static NSMutableArray<NSString *> *gClosed;
static NSTimer *gTimer;
static id gReopenMonitor;
static const NSUInteger DPClosedKept = 20;

#pragma mark Closing unused windows

static NSTimeInterval DPCloseAfter(void) {
    NSTimeInterval hours = [DPChoice(&DPLittleDiaAutoClose) doubleValue];
    return (hours > 0 ? hours : 6) * 3600;
}

static BOOL DPPlaysAudio(NSWindow *window) {
    id page = DPLittleDiaPage(window);
    return [page respondsToSelector:@selector(isAudible)] && DPMsgBool(page, @selector(isAudible));
}

static void DPCloseUnused(void) {
    NSDate *now = [NSDate date];
    for (NSWindow *window in [NSApp.windows copy]) {
        if (!DPLittleDiaLive(window) || window.isKeyWindow || (window.styleMask & NSWindowStyleMaskFullScreen)) continue;
        NSDate *since = DPGet(window, &DPUnusedSinceKey);
        if (!since || DPPlaysAudio(window)) {
            DPSet(window, &DPUnusedSinceKey, now);  // Counts from when it was last seen in use.
            continue;
        }
        if ([now timeIntervalSinceDate:since] >= DPCloseAfter()) [window performClose:nil];  // As Escape does, so Chromium closes it.
    }
}

static void DPApplyAutoClose(DPPatch *patch) {
    BOOL on = DPLittleDia.on && patch->on;
    if (on == (gTimer != nil)) return;
    if (!on) {
        [gTimer invalidate];
        gTimer = nil;
        return;
    }
    gTimer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer) { DPCloseUnused(); }];
    gTimer.tolerance = 30;
}

static NSMenu *DPAutoCloseChoices(void) {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Close After"];
    NSArray *choices = @[ @[ @"1 Hour", @"1" ], @[ @"6 Hours", @"6" ], @[ @"12 Hours", @"12" ], @[ @"1 Day", @"24" ] ];
    for (NSArray *choice in choices) [menu addItemWithTitle:choice[0] action:nil keyEquivalent:@""].representedObject = choice[1];
    return menu;
}

#pragma mark Reopening

void DPNoteClosedLittleDia(NSWindow *window) {
    if (!DPIsLittleDiaWindow(window) || DPLittleDiaPromoted(window)) return;
    NSString *address = DPLittleDiaURL(window);
    NSURL *url = address ? [NSURL URLWithString:address] : nil;
    if (!DPIsWebURL(url)) return;
    [gClosed removeObject:address];
    [gClosed addObject:address];
    if (gClosed.count > DPClosedKept) [gClosed removeObjectAtIndex:0];
}

static NSDictionary *DPDefaultReopenShortcut(void) {
    return @{ @"keyCode" : @(kVK_ANSI_T), @"modifiers" : @(NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand), @"key" : @"T" };
}

static BOOL DPReopen(void) {
    NSString *address = gClosed.lastObject;
    if (!address || !DPLittleDiaReady()) return NO;
    [gClosed removeLastObject];
    DPOpenLinkInLittleDia([NSURL URLWithString:address]);
    return YES;
}

static void DPApplyReopen(DPPatch *patch) {
    DPSyncMonitor(&gReopenMonitor, DPLittleDia.on && patch->on, NSEventMaskKeyDown, ^NSEvent *(NSEvent *event) {
        if (event.isARepeat || !DPShortcutMatches(event, &DPLittleDiaReopen)) return event;
        if (!DPReopen()) NSBeep();
        return nil;
    });
}

static void DPInstallReopen(void) { DPApplyReopen(&DPLittleDiaReopen); }

static void DPInstallAutoClose(void) {
    gClosed = [NSMutableArray array];
    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        if (DPLittleDiaLive(note.object)) DPSet(note.object, &DPUnusedSinceKey, [NSDate date]);
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowWillCloseNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        if (DPLittleDia.on) DPNoteClosedLittleDia(note.object);
    }];
    DPApplyAutoClose(&DPLittleDiaAutoClose);
}

DP_PATCH(DPLittleDiaAutoClose) {
    .key = @"littleDiaAutoClose",
    .order = 104,
    .title = @"Close Unused Windows",
    .detail = @"Closes a Little Dia window you haven’t used for a while, unless it’s playing audio. Reopen it with Reopen Closed Little Dia Window.",
    .symbol = @"clock.arrow.circlepath",
    .tint = @"systemMintColor",
    .section = @"Links",
    .requires = @"littleDia",
    .choice = @"littleDiaAutoCloseAfter",
    .defaultChoice = @"6",
    .choices = DPAutoCloseChoices,
    .install = DPInstallAutoClose,
    .apply = DPApplyAutoClose,
};

DP_PATCH(DPLittleDiaReopen) {
    .key = @"littleDiaReopen",
    .defaultOn = YES,
    .order = 104,
    .title = @"Reopen Closed Little Dia Window",
    .detail = @"Press a shortcut, ⌥⇧⌘T unless you set another, to bring back the last Little Dia window you closed.",
    .symbol = @"arrow.uturn.backward.square",
    .tint = @"systemMintColor",
    .section = @"Links",
    .requires = @"littleDia",
    .shortcut = @"littleDiaReopenShortcut",
    .defaultShortcut = DPDefaultReopenShortcut,
    .install = DPInstallReopen,
    .apply = DPApplyReopen,
};
