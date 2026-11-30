// Tab-to-search: Dia's own search engines, plus popular sites Dia hasn't picked up an engine for yet.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"

static NSArray<NSDictionary *> *DPBuiltInEngines(void) {
    return @[
        @{@"name" : @"Amazon", @"keyword" : @"amazon.com", @"host" : @"amazon.com", @"url" : @"https://www.amazon.com/s?k={searchTerms}"},
        @{@"name" : @"YouTube", @"keyword" : @"youtube.com", @"host" : @"youtube.com", @"url" : @"https://www.youtube.com/results?search_query={searchTerms}"},
        @{@"name" : @"Wikipedia", @"keyword" : @"wikipedia.org", @"host" : @"wikipedia.org", @"url" : @"https://en.wikipedia.org/w/index.php?search={searchTerms}"},
        @{@"name" : @"Reddit", @"keyword" : @"reddit.com", @"host" : @"reddit.com", @"url" : @"https://www.reddit.com/search/?q={searchTerms}"},
        @{@"name" : @"Google Maps", @"keyword" : @"maps.google.com", @"host" : @"maps.google.com", @"url" : @"https://www.google.com/maps/search/{searchTerms}"},
        @{@"name" : @"X", @"keyword" : @"x.com", @"host" : @"x.com", @"url" : @"https://x.com/search?q={searchTerms}"},
        @{@"name" : @"Stack Overflow", @"keyword" : @"stackoverflow.com", @"host" : @"stackoverflow.com", @"url" : @"https://stackoverflow.com/search?q={searchTerms}"},
        @{@"name" : @"npm", @"keyword" : @"npmjs.com", @"host" : @"npmjs.com", @"url" : @"https://www.npmjs.com/search?q={searchTerms}"},
        @{@"name" : @"Plex", @"keyword" : @"watch.plex.tv", @"host" : @"watch.plex.tv", @"url" : @"https://watch.plex.tv/search?query={searchTerms}"},
    ];
}

static NSString *DPBareHost(NSString *host) {
    host = host.lowercaseString;
    return [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
}

static NSArray<NSDictionary *> *DPDiaEngines(void) {
    id browser = DPCommandBrowser();
    id context = [browser respondsToSelector:@selector(context)] ? DPMsg(browser, @selector(context)) : nil;
    id preferences = DPValueForKey(context, @"preferences");
    SEL list = NSSelectorFromString(@"getSearchEngines");
    NSArray *engines = [preferences respondsToSelector:list] ? DPMsg(preferences, list) : nil;
    NSMutableArray *found = [NSMutableArray new];
    for (id engine in [engines isKindOfClass:NSArray.class] ? engines : @[]) {
        NSString *name = DPValueForKey(engine, @"name"), *keyword = DPValueForKey(engine, @"keyword"), *url = DPValueForKey(engine, @"url");
        if (![name isKindOfClass:NSString.class] || ![keyword isKindOfClass:NSString.class] || ![url isKindOfClass:NSString.class]) continue;
        // Dia hands templates back percent-encoded: %7BsearchTerms%7D.
        for (NSArray *pair in @[ @[ @"%7B", @"{" ], @[ @"%7D", @"}" ] ])
            url = [url stringByReplacingOccurrencesOfString:pair[0] withString:pair[1] options:NSCaseInsensitiveSearch range:NSMakeRange(0, url.length)];
        if (![url hasPrefix:@"https://"] && ![url hasPrefix:@"http://"] && ![url hasPrefix:@"{google:baseURL}"]) continue;
        if ([keyword hasPrefix:@"@"] || ![url containsString:@"{searchTerms}"]) continue;
        NSString *resolved = [url stringByReplacingOccurrencesOfString:@"{google:baseURL}" withString:@"https://www.google.com/"];
        NSString *host = DPBareHost([NSURL URLWithString:[resolved stringByReplacingOccurrencesOfString:@"{searchTerms}" withString:@"x"]].host ?: keyword);
        [found addObject:@{@"name" : name, @"keyword" : keyword.lowercaseString, @"host" : host, @"url" : resolved}];
    }
    return found;
}

// The user's sites win over Dia's engines, which win over the built-in ones for the same site.
static NSArray<NSDictionary *> *DPBarEngines(void) {
    NSMutableArray *engines = [NSMutableArray new];
    NSMutableSet *hosts = [NSMutableSet new];
    for (NSArray *source in @[ DPBarCustomEngines(), DPDiaEngines(), DPBuiltInEngines() ])
        for (NSDictionary *engine in source)
            if (![hosts containsObject:engine[@"host"]]) [hosts addObject:engine[@"host"]], [engines addObject:engine];
    return engines;
}

NSDictionary *DPBarEngineWithKeyword(NSString *keyword) {
    for (NSDictionary *engine in DPBarEngines())
        if ([engine[@"keyword"] isEqualToString:keyword.lowercaseString]) return engine;
    return nil;
}

// `completed` is the typed text plus its inline completion, e.g. "githu" -> "github.com".
NSDictionary *DPBarEngineFor(NSString *typed, NSString *completed) {
    NSString *text = [typed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    if (text.length < 2 || [text containsString:@" "]) return nil;
    NSString *full = DPBareHost(completed ?: text);
    NSDictionary *prefix = nil;
    for (NSDictionary *engine in DPBarEngines()) {
        NSString *host = engine[@"host"], *keyword = engine[@"keyword"];
        if ([full isEqualToString:host] || [full isEqualToString:keyword] || [text isEqualToString:keyword]) return engine;
        NSString *label = [host componentsSeparatedByString:@"."].firstObject;
        if (!prefix && text.length >= 3 && ([host hasPrefix:text] || [label hasPrefix:text] || [[engine[@"name"] lowercaseString] hasPrefix:text]))
            prefix = engine;
    }
    return prefix;
}

NSURL *DPBarEngineURL(NSDictionary *engine, NSString *terms) {
    NSString *query = [terms stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    query = [query stringByReplacingOccurrencesOfString:@"&" withString:@"%26"];
    query = [query stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    NSString *url = [engine[@"url"] stringByReplacingOccurrencesOfString:@"{searchTerms}" withString:query];
    static NSRegularExpression *rest;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ rest = [NSRegularExpression regularExpressionWithPattern:@"\\{[^}]*\\}" options:0 error:nil]; });
    return [NSURL URLWithString:[rest stringByReplacingMatchesInString:url options:0 range:NSMakeRange(0, url.length) withTemplate:@""]];
}
