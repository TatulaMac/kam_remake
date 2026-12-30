# SPEC – KaM Remake as a native arm64 macOS app

## Goal
`KaM Remake.app`: native arm64 (no Rosetta), runs on macOS 27 (this Mac: 27.2.1, Mac mini M4),
reaches the main menu with the user's own Knights and Merchants / KaM Remake data.
Everything reproducible from `scripts/` + `STATE.md`.

## Environment (verified 2026-12-10)
- macOS 27.2.1 (26B131), arm64, Mac mini M4.
- **Full Xcode 27.1** at `/Volumes/<external disk>/Aplikace/Xcode.app` (active via `xcode-select`) + CLT 27.2 (SDKs 26.5, 27.2).
  Note: `xcrun --show-sdk-path` returns the CLT SDK, while `xcodebuild` cannot find it → mixed setup; build scripts will pass the SDK path explicitly.
- No `fpc`, `lazbuild`, fpcupdeluxe yet. Homebrew present (has `sdl2`, `sdl3`, `ffmpeg`, `mpg123`, `innoextract`; no `libogg`/`libvorbis`/`openal-soft`).
- Free space: home 24 GB, external disk 334 GB. **Paths with spaces** (`/Volumes/<external disk>/...`) – FPC/make often break on spaces.

## Chosen base (details in `docs/FORKS.md`)
`reyandme/kam_remake` master **+ merge of `Vadim170/kam-remake-android` `android/r16397`** (clean merge).
The Android fork already compiles the whole engine with FPC for aarch64 and contains the ARM fixes
(PascalScript aarch64, FPC 3.2.2 codegen workaround, OpenAL, BASS replacement).
Our work: git branch `macos-arm64` in `src/kam_remake`.

## Toolchain plan
1. **fpcupdeluxe** v2.4.0l `aarch64-darwin-cocoa` (~6 MB download, installs ~2–3 GB into `~/fpcupdeluxe`,
   path without spaces), FPC `fixes-3.2`, Lazarus `fixes-4.0`, un-quarantine with `xattr -cr`. Verify with hello world (console + Cocoa LCL window).
   It is a GUI app → the user may need to click "Install" (I will say exactly what), result recorded.
2. **Fallback (scripted, reproducible):** `brew install fpc` (3.2.2, ~100 MB, only as bootstrap compiler) →
   build FPC fixes-3.2 + Lazarus fixes-4.0 from git sources into `~/kam-toolchain` with `make` → `lazbuild`.
   This is what `scripts/setup-toolchain.sh` will do in any case, so the build is reproducible without GUI.

## Porting plan (phases 2–3)
- Lazarus build mode `macos-arm64` in `KaM_Remake.lpi` (unix paths, `--ws=cocoa --os=darwin --cpu=aarch64`, `-k-framework -kOpenGL`).
- Enable generic FPC/aarch64 fixes from the Android fork for `DARWIN` (`{$IFDEF}`), keep Windows code intact.
- Expected problem areas: Windows units (`Windows`, `MMSystem`, `ShellAPI`, registry, madExcept, FastMM),
  OpenGL context in LCL Cocoa (`OpenGLContext`/`TOpenGLControl`, legacy GL 2.1 compatibility profile on macOS),
  audio (BASS/libzplay are Windows DLLs → OpenAL.framework for effects + port of the BASS shim with
  `brew` libogg/libvorbis for music; first step: may run **without music** if needed),
  videos (VLC – disabled at first), multiplayer secure auth (closed-source unit → MP likely disabled, as on Android),
  case-sensitive file names in data paths, settings/log paths (`~/Library/Application Support/KaM Remake`).

## Data
Never downloaded or bundled. When needed (phase 4) I ask the user for the path to their KaM Remake / KaM installation.
The app will read data from an external folder (configurable), not from inside the `.app`.

## Bundle (phase 5)
`scripts/bundle.sh`: `KaM Remake.app` with Info.plist, `.icns` from `KaM_Remake_Icon.png`, dylibs copied to
`Contents/Frameworks` with fixed `install_name_tool` paths, ad-hoc `codesign -s -`, `lipo -info` check = arm64 only.

## Risks
| Risk | Impact | Mitigation |
|---|---|---|
| fpcupdeluxe fails on macOS 27 (reported failures already on 26.1) | toolchain | scripted source build (fallback) |
| FPC 3.2.x vs Xcode 27 linker (`ld` warnings/errors, e.g. `-macosx_version_min`) | link | FPC fixes-3.2 / trunk, linker options, record findings |
| LCL Cocoa + OpenGL on macOS 27 (deprecated GL) | rendering | GL 2.1 legacy profile; worst case custom NSOpenGL host |
| PascalScript on aarch64-darwin (calling convention differs slightly from Linux/Android aarch64) | mission scripts | Android patch + Darwin ABI check |
| Spaces in project path | build | toolchain in `~`, build via path/symlink without spaces if needed |
| Audio libs only for Windows | no sound/music | OpenAL.framework + ogg/vorbis via brew; music may come later |
| Multiplayer auth unit not open-source | no MP | out of scope, documented |

## Phases
0 Recon ✅ (approved by user 2026-12-10) · 1 Toolchain · 2 First compile · 3 Port fixes · 4 Run (needs your data path) · 5 Bundle · 6 Handoff.

## Next main goal after phase 6 (user decision 2026-12-10): LAN multiplayer between two Macs
- Upstream already supports building without the closed-source auth unit: `{$DEFINE DBG_SKIP_SECURE_AUTH}` in
  `KaM_Remake.inc` → uses `src/net/KM_NetAuthUnsecure.pas`. Both Macs run the same build, so auth matches.
  (Such a build cannot join official servers with Windows players – fine for local LAN.)
- Networking on FPC uses LNet (`KM_NetServerLNet`, `KM_NetClientLNet`, `KM_NetUDPLNet`) – already in the tree.
- Keep this in mind during porting: do not disable networking units, only the secure-auth unit.
- Things to check then: LAN server discovery (UDP broadcast) through macOS firewall / Local Network privacy prompt,
  `NSLocalNetworkUsageDescription` in Info.plist, determinism between two arm64 builds (same binary → OK).
