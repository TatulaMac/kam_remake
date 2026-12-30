# STATE

**Phase:** 5 done (Bundle). Definition of done reached: `dist/KaM Remake.app` arm64-only, runs on macOS 27.2 natively,
shows the main menu with the user's KaM Remake data (`docs/main-menu-macos.png`). Next: Phase 6 handoff → LAN multiplayer.

## Works
- Toolchain (`scripts/setup-toolchain.sh`, ~25 min first time): FPC 3.2.4 + Lazarus 4.8 lazbuild in `~/kam-toolchain`,
  Cocoa LCL + OpenGL. Audio libs from Homebrew (openal-soft, libogg, libvorbis) + minimp3.
- Build (`scripts/build.sh`, ~35 s, always clean): `src/kam_remake/build/macos/KaM_Remake` – native arm64.
- Bundle (`scripts/bundle.sh [nobuild]`): `dist/KaM Remake.app` – exe + 5 dylibs in Contents/Frameworks (@rpath),
  icns from KaM_Remake_Icon.png, Info.plist (NSLocalNetworkUsageDescription, LSMinimumSystemVersion from dylib minos = 27.0),
  ad-hoc codesign, xattr -cr, lipo check.
- Runtime: game folder chooser (native dialog), OpenGL 2.1 Metal on Apple M4, music (libbass shim) + OpenAL, resources,
  campaigns, main menu. In-game screenshots (PNG/JPEG) work.
- Source: `src/kam_remake`, branch `macos-arm64` = reyandme master + merge Vadim170 android/r16397 + own commits
  (`patches/kam_remake/`, re-export with `scripts/export-patches.sh`).

## Game data
- KaM Remake r16397 official installer (downloaded with user's approval 2026-12-10, sha256 9980a414…cd9e) in
  `~/Downloads/kam-remake-dl/`, extracted with innoextract to `/Volumes/<external disk>/Games/KaM Remake` (1.1 GB).
- Original KaM GOG data (innoextract) at `/Volumes/<external disk>/Games/KaM` – not needed by the Remake build.
- Game folder lookup (`src/KM_MacDataDir.pas`): env `KAM_GAME_DIR` → next to exe → `~/Library/Application Support/KaM Remake/GameDir.txt`
  → NSOpenPanel. Valid = `data/defines/unit.dat` + `data/Sprites/`.

## Open problems
- User testing: menu, folder dialog, map start work; zoom fixed (aa732fdb4). "Thread error" on map start fixed (double Unlock).
  sound audibility, PascalScript missions (Darwin aarch64 ABI risk), fullscreen/Retina.
- Videos (VLC) not ported; HTTPS disabled in LNet on macOS; resource exporter menu is a stub.
- Homebrew dylibs require macOS 27 → rebuild deps with lower deployment target for older Macs.
- Debugging without a debugger: `git -C src/kam_remake apply ../../patches/debug/temp-debug-lpr.diff` (never commit) – see BUILD_LOG (CaptureExceptions off,
  @InitProc address + atos, KAM_AUTOSHOT screenshot via QueueAsyncCall).

## LAN multiplayer (works, confirmed by the user on two Macs 2026-12-11)
- Discovery: client broadcasts UDP 'scan' to 255.255.255.255:56789, server replies 'announce' to scanner port 56788; game TCP port 56789.
- Fixed: LNet UDP sendto used IPv6-sized addrlen → EINVAL on macOS (discovery was dead both ways); OpenSSL load on master-server
  HTTP announce aborted the process → InitSSLInterface returns False on Darwin.
- Verified locally with the console dedicated server (`KaM_DedicatedServer_macOS.lpi`): UDP scan reply + TCP handshake (protocol r16300).
- Not verifiable from Claude's shell: real LAN broadcast (Local Network Privacy blocks the shell; the app gets its own prompt,
  Info.plist has NSLocalNetworkUsageDescription). Two-Mac game not tested yet.
- 2026-12-11 user report: lobby showed 127.0.0.1 (host joins its own server via loopback) and the IP field could not
  be edited (Backspace/Delete/arrows dead). Root causes: (1) GetFullServerName printed the loopback join address →
  on Darwin it now shows the default-route IPv4 (UDP connect + getsockname); (2) key downs on Windows come only from
  Application.OnMessage (WM_KEYDOWN), which Cocoa never calls → FormKeyDown forwards them on Darwin, with a held-key
  set for the "first press" flag. Verified: server reachable via LAN IP (TCP + UDP scan/broadcast from the shell),
  IP helper returns 192.168.43.197. Not verified in the UI (no Accessibility/Screen Recording for Claude) → user test.
- DMG: `scripts/dmg.sh [nobuild]` → `dist/KaM-Remake-r16437-arm64.dmg` (ad-hoc signed app, Applications link, Czech "Read me first.txt").

