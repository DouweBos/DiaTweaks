#import <AppKit/AppKit.h>
#import "Patches/LittleDiaExtras/Extras.h"

static int failures;

static void expect(BOOL ok, NSString *what) {
    if (!ok) failures++;
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
}

static BOOL matches(NSString *site, NSString *url) { return DPSiteMatches(site, [NSURL URLWithString:url]); }

int main(void) {
    @autoreleasepool {
        expect(matches(@"github.com", @"https://github.com/a/b"), @"a site matches its own host");
        expect(matches(@"github.com", @"https://www.github.com/"), @"www doesn't matter");
        expect(matches(@"www.github.com", @"https://github.com/"), @"www in the entry doesn't matter either");
        expect(matches(@"github.com", @"https://gist.github.com/x"), @"subdomains match");
        expect(!matches(@"github.com", @"https://notgithub.com/"), @"a longer host ending the same doesn't");
        expect(matches(@"github.com/Org", @"https://github.com/org/repo"), @"a path matches the pages under it, ignoring case");
        expect(matches(@"github.com/org/", @"https://github.com/org"), @"a trailing slash is ignored");
        expect(!matches(@"github.com/org", @"https://github.com/organic"), @"a path only matches whole segments");
        expect(matches(@"https://linear.app/team", @"https://linear.app/team/issue/1"), @"a full address works as an entry");
        expect(DPSiteProblem(@"github.com") == nil && DPSiteProblem(@"not a site") != nil && DPSiteProblem(@"localhost") != nil, @"entries that aren't sites are reported");

        expect([DPTextListLines(@"  a.com \n\n# note\nb.com") isEqual:(@[ @"a.com", @"b.com" ])], @"lists drop blanks and comments and trim");

    }
    printf("little-dia-extras: %s\n", failures ? [NSString stringWithFormat:@"%d failures", failures].UTF8String : "all checks passed");
    return failures ? 1 : 0;
}
