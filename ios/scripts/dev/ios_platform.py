# One-off source edit for the iOS port (phase 3): platform defines, GL/AL entry points, timer, logging.
# Kept for documentation; the result is committed on branch ios-arm64. Preserves CRLF line endings.
import sys, os
root = sys.argv[1]

def edit(path, old, new, count=1):
    p = os.path.join(root, path)
    b = open(p, 'rb').read()
    crlf = b'\r\n' in b
    o = old.replace('\n', '\r\n').encode() if crlf else old.encode()
    n = new.replace('\n', '\r\n').encode() if crlf else new.encode()
    c = b.count(o)
    if c != count:
        sys.exit(f'{path}: expected {count}x {old[:60]!r}, found {c}')
    open(p, 'wb').write(b.replace(o, n))

# --- platform groups ---
edit('KaM_Remake.inc', '''// Lazarus compiler specific settings
{$IFDEF FPC}
''', '''// Platform groups of the FPC ports
// KAM_MOBILE: engine driven by a host app (no LCL forms, touch input): Android and iOS
// KAM_GL4ES:  desktop GL rendered through gl4es on OpenGL ES: Android and iOS
// KAM_MACOS:  macOS desktop build (FPC defines DARWIN for iOS too, so macOS-only code needs its own define)
{$IF DEFINED(ANDROID) OR DEFINED(IOS)}
  {$DEFINE KAM_MOBILE}
  {$DEFINE KAM_GL4ES}
{$IFEND}
{$IF DEFINED(DARWIN) AND NOT DEFINED(IOS)}
  {$DEFINE KAM_MACOS}
{$IFEND}


// Lazarus compiler specific settings
{$IFDEF FPC}
''')

# --- monotonic timer: CLOCK_MONOTONIC is 1 on Linux/Android, 6 on Darwin ---
edit('src/utils/KM_CommonUtils.pas', '{$IFDEF ANDROID}\ntype\n  TKMTimeSpec', '{$IFDEF KAM_MOBILE}\ntype\n  TKMTimeSpec')
edit('src/utils/KM_CommonUtils.pas', '  CLOCK_MONOTONIC = 1;\n', '  CLOCK_MONOTONIC = {$IFDEF DARWIN}6{$ELSE}1{$ENDIF};\n')
edit('src/utils/KM_CommonUtils.pas', '    {$IFDEF ANDROID}\n', '    {$IFDEF KAM_MOBILE}\n', 2)

# --- dglOpenGL: on iOS gl4es is linked statically, entry points come from gl4es_GetProcAddress ---
edit('src/ext/dglOpenGL.pas', '''function dglLoadLibrary(Name: PChar): Pointer;
begin
''', '''{$IFDEF IOS}
// iOS: gl4es is linked into the app (no loadable libraries), its lookup table has every GL entry point
function gl4es_GetProcAddress(aName: PAnsiChar): Pointer; cdecl; external 'gl4es' name 'gl4es_GetProcAddress';
{$ENDIF}


function dglLoadLibrary(Name: PChar): Pointer;
begin
  {$IFDEF IOS}
  Exit(Pointer(1)); // Non-nil marker, nothing to load
  {$ENDIF}
''')
edit('src/ext/dglOpenGL.pas', '''  if LibHandle = nil then
    Result := False
  else
''', '''  {$IFDEF IOS}
  Exit(LibHandle <> nil);
  {$ENDIF}
  if LibHandle = nil then
    Result := False
  else
''')
edit('src/ext/dglOpenGL.pas', '''  {$IFDEF DGL_ANDROID}
    if LibHandle <> nil then
      Result := dlsym(LibHandle, ProcName);
  {$ENDIF}
''', '''  {$IFDEF DGL_ANDROID}
    {$IFDEF IOS}
    Result := gl4es_GetProcAddress(ProcName);
    {$ELSE}
    if LibHandle <> nil then
      Result := dlsym(LibHandle, ProcName);
    {$ENDIF}
  {$ENDIF}
''')

# --- openal.pas: on iOS OpenAL Soft is linked statically, entry points via alcGetProcAddress ---
edit('src/ext/openal.pas', '''function LoadLibrary(Name : PChar) : TALLibHandle;
begin
 Result := TALLibHandle(LoadLibraryEx(Name, RTLD_LAZY));
end;

function GetProcAddress(LibHandle : TALLibHandle; ProcName : PChar) : Pointer;
begin
 Result := GetProcAddressEx(Pointer(LibHandle), ProcName);
end;

function FreeLibrary(LibHandle : TALLibHandle) : Boolean;
begin
''', '''{$IFDEF IOS}
// iOS: OpenAL Soft is linked into the app (no loadable libraries); its function table has every al*/alc* entry point
function alcGetProcAddress_static(device: Pointer; funcName: PAnsiChar): Pointer; cdecl; external 'openal' name 'alcGetProcAddress';
{$ENDIF}

function LoadLibrary(Name : PChar) : TALLibHandle;
begin
 {$IFDEF IOS}
 Exit(1); // Non-zero marker, nothing to load
 {$ENDIF}
 Result := TALLibHandle(LoadLibraryEx(Name, RTLD_LAZY));
end;

function GetProcAddress(LibHandle : TALLibHandle; ProcName : PChar) : Pointer;
begin
 {$IFDEF IOS}
 Exit(alcGetProcAddress_static(nil, ProcName));
 {$ENDIF}
 Result := GetProcAddressEx(Pointer(LibHandle), ProcName);
end;

function FreeLibrary(LibHandle : TALLibHandle) : Boolean;
begin
 {$IFDEF IOS}
 Exit(LibHandle <> 0);
 {$ENDIF}
''')

# --- log: Android logcat / iOS host (os_log) ---
edit('android/pascal/shims/KMAndroidLog.pas', '''// Logging into Android logcat (tag "KaM")
''', '''// Logging into Android logcat (tag "KaM"); on iOS into the host app's os_log (kam_host_log in the Xcode project)
''')
edit('android/pascal/shims/KMAndroidLog.pas', '''const
  ANDROID_LOG_INFO = 4;

function __android_log_write(prio: Integer; tag, text: PAnsiChar): Integer; cdecl; external 'log';

procedure ALog(const aText: string);
var
  s: AnsiString;
begin
  s := UTF8Encode(aText);
  __android_log_write(ANDROID_LOG_INFO, 'KaM', PAnsiChar(s));
end;
''', '''{$IFDEF IOS}
procedure kam_host_log(aText: PAnsiChar); cdecl; external 'kamhost' name 'kam_host_log';

procedure ALog(const aText: string);
var
  s: AnsiString;
begin
  s := UTF8Encode(aText);
  kam_host_log(PAnsiChar(s));
end;
{$ELSE}
const
  ANDROID_LOG_INFO = 4;

function __android_log_write(prio: Integer; tag, text: PAnsiChar): Integer; cdecl; external 'log';

procedure ALog(const aText: string);
var
  s: AnsiString;
begin
  s := UTF8Encode(aText);
  __android_log_write(ANDROID_LOG_INFO, 'KaM', PAnsiChar(s));
end;
{$ENDIF}
''')
print('ok')
