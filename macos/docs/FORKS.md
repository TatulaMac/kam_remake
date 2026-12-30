# KaM Remake – fork survey (2026-12-10)

Method: GitHub API (repo metadata, fork list of `Kromster80/kam_remake` + `reyandme/kam_remake`,
121 forks, sorted by last push), `compare` API against `reyandme/kam_remake:master`, then a local
blobless clone with fork branches fetched and diffed. Web search for other ports (macOS/Linux).

## Candidates

| Repo / branch | Last push | vs upstream master | Lazarus/FPC | ARM (aarch64) | macOS | Notes |
|---|---|---|---|---|---|---|
| **reyandme/kam_remake** `master` | 2026-11-09 | – (upstream) | `KaM_Remake.lpi`/`.lpr` present, kept updated (last 2025-11), single "Default" build mode, Windows paths (`\`), LCL only | no | no | Active main upstream (Delphi-first). 94 files already have `IFDEF UNIX/LINUX/DARWIN` branches (mostly in `src/ext` libs). |
| Kromster80/kam_remake | 2026-06-23 | archived | same as above (older) | no | no | Read-only since Dec 2024. Not a base. |
| ptitSeb/kam_remake | 2019-04-28 | very old | has `.lpi` | intended ARM Linux, WIP | no | 7 years stale. Not a base. |
| **Vadim170/kam-remake-android** `android/r16397` | 2026-10-17 | **+4 / −39**, clean merge into master | **FPC 3.2.2 (`brew install fpc`), whole engine compiles for aarch64** | **yes, native arm64, reported playable** | build host is macOS | Android-specific code under `{$IFDEF ANDROID}`. Valuable generic pieces: `src/common/KM_FpcCompat.pas`, `{$OPTIMIZATION NOCSE}` for FPC 3.2.2 aarch64 codegen bug, **PascalScript aarch64 patch** (`android/toolchain/patches/pascalscript-aarch64.patch`, script event handlers), OpenAL changes in `src/ext/openal.pas`, BASS-API shim over OpenAL/vorbis/minimp3 (`android/native/bass_android.c`), `DelphiUnicode` mode note (string = UnicodeString). |
| constantinepetrov/android `codex/android-native-port` | 2026-11-03 | +259 / −16 | FPC 3.2.2 probes | partial (probes, CI diagnostics) | no | Experimental, AI-generated, mostly diagnostics/probes; not a finished port. Reference only. |
| codeberg.org/phix/openkam (OpenKaM) | ? | forked at r6720 (2014-era) | Lazarus/`lazbuild`, Linux | no | no | Very old code base, diverged. Reference only. |
| Xmasjos/kam_remake | 2026-11-17 | +45 / −8781 | – | – | – | Old translation work. Irrelevant. |
| ~110 other forks | – | 0 ahead | – | – | – | Plain mirrors, nothing new. |

No fork with macOS (Darwin/Cocoa) support was found. The official site only mentions Wine/WineSkin for Mac.

## Decision

**Base: `reyandme/kam_remake` master + merge of `Vadim170/kam-remake-android` branch `android/r16397`**
(verified with `git merge-tree`: merges without conflicts).

Why:
- upstream master is the active, current code (latest fixes, network protocol matches current servers);
- the Android fork is the only code proven to compile the whole engine with Free Pascal for **aarch64**,
  and it solved the hard ARM-specific problems (PascalScript calling convention on aarch64, FPC 3.2.2
  codegen bug, Unicode string mode, OpenAL audio, BASS replacement) – exactly what we need on Apple Silicon;
- Android-only parts are isolated (`android/` dir, `{$IFDEF ANDROID}`), so they do not interfere with a
  Cocoa (LCL) desktop build. We will enable the generic fixes for `DARWIN` too, using `{$IFDEF}` guards.

Fallback if the merge turns out harmful at compile time: build from plain upstream master and
cherry-pick only individual fixes from the Android branch.
