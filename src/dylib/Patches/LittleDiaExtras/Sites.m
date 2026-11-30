// Sites whose links from other apps skip Little Dia and open in Dia as usual, so Dia's Link Rules route them.
// Dia's own rules live in an encrypted store behind Swift-only code, so they can't be read from here.

#import "Patches/LittleDiaExtras/Extras.h"

static NSString *const DPTabSitesKey = @"littleDiaTabSitesList";

static NSString *DPBareHost(NSString *host) {
    host = host.lowercaseString;
    return [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
}

// Accepts "github.com", "github.com/org" or a full address; the scheme is ignored.
static NSURL *DPSiteURL(NSString *site) {
    NSString *text = [site containsString:@"://"] ? site : [@"https://" stringByAppendingString:site];
    NSURL *url = [NSURL URLWithString:text];
    return url.host.length && [url.host containsString:@"."] && ![url.host containsString:@" "] ? url : nil;
}

NSString *DPSiteProblem(NSString *site) {
    return DPSiteURL(site) ? nil : [NSString stringWithFormat:@"“%@” isn’t a site, like github.com or github.com/your-org", site];
}

BOOL DPSiteMatches(NSString *site, NSURL *url) {
    NSURL *wanted = DPSiteURL(site);
    NSString *want = DPBareHost(wanted.host ?: @""), *have = DPBareHost(url.host ?: @"");
    if (!want.length || !([have isEqualToString:want] || [have hasSuffix:[@"." stringByAppendingString:want]])) return NO;
    NSString *prefix = wanted.path.length > 1 ? wanted.path : nil;
    if (!prefix) return YES;
    if ([prefix hasSuffix:@"/"]) prefix = [prefix substringToIndex:prefix.length - 1];
    NSString *path = url.path.lowercaseString;
    return [path isEqualToString:prefix.lowercaseString] || [path hasPrefix:[prefix.lowercaseString stringByAppendingString:@"/"]];
}

static NSString *DPTabSitesProblem(NSString *text) {
    for (NSString *line in DPTextListLines(text)) {
        NSString *problem = DPSiteProblem(line);
        if (problem) return problem;
    }
    return nil;
}

static BOOL DPSkipsLink(NSURL *url) {
    if (!DPLittleDiaTabSites.on) return NO;
    for (NSString *site in DPTextListLines(DPTextListText(DPTabSitesKey)))
        if (DPSiteMatches(site, url)) return YES;
    return NO;
}

static NSArray<NSView *> *DPTabSitesRows(void) {
    return @[ DPTextListRow(DPTabSitesKey, @"Sites",
                            @"One per line, like github.com or github.com/your-org. Subdomains count too. Give each one a Link Rule in Dia to pick its profile.",
                            DPTabSitesProblem) ];
}

static void DPInstallTabSites(void) {
    DPLittleDiaSkipsLink = DPSkipsLink;
    DPInstallLittleDiaReuse();
    DPInstallLittleDiaDockMenu();
}

DP_PATCH(DPLittleDiaTabSites) {
    .key = @"littleDiaTabSites",
    .defaultOn = YES,
    .order = 104,
    .title = @"Sites That Open as Tabs",
    .detail = @"Links from other apps to these sites open in Dia as usual instead of in Little Dia, so Dia’s Link Rules can send them to their profile. "
              @"Every other link still opens in Little Dia.",
    .symbol = @"signpost.right",
    .tint = @"systemMintColor",
    .section = @"Links",
    .requires = @"littleDia",
    .disabledBy = @"littleDiaFollowRules",
    .settings = DPSettingList({DPSettingString, @"littleDiaTabSitesList", .problem = DPTabSitesProblem}),
    .rows = DPTabSitesRows,
    .install = DPInstallTabSites,
};
