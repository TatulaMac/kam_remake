unit KM_MacHD;
{$I KaM_Remake.inc}
{$codepage UTF8}
{$Q-}{$R-}
// macOS only: optional "Upscaled textures" (a feature of the macOS port, not of upstream).
//
// When it is on, every sprite texture atlas is enlarged 2x once and cached in
// ~/Library/Application Support/KaM Remake/hd. The colours are enlarged by the AI engine
// Real-ESRGAN ncnn Vulkan (MIT, bundled in Contents/Resources/realesrgan), the transparency and
// the team colour masks by a smooth bicubic filter; without the engine the bicubic filter is used
// for everything. Each sprite is enlarged on its own (with its edge pixels repeated around it), so
// sprites that lie next to each other in an atlas never bleed into each other.
// The game then uploads the 2x atlases. Texture coordinates are relative to the atlas size,
// so the drawing code does not change. With HD the GL view renders at Retina resolution.
//
// The game fonts can be smoothed the same way (SmoothFonts.txt).
// The switch is stored in ~/Library/Application Support/KaM Remake/UpscaledTextures.txt and is
// applied at the next start: HDActive stays the same while the game runs.
//
// iOS: the cache is made on the Mac and copied into the app's Documents/hd (nothing is generated on
// the device). The switches live in the host app (also in iOS Settings -> KaM Remake). A pack is loaded
// in 2x only when it fits into the memory iOS lets the app use, otherwise it keeps its normal textures.
interface
uses
  KM_CommonTypes;

type
  TKMHDRect = record
    X, Y, W, H: Integer;
  end;

  TKMHDJob = record
    Key: string;
    Width, Height: Integer;
    IsMask: Boolean;
    Data: TKMCardinalArray; // Atlas pixels, $AABBGGRR
    Rects: array of TKMHDRect;
  end;
  TKMHDJobArray = array of TKMHDJob;

  TKMHDText = (htOption, htHint, htRestartOn, htRestartOff, htFontOption, htFontHint, htFontRestartOn, htFontRestartOff);
  TKMHDOption = (hoTextures, hoFonts);

  // True when upscaled textures are used in this session
  function HDActive(aOption: TKMHDOption = hoTextures): Boolean;
  // Retina rendering is needed by both options
  function HDRetina: Boolean;
  // The saved switch (applied at the next start)
  function HDSavedSetting(aOption: TKMHDOption = hoTextures): Boolean;
  procedure HDSaveSetting(aOn: Boolean; aOption: TKMHDOption = hoTextures);

  function HDAtlasKey(const aPack: string; aIsMask: Boolean; aWidth, aHeight: Integer; const aData: TKMCardinalArray): string;
  // Makes the cache files of all jobs that are not cached yet
  procedure HDGenerate(const aPack: string; const aJobs: TKMHDJobArray; aTerminated: TBooleanFuncSimple);
  function HDLoad(const aKey: string; out aWidth, aHeight: Integer; out aData: TKMCardinalArray): Boolean;

  function HDText(aText: TKMHDText; const aLocale: string): string;

  // First run (cache not complete for this game data): a native window shows the progress and
  // everything, including the game sprites, is upscaled before the game starts
  procedure HDProgressBegin(const aGameDir, aLocale: string; aAlphaShadows: Boolean);
  procedure HDProgressEnd;
  function HDProgressRunning: Boolean;


implementation
uses
  Classes, SysUtils, Math, SyncObjs, {$IFNDEF IOS}Process, {$ENDIF}zstream,
  {$IFNDEF IOS}Forms, Controls, StdCtrls, ComCtrls, Graphics,{$ENDIF}
  {$IFDEF IOS}KM_Defaults,{$ENDIF}
  KM_Log, KM_IoPNG;

const
  HD_VERSION = 1;
  HD_MAGIC: array [0..3] of AnsiChar = ('K', 'M', 'H', 'D');
  PAD = 8;            // Repeated edge pixels around every sprite on the engine sheet
  SHEET_W = 2048;     // Width of the engine input sheets
  SHEET_MAX_H = 2048;
  BLEED_PASSES = 8;   // How far the colours are spread into transparent pixels
  ENGINE_EXE = 'realesrgan-ncnn-vulkan';
  ENGINE_MODEL = 'realesr-animevideov3';
  FAILED_MARKER = 'engine-failed.txt';

type
  TSingles = array of Single;

var
  fActiveRead: array [TKMHDOption] of Boolean = (False, False);
  fActive: array [TKMHDOption] of Boolean = (False, False);
  fLock: TCriticalSection;


{$IFDEF IOS}
// Switches kept by the host app (NSUserDefaults, shown in iOS Settings -> KaM Remake)
function kam_host_pref_get(aKey: PAnsiChar): Integer; cdecl; external 'kamhost' name 'kam_host_pref_get';
procedure kam_host_pref_set(aKey: PAnsiChar; aValue: Integer); cdecl; external 'kamhost' name 'kam_host_pref_set';
// Memory the app can still allocate before iOS kills it (0 in the Simulator)
function os_proc_available_memory: NativeUInt; cdecl; external 'c' name 'os_proc_available_memory';

const
  PREF_KEY: array [TKMHDOption] of PAnsiChar = ('hd_textures', 'hd_fonts');
{$ENDIF}


function SupportDir: string;
begin
  {$IFDEF IOS}
  Result := IncludeTrailingPathDelimiter(ExeDir); // Documents, next to the game data
  {$ELSE}
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + 'Library/Application Support/KaM Remake/';
  {$ENDIF}
end;


function CacheDir: string;
begin
  Result := SupportDir + 'hd/';
end;


function SettingFile(aOption: TKMHDOption): string;
const
  FILE_NAME: array [TKMHDOption] of string = ('UpscaledTextures.txt', 'SmoothFonts.txt');
begin
  Result := SupportDir + FILE_NAME[aOption];
end;


function HDSavedSetting(aOption: TKMHDOption = hoTextures): Boolean;
var
  sl: TStringList;
begin
  {$IFDEF IOS}
  Exit(kam_host_pref_get(PREF_KEY[aOption]) <> 0);
  {$ENDIF}
  Result := False;
  if not FileExists(SettingFile(aOption)) then Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(SettingFile(aOption));
      Result := (sl.Count > 0) and (Trim(sl[0]) = '1');
    except
      Result := False;
    end;
  finally
    sl.Free;
  end;
end;


procedure HDSaveSetting(aOn: Boolean; aOption: TKMHDOption = hoTextures);
var
  sl: TStringList;
begin
  {$IFDEF IOS}
  kam_host_pref_set(PREF_KEY[aOption], Ord(aOn));
  Exit;
  {$ENDIF}
  ForceDirectories(SupportDir);
  sl := TStringList.Create;
  try
    if aOn then sl.Add('1') else sl.Add('0');
    try
      sl.SaveToFile(SettingFile(aOption));
    except
      on E: Exception do
        gLog.AddTime('HD: cannot save the setting: ' + E.Message);
    end;
  finally
    sl.Free;
  end;
end;


function HDActive(aOption: TKMHDOption = hoTextures): Boolean;
begin
  if not fActiveRead[aOption] then
  begin
    fActive[aOption] := HDSavedSetting(aOption);
    fActiveRead[aOption] := True;
  end;
  Result := fActive[aOption];
end;


function HDRetina: Boolean;
begin
  Result := HDActive(hoTextures) or HDActive(hoFonts);
end;


procedure HDLog(const aText: string);
begin
  if gLog <> nil then
    gLog.AddTime('HD: ' + aText);
end;


function HDAtlasKey(const aPack: string; aIsMask: Boolean; aWidth, aHeight: Integer; const aData: TKMCardinalArray): string;
const
  KIND: array [Boolean] of string = ('base', 'mask');
var
  I: Integer;
  h: QWord;
begin
  h := QWord($CBF29CE484222325);
  for I := 0 to High(aData) do
    h := (h xor aData[I]) * QWord($100000001B3);
  Result := Format('%s_%s_%dx%d_%s_v%d', [aPack, KIND[aIsMask], aWidth, aHeight, IntToHex(h, 16), HD_VERSION]);
end;


{$IFDEF IOS}
function HDPackAllowed(const aKey: string): Boolean; forward;
{$ENDIF}


function CacheFile(const aKey: string): string;
begin
  Result := CacheDir + aKey + '.hd';
end;


function HDLoad(const aKey: string; out aWidth, aHeight: Integer; out aData: TKMCardinalArray): Boolean;
var
  fs: TFileStream;
  ds: TDecompressionStream;
  magic: array [0..3] of AnsiChar;
  ver: Integer;
begin
  Result := False;
  aWidth := 0;
  aHeight := 0;
  SetLength(aData, 0);
  if (aKey = '') or not FileExists(CacheFile(aKey)) then Exit;
  {$IFDEF IOS}
  if not HDPackAllowed(aKey) then Exit;
  {$ENDIF}
  try
    fs := TFileStream.Create(CacheFile(aKey), fmOpenRead or fmShareDenyNone);
    try
      fs.Read(magic, 4);
      fs.Read(ver, 4);
      fs.Read(aWidth, 4);
      fs.Read(aHeight, 4);
      if not CompareMem(@magic[0], @HD_MAGIC[0], 4) or (ver <> HD_VERSION) or (aWidth <= 0) or (aHeight <= 0)
      or (aWidth > 16384) or (aHeight > 16384) then
        Exit;
      SetLength(aData, aWidth * aHeight);
      ds := TDecompressionStream.Create(fs);
      try
        ds.ReadBuffer(aData[0], aWidth * aHeight * 4);
      finally
        ds.Free;
      end;
      Result := True;
    finally
      fs.Free;
    end;
  except
    on E: Exception do
    begin
      HDLog('cannot read ' + aKey + ': ' + E.Message);
      SetLength(aData, 0);
      Result := False;
    end;
  end;
end;


procedure SaveCache(const aKey: string; aWidth, aHeight: Integer; const aData: TKMCardinalArray);
var
  fs: TFileStream;
  cs: TCompressionStream;
  ver: Integer;
  tmp: string;
