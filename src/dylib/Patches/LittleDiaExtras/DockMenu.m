// Dia's Dock menu gets Show/Hide All Little Dia Windows while any are open, like Little Arc's.

#import "Patches/LittleDiaExtras/Extras.h"

static char DPHiddenByDockKey;

static NSArray<NSWindow *> *DPLittleWindows(void) {
    NSMutableArray *windows = [NSMutableArray array];
    for (NSWindow *window in NSApp.windows)
        if (DPLittleDiaLive(window) && (window.visible || window.miniaturized || DPGet(window, &DPHiddenByDockKey))) [windows addObject:window];
    return windows;
}

static void DPShowAll(void) {
    NSArray<NSWindow *> *windows = DPLittleWindows();
    [NSApp activateIgnoringOtherApps:YES];
    for (NSWindow *window in windows) {
        DPSet(window, &DPHiddenByDockKey, nil);
        if (window.miniaturized) [window deminiaturize:nil];
        [window orderFront:nil];
    }
    [windows.lastObject makeKeyWindow];
}

static void DPHideAll(void) {
    for (NSWindow *window in DPLittleWindows()) {
        if (!window.visible) continue;
        DPSet(window, &DPHiddenByDockKey, @YES);
        [window orderOut:nil];
    }
}

static NSMenu *DPAppDelegate_dockMenu(id self, SEL _cmd, NSApplication *app) {
    NSMenu *menu = DPCallOriginal(DPAppDelegate_dockMenu, self, app);
    NSArray<NSWindow *> *windows = DPLittleDia.on ? DPLittleWindows() : @[];
    if (!windows.count) return menu;
    BOOL anyHidden = NO;
    for (NSWindow *window in windows) anyHidden |= !window.visible;
    menu = [menu copy] ?: [NSMenu new];  // Dia may hand back the same menu each time.
    if (menu.numberOfItems) [menu addItem:NSMenuItem.separatorItem];
    [menu addItem:anyHidden ? DPMenuItem(@"Show All Little Dia Windows", ^{ DPShowAll(); }) : DPMenuItem(@"Hide All Little Dia Windows", ^{ DPHideAll(); })];
    return menu;
}

void DPInstallLittleDiaDockMenu(void) {
    DPOnLaunch(^{ DPHook(DPDiaAppDelegate, @selector(applicationDockMenu:), (IMP)DPAppDelegate_dockMenu); });
}
