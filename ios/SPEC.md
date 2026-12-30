# SPEC – KaM Remake native on iOS (iPhone/iPad, arm64)

> Plan from phase 0. What was really built (and what differs, e.g. OpenAL Soft, own FBO, multiplayer on) is in STATE.md.

Phase 0 result, 2026-12-16. Personal / family use only, no App Store.

## Goal
`KaM Remake.app` for `arm64-apple-ios`, built and signed on this Mac with Xcode 27.3 and a free Apple ID
(Personal Team), installed from Xcode on the user's iPhone (and family iPhones), starts natively, shows the
main menu with the user's own game data and a single-player mission is playable with touch.
Build reproducible from `scripts/` + `STATE.md`.

## Source
- `src/kam_remake` = local clone of `../KaM Remake/src/kam_remake`, branch **`ios-arm64`** from `macos-arm64`
  (`7339046f8`, = reyandme r16397 + Android port + macOS commits). No upstream set, nothing goes back to the macOS repo.
- Submodule `src/ext/pascalscript_submodule`: cloned from the macOS checkout (needs `-c protocol.file.allow=always`),
  local branch `ios-arm64` with one commit `126425b` = the macOS working-tree state (aarch64 calls `aarch64.inc` /
  `aarch64methods.inc`, DelphiUnicode string on Darwin). The parent gitlink stays at upstream `ce8590d`.

## Recon findings

### Toolchain (verified)
- Xcode 27.3 (27C47), `xcode-select` already points to it. SDKs iPhoneOS27.3 + iPhoneSimulator27.3, both contain
  `OpenGLES`, `GLKit`, `OpenAL`, `Metal`, `AVFoundation` frameworks. Simulator runtime iOS 27.3 with iPhone 18 Pro etc.
- `~/kam-toolchain`: FPC 3.2.4 (`ppca64`), only `aarch64-darwin` units. FPC sources in `~/kam-toolchain/src/fpc`,
  Lazarus sources (LazUtils) in `~/kam-toolchain/src/lazarus`, minimp3 in `~/kam-toolchain/src/minimp3`.
- FPC 3.2.4 `-Tios` (aarch64): system `system_aarch64_ios`, defines **`IOS` + `DARWIN` + `BSD` + `UNIX`**,
  ABI `abi_aarch64_darwin`, assembler = `clang -x assembler -c -target arm64-apple-ios<min>` (triplet from `-WP`),
  linker `ld_darwin` (passes `-iphoneos_version_min`).
- **FPC 3.2.4 has no aarch64 simulator target** (`iphonesim` exists only for i386/x86_64; aarch64-iphonesim is trunk only).
- Missing on this Mac: `cmake`, `ninja` (needed for gl4es/OpenAL Soft builds; Homebrew is available).
- Disk: 321 GB free. Mac: M4, 16 GB RAM.

### Android port (template) – what is Android-specific
| Item | Android | iOS plan |
|---|---|---|
| `android/pascal/kamcore.lpr` | `library`, exports C API | same units, built as static lib; `exports` not needed (C symbols via `cdecl; public name`) or keep and verify |
| `KM_AndroidExports.pas` | C API, touch gestures, `ALog`, GL/mem debug | reuse as is (shared mobile unit); `ALog` → iOS logger |
| `KM_AndroidHeap.pas` | amortized realloc for FPC heap | reuse (same FPC heap on Darwin) |
| `KM_AndroidSelfTest.pas` | in-app mission smoke test | reuse (useful in the Simulator) |
| `shims/` (Forms, Controls, Graphics, Dialogs, Clipbrd, LCLIntf, LCLType, Mouse, OpenGLContext, KM_FormLogistics, KMAndroidHost) | no LCL | reuse as is |
| `shims/KMAndroidLog.pas` | `__android_log_write` (liblog) | iOS variant: `os_log`/`NSLog` via host callback or `syslog`/stderr |
| `src/KM_MainAndroid.inc` | game loop driven by host frame callback | reuse; included when `KAM_MOBILE` |
| `dglOpenGL.pas` | `dlopen('libGL.so')` = gl4es | iOS: gl4es linked statically → `gl4es_GetProcAddress` instead of dlopen/dlsym |
| `KM_RenderControl.pas` | no LCL control, GL context owned by host | same as Android |
| `KM_RenderTerrain.pas` | unbind VBOs before immediate mode (gl4es) | same (is a gl4es fix, not Android) |
| `KM_InterfaceGamePlay/MapEditor` | scrollable sidebar on short screens | same |
| `KM_CommonUtils.pas` | `clock_gettime(CLOCK_MONOTONIC=1)` | **Darwin CLOCK_MONOTONIC = 6** (or `mach_absolute_time`) – must not copy the Android value |
| `KromOGLUtils`, `KromUtils`, `KM_DevPerfLog`, `KM_System`, `KM_Main` | skip LCL-only units | same |
| `openal.pas` | `dlopen` libopenal.so | `/System/Library/Frameworks/OpenAL.framework/OpenAL` (or static OpenAL Soft) |
| `bass.pas` + `native/bass_android.c` | BASS subset on minimp3 + vorbisfile + OpenAL | same C file, `android/log.h` → stub, linked statically |
| `KM_Video.pas` | libVLC via host | off at first (`VIDEOS` not defined, host PlayVideo = finish immediately) |
| `NO_MULTIPLAYER_UI` | MP menu hidden | hidden at first; phase 6: enable, manual IP |
| `DBG_SKIP_SECURE_AUTH` | `KM_NetAuthUnsecure` | same |
| gl4es patches (`toolchain/patches`) | host context + stipple active-texture fix | stipple fix: yes; EGL host-context fix: not needed (NOEGL) |

