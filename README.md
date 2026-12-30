# KaM Remake for macOS (Apple Silicon)

Native arm64 macOS port of [KaM Remake](https://github.com/reyandme/kam_remake) r16397 — the open source
engine for *Knights and Merchants*. No Wine, no emulation: the original Pascal engine is compiled with
Free Pascal 3.2.4 + Lazarus 4.8 (Cocoa) and runs as a normal `.app` on macOS 27.

This branch (`macos-arm64`) builds on the FPC/Android port by
[Vadim170](https://github.com/Vadim170/kam-remake-android), which is still included (see below).

**Game data is not included** — you need your own copy of *Knights and Merchants* and the KaM Remake
installer from [kamremake.com](https://www.kamremake.com/download/) (same revision as the engine, r16397).

![Main menu on macOS](macos/docs/main-menu-macos.png)

## Download and install

1. Download `KaM-Remake-r<rev>-arm64.dmg` from **Releases**, drag *KaM Remake* to Applications.
2. The app is ad-hoc signed only (not notarized): first start via System Settings → Privacy & Security →
   "Open Anyway" (or `xattr -cr "/Applications/KaM Remake.app"`).
3. On the first start choose the folder with the KaM Remake game data (the folder that contains `data/`).

## What is different from the Windows version

- Native Cocoa window, Retina, trackpad / mouse-wheel zoom, edge scrolling, macOS folder picker for the data.
- LAN multiplayer between Macs (the lobby shows the host's LAN address; manual IP works too).
- Multiplayer saves are shared: when one Mac saves, the other Macs save the same game under the same name.
- Optional AI-upscaled sprites and smoothed font (Real-ESRGAN, bundled; Settings → Graphics).
- Text input with diacritics, no system alert sound on key presses, white halo for dark-coloured text.

Full list, limitations and licenses: [macos/docs/RELEASE-NOTES.md](macos/docs/RELEASE-NOTES.md).

## Build from source

Needs an Apple Silicon Mac, Xcode or Command Line Tools and Homebrew (`brew install fpc` to bootstrap).

```sh
git clone --branch macos-arm64 --filter=blob:none https://github.com/TatulaMac/kam_remake.git
cd kam_remake
macos/scripts/setup-toolchain.sh   # FPC + lazbuild into ~/kam-toolchain, ~25 min, once
macos/scripts/dmg.sh               # build + bundle + macos/dist/KaM-Remake-r<rev>-arm64.dmg
```

Details (Czech): [macos/README-mac.md](macos/README-mac.md). Project state and history of the port:
[macos/STATE.md](macos/STATE.md), [macos/BUILD_LOG.md](macos/BUILD_LOG.md), fork survey:
[macos/docs/FORKS.md](macos/docs/FORKS.md).

## Credits

- [KaM Remake](https://github.com/reyandme/kam_remake) by the KaM Remake team; original game by Joymania / TopWare.
- FPC/Android port by Vadim Makarov ([Vadim170/kam-remake-android](https://github.com/Vadim170/kam-remake-android)).
- macOS port by TatulaMac together with **Claude** (Anthropic's AI model, working in
  [Claude Code](https://claude.com/claude-code)). Claude wrote the port code, build scripts and documentation;
  every macOS commit carries `Co-Authored-By: Claude`. The working instructions Claude followed are in
  [macos/CLAUDE.md](macos/CLAUDE.md).

License: GNU AGPL v3 ([LICENSE.txt](LICENSE.txt)) · original readme: [README.KaM_Remake.md](README.KaM_Remake.md)

## Android

The FPC/Android port this branch is based on is still in the source tree (`android/`), but it is not built or
tested here. For the Android version use the original repository
[Vadim170/kam-remake-android](https://github.com/Vadim170/kam-remake-android) ([android/README.md](android/README.md)).
