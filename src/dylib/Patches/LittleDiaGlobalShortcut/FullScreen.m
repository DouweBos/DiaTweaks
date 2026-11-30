// Lets Little Dia open over a full-screen app instead of switching back to the desktop.
// macOS only shows another app's window in a full-screen Space without activating it, and activating Dia
// switches to Dia's Space, so the window acts as a non-activating panel, like the floating bar.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"
#import <dlfcn.h>
#import <Carbon/Carbon.h>

extern DPPatch DPLittleDiaOverFullScreen;

static char DPOverKey;
static const NSWindowCollectionBehavior DPOverFullScreen = NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorMoveToActiveSpace;

// No public API says whether a Space is full screen; the window server's private one does (type 4).
static BOOL DPFullScreenSpaceShowing(void) {
    static int (*connection)(void);
    static uint64_t (*current)(int, CFStringRef);
    static int (*type)(int, uint64_t);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *graphics = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY);
        connection = dlsym(graphics, "CGSMainConnectionID");
        current = dlsym(graphics, "CGSManagedDisplayGetCurrentSpace");
        type = dlsym(graphics, "CGSSpaceGetType");
    });
    if (!connection || !current || !type) return NO;
    NSScreen *screen = NSScreen.mainScreen;  // Little Dia opens on the screen under the mouse.
    for (NSScreen *each in NSScreen.screens)
        if (NSMouseInRect(NSEvent.mouseLocation, each.frame, NO)) screen = each;
    CFUUIDRef uuid = CGDisplayCreateUUIDFromDisplayID([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]);
    if (!uuid) return NO;
    CFStringRef display = CFUUIDCreateString(NULL, uuid);
    CFRelease(uuid);
    int c = connection();
    BOOL full = type(c, current(c, display)) == 4;
    CFRelease(display);
    return full;
}

// A link from another app activates Dia before it arrives, and that starts the switch to Dia's Space;
// handing activation straight back to the full-screen app stops it, and the link's window opens over that app.
static NSRunningApplication *gPrevious, *gReturnTo;
static NSDate *gActivatedOverFullScreen, *gLinkOverFullScreen;

static BOOL DPLinkOverFullScreen(void) { return gLinkOverFullScreen && gLinkOverFullScreen.timeIntervalSinceNow > -DPLittleDiaWait; }

// Links that skip Little Dia open as tabs in Dia's own Space, so nothing to keep over the full-screen app.
static BOOL DPAllSkipped(NSArray<NSString *> *links) {
    if (!DPLittleDiaSkipsLink || !links.count) return NO;
    for (NSString *link in links) {
        NSURL *url = [NSURL URLWithString:link];
        if (!url || !DPLittleDiaSkipsLink(url)) return NO;
    }
    return YES;
}

static void DPLinkArriving(BOOL fromSelf, NSArray<NSString *> *links) {
    if (fromSelf || DPAllSkipped(links) || !DPLittleDia.on || !DPLittleDiaOverFullScreen.on || DPLittleDiaFollowRules.on || (NSEvent.modifierFlags & NSEventModifierFlagOption)) return;
    if (!gActivatedOverFullScreen || gActivatedOverFullScreen.timeIntervalSinceNow < -0.5 || !gReturnTo || gReturnTo.terminated) return;
    gActivatedOverFullScreen = nil;
    gLinkOverFullScreen = [NSDate date];
    if (@available(macOS 14, *)) [gReturnTo activateFromApplication:NSRunningApplication.currentApplication options:0];
    else [gReturnTo activateWithOptions:0];
}

static void DPOpenURLEvents_handle(id self, SEL _cmd, NSAppleEventDescriptor *event, NSAppleEventDescriptor *reply) {
    if (event.eventClass == kInternetEventClass && event.eventID == kAEGetURL) {
        NSAppleEventDescriptor *direct = [event paramDescriptorForKeyword:keyDirectObject];
        NSMutableArray<NSString *> *links = [NSMutableArray array];
        if (direct.descriptorType == typeAEList)
            for (NSInteger i = 1; i <= direct.numberOfItems; i++) [links addObject:[direct descriptorAtIndex:i].stringValue ?: @""];
        else if (direct.stringValue) [links addObject:direct.stringValue];
        DPLinkArriving([event attributeDescriptorForKeyword:keySenderPIDAttr].int32Value == getpid(), links);
    }
    DPCallOriginal(DPOpenURLEvents_handle, self, event, reply);
}

