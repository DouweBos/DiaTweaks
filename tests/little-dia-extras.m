#import <AppKit/AppKit.h>
#import "Patches/LittleDiaExtras/Extras.h"
#import "Patches/LittleDiaGlobalShortcut/Bar.h"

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

        expect([DPBarCalculate(@"2+2") isEqual:@"4"], @"adds");
        expect([DPBarCalculate(@"= (3 + 4) * 2") isEqual:@"14"], @"parentheses, spaces and a leading =");
        expect([DPBarCalculate(@"2^3^2") isEqual:@"512"], @"powers are right-associative");
        expect([DPBarCalculate(@"10 / 4") isEqual:@"2.5"], @"divides");
        expect([DPBarCalculate(@"7 % 3") isEqual:@"1"], @"remainder");
        expect([DPBarCalculate(@"6 × 7") isEqual:@"42"] && [DPBarCalculate(@"9 ÷ 3") isEqual:@"3"], @"× and ÷");
        expect([DPBarCalculate(@"-3 + 5") isEqual:@"2"] && [DPBarCalculate(@"2*-3") isEqual:@"-6"], @"negative numbers");
        expect([DPBarCalculate(@"1/3") isEqual:@"0.3333333333"], @"ten decimals at most");
        for (NSString *text in @[ @"42", @"-5", @"github.com", @"2+", @"(2+3", @"1/0", @"1.2.3+1", @"a+b", @"c++", @"2024-11-30 notes", @"" ])
            expect(DPBarCalculate(text) == nil, [NSString stringWithFormat:@"“%@” isn’t a calculation", text]);
    }
    printf("little-dia-extras: %s\n", failures ? [NSString stringWithFormat:@"%d failures", failures].UTF8String : "all checks passed");
    return failures ? 1 : 0;
}
