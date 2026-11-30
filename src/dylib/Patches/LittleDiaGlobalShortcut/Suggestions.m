// Suggestions from Dia's own omnibox pipeline (history, open tabs, search suggestions), top sites and favicons.
// Every ArcCore call is checked with respondsToSelector, so a Dia update leaves the bar working without suggestions.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"
#import <objc/message.h>

@implementation DPBarItem
@end

static const NSUInteger DPBarMaxRows = 6;

static id DPBarContext(void) {
    id browser = DPCommandBrowser();
    return [browser respondsToSelector:@selector(context)] ? DPMsg(browser, @selector(context)) : nil;
}

static NSString *DPString(id object, NSString *key) {
    id value = DPValueForKey(object, key);
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static NSString *DPBarHost(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    return [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
}

static DPBarItem *DPItemFromMatch(id match) {
    NSURL *url = DPValueForKey(match, @"destinationUrl");
    if (![url isKindOfClass:NSURL.class]) return nil;
    NSString *type = DPString(match, @"matchType") ?: @"", *contents = DPString(match, @"contents") ?: @"";
    NSString *description = DPString(match, @"description") ?: @"";
    DPBarItem *item = [DPBarItem new];
    item.url = url;
    if ([type hasPrefix:@"search"]) {
        item.title = contents.length ? contents : description;
        item.symbol = @"magnifyingglass";
    } else {
        item.title = description.length ? description : (contents.length ? contents : url.absoluteString);
        item.detail = DPBarHost(url);
        if ([DPValueForKey(match, @"hasTabMatch") boolValue]) item.detail = [NSString stringWithFormat:@"%@ · Open tab", item.detail ?: @""];
    }
    return item;
}

void DPBarSuggest(NSString *typed, BOOL preventInline, BOOL fresh, DPBarResults done) {
    id browser = DPCommandBrowser();
    SEL sel = NSSelectorFromString(@"autocomplete:cursorPosition:preventInlineAutocomplete:startFresh:keyword:error:completion:");
    if (![browser respondsToSelector:sel]) return done(@[], nil);
    typedef BOOL (*Autocomplete)(id, SEL, NSString *, int, BOOL, BOOL, NSString *, NSError **, void (^)(id, BOOL));
    NSError *error = nil;
    ((Autocomplete)objc_msgSend)(browser, sel, typed, (int)typed.length, preventInline, fresh, @"", &error, ^(id result, BOOL final) {
        NSArray *matches = DPValueForKey(result, @"combinedMatches");
        NSMutableArray<DPBarItem *> *items = [NSMutableArray new];
        NSMutableSet *seen = [NSMutableSet new];
        NSString *inlineCompletion = nil;
        for (id match in [matches isKindOfClass:NSArray.class] ? matches : @[]) {
            if (!inlineCompletion && !items.count && [DPValueForKey(match, @"allowedToBeDefaultMatch") boolValue])
                inlineCompletion = DPString(match, @"inlineAutocompleteText");
            DPBarItem *item = DPItemFromMatch(match);
            if (!item || [seen containsObject:item.url.absoluteString]) continue;
            [seen addObject:item.url.absoluteString];
            [items addObject:item];
            if (items.count == DPBarMaxRows) break;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(items, inlineCompletion.length ? inlineCompletion : nil); });
    });
}

// Dia's onboarding pages land in history and would otherwise top the list.
static BOOL DPBarIsPromoHost(NSString *host) {
    for (NSString *promo in @[@"diabrowser.com", @"arc.net"])
        if ([host isEqualToString:promo] || [host hasSuffix:[@"." stringByAppendingString:promo]]) return YES;
    return NO;
}

void DPBarTopSites(DPBarResults done) {
    id history = DPValueForKey(DPBarContext(), @"history");
    SEL sel = NSSelectorFromString(@"getTopSitesFromHistory:");
    if (![history respondsToSelector:sel]) return done(@[], nil);
    ((void (*)(id, SEL, void (^)(NSArray *)))objc_msgSend)(history, sel, ^(NSArray *sites) {
        NSMutableArray<DPBarItem *> *items = [NSMutableArray new];
        for (id site in [sites isKindOfClass:NSArray.class] ? sites : @[]) {
            NSURL *url = DPValueForKey(site, @"url");
            if (![url isKindOfClass:NSURL.class] || !([url.scheme isEqualToString:@"https"] || [url.scheme isEqualToString:@"http"])) continue;
            if (DPBarIsPromoHost(DPBarHost(url))) continue;
            DPBarItem *item = [DPBarItem new];
            item.url = url;
            item.title = DPString(site, @"title").length ? DPString(site, @"title") : DPBarHost(url);
            item.detail = DPBarHost(url);
            [items addObject:item];
            if (items.count == DPBarMaxRows - 1) break;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(items, nil); });
    });
}

void DPBarIcon(NSURL *page, void (^done)(NSImage *icon)) {
    static NSCache<NSString *, NSImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = page.host.lowercaseString;
    if (!key) return done(nil);
    NSImage *cached = [cache objectForKey:key];
    if (cached) return done(cached);
    id context = DPBarContext();
    SEL sel = NSSelectorFromString(@"favicon:iconTypes:sizeInPixels:fallbackToHost:completion:");
    if (![context respondsToSelector:sel]) return done(nil);
    // ArcFaviconTypeFavicon | ArcFaviconTypeTouchIcon
    ((void (*)(id, SEL, NSURL *, NSInteger, NSInteger, BOOL, void (^)(NSImage *)))objc_msgSend)(context, sel, page, 1 | 2, 64, YES, ^(NSImage *icon) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([icon isKindOfClass:NSImage.class]) [cache setObject:icon forKey:key];
            done([icon isKindOfClass:NSImage.class] ? icon : nil);
        });
    });
}