static void DPAppDelegate_openURLs(id self, SEL _cmd, NSApplication *app, NSArray<NSURL *> *urls) {
    NSAppleEventDescriptor *event = NSAppleEventManager.sharedAppleEventManager.currentAppleEvent;
    DPLinkArriving(event && [event attributeDescriptorForKeyword:keySenderPIDAttr].int32Value == getpid(), [urls valueForKey:@"absoluteString"]);
    DPCallOriginal(DPAppDelegate_openURLs, self, app, urls);
}

static void DPWatchActivation(void) {
    NSRunningApplication *me = NSRunningApplication.currentApplication;
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:nil
                                                            usingBlock:^(NSNotification *note) {
        NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
        if (![app isEqual:me]) gPrevious = app;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationWillBecomeActiveNotification object:nil queue:nil
                                                usingBlock:^(NSNotification *note) {
        BOOL over = DPLittleDia.on && DPLittleDiaOverFullScreen.on && gPrevious && DPFullScreenSpaceShowing();
        gActivatedOverFullScreen = over ? [NSDate date] : nil;
        gReturnTo = over ? gPrevious : nil;
    }];
}

// Decided once, as the window first appears; Chromium may show it before or after Little Dia claims it.
static BOOL DPStaysOver(NSWindow *window) {
    if (DPGet(window, &DPOverKey)) return [DPGet(window, &DPOverKey) boolValue];
    if (window.visible) return NO;
    BOOL over = DPLittleDia.on && DPLittleDiaOverFullScreen.on
        && (DPLinkOverFullScreen() || (DPFullScreenSpaceShowing() && ![NSWorkspace.sharedWorkspace.frontmostApplication isEqual:NSRunningApplication.currentApplication]));
    DPSet(window, &DPOverKey, @(over));
    if (over) window.collectionBehavior |= DPOverFullScreen;
    return over;
}

static BOOL DPPrepare(NSWindow *window, BOOL little) {
    if (little) return DPStaysOver(window);
    // Promoted to a normal window: back to its own Space, and activating Dia again.
    DPSet(window, &DPOverKey, @NO);
    window.collectionBehavior &= ~DPOverFullScreen;
    return NO;
}

static void DPPopup_orderWindow(NSWindow *self, SEL _cmd, NSWindowOrderingMode place, NSInteger other) {
    if (place != NSWindowOut && DPLittleDia.on) DPStaysOver(self);
    DPCallOriginal(DPPopup_orderWindow, self, place, other);
}

static BOOL DPPopup_isNonactivatingPanel(NSWindow *self, SEL _cmd) {
    return [DPGet(self, &DPOverKey) boolValue] || DPCallOriginal(DPPopup_isNonactivatingPanel, self);
}

static void DPInstallOverFullScreen(void) {
    DPPrepareLittleDiaWindow = DPPrepare;
    DPWatchActivation();
    DPHook(DPDiaOpenURLEvents, @selector(handleEvent:withReplyEvent:), (IMP)DPOpenURLEvents_handle);
    DPHook(DPDiaAppDelegate, @selector(application:openURLs:), (IMP)DPAppDelegate_openURLs);
    DPHook(DPDiaPopupWindow, @selector(orderWindow:relativeTo:), (IMP)DPPopup_orderWindow);
    DPHook(DPDiaPopupWindow, NSSelectorFromString(@"_isNonactivatingPanel"), (IMP)DPPopup_isNonactivatingPanel);
}

DP_PATCH(DPLittleDiaOverFullScreen) {
    .key = @"littleDiaOverFullScreen",
    .defaultOn = YES,
    .title = @"Open Over Full-Screen Apps",
    .detail = @"Little Dia opens on top of a full-screen app instead of switching back to the desktop.",
    .symbol = @"arrow.up.left.and.arrow.down.right.square",
    .tint = @"systemMintColor",
    .order = 104,
    .section = @"Links",
    .requires = @"littleDia",
    .install = DPInstallOverFullScreen,
};
