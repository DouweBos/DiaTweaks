// Global Little Dia Shortcut — a DiaTweaks local tweak.
// Opens Little Dia from any app, like Arc's global Little Arc shortcut, optionally as a floating command bar.
// Uses a Carbon hot key, so it needs no Accessibility or Input Monitoring permission
// and never sees any other keystrokes.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"
#import <Carbon/Carbon.h>

static EventHotKeyRef gHotKey;
static EventHandlerRef gHandler;
static NSDictionary *gRegistered;

static NSDictionary *DPDefaultGlobalLittleDiaShortcut(void) {
    return @{ @"keyCode" : @(kVK_ANSI_N), @"modifiers" : @(NSEventModifierFlagOption | NSEventModifierFlagCommand), @"key" : @"N" };
}

static NSDictionary *DPCurrentShortcut(void) {
    id saved = [DPSettingsDefaults() objectForKey:DPLittleDiaGlobalShortcut.shortcut];
    return [saved isKindOfClass:NSDictionary.class] ? saved : DPDefaultGlobalLittleDiaShortcut();
}

static UInt32 DPCarbonModifiers(NSEventModifierFlags flags) {
    UInt32 carbon = 0;
    if (flags & NSEventModifierFlagCommand) carbon |= cmdKey;
    if (flags & NSEventModifierFlagOption) carbon |= optionKey;
    if (flags & NSEventModifierFlagControl) carbon |= controlKey;
    if (flags & NSEventModifierFlagShift) carbon |= shiftKey;
    return carbon;
}


static void DPOpenLittleDiaFromAnywhere(void) {
    if (!DPLittleDia.on || !DPLittleDiaReady()) return NSBeep();
    if (DPLittleDiaFloatingBar.on) {
        DPToggleFloatingBar();
    } else if (DPLittleDiaLauncher.on) {
        // The launcher is a panel that doesn't activate Dia on its own; bring Dia forward so it takes typing.
        if (!DPLittleDiaLauncherVisible()) [NSApp activateIgnoringOtherApps:YES];
        DPToggleLittleDiaLauncher();
    } else {
        // Little Dia activates Dia itself once its window appears.
        DPOpenBlankLittleDia();
    }
}

static OSStatus DPHotKeyPressed(EventHandlerCallRef next, EventRef event, void *data) {
    dispatch_async(dispatch_get_main_queue(), ^{ DPOpenLittleDiaFromAnywhere(); });
    return noErr;
}

static void DPUnregister(void) {
    if (gHotKey) UnregisterEventHotKey(gHotKey);
    gHotKey = NULL;
    gRegistered = nil;
}

static void DPRegister(void) {
    NSDictionary *shortcut = DPCurrentShortcut();
    if (gHotKey && [shortcut isEqualToDictionary:gRegistered]) return;
    DPUnregister();
    NSNumber *keyCode = shortcut[@"keyCode"];
    NSEventModifierFlags flags = [shortcut[@"modifiers"] unsignedIntegerValue];
    // An empty (cleared) shortcut, or one with no modifier, would swallow a plain key everywhere.
    if (![keyCode isKindOfClass:NSNumber.class] || !DPCarbonModifiers(flags)) return;
    if (!gHandler) {
        EventTypeSpec type = {kEventClassKeyboard, kEventHotKeyPressed};
        InstallApplicationEventHandler(&DPHotKeyPressed, 1, &type, NULL, &gHandler);
    }
    EventHotKeyID hotKeyID = {'DPld', 1};
    if (RegisterEventHotKey((UInt32)keyCode.unsignedIntValue, DPCarbonModifiers(flags), hotKeyID, GetApplicationEventTarget(), 0, &gHotKey) == noErr)
        gRegistered = shortcut;
    else
        gHotKey = NULL;  // Another app already owns this combination.
}

static BOOL gLaunched;

static void DPSync(void) {
    if (!gLaunched) return;  // Carbon hot keys and Little Dia aren't usable until Dia has launched.
    if (DPLittleDiaGlobalShortcut.on && DPLittleDia.on) DPRegister();
    else DPUnregister();
}

static void DPInstallGlobalShortcut(void) {
    DPOnLaunch(^{
        gLaunched = YES;
        DPSync();
        // Not NSUserDefaultsDidChangeNotification: it posts on any writer's thread, and a mainQueue observer
        // makes that writer wait for main, which deadlocked launch. Settings posts this one after shortcut changes.
        [NSNotificationCenter.defaultCenter addObserverForName:DPPatchesDidChangeNotification object:nil queue:nil
                                                    usingBlock:^(NSNotification *note) { dispatch_async(dispatch_get_main_queue(), ^{ DPSync(); }); }];
    });
}

static void DPApplyGlobalShortcut(DPPatch *patch) { DPSync(); }

static NSString *DPVerifyGlobalShortcut(DPPatch *patch) {
    if (!patch->on) return nil;
    if (!DPLittleDia.on || !gLaunched) return nil;
    NSDictionary *shortcut = DPCurrentShortcut();
    if (!DPCarbonModifiers([shortcut[@"modifiers"] unsignedIntegerValue])) return nil;  // Cleared on purpose.
    return gHotKey ? nil : @"the shortcut couldn't be registered — another app may already use it; pick another";
}

DP_PATCH(DPLittleDiaGlobalShortcut) {
    .key = @"littleDiaGlobalShortcut",
    .defaultOn = YES,
    .title = @"Global Little Dia Shortcut",
    .detail = @"Opens a new Little Dia window from any app, like Arc’s Little Arc. ⌥⌘N unless you set another.",
    .symbol = @"command",
    .tint = @"systemMintColor",
    .order = 104,
    .section = @"Links",
    .requires = @"littleDia",
    .shortcut = @"littleDiaGlobalShortcutKey",
    .sharesShortcutWith = @"run:",  // DiaTweaks' own menu items, so New Little Dia Window's ⌥⌘N, which does the same.
    .defaultShortcut = DPDefaultGlobalLittleDiaShortcut,
    .install = DPInstallGlobalShortcut,
    .apply = DPApplyGlobalShortcut,
    .verify = DPVerifyGlobalShortcut,
};

static void DPApplyFloatingBar(DPPatch *patch) {
    if (!patch->on) DPCloseFloatingBar();
}

DP_PATCH(DPLittleDiaFloatingBar) {
    .key = @"littleDiaFloatingBar",
    .defaultOn = YES,
    .title = @"Float Over the Current App",
    .detail = @"The global shortcut shows a command bar with suggestions and site search over whatever app you’re in. Picking a result grows it into Little Dia.",
    .symbol = @"magnifyingglass",
    .tint = @"systemMintColor",
    .order = 104,
    .section = @"Links",
    .requires = @"littleDiaGlobalShortcut",
    .settings = DPSettingList({DPSettingString, @"littleDiaCustomSites", .problem = DPBarCustomSitesProblem}),
    .rows = DPBarCustomSitesRows,
    .apply = DPApplyFloatingBar,
};
