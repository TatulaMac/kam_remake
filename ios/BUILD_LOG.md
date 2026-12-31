# BUILD_LOG

## 2026-12-16 – Phase 0 (Recon)
- `git clone "../KaM Remake/src/kam_remake" src/kam_remake` (19 s, hardlinked objects) → `git checkout -b ios-arm64
  origin/macos-arm64` → `git branch --unset-upstream` (never push into the macOS repo).
- Submodule `src/ext/pascalscript_submodule`: `git submodule update --init` failed ("clone … failed") because git
  blocks the local `file` transport for submodules → URL set to the macOS `.git/modules/...` dir and
  `git -c protocol.file.allow=always submodule update --init` → OK at `ce8590d`.
  macOS working-tree changes (`git diff` + untracked `aarch64.inc`, `aarch64methods.inc`) applied and committed on
  submodule branch `ios-arm64` (`126425b`). Diff saved as `logs/pascalscript-macos.diff`.
- `ppca64 -h`: `-Tios` and `-WP<x>` (min iOS version) available. FPC sources (`compiler/systems/i_darwin.pas`,
  `aarch64/agcpugas.pas`, `triplet.pas`): aarch64-ios uses `clang -target arm64-apple-ios<min>`, defines
  IOS + DARWIN; no aarch64-iphonesim in 3.2.4. Decision: simulator via a clang wrapper adding `-simulator`.
- Xcode 27.3 / SDK 27.3 / Simulator runtime iOS 27.3 verified; OpenGLES + OpenAL frameworks present in both SDKs.
- `cmake`, `ninja` not installed (needed in phase 2).
- gl4es (README, CMakeLists, loader.c, gl4esinit.h on GitHub master): iOS listed as working platform, no iOS cmake
  branch; options NOEGL, NO_LOADER, STATICLIB, NO_INIT_CONSTRUCTOR, DEFAULT_ES; API `set_getprocaddress`,
  `set_getmainfbsize`, `initialize_gl4es`, `gl4es_GetProcAddress`.
- Read Android port: `kamcore.lpr`, `KM_AndroidExports.pas`, shims, `KM_MainAndroid.inc`, `build_native.sh`,
  `setup_toolchain.sh`, gl4es patch, `bass_android.c` includes. Found `CLOCK_MONOTONIC = 1` (Linux value) in
  `KM_CommonUtils` – Darwin needs 6.
- Wrote `SPEC.md`, `STATE.md`.
- User answers: iOS 26/27 only, iPhone + iPad (iPad only in the Simulator), free Apple ID signed in to Xcode,
  downloads (Homebrew cmake/ninja, gl4es/ogg/vorbis/OpenAL Soft sources) approved.

## 2026-12-16 – Phase 1 (Toolchain)
- `make -C rtl all OS_TARGET=ios …` with Xcode's make → "make: /Volumes/<first word>: No such file" ($(MAKE) path has
  spaces). Fix: CommandLineTools make. Also `-XR<sdk>` inside OPT breaks on spaces → SDK symlinks in `~/kam-toolchain/ios/sdk`.
- `scripts/setup-ios-toolchain.sh device` → RTL + packages (~43 s), `system.o` LC_BUILD_VERSION platform 2, minos 26.0.
  `sim` with the clang wrapper → platform 7. Logs `logs/fpc-ios-{device,sim}.log`. LazUtils per variant (~2 s).
- `tests/hello`: `library kamhello` compiled with `fpc-ios.sh sim -Cn`; FPC writes the object list to
  `linkfiles*.res` (sysinit.o, program, units, RTL) → `libtool -static`. `kamhello.o` has `__mod_init_func`
  (calls FPC_LIBMAIN) → Pascal initialisation runs at app start without an explicit call.
- Link: "ld: pointer not aligned in 'FPC_THREADVARTABLES'+0xC" (FPC emits `.long count` + `.quad` pointers, packed).
  `-Wl,-ld_classic` → "no longer supported". `-Wl,-no_fixup_chains` → warnings only, links. Decision: use it.
- First run: SIGTRAP in `_UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption` → iOS 27 requires UIScene.
  Test app rewritten with UISceneConfiguration + SceneDelegate + `UIApplicationSceneManifest`.
- Result (Simulator iPhone 18 Pro, iOS 27.3): `result=42 Hello from Pascal (FPC 3.2.4, iOS), init=True, list=1`.
  Device variant (`build.sh device`) links, arm64 platform 2.
- `simctl launch --console-pty` / `simctl io screenshot` hang here → results read from the app's Documents.

