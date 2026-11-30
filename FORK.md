# DouweBos/DiaTweaks

A fork of [JaceThings/DiaTweaks](https://github.com/JaceThings/DiaTweaks) with a few extra tweaks built in.
`main` is an upstream commit with this fork's commits on top. It's rebased, never merged; `.upstream-base` records the upstream commit.

Releases are tagged `vMAJOR.MINOR.PATCH.BUILD`: the upstream release the fork is based on, plus a build number for the fork's releases on top of it, starting at 1 for each new upstream version. Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds `DiaTweaks.zip` into a draft release; publish the draft to offer it to `diatweaks update`.

## What the fork changes

- Updates, release notes and the optional-tweak catalog come from this fork. The wiki and bug reports still go to upstream.
- `src/dylib/Patches/LittleDia/Launcher.m` hands ⌥⌘N to `DPLittleDiaLauncherReplacement` when it's set; the fork's floating bar sets it, and takes over Ask Where to Go First's description and settings.
- `src/dylib/Patches/LittleDia/Window.m` calls `DPPrepareLittleDiaWindow` when a Little Dia window opens or becomes a normal window, and skips activating Dia when it returns YES; Open Over Full-Screen Apps sets it.
- `src/dylib/Patches/LittleDia/Bar.m` keeps the Open in button hidden until it knows the page's profile, so it never flashes "Open in Dia" first.
- `LittleDiaExtras` sets four more hooks declared in `src/dylib/Patches/LittleDia/LittleDia.h`:
  - `DPReuseLittleDiaWindow` and `DPLittleDiaSkipsLink`, called from `Route.m`;
  - `DPLittleDiaProfileForLink`, called from `DPSendToLittleDia` in `Extension.m`;
  - `DPLittleDiaChoseProfile`, called from the profile menu in `Bar.m`.
  `Window.m` also records the link each window opened with, and adds `DPShowLittleDiaAgain`, `DPLittleDiaLive` and `DPLittleDiaPromoted`.
- Built-in tweaks:

| Folder in `src/dylib/Patches/` | Switch in Dia → Settings → Patches | What it does |
|---|---|---|
| `LittleDiaGlobalShortcut` | Links → Little Dia → Global Little Dia Shortcut, Ask Where to Go First, Open Over Full-Screen Apps | Opens Little Dia from any app (⌥⌘N by default), on top of full-screen apps. Replaces upstream's launcher with a floating command bar, like Arc's Little Arc, with suggestions, site search and a calculator. |
| `LittleDiaExtras` | Links → Little Dia → ⌥⌘-Click Opens in Little Dia, Sites That Open as Tabs, Remember Profile per Site, Close Unused Windows, Reopen Closed Little Dia Window | Little Arc behaviors: ⌥⌘-click a link to open it in Little Dia; links from other apps to listed sites skip Little Dia so Dia's Link Rules route them; a link that's already open brings its window back; the profile chosen for a site is reused; unused windows close after a while and come back with ⌥⇧⌘T; Dia's Dock menu shows or hides all Little Dia windows. |
| `LittleDiaToasts` | Links → Little Dia → Little Dia Toasts | Shows Dia's "Copied Current URL" toast in Little Dia. |
| `ClaudeChat` | AI → Claude for Dia Chat | Off by default. Runs Dia's own chat agent on your local Claude Code. Needs a `claude setup-token` token. See [docs/agent-protocol.md](docs/agent-protocol.md). |
| `DiaAgentLogger` | AI → Dia Agent Logger | Research only, off by default. Logs Dia's chat traffic to `~/Desktop/dia-agent-frames.jsonl`, prompts and page content included. |

## Build and install

```sh
make && make check
./install.sh
```

## Updating from upstream

Run `/rebase-upstream` in Claude Code. It picks the newest upstream release at least 7 days old, reviews every upstream commit since `.upstream-base` for security risks, and only then rebases.