### macOS code that would wrongly compile on iOS
`-Tios` also defines `DARWIN`, so every macOS block is active on iOS. Files with `DARWIN` blocks: KM_Main, KM_GameApp,
KM_System, KM_FormMain (not used on mobile), KM_MacCocoa/KM_MacDataDir/KM_MacHD (Cocoa, NSOpenPanel, Real-ESRGAN),
KM_ResSprites/KM_ResFonts/KM_GUICommonOptions (HD textures), KM_Render/KM_RenderUI (Retina, dark-text halo),
KM_RenderControl, KM_Viewport (zoom limit, LCL mouse), KM_IoGraphicUtils (FPImage screenshots), KM_Networking
(LAN IP, shared saves), KromShellUtils, bass/openal/Ogg/Vorbis/Codec (`{$LINKLIB}` dylib names), dglOpenGL
(OpenGL.framework), LNet openssl, FastMM4.

### Defines (decision)
In `KaM_Remake.inc` (included by every unit):
- `KAM_MOBILE` = `ANDROID or IOS` – shared mobile code (host-driven loop, shims, touch, sidebar scroll).
- `KAM_GL4ES` = `ANDROID or IOS` – gl4es workarounds (VBO unbind etc.).
- `KAM_MACOS` = `DARWIN and not IOS` – Cocoa/LCL/Real-ESRGAN code.
Existing `{$IFDEF ANDROID}` / `{$IFDEF DARWIN}` lines are changed to these where iOS needs the same/other behaviour;
Android-only things (logcat, `.so` names) stay `ANDROID`. Some DARWIN blocks are wanted on iOS too
(DelphiUnicode mode, dark-text halo, savepoint fix, shared saves, LAN IP) – decided per block.

## Architecture

```
 Xcode app (Objective-C, UIKit)                          libkamcore.a  (FPC -Tios, Pascal engine)
 ┌────────────────────────────────────┐   C API        ┌───────────────────────────────────────┐
 │ AppDelegate / SceneDelegate         │ kam_init       │ kamcore (units as kamcore.lpr)        │
 │ KaMViewController + GLKView (ES2)   │ kam_frame      │ KM_AndroidExports (touch → mouse)     │
 │ CADisplayLink → kam_frame           │ kam_touch …    │ KM_MainAndroid.inc (host-driven loop) │
 │ UITouch → kam_touch                 │ ◄─ callbacks ─ │ shims (no LCL)                        │
 │ hidden UITextField → kam_char/key   │  ShowMessage,  │ dglOpenGL → gl4es_GetProcAddress      │
 │ lifecycle → kam_pause/resume        │  Clipboard,URL │ OpenAL.framework, bass_ios (C)        │
 └────────────────────────────────────┘                 └───────────────────────────────────────┘
        links: libkamcore.a, libgl4es.a, libbass_ios.a, libvorbisfile/vorbis/ogg.a, OpenGLES, OpenAL, UIKit, GLKit
```

- **Engine** → `libkamcore.a`: FPC compiles the library with `-Tios -Cn` (compile, no link); a script collects the
  unit objects + RTL/package objects and makes one static archive with `libtool -static` (Castle Game Engine does the
  same for iOS). Exact link list taken from FPC's `link.res`. Fallback: embedded signed `.framework` (dylib).
- **Simulator**: same `-Tios` compiler, but FPC is given a `clang` wrapper (via `-FD`) that changes the target to
  `arm64-apple-ios<ver>-simulator` → objects carry the iOS-Simulator platform. RTL/packages built twice:
  `units/aarch64-ios` (device) and a separate install for the simulator. Fallback: patch `LC_BUILD_VERSION`
  platform 2 → 7 in the `.o` files; last resort: skip the Simulator and test on the device.
- **Host app**: Objective-C (simpler C interop than Swift, no bridging header). GLKView + EAGLContext ES2,
  CADisplayLink on the main thread (engine requires calls from one thread = `MainThreadID`). Landscape only,
  full screen, status bar hidden, `UIRequiresFullScreen` on iPad at first. Text input via a hidden `UITextField`
  when `kam_text_input_active` = 1.
