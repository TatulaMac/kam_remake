// FPC (Lazarus) build: the resource exporter relies on Delphi anonymous methods (TProc<>, closures queued
// on a worker thread) which FPC 3.2 does not support. It is a developer-only tool (main menu > Export),
// so FPC builds get this stub with the same public interface that only reports "not available".
interface
uses
  SysUtils, KM_ResTypes, KM_Defaults;

type
  TKMResExportDoneProc = procedure (aResourceName: string);

  TKMResExporter = class
  private
    procedure NotAvailable(aOnDone: TKMResExportDoneProc; const aWhat: string);
  public
    procedure ExportTreeAnimHD(aOnDone: TKMResExportDoneProc);
    procedure ExportTreeAnim(aOnDone: TKMResExportDoneProc);
    procedure ExportHouseAnimHD(aOnDone: TKMResExportDoneProc);
    procedure ExportHouseAnim(aOnDone: TKMResExportDoneProc);
    procedure ExportUnitAnimHD(aUnitFrom, aUnitTo: TKMUnitType; aExportThoughts, aExportUnused: Boolean; aOnDone: TKMResExportDoneProc);
    procedure ExportUnitAnim(aUnitFrom, aUnitTo: TKMUnitType; aExportUnused: Boolean; aOnDone: TKMResExportDoneProc);
    procedure ExportSpritesFromRXXToPNG(aRT: TRXType; aOnDone: TKMResExportDoneProc);
    procedure ExportSpritesFromRXAToPNG(aRT: TRXType; aOnDone: TKMResExportDoneProc);
  end;


implementation
uses
  KM_Log;


procedure TKMResExporter.NotAvailable(aOnDone: TKMResExportDoneProc; const aWhat: string);
begin
  gLog.AddTime('Resource export is not available in the FPC build: ' + aWhat);
end;

procedure TKMResExporter.ExportTreeAnimHD(aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'TreeAnimHD'); end;
procedure TKMResExporter.ExportTreeAnim(aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'TreeAnim'); end;
procedure TKMResExporter.ExportHouseAnimHD(aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'HouseAnimHD'); end;
procedure TKMResExporter.ExportHouseAnim(aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'HouseAnim'); end;
procedure TKMResExporter.ExportUnitAnimHD(aUnitFrom, aUnitTo: TKMUnitType; aExportThoughts, aExportUnused: Boolean; aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'UnitAnimHD'); end;
procedure TKMResExporter.ExportUnitAnim(aUnitFrom, aUnitTo: TKMUnitType; aExportUnused: Boolean; aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'UnitAnim'); end;
procedure TKMResExporter.ExportSpritesFromRXXToPNG(aRT: TRXType; aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'RXX'); end;
procedure TKMResExporter.ExportSpritesFromRXAToPNG(aRT: TRXType; aOnDone: TKMResExportDoneProc); begin NotAvailable(aOnDone, 'RXA'); end;

