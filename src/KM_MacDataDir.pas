unit KM_MacDataDir;
{$I KaM_Remake.inc}
// macOS only: locate the KaM Remake game folder (data/, Campaigns/, Maps/, Music/, ...).
// The app bundle must stay read-only and must not contain game data, so the folder lives elsewhere
// and is chosen once with a native folder dialog (NSOpenPanel). The choice is remembered in
// ~/Library/Application Support/KaM Remake/GameDir.txt.
// Order: env KAM_GAME_DIR -> folder next to the executable -> remembered folder -> dialog.
interface

// Returns game folder with trailing path delimiter, or '' if the user cancelled
function MacFindGameDir: UnicodeString;

implementation
uses
  Classes, SysUtils, Dialogs, Controls;

const
  CHECK_FILE = 'data' + PathDelim + 'defines' + PathDelim + 'unit.dat';
  REMAKE_CHECK_DIR = 'data' + PathDelim + 'Sprites';


function ConfigFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME'))
            + 'Library/Application Support/KaM Remake/GameDir.txt';
end;


function IsGameDir(const aDir: string): Boolean;
begin
  Result := (aDir <> '') and FileExists(IncludeTrailingPathDelimiter(aDir) + CHECK_FILE)
            and DirectoryExists(IncludeTrailingPathDelimiter(aDir) + REMAKE_CHECK_DIR);
end;


function IsWritable(const aDir: string): Boolean;
var
  fn: string;
  sl: TStringList;
begin
  fn := IncludeTrailingPathDelimiter(aDir) + '.kam_write_test';
  sl := TStringList.Create;
  try
    try
      sl.SaveToFile(fn);
      DeleteFile(fn);
      Result := True;
    except
      Result := False;
    end;
  finally
    sl.Free;
  end;
end;


function ReadRemembered: string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(ConfigFile) then Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(ConfigFile);
    if sl.Count > 0 then
      Result := Trim(sl[0]);
  finally
    sl.Free;
  end;
end;


procedure Remember(const aDir: string);
var
  sl: TStringList;
begin
  ForceDirectories(ExtractFilePath(ConfigFile));
  sl := TStringList.Create;
  try
    sl.Add(aDir);
    sl.SaveToFile(ConfigFile);
  finally
    sl.Free;
  end;
end;


function MacFindGameDir: UnicodeString;
var
  dlg: TSelectDirectoryDialog;
  dir, msg: string;
begin
  dir := GetEnvironmentVariable('KAM_GAME_DIR');
  if IsGameDir(dir) then Exit(IncludeTrailingPathDelimiter(dir));

  dir := ExtractFilePath(ParamStr(0));
  if IsGameDir(dir) then Exit(IncludeTrailingPathDelimiter(dir));

  dir := ReadRemembered;
  if IsGameDir(dir) then Exit(IncludeTrailingPathDelimiter(dir));

  dlg := TSelectDirectoryDialog.Create(nil);
  try
    dlg.Title := 'Choose the KaM Remake game folder (contains data, Campaigns, Maps, Music)';
    while True do
    begin
      if not dlg.Execute then Exit('');
      dir := dlg.FileName;
      if not IsGameDir(dir) then
      begin
        if FileExists(IncludeTrailingPathDelimiter(dir) + CHECK_FILE) then
          msg := 'This looks like the original Knights and Merchants data.' + sLineBreak
               + 'KaM Remake needs its own game folder (with data/Sprites, Campaigns, Maps, Music).'
        else
          msg := 'No KaM Remake game data found in:' + sLineBreak + dir + sLineBreak
               + 'Expected ' + CHECK_FILE + ' and ' + REMAKE_CHECK_DIR + '.';
        if MessageDlg('KaM Remake', msg + sLineBreak + sLineBreak + 'Choose another folder?',
                      mtWarning, [mbRetry, mbCancel], 0) <> mrRetry then
          Exit('');
        Continue;
      end;
      if not IsWritable(dir) then
      begin
        if MessageDlg('KaM Remake', 'The game folder must be writable (logs, maps cache):' + sLineBreak + dir
                      + sLineBreak + sLineBreak + 'Choose another folder?', mtWarning, [mbRetry, mbCancel], 0) <> mrRetry then
          Exit('');
        Continue;
      end;
      Remember(dir);
      Exit(IncludeTrailingPathDelimiter(dir));
    end;
  finally
    dlg.Free;
  end;
end;

end.
