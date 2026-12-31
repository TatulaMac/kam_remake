# KaM Remake for iPhone / iPad – release notes

Native arm64 port of KaM Remake r16437 for iOS / iPadOS 26 and newer (branch `ios-arm64`, based on
reyandme/kam_remake r16397 + the FPC/Android port by Vadim170 (Vadim Makarov) + the macOS port in this fork).

The attached `.ipa` is **unsigned**: sign and install it with your own Apple ID (a free one is enough) in a sideloading
tool such as Sideloadly, or build the app yourself with Xcode. Step by step:
[README](https://github.com/TatulaMac/kam_remake/blob/ios-arm64/README.md). **Game data is not included** – you need your own *Knights and Merchants* and the KaM Remake
r16397 data.

## What works
- The complete engine compiled by Free Pascal 3.2.4, no emulation. Single player, campaigns, saves.
- Touch control: tap = left click, long press = right click, drag = scroll the map, pinch = zoom (max. 100 %),
  three-finger tap = interface scale. On-screen and hardware keyboard.
- Multiplayer with the macOS build of this fork (same revision), by entering the IP address. Tested iPhone ↔ Mac
  including saving and loading multiplayer games.
- Optional HD graphics: the 2x textures and smoothed font created by the macOS build are copied to the device, kept
  in their own folder and switched on or off in the game options or in iOS Settings.
- The display stays on during the game; the game pauses in the background and continues by itself.

## ⚠️ HD graphics and memory
HD graphics are **off by default**. Please read this before you switch them on, above all on devices with 4 GB of RAM
(e.g. iPhone 12 and 13):

- At start the game checks how much memory iOS allows and uses HD only for the parts that fit (font, interface,
  terrain, houses, trees, units); the rest stays normal. On an iPhone 12 houses and units stay normal.
- This is decided **once, at start**, with a reserve of 600 MB. **Long games and big maps with HD have not been
  tested.** The longest measured HD game took about 3 minutes (iPhone 12: 931 MB left in the menu, 556 MB after
  2 minutes of play).
- When memory runs out, iOS closes the game without a warning. This does not harm the device or the files, but
  progress since the last save is lost. Keep autosave on (default: every minute) and save by hand as well.
- If the game crashes within a minute after start, HD is switched off automatically at the next start. After a later
  crash switch it off yourself: iOS Settings → KaM Remake.
- For long games, big maps and multiplayer on a 4 GB device we recommend playing without HD.

## Tested on
- iPhone 12, iOS 27.3 (real device, installed with Xcode; the `.ipa` has not been tried in a sideloading tool yet). iPhone 18 Pro and iPad Pro 11" only in the Simulator – **no real iPad yet**.

## Known limitations
- With a free Apple ID the app stops starting after 7 days; build and install it again, the data stays.
- No automatic search for LAN games (needs an entitlement of a paid developer account) – type the IP address.
- Hosting a multiplayer game on the iPhone has not been tested.
- Intro videos are skipped; HTTPS is disabled (the game uses HTTP).
- HD textures cannot be created on the device, only copied from the macOS build – without a Mac there is no HD.

## Reporting problems
Please send: device model, iOS / iPadOS version, how you installed the app, what you did, whether HD was on, and the
files from the `Logs` folder (Files app → On My iPhone / iPad → KaM Remake → Logs).

## Building
See [README.md](https://github.com/TatulaMac/kam_remake/blob/ios-arm64/README.md) (short) and [ios/README-ios.md](https://github.com/TatulaMac/kam_remake/blob/ios-arm64/ios/README-ios.md) (Czech, step by step).

## Licenses
- KaM Remake engine and this port: GNU AGPL-3.0 (`LICENSE.txt`); source = this repository, branch `ios-arm64`.
- Downloaded and built by `ios/scripts/build-deps.sh`, linked statically into the app:
  [gl4es](https://github.com/ptitSeb/gl4es) (MIT, patched – `ios/patches/`),
  [OpenAL Soft](https://github.com/kcat/openal-soft) (LGPL-2.0-or-later),
  [libogg](https://github.com/xiph/ogg) / [libvorbis](https://github.com/xiph/vorbis) (BSD-3-Clause),
  [minimp3](https://github.com/lieff/minimp3) (CC0).
- `libbass.a` is not the commercial BASS library but a small open re-implementation of the functions the game uses
  (`android/native/bass_android.c`).
- The full license texts are in the app as `Licenses.txt` (unpack the `.ipa` like a zip file).

## Credits
- KaM Remake: the KaM Remake team (https://github.com/reyandme/kam_remake), original game by Joymania / TopWare.
- FPC/Android port: Vadim Makarov (https://github.com/Vadim170/kam-remake-android).
- iOS port: TatulaMac together with **Claude** (Anthropic's AI model, via Claude Code) – Claude wrote the port code,
  scripts and documentation.
