#import "StdPatch/StdPatch.h"
#import "Patches/LittleDia/LittleDia.h"
#import "Commands/GroupTabs/GroupTabs.h"

extern DPPatch DPLittleDiaGlobalShortcut;

@interface DPBarItem : NSObject
@property (nonatomic, copy) NSString *title, *detail, *symbol, *clipboardText;  // clipboardText: Return copies it instead of opening a page.
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSImage *icon;
@end

// Bar.m
void DPToggleFloatingBar(void);
void DPCloseFloatingBar(void);
BOOL DPFloatingBarVisible(void);

// SiteSearch.m: engines are {name, keyword, host, url (with {searchTerms})}.
NSDictionary *DPBarEngineFor(NSString *typed, NSString *completed);
NSDictionary *DPBarEngineWithKeyword(NSString *keyword);
NSURL *DPBarEngineURL(NSDictionary *engine, NSString *terms);

// CustomSites.m
extern NSString *const DPBarCustomSitesKey;
NSArray<NSDictionary *> *DPBarCustomEngines(void);
NSString *DPBarCustomSitesProblem(NSString *text);
NSArray<NSView *> *DPBarCustomSitesRows(void);

// Calculator.m
NSString *DPBarCalculate(NSString *typed);

// Suggestions.m
typedef void (^DPBarResults)(NSArray<DPBarItem *> *items, NSString *inlineCompletion);
void DPBarSuggest(NSString *typed, BOOL preventInline, BOOL fresh, DPBarResults done);
void DPBarTopSites(DPBarResults done);
void DPBarIcon(NSURL *page, void (^done)(NSImage *icon));

// Morph.m
NSRect DPBarLittleDiaFrame(void);
BOOL DPBarOpenFramed(NSURL *url, NSRect frame, NSDictionary *noted, void (^missed)(void), void (^claimed)(NSWindow *window));
