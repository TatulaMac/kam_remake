# BUILD LOG

## 2026-12-10 – Phase 0 (Recon)
- `sw_vers; uname -m` → macOS 27.2.1 (26B131), arm64.
- `xcode-select -p; xcodebuild -version` → full Xcode 27.1 on external volume; CLT 27.2 also installed. `xcrun --show-sdk-path` gives CLT SDK, `xcodebuild` complains it cannot locate it → pass SDK explicitly in scripts.
- `which fpc lazbuild`, `find ~ -name lazbuild` → nothing installed.
- GitHub API: 121 forks surveyed; compare API on candidates. Decision → `docs/FORKS.md`.
- `git clone --filter=blob:none https://github.com/reyandme/kam_remake.git src/kam_remake` + fetch of `vadim/android/r16397`, `cpetrov/codex/android-native-port` → OK (log `logs/clone.log`).
- `git merge-tree --write-tree origin/master vadim/android/r16397` → clean (no conflicts).
- fpcupdeluxe latest: v2.4.0l (2026-11-08), asset `fpcupdeluxe-aarch64-darwin-cocoa.zip` (6 MB). Homebrew `fpc` 3.2.2 bottle available (fallback bootstrap).
- Decision: wait for user approval of `SPEC.md`.

## 2026-12-10 – Phase 1 (Toolchain)
- User approved SPEC.md; added goal: LAN multiplayer between two Macs after the app runs (SPEC.md).
- fpcupdeluxe v2.4.0l aarch64 downloaded (`~/fpcupdeluxe-dl`), `xattr -cr`, launches fine on macOS 27.2.1 (native arm64).
  It is GUI-only (no CLI for darwin). Driving it needs macOS Screen Recording permission for Claude → user chose the
  scripted route instead. **fpcupdeluxe install itself NOT verified on macOS 27.**
- `brew install fpc` → FPC 3.2.2 arm64 bottle (bootstrap only).
- Tags available: FPC `release_3_2_4` (3.2.4 released), Lazarus `lazarus_4_8`. Pinned these in `scripts/setup-toolchain.sh`.
- Run 1 of setup-toolchain.sh: FAIL – `make: /Volumes/Mac: No such file or directory`. Cause: active Xcode is on a volume with spaces,
  recursive `$(MAKE)` in FPC makefiles breaks. Fix: script sets `DEVELOPER_DIR=/Library/Developer/CommandLineTools` (CLT make + SDK 27.2).
- Source: branch `macos-arm64` = origin/master + merge `vadim/android/r16397` (auto-merge OK). PascalScript submodule initialised,
  Android aarch64 patch applies cleanly (`git apply --check`). Added `KaM_Remake_macOS.lpi` (commit 113d3ce2c).
- Run 2 of setup-toolchain.sh: OK. FPC 3.2.4 (from 3.2.2 bootstrap) + lazbuild 4.8 in `~/kam-toolchain` (~1.5 GB incl. sources). ~25 min on M4.
- Hello world console: `Hello from FPC 3.2.4 aarch64`, Mach-O arm64 ✅.
- Hello world LCL Cocoa + TOpenGLControl (lazbuild, LazOpenGLContext): window opens, `GL_VERSION=2.1 Metal - 91.7 RENDERER=Apple M4` ✅ (macOS 27.2.1).
  Harmless ld warnings: `-dylib_file is deprecated`, `ignoring duplicate libraries: '-lc'`, `no platform load command found in *.or`.
- Note: in zsh `$LAZBUILD_OPTS` is not word-split → scripts are bash.

## 2026-12-10 – Phases 2–3 (first compile, port fixes)
Command: `scripts/build.sh` (lazbuild `KaM_Remake_macOS.lpi`, clean build ~35 s). Logs: `logs/build-*.log`.
Fixes, in order of appearance (each = one commit on `macos-arm64`, exported to `patches/kam_remake/`):
1. dglOpenGL: no X11 on macOS → dlopen `OpenGL.framework` (reuse Android dlopen path).
2. KM_SettingsDev/KM_FormMain: VCL `TCategoryPanel(Group)` → `src/forms/KM_LclCompat.pas`; main form `.lfm` regenerated
   from `.dfm` by `Utils/dfm2lfm.py` (old .lfm/.lrs were stale).
