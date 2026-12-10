unit KM_LclCompat;
{$I KaM_Remake.inc}
// Minimal LCL replacements for VCL-only controls used by the debug panel of KM_FormMain (FPC/Lazarus builds only).
// VCL TCategoryPanelGroup / TCategoryPanel: a vertical stack of collapsible panels.
// Only what the game code and KM_FormMain.lfm need is implemented.
interface
{$IFDEF FPC}
uses
  Classes, Controls, ExtCtrls, Forms, Graphics;

type
  TCategoryHeaderStyle = (hsGradient, hsImage, hsThemed);

  // VCL puts the child controls of a TCategoryPanel onto a surface; here the children live on the panel itself,
  // so "Controls[0] is TCategoryPanelSurface" checks are simply False.
  TCategoryPanelSurface = class(TCustomPanel);

  TCategoryPanel = class(TCustomPanel)
  private
    fCollapsed: Boolean;
    fExpandedHeight: Integer;
    fOnExpand: TNotifyEvent;
    fOnCollapse: TNotifyEvent;
    procedure SetCollapsed(aValue: Boolean);
    procedure SetExpandedHeight(aValue: Integer);
    function HeaderHeight: Integer;
    procedure ApplyHeight;
  protected
    procedure Loaded; override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(aOwner: TComponent); override;
    procedure Expand;
    procedure Collapse;
  published
    property Align;
    property Caption;
    property Collapsed: Boolean read fCollapsed write SetCollapsed default False;
    property Color;
    property DoubleBuffered;
    property Enabled;
    property ExpandedHeight: Integer read fExpandedHeight write SetExpandedHeight default 200;
    property Font;
    property ParentColor;
    property ParentFont;
    property TabOrder;
    property Visible;
    property OnCollapse: TNotifyEvent read fOnCollapse write fOnCollapse;
    property OnExpand: TNotifyEvent read fOnExpand write fOnExpand;
  end;

  TCategoryPanelGroup = class(TScrollBox)
  private
    fHeaderFont: TFont;
    fHeaderHeight: Integer;
    fHeaderStyle: TCategoryHeaderStyle;
    fPanels: TList;
    procedure SetHeaderFont(aValue: TFont);
    function GetPanels: TList;
  public
    constructor Create(aOwner: TComponent); override;
    destructor Destroy; override;
    procedure CollapseAll;
    procedure ExpandAll;
    // Child category panels, top to bottom (rebuilt on every access)
    property Panels: TList read GetPanels;
  published
    property DoubleBuffered;
    property HeaderFont: TFont read fHeaderFont write SetHeaderFont;
    property HeaderHeight: Integer read fHeaderHeight write fHeaderHeight default 24;
    property HeaderStyle: TCategoryHeaderStyle read fHeaderStyle write fHeaderStyle default hsThemed;
  end;
{$ENDIF}

implementation
{$IFDEF FPC}
uses
  Math;


{ TCategoryPanel }
constructor TCategoryPanel.Create(aOwner: TComponent);
begin
  inherited;
  fExpandedHeight := 200;
  BevelOuter := bvNone;
  Align := alTop;
end;


function TCategoryPanel.HeaderHeight: Integer;
begin
  if Parent is TCategoryPanelGroup then
    Result := TCategoryPanelGroup(Parent).HeaderHeight
  else
    Result := 24;
end;


procedure TCategoryPanel.ApplyHeight;
begin
  if fCollapsed then
    Height := HeaderHeight
  else
    Height := fExpandedHeight;
end;


procedure TCategoryPanel.Loaded;
var
  I: Integer;
begin
  inherited;
  // In VCL the children are positioned on the surface below the header
  for I := 0 to ControlCount - 1 do
    Controls[I].Top := Controls[I].Top + HeaderHeight;
  ApplyHeight;
end;


procedure TCategoryPanel.SetCollapsed(aValue: Boolean);
begin
  if fCollapsed = aValue then Exit;
  if not fCollapsed and not (csLoading in ComponentState) then
    fExpandedHeight := Height;
  fCollapsed := aValue;
  if csLoading in ComponentState then Exit;
  ApplyHeight;
  if fCollapsed then
  begin
    if Assigned(fOnCollapse) then fOnCollapse(Self);
  end
  else
    if Assigned(fOnExpand) then fOnExpand(Self);
end;


procedure TCategoryPanel.SetExpandedHeight(aValue: Integer);
begin
  fExpandedHeight := aValue;
  if not (csLoading in ComponentState) and not fCollapsed then
    Height := aValue;
end;


procedure TCategoryPanel.Expand;
begin
  Collapsed := False;
end;


procedure TCategoryPanel.Collapse;
begin
  Collapsed := True;
end;


procedure TCategoryPanel.Paint;
var
  hh: Integer;
  arrow: string;
begin
  inherited;
  hh := HeaderHeight;
  Canvas.Brush.Color := clBtnShadow;
  Canvas.FillRect(0, 0, Width, hh);
  if Parent is TCategoryPanelGroup then
    Canvas.Font := TCategoryPanelGroup(Parent).HeaderFont;
  Canvas.Font.Color := clBtnText;
  if fCollapsed then arrow := '+ ' else arrow := '- ';
  Canvas.TextOut(4, Max(0, (hh - Canvas.TextHeight('Wg')) div 2), arrow + Caption);
end;


procedure TCategoryPanel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if (Button = mbLeft) and (Y < HeaderHeight) then
    Collapsed := not Collapsed;
end;


{ TCategoryPanelGroup }
constructor TCategoryPanelGroup.Create(aOwner: TComponent);
begin
  inherited;
  fHeaderFont := TFont.Create;
  fHeaderHeight := 24;
  fHeaderStyle := hsThemed;
  fPanels := TList.Create;
  VertScrollBar.Tracking := True;
  HorzScrollBar.Visible := False;
end;


destructor TCategoryPanelGroup.Destroy;
begin
  fPanels.Free;
  fHeaderFont.Free;
  inherited;
end;


procedure TCategoryPanelGroup.SetHeaderFont(aValue: TFont);
begin
  fHeaderFont.Assign(aValue);
end;


function TCategoryPanelGroup.GetPanels: TList;
var
  I, J: Integer;
begin
  fPanels.Clear;
  for I := 0 to ControlCount - 1 do
    if Controls[I] is TCategoryPanel then
    begin
      // keep top-to-bottom order
      J := 0;
      while (J < fPanels.Count) and (TControl(fPanels[J]).Top <= Controls[I].Top) do
        Inc(J);
      fPanels.Insert(J, Controls[I]);
    end;
  Result := fPanels;
end;


procedure TCategoryPanelGroup.CollapseAll;
var
  I: Integer;
begin
  for I := 0 to Panels.Count - 1 do
    TCategoryPanel(Panels[I]).Collapsed := True;
end;


procedure TCategoryPanelGroup.ExpandAll;
var
  I: Integer;
begin
  for I := 0 to Panels.Count - 1 do
    TCategoryPanel(Panels[I]).Collapsed := False;
end;


initialization
  RegisterClasses([TCategoryPanelGroup, TCategoryPanel]);
{$ENDIF}
end.