begin
  tmp := CacheFile(aKey) + '.tmp';
  fs := TFileStream.Create(tmp, fmCreate);
  try
    ver := HD_VERSION;
    fs.Write(HD_MAGIC, 4);
    fs.Write(ver, 4);
    fs.Write(aWidth, 4);
    fs.Write(aHeight, 4);
    cs := TCompressionStream.Create(clfastest, fs);
    try
      cs.WriteBuffer(aData[0], aWidth * aHeight * 4);
    finally
      cs.Free;
    end;
  finally
    fs.Free;
  end;
  DeleteFile(CacheFile(aKey));
  RenameFile(tmp, CacheFile(aKey));
end;


{$IFNDEF IOS}
{ Shell helpers }
function Quote(const aText: string): string;
begin
  Result := '''' + StringReplace(aText, '''', '''\''''', [rfReplaceAll]) + '''';
end;


procedure PollEngine; forward;


// Runs a shell command, returns its exit code (-1 if it could not start or was stopped)
function RunShell(const aCommand: string; aTerminated: TBooleanFuncSimple = nil): Integer;
var
  p: TProcess;
begin
  Result := -1;
  p := TProcess.Create(nil);
  try
    p.Executable := '/bin/sh';
    p.Parameters.Add('-c');
    p.Parameters.Add(aCommand);
    p.Options := [];
    try
      p.Execute;
    except
      on E: Exception do
      begin
        HDLog('cannot start /bin/sh: ' + E.Message);
        Exit;
      end;
    end;
    while p.Running do
    begin
      if Assigned(aTerminated) and aTerminated then
      begin
        p.Terminate(1);
        Exit(-1);
      end;
      PollEngine;
      Sleep(100);
    end;
    Result := p.ExitStatus;
  finally
    p.Free;
  end;
end;


// The engine is copied to the cache folder, so it can be started (and signed) outside of the
// read-only (and maybe quarantined) app bundle. Returns '' when there is no working engine.
function EngineExe: string;
var
  src, dst, stamp: string;
  sl: TStringList;
  size: Int64;
  sr: TSearchRec;
begin
  Result := '';
  if FileExists(CacheDir + FAILED_MARKER) then Exit;

  src := GetEnvironmentVariable('KAM_HD_ENGINE');
  if src = '' then
    src := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../Resources/realesrgan');
  src := IncludeTrailingPathDelimiter(src);
  if not FileExists(src + ENGINE_EXE) then
  begin
    HDLog('no AI engine in ' + src);
    Exit;
  end;

  size := 0;
  if FindFirst(src + ENGINE_EXE, faAnyFile, sr) = 0 then
  begin
    size := sr.Size;
    FindClose(sr);
  end;

  dst := CacheDir + 'engine/';
  stamp := '';
  sl := TStringList.Create;
  try
    if FileExists(dst + '.source-size') then
    begin
      sl.LoadFromFile(dst + '.source-size');
      if sl.Count > 0 then stamp := Trim(sl[0]);
    end;
    if not FileExists(dst + ENGINE_EXE) or (stamp <> IntToStr(size)) then
    begin
      RunShell('rm -rf ' + Quote(dst) + ' && mkdir -p ' + Quote(dst) + ' && cp -R ' + Quote(src) + '. ' + Quote(dst)
               + ' && chmod +x ' + Quote(dst + ENGINE_EXE) + ' && xattr -cr ' + Quote(dst)
               + ' ; codesign --force --sign - ' + Quote(dst + ENGINE_EXE) + ' >/dev/null 2>&1');
      sl.Clear;
      sl.Add(IntToStr(size));
      sl.SaveToFile(dst + '.source-size');
    end;
  finally
    sl.Free;
  end;

  if FileExists(dst + ENGINE_EXE) then
    Result := dst + ENGINE_EXE;
end;


procedure MarkEngineFailed(const aReason: string);
var
  sl: TStringList;
begin
  HDLog('the AI engine failed, the built-in enlarger is used: ' + aReason);
  sl := TStringList.Create;
  try
    sl.Add('The AI engine did not work, so the built-in enlarger is used.');
    sl.Add('Delete this file to try the engine again.');
    sl.Add(aReason);
    try
      sl.SaveToFile(CacheDir + FAILED_MARKER);
    except
    end;
  finally
    sl.Free;
  end;
end;



{ Native progress window of the first run }
type
  TKMHDProgressText = (ptTitle, ptInfo, ptPrepare, ptAI, ptSave, ptMinutes, ptLessMinute);
  TKMHDProgressTexts = record
    Code: string;
    T: array [TKMHDProgressText] of string;
  end;

const
  PROGRESS_TEXTS: array [0..27] of TKMHDProgressTexts = (
    (Code: 'eng'; T: ('Upscaling textures',
      'This happens only once. The game starts when it is done.',
      'Preparing images',
      'AI upscaling: sheet %d of %d',
      'Saving',
      'About %d min remaining',
      'Less than a minute remaining')),
    (Code: 'cze'; T: ('Upscale textur',
      'Probíhá jen jednou. Hra se spustí, až bude hotovo.',
      'Příprava obrázků',
      'AI zvětšuje: list %d z %d',
      'Ukládání',
      'Zbývá asi %d min',
      'Zbývá méně než minuta')),
    (Code: 'svk'; T: ('Upscale textúr',
      'Prebieha len raz. Hra sa spustí, keď bude hotovo.',
      'Príprava obrázkov',
      'AI zväčšuje: list %d z %d',
      'Ukladanie',
      'Zostáva asi %d min',
      'Zostáva menej ako minúta')),
    (Code: 'ger'; T: ('Texturen werden hochskaliert',
      'Das passiert nur einmal. Das Spiel startet danach.',
      'Bilder werden vorbereitet',
      'KI vergrößert: Blatt %d von %d',
      'Speichern',
      'Noch etwa %d Min.',
      'Weniger als eine Minute')),
    (Code: 'pol'; T: ('Skalowanie tekstur',
      'Dzieje się to tylko raz. Gra uruchomi się po zakończeniu.',
      'Przygotowanie obrazów',
      'AI powiększa: arkusz %d z %d',
      'Zapisywanie',
      'Pozostało około %d min',
      'Pozostała mniej niż minuta')),
    (Code: 'fre'; T: ('Agrandissement des textures',
      'Cela n''arrive qu''une fois. Le jeu démarre ensuite.',
      'Préparation des images',
      'L''IA agrandit : feuille %d sur %d',
      'Enregistrement',
      'Environ %d min restantes',
      'Moins d''une minute restante')),
    (Code: 'spa'; T: ('Ampliando texturas',
      'Solo ocurre una vez. El juego se iniciará al terminar.',
      'Preparando imágenes',
      'La IA amplía: hoja %d de %d',
      'Guardando',
      'Quedan unos %d min',
      'Queda menos de un minuto')),
    (Code: 'ita'; T: ('Ingrandimento texture',
      'Succede una sola volta. Il gioco si avvierà al termine.',
      'Preparazione immagini',
      'L''IA ingrandisce: foglio %d di %d',
      'Salvataggio',
      'Circa %d min rimanenti',
      'Meno di un minuto rimanente')),
    (Code: 'ptb'; T: ('Ampliando texturas',
      'Isso acontece só uma vez. O jogo inicia ao terminar.',
      'Preparando imagens',
      'A IA amplia: folha %d de %d',
      'Salvando',
      'Cerca de %d min restantes',
      'Menos de um minuto restante')),
    (Code: 'dut'; T: ('Texturen opschalen',
      'Dit gebeurt maar één keer. Het spel start daarna.',
      'Afbeeldingen voorbereiden',
      'AI vergroot: blad %d van %d',
      'Opslaan',
      'Nog ongeveer %d min',
      'Minder dan een minuut')),
    (Code: 'rus'; T: ('Улучшение текстур',
      'Это происходит только один раз. Игра запустится по завершении.',
      'Подготовка изображений',
      'ИИ увеличивает: лист %d из %d',
      'Сохранение',
      'Осталось около %d мин',
      'Осталось меньше минуты')),
    (Code: 'ukr'; T: ('Покращення текстур',
      'Це відбувається лише один раз. Гра запуститься після завершення.',
      'Підготовка зображень',
      'ШІ збільшує: аркуш %d з %d',
      'Збереження',
      'Залишилося близько %d хв',
      'Залишилося менше хвилини')),
    (Code: 'bel'; T: ('Паляпшэнне тэкстур',
      'Гэта адбываецца толькі адзін раз. Гульня запусціцца пасля завяршэння.',
      'Падрыхтоўка выяў',
      'ШІ павялічвае: ліст %d з %d',
      'Захаванне',
      'Засталося каля %d хв',
      'Засталося менш за хвіліну')),
    (Code: 'bul'; T: ('Подобряване на текстурите',
      'Това се случва само веднъж. Играта ще стартира след това.',
      'Подготовка на изображенията',
      'ИИ увеличава: лист %d от %d',
      'Запазване',
      'Остават около %d мин',
      'Остава по-малко от минута')),
    (Code: 'srb'; T: ('Побољшање текстура',
      'Ово се дешава само једном. Игра ће се покренути када се заврши.',
      'Припрема слика',
      'ВИ увећава: лист %d од %d',
      'Чување',
      'Преостало око %d мин',
      'Преостало мање од минута')),
    (Code: 'slv'; T: ('Povečevanje tekstur',
      'To se zgodi samo enkrat. Igra se zažene, ko je končano.',
      'Priprava slik',
      'UI povečuje: list %d od %d',
      'Shranjevanje',
      'Še približno %d min',
      'Še manj kot minuta')),
    (Code: 'hun'; T: ('Textúrák felskálázása',
      'Ez csak egyszer történik meg. A játék utána elindul.',
      'Képek előkészítése',
      'MI nagyít: %d. lap / %d',
      'Mentés',
      'Még kb. %d perc',
      'Kevesebb mint egy perc')),
    (Code: 'rom'; T: ('Mărirea texturilor',
      'Se întâmplă o singură dată. Jocul porneşte după aceea.',
      'Pregătirea imaginilor',
      'AI măreşte: foaia %d din %d',
      'Salvare',
      'Mai sunt circa %d min',
      'Mai puţin de un minut')),
    (Code: 'tur'; T: ('Dokular yükseltiliyor',
      'Bu yalnızca bir kez olur. Bitince oyun başlar.',
      'Görüntüler hazırlanıyor',
      'Yapay zekâ büyütüyor: sayfa %d / %d',
      'Kaydediliyor',
      'Yaklaşık %d dk kaldı',
      'Bir dakikadan az kaldı')),
    (Code: 'swe'; T: ('Uppskalar texturer',
      'Detta sker bara en gång. Spelet startar sedan.',
      'Förbereder bilder',
      'AI förstorar: blad %d av %d',
      'Sparar',
      'Cirka %d min kvar',
      'Mindre än en minut kvar')),
    (Code: 'nor'; T: ('Oppskalerer teksturer',
      'Dette skjer bare én gang. Spillet starter etterpå.',
      'Forbereder bilder',
      'KI forstørrer: ark %d av %d',
      'Lagrer',
      'Omtrent %d min igjen',
      'Mindre enn ett minutt igjen')),
    (Code: 'fin'; T: ('Tekstuurien skaalaus',
      'Tämä tehdään vain kerran. Peli käynnistyy sen jälkeen.',
      'Kuvien valmistelu',
      'Tekoäly suurentaa: arkki %d / %d',
      'Tallennus',
      'Noin %d min jäljellä',
      'Alle minuutti jäljellä')),
    (Code: 'est'; T: ('Tekstuuride suurendamine',
      'See toimub ainult üks kord. Mäng käivitub pärast lõppu.',
      'Piltide ettevalmistamine',
      'Tehisintellekt suurendab: leht %d / %d',
      'Salvestamine',
      'Jäänud umbes %d min',
      'Jäänud alla minuti')),
    (Code: 'lit'; T: ('Tekstūrų didinimas',
      'Tai vyksta tik vieną kartą. Žaidimas pasileis, kai bus baigta.',
      'Paveikslėlių paruošimas',
      'DI didina: lapas %d iš %d',
      'Įrašymas',
      'Liko apie %d min',
      'Liko mažiau nei minutė')),
    (Code: 'vie'; T: ('Đang nâng cấp họa tiết',
      'Việc này chỉ diễn ra một lần. Trò chơi sẽ khởi động khi xong.',
      'Đang chuẩn bị hình ảnh',
      'AI phóng to: trang %d / %d',
      'Đang lưu',
      'Còn khoảng %d phút',
      'Còn chưa đến một phút')),
    (Code: 'chn'; T: ('正在放大纹理',
      '此过程只进行一次，完成后游戏将启动。',
      '正在准备图像',
      'AI 放大中：第 %d / %d 张',
      '正在保存',
      '剩余约 %d 分钟',
      '剩余不到一分钟')),
    (Code: 'jpn'; T: ('テクスチャを拡大中',
      'この処理は一度だけです。完了後にゲームが起動します。',
      '画像を準備中',
      'AI で拡大中：%d / %d 枚目',
      '保存中',
      '残り約 %d 分',
      '残り1分未満')),
    (Code: 'kor'; T: ('텍스처 업스케일 중',
      '이 작업은 한 번만 진행됩니다. 완료되면 게임이 시작됩니다.',
      '이미지 준비 중',
      'AI 확대 중: %d / %d 시트',
      '저장 중',
      '약 %d분 남음',
      '1분 미만 남음'))
  );

