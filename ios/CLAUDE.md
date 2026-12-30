# CLAUDE.md – KaM Remake → native iOS (iPhone/iPad, arm64)

## Goal
Run **KaM Remake** (Knights and Merchants remake engine) natively on the user's iPhone (and iPad), built and
signed on this Mac with Xcode, for **personal use and family testing only** (no App Store). Deliver an Xcode
project + reproducible scripts that build `KaM Remake.app` for `arm64-apple-ios`, install it on a connected
device, and reach the main menu with the user's own game data.

The user (TatulaMac) is Czech and has no experience with Free Pascal, Xcode signing or iOS development.
**Always communicate with the user in Czech.** Keep code, comments, commit messages and file names in English.
Keep summaries short; explain every command and every click in Xcode / on the iPhone the user must do themselves.

## Relation to the macOS project
- Sister project: `../KaM Remake` (native macOS build, done and working, see its `STATE.md`, `README-mac.md`).
- Source base: the macOS project's engine repo `../KaM Remake/src/kam_remake`, branch `macos-arm64`
  (= reyandme/kam_remake r16397 + native Android port commit `6dfe33f65` + macOS commits).
  Clone it locally into `src/kam_remake` here (`git clone ../KaM\ Remake/src/kam_remake src/kam_remake`)
  and work on a new branch **`ios-arm64`** created from `macos-arm64`. Never commit iOS work into the macOS repo.
- Fixes that also matter for macOS/Android (engine bugs) → make them a separate commit so they can be
  cherry-picked back; tell the user.
- Toolchain: reuse `~/kam-toolchain` (FPC 3.2.4 + Lazarus 4.8, built by fpcupdeluxe) – add the iOS cross part,
  do not rebuild what works.

## Known facts (verified 2026-12-16 on this Mac – re-check before relying on them)
- Xcode **27.3** (build 27C47) installed at `/Volumes/<external disk>/Xcode.app`, iPhoneOS SDK 27.3.
- iPhoneOS 27.3 SDK still contains `OpenGLES.framework`, `GLKit.framework`, `OpenAL.framework` (all deprecated)
  and `Metal.framework`.
- `~/kam-toolchain/fpc/bin/ppca64` exists; only `aarch64-darwin` RTL/units are built. **No aarch64-ios RTL yet.**
  FPC 3.2.x supports target `-Tios` (aarch64); the RTL + packages must be cross-built for it (fpcupdeluxe
  cross-compiler tab, or `make crossall OS_TARGET=ios CPU_TARGET=aarch64` with the iPhoneOS SDK).
- Android port in the source (`android/`) is the template. It contains:
  - `android/pascal/kamcore.lpr` – engine as a library with a C API (`kam_init`, `kam_frame`, `kam_touch`,
    `kam_key`, `kam_char`, `kam_resize`, `kam_pause/resume`, `kam_shutdown`, host callbacks struct);
  - `android/pascal/KM_AndroidExports.pas` – C API + touch gestures (tap = left click, long press = right click,
    pinch zoom, two-finger scroll, three-finger tap = interface scale);
  - `android/pascal/shims/` – minimal LCL replacements (no LCL on mobile);
  - `src/KM_MainAndroid.inc` – game loop driven by the host's frame callback;
  - rendering: desktop fixed-function GL on GLES2 through **gl4es** (patched, `android/toolchain/patches`);
  - audio: OpenAL Soft + `native/bass_android.c` (BASS subset on minimp3/vorbisfile);
  - video: libVLC (skip on iOS at first – intro videos are optional);
  - 11 engine units have `{$IFDEF ANDROID}` blocks; multiplayer UI hidden by `NO_MULTIPLAYER_UI`.
- The macOS build adds: LAN IP in lobby, UTF-8 input, dark-text halo, savepoint sort fix (`7339046f8`),
  shared MP saves (chat marker), AI-upscaled sprites (Real-ESRGAN, external process – **not possible on iOS**).

## Architecture (hypothesis – confirm in phase 0/1)
- Engine compiled by FPC `-Tios -Paarch64` into a **static library** `libkamcore.a` (iOS forbids loose dylibs;
  an embedded signed framework is the fallback). Reuse `kamcore.lpr` / exports, `{$IFDEF IOS}` next to
  `{$IFDEF ANDROID}` (prefer a shared define like `KAM_MOBILE` only where both need the same code).
- Host app: small Xcode project (Objective-C or Swift + C bridge) – `UIViewController` with an OpenGL ES view
  (`GLKView`/`CAEAGLLayer`) calling `kam_frame`; `UITouch` → `kam_touch`; hidden `UITextField` for the soft
  keyboard → `kam_char`/`kam_key`; app lifecycle → `kam_pause/resume`.
- Rendering: gl4es built for iOS on top of OpenGLES (gl4es has iOS support). Fallback if Apple removes GLES:
  ANGLE/MetalANGLE (GLES on Metal).
- Audio: system `OpenAL.framework` first (deprecated), else OpenAL Soft built for iOS; port `bass_android.c` as is
  (libogg/libvorbis/minimp3 built for `arm64-apple-ios`, static).
