---
name: rebase-upstream
description: Rebase this DiaTweaks fork onto the newest JaceThings/DiaTweaks release that is at least 7 days old, after a security review of every upstream commit since the current base. Use when the user wants to update the fork, pull in upstream, or rebase onto a new DiaTweaks release.
---

# Rebase the fork onto upstream

`main` is an upstream commit (recorded in `.upstream-base`) with this fork's commits on top. Never merge upstream; always rebase. Stop and report at any failed gate: don't work around one.

Use `gh` and `jq`. Put scratch files in the session scratchpad.

## 1. Pick the target release

```sh
git fetch upstream --tags --force
gh release list -R JaceThings/DiaTweaks --limit 30 --json tagName,publishedAt,isDraft,isPrerelease
```

For each non-draft, non-prerelease tag, newest first, its **age** is from the latest of:
- the release's `publishedAt`
- the `updatedAt` of its `DiaTweaks.zip` asset (`gh release view <tag> --json assets`); upstream re-ships a release by replacing the zip
- the tagged commit's committer date (`git log -1 --format=%cI <tag>^{commit}`); upstream also moves tags with `git tag -f`

The target is the newest tag whose age is at least 7 days **and** that descends from the current base (`git merge-base --is-ancestor <base> <tag>^{commit}`). If none qualifies, report the newest release and the date it becomes eligible, then stop.

If `.upstream-base` names a tag and that tag now points at a different commit than `commit=`, say so: upstream moved it.

## 2. Security review: `<base>..<target>`

Collect the material:

```sh
git log --reverse --format='%H %an <%ae> %cI %s' <base>..<target>
git diff --stat <base> <target>
git diff <base> <target> > "$SCRATCH/upstream.diff"
```

Run these mechanical checks yourself and include the results:
- **Authors** in the range who never appear in `git log <base>`.
- **Unverified commits**: `gh api repos/JaceThings/DiaTweaks/commits/<sha> --jq .commit.verification.verified` for each commit.
- **Binary or opaque files** added or changed: `git diff --numstat` rows with `-`, and `.car`, `.dylib`, `.zip`, `.bin` and similar.
- **Sensitive paths** touched: `install.sh`, `scripts/`, `Makefile`, `.github/`, `cli/`, `src/diapatch/`, `src/dylib/Updates/`, `src/dylib/Local/`, anything under `Passkeys` or `Passwords`.
- **New URLs and hosts** on added lines (`^\+.*https?://`).
- **New process, signing and keychain calls** on added lines: `curl`, `wget`, `NSTask`, `posix_spawn`, `system(`, `popen`, `codesign`, `security `, `SecItem`, `Keychain`, `osascript`, `TeamIdentifier`, `base64`, `eval`, `exec`.

Then start **one fresh `general-purpose` agent** (not a fork) to review the diff. Give it the commit list, the diff path, the mechanical results, and this brief, but not your own opinion:

> Review this range of upstream DiaTweaks commits for anything that would be a risk to merge into a fork that patches and re-signs the user's Dia browser. Flag: data sent off the machine or new network endpoints; changes to where updates, releases or tweak catalogs come from; changes to code signing, the signing identity, keychain or password/passkey handling; install or build scripts that download or execute code; CI workflow changes that publish or use secrets; obfuscated, encoded or minified code; bundled binaries; code that runs a shell or other processes; anything that doesn't match its commit message. For each commit return: sha, verdict (`clear`, `look`, `block`), and for anything not clear the `file:line` and one sentence why. Read the diff, don't assume from commit titles.

Show the user a table: commit, author, title, verdict, note. **Anything other than all `clear` stops here**: list the flagged commits and ask the user whether to continue.

## 3. Rebase

Check the tree is clean (`git status --porcelain`), then:

```sh
git branch backup/pre-rebase-$(date +%Y%m%d) main
git rebase --onto <target> <base> main
```

Resolving conflicts:
- Only change the fork's own commits. Upstream's side wins everywhere else, except the lines the fork deliberately changes.
- Known hotspots:
  - the release, compare and catalog URLs in `src/diapatch/main.m`, `src/dylib/Local/Catalog.m` and `src/dylib/Updates/Updates.m` must stay on `DouweBos/DiaTweaks`
  - the `DPLittleDiaLauncherReplacement` hooks in `src/dylib/Patches/LittleDia/Launcher.m` and `LittleDia.h`: `DPToggleLittleDiaLauncher`, `DPHideLittleDiaLauncher` and `DPLittleDiaLauncherVisible` must each defer to them first
  - the `DPPrepareLittleDiaWindow` hook in `src/dylib/Patches/LittleDia/Window.m` and `LittleDia.h`: keep both calls (in `DPClaim` before the window is shown, where its result skips `activateIgnoringOtherApps`, and in `DPPromoteLittleDiaWindow`)
  - the `LittleDiaExtras` hooks: `DPReuseLittleDiaWindow` (in `DPOpenInLittleDia`) and `DPLittleDiaSkipsLink` (in both link handlers) in `Route.m`, `DPLittleDiaProfileForLink` in `DPSendToLittleDia` in `Extension.m`, `DPLittleDiaChoseProfile` in `DPShowProfiles` in `Bar.m`, and `DPLinkKey`, `DPShowLittleDiaAgain`, `DPLittleDiaLive` and `DPLittleDiaPromoted` in `Window.m`
  - the Open in button in `src/dylib/Patches/LittleDia/Bar.m`: keep `DPRevealOpenButton`, the button hidden in `DPMakeBar` until it's named, and the `DPNameOpenButton` call in `DPRelayoutLittleDiaBars`
  - `-framework Carbon` on the dylib link line in `Makefile`
  - the tweak and row counts in `tests/settings-cleanup.m` and `tests/local-tweaks.m`: recompute them from the new upstream counts plus the fork's 5 patches and 2 top-level rows, rather than picking a side
  - the fork's options in `.github/ISSUE_TEMPLATE/bug.yml`
  - `README.md`: keep the fork's title and intro, the `DouweBos` clone URL, and its own Updating section and update notes in the FAQ; take upstream's wording everywhere else
- If a conflict is in code you don't understand, or upstream changed an API the fork's patches use in a way you can't adapt cleanly, run `git rebase --abort` and report.

Update `.upstream-base` (`commit=<target sha>`, `tag=<tag>`, `reason=`), then fold it into the fork's first commit:

```sh
git commit --fixup=<sha of the fork's first commit> .upstream-base
GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash <target>
```

## 4. Verify

```sh
make -j$(sysctl -n hw.ncpu) && scripts/check-patches && make check
grep -rn "JaceThings/DiaTweaks" src/diapatch/main.m src/dylib/Local/Catalog.m src/dylib/Updates/Updates.m   # must print nothing
```

`make check` has a timing-sensitive updates test. If only that fails, rerun `make check` once. Any other failure blocks.

`make test` and `./install.sh` restart the user's Dia: only run them when the user says so.

## 5. Report and hand off

Report: old base → new base (tag, sha, age), the review table, the conflicts and how you resolved each, and the verification results. Say plainly what you skipped.

Then ask before each of these, separately:
- `git push --force-with-lease origin main`
- `./install.sh` (and `make test`)
- tagging a release: `v<upstream version>.<build>`, where build restarts at 1 on a new upstream version and goes up by one otherwise (`git tag -l 'v*.*.*.*'`). Push the tag, wait for the Release workflow's draft, write its notes, then `gh release edit <tag> --draft=false`
- deleting the `backup/pre-rebase-*` branch