var
  fWin: TForm = nil;
  fLblPack, fLblStep, fLblEta: TLabel;
  fBar: TProgressBar;
  fLocale, fSignature, fCurPack: string;
  fT0, fLastPaint: QWord;
  fDoneWeight, fTotalWeight, fPackWeight: Double;
  fPollDir: string = '';
  fPollTotal: Integer = 0;
  fHiddenForms: array of TForm; // Splash screen etc., hidden while the progress window is shown


function PT(aText: TKMHDProgressText): string;
var
  I: Integer;
begin
  Result := PROGRESS_TEXTS[0].T[aText];
  for I := Low(PROGRESS_TEXTS) to High(PROGRESS_TEXTS) do
    if SameText(PROGRESS_TEXTS[I].Code, fLocale) then
      Exit(PROGRESS_TEXTS[I].T[aText]);
end;


function InProgressWindow: Boolean;
begin
  Result := (fWin <> nil) and (GetCurrentThreadId = MainThreadID);
end;


// Rough share of the whole run (seconds on an M4)
function PackWeight(const aPack: string): Double;
begin
  if Copy(aPack, 1, 4) = 'Font' then Exit(1);
  if aPack = 'GUI' then Result := 5
  else if aPack = 'GUIMain' then Result := 8
  else if aPack = 'Tileset' then Result := 6
  else if aPack = 'Trees' then Result := 28
  else if aPack = 'Houses' then Result := 41
  else if aPack = 'Units' then Result := 236
  else Result := 5;
end;


procedure ProgressUpdate(aFrac: Double; const aStep: string; aForce: Boolean = False);
var
  total, elapsed, remain: Double;
begin
  if not InProgressWindow then Exit;
  if not aForce and (GetTickCount64 - fLastPaint < 150) then Exit;
  fLastPaint := GetTickCount64;

  total := Min(1, (fDoneWeight + fPackWeight * EnsureRange(aFrac, 0, 1)) / Max(fTotalWeight, 1));
  fBar.Position := Round(total * 1000);
  fLblPack.Caption := fCurPack;
  fLblStep.Caption := aStep;
  elapsed := (GetTickCount64 - fT0) / 1000;
  if (total > 0.02) and (elapsed > 5) then
  begin
    remain := elapsed * (1 - total) / total;
    if remain < 60 then
      fLblEta.Caption := PT(ptLessMinute)
    else
      fLblEta.Caption := Format(PT(ptMinutes), [Ceil(remain / 60)]);
  end;
  Application.ProcessMessages;
end;


procedure PackStart(const aPack: string);
begin
  if not InProgressWindow then Exit;
  if Copy(aPack, 1, 4) = 'Font' then
    fCurPack := 'data/gfx/fonts (' + Copy(aPack, 5, 9) + ')'
  else
    fCurPack := 'data/Sprites/' + aPack;
  fPackWeight := PackWeight(aPack);
  ProgressUpdate(0, PT(ptPrepare), True);
end;


procedure PackDone;
begin
  if not InProgressWindow then Exit;
  fDoneWeight := fDoneWeight + fPackWeight;
  fPackWeight := 0;
  ProgressUpdate(0, '', True);
end;


procedure PollEngine;
var
  sr: TSearchRec;
  n: Integer;
begin
  if not InProgressWindow or (fPollDir = '') or (fPollTotal <= 0) then Exit;
  if GetTickCount64 - fLastPaint < 400 then Exit;
  n := 0;
  if FindFirst(fPollDir + '*.png', faAnyFile, sr) = 0 then
  begin
    repeat Inc(n); until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  ProgressUpdate(0.1 + 0.8 * Min(n, fPollTotal) / fPollTotal, Format(PT(ptAI), [Min(n + 1, fPollTotal), fPollTotal]), True);
end;


function MarkerFile: string;
begin
  Result := CacheDir + 'complete.txt';
end;


// Describes the game data and options the cache was made for
function Signature(const aGameDir: string; aAlphaShadows: Boolean): string;
var
  sl: TStringList;
  sr: TSearchRec;
  dir: string;
const
  DIRS: array [0..1] of string = ('data/Sprites/', 'data/gfx/fonts/');
var
  I: Integer;
