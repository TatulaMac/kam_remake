# CLAUDE.md – KaM Remake → native macOS (Apple Silicon) build

## Goal
Build **KaM Remake** (Knights and Merchants remake) from GitHub as a **native arm64 macOS app (`.app`)**
for **macOS 27.0 on Apple Silicon**. Deliver a runnable `KaM Remake.app` plus reproducible scripts, so
further phases (fixes, packaging, DMG, signing) can continue from a clean, documented state.

The user (TatulaMac) is Czech and has **no experience with Lazarus/Free Pascal**. 
**Always communicate with the user in Czech.** Keep code, comments, commit messages and file names in English.
Keep summaries short; explain every command the user must run themselves.

## Known facts (verified Dec 2026 – re-check before relying on them)
- `reyandme/kam_remake` is the main upstream. It is written in **Delphi** (Windows-first). Not directly buildable on macOS.
- `Kromster80/kam_remake` is **archived** (since Dec 2024), read-only.
- `ptitSeb/kam_remake` is a fork aimed at **ARM/Linux** devices, status WIP. It has `KaM_Remake.lpi` (Lazarus project)
  in the repo root, plus Delphi files (`.dpr`, `.dproj`) and Windows DLLs (bass, libzplay, ogg, vorbis). 
  Whether it supports macOS/aarch64 is **NOT verified** – find out.
- There may be other forks with Lazarus/Linux/macOS work. **Survey forks yourself** (GitHub fork network of
  reyandme/kam_remake and Kromster80/kam_remake, issues, PRs, branches) and pick the most promising base.
  Document the comparison in `docs/FORKS.md`.
- Homebrew cask `lazarus` is **disabled** (deps `fpc-laz`, `fpc-src-laz` fail Gatekeeper). Do not use it.
- Recommended toolchain route: **fpcupdeluxe** (`LongDirtyAnimAlf/fpcupdeluxe`, `aarch64-darwin-cocoa` build).
  - It must be un-quarantined: `xattr -cr <app>`.
  - Forum reports: FPC `fixes-3.2` or `3.3.1`, Lazarus `trunk` or `fixes-4.0`; do NOT use the "Stable" button.
  - Forum reports: FPC can be incompatible with new Xcode Command Line Tools; full Xcode (reports mention Xcode 15) may be needed.
  - All of this is reported for macOS 14–26. macOS 27 is **untested** – expect surprises and record them.
- The game needs data files from the **original Knights and Merchants** game. The user owns it. Never download,
  bundle or redistribute original game assets. Ask the user for the path to their copy when needed.

## Working rules
- Work only in the project directory (default `~/Developer/kam-remake-mac`). Toolchain lives under the fpcupdeluxe install dir.
- **No `sudo`, no system-wide changes, no disabling Gatekeeper/SIP** without explicit user approval. Use ad-hoc signing
  (`codesign -s -`) for local builds.
- Before installing or downloading anything large, tell the user what and why (one sentence).
- Check existing state first (`which fpc lazbuild`, `xcodebuild -version`, `find ~ -name lazbuild -maxdepth 5`) – do not reinstall what works.
- Use git: separate branch (`macos-arm64`), small commits, one logical fix per commit. Keep every source change as a
  commit so it can be exported as a patch (`git format-patch`).
- Never rewrite or "clean up" upstream code beyond what is needed to compile/run on macOS. Prefer `{$IFDEF DARWIN}` guards over deleting code.
- If the same approach fails **3 times**, stop, summarize what you tried, and change strategy or ask the user.
- When a build fails, save the full log to `logs/` and show the user only the relevant tail (≈40 lines).

## Files you must maintain
- `STATE.md` – current phase, what works, what is blocked, exact next step. **Update after every milestone.** A future session must be able to continue from this file alone.
- `BUILD_LOG.md` – chronological log: command, result, decision.
- `docs/FORKS.md` – fork comparison and the reasoning for the chosen base.
- `scripts/` – `setup-toolchain.sh`, `build.sh`, `bundle.sh` (idempotent, documented, runnable by a novice).
- `patches/` – exported patches of all source changes.
- `README-mac.md` – short Czech instructions for the user: how to rebuild, how to run, where the game data goes.

## Phases (finish and record each before moving on)
0. **Recon** – environment check, fork survey, choose base, write `SPEC.md` (goal, chosen base, risks, plan). Show it to the user before big steps.
1. **Toolchain** – working `fpc` + `lazbuild` for `aarch64-darwin`, cocoa LCL. Verify with a hello-world program.
2. **First compile** – `lazbuild --ws=cocoa --os=darwin --cpu=aarch64 KaM_Remake.lpi` (adjust to the actual project/build modes).
3. **Port fixes** – resolve compile and link errors (see hints).
4. **Run** – executable starts, reaches the menu with the user's game data.
5. **Bundle** – `KaM Remake.app` (Info.plist, icon from `KaM_Remake.ico` → `.icns`, bundled dylibs with fixed `@rpath`/`install_name_tool`, ad-hoc codesign, remove quarantine for local testing).
6. **Handoff** – update `STATE.md`, list open problems and proposed next phases (e.g. DMG, notarization, audio/multiplayer fixes).

## Porting hints (hypotheses, not verified – confirm against the code)
- Delphi units using Windows APIs (`Windows`, `ShellAPI`, `MMSystem`, registry, `madExcept`, `FastMM4`) need `{$IFDEF}` guards or stubs on Darwin.
- Bundled DLLs (BASS, libzplay, ogg, vorbis) are Windows-only. Find the audio path the Linux fork uses (OpenAL? SDL?) and use macOS equivalents (system OpenAL framework; `brew install libogg libvorbis` if required; check arm64 architecture with `lipo -info`).
- OpenGL is deprecated on macOS but should still be linkable via `-k-framework -kOpenGL` (verify on macOS 27).
- Case-sensitive vs. case-insensitive file names and path separators between Linux code and macOS.
- Missing Lazarus packages (`.lpk`) appear as clear errors; install via `lazbuild --add-package` / Online Package Manager.

## Definition of done
`KaM Remake.app` is arm64-only (`file`/`lipo -info` confirms), launches on macOS 27.0 without Rosetta, shows the main menu using the
user's game data, and everything is reproducible from `scripts/` + `STATE.md`. If full success is impossible, `STATE.md` must state
precisely how far it got and what blocks it.
