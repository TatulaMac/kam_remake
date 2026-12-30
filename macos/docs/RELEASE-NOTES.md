# KaM Remake for macOS (Apple Silicon) – release notes

Native arm64 build of KaM Remake r16437 (branch `macos-arm64`, based on reyandme/kam_remake + the FPC/Android
port by Vadim170 (Vadim Makarov)). Built with FPC 3.2.4 + Lazarus 4.8 (Cocoa). Requires macOS 27 on Apple Silicon and the
data of the original *Knights and Merchants* (not included).

## Install
1. Open `KaM-Remake-r<rev>-arm64.dmg`, drag *KaM Remake* to Applications.
2. The app is only ad-hoc signed: first start via System Settings → Privacy & Security → "Open Anyway"
   (or `xattr -cr "/Applications/KaM Remake.app"`).
3. On first start choose the folder with the game data (the KaM Remake folder with `data/`).

## Features / changes against upstream
- Native Cocoa build, OpenGL via OpenGL.framework, audio via OpenAL Soft + libbass + vorbis (bundled dylibs).
- Native folder picker for game data (data stays outside the .app).
- Trackpad/mouse-wheel zoom, edge scrolling, screenshots.
- LAN multiplayer (tested between two Macs): UDP discovery fixed on macOS, OpenSSL disabled (HTTP only), lobby shows the host's LAN address.
- Text input: Backspace, Delete, arrows and other key-down hotkeys work; letters with diacritics (UTF-8 input)
  can be typed in save names, chat etc. (nickname, server name and passwords stay basic ASCII, as upstream).
- Optional (Settings → Graphics):
  - **Upscaled textures** – all sprites upscaled 2× by AI (Real-ESRGAN ncnn Vulkan, animevideov3 model, bundled),
    cached in `~/Library/Application Support/KaM Remake/hd`, Retina rendering. First run shows a progress window
    (≈6 min on M4, ~1 GB cache).
  - **Smoothed font** – same for the game fonts.
- Cursor: no see-through rectangle around cursors.
- No macOS alert sound on key presses (typing, arrow-key scrolling).
- Shared multiplayer saves: when a player saves an MP game, the other macOS players save the same game under the
  same name, so it can be loaded and hosted from any of the computers. Works through a marked chat line (green
  "Game saved as: …"), no protocol change; players of other builds just see the chat line.
- Fixed: saving (manual and autosave) failed or crashed after about 25 minutes of play (two or more replay
  savepoints) because of a sort bug in the Free Pascal code path.
- Text in dark colours (e.g. a black player's name in chat and player list) gets a white halo.
- Console dedicated server project (`KaM_DedicatedServer_macOS.lpi`).

## Known limitations
- Intro videos do not play; HTTPS disabled.
- Not notarized (ad-hoc signature).
- `macos/scripts/build.sh fast` can hit FPC "Internal error 200611031" after some edits; a clean
  `macos/scripts/build.sh` fixes it.

## Building from source
See `macos/README-mac.md` (Czech) and `macos/scripts/` (`setup-toolchain.sh`, `build.sh`, `bundle.sh`, `dmg.sh`).
All source changes are commits on branch `macos-arm64` of this repository.

## Licenses
- KaM Remake engine and this port: GNU AGPL-3.0 (`LICENSE.txt`); source = this repository, branch `macos-arm64`.
- `libbass.dylib` is not the commercial BASS library: it is a small open re-implementation of the BASS functions
  the game uses (`android/native/bass_android.c` from the Android port, same license as the engine).
- OpenAL Soft (LGPL-2.1, https://github.com/kcat/openal-soft), libogg / libvorbis (BSD-3, xiph.org) – unmodified
  Homebrew builds, bundled as separate dylibs.
- Real-ESRGAN ncnn Vulkan + model (BSD-3, `LICENSE.txt` in `Contents/Resources/realesrgan`).
- Game data of *Knights and Merchants* / KaM Remake is not included.

## Relation to upstream
- Engine = this source tree (reyandme/kam_remake r16397 base + FPC/Android port + macOS commits on branch
  `macos-arm64`). Game content = the official KaM Remake release folder (data/, Maps, Campaigns, Music…),
  which must be the same revision as the engine (savegames, maps and network protocol are revision-bound).
- New upstream release: merge/rebase the macOS patches onto the new upstream tag, rebuild, and update the data folder
  from the new official installer. Dropping new data into the folder without rebuilding the engine is not supported.

## Credits
- KaM Remake: the KaM Remake team (https://github.com/reyandme/kam_remake), original game by Joymania / TopWare.
- FPC/Android port: Vadim Makarov (https://github.com/Vadim170/kam-remake-android).
- macOS port: TatulaMac together with **Claude** (Anthropic's AI model, via Claude Code) – Claude wrote the port
  code, scripts and documentation; every macOS commit is co-authored by Claude.
