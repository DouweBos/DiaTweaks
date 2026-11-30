// ⌥⌘-clicking a link opens it in Little Dia, like Little Arc. Dia reports that click with its Peek disposition
// and would open it in a split view; a ⌘ or ⌘⇧ click held with ⌥ may still come as a new tab, so those count too.

#import "Patches/LittleDiaExtras/Extras.h"

static BOOL DPOptionCommandHeld(void) {
    NSEventModifierFlags held = NSEvent.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagControl);
    return held == (NSEventModifierFlagCommand | NSEventModifierFlagOption);
}

static BOOL DPIsPrivate(id page) {
    id browser = DPBrowserOfContents(page);
    id context = [browser respondsToSelector:@selector(context)] ? DPMsg(browser, @selector(context)) : nil;
    id contextID = [context respondsToSelector:@selector(id)] ? DPMsg(context, @selector(id)) : nil;
    return ![contextID respondsToSelector:@selector(isIncognito)] || DPMsgBool(contextID, @selector(isIncognito));
}

static NSInteger DPModifierClick_decidePolicy(id self, SEL _cmd, id webContents, id action) {
    NSInteger policy = DPCallOriginal(DPModifierClick_decidePolicy, self, webContents, action);
    if (!DPLittleDia.on || !DPLittleDiaModifierClick.on || policy == DPIgnoreAction || !DPOptionCommandHeld()) return policy;
    NSInteger disposition = [DPValueForKey(action, @"navigationDisposition") integerValue];
    NSURL *url = DPValueForKey(action, @"url");
    BOOL opensElsewhere = disposition == DPPeekDisposition || disposition == DPBackgroundTab || disposition == DPForegroundTab;
    if (!opensElsewhere || ![url isKindOfClass:NSURL.class] || !DPIsWebURL(url)) return policy;
    if (!DPLittleDiaReady() || DPIsPrivate(webContents)) return policy;
    dispatch_async(dispatch_get_main_queue(), ^{ DPOpenLinkInLittleDia(url); });  // Not from inside Chromium's callback.
    return DPIgnoreAction;
}

static void DPInstallModifierClick(void) {
    DPOnLaunch(^{ DPHook(DPDiaWebContent, @selector(webContents:decidePolicyForNavigationAction:), (IMP)DPModifierClick_decidePolicy); });
}

static NSString *DPVerifyModifierClick(DPPatch *patch) {
    if (!patch->on) return nil;
    Class delegate = objc_getClass(DPDiaWebContent);
    return DPIsHooked(delegate, @selector(webContents:decidePolicyForNavigationAction:), (IMP)DPModifierClick_decidePolicy) ? nil : @"link clicks don’t reach Little Dia";
}

DP_PATCH(DPLittleDiaModifierClick) {
    .key = @"littleDiaModifierClick",
    .defaultOn = YES,
    .order = 104,
    .title = @"⌥⌘-Click Opens in Little Dia",
    .detail = @"Hold Option and Command while clicking a link in a page to open it in Little Dia, instead of in a split view.",
    .symbol = @"cursorarrow.click",
    .tint = @"systemMintColor",
    .section = @"Links",
    .requires = @"littleDia",
    .classes = DPClasses(DPDiaWebContent),
    .install = DPInstallModifierClick,
    .verify = DPVerifyModifierClick,
};
