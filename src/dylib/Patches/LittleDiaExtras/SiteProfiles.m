// Remembers the profile chosen for a site in Little Dia, and opens that site's links in it next time, like Little Arc.
// The window opens through a window of that profile, so it only applies while that profile has a Dia window open.

#import "Patches/LittleDiaExtras/Extras.h"
#import "Settings/Settings.h"

static NSString *const DPSiteProfilesKey = @"littleDiaSiteProfileChoices";  // Not the tweak's own key, which holds its switch.

static NSString *DPSiteOf(NSString *address) {
    NSString *host = [NSURL URLWithString:address].host.lowercaseString;
    if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
    return host.length ? DPRegistrableDomain(host) ?: host : nil;
}

static NSDictionary<NSString *, NSString *> *DPSavedProfiles(void) {
    id saved = [DPSettingsDefaults() objectForKey:DPSiteProfilesKey];
    return [saved isKindOfClass:NSDictionary.class] ? saved : @{};
}

static NSString *DPProfileForLink(NSString *url) {
    if (!DPLittleDiaSiteProfiles.on || DPLittleDiaProfiles().count < 2) return nil;
    NSString *site = DPSiteOf(url), *profile = site ? DPSavedProfiles()[site] : nil;
    return [profile isKindOfClass:NSString.class] && [DPLittleDiaProfiles() containsObject:profile] ? profile : nil;
}

static void DPChoseProfile(NSString *url, NSString *profile) {
    NSString *site = DPSiteOf(url);
    if (!DPLittleDiaSiteProfiles.on || !site || !profile.length) return;
    NSMutableDictionary *saved = [DPSavedProfiles() mutableCopy];
    saved[site] = profile;
    [DPSettingsDefaults() setObject:saved forKey:DPSiteProfilesKey];
}

@interface DPSiteProfilesRow : NSStackView
@property (nonatomic) NSTextField *count;
@property (nonatomic) NSButton *forget;
@end

@implementation DPSiteProfilesRow
- (void)refresh {
    NSUInteger sites = DPSavedProfiles().count;
    self.count.stringValue = sites == 1 ? @"Remembering 1 site." : [NSString stringWithFormat:@"Remembering %lu sites.", (unsigned long)sites];
    self.forget.enabled = sites > 0;
}
- (void)forgetAll:(id)sender {
    [DPSettingsDefaults() removeObjectForKey:DPSiteProfilesKey];
    [self refresh];
}
@end

static NSArray<NSView *> *DPSiteProfilesRows(void) {
    DPSiteProfilesRow *row = [DPSiteProfilesRow new];
    row.count = DPLabel(@"", 13, NSFontWeightRegular, NSColor.secondaryLabelColor);
    row.forget = [NSButton buttonWithTitle:@"Forget All" target:row action:@selector(forgetAll:)];
    [row setViews:@[ row.count, row.forget ] inGravity:NSStackViewGravityLeading];
    [row refresh];
    return @[ row ];
}

static void DPInstallSiteProfiles(void) {
    DPLittleDiaProfileForLink = DPProfileForLink;
    DPLittleDiaChoseProfile = DPChoseProfile;
}

DP_PATCH(DPLittleDiaSiteProfiles) {
    .key = @"littleDiaSiteProfiles",
    .defaultOn = YES,
    .order = 104,
    .title = @"Remember Profile per Site",
    .detail = @"When you open a page from Little Dia in another profile, links to that site open Little Dia in that profile next time, "
              @"as long as it has a Dia window open. Only matters with more than one profile.",
    .symbol = @"person.crop.circle.badge.checkmark",
    .tint = @"systemMintColor",
    .section = @"Links",
    .requires = @"littleDia",
    .rows = DPSiteProfilesRows,
    .install = DPInstallSiteProfiles,
};