3. Upstream `KaM_Remake.lpi` search paths stale (13 dirs missing) → own `KaM_Remake_macOS.lpi` with generated paths.
4. KM_ResExporter uses Delphi anonymous methods (`TProc<string>`) → FPC stub (dev-only menu feature).
5. FPC 3.2.4 Generics.Defaults: `const` instead of `constref` → `FPC_GENERICS_CONSTREF` only for FPC < 3.2.4.
6. `System.SysUtils` → `SysUtils` under FPC; LNet `unixutil.TZSeconds` removed in FPC 3.2 → `GetLocalTimeOffset`.
7. openal.pas had no Darwin lib name (syntax error) → OpenAL Soft via `@rpath`.
8. String type mismatches → `{$MODE DelphiUnicode}` on macOS (as Android port) + PascalScript `PS_KMR_UNICODE_STRING`
   (`patches/pascalscript/0001-darwin-unicode-string.patch`, applied by build.sh after the Android aarch64 patch).
9. BrowseURL → LCL `OpenURL`; 10 Delphi inline `var` declarations rewritten; stale unit paths in `KaM_Remake.lpr`.
10. KM_FormMain Windows-only window code (`GetWindowPlacement`, `Application.OnMessage`, `WHEEL_DELTA`).
11. FPC "Internal error 200611031" on incremental builds → build.sh always does a clean build.
12. Link: X11 pulled in by KromOGLUtils (`glx`) → only on Linux.
13. Link: BASS → `libbass.dylib` built from `android/native/bass_android.c` (OpenAL Soft + vorbis + minimp3);
    bass.pas `cdecl` on non-Windows (stdcall symbols had no `_` prefix); `{$LINKLIB}` needed on Darwin;
    no-op `BASS_SetEAXParameters`. Homebrew `openal-soft libogg libvorbis` copied to `build/macos/lib` with `@rpath` ids.
- Result: `build/macos/KaM_Remake` Mach-O arm64, 33 MB ✅.

## 2026-12-10 – Phase 4 (run) – started
- Run 1: process killed – "loading libcrypto in an unsafe way" (LNet lnetssl initialization → FPC openssl probing
  unversioned libcrypto). Fix: no OpenSSL init at startup on macOS (game uses plain HTTP).
- Run 2: NSAlert → EReadError `mainGroup.DoubleBuffered` unknown. Wrote an RTTI checker (lfm property vs LCL) →
  fixed DoubleBuffered + Ctl3D/ParentCtl3D at once.
- Run 3: `Format` error in KM_Log: `TThreadID` is a pointer on Unix → cast.
- Run 4: Bus error in custom assert handler (FPC `TAssertErrorProc` uses ShortString) → fixed.
- Run 5: OpenGL init OK (`Apple M4, OpenGL 2.1 Metal`), settings in `~/My Games/Knights and Merchants Remake/`,
  stops at `EAssertionFailed: unit.dat can not be found at "data/defines/unit.dat"` → **needs the user's game data**.
- Debug technique (no debugger permission needed): uncommitted TEMP-DEBUG lines in `KaM_Remake.lpr`
  (`Application.CaptureExceptions := False`, print `@InitProc` address) + `atos` with computed ASLR slide.
- Native game folder chooser (KM_MacDataDir). User data at `/Volumes/<external disk>/Games/KaM` = original KaM (GOG) only.
  Hybrid test reaches tileset loading → assert: Remake sprite packs (`data/Sprites/*.rxx`) are missing. Need KaM Remake release data.

