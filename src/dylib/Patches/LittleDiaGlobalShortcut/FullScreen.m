// Lets Little Dia open over a full-screen app instead of switching back to the desktop.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"

extern DPPatch DPLittleDiaOverFullScreen;

static const NSWindowCollectionBehavior DPOverFullScreen = NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorMoveToActiveSpace;

// Promoted windows drop it so they stay on their own Space like any other Dia window.
static void DPPrepare(NSWindow *window, BOOL little) {
    if (little && DPLittleDiaOverFullScreen.on) window.collectionBehavior |= DPOverFullScreen;
    else window.collectionBehavior &= ~DPOverFullScreen;
}

static void DPInstallOverFullScreen(void) { DPPrepareLittleDiaWindow = DPPrepare; }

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
