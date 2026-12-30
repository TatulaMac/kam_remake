# One-off source edit for the iOS port (phase 3): retarget ANDROID/DARWIN conditionals.
# Kept for documentation; the result is committed on branch ios-arm64. Preserves CRLF line endings.
import sys, re, os
root = sys.argv[1]

def edit(path, pairs, whole_line_regex=None):
    p = os.path.join(root, path)
    b = open(p, 'rb').read()
    for old, new, count in pairs:
        o, n = old.encode(), new.encode()
        c = b.count(o)
        if count is not None and c != count:
            sys.exit(f'{path}: expected {count}x {old!r}, found {c}')
        b = b.replace(o, n)
    open(p, 'wb').write(b)

# ANDROID -> KAM_MOBILE (host-driven engine without LCL: Android and iOS)
mobile = {
  'src/KM_System.pas': 1, 'src/KM_Main.pas': 1, 'src/utils/KromOGLUtils.pas': 2,
  'src/render/KM_RenderControl.pas': None, 'src/gui/KM_InterfaceMapEditor.pas': 5,
  'src/gui/KM_InterfaceGamePlay.pas': 4, 'src/perflog/KM_DevPerfLog.pas': 4, 'src/media/KM_Video.pas': 4,
}
for f, n in mobile.items():
    edit(f, [('{$IFDEF ANDROID}', '{$IFDEF KAM_MOBILE}', None), ('{$IFNDEF ANDROID}', '{$IFNDEF KAM_MOBILE}', None)])
edit('src/utils/KromUtils.pas', [('{$IFNDEF ANDROID}', '{$IFNDEF KAM_MOBILE}', 1)])
edit('src/gui/pages_common/KM_GUICommonOptions.pas',
     [('{$IF NOT DEFINED(VIDEOS) AND NOT DEFINED(ANDROID)} // Android plays videos through the host player',
       '{$IF NOT DEFINED(VIDEOS) AND NOT DEFINED(KAM_MOBILE)} // Android/iOS play videos through the host player', 1)])
# gl4es workarounds (Android and iOS render through gl4es)
edit('src/render/KM_RenderTerrain.pas', [('{$IFDEF ANDROID}', '{$IFDEF KAM_GL4ES}', 6)])

# DARWIN -> KAM_MACOS (Cocoa/LCL/Real-ESRGAN features of the macOS desktop build)
for f, n in {'src/KM_GameApp.pas': 3, 'src/res/KM_ResFonts.pas': 4, 'src/res/KM_ResSprites.pas': 12,
             'src/gui/pages_common/KM_GUICommonOptions.pas': 5}.items():
    edit(f, [('{$IFDEF DARWIN}', '{$IFDEF KAM_MACOS}', n)])
edit('src/gui/KM_Viewport.pas', [
    ('{$IFDEF DARWIN}Controls{$ELSE}Mouse{$ENDIF}', '{$IFDEF KAM_MACOS}Controls{$ELSE}Mouse{$ENDIF}', 1),
    ('{$IFDEF DARWIN}1{$ELSE}8{$ENDIF}', '{$IFDEF KAM_MACOS}1{$ELSE}8{$ENDIF}', 1),
    ('    {$IFDEF DARWIN}\r\n    MousePos := Controls.Mouse.CursorPos;', '    {$IFDEF KAM_MACOS}\r\n    MousePos := Controls.Mouse.CursorPos;', 1)])
print('ok')