## 2026-12-10 – Phase 4 done (main menu)
- User approved downloading the official KaM Remake r16397 installer (678 MB) → innoextract → `/Volumes/<external disk>/Games/KaM Remake`.
- Game runs to the main menu (log: "Main menu init done", OpenAL + music OK).
- Visual proof without Screen Recording permission: temporary hook calling `gGameApp.PrintScreen` (LCL timers starve because
  KaM's OnIdle never sets Done; `Application.QueueAsyncCall` works). Screenshot saving was WDC-only → implemented with
  FPImage for macOS (commit "macOS: screenshots work"). Proof: `docs/main-menu-macos.png`.

## 2026-12-10 – Phase 5 (bundle)
- `scripts/bundle.sh`: first run crashed `-[NSApplication lclHasLCLMainLoop]` – Info.plist `NSPrincipalClass=NSApplication`
  overrides LCL's TCocoaApplication → key removed. Second run: libs load from Contents/Frameworks, main menu OK.
- `lipo -info`: exe + all dylibs arm64 only. codesign --verify --deep --strict OK.

## 2026-12-10 – User testing fixes
- "Thread error"/LCL exception dialog on single map start (user report) – not reproducible automatically.
  Added FPC Application.OnException → logs class, message, backtrace (+ image ref for atos) to game log.
  Also fixed kmr_dev.xml written to CWD ('/' from Finder): game folder is now chosen in TKMMain.Create, before forms.
- Trackpad zoom far too fast: RenderAreaMouseWheel used raw WheelDelta (120/notch) as step count → accumulate & convert.
  Zoom capped at 1:1 on macOS (user request). Verified: zoom steps ~6 %, rendering OK.
- "Thread error" root cause (from the new exception log + atos): TKMMenuSingleMap.StartClick unlocks fMaps twice;
  Unix mutex raises EThreadError. Fix: owner/depth tracking in TKMapsCollection/TKMSavesCollection.Lock/Unlock (FPC only).
- Endless up-left scroll: KM_Viewport used FPC console `Mouse` unit (GetMouseX/Y = 0) on Unix → `Controls.Mouse.CursorPos` on macOS.
- Blurry native dialogs: Info.plist `NSHighResolutionCapable` true (GL surface stays 1x, no ocoMacRetinaMode); game render verified.

## 2026-12-10 – LAN multiplayer prep
- Built the console dedicated server for macOS (`KaM_DedicatedServer_macOS.lpi`) to test networking without GUI clicks.
- Python probe (UDP scan to 127.0.0.1:56789): server logged `LNet UDP Error: Send error [22]` → LNet DoSend used
  SizeOf(TLSocketAddress) (IPv6 size) as addrlen; BSD kernel requires sizeof(sockaddr_in) → fixed. Reply now received.
- Server died after ~8 s: "loading libcrypto in an unsafe way" (lhttp → lnetssl → openssl.InitSSLInterface) → disabled on Darwin.
- TCP handshake OK (server sends protocol r16300 + name). Shell probes to the LAN IP fail with EHOSTUNREACH = Local Network
  Privacy for the shell, not a game bug.
- `scripts/dmg.sh`: hdiutil UDZO, ad-hoc signed app + dmg, `hdiutil verify` OK, 11 MB.

## 2026-12-11 – AI upscaled textures (macOS-only feature, user request)
- Reference: TatulaMac/JSettlers-macOS patch 17 (Real-ESRGAN ncnn Vulkan, model realesr-animevideov3 x2, cache in Application Support).
- User decisions: Retina rendering on with HD; bundle the engine (download approved); upscale everything incl. .rxa
  interpolated animations; zoom stays max 100 %.
- `scripts/fetch-realesrgan.sh` → `vendor/realesrgan` (v0.2.5.0 macOS zip, thinned to arm64, 12.6 MB + 1.2 MB model);
  `bundle.sh` copies it to `Contents/Resources/realesrgan` and signs it ad hoc.
- Design: swap whole texture atlases for 2x ones (UVs are relative → drawing code untouched). Each sprite is cut out of the
  atlas with 8 px repeated edge and colours bled into transparent pixels, placed on 2048 px sheets, enlarged by the engine;
  alpha + team-colour masks by own Catmull-Rom 2x. Cache key = FNV-1a 64 of atlas pixels. New unit `src/KM_MacHD.pas`.
- Hooks: TKMSpritePack.PrepareHD (loader thread after RXA load / MakeGFX(False); menu packs via MakeGFX deferred path),
  GenerateTexturesFromLoadedRXZ uploads the 2x data. Retina: ocoMacRetinaMode + glViewport × backing scale.
- First run on M4: GUI 5 s, GUIMain 8 s, Tileset 6 s, Trees 28 s, Houses 41 s, Units (41 atlases) see below.
- Units: 41 atlases / 65 sheets in 236 s (first try was interrupted by closing the app – cache is per atlas, the work folder is
  recreated). Whole first run ≈ 6 min on M4, cache 1.0 GB. Game RSS with HD ≈ 1.4 GB.
- In-game check (auto map + screenshot): GL buffer 2048×1440 for a 1024×720 window (Retina), sprites sharper, team colours
  and terrain correct, no seams; burning houses are part of the map (same with HD off).
- Commits 7f8506ed6, 05fe5b3e2, 603f7d407; 33 patches exported; DMG 16 MB with the engine.

## 2026-12-11 – cursor rectangle + smoothed font
- Cursor: olive see-through rectangle around all cursors. Cursors are built from GUI sprites with CreateIconIndirect; Cocoa uses
  the colour bitmap as premultiplied alpha, transparent pixels kept their RGB → added to the screen. Fix: RGB = 0 where alpha = 0.
- Smoothed font: fntx atlases (per-letter UVs) run through KM_MacHD (AI 2x per letter); 7 fonts in ~6 s on first start.
  Screenshot comparison: rounder, anti-aliased strokes. Commits 9fd3acb67, 6c086afb2; 35 patches; DMG rebuilt.

## 2026-12-11 – progress window for the first upscale
- LCL form (TForm.CreateNew) with data file, progress bar, step (prepare / AI sheet n of m / saving) and ETA, texts in 28
  languages; updated with Application.ProcessMessages (before Application.OnIdle is set). Clean-cache test: 619 s
  (slower than the 6 min background run, the machine was busy with another game instance), same 64 cache files as before.
- Splash (stay-on-top) was drawn half under the window → hidden while the window is shown.

## 2026-12-11 – LAN: 127.0.0.1 in lobby, dead Backspace/arrows
- Log of the user's session: host OK (Server listening 56789, client connected to room 0), joiner never arrived.
- Test from shell with the dedicated server: UDP scan replies on 127.0.0.1, 192.168.43.197 and 255.255.255.255,
  TCP handshake via 192.168.43.197 OK → network code fine; the lobby label just showed the loopback join address.
- Fix 1 (KM_Networking): lobby shows the LAN IPv4 on Darwin. Fix 2 (KM_FormMain): FormKeyDown forwards key downs
  on Darwin (Windows path uses Application.OnMessage which LCL Cocoa never fires) → Backspace/Delete/arrows/hotkeys.
- UI not driven by Claude (no Accessibility permission) → needs user test on two Macs.

## 2026-12-11 – LAN confirmed, diacritics in text fields
- User: two-Mac LAN game works, Backspace works; letters with diacritics could not be typed.
- Cause: LCL OnKeyPress gets only 1-byte chars; added OnUTF8KeyPress handler on Darwin (non-ASCII only, ASCII
  still via OnKeyPress so nothing is doubled). `build.sh fast` failed with FPC Internal error 200611031 (stale units),
  clean build OK.

## 2026-12-12 – key beep, dark text halo
- Beep: TLCLCommonCallback.KeyEvAfterDown lets Cocoa handle unhandled keys unless BlockCocoaKeyBeep (set only for
  TCustomControl) → KM_MacCocoa.MacBlockKeyBeep for form + RenderArea.
- Halo: white 8-direction silhouette under dark text; screenshot check with threshold forced on (all text) OK.
- FPC internal errors in incremental builds twice (200611031, 200510011) → clean build always worked.

## 2026-12-13 – arrow-key beep, shared MP saves
- Beep on arrows remained: LCL Cocoa beeps unless CN_KEYDOWN is reported handled; FormKeyDown now zeroes
  non-character keys after passing them to the game (verified in LCL source: Key=0 in KeyPreview → Result 1 →
  KeyEvHandled → Cocoa not called).
- Shared MP saves via marked chat line instead of a new GIP command (a new command would break mixed games with
  Windows clients). Build OK; two-client test pending (user).

## 2026-12-13 – save crash after ~25 min of a game
- User test: shared save from client OK; host crashed with LCL 'risk data corruption' dialog when saving.
- Host log: EAccessViolation in FPC_DYNARRAY_CLEAR ← TKMSavePointCollection.Save ← TKMGame.Save (symbolized with
  atos, load address from the logged 'image ref' = InitProc). Both logs: autosaves failing since tick 18000.
- Cause: SortCustom(keyArray, …) passes the dynamic array variable to an untyped var → sorts the pointer. Same in
  KM_AIGeneral and KM_ScriptSound. Fix: pass keyArray[0] (if Length > 1). Standalone FPC test: old call changes the
  pointer, new call sorts. Shared save code was not the cause.

## 2026-12-31 – Release package without debug info
- The released executable still had its debug map (absolute source paths of the build Mac). `bundle.sh` now strips it
  (`strip -S`) and stops when paths or the user name of the build Mac are left anywhere in the .app.
- r16437 repacked from the same build: machine code (`__TEXT,__text`) identical to the released one, 3 MB smaller
  executable, starts and loads all resources. The unstripped executable stays in `build/macos` (crash symbolizing).