- **Rendering**: gl4es (static, `NOEGL NO_LOADER STATICLIB NO_INIT_CONSTRUCTOR DEFAULT_ES=2`, + the Android stipple
  fix). Host calls `set_getprocaddress` (dlsym on the OpenGLES.framework handle – not `RTLD_DEFAULT`, gl4es defines
  the same `gl*` names), `set_getmainfbsize`, `initialize_gl4es`. Fallback if GLES disappears: MetalANGLE/ANGLE as
  the GLES2 under gl4es.
- **Audio**: system `OpenAL.framework` + `bass_android.c` (renamed/guarded log) on static libogg/libvorbis + minimp3
  (header-only). Fallback: OpenAL Soft static (CoreAudio backend). `AVAudioSession` category ambient/playback.
- **Data**: user's KaM Remake data folder copied into the app's **Documents** via Finder (iPhone → Files) or the Files
  app (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`). `ExeDir` = Documents; Settings, Saves, Logs are
  written there too. Needed: `data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials` (~1.1 GB). Start screen with
  instructions if `data/defines/unit.dat` is missing. Game data is never bundled.
- **Logging**: engine log file in `Documents/Logs`, plus `os_log` (Console.app / Xcode console).

## Signing (to verify on iOS 27 in phase 5)
- Free Apple ID (Personal Team): own devices, 7-day signature, max 3 sideloaded apps per device, unique bundle ID
  (e.g. `cz.<user>.kamremake`), no multicast entitlement. Developer Mode on the device, trust the developer.
- Family iPhone: connect to this Mac, Xcode adds it to the Personal Team, same steps.
- Paid program (99 USD/year): 1 year, ad hoc / TestFlight, multicast → only if the user wants later.

## Risks
| Risk | Impact | Mitigation |
|---|---|---|
| No aarch64 simulator target in FPC 3.2.4 | no Simulator testing | clang wrapper / LC_BUILD_VERSION patch / device-only |
| FPC iOS static lib (RTL init, `PASCALMAIN`, threads, TLS) | engine does not start | `-Cn` + libtool; call `FPC_LIB_MAIN`-like init from host; fallback framework (dylib) |
| gl4es on iOS (no official cmake iOS path; main framebuffer is GLKView's FBO, not 0) | black screen / wrong FBO | build with own toolchain flags; `set_getmainfbsize`; bind GLKView FBO before each frame; check gl4es FBO 0 remap |
| GLES/OpenAL frameworks deprecated | removal in a future iOS | MetalANGLE / OpenAL Soft fallbacks |
| PascalScript aarch64 calls written for the Linux AAPCS; Darwin packs stack args differently | script missions crash (same risk on macOS) | test script missions in the Simulator; fix in `aarch64.inc` for Darwin (cherry-pick to macOS) |
| Memory (jetsam): sprites in RAM + GPU textures | app killed on older iPhones | measure in Instruments; reduce atlas sizes; skip HD textures on small devices |
| Touch UI on small iPhone screens (game designed for 1024x768) | tiny buttons | interface scale (3-finger tap), Android sidebar scroll |
| iOS background: GL calls in background = crash | crash on Home button | stop CADisplayLink + `kam_pause` on resign active |
| Free account: 7-day expiry, 3 apps | must reinstall weekly | documented in README-ios.md |
| Multiplayer discovery needs multicast entitlement | no LAN list | manual IP (phase 6) |

## Plan
0. Recon – this document (done, waiting for the user's answers).
1. Toolchain – `scripts/setup-ios-toolchain.sh`: FPC RTL + packages `aarch64-ios` (device + simulator variant),
   LazUtils for both; hello-world Pascal static lib in a minimal Xcode app printing in the Simulator.
2. Dependencies – `scripts/build-deps.sh`: gl4es, libogg, libvorbis, (OpenAL Soft fallback) as static libs for
   device + simulator → `vendor/<lib>/{ios,sim}` / xcframeworks.
3. Engine – `scripts/build-engine.sh device|sim` → `libkamcore.a`; defines, iOS guards, logger, GL loading, timer.
4. Host app – `ios/` Xcode project; Simulator reaches the main menu with the user's data.
5. Device – Personal Team signing, user's iPhone, then family iPhone; `README-ios.md`.
6. Polish – performance, memory, interface scale, HD sprites from the Mac cache, MP with manual IP, videos (optional).
7. Handoff – `STATE.md`.

## User decisions (2026-12-16)
- Devices: only current iOS 26/27 → **deployment target iOS 26.0** (`-WP26.0`, Xcode `IPHONEOS_DEPLOYMENT_TARGET=26.0`).
  iPhone **and iPad** (universal app, `TARGETED_DEVICE_FAMILY=1,2`); the user cannot test on an iPad → iPad checked
  only in the iPad Simulator.
- Apple ID: free account, signed in to Xcode (Personal Team).
- Approved: Homebrew `cmake` + `ninja`, GitHub sources of gl4es, libogg, libvorbis (and OpenAL Soft if needed).
