// A link that's already open in Little Dia brings that window back instead of opening a second copy, like Little Arc.

#import "Patches/LittleDiaExtras/Extras.h"

static BOOL DPShowsLink(NSWindow *window, NSString *key) {
    if (!DPLittleDiaLive(window) || DPLittleDiaIsOver(window)) return NO;
    if ([DPLittleDiaOpenedLink(window) isEqualToString:key]) return YES;
    NSString *now = DPLittleDiaURL(window);
    return now && [DPLittleDiaAddressKey(now) isEqualToString:key];
}

static BOOL DPReuse(NSURL *url, NSDictionary *noted) {
    NSString *key = DPIsWebURL(url) ? DPLittleDiaAddressKey(url) : nil;
    if (!key) return NO;
    for (NSWindow *window in NSApp.windows)
        if (DPShowsLink(window, key)) {
            DPShowLittleDiaAgain(window, noted);
            return YES;
        }
    return NO;
}

void DPInstallLittleDiaReuse(void) { DPReuseLittleDiaWindow = DPReuse; }
