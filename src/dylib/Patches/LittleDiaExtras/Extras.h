#import "StdPatch/StdPatch.h"
#import "Patches/LittleDia/LittleDia.h"
#import "Commands/GroupTabs/GroupTabs.h"

extern DPPatch DPLittleDiaModifierClick, DPLittleDiaTabSites, DPLittleDiaSiteProfiles, DPLittleDiaAutoClose, DPLittleDiaReopen;

// TextList.m: a Settings box of one entry per line, saved as text under `key`.
NSString *DPTextListText(NSString *key);
NSArray<NSString *> *DPTextListLines(NSString *text);  // Trimmed, without blank lines or # comments.
NSView *DPTextListRow(NSString *key, NSString *title, NSString *help, NSString *(*problem)(NSString *text));

// Sites.m: "github.com" or "github.com/org" matches that host, its subdomains, and paths under it.
BOOL DPSiteMatches(NSString *site, NSURL *url);
NSString *DPSiteProblem(NSString *site);

// Little Dia additions with no switch of their own; installed with Sites That Open as Tabs.
void DPInstallLittleDiaReuse(void);
void DPInstallLittleDiaDockMenu(void);

// AutoClose.m
void DPNoteClosedLittleDia(NSWindow *window);
