unit KMAndroidLog;
{$mode delphi}
// Logging into Android logcat (tag "KaM"); on iOS into the host app's os_log (kam_host_log in the Xcode project)
interface

procedure ALog(const aText: string);

implementation

{$IFDEF IOS}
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

end.
