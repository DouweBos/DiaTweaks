#import "StdPatch/StdPatch.h"

#define DPDiaOpenURLEvents "_TtC13OpenURLClient19OpenURLEventManager"
#define DPDiaPopupWindow   "_TtC5Popup19PlatformPopupWindow"
#define DPDiaPopupBar      "_TtC5Popup22PopupNavigationBarView"
#define DPDiaPopupTitle    "_TtC13NavigationBar21AssistantBarTitleView"

extern DPPatch DPLittleDia, DPLittleDiaTabLinks, DPLittleDiaFollowRules, DPLittleDiaRemember, DPLittleDiaLauncher;

NSString *DPLittleDiaLinkKey(NSString *address);

void DPInstallLittleDiaExtension(void);
BOOL DPWriteLittleDiaExtension(BOOL on);
NSString *DPLittleDiaExtensionProblem(void);
BOOL DPSendToLittleDia(NSDictionary *request);
BOOL DPLittleDiaStarting(void);
BOOL DPLittleDiaReady(void);

NSSize DPLittleDiaSize(void);
NSRect DPLittleDiaSavedFrame(void);
void DPSaveLittleDiaFrame(NSRect frame);
NSArray<NSView *> *DPLittleDiaRows(void);
void DPSyncLittleDiaEscape(void);

void DPInstallLittleDiaRoute(void);
void DPOpenLinkInLittleDia(NSURL *url);
#define DPTabLinkWidth 0.8
#define DPTabLinkEdge 12
void DPOpenTabLinkInLittleDia(NSURL *url, NSWindow *source);
void DPOpenBlankLittleDia(void);

void DPInstallLittleDiaLinkMenu(void);
NSString *DPLittleDiaLinkMenuProblem(void);

void DPInstallLittleDiaNewWindow(void);
void DPRefreshLittleDiaNewWindow(void);
NSString *DPLittleDiaNewWindowProblem(void);

void DPShowLittleDiaLauncher(void);
void DPToggleLittleDiaLauncher(void);
// Set by a tweak that shows its own launcher in place of this one.
typedef struct { void (*toggle)(void), (*hide)(void); BOOL (*visible)(void); } DPLittleDiaLauncherHooks;
extern DPLittleDiaLauncherHooks DPLittleDiaLauncherReplacement;
void DPHideLittleDiaLauncher(void);
BOOL DPLittleDiaLauncherVisible(void);
NSURL *DPLittleDiaSearchURL(NSString *text);

#define DPLittleDiaWait 3
void DPExpectLittleDiaWindow(NSRect frame, NSDictionary *noted, void (^missed)(void), void (^claimed)(NSWindow *window));
BOOL DPIsLittleDiaWindow(NSWindow *window);
id DPLittleDiaPage(NSWindow *window);
void DPInstallLittleDiaWindows(void);
void DPRefreshLittleDiaWindows(void);
void DPPromoteLittleDiaWindow(NSWindow *window);
// Set by other tweaks to adjust a Little Dia window before it's shown, and again when it becomes a normal window.
// Returning YES keeps Dia from activating, which would switch Spaces.
extern BOOL (*DPPrepareLittleDiaWindow)(NSWindow *window, BOOL little);
// Fork hooks, see FORK.md.
NSString *DPLittleDiaAddressKey(id address);
NSString *DPLittleDiaOpenedLink(NSWindow *window);
BOOL DPLittleDiaPromoted(NSWindow *window);
BOOL DPLittleDiaLive(NSWindow *window);  // Still a Little Dia window: not closed or opened in Dia.
void DPShowLittleDiaAgain(NSWindow *window, NSDictionary *noted);
extern BOOL (*DPReuseLittleDiaWindow)(NSURL *url, NSDictionary *noted);  // YES if it showed an open window instead.
extern BOOL (*DPLittleDiaSkipsLink)(NSURL *url);  // YES sends a link from another app to Dia as usual.
extern NSString *(*DPLittleDiaProfileForLink)(NSString *url);  // The profile to open the link's window in, or nil.
extern void (*DPLittleDiaChoseProfile)(NSString *url, NSString *profile);

void DPInstallLittleDiaOver(void);
void DPSyncLittleDiaOver(void);
void DPPutLittleDiaOver(NSWindow *little, NSWindow *window);
BOOL DPLittleDiaIsOver(NSWindow *window);
void DPUncoverAllLittleDia(void);

void DPInstallLittleDiaStack(void);
NSDictionary *DPNoteStackForLink(void);
void DPRestoreStack(NSWindow *little, NSDictionary *noted);
void DPRestoreLittleDiaStack(void);
NSArray<NSDictionary *> *DPWindowStack(void);
void DPReturnToSource(pid_t pid, NSWindow *little, NSArray<NSDictionary *> *stack);
void DPBringBackPutAway(NSWindow *little);
NSArray<NSWindow *> *DPPutAwayWindows(void);
void DPLinkArrived(void);
BOOL DPHideAgain(void);

void DPInstallLittleDiaBar(void);
NSButton *DPMakeBarButton(NSString *symbol, NSString *label, NSString *key, void (^action)(void));
NSView *DPMakeDivider(void);
void DPMatchPage(NSView *row, id page);
void DPRelayoutLittleDiaBars(void);

NSView *DPMakeAddressView(NSView *title);
void DPRefreshAddressView(NSView *view);
void DPEditLittleDiaAddress(NSWindow *window);
void DPShowLittleDiaNotice(NSWindow *window, NSString *message);

void DPInstallLittleDiaShortcuts(void);
NSString *DPLittleDiaShortcutsProblem(void);

NSString *DPLittleDiaURL(NSWindow *window);
NSDictionary *DPLittleDiaTab(NSWindow *window, NSString *action);
void DPLittleDiaGo(NSWindow *window, SEL action);
void DPLittleDiaNavigate(NSWindow *window, NSString *typed);

NSArray<NSString *> *DPLittleDiaProfiles(void);
NSImage *DPLittleDiaProfileImage(NSString *name);
NSString *DPOpenInLabel(NSString *profile, NSUInteger profiles);
NSString *DPLittleDiaProfileName(NSWindow *window);
void DPOpenInProfile(NSString *url, NSUInteger index, void (^done)(BOOL opened));
