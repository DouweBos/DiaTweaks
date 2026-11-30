// Opens Little Dia at a frame we know in advance, so the bar can grow into exactly where the window lands.
// Mirrors DPLittleDiaFrame and DPOpenFramed in DiaTweaks' Route.m, which are private.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"

NSRect DPBarLittleDiaFrame(void) {
    NSArray<NSScreen *> *screens = NSScreen.screens;
    NSRect saved = DPLittleDiaRemember.on ? DPLittleDiaSavedFrame() : NSZeroRect;
    if (!NSIsEmptyRect(saved))
        for (NSScreen *screen in screens)
            if (NSContainsRect(screen.frame, saved)) return saved;
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *each in screens)
        if (NSMouseInRect(NSEvent.mouseLocation, each.frame, NO)) screen = each;
    NSRect visible = screen.visibleFrame;
    NSSize wanted = DPLittleDiaSize();
    NSSize size = NSMakeSize(round(MIN(wanted.width, NSWidth(visible) * 0.95)), round(MIN(wanted.height, NSHeight(visible) * 0.95)));
    return NSMakeRect(round(NSMidX(visible) - size.width / 2), round(NSMidY(visible) - size.height / 2), size.width, size.height);
}

BOOL DPBarOpenFramed(NSURL *url, NSRect frame, NSDictionary *noted, void (^missed)(void), void (^claimed)(NSWindow *window)) {
    NSString *address = url.absoluteString;
    if (!address) return NO;
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(frame);
    long long until = llround((NSDate.date.timeIntervalSince1970 + DPLittleDiaWait - 0.5) * 1000);
    NSDictionary *request = @{@"action" : @"open", @"url" : address,
                              @"left" : @(llround(NSMinX(frame))), @"top" : @(llround(top)),
                              @"width" : @(llround(NSWidth(frame))), @"height" : @(llround(NSHeight(frame))),
                              @"until" : @(until)};
    if (!DPSendToLittleDia(request)) return NO;
    NSMutableDictionary *expected = [noted mutableCopy] ?: [NSMutableDictionary dictionary];
    expected[@"url"] = address;
    DPExpectLittleDiaWindow(frame, expected, missed, claimed);
    return YES;
}