## Upscaled textures (macOS-only feature, 2026-12-11)
- Option in Settings → Graphics (menu only), texts in all 28 game languages inside `src/KM_MacHD.pas` (the libx files belong
  to the user's game data, so they are not changed). Switch file `~/Library/Application Support/KaM Remake/UpscaledTextures.txt`,
  applied at the next start; native NSAlert explains the restart.
- Engine: Real-ESRGAN ncnn Vulkan (MIT) from `scripts/fetch-realesrgan.sh` → `vendor/realesrgan` → app `Contents/Resources/realesrgan`;
  copied + re-signed to `…/KaM Remake/hd/engine` on first use. Fallback: own bicubic (marker `hd/engine-failed.txt`).
  Dev runs without the .app: `KAM_HD_ENGINE=<project>/vendor/realesrgan`.
- Cache `…/KaM Remake/hd/<Pack>_<base|mask>_<WxH>_<hash>_v1.hd` (zlib RGBA). Retina rendering (ocoMacRetinaMode) only when HD is on.
- Verified in game (screenshot); first upscale ≈ 6 min on M4, cache 1.0 GB. Not yet clicked by the user: the option + NSAlert.
  Known: GL line widths are not scaled for Retina (thinner lines); VRAM ≈ 4x for sprites.

- Smoothed font (2026-12-11): second option, `SmoothFonts.txt`, font atlases go through the same HD pipeline per letter
  (KM_ResFonts.GenerateTextures), ~1 s per font on first start. Retina is on when either option is on.
- Cursor fix: transparent cursor pixels kept their (olive) colour → Cocoa premultiplied cursor showed a see-through
  rectangle; RGB cleared for alpha 0 (KM_System.MakeCursors). Not visible in game screenshots (OS cursor) – user to confirm.

- First run window (2026-12-11): TKMGameApp.Create → HDProgressBegin (only if `hd/complete.txt` ≠ signature of
  data/Sprites + data/gfx/fonts sizes + options), menu packs + fonts during LoadMainResources, then
  PrepareHDGameResources (game sprites) before the menu; splash hidden meanwhile. Next starts: no window (load 1.9 s).

- Text input with diacritics (2026-12-11): LCL Cocoa calls OnKeyPress only for 1-byte chars → FormUTF8KeyPress
  (Darwin) passes non-ASCII chars to gGameApp.KeyPress. Nickname/server name/password are acANSI7 by upstream design.
  Not verified in UI by Claude → user test.

- Key beep (2026-12-12): Cocoa NSBeep for keys no view handles; LCL suppresses it only for TCustomControl
  (BlockCocoaKeyBeep) → `src/KM_MacCocoa.pas` MacBlockKeyBeep sets it for the form and the OpenGL RenderArea.
  Not verified by Claude (no keyboard access) → user test.
- Dark text halo (2026-12-12): KM_RenderUI.WriteText on Darwin draws dark-coloured letters (luma < 70) first as a white
  silhouette (GL_COMBINE: RGB = primary, A = tex*primary) at 8 offsets of 1 px. Verified by screenshot with a forced
  threshold. Note: `build.sh fast` hits FPC internal errors (200611031, 200510011) after some edits → clean build.

- Key beep, 2nd fix (2026-12-13): user still heard it on arrow keys → FormKeyDown sets Key := 0 for non-character
  keys (LCL then reports CN_KEYDOWN handled, Cocoa does not beep) and re-sets BlockCocoaKeyBeep on every key.
- Shared MP saves (2026-12-13): Menu_Save_Click (MP) → gNetworking.PostSharedSave → chat cmAll with
  SHARED_SAVE_MARK '[$01FE02]' + label + ': ' + name; receivers (not self) sanitize the name and gGame.Save it.
  Saves are taken at receive time (a few ticks later than the sender's), each is a valid MP save of the same game.
  Not verified by Claude (needs two clients with UI) → user test.
- Save crash fix (2026-12-13): user test: host crashed (EAccessViolation) on saving; both Macs logged
  'Failed to execute GIP command: gicGameAutoSave' from tick 18000. Cause (not the shared save): FPC path of
  TKMSavePointCollection.Save called SortCustom(keyArray, …) with the dynamic array variable (untyped var) →
  sorted the pointer bytes once ≥2 savepoints existed (savepoint every 9000 ticks). Fixed to keyArray[0] there and in
  KM_AIGeneral / KM_ScriptSound. Verified with a standalone FPC test; in-game test of a long MP game pending.

## Exact next step
User installs the dmg on the 2nd Mac (macOS 27), copies game data, both on the same Wi-Fi: host 'Create server', other finds it
in the LAN list, start a match. On problems: read both Macs' `<game folder>/Logs` (unhandled exceptions are logged with backtrace).

## Sister project: iOS (2026-12-16)
- Planned in `../KaM Remake iOS/` (own `CLAUDE.md` with workflow, phases, signing facts). Source = clone of
  `src/kam_remake` branch `macos-arm64` → new branch `ios-arm64`. Not started yet (phase 0 next, in its own session).

## GitHub layout (2026-12-19)
- Docs, scripts and the PascalScript patch now live in the engine repo under `src/kam_remake/macos/`
  (tracked on branch `macos-arm64`). The project-root files (`STATE.md`, `BUILD_LOG.md`, `SPEC.md`, `CLAUDE.md`,
  `README-mac.md`, `scripts/`, `docs/`, `patches/pascalscript`) are symlinks to them, so there is one copy.
- Scripts detect the layout: `<project>/src/kam_remake` (this working folder) or `<repo>/macos/scripts` (a fresh
  git clone); in a clone, logs/dist/vendor go to `macos/` (git-ignored). Old copies: `logs/doc-backup-20261219/`.
- Personal paths in the docs were replaced by `/Volumes/<external disk>`, `~/Games/KaM Remake`.
- Remotes: `upstream` = reyandme/kam_remake, `origin` = the user's fork TatulaMac/kam_remake (push target).
- Root `README.md` rewritten for the fork (macOS first, Android section kept, credits incl. Claude).