begin
  sl := TStringList.Create;
  try
    for I := Low(DIRS) to High(DIRS) do
    begin
      dir := IncludeTrailingPathDelimiter(aGameDir) + DIRS[I];
      if FindFirst(dir + '*', faAnyFile, sr) = 0 then
      begin
        repeat
          if (sr.Attr and faDirectory) = 0 then
            sl.Add(DIRS[I] + sr.Name + '=' + IntToStr(sr.Size));
        until FindNext(sr) <> 0;
        FindClose(sr);
      end;
    end;
    sl.Sort;
    sl.Insert(0, Format('v%d tex=%d font=%d shadows=%d', [HD_VERSION, Ord(HDActive(hoTextures)), Ord(HDActive(hoFonts)), Ord(aAlphaShadows)]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;


function HDProgressRunning: Boolean;
begin
  Result := fWin <> nil;
end;


procedure HDProgressBegin(const aGameDir, aLocale: string; aAlphaShadows: Boolean);
var
  sl: TStringList;
  info: TLabel;
  I: Integer;
begin
  if fWin <> nil then Exit;
  if not HDRetina then Exit; // Neither option is on
  fSignature := Signature(aGameDir, aAlphaShadows);
  if FileExists(MarkerFile) then
  begin
    sl := TStringList.Create;
    try
      sl.LoadFromFile(MarkerFile);
      if sl.Text = fSignature then Exit; // Everything is cached already
    finally
      sl.Free;
    end;
  end;

  fLocale := aLocale;
  fTotalWeight := 0;
  if HDActive(hoTextures) then
    fTotalWeight := fTotalWeight + 5 + 8 + 6 + 28 + 41 + 236;
  if HDActive(hoFonts) then
    fTotalWeight := fTotalWeight + 8;
  fDoneWeight := 0;
  fPackWeight := 0;
  fT0 := GetTickCount64;
  fLastPaint := 0;
  HDLog('first run: progress window');

  // The splash screen would be drawn only partly under the progress window: hide it meanwhile
  SetLength(fHiddenForms, 0);
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I].Visible and (Screen.Forms[I].FormStyle = fsStayOnTop) then
    begin
      SetLength(fHiddenForms, Length(fHiddenForms) + 1);
      fHiddenForms[High(fHiddenForms)] := Screen.Forms[I];
    end;
  for I := 0 to High(fHiddenForms) do
    fHiddenForms[I].Hide;

  fWin := TForm.CreateNew(nil);
  fWin.Caption := PT(ptTitle);
  fWin.BorderStyle := bsDialog;
  fWin.BorderIcons := [];
  fWin.FormStyle := fsStayOnTop;
  fWin.ClientWidth := 480;
  fWin.ClientHeight := 150;
  fWin.Position := poScreenCenter;

  info := TLabel.Create(fWin);
  info.Parent := fWin;
  info.SetBounds(20, 16, 440, 20);
  info.Caption := PT(ptInfo);

  fLblPack := TLabel.Create(fWin);
  fLblPack.Parent := fWin;
  fLblPack.SetBounds(20, 46, 440, 20);
  fLblPack.Font.Style := [fsBold];

  fBar := TProgressBar.Create(fWin);
  fBar.Parent := fWin;
  fBar.SetBounds(20, 72, 440, 20);
  fBar.Min := 0;
  fBar.Max := 1000;

  fLblStep := TLabel.Create(fWin);
  fLblStep.Parent := fWin;
  fLblStep.SetBounds(20, 100, 300, 20);

  fLblEta := TLabel.Create(fWin);
  fLblEta.Parent := fWin;
  fLblEta.SetBounds(240, 120, 220, 20);
  fLblEta.Alignment := taRightJustify;
  fLblEta.AutoSize := False;

  fWin.Show;
  fWin.BringToFront;
  ProgressUpdate(0, PT(ptPrepare), True);
end;


procedure HDProgressEnd;
var
  sl: TStringList;
  I: Integer;
begin
  if fWin = nil then Exit;
  sl := TStringList.Create;
  try
    sl.Text := fSignature;
    try
      sl.SaveToFile(MarkerFile);
    except
    end;
  finally
    sl.Free;
  end;
  HDLog(Format('first run done in %.0f s', [(GetTickCount64 - fT0) / 1000]));
  FreeAndNil(fWin);
  for I := 0 to High(fHiddenForms) do
    fHiddenForms[I].Show;
  SetLength(fHiddenForms, 0);
end;

{ Image helpers }
// Copy of one sprite of the atlas, with the colours spread into the transparent pixels,
// so the enlarged edge gets no dark halo
function BledSprite(const aJob: TKMHDJob; const R: TKMHDRect): TKMCardinalArray;
var
  I, K, N, pass, cnt: Integer;
  known, nextKnown: array of Boolean;
  c: Cardinal;
  sr, sg, sb: Integer;
  anyLeft: Boolean;

  procedure Take(X, Y: Integer);
  var
    p: Cardinal;
  begin
    if (X < 0) or (Y < 0) or (X >= R.W) or (Y >= R.H) or not known[Y * R.W + X] then Exit;
    p := Result[Y * R.W + X];
    Inc(sr, p and $FF);
    Inc(sg, (p shr 8) and $FF);
    Inc(sb, (p shr 16) and $FF);
    Inc(cnt);
  end;

begin
  N := R.W * R.H;
  SetLength(Result, N);
  SetLength(known, N);
  for I := 0 to R.H - 1 do
  for K := 0 to R.W - 1 do
  begin
    c := aJob.Data[(R.Y + I) * aJob.Width + R.X + K];
    Result[I * R.W + K] := c;
    known[I * R.W + K] := (c shr 24) > 0;
  end;

  for pass := 1 to BLEED_PASSES do
  begin
    nextKnown := Copy(known);
    anyLeft := False;
    for I := 0 to R.H - 1 do
    for K := 0 to R.W - 1 do
      if not known[I * R.W + K] then
      begin
        sr := 0; sg := 0; sb := 0; cnt := 0;
        Take(K - 1, I); Take(K + 1, I); Take(K, I - 1); Take(K, I + 1);
        Take(K - 1, I - 1); Take(K + 1, I - 1); Take(K - 1, I + 1); Take(K + 1, I + 1);
        if cnt > 0 then
        begin
          Result[I * R.W + K] := Cardinal(sr div cnt) or (Cardinal(sg div cnt) shl 8) or (Cardinal(sb div cnt) shl 16);
          nextKnown[I * R.W + K] := True;
        end
        else
          anyLeft := True;
      end;
    known := nextKnown;
    if not anyLeft then Break;
  end;
end;


// Catmull-Rom weights of the two output phases (-0.25 and +0.25 from the source pixel centre)
var
  gW: array [0..1, 0..3] of Single;
  gWReady: Boolean = False;

procedure PrepareWeights;
  function CR(d: Single): Single;
  begin
    d := Abs(d);
    if d < 1 then Result := 1.5 * d * d * d - 2.5 * d * d + 1
    else if d < 2 then Result := -0.5 * d * d * d + 2.5 * d * d - 4 * d + 2
    else Result := 0;
  end;
var
  ph, t: Integer;
  sum: Single;
begin
  // Phase 0: taps at i-2..i+1, centre i-0.25. Phase 1: taps at i-1..i+2, centre i+0.25
  for ph := 0 to 1 do
  begin
    sum := 0;
    for t := 0 to 3 do
    begin
      if ph = 0 then gW[ph, t] := CR((t - 2) + 0.25)
                else gW[ph, t] := CR((t - 1) - 0.25);
      sum := sum + gW[ph, t];
    end;
    for t := 0 to 3 do
      gW[ph, t] := gW[ph, t] / sum;
  end;
  gWReady := True;
end;


// Enlarges one channel 2x (edges are repeated)
function Bicubic2x(const aSrc: TSingles; aW, aH: Integer): TSingles;
var
  tmp: TSingles;
  X, Y, ph, t, first, sx, sy: Integer;
  v: Single;
begin
  if not gWReady then PrepareWeights;
  SetLength(tmp, aW * 2 * aH);
  for Y := 0 to aH - 1 do
  for X := 0 to aW - 1 do
  for ph := 0 to 1 do
  begin
    first := X - 2 + ph;
    v := 0;
    for t := 0 to 3 do
    begin
      sx := EnsureRange(first + t, 0, aW - 1);
      v := v + gW[ph, t] * aSrc[Y * aW + sx];
    end;
    tmp[Y * aW * 2 + X * 2 + ph] := v;
  end;

  SetLength(Result, aW * 2 * aH * 2);
  for Y := 0 to aH - 1 do
  for ph := 0 to 1 do
  begin
    first := Y - 2 + ph;
    for X := 0 to aW * 2 - 1 do
    begin
      v := 0;
      for t := 0 to 3 do
      begin
        sy := EnsureRange(first + t, 0, aH - 1);
        v := v + gW[ph, t] * tmp[sy * aW * 2 + X];
      end;
      Result[(Y * 2 + ph) * aW * 2 + X] := v;
    end;
  end;
end;


function Channel(const aPixels: TKMCardinalArray; aShift: Integer): TSingles;
var
  I: Integer;
begin
  SetLength(Result, Length(aPixels));
  for I := 0 to High(aPixels) do
    Result[I] := (aPixels[I] shr aShift) and $FF;
end;


function ToByte(aValue: Single): Cardinal; inline;
begin
  if aValue <= 0 then Result := 0
  else if aValue >= 255 then Result := 255
  else Result := Round(aValue);
end;


{ Engine sheets: every sprite of the atlas gets its own place with PAD repeated edge pixels around it }
type
  TSpritePlace = record
    Sheet, X, Y: Integer; // Top-left of the sprite (not of the padding) on the sheet
  end;

  TSheetLayout = record
    Places: array of TSpritePlace;
    SheetCount: Integer;
  end;


function SheetName(aJob, aSheet: Integer): string;
begin
  Result := Format('%.4d_%.2d.png', [aJob, aSheet]);
end;


// Places the sprites on sheets and writes them to aDir. Returns False if a sprite is too big
function WriteSheets(const aJob: TKMHDJob; aJobIdx: Integer; const aDir: string; out aLayout: TSheetLayout): Boolean;
var
  sheet: TKMCardinalArray;
  sheetW, curX, curY, rowH, usedH, I, X, Y, sx, sy: Integer;
  bled: TKMCardinalArray;
  R: TKMHDRect;

  procedure Flush;
  begin
    if usedH > 0 then
      SaveToPng(sheetW, usedH, sheet, aDir + SheetName(aJobIdx, aLayout.SheetCount));
    Inc(aLayout.SheetCount);
    FillDWord(sheet[0], Length(sheet), $FF000000);
    curX := 0; curY := 0; rowH := 0; usedH := 0;
  end;

begin
  Result := True;
  sheetW := SHEET_W;
  for I := 0 to High(aJob.Rects) do
    sheetW := Max(sheetW, aJob.Rects[I].W + 2 * PAD);
  SetLength(sheet, sheetW * SHEET_MAX_H);
  FillDWord(sheet[0], Length(sheet), $FF000000);
  aLayout.SheetCount := 0;
  SetLength(aLayout.Places, Length(aJob.Rects));
  curX := 0; curY := 0; rowH := 0; usedH := 0;

  for I := 0 to High(aJob.Rects) do
  begin
    R := aJob.Rects[I];
    aLayout.Places[I].Sheet := -1;
    if (R.W <= 0) or (R.H <= 0) then Continue;
    if R.H + 2 * PAD > SHEET_MAX_H then Exit(False);

    if curX + R.W + 2 * PAD > sheetW then
    begin
      curX := 0;
      Inc(curY, rowH);
      rowH := 0;
    end;
    if curY + R.H + 2 * PAD > SHEET_MAX_H then
      Flush;

    bled := BledSprite(aJob, R);
    for Y := -PAD to R.H + PAD - 1 do
    for X := -PAD to R.W + PAD - 1 do
    begin
      sx := EnsureRange(X, 0, R.W - 1);
      sy := EnsureRange(Y, 0, R.H - 1);
      sheet[(curY + PAD + Y) * sheetW + curX + PAD + X] := bled[sy * R.W + sx] or $FF000000;
    end;

    aLayout.Places[I].Sheet := aLayout.SheetCount;
    aLayout.Places[I].X := curX + PAD;
    aLayout.Places[I].Y := curY + PAD;
    Inc(curX, R.W + 2 * PAD);
    rowH := Max(rowH, R.H + 2 * PAD);
    usedH := Max(usedH, curY + rowH);
  end;
  if usedH > 0 then
    Flush;
end;


// Builds the 2x atlas of one job. aOutDir = engine results ('' = built-in enlarger only)
function ComposeHD(const aJob: TKMHDJob; aJobIdx: Integer; const aLayout: TSheetLayout; const aOutDir: string;
                   out aHD: TKMCardinalArray): Boolean;
var
  W2, I, X, Y, loadedSheet: Integer;
  sheetW, sheetH: Word;
  sheet, bled: TKMCardinalArray;
  R: TKMHDRect;
  alpha, cr, cg, cb: TSingles;
  a, rgb, p: Cardinal;
  useEngine: Boolean;
begin
  Result := True;
  W2 := aJob.Width * 2;
  SetLength(aHD, W2 * aJob.Height * 2);

  // Everything that is not a sprite (atlas padding) is simply doubled
  for Y := 0 to aJob.Height * 2 - 1 do
  for X := 0 to W2 - 1 do
    aHD[Y * W2 + X] := aJob.Data[(Y div 2) * aJob.Width + X div 2];

  loadedSheet := -1;
  sheetW := 0;
  sheetH := 0;
  for I := 0 to High(aJob.Rects) do
  begin
    R := aJob.Rects[I];
    if (R.W <= 0) or (R.H <= 0) then Continue;

    SetLength(bled, R.W * R.H);
    for Y := 0 to R.H - 1 do
    for X := 0 to R.W - 1 do
      bled[Y * R.W + X] := aJob.Data[(R.Y + Y) * aJob.Width + R.X + X];
    alpha := Bicubic2x(Channel(bled, 24), R.W, R.H);

    if aJob.IsMask then
    begin
      for Y := 0 to R.H * 2 - 1 do
      for X := 0 to R.W * 2 - 1 do
        aHD[(R.Y * 2 + Y) * W2 + R.X * 2 + X] := $FFFFFF or (ToByte(alpha[Y * R.W * 2 + X]) shl 24);
      Continue;
    end;

    useEngine := (aOutDir <> '') and (I <= High(aLayout.Places)) and (aLayout.Places[I].Sheet >= 0);
    if useEngine and (loadedSheet <> aLayout.Places[I].Sheet) then
    begin
      loadedSheet := aLayout.Places[I].Sheet;
      SetLength(sheet, 0);
      if FileExists(aOutDir + SheetName(aJobIdx, loadedSheet)) then
        LoadFromPng(aOutDir + SheetName(aJobIdx, loadedSheet), sheetW, sheetH, sheet);
    end;
    if useEngine then
      useEngine := (Length(sheet) > 0)
                   and (aLayout.Places[I].X * 2 + R.W * 2 <= sheetW)
                   and (aLayout.Places[I].Y * 2 + R.H * 2 <= sheetH);
    if not useEngine and (aOutDir <> '') then
      Result := False; // Engine result missing for this sprite: still fine, use the fallback

    if not useEngine then
    begin
      bled := BledSprite(aJob, R);
      cr := Bicubic2x(Channel(bled, 0), R.W, R.H);
      cg := Bicubic2x(Channel(bled, 8), R.W, R.H);
      cb := Bicubic2x(Channel(bled, 16), R.W, R.H);
    end;

    for Y := 0 to R.H * 2 - 1 do
    for X := 0 to R.W * 2 - 1 do
    begin
      a := ToByte(alpha[Y * R.W * 2 + X]);
      if a = 0 then
        p := 0
      else
      begin
        if useEngine then
          rgb := sheet[(aLayout.Places[I].Y * 2 + Y) * sheetW + aLayout.Places[I].X * 2 + X] and $FFFFFF
        else
          rgb := ToByte(cr[Y * R.W * 2 + X]) or (ToByte(cg[Y * R.W * 2 + X]) shl 8) or (ToByte(cb[Y * R.W * 2 + X]) shl 16);
        p := rgb or (a shl 24);
      end;
      aHD[(R.Y * 2 + Y) * W2 + R.X * 2 + X] := p;
    end;
  end;
end;


procedure HDGenerate(const aPack: string; const aJobs: TKMHDJobArray; aTerminated: TBooleanFuncSimple);
var
  I, todo, sheets: Integer;
  pending: array of Boolean;
  layouts: array of TSheetLayout;
  work, inDir, outDir, exe, engineName: string;
  hd: TKMCardinalArray;
  engineOk: Boolean;
  t0: QWord;
  code, done, composed: Integer;

  function Stopped: Boolean;
  begin
    Result := Assigned(aTerminated) and aTerminated;
  end;

begin
  if Length(aJobs) = 0 then Exit;
  ForceDirectories(CacheDir);
  PackStart(aPack);
  try

  SetLength(pending, Length(aJobs));
  todo := 0;
  for I := 0 to High(aJobs) do
  begin
    pending[I] := (Length(aJobs[I].Data) > 0) and not FileExists(CacheFile(aJobs[I].Key));
    if pending[I] then Inc(todo);
  end;
  if todo = 0 then Exit;
  done := 0;

  t0 := GetTickCount64;
  HDLog(Format('%s: %d of %d atlases to upscale', [aPack, todo, Length(aJobs)]));

  fLock.Acquire;
  try
    exe := EngineExe;
  finally
    fLock.Release;
  end;

  work := CacheDir + 'work-' + aPack + '/';
  inDir := work + 'in/';
  outDir := work + 'out/';
  SetLength(layouts, Length(aJobs));
  engineOk := False;
  composed := 0;

  try
    if exe <> '' then
    begin
      RunShell('rm -rf ' + Quote(work));
      ForceDirectories(inDir);
      ForceDirectories(outDir);
      sheets := 0;
      for I := 0 to High(aJobs) do
        if pending[I] and not aJobs[I].IsMask then
        begin
          if not WriteSheets(aJobs[I], I, inDir, layouts[I]) then
            layouts[I].SheetCount := 0;
          Inc(sheets, layouts[I].SheetCount);
          Inc(done);
          ProgressUpdate(0.1 * done / todo, PT(ptPrepare));
          if Stopped then Exit;
        end;

      if sheets > 0 then
      begin
        HDLog(Format('%s: AI engine starts on %d sheets', [aPack, sheets]));
        fPollDir := outDir;
        fPollTotal := sheets;
        code := RunShell(Quote(exe) + ' -i ' + Quote(ExcludeTrailingPathDelimiter(inDir))
                         + ' -o ' + Quote(ExcludeTrailingPathDelimiter(outDir))
                         + ' -n ' + ENGINE_MODEL + ' -s 2 -f png'
                         + ' -m ' + Quote(ExtractFilePath(exe) + 'models')
                         + ' >> ' + Quote(CacheDir + 'engine.log') + ' 2>&1', aTerminated);
        fPollDir := '';
        if Stopped then Exit;
        engineOk := code = 0;
        if not engineOk then
          MarkEngineFailed(Format('exit code %d (see engine.log)', [code]));
      end;
    end;

    if engineOk then
      engineName := ENGINE_MODEL + '-x2'
    else
      engineName := 'bicubic';

    for I := 0 to High(aJobs) do
      if pending[I] then
      begin
        if engineOk and not aJobs[I].IsMask then
          ComposeHD(aJobs[I], I, layouts[I], outDir, hd)
        else
          ComposeHD(aJobs[I], I, layouts[I], '', hd);
        SaveCache(aJobs[I].Key, aJobs[I].Width * 2, aJobs[I].Height * 2, hd);
        SetLength(hd, 0);
        Inc(composed);
        ProgressUpdate(0.9 + 0.1 * composed / todo, PT(ptSave));
        if Stopped then Exit;
      end;

    HDLog(Format('%s: %d atlases upscaled (%s) in %.1f s', [aPack, todo, engineName, (GetTickCount64 - t0) / 1000]));
  finally
    fPollDir := '';
    if exe <> '' then
      RunShell('rm -rf ' + Quote(work));
  end;
  finally
    PackDone;
  end;
end;


{$ELSE}
{ iOS: no generator, the cache comes from the Mac }

const
  HD_RESERVE_MB = 600; // Left for the game itself (map, units, sounds, network) after all textures
  // Packs in the order they get the memory (small and always visible first, the many unit animations last)
  HD_PRIORITY: array [0..6] of string = ('Font', 'GUI', 'GUIMain', 'Tileset', 'Houses', 'Trees', 'Units');

var
  fPacksDecided: Boolean = False;
  fPacksAllowed: array [Low(HD_PRIORITY)..High(HD_PRIORITY)] of Boolean;


// 'Units_base_2048x2048_<hash>_v1' -> 'Units', 'Font3_...' -> 'Font'
function PackGroup(const aKey: string): Integer;
var
  pack: string;
  I: Integer;
begin
  pack := Copy(aKey, 1, Pos('_', aKey + '_') - 1);
  while (pack <> '') and CharInSet(pack[Length(pack)], ['0'..'9']) do
    SetLength(pack, Length(pack) - 1);
  Result := -1;
  for I := Low(HD_PRIORITY) to High(HD_PRIORITY) do
    if SameText(HD_PRIORITY[I], pack) then
      Exit(I);
end;


// Size of the atlas in the key, 0 when unknown
function KeyPixels(const aKey: string): Int64;
var
  parts: TUnicodeStringArray;
  dims: TUnicodeStringArray;
begin
  Result := 0;
  parts := aKey.Split(['_']);
  if Length(parts) < 3 then Exit;
  dims := parts[2].Split(['x']);
  if Length(dims) <> 2 then Exit;
  Result := Int64(StrToIntDef(dims[0], 0)) * StrToIntDef(dims[1], 0);
end;


// Decides once which packs are loaded in 2x: the 2x atlases take 4x the memory of the normal ones
procedure DecidePacks;
var
  sr: TSearchRec;
  G: Integer;
  normal, extra: array [Low(HD_PRIORITY)..High(HD_PRIORITY)] of Int64;
  px, normalAll, avail, budget: Int64;
begin
  FillChar(normal, SizeOf(normal), 0);
  FillChar(extra, SizeOf(extra), 0);
  normalAll := 0;
  if FindFirst(CacheDir + '*.hd', faAnyFile, sr) = 0 then
  try
    repeat
      G := PackGroup(sr.Name);
      px := KeyPixels(sr.Name);
      if (G < 0) or (px <= 0) then Continue;
      Inc(normal[G], px * 4);       // RGBA8
      Inc(extra[G], px * 4 * 3);    // 2x in both directions = 4x, the normal atlas is not uploaded then
      Inc(normalAll, px * 4);
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;

  avail := os_proc_available_memory;
  // The Simulator reports 0: it uses the Mac's memory, load everything
  if avail = 0 then
    budget := High(Int64)
  else
    budget := avail - normalAll - Int64(HD_RESERVE_MB) shl 20;
  HDLog(Format('memory available %d MB, normal textures up to %d MB, budget for 2x %d MB',
    [avail shr 20, normalAll shr 20, Max(budget, 0) shr 20]));

  for G := Low(HD_PRIORITY) to High(HD_PRIORITY) do
  begin
    fPacksAllowed[G] := (extra[G] > 0) and (extra[G] <= budget);
    if fPacksAllowed[G] then
      Dec(budget, extra[G]);
    if extra[G] > 0 then
      if fPacksAllowed[G] then
        HDLog(Format('%s: 2x (%d MB more)', [HD_PRIORITY[G], extra[G] shr 20]))
      else
        HDLog(Format('%s: normal, not enough memory for 2x (%d MB more)', [HD_PRIORITY[G], extra[G] shr 20]));
  end;
  fPacksDecided := True;
end;


function HDPackAllowed(const aKey: string): Boolean;
var
  G: Integer;
begin
  fLock.Enter;
  try
    if not fPacksDecided then
      DecidePacks;
    G := PackGroup(aKey);
    Result := (G >= 0) and fPacksAllowed[G];
  finally
    fLock.Leave;
  end;
end;


procedure HDGenerate(const aPack: string; const aJobs: TKMHDJobArray; aTerminated: TBooleanFuncSimple);
var
  I, missing: Integer;
begin
  missing := 0;
  for I := 0 to High(aJobs) do
    if not FileExists(CacheFile(aJobs[I].Key)) then
      Inc(missing);
  if missing > 0 then
    HDLog(Format('%s: %d of %d atlases are not in Documents/hd (copy the cache from the Mac with the same game data '
      + 'and graphics settings), they stay normal', [aPack, missing, Length(aJobs)]));
end;


function HDProgressRunning: Boolean;
begin
  Result := False;
end;


procedure HDProgressBegin(const aGameDir, aLocale: string; aAlphaShadows: Boolean);
begin
end;


procedure HDProgressEnd;
begin
end;
{$ENDIF}


{ Texts of the option in all game languages }
type
  TKMHDTexts = record
    Code: string;
    T: array [TKMHDText] of string;
  end;

const
  HD_TEXTS: array [0..27] of TKMHDTexts = (
    (Code: 'eng'; T: ('Upscaled textures',
      'Game graphics enlarged 2x by AI (Real-ESRGAN). Requires a restart.',
      'Upscaled textures will be used after restarting the game. On the next start the textures are upscaled first, which can take several minutes. They are stored in Application Support and reused later.',
      'The original textures will be used after restarting the game.',
      'Smoothed font',
      'Game font enlarged 2x and smoothed by AI (Real-ESRGAN). Requires a restart.',
      'The smoothed font will be used after restarting the game. On the next start the font is smoothed first, which can take a moment.',
      'The original pixel font will be used after restarting the game.')),
    (Code: 'cze'; T: ('Upscalované textury',
      'Herní grafika zvětšená 2× pomocí AI (Real-ESRGAN). Vyžaduje restart hry.',
      'Upscalované textury se použijí po restartu hry. Při příštím spuštění se textury nejprve zvětší, což může trvat několik minut. Uloží se do Application Support a příště se použijí znovu.',
      'Po restartu hry se použijí původní textury.',
      'Vyhlazené písmo',
      'Herní písmo zvětšené 2× a vyhlazené pomocí AI (Real-ESRGAN). Vyžaduje restart hry.',
      'Vyhlazené písmo se použije po restartu hry. Při příštím spuštění se písmo nejprve vyhladí, což může chvíli trvat.',
      'Po restartu hry se použije původní pixelové písmo.')),
    (Code: 'svk'; T: ('Upscalované textúry',
      'Herná grafika zväčšená 2× pomocou AI (Real-ESRGAN). Vyžaduje reštart hry.',
      'Upscalované textúry sa použijú po reštarte hry. Pri ďalšom spustení sa textúry najprv zväčšia, čo môže trvať niekoľko minút. Uložia sa do Application Support a nabudúce sa použijú znova.',
      'Po reštarte hry sa použijú pôvodné textúry.',
      'Vyhladené písmo',
      'Herné písmo zväčšené 2× a vyhladené pomocou AI (Real-ESRGAN). Vyžaduje reštart hry.',
      'Vyhladené písmo sa použije po reštarte hry. Pri ďalšom spustení sa písmo najprv vyhladí, čo môže chvíľu trvať.',
      'Po reštarte hry sa použije pôvodné pixelové písmo.')),
    (Code: 'ger'; T: ('Hochskalierte Texturen',
      'Spielgrafik per KI (Real-ESRGAN) 2× vergrößert. Erfordert einen Neustart.',
      'Die hochskalierten Texturen werden nach einem Neustart des Spiels verwendet. Beim nächsten Start werden die Texturen zuerst vergrößert, was einige Minuten dauern kann. Sie werden in Application Support gespeichert und später wiederverwendet.',
      'Nach einem Neustart des Spiels werden die Originaltexturen verwendet.',
      'Geglättete Schrift',
      'Spielschrift per KI (Real-ESRGAN) 2× vergrößert und geglättet. Erfordert einen Neustart.',
      'Die geglättete Schrift wird nach einem Neustart des Spiels verwendet. Beim nächsten Start wird die Schrift zuerst geglättet, was einen Moment dauern kann.',
      'Nach einem Neustart des Spiels wird die ursprüngliche Pixelschrift verwendet.')),
    (Code: 'pol'; T: ('Przeskalowane tekstury',
      'Grafika gry powiększona 2× przez AI (Real-ESRGAN). Wymaga ponownego uruchomienia.',
      'Przeskalowane tekstury zostaną użyte po ponownym uruchomieniu gry. Przy następnym uruchomieniu tekstury zostaną najpierw powiększone, co może potrwać kilka minut. Zostaną zapisane w Application Support i użyte ponownie.',
      'Po ponownym uruchomieniu gry zostaną użyte oryginalne tekstury.',
      'Wygładzona czcionka',
      'Czcionka gry powiększona 2× i wygładzona przez AI (Real-ESRGAN). Wymaga ponownego uruchomienia.',
      'Wygładzona czcionka zostanie użyta po ponownym uruchomieniu gry. Przy następnym uruchomieniu czcionka zostanie najpierw wygładzona, co może chwilę potrwać.',
      'Po ponownym uruchomieniu gry zostanie użyta oryginalna czcionka pikselowa.')),
    (Code: 'fre'; T: ('Textures agrandies',
      'Graphismes agrandis 2× par IA (Real-ESRGAN). Nécessite un redémarrage.',
      'Les textures agrandies seront utilisées après le redémarrage du jeu. Au prochain démarrage, les textures seront d''abord agrandies, ce qui peut prendre plusieurs minutes. Elles sont enregistrées dans Application Support et réutilisées ensuite.',
      'Les textures d''origine seront utilisées après le redémarrage du jeu.',
      'Police lissée',
      'Police du jeu agrandie 2× et lissée par IA (Real-ESRGAN). Nécessite un redémarrage.',
      'La police lissée sera utilisée après le redémarrage du jeu. Au prochain démarrage, la police sera d''abord lissée, ce qui peut prendre un moment.',
      'La police pixelisée d''origine sera utilisée après le redémarrage du jeu.')),
    (Code: 'spa'; T: ('Texturas mejoradas',
      'Gráficos ampliados 2× con IA (Real-ESRGAN). Requiere reiniciar.',
      'Las texturas mejoradas se usarán tras reiniciar el juego. En el próximo inicio primero se ampliarán las texturas, lo que puede tardar varios minutos. Se guardan en Application Support y se reutilizan después.',
      'Tras reiniciar el juego se usarán las texturas originales.',
      'Fuente suavizada',
      'Fuente del juego ampliada 2× y suavizada con IA (Real-ESRGAN). Requiere reiniciar.',
      'La fuente suavizada se usará tras reiniciar el juego. En el próximo inicio primero se suavizará la fuente, lo que puede tardar un momento.',
      'Tras reiniciar el juego se usará la fuente pixelada original.')),
    (Code: 'ita'; T: ('Texture migliorate',
      'Grafica ingrandita 2× con IA (Real-ESRGAN). Richiede il riavvio.',
      'Le texture migliorate verranno usate dopo il riavvio del gioco. Al prossimo avvio le texture verranno prima ingrandite, il che può richiedere alcuni minuti. Vengono salvate in Application Support e riutilizzate in seguito.',
      'Dopo il riavvio del gioco verranno usate le texture originali.',
      'Carattere smussato',
      'Carattere del gioco ingrandito 2× e smussato con IA (Real-ESRGAN). Richiede il riavvio.',
      'Il carattere smussato verrà usato dopo il riavvio del gioco. Al prossimo avvio il carattere verrà prima smussato, il che può richiedere un momento.',
      'Dopo il riavvio del gioco verrà usato il carattere pixel originale.')),
    (Code: 'ptb'; T: ('Texturas ampliadas',
      'Gráficos ampliados 2× por IA (Real-ESRGAN). Requer reinício.',
      'As texturas ampliadas serão usadas após reiniciar o jogo. Na próxima inicialização as texturas serão ampliadas primeiro, o que pode levar alguns minutos. Elas ficam salvas em Application Support e são reutilizadas depois.',
      'As texturas originais serão usadas após reiniciar o jogo.',
      'Fonte suavizada',
      'Fonte do jogo ampliada 2× e suavizada por IA (Real-ESRGAN). Requer reinício.',
      'A fonte suavizada será usada após reiniciar o jogo. Na próxima inicialização a fonte será suavizada primeiro, o que pode levar um momento.',
      'A fonte pixelada original será usada após reiniciar o jogo.')),
    (Code: 'dut'; T: ('Opgeschaalde texturen',
      'Spelgraphics 2× vergroot met AI (Real-ESRGAN). Vereist een herstart.',
      'De opgeschaalde texturen worden gebruikt na het herstarten van het spel. Bij de volgende start worden de texturen eerst vergroot, wat enkele minuten kan duren. Ze worden opgeslagen in Application Support en later hergebruikt.',
      'Na het herstarten van het spel worden de originele texturen gebruikt.',
      'Afgevlakt lettertype',
      'Spellettertype 2× vergroot en afgevlakt met AI (Real-ESRGAN). Vereist een herstart.',
      'Het afgevlakte lettertype wordt gebruikt na het herstarten van het spel. Bij de volgende start wordt het lettertype eerst afgevlakt, wat even kan duren.',
      'Na het herstarten van het spel wordt het originele pixellettertype gebruikt.')),
    (Code: 'rus'; T: ('Улучшенные текстуры',
      'Графика увеличена в 2 раза с помощью ИИ (Real-ESRGAN). Нужен перезапуск.',
      'Улучшенные текстуры будут использованы после перезапуска игры. При следующем запуске текстуры сначала будут увеличены, это может занять несколько минут. Они сохраняются в Application Support и используются повторно.',
      'После перезапуска игры будут использованы исходные текстуры.',
      'Сглаженный шрифт',
      'Шрифт игры увеличен в 2 раза и сглажен с помощью ИИ (Real-ESRGAN). Нужен перезапуск.',
      'Сглаженный шрифт будет использован после перезапуска игры. При следующем запуске шрифт сначала будет сглажен, это может занять некоторое время.',
      'После перезапуска игры будет использован исходный пиксельный шрифт.')),
    (Code: 'ukr'; T: ('Покращені текстури',
      'Графіку збільшено вдвічі за допомогою ШІ (Real-ESRGAN). Потрібен перезапуск.',
      'Покращені текстури буде використано після перезапуску гри. Під час наступного запуску текстури спочатку буде збільшено, це може тривати кілька хвилин. Вони зберігаються в Application Support і використовуються повторно.',
      'Після перезапуску гри буде використано оригінальні текстури.',
      'Згладжений шрифт',
      'Шрифт гри збільшено вдвічі та згладжено за допомогою ШІ (Real-ESRGAN). Потрібен перезапуск.',
      'Згладжений шрифт буде використано після перезапуску гри. Під час наступного запуску шрифт спочатку буде згладжено, це може зайняти трохи часу.',
      'Після перезапуску гри буде використано оригінальний піксельний шрифт.')),
    (Code: 'bel'; T: ('Палепшаныя тэкстуры',
      'Графіка павялічана ўдвая з дапамогай ШІ (Real-ESRGAN). Патрэбны перазапуск.',
      'Палепшаныя тэкстуры будуць выкарыстаны пасля перазапуску гульні. Пры наступным запуску тэкстуры спачатку будуць павялічаны, гэта можа заняць некалькі хвілін. Яны захоўваюцца ў Application Support і выкарыстоўваюцца паўторна.',
      'Пасля перазапуску гульні будуць выкарыстаны арыгінальныя тэкстуры.',
      'Згладжаны шрыфт',
      'Шрыфт гульні павялічаны ўдвая і згладжаны з дапамогай ШІ (Real-ESRGAN). Патрэбны перазапуск.',
      'Згладжаны шрыфт будзе выкарыстаны пасля перазапуску гульні. Пры наступным запуску шрыфт спачатку будзе згладжаны, гэта можа заняць крыху часу.',
      'Пасля перазапуску гульні будзе выкарыстаны арыгінальны піксельны шрыфт.')),
    (Code: 'bul'; T: ('Подобрени текстури',
      'Графиката е увеличена 2× с ИИ (Real-ESRGAN). Изисква рестарт.',
      'Подобрените текстури ще се използват след рестартиране на играта. При следващото стартиране текстурите първо ще бъдат увеличени, което може да отнеме няколко минути. Те се запазват в Application Support и се използват повторно.',
      'След рестартиране на играта ще се използват оригиналните текстури.',
      'Изгладен шрифт',
      'Шрифтът на играта е увеличен 2× и изгладен с ИИ (Real-ESRGAN). Изисква рестарт.',
      'Изгладеният шрифт ще се използва след рестартиране на играта. При следващото стартиране шрифтът първо ще бъде изгладен, което може да отнеме малко време.',
      'След рестартиране на играта ще се използва оригиналният пикселен шрифт.')),
    (Code: 'srb'; T: ('Побољшане текстуре',
      'Графика увећана 2× помоћу ВИ (Real-ESRGAN). Потребно је поновно покретање.',
      'Побољшане текстуре ће се користити након поновног покретања игре. При следећем покретању текстуре ће прво бити увећане, што може трајати неколико минута. Чувају се у Application Support и касније се поново користе.',
      'Након поновног покретања игре користиће се оригиналне текстуре.',
      'Заглађен фонт',
      'Фонт игре увећан 2× и заглађен помоћу ВИ (Real-ESRGAN). Потребно је поновно покретање.',
      'Заглађен фонт ће се користити након поновног покретања игре. При следећем покретању фонт ће прво бити заглађен, што може мало потрајати.',
      'Након поновног покретања игре користиће се оригинални пикселски фонт.')),
    (Code: 'slv'; T: ('Povečane teksture',
      'Grafika igre povečana 2× z UI (Real-ESRGAN). Zahteva ponovni zagon.',
      'Povečane teksture bodo uporabljene po ponovnem zagonu igre. Ob naslednjem zagonu bodo teksture najprej povečane, kar lahko traja nekaj minut. Shranijo se v Application Support in se nato znova uporabijo.',
      'Po ponovnem zagonu igre bodo uporabljene izvirne teksture.',
      'Zglajena pisava',
      'Pisava igre povečana 2× in zglajena z UI (Real-ESRGAN). Zahteva ponovni zagon.',
      'Zglajena pisava bo uporabljena po ponovnem zagonu igre. Ob naslednjem zagonu bo pisava najprej zglajena, kar lahko traja trenutek.',
      'Po ponovnem zagonu igre bo uporabljena izvirna pikselna pisava.')),
    (Code: 'hun'; T: ('Felskálázott textúrák',
      'MI-vel (Real-ESRGAN) 2×-re nagyított grafika. Újraindítást igényel.',
      'A felskálázott textúrák a játék újraindítása után lesznek használva. A következő indításkor a textúrák előbb felnagyításra kerülnek, ami néhány percig tarthat. Az Application Support mappába kerülnek, és később újra felhasználhatók.',
      'A játék újraindítása után az eredeti textúrák lesznek használva.',
      'Simított betűtípus',
      'MI-vel (Real-ESRGAN) 2×-re nagyított és simított betűtípus. Újraindítást igényel.',
      'A simított betűtípus a játék újraindítása után lesz használva. A következő indításkor a betűtípus előbb simításra kerül, ami egy kis ideig tarthat.',
      'A játék újraindítása után az eredeti pixeles betűtípus lesz használva.')),
    (Code: 'rom'; T: ('Texturi mărite',
      'Grafica jocului mărită 2× cu AI (Real-ESRGAN). Necesită repornire.',
      'Texturile mărite vor fi folosite după repornirea jocului. La următoarea pornire texturile vor fi mai întâi mărite, ceea ce poate dura câteva minute. Ele sunt salvate în Application Support şi refolosite ulterior.',
      'După repornirea jocului vor fi folosite texturile originale.',
      'Font netezit',
      'Fontul jocului mărit 2× şi netezit cu AI (Real-ESRGAN). Necesită repornire.',
      'Fontul netezit va fi folosit după repornirea jocului. La următoarea pornire fontul va fi mai întâi netezit, ceea ce poate dura puţin.',
      'După repornirea jocului va fi folosit fontul pixelat original.')),
    (Code: 'tur'; T: ('Yükseltilmiş dokular',
      'Oyun grafikleri yapay zekâ (Real-ESRGAN) ile 2× büyütülür. Yeniden başlatma gerekir.',
      'Yükseltilmiş dokular oyun yeniden başlatıldıktan sonra kullanılacak. Bir sonraki açılışta dokular önce büyütülecek, bu birkaç dakika sürebilir. Application Support klasörüne kaydedilir ve daha sonra yeniden kullanılır.',
      'Oyun yeniden başlatıldıktan sonra orijinal dokular kullanılacak.',
      'Yumuşatılmış yazı tipi',
      'Oyun yazı tipi yapay zekâ (Real-ESRGAN) ile 2× büyütülür ve yumuşatılır. Yeniden başlatma gerekir.',
      'Yumuşatılmış yazı tipi oyun yeniden başlatıldıktan sonra kullanılacak. Bir sonraki açılışta yazı tipi önce yumuşatılacak, bu biraz sürebilir.',
      'Oyun yeniden başlatıldıktan sonra orijinal piksel yazı tipi kullanılacak.')),
    (Code: 'swe'; T: ('Uppskalade texturer',
      'Spelgrafik förstorad 2× med AI (Real-ESRGAN). Kräver omstart.',
      'De uppskalade texturerna används efter att spelet startats om. Vid nästa start förstoras texturerna först, vilket kan ta flera minuter. De sparas i Application Support och återanvänds sedan.',
      'Originaltexturerna används efter att spelet startats om.',
      'Utjämnat typsnitt',
      'Spelets typsnitt förstorat 2× och utjämnat med AI (Real-ESRGAN). Kräver omstart.',
      'Det utjämnade typsnittet används efter att spelet startats om. Vid nästa start utjämnas typsnittet först, vilket kan ta en stund.',
      'Det ursprungliga pixeltypsnittet används efter att spelet startats om.')),
    (Code: 'nor'; T: ('Oppskalerte teksturer',
      'Spillgrafikk forstørret 2× med KI (Real-ESRGAN). Krever omstart.',
      'De oppskalerte teksturene brukes etter at spillet er startet på nytt. Ved neste oppstart forstørres teksturene først, noe som kan ta flere minutter. De lagres i Application Support og brukes igjen senere.',
      'De originale teksturene brukes etter at spillet er startet på nytt.',
      'Glattet skrift',
      'Spillets skrift forstørret 2× og glattet med KI (Real-ESRGAN). Krever omstart.',
      'Den glattede skriften brukes etter at spillet er startet på nytt. Ved neste oppstart glattes skriften først, noe som kan ta litt tid.',
      'Den originale pikselskriften brukes etter at spillet er startet på nytt.')),
    (Code: 'fin'; T: ('Skaalatut tekstuurit',
      'Pelin grafiikka suurennettu 2× tekoälyllä (Real-ESRGAN). Vaatii uudelleenkäynnistyksen.',
      'Skaalattuja tekstuureja käytetään, kun peli käynnistetään uudelleen. Seuraavalla käynnistyskerralla tekstuurit suurennetaan ensin, mikä voi kestää useita minuutteja. Ne tallennetaan Application Supportiin ja niitä käytetään myöhemmin uudelleen.',
      'Alkuperäisiä tekstuureja käytetään, kun peli käynnistetään uudelleen.',
      'Pehmennetty fontti',
      'Pelin fontti suurennettu 2× ja pehmennetty tekoälyllä (Real-ESRGAN). Vaatii uudelleenkäynnistyksen.',
      'Pehmennettyä fonttia käytetään, kun peli käynnistetään uudelleen. Seuraavalla käynnistyskerralla fontti pehmennetään ensin, mikä voi kestää hetken.',
      'Alkuperäistä pikselifonttia käytetään, kun peli käynnistetään uudelleen.')),
    (Code: 'est'; T: ('Suurendatud tekstuurid',
      'Mängugraafika suurendatud 2× tehisintellektiga (Real-ESRGAN). Vajab taaskäivitust.',
      'Suurendatud tekstuure kasutatakse pärast mängu taaskäivitamist. Järgmisel käivitamisel suurendatakse tekstuurid esmalt, mis võib võtta mitu minutit. Need salvestatakse kausta Application Support ja neid kasutatakse hiljem uuesti.',
      'Pärast mängu taaskäivitamist kasutatakse algseid tekstuure.',
      'Silutud font',
      'Mängu font suurendatud 2× ja silutud tehisintellektiga (Real-ESRGAN). Vajab taaskäivitust.',
      'Silutud fonti kasutatakse pärast mängu taaskäivitamist. Järgmisel käivitamisel silutakse font esmalt, mis võib veidi aega võtta.',
      'Pärast mängu taaskäivitamist kasutatakse algset pikslifonti.')),
    (Code: 'lit'; T: ('Padidintos tekstūros',
      'Žaidimo grafika padidinta 2× DI (Real-ESRGAN). Reikia paleisti iš naujo.',
      'Padidintos tekstūros bus naudojamos iš naujo paleidus žaidimą. Kitą kartą paleidus tekstūros pirmiausia bus padidintos, tai gali užtrukti kelias minutes. Jos išsaugomos Application Support aplanke ir vėliau naudojamos dar kartą.',
      'Iš naujo paleidus žaidimą bus naudojamos originalios tekstūros.',
      'Išlygintas šriftas',
      'Žaidimo šriftas padidintas 2× ir išlygintas DI (Real-ESRGAN). Reikia paleisti iš naujo.',
      'Išlygintas šriftas bus naudojamas iš naujo paleidus žaidimą. Kitą kartą paleidus šriftas pirmiausia bus išlygintas, tai gali šiek tiek užtrukti.',
      'Iš naujo paleidus žaidimą bus naudojamas originalus pikselių šriftas.')),
    (Code: 'vie'; T: ('Họa tiết nâng cấp',
      'Đồ họa trò chơi phóng to 2× bằng AI (Real-ESRGAN). Cần khởi động lại.',
      'Họa tiết nâng cấp sẽ được dùng sau khi khởi động lại trò chơi. Lần khởi động tới, họa tiết sẽ được phóng to trước, có thể mất vài phút. Chúng được lưu trong Application Support và được dùng lại sau này.',
      'Họa tiết gốc sẽ được dùng sau khi khởi động lại trò chơi.',
      'Phông chữ làm mịn',
      'Phông chữ trò chơi phóng to 2× và làm mịn bằng AI (Real-ESRGAN). Cần khởi động lại.',
      'Phông chữ làm mịn sẽ được dùng sau khi khởi động lại trò chơi. Lần khởi động tới, phông chữ sẽ được làm mịn trước, có thể mất một lúc.',
      'Phông chữ điểm ảnh gốc sẽ được dùng sau khi khởi động lại trò chơi.')),
    (Code: 'chn'; T: ('高清纹理',
      '使用 AI（Real-ESRGAN）将游戏图形放大 2 倍。需要重启。',
      '重启游戏后将使用高清纹理。下次启动时会先放大纹理，可能需要几分钟。纹理保存在 Application Support 中，之后会重复使用。',
      '重启游戏后将使用原始纹理。',
      '平滑字体',
      '使用 AI（Real-ESRGAN）将游戏字体放大 2 倍并平滑。需要重启。',
      '重启游戏后将使用平滑字体。下次启动时会先平滑字体，可能需要一点时间。',
      '重启游戏后将使用原始像素字体。')),
    (Code: 'jpn'; T: ('高解像度テクスチャ',
      'AI（Real-ESRGAN）でゲーム画像を2倍に拡大します。再起動が必要です。',
      '高解像度テクスチャはゲームの再起動後に使用されます。次回起動時にまずテクスチャを拡大するため、数分かかる場合があります。Application Support に保存され、以後は再利用されます。',
      'ゲームの再起動後に元のテクスチャが使用されます。',
      'なめらかなフォント',
      'AI（Real-ESRGAN）でゲームのフォントを2倍に拡大し、なめらかにします。再起動が必要です。',
      'なめらかなフォントはゲームの再起動後に使用されます。次回起動時にまずフォントを処理するため、少し時間がかかる場合があります。',
      'ゲームの再起動後に元のピクセルフォントが使用されます。')),
    (Code: 'kor'; T: ('업스케일 텍스처',
      'AI(Real-ESRGAN)로 게임 그래픽을 2배 확대합니다. 재시작이 필요합니다.',
      '업스케일 텍스처는 게임을 다시 시작한 후 사용됩니다. 다음 시작 시 텍스처를 먼저 확대하며 몇 분 정도 걸릴 수 있습니다. Application Support에 저장되어 이후 다시 사용됩니다.',
      '게임을 다시 시작하면 원래 텍스처가 사용됩니다.',
      '부드러운 글꼴',
      'AI(Real-ESRGAN)로 게임 글꼴을 2배 확대하고 부드럽게 합니다. 재시작이 필요합니다.',
      '부드러운 글꼴은 게임을 다시 시작한 후 사용됩니다. 다음 시작 시 글꼴을 먼저 처리하며 잠시 걸릴 수 있습니다.',
      '게임을 다시 시작하면 원래 픽셀 글꼴이 사용됩니다.'))
  );


function HDText(aText: TKMHDText; const aLocale: string): string;
{$IFDEF IOS}
const
  // iOS: the cache is copied from the Mac, not made on the device
  IOS_TEXTS: array [Boolean {Czech}, htHint..htFontRestartOff] of string = (
    ('Game graphics enlarged 2x by AI on the Mac (copied into the hd folder). Parts that do not fit into the memory stay normal. Requires a restart.',
     'Upscaled textures will be used after restarting the game (close it in the app switcher). They must be copied from the Mac into the hd folder of the app. Also in iOS Settings > KaM Remake.',
     'The original textures will be used after restarting the game (close it in the app switcher).',
     '',
     'Game font enlarged 2x and smoothed by AI on the Mac (copied into the hd folder). Requires a restart.',
     'The smoothed font will be used after restarting the game (close it in the app switcher).',
     'The original font will be used after restarting the game (close it in the app switcher).'),
    ('Grafika hry 2× zvětšená pomocí AI na Macu (nakopírovaná do složky hd). Co se nevejde do paměti, zůstane normální. Projeví se po restartu.',
     'Vylepšená grafika se použije po restartu hry (zavři ji v přepínači aplikací). Musí být nakopírovaná z Macu do složky hd aplikace. Přepnout jde i v Nastavení iPhonu > KaM Remake.',
     'Původní grafika se použije po restartu hry (zavři ji v přepínači aplikací).',
     '',
     'Písmo hry 2× zvětšené a vyhlazené pomocí AI na Macu (nakopírované do složky hd). Projeví se po restartu.',
     'Vyhlazené písmo se použije po restartu hry (zavři ji v přepínači aplikací).',
     'Původní písmo se použije po restartu hry (zavři ji v přepínači aplikací).'));
{$ENDIF}
var
  I: Integer;
begin
  {$IFDEF IOS}
  if (aText in [htHint, htRestartOn, htRestartOff, htFontHint, htFontRestartOn, htFontRestartOff])
  and (SameText(aLocale, 'eng') or SameText(aLocale, 'cze')) then
    Exit(IOS_TEXTS[SameText(aLocale, 'cze'), aText]);
  {$ENDIF}
  Result := HD_TEXTS[0].T[aText];
  for I := Low(HD_TEXTS) to High(HD_TEXTS) do
    if SameText(HD_TEXTS[I].Code, aLocale) then
      Exit(HD_TEXTS[I].T[aText]);
end;


initialization
  fLock := TCriticalSection.Create;

finalization
  fLock.Free;

end.
