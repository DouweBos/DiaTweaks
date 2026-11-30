// Sites the user adds for tab-to-search in the floating bar, edited in the tweak's Settings rows.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"
#import "Patches/LittleDiaExtras/Extras.h"

NSString *const DPBarCustomSitesKey = @"littleDiaCustomSites";

static NSString *DPCustomSitesText(void) { return DPTextListText(DPBarCustomSitesKey); }

// One site per line: "Name, https://site.com/search?q=%s". The name is optional; # starts a comment.
static NSArray<NSDictionary *> *DPParseCustomSites(NSString *text, NSString **problem) {
    NSMutableArray *engines = [NSMutableArray new];
    for (NSString *line in DPTextListLines(text)) {
        NSString *name = nil, *url = line;
        NSRange comma = [line rangeOfString:@","];
        if (comma.location != NSNotFound && ![[line substringToIndex:comma.location] containsString:@"://"]) {
            name = [[line substringToIndex:comma.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            url = [[line substringFromIndex:NSMaxRange(comma)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        }
        url = [url stringByReplacingOccurrencesOfString:@"%s" withString:@"{searchTerms}"];
        NSString *host = [NSURL URLWithString:[url stringByReplacingOccurrencesOfString:@"{searchTerms}" withString:@"x"]].host.lowercaseString;
        NSString *bad = nil;
        if (![url hasPrefix:@"https://"] && ![url hasPrefix:@"http://"]) bad = @"doesn’t start with https://";
        else if (![url containsString:@"{searchTerms}"]) bad = @"has no %s where the search goes";
        else if (!host.length) bad = @"isn’t a valid address";
        if (bad) {
            if (problem && !*problem) *problem = [NSString stringWithFormat:@"“%@” %@", line, bad];
            continue;
        }
        if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
        [engines addObject:@{@"name" : name.length ? name : host, @"keyword" : host, @"host" : host, @"url" : url}];
    }
    return engines;
}

NSArray<NSDictionary *> *DPBarCustomEngines(void) { return DPParseCustomSites(DPCustomSitesText(), nil); }

NSString *DPBarCustomSitesProblem(NSString *text) {
    NSString *problem = nil;
    DPParseCustomSites(text, &problem);
    return problem;
}

NSArray<NSView *> *DPBarCustomSitesRows(void) {
    return @[ DPTextListRow(DPBarCustomSitesKey, @"Custom Search Sites",
                            @"One per line, like “Name, https://site.com/search?q=%s”. Type the site in the bar, then press Tab to search it.",
                            DPBarCustomSitesProblem) ];
}
