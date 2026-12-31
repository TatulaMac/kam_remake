# KaM Remake for iPhone and iPad

Native iOS / iPadOS port of [KaM Remake](https://github.com/reyandme/kam_remake) r16397 — the open source engine for
*Knights and Merchants*. No emulation: the original Pascal engine is compiled with Free Pascal 3.2.4 for
`arm64-apple-ios` and runs in a small Objective-C host app (OpenGL through gl4es, sound through OpenAL Soft).

> This is the branch `ios-arm64`. Looking for the **macOS** version? → branch
> [`macos-arm64`](https://github.com/TatulaMac/kam_remake/tree/macos-arm64) and
> [Releases](https://github.com/TatulaMac/kam_remake/releases).

**Game data is not included** — you need your own copy of *Knights and Merchants* and the KaM Remake installer from
[kamremake.com](https://www.kamremake.com/download/) (same revision as the engine, r16397).

Two ways to get it on your device, both work with a free Apple ID:

- **No Mac:** download the unsigned `.ipa` from [Releases](https://github.com/TatulaMac/kam_remake/releases) and sign
  it with a sideloading tool, see [Install the .ipa](#install-the-ipa-without-a-mac).
- **With a Mac:** build it yourself with Xcode, see [Build and install](#build-and-install).

Status: plays on an iPhone 12 (iOS 27.3), including multiplayer with the macOS version. iPad only tested in the
Simulator. Full list, limitations and licenses: [ios/docs/RELEASE-NOTES.md](ios/docs/RELEASE-NOTES.md).

## ⚠️ HD graphics need a lot of memory

The optional HD (2x) graphics are off by default. The game loads only the HD parts that fit into the memory of the
device, but **long games and big maps with HD have not been tested**. On devices with little RAM (4 GB, e.g. iPhone 12
and 13) iOS may close the game during play, and progress since the last save is lost. Keep autosave on, save often, or
play without HD. Details: [release notes](ios/docs/RELEASE-NOTES.md).

## Install the .ipa (without a Mac)

The `.ipa` is **not signed**, iOS does not install it directly. A sideloading tool signs it with your own Apple ID, for
example [Sideloadly](https://sideloadly.io/) (Windows and macOS). These are third-party tools, not part of this
project; they ask for an Apple ID, so consider using a separate one.

1. Install the tool, connect the iPhone / iPad with a cable and trust the computer.
2. Open `KaM-Remake-r<rev>-ios-unsigned.ipa` in the tool, enter your Apple ID and start the installation.
3. On the device: Settings → Privacy & Security → **Developer Mode** (the device restarts), then Settings → General →
   VPN & Device Management → trust your Apple ID.
4. Start KaM Remake once. It says that the game data is missing and creates its folder.
5. Copy the folders `data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials` of your KaM Remake r16397 installation
   (about 1 GB) into that folder — the folders themselves, not the folder they are in:
   - with the Files app on the device (On My iPhone / iPad → KaM Remake), e.g. from a USB drive or cloud storage, or
   - Windows: Apple Devices or iTunes → your device → File Sharing → KaM Remake.
6. Close the app completely and start it again.

With a free Apple ID the app stops starting after 7 days. Install the same `.ipa` again with the same tool and the same
Apple ID **over the existing app**; do not delete the app, or your saves and game data are lost.

## Build and install

You need an Apple Silicon Mac, Xcode 27 with the iOS platform, the Command Line Tools (`xcode-select --install`),
Homebrew, and an iPhone / iPad with iOS 26 or newer.

```sh
brew install fpc cmake ninja
git clone --branch ios-arm64 --filter=blob:none https://github.com/TatulaMac/kam_remake.git
cd kam_remake
macos/scripts/setup-toolchain.sh          # Free Pascal compiler into ~/kam-toolchain, once
ios/scripts/setup-ios-toolchain.sh all    # Free Pascal units for iOS, once
ios/scripts/build-deps.sh all             # gl4es, OpenAL Soft, ogg, vorbis, once
```

Try it in the Simulator (`ios/build/app/sim/KaM Remake.app`, drag it onto the Simulator window):

```sh
ios/scripts/build-engine.sh sim
ios/scripts/build-app.sh sim
```

On your device:

1. Sign in to Xcode (Settings → Accounts) and create `ios/Local.xcconfig` with your team id and **your own** bundle id:

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   KAM_BUNDLE_ID = com.example.kamremake
   ```

2. Connect the device, trust the Mac, turn on Settings → Privacy & Security → Developer Mode.
3. Build, install, copy the game data (the folder that contains `data/`):

   ```sh
   ios/scripts/install-device.sh --build
   ios/scripts/copy-data-device.sh "$HOME/Games/KaM Remake"
   ```

4. First start: Settings → General → VPN & Device Management → trust your Apple ID.

The whole preparation takes roughly 10 minutes on an M4 Mac (plus downloads); later builds take under a minute.

With a free Apple ID the signature is valid for 7 days. Then run `ios/scripts/install-device.sh --build` again; do not
delete the app, so your saves and game data stay.

Step-by-step guide, touch controls, multiplayer and HD graphics (Czech): [ios/README-ios.md](ios/README-ios.md).
Project state and history of the port: [ios/STATE.md](ios/STATE.md), [ios/BUILD_LOG.md](ios/BUILD_LOG.md).

## Credits

- [KaM Remake](https://github.com/reyandme/kam_remake) by the KaM Remake team; original game by Joymania / TopWare.
- FPC/Android port by Vadim Makarov ([Vadim170/kam-remake-android](https://github.com/Vadim170/kam-remake-android)),
  still included in `android/`; its touch control and mobile game loop are the base of the iOS version.
- macOS and iOS port by TatulaMac together with **Claude** (Anthropic's AI model, working in
  [Claude Code](https://claude.com/claude-code)). Claude wrote the port code, build scripts and documentation. The
  working instructions Claude followed are in [ios/CLAUDE.md](ios/CLAUDE.md).

License: GNU AGPL v3 ([LICENSE.txt](LICENSE.txt)) · original readme: [README.KaM_Remake.md](README.KaM_Remake.md)