- Data: user's own KaM Remake data copied into the app's Documents folder via Finder (iPhone → Files tab) /
  Files app (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`). Never bundle game data into the app.
- Upscaled sprites: no Real-ESRGAN on iOS. Option: copy the cache generated on the Mac
  (`~/Library/Application Support/KaM Remake/hd`, ~1 GB) into the app's Documents (later phase, check memory use).
- Multiplayer: TCP to a manually entered IP should work after the Local Network permission prompt
  (`NSLocalNetworkUsageDescription`). **LAN server discovery uses UDP broadcast → needs the
  `com.apple.developer.networking.multicast` entitlement (Apple approval, paid account only)** → with a free
  account: manual IP only. Verify.

## Signing (facts as known; verify on iOS 27 and record in STATE.md)
- **Free Apple ID ("Personal Team" in Xcode)**: building and running on your own devices works. The app signature
  expires after **7 days** → reinstall from Xcode (data in Documents stays). Max 3 self-signed apps per device,
  limited number of new App IDs per week. No TestFlight, no ad hoc, no special entitlements (multicast, iCloud…).
- **Other family iPhone without any developer account**: works the same way – the device does not need an account.
  Connect it to this Mac, Xcode registers it in the user's Personal Team, install from Xcode. On that iPhone:
  enable Developer Mode (Settings → Privacy & Security), then trust the developer (Settings → General →
  VPN & Device Management). Same 7-day expiry, reinstall needs the Mac.
- **Paid Apple Developer Program (99 USD / year)**: 1-year signatures, ad hoc to up to 100 registered iPhones,
  TestFlight (others install without the Mac), multicast entitlement can be requested.
- Never put the user's Apple ID password anywhere; the user signs in to Xcode (Settings → Accounts) themself.
  Claude does not click Trust/Allow dialogs on the device or in macOS on the user's behalf.

## Working rules
- Work only in this project directory. Toolchain additions go under `~/kam-toolchain` (iOS cross RTL) and
  `vendor/` here (gl4es, OpenAL Soft, ogg/vorbis built for iOS).
- **No `sudo`, no system-wide changes, no disabling Gatekeeper/SIP.** No Homebrew cask `lazarus`.
- Before installing or downloading anything large, tell the user what and why (one sentence).
- Check existing state first – do not reinstall what works.
- Git: branch `ios-arm64` in `src/kam_remake`, small commits, one logical fix per commit, export patches to
  `patches/` (`git format-patch macos-arm64..ios-arm64`). Prefer `{$IFDEF IOS}` guards over deleting code; never
  "clean up" upstream code. Source files are CRLF – keep line endings.
- If the same approach fails **3 times**, stop, summarize what was tried, and change strategy or ask the user.
- Save full build logs to `logs/`, show only ~40 relevant lines. Symbolize crashes (`atos`, `.dSYM`).
- Never download, bundle or redistribute original game assets; ask the user for the path to their copy.
- First test everything possible in the **iOS Simulator** (arm64 simulator: FPC target `-Tiphonesim`), the real
  device only when the simulator build works. The device run needs the user (cable, unlock, trust prompts).
- Clean FPC builds by default (incremental builds hit internal errors 200611031 / 200510011 in this code base).

## Files you must maintain
- `STATE.md` – phase, what works, what is blocked, exact next step. Update after every milestone.
- `BUILD_LOG.md` – chronological: command, result, decision.
- `SPEC.md` – goal, architecture decisions, risks, plan (phase 0, show to the user).
- `scripts/` – `setup-ios-toolchain.sh`, `build-engine.sh` (libkamcore.a for device / simulator),
  `build-deps.sh` (gl4es, audio libs), `build-app.sh` (xcodebuild), `install-device.sh` – idempotent, documented.
- `ios/` – Xcode project of the host app.
- `patches/` – exported patches of all source changes.
- `README-ios.md` – short Czech instructions: build, install on own iPhone, install on a family iPhone,
  renew every 7 days, copy game data.

## Phases (finish and record each before moving on)
0. **Recon** – clone source, read the Android port (`android/`, `KM_MainAndroid.inc`, exports, shims), list
   everything that is Android-specific; check FPC iOS support in 3.2.4, gl4es iOS build, OpenAL options. Ask the
   user which iPhone/iPad models and iOS versions they have. Write `SPEC.md`, show it to the user.
1. **Toolchain** – FPC cross RTL + packages for `aarch64-ios` and `aarch64-iphonesim`; hello-world static lib
   linked into a minimal Xcode app that prints from Pascal in the Simulator.
2. **Dependencies** – gl4es, OpenAL (system or Soft), ogg/vorbis, minimp3 as static libs for device + simulator
   (`lipo`/xcframework).
3. **Engine library** – `libkamcore.a` compiles and links (iOS guards, shims, file paths in the app sandbox).
4. **Host app** – GL view, frame loop, touch, keyboard, lifecycle; reaches the main menu in the Simulator with
   the user's data.
5. **Device** – free-account signing, install on the user's iPhone, then on a family iPhone; record the exact
   steps and the 7-day renewal in `README-ios.md`.
6. **Polish** – performance, memory (watch the jetsam limit), interface scale, upscaled sprites from the Mac
   cache, multiplayer with manual IP vs. the Macs, optional videos.
7. **Handoff** – `STATE.md` with open problems and next steps.

## Definition of done
`KaM Remake.app` installs from Xcode on the user's iPhone with a free Apple ID, starts natively, shows the main
menu with the user's game data, a single-player mission is playable with touch, and the whole build is
reproducible from `scripts/` + `STATE.md`. If full success is impossible, `STATE.md` states precisely how far it
got and what blocks it.