## 2026-12-16 – Phase 2 (Dependencies)
- User: OK to continue; the "KaMHello – Ignore/Report" dialog they saw was the crash of the first test build (no UIScene).
- `brew install cmake ninja` → cmake 4.5.1, ninja 1.13.2 (log `logs/brew-cmake-ninja.log`).
- Cloned gl4es @a025615b (as Android), libogg v1.3.5, libvorbis v1.3.7, openal-soft 1.24.3 into `vendor/src`.
- gl4es iOS cmake (`CMAKE_SYSTEM_NAME=iOS`, STATICLIB, NOEGL, NOX11, GBM=OFF, DEFAULT_ES=2): 2 errors
  "aliases are not supported on darwin" in `directstate.c` (AliasDecl for glEnable/DisableClientStatei) → wrappers
  under `__APPLE__`, saved as `patches/gl4es-ios-no-alias.patch`. Note: gl4es puts libGL.a into its source dir,
  so the second variant overwrote the first → script copies after each variant.
- Audio decision: system OpenAL.framework has no `ALC_EXT_thread_local_context` (bass_android.c uses it to keep the
  music context apart from the engine's) and no `alext.h` → OpenAL Soft static (CoreAudio backend).
- `scripts/build-deps.sh all`: all 7 archives for device + sim in 33 s; platform tags checked (2 / 7, minos 26.0).
- `tests/deps/build.sh` in the Simulator: EAGL ES2 ok, gl4es "2.1 gl4es wrapper 1.1.7" on "Apple Software Renderer",
  glBegin/glPushMatrix resolved, OpenAL Soft opens, thread-local ext = 1, BASS_Init = 1. Device link OK
  (OpenAL Soft needs `-lc++`, AudioToolbox, CoreAudio, AVFoundation).

## 2026-12-16 – Phase 3 (Engine library)
- Source edits (scripts kept in `scripts/dev/ios_guards.py`, `ios_platform.py`, CRLF preserved): platform groups in
  `KaM_Remake.inc`; ANDROID → KAM_MOBILE (11 files) / KAM_GL4ES (KM_RenderTerrain); DARWIN → KAM_MACOS for HD
  textures/fonts, LCL mouse and zoom limit; iOS GL via `gl4es_GetProcAddress`, OpenAL via `alcGetProcAddress`;
  Darwin CLOCK_MONOTONIC = 6; `ALog` → `kam_host_log`. DARWIN blocks kept for iOS: DelphiUnicode mode, dark text
  halo, screenshots (FPImage), LAN IP + shared MP saves, LNet without OpenSSL, `{$LINKLIB}` of ogg/vorbis/bass.
- `scripts/build-engine.sh sim` #1: "KM_IoGraphicUtils.pas(115) Identifier not found ShowMessage" – fv's `Dialogs`
  unit shadowed the shim → `fpc-ios.sh` uses an explicit package list. #2: "Can't find unit MacOSAll used by
  LazFileUtils" → + univint (LazUtils rebuilt). #3: "Can't find unit JPEGLib used by FPWriteJPEG" → + pasjpeg.
  #4: OK, 26 s, libkamcore.a 64 MB.
- Link check: only `_iconv*` (FPC cwstring) missing → `-liconv`. Then sim + device link without unresolved symbols;
  `_gl4es_GetProcAddress`, `_alcGetProcAddress`, `_BASS_Init`, `_ov_open_callbacks` resolved.
- Sandbox paths: FPC library init gets no argv → `ParamStr(0)` = ''; settings would go to `$HOME/My Games`
  (container root, not a writable sandbox folder) → on iOS `FEAT_SETTINGS_IN_MYDOC := False` in kam_init, host will
  `chdir` to Documents.
- 4 commits on `ios-arm64`, patches exported (`scripts/export-patches.sh`). None needed for macOS/Android.

## 2026-12-16 – Phase 4 (Host app)
- Read the Android host (kamhost.c, KaMSurfaceView, KaMView, KaMActivity, KeyMap) as template.
- gl4es on iOS renders into the host's FBO, not framebuffer 0 → `gl4es_setMainFBO()` added
  (`patches/gl4es-ios-main-fbo.patch`, applied by build-deps.sh), gl4es rebuilt for device + sim.
- Host sources `ios/KaMRemake/` (ObjC + C), Info.plist, icon from `KaM_Remake_Icon.png` (alpha removed),
  `scripts/dev/gen_xcodeproj.py` → `ios/KaMRemake.xcodeproj` (first try: unquoted `[sdk=…]` keys → "not a valid
  property list"; keys quoted). `scripts/build-app.sh sim` → BUILD SUCCEEDED (14 MB app).
- Run without data: help screen. Copied the user's data (1.0 GB, rsync 6 s) into the Simulator app's Documents.
- Run #1: `kam_init failed: EInOutError: Cannot create empty directory` – settings folder from `ParamStr(0)` ('' in
  the library) → KM_FileIO uses ExeDir on iOS (commit `ef3604b54`).
- Run #2: `EAssertionFailed KM_ResTileset.pas line 346` – no sprites loaded (`RXData.Count = 0`). Diagnostics:
  FileExists in a test library works; in the engine `access("…/data/Sprites/GUI.rxx")` = ENOENT while the folder is
  `data/sprites` → iOS (Simulator too) is case-sensitive. Engine literals vs data: Sprites/sprites,
  map.bbm/MAP.BBM, setup.bbm/Setup.bbm. Fix in the host: `KaMPathCase.c` (case-insensitive retry of libc file calls
  of the statically linked engine/audio code). Temporary engine diagnostics reverted.
- Run #3: all resources loaded in ~5 s, **main menu** (screenshot), Town Tutorial loads and renders, tap + drag pan
  work. Dynamic Island covered the sidebar → game view keeps the left safe area.
- Background/foreground: game stayed paused (Android AppPause pauses SP, nothing unpauses on touch) → commit
  `afba646cf` AppResume continues a game paused by AppPause (also relevant for Android).
- Soft keyboard: shown on tapped text field; the shift above the keyboard was undone by setting `frame` in
  viewDidLayoutSubviews → bounds + center. Return = Enter + hide keyboard. Typing into the save name works, save
  "Town Tutorial ios" written to Documents/Saves.
- iPad Pro 11" Simulator: main menu in portrait (iPadOS ignores the landscape-only list) and landscape.
- Device: `scripts/build-engine.sh device` + unsigned xcodebuild for iphoneos → BUILD SUCCEEDED.
- Engine commits exported to `patches/kam_remake/` (6 patches).

## 2026-12-16 – Phase 5 (Device)
- `devicectl list devices`: the user's iPhone 12 (iPhone13,2) iOS 27.3, paired, Developer Mode on, wired;
  family iPhone (iPhone 12) known but unavailable. Xcode team: Personal Team (free).
- `scripts/build-app.sh device <TEAM_ID>` → signed, profile "iOS Team Provisioning Profile: cz.kamremake.ios",
  expires 2026-12-23, contains the iPhone. Warning only: "All interface orientations must be supported…" (iPad).
- `scripts/install-device.sh` (new): install OK, launch refused (not trusted, FBS error 3) – expected, user trusted the
  developer on the iPhone. Next launch: "could not be unlocked" (error 7) → user unlocked → **launched**.
- `scripts/copy-data-device.sh` (new): game data 1 GB via `devicectl device copy to` in 65 s.
- Device engine log: GL4ES on "Apple A14 GPU", main menu init 0.7 s, all resources (async units) 5.1 s, OpenAL +
  24 music tracks. Screenshot via `devicectl device capture screenshot`: main menu, notch side kept clear.
- Renew flow tested: `install-device.sh --build` (build for `id=<UDID>` with device registration) → install → launch OK.
- User reported ~20 GB less on the internal disk: measured (nothing deleted) – iOS DeviceSupport 6.7 GB (created at
  iPhone connect), iPad simulator 2.8 GB, iPhone simulator 4.1 GB; user keeps everything.
- README-ios.md: sections for own iPhone, 7-day renewal, family iPhone.

## 2026-12-16 – Phase 5: user feedback
- User: everything works on the iPhone. Requests: display must not dim (game mode), zoom max 100 % as on macOS,
  questions about macOS source / HD graphics.
- Checked: iOS base = macOS repo HEAD 7339046f8 (no uncommitted macOS changes, submodule changes included).
  Off on iOS via KAM_MACOS: HD textures, AI font, zoom cap, Retina, LCL mouse, folder dialog.
- Host: idleTimerDisabled while active; Info.plist games category + GCSupportsGameMode.
- Engine `43425e4cb`: zoom cap 1:1 also on iOS. Engine device + sim rebuilt, app installed on the iPhone
  (launch refused only because the phone was locked → install-device.sh now says so).

## 2026-12-16 – Phase 5: multiplayer with macOS
- User: MP between macOS and iOS, IP entered manually (engine has no discovery that works here).
- Android-derived `NO_MULTIPLAYER_UI` only hides the main menu button; network code is identical to macOS.
  macOS lpi uses `-dDBG_SKIP_SECURE_AUTH` like build-engine.sh.
- build-engine.sh: multiplayer on by default (`KAM_MULTIPLAYER=0` to hide); warns when origin/macos-arm64 is ahead.
- Simulator test: copy of the macOS dedicated server (AnnounceDedicatedServer=0) on port 56789 → Find Server by IP
  127.0.0.1 → lobby "KaM iOS test #1 <Mac LAN IP> : 56789", hosting rights; server log "Client has connected to room 0".
  Server stopped afterwards. Public server list also loaded from the master server.
- `KAM_ENGINE=1 scripts/install-device.sh --build` → installed and launched on the iPhone.

## 2026-12-16 – Phase 6 start: zoom, HD from the Mac cache
- User: MP macOS↔iOS works incl. MP save/load. Zoom in pans the map; the "native zoom window" = interface scale
  sheet opened by an accidental 3rd finger. Wants HD (from the Mac) switchable, robust against crashes.
- Engine `0b6f28a95`: iOS pinch zooms around the screen centre, no pan. Host: scale sheet only for 3 fingers down
  within 0.25 s.
- HD cache: 67 entries, *.hd 64 files, 1.0 GB zlib; atlas sizes from names → ~3.6 GB as RGBA8 2x textures
  (Units 2.6 GB). Atlas max 2048 on Mac and iPhone (MAX_GAME_ATLAS_SIZE), keys = FNV hash of the atlas data.
- Engine `1bededc3f`: KM_MacHD on iOS (no generator/LCL/Process; SupportDir = Documents; prefs via host; memory
  budget per pack); `KAM_HD` define. First build error: TStringArray vs TUnicodeStringArray (DelphiUnicode) → fixed.
- Engine `eefd6c57d`: kam_set_pixel_scale. Host: fullResolution, Settings.bundle (en/cs), crash guard,
  KaMHostLogMemory, CFBundleLocalizations en+cs.
- Simulator (Documents/hd = symlink to the Mac cache): all packs 2x, footprint 2740 MB, resources 21 s, options
  checkboxes write the pref + restart message; guard: kill during HD start → next start HD off + alert.
- iPhone: installed, `copy-hd-device.sh` 64 files OK; baseline without HD: footprint 751 MB, available 1346 MB.
- iPhone, HD on: budget 512 MB → Font/GUI/GUIMain/Tileset/Trees 2x, Houses/Units normal; menu footprint 1166 MB,
  available 931 MB, resources 8.5 s. No game started yet → host now logs memory every 2 min in a game and on
  didReceiveMemoryWarning; reinstalled + launched.
- iPhone in game with HD (Battle Tutorial, ~3 min, defeat): loading peak warning at 1746 MB footprint / 351 MB
  available; game start 1401 MB, after 2 min 1541 MB / 556 MB available; no crash. Decision: reserve 600 MB stays,
  Houses/Units normal on iPhone 12.

## 2026-12-30 – Phase 7: prepared for GitHub
- macOS branch merged (docs/scripts only). iOS part moved into the engine repo (`ios/`), working folder uses symlinks.
- Personal data (names, team id, paths, IP) removed from the docs; team + bundle id → `ios/Local.xcconfig` (ignored).
- PascalScript patch has CRLF context: without `*.patch -text` (ios/.gitattributes) git would convert it to LF and a
  clone could not apply it.
- HD memory risk (long games / big maps not tested) documented; footer text in the iOS Settings extended.
- Clean test: toolchain built from scratch (3 min), public GitHub clone + the new commits (git bundle), iOS units
  (97 s), libraries (46 s), engine sim + device (28 s each), app sim, unsigned device build: all OK. The app from
  the clone reaches the main menu in the Simulator (iPhone 18 Pro, iOS 27.3).
- `git clone` of this local repo fails (old upstream blobs missing, partial clone of the macOS repo). The new commits
  are complete, so a push is not affected.
- Decision: source only, no .ipa.

## 2026-12-31 – Unsigned .ipa
- User pushed `ios-arm64` with GitHub Desktop; GitHub = local (checked), device build from a GitHub clone OK.
- User: many people have no Mac and want an .ipa → `scripts/build-ipa.sh` (unsigned, stripped, license texts inside).
- gl4es had 29 absolute source paths (`__FILE__`) in the binary → `-ffile-prefix-map` in build-deps.sh, libs rebuilt.
- Host: note file in the empty Documents, Windows hint on the help screen, no container path on real devices.
- Checked: no signature, no paths / names, ad hoc re-signing verifies, first start without data in the Simulator, the
  Files app shows the folder. Not tried: a sideloading tool on a real device.
