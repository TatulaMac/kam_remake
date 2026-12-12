unit KM_MacCocoa;
// macOS-only helpers that need Cocoa / Objective-C access
{$mode objfpc}{$H+}
{$modeswitch objectivec1}
interface
uses
  Controls;

// Cocoa plays the system alert sound for every key the focused view does not handle itself.
// The game reads keys through LCL events, so the sound is wrong there: switch it off for aControl
procedure MacBlockKeyBeep(aControl: TWinControl);

implementation
uses
  CocoaAll, CocoaPrivate, CocoaCommonCallback;

procedure MacBlockKeyBeep(aControl: TWinControl);
var
  cb: ICommonCallback;
  obj: TObject;
begin
  if (aControl = nil) or not aControl.HandleAllocated then Exit;
  cb := NSObject(aControl.Handle).lclGetCallback;
  if cb = nil then Exit;
  obj := cb.GetCallbackObject;
  if obj is TLCLCommonCallback then
    TLCLCommonCallback(obj).BlockCocoaKeyBeep := True;
end;

end.
