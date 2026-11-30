// Claude for Dia Chat — a DiaTweaks local tweak.
// Runs Dia's own chat agent (Dia's prompt, tools, attachments and history) on your Claude Code install and Claude sign-in,
// so its model calls go to Anthropic instead of Dia's servers. Without a token or a `claude`, Dia's chat is unchanged.
// How Dia runs Claude Code, and why this works: docs/agent-protocol.md.

#import "StdPatch/StdPatch.h"
#import "Patches/AgentTransport/AgentRelay.h"
#import "Updates/Updates.h"
#import <Security/Security.h>
#include <sys/stat.h>

extern DPPatch DPClaudeChat;

static NSString *const DPClaudePathKey = @"claudeChatPath";
static NSString *const DPClaudeKeychainService = @"DiaTweaks Claude for Dia Chat", *const DPClaudeKeychainAccount = @"claude-setup-token";

static BOOL gTakenOver;  // This launch's chat helper runs on Claude Code.

#pragma mark Settings

static BOOL DPClaudeAIOff(void) {
    DPPatch *off = DPPatchNamed(@"turnOffAI");
    return off && off->on;
}

static NSString *DPClaudePathSetting(void) {
    id saved = [DPSettingsDefaults() objectForKey:DPClaudePathKey];
    return [saved isKindOfClass:NSString.class] ? [saved stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
}

// Dia isn't started from a shell, so PATH can't find it. Resolved, because the sandbox allows the real file.
static NSString *DPClaudeBinary(void) {
    NSString *custom = DPClaudePathSetting();
    NSArray *candidates = custom.length ? @[ custom ] : @[ @"~/.local/bin/claude", @"/opt/homebrew/bin/claude", @"/usr/local/bin/claude", @"~/.claude/local/claude" ];
    for (NSString *candidate in candidates) {
        NSString *path = candidate.stringByExpandingTildeInPath.stringByResolvingSymlinksInPath;
        BOOL directory = NO;
        if ([NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&directory] && !directory &&
            [NSFileManager.defaultManager isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

static NSDictionary *DPClaudeKeychainQuery(void) {
    return @{ (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService : DPClaudeKeychainService,
              (__bridge id)kSecAttrAccount : DPClaudeKeychainAccount };
}

static NSString *DPClaudeToken(void) {
    NSMutableDictionary *query = [DPClaudeKeychainQuery() mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef data = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &data) != errSecSuccess || !data) return nil;
    NSString *token = [[NSString alloc] initWithData:(__bridge_transfer NSData *)data encoding:NSUTF8StringEncoding];
    return token.length ? token : nil;
}

static BOOL DPClaudeSaveToken(NSString *token) {
    SecItemDelete((__bridge CFDictionaryRef)DPClaudeKeychainQuery());
    if (!token.length) return YES;
    NSMutableDictionary *item = [DPClaudeKeychainQuery() mutableCopy];
    item[(__bridge id)kSecValueData] = [token dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrLabel] = DPClaudeKeychainService;
    return SecItemAdd((__bridge CFDictionaryRef)item, NULL) == errSecSuccess;
}

#pragma mark Launch

static NSString *DPClaudeShellQuote(NSString *text) {
    return [NSString stringWithFormat:@"'%@'", [text stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]];
}

static NSString *DPClaudeSandboxQuote(NSString *text) {
    NSString *escaped = [[text stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    return [NSString stringWithFormat:@"\"%@\"", escaped];
}

// Dia's handler always points Claude Code at its gateway with a gateway-only key and Vertex routing, and loads a
// preload that hides machine-wide Claude Code policy. The wrapper undoes exactly that, then runs your `claude`.
// It also turns Claude's web search and fetch back on: Dia disallows them, and denies any tool that asks permission.
static NSString *DPClaudeWrapper(NSString *real, NSString *dia) {
    return [@[
        @"#!/bin/bash",
        @"# Written by the Claude for Dia Chat DiaTweaks tweak each time Dia starts its chat helper.",
        [@"real=" stringByAppendingString:DPClaudeShellQuote(real)],
        [@"dia=" stringByAppendingString:DPClaudeShellQuote(dia)],
        @"if [ -z \"$CLAUDE_CODE_OAUTH_TOKEN\" ] || [ ! -x \"$real\" ] || [ \"$DIA_DLP_REQUEST_IDENTITY\" = 1 ]; then",
        @"    unset CLAUDE_CODE_OAUTH_TOKEN",
        @"    exec \"$dia\" \"$@\"",
        @"fi",
        @"if [ -n \"$DIA_CLAUDE_WORKING_DIRECTORY\" ]; then cd \"$DIA_CLAUDE_WORKING_DIRECTORY\" || exit 1; fi",
        @"unset BUN_OPTIONS DIA_CLAUDE_WORKING_DIRECTORY ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY ANTHROPIC_BASE_URL \\",
        @"    CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_SKIP_VERTEX_AUTH ANTHROPIC_VERTEX_BASE_URL ANTHROPIC_VERTEX_PROJECT_ID CLOUD_ML_REGION \\",
        @"    ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_OPUS_MODEL_NAME ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL_NAME \\",
        @"    ANTHROPIC_DEFAULT_SONNET_MODEL_SUPPORTED_CAPABILITIES ANTHROPIC_DEFAULT_HAIKU_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME \\",
        @"    CLAUDE_CODE_MAX_CONTEXT_TOKENS CLAUDE_CODE_AUTO_COMPACT_WINDOW",
        @"export CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1 ENABLE_CLAUDEAI_MCP_SERVERS=false DISABLE_AUTOUPDATER=1",
        @"args=() allowed=0",
        @"for arg in \"$@\"; do",
        @"    case \"$arg\" in",
        @"        --disallowedTools=*) list=\",${arg#*=},\"; list=${list//,WebSearch,/,}; list=${list//,WebFetch,/,}; list=${list#,}; list=${list%,}; [ -n \"$list\" ] || continue; arg=\"--disallowedTools=$list\" ;;",
        @"        --allowedTools=*) allowed=1; [ \"$arg\" = --allowedTools= ] && arg=--allowedTools=WebSearch,WebFetch || arg=\"$arg,WebSearch,WebFetch\" ;;",
        @"        --tools=*) [ \"$arg\" = --tools= ] || arg=\"$arg,WebSearch,WebFetch\" ;;",
        @"    esac",
        @"    args+=(\"$arg\")",
        @"done",
        @"[ $allowed = 1 ] || args+=(--allowedTools=WebSearch,WebFetch)",
        @"exec \"$real\" \"${args[@]}\"",
        @"",
    ] componentsJoinedByString:@"\n"];
}

// Dia's file rules stay (the agent only touches its own chat folder); the network is open, as in a normal Claude Code.
static NSString *DPClaudeProfile(NSString *dia, NSString *real, NSString *diaClaude) {
    return [@[
        dia,
        @"",
        @";; Added by the Claude for Dia Chat DiaTweaks tweak.",
        [NSString stringWithFormat:@"(allow process-exec (literal %@))", DPClaudeSandboxQuote(real)],
        [NSString stringWithFormat:@"(allow file-read* file-map-executable (literal %@))", DPClaudeSandboxQuote(real)],
        [NSString stringWithFormat:@"(allow process-exec (literal %@))", DPClaudeSandboxQuote(diaClaude)],
        [NSString stringWithFormat:@"(allow file-read* file-map-executable (literal %@))", DPClaudeSandboxQuote(diaClaude)],
        @"(allow network-outbound)",
        @"(allow file-read* (subpath \"/Library/Application Support/ClaudeCode\"))",
        @"",
    ] componentsJoinedByString:@"\n"];
}

static BOOL DPClaudeWrite(NSString *text, NSString *path, mode_t mode) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return [data writeToFile:path options:NSDataWritingAtomic error:nil] && !chmod(path.fileSystemRepresentation, mode);
}

// A private folder of ours; refuses anything that isn't a real directory we own. Canonical (/private/var, not /var),
// because the sandbox matches real paths and allows exactly <this folder>/claude.
static NSString *DPClaudeRuntimeDirectory(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"diatweaks-claude-chat"];
    mkdir(path.fileSystemRepresentation, 0700);
    struct stat info;
    if (lstat(path.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode) || info.st_uid != getuid()) return nil;
    chmod(path.fileSystemRepresentation, 0700);
    char real[PATH_MAX];
    return realpath(path.fileSystemRepresentation, real) ? @(real) : nil;
}

static NSDictionary<NSString *, NSString *> *DPClaudeAgentEnvironment(NSString *directory, NSDictionary<NSString *, NSString *> *original) {
    gTakenOver = NO;
    @try {
        if (!DPClaudeChat.on || DPClaudeAIOff()) return nil;
        NSString *diaClaude = original[@"CLAUDE_CODE_EXECUTABLE"], *diaProfilePath = original[@"CLAUDE_CODE_SANDBOX_PROFILE"];
        NSString *diaProfile = diaProfilePath.length ? [NSString stringWithContentsOfFile:diaProfilePath encoding:NSUTF8StringEncoding error:nil] : nil;
        NSString *token = DPClaudeToken(), *real = DPClaudeBinary(), *runtime = DPClaudeRuntimeDirectory();
        if (!diaClaude.length || !diaProfile.length || !token || !real || !runtime) return nil;
        NSString *wrapper = [runtime stringByAppendingPathComponent:@"claude"];
        NSString *profile = [runtime stringByAppendingPathComponent:@"agent-claude-code.sb"];
        if (!DPClaudeWrite(DPClaudeWrapper(real, diaClaude), wrapper, 0700) ||
            !DPClaudeWrite(DPClaudeProfile(diaProfile, real, diaClaude), profile, 0600)) return nil;
        gTakenOver = YES;
        return @{ @"CLAUDE_CODE_EXECUTABLE" : wrapper, @"CLAUDE_CODE_SANDBOX_PROFILE" : profile, @"CLAUDE_CODE_OAUTH_TOKEN" : token };
    } @catch (NSException *exception) {
        return nil;
    }
}

#pragma mark Settings rows

static NSString *DPClaudeStatus(BOOL *problem) {
    NSString *binary = DPClaudeBinary();
    BOOL token = DPClaudeToken() != nil;
    *problem = !binary || !token;
    if (!binary) return @"Claude Code wasn't found, so Dia's own AI answers. Set its path above.";
    if (!token) return @"Add a token: run `claude setup-token` in Terminal and paste the token above. Until then Dia's own AI answers.";
    NSString *where = [binary stringByAbbreviatingWithTildeInPath];
    if (gTakenOver) return [NSString stringWithFormat:@"Dia's chat is running on %@.", where];
    return DPClaudeChat.on ? [NSString stringWithFormat:@"Relaunch Dia to run its chat on %@.", where] : @"Ready.";
}

@interface DPClaudeChatRow : NSStackView <NSTextFieldDelegate>
@property (nonatomic) NSTextField *path, *status;
@property (nonatomic) NSSecureTextField *token;
@property (nonatomic) NSButton *forget;
@end

@implementation DPClaudeChatRow

- (void)refresh {
    BOOL problem = NO;
    self.status.stringValue = DPClaudeStatus(&problem);
    self.status.textColor = problem ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor;
    BOOL saved = DPClaudeToken() != nil;
    self.token.placeholderString = saved ? @"Saved in your Keychain" : @"Paste the token from `claude setup-token`";
    self.forget.enabled = saved;
}

- (void)savePath:(id)sender {
    NSString *path = [self.path.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (path.length) [DPSettingsDefaults() setObject:path forKey:DPClaudePathKey];
    else [DPSettingsDefaults() removeObjectForKey:DPClaudePathKey];
    [self refresh];
}

- (void)saveToken:(id)sender {
    NSString *token = [self.token.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!token.length) return;
    self.token.stringValue = @"";
    if (!DPClaudeSaveToken(token)) NSBeep();
    [self refresh];
}

- (void)forgetToken:(id)sender {
    DPClaudeSaveToken(nil);
    [self refresh];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
    if (note.object == self.path) [self savePath:note.object];
    else if (note.object == self.token) [self saveToken:note.object];
}

@end

static NSStackView *DPClaudeLabeled(NSString *title, NSView *control) {
    NSStackView *row = [NSStackView stackViewWithViews:@[ [NSTextField labelWithString:title], control ]];
    row.orientation = NSUserInterfaceLayoutOrientationVertical;
    row.alignment = NSLayoutAttributeLeading;
    [control.widthAnchor constraintEqualToAnchor:row.widthAnchor].active = YES;
    return row;
}

static NSArray<NSView *> *DPClaudeChatRows(void) {
    DPClaudeChatRow *row = [DPClaudeChatRow new];
    row.orientation = NSUserInterfaceLayoutOrientationVertical;
    row.alignment = NSLayoutAttributeLeading;
    row.spacing = 10;

    row.path = [NSTextField textFieldWithString:DPClaudePathSetting()];
    row.path.placeholderString = @"Found automatically, e.g. ~/.local/bin/claude";
    row.path.target = row.path.delegate = row;
    row.path.action = @selector(savePath:);

    row.token = [NSSecureTextField new];
    row.token.target = row.token.delegate = row;
    row.token.action = @selector(saveToken:);
    row.forget = [NSButton buttonWithTitle:@"Forget" target:row action:@selector(forgetToken:)];
    NSStackView *tokenLine = [NSStackView stackViewWithViews:@[ row.token, row.forget ]];

    row.status = [NSTextField wrappingLabelWithString:@""];
    row.status.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    [row refresh];

    NSStackView *pathRow = DPClaudeLabeled(@"Claude Code Path", row.path), *tokenRow = DPClaudeLabeled(@"Claude Code Token", tokenLine);
    for (NSView *view in @[ pathRow, tokenRow, row.status ]) {
        [row addArrangedSubview:view];
        [view.widthAnchor constraintEqualToAnchor:row.widthAnchor].active = YES;
    }
    return @[ row ];
}

#pragma mark Patch

static BOOL gFiltering, gLaunched, gOfferedRelaunch;

// The chat helper reads its environment once, when Dia starts it.
static BOOL DPClaudeNeedsRelaunch(DPPatch *patch) {
    if (!DPAgentServerRunning()) return NO;
    BOOL wanted = patch->on && !DPClaudeAIOff() && DPClaudeBinary() && DPClaudeToken();
    return wanted != gTakenOver;
}

static void DPOfferClaudeRelaunch(DPPatch *patch) {
    if (patch->on != DPSavedOn(patch)) return;
    if (!DPClaudeNeedsRelaunch(patch)) gOfferedRelaunch = NO;
    if (DPTesting || !gLaunched || gOfferedRelaunch || !DPClaudeNeedsRelaunch(patch)) return;
    gOfferedRelaunch = YES;
    NSAlert *alert = [NSAlert new];
    alert.messageText = gTakenOver ? @"Relaunch Dia to go back to Dia's own AI" : @"Relaunch Dia to run its chat on Claude Code";
    alert.informativeText = @"Dia's chat helper picks this up when it starts.";
    [alert addButtonWithTitle:@"Relaunch"];
    [alert addButtonWithTitle:@"Later"];
    if ([alert runModal] == NSAlertFirstButtonReturn) DPHandOffAndQuit(@[ @"apply" ]);
}

static void DPApplyClaudeChat(DPPatch *patch) {
    // The launch hook only runs while some filter exists; this one passes every frame through untouched.
    gFiltering = patch->on;
    DPAgentFilter passThrough = ^NSData *(NSData *line, DPAgentReply reply) { return line; };
    DPSetAgentFilters(patch->key, patch->on ? passThrough : nil, nil);
    DPOfferClaudeRelaunch(patch);
}

// The environment and filter must exist before Dia starts its chat helper, and DiaTweaks doesn't call apply at launch.
static void DPInstallClaudeChat(void) {
    DPSetAgentEnvironment(^NSDictionary *(NSString *directory, NSDictionary *original) { return DPClaudeAgentEnvironment(directory, original); });
    DPApplyClaudeChat(&DPClaudeChat);
    DPOnLaunch(^{ gLaunched = YES; });
}

static NSString *DPVerifyClaudeChat(DPPatch *patch) {
    if (gFiltering != patch->on) return patch->on ? @"the chat helper launch hook isn't registered" : @"the chat helper launch hook is registered while the tweak is off";
    if (!patch->on) return nil;
    if (!DPAgentTransportInstalled()) return @"Dia's chat helper launch doesn't reach this tweak";
    if (!DPClaudeBinary()) return @"Claude Code wasn't found; set its path";
    if (!DPClaudeToken()) return @"no Claude Code token; run `claude setup-token` and paste it here";
    if (DPClaudeNeedsRelaunch(patch)) return @"relaunch Dia so its chat runs on Claude Code";
    return nil;
}

DP_PATCH(DPClaudeChat) {
    .key = @"claudeChat",
    .defaultOn = NO,
    .title = @"Claude for Dia Chat",
    .detail = @"Runs Dia’s chat on your own Claude Code and Claude plan instead of Dia’s servers, with all of Dia’s chat features. "
              @"Needs a token from `claude setup-token`. Relaunch Dia after turning it on.",
    .hint = @"Claude Code gets open network access and its own web search and fetch; Dia’s other tools still run in Dia.",
    .symbol = @"terminal",
    .tint = @"systemPurpleColor",
    .order = 262,
    .section = @"AI",
    .disabledBy = @"turnOffAI",
    .settings = DPSettingList({DPSettingString, @"claudeChatPath"}),
    .rows = DPClaudeChatRows,
    .install = DPInstallClaudeChat,
    .apply = DPApplyClaudeChat,
    .verify = DPVerifyClaudeChat,
};
