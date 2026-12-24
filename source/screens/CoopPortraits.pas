unit CoopPortraits;

{$I GameOptions.inc}

// The session's rangers as round portraits (checklist p12-portraits; DECISIONS.md 2026-12-24): a row at
// the top, left of the star map's small map, and in the same place on the screens of a planet or a station. The ring says what the ranger does: green goes on, amber the day waits for it, blue landed or
// docked, violet away (a quest, a battle, a talk, a capsule), grey nobody plays it, red it holds the pause.
// A small mark: "?" its ship stands without an order, two bars the pause. Under the mouse: a note with the
// name and the state in words (CoopSession.CoopFaces).
//
// The row lives on the loop's OverlayPanel. CoopSession calls CoopPortraitsTick every frame.

interface

uses Types, GI_MessageLoop;

procedure CoopPortraitsTick;
// The row covers this point of the star map: a click there is no order to fly.
function CoopPortraitsCover(Point: TPoint): Boolean;
procedure CoopPortraitsLeave(Loop: TMessageLoopGI);
procedure CoopPortraitsRemoveAll;
// Autotest: the centre of a ranger's portrait on the screen, False when it is not shown; the note's text.
function CoopPortraitCenter(Index: Integer; out Point: TPoint): Boolean;
function CoopPortraitNote: UnicodeString;

implementation

uses
  Classes, SysUtils, Math, aConst, CoopSession, CoopClockPanel, Globals, GlobalsV, GR_Main, GR_DX, GR_GraphBuf,
  Direct3D9, EC_Cache, EC_CacheGI, GI_Main, GI_Label, fPanelMain;

const
  RowName = 'CoopPortraits';
  FaceSize = 46;         // the picture of one portrait with its ring
  FaceStep = 50;
  FaceRadius = 19.0;
  RingRadius = 22.0;
  MarkRadius = 7.5;
  RowTop = 10;
  MapGap = 12;           // to the small map, over its frame
  MapWidth = 162;        // of the small map with its frame
  NotePad = 8;
  NoteWidth = 330;

type
  TPortraitRow = class(TObjectGI)
    Faces: TCoopFaces;
    Signature: UnicodeString;




    procedure Draw(ClipRect: TRect); override;
  end;

  TPicture = record
    Key: UnicodeString;
    Texture: IDirect3DTexture9;
  end;

  // The note's dark plate lies under its text.
  TPortraitPlate = class(TObjectGI)
    procedure Draw(ClipRect: TRect); override;
  end;

var
  Pictures: array of TPicture;
  RowLoop: TMessageLoopGI = nil;
  RowRect: TRect;
  RowCount: Integer = 0;
  NoteText: UnicodeString = '';

procedure FillPlate(const R: TRect; Color: Cardinal; Alpha: Integer; Clip: PRect);
var
  C: Cardinal;
  I: Integer;
begin
  if Direct3DDevice <> nil then
    Direct3DDevice.SetTexture(0, nil);
  for I := Low(DrawVertices) to High(DrawVertices) do
  begin
    DrawVertices[I].Z := 0;
    DrawVertices[I].RHW := 1;
  end;
  C := ColorWithAlpha(Color, Alpha);
  DrawColoredTriangle(R.Left, R.Top, C, R.Right, R.Top, C, R.Right, R.Bottom, C, True, Clip);
  DrawColoredTriangle(R.Left, R.Top, C, R.Right, R.Bottom, C, R.Left, R.Bottom, C, True, Clip);
end;

{ the pictures }

type
  TPixel = record
    R, G, B, A: Single;
  end;

// Lays a colour with coverage A over the pixel.
procedure Lay(var P: TPixel; R, G, B, A: Single);
begin
  A := EnsureRange(A, 0.0, 1.0);
  P.R := P.R * (1 - A) + R * A;
  P.G := P.G * (1 - A) + G * A;
  P.B := P.B * (1 - A) + B * A;
  P.A := P.A * (1 - A) + A;
end;

procedure RingColor(Ring: TCoopFaceRing; out R, G, B: Single);
const
  Colors: array[TCoopFaceRing] of Cardinal = ($6E7F88, $58C86A, $FFC22E, $3FA9D6, $9B7BE0, $FF6A3C);
begin
  R := (Colors[Ring] shr 16) and $FF;
  G := (Colors[Ring] shr 8) and $FF;
  B := Colors[Ring] and $FF;
end;

// The mark at the lower right: X, Y from its centre.
function MarkInk(Badge: TCoopFaceBadge; X, Y: Single): Boolean;
const
  Question: array[0..8] of Byte = ($3C, $66, $06, $0C, $18, $18, $00, $18, $18);
var
  Column, Row: Integer;
begin
  Result := False;
  if Badge = cfbPause then
    Result := (Abs(Y) <= 3.6) and (Abs(X) >= 0.9) and (Abs(X) <= 3.1)
  else if Badge = cfbNoOrder then
  begin
    Column := Floor(X + 4.0);
    Row := Floor(Y + 4.5);
    Result := (Column >= 0) and (Column <= 7) and (Row >= 0) and (Row <= High(Question))
        and (Question[Row] and ($80 shr Column) <> 0);
  end;
end;

function MakePicture(const Face: TCoopFace): IDirect3DTexture9;
const
  Sub = 3;                                 // samples of a pixel's side for the mark
var
  Source: TGraphBufGR;
  Control: TCacheControlEC;
  Image: TCGiEC;
  Pixels: array[0..FaceSize * FaceSize - 1] of Cardinal;
  X, Y, SX, SY, I, J, Ink, Hits: Integer;
  Scale, CX, CY, D, R, G, B, Grey, MX, MY: Single;
  SumR, SumG, SumB, Weight: Double;
  P: TPixel;
  Bits: PByte;
  Sample: PByte;
begin
  Source := TGraphBufGR.Create(False);
  try
    try
      Control := TCGiControlEC.Create;
      GlobalCache.ResetControl(Control);
      Control.SetCacheKey(Copy(Face.Picture, 4, MaxInt));
      Image := AcquireCachedGi(Control);
      try
        Image.Image.DecodeToGraphBuf(Source, False);
      finally
        Control.Release;
      end;
      Control.Free;
    except
      on E: Exception do;                  // no picture: an empty circle
    end;
    Bits := nil;
    if (Source.Width > 0) and (Source.Height > 0) and (Source.BytesPerPixel = 4) then
      Bits := Source.GetPixels;
    Scale := 1;
    if Bits <> nil then
      Scale := Min(Source.Width, Source.Height) / (2 * FaceRadius);
    CX := (FaceSize - 1) / 2;
    CY := CX;
    for Y := 0 to FaceSize - 1 do
      for X := 0 to FaceSize - 1 do
      begin
        D := Sqrt(Sqr(X - CX) + Sqr(Y - CY));
        FillChar(P, SizeOf(P), 0);
        // the ground under the face, and a dark rim round the ring
        Lay(P, 6, 22, 32, RingRadius + 1.0 - D);
        if (Bits <> nil) and (D < FaceRadius + 1) then
        begin
          SumR := 0; SumG := 0; SumB := 0; Weight := 0; Hits := 0;
          for J := Floor((Y - CY + FaceRadius - 0.5) * Scale) to Ceil((Y - CY + FaceRadius + 0.5) * Scale) do
            for I := Floor((X - CX - 0.5) * Scale + Source.Width / 2) to Ceil((X - CX + 0.5) * Scale + Source.Width / 2) do
            begin
              Inc(Hits);
              if (I < 0) or (J < 0) or (I >= Source.Width) or (J >= Source.Height) then
                Continue;
              Sample := Bits + J * Source.PitchBytes + I * 4;
              SumR := SumR + Sample[0] * Sample[3];
              SumG := SumG + Sample[1] * Sample[3];
              SumB := SumB + Sample[2] * Sample[3];
              Weight := Weight + Sample[3];
            end;
          if (Weight > 0) and (Hits > 0) then
          begin
            R := SumR / Weight; G := SumG / Weight; B := SumB / Weight;
            if Face.Ring = cfrFree then
            begin
              Grey := (R * 0.3 + G * 0.59 + B * 0.11) * 0.55;
              R := Grey; G := Grey; B := Grey;
            end;
            Lay(P, R, G, B, Min(1.0, FaceRadius + 0.5 - D) * Weight / (255 * Hits));
          end;
        end;
        RingColor(Face.Ring, R, G, B);
        Lay(P, R, G, B, Min(D - FaceRadius + 0.5, RingRadius + 0.5 - D));
        if Face.Badge <> cfbNone then
        begin
          MX := X - (FaceSize - MarkRadius - 1.5);
          MY := Y - (FaceSize - MarkRadius - 1.5);
          D := Sqrt(MX * MX + MY * MY);
          Lay(P, 6, 22, 32, MarkRadius + 0.8 - D);
          if Face.Badge = cfbPause then
            Lay(P, 255, 106, 60, MarkRadius - 0.4 - D)
          else
            Lay(P, 255, 226, 120, MarkRadius - 0.4 - D);
          Ink := 0;
          for SY := 0 to Sub - 1 do
            for SX := 0 to Sub - 1 do
              if MarkInk(Face.Badge, MX + (SX + 0.5) / Sub - 0.5, MY + (SY + 0.5) / Sub - 0.5) then
                Inc(Ink);
          Lay(P, 16, 24, 32, Ink / (Sub * Sub));
        end;
        // The laid colours are premultiplied by the coverage: back to plain ones for the texture.
        if P.A > 0.004 then
          Pixels[Y * FaceSize + X] := (Cardinal(Round(P.A * 255)) shl 24)
              or (Cardinal(EnsureRange(Round(P.R / P.A), 0, 255)) shl 16)
              or (Cardinal(EnsureRange(Round(P.G / P.A), 0, 255)) shl 8)
              or Cardinal(EnsureRange(Round(P.B / P.A), 0, 255))
        else
          Pixels[Y * FaceSize + X] := 0;
      end;
  finally
    Source.Free;
  end;
  Result := CreateTextureFromPixels(FaceSize, FaceSize, 21, @Pixels, FaceSize * 4, 1);   // A8R8G8B8, managed
end;

function PictureOf(const Face: TCoopFace): IDirect3DTexture9;
var
  Key: UnicodeString;
  I: Integer;
begin
  Key := Face.Picture + '|' + IntToStr(Ord(Face.Ring)) + '|' + IntToStr(Ord(Face.Badge));
  for I := 0 to High(Pictures) do
    if Pictures[I].Key = Key then
      Exit(Pictures[I].Texture);
  if Length(Pictures) >= 64 then
    Pictures := nil;
  SetLength(Pictures, Length(Pictures) + 1);
  Pictures[High(Pictures)].Key := Key;
  Pictures[High(Pictures)].Texture := MakePicture(Face);
  Result := Pictures[High(Pictures)].Texture;
end;

{ TPortraitRow }

procedure TPortraitRow.Draw(ClipRect: TRect);
var
  I: Integer;
begin
  inherited Draw(ClipRect);
  if not HardwareRenderingEnabled then
    Exit;
  for I := 0 to High(Faces) do
    DrawTexture(PictureOf(Faces[I]), HitTestBounds.Left + I * FaceStep, HitTestBounds.Top, 255, RgbWhite, @ClipRect,
        False, False);
end;

procedure TPortraitPlate.Draw(ClipRect: TRect);
begin
  if HardwareRenderingEnabled then
    FillPlate(HitTestBounds, $04161F, 205, @ClipRect);
  inherited Draw(ClipRect);
end;

{ the row }

function TopLoop: TMessageLoopGI;
begin
  Result := nil;
  if (MessageLoopStack <> nil) and (MessageLoopStack.Count > 0) then
    Result := TMessageLoopGI(MessageLoopStack[MessageLoopStack.Count - 1]);
end;

function LoopAlive(Loop: TMessageLoopGI): Boolean;
begin
  Result := (Loop <> nil) and (MessageLoopStack <> nil) and (MessageLoopStack.IndexOf(Pointer(Loop)) >= 0);
end;

function FindRow(Loop: TMessageLoopGI): TPortraitRow;
begin
  Result := nil;
  if (Loop <> nil) and (Loop.OverlayPanel <> nil) then
    Result := TPortraitRow(Loop.OverlayPanel.FindByNameRecursive(RowName));
end;

procedure Redraw(Loop: TMessageLoopGI; Control: TObjectGI);
begin
  Control.Invalidate;
  if Loop.ContinuousLoop then
    FullFrameRedrawRequested := True;
end;

function FindNote(Loop: TMessageLoopGI): TObjectGI;
begin
  Result := nil;
  if (Loop <> nil) and (Loop.OverlayPanel <> nil) then
    Result := Loop.OverlayPanel.FindByNameRecursive(RowName + 'Note');
end;

procedure RemoveNote(Loop: TMessageLoopGI);
var
  Plate: TObjectGI;
begin
  NoteText := '';
  Plate := FindNote(Loop);
  if Plate = nil then
    Exit;
  Redraw(Loop, Plate);
  Loop.OverlayPanel.FreeOwnedChild(Plate);
  if not Loop.ContinuousLoop then
    Loop.InvalidateViewport;
end;

procedure RemoveFrom(Loop: TMessageLoopGI);
var
  Row: TPortraitRow;
begin
  if not LoopAlive(Loop) then
    Exit;
  RemoveNote(Loop);
  Row := FindRow(Loop);
  if Row = nil then
    Exit;
  Redraw(Loop, Row);
  Loop.OverlayPanel.FreeOwnedChild(Row);
  if not Loop.ContinuousLoop then
    Loop.InvalidateViewport;
end;

// Where the row may be: the ranger's own screens with the main panel, and the wait over them.
function Shown(Loop: TMessageLoopGI): Boolean;
begin
  if (Loop = nil) or (Loop.RootUiObject = nil) or (Loop.OverlayPanel = nil) or (Loop.ExitCode <> 0) then
    Exit(False);
  Result := CoopIsOrderWait(Loop) or ((Loop is TMessageLoopGIWithMainPanel)
      and (CurrentScreenId in [screenStarMap, screenPlanet, screenPlanetNO, screenRuinsTalk, screenHangar,
          screenGovernment]));
end;

function SignatureOf(const Faces: TCoopFaces): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Faces) do
    Result := Result + Faces[I].Picture + '|' + IntToStr(Ord(Faces[I].Ring)) + '|' + IntToStr(Ord(Faces[I].Badge)) + '#';
end;

procedure ShowNote(Loop: TMessageLoopGI; const Face: TCoopFace; CenterX: Integer);
var
  Plate: TObjectGI;
  Back: TPortraitPlate;
  Text: TLabelGI;
  Title: TLabelGI;
  Head, Lines: TRect;
  Width, Height, Left: Integer;
  Full: UnicodeString;
begin
  Full := Face.Name + #13#10 + Face.Text;
  if (Full = NoteText) and (FindNote(Loop) <> nil) then
    Exit;
  RemoveNote(Loop);
  NoteText := Full;
  Head := MeasureLabelTextBounds(Face.Name, NormalBoldFontName);
  Lines := MeasureLabelLinesBounds(Face.Text, NormalFontName);
  // This font is drawn up to 13% wider than it measures (126 measured, 143 on the screen).
  Width := Min(NoteWidth, Max(Head.Right - Head.Left, Lines.Right - Lines.Left) * 7 div 6 + 2 * NotePad);
  Height := (Head.Bottom - Head.Top) + (Lines.Bottom - Lines.Top) + 2 * NotePad + 6;
  Left := EnsureRange(CenterX - Width div 2, 4, GameScreenWidth - Width - 6);
  Plate := TObjectGI.Create(Loop.OverlayPanel);
  Plate.SetName(RowName + 'Note');
  Plate.SetDepth(-1100);
  Plate.HitTestDisabled := True;
  Plate.SetPosition(Classes.Point(Left, RowRect.Bottom + 6));
  Plate.SetSize(Classes.Point(Width, Height));
  // Behind the labels: a parent's own picture may be drawn over its children (the star map's
  // continuous drawing), and the text was dimmed by the plate.
  Back := TPortraitPlate.Create(Plate);
  Back.HitTestDisabled := True;
  Back.SetDepth(20);
  Back.SetSize(Classes.Point(Width, Height));
  Title := TLabelGI.Create(Plate);
  Title.HitTestDisabled := True;
  Title.SetFontName(NormalBoldFontName);
  Title.SetTextColor(CurrentPixelFormat.PackRgbBytes(255, 226, 120));
  Title.SetTextAlignX(taxLeft);
  Title.SetTextAlignY(tayTop);
  Title.SetPosition(Classes.Point(NotePad, NotePad));
  Title.SetSize(Classes.Point(Width - NotePad, Head.Bottom - Head.Top + 4));
  Title.SetText(Face.Name);
  Text := TLabelGI.Create(Plate);
  Text.HitTestDisabled := True;
  Text.SetFontName(NormalFontName);
  Text.SetTextColor(CurrentPixelFormat.PackRgbBytes(220, 236, 244));
  Text.SetTextAlignX(taxLeft);
  Text.SetTextAlignY(tayTop);
  Text.SetPosition(Classes.Point(NotePad, NotePad + Head.Bottom - Head.Top + 5));
  Text.SetSize(Classes.Point(Width - NotePad, Lines.Bottom - Lines.Top + 6));
  Text.SetText(Face.Text);
  Plate.UpdateAbsolutePosition;
  Plate.UpdateSubtreeHitBounds;
  Redraw(Loop, Plate);
end;

// Where the star map's small map begins; a planet's and a station's screen have none, the row stays there.
function SmallMapLeft: Integer;
var
  Map: TObjectGI;
begin
  Result := GameScreenWidth - MapWidth;
  if (CurrentScreenId <> screenStarMap) or (StarMapScreen.RootUiObject = nil) then
    Exit;
  Map := StarMapScreen.RootUiObject.FindByNameRecursive('MapPanel');
  if (Map <> nil) and (Map.HitTestBounds.Left > GameScreenWidth div 2) then
    Result := Min(Result, Map.HitTestBounds.Left);
end;

procedure CoopPortraitsTick;
var
  Loop: TMessageLoopGI;
  Row: TPortraitRow;
  Faces: TCoopFaces;
  Signature: UnicodeString;
  Button: TRect;
  Mouse: TPoint;
  Hovered: Integer;
begin
  Loop := TopLoop;
  if not CoopClockRuns or not CoopChatAvailable or not CoopChatPanelAllowed then
  begin
    RemoveFrom(RowLoop);
    RowLoop := nil;
    RowCount := 0;
    Exit;
  end;
  if not Shown(Loop) or not CoopClockButton(Button) then
  begin
    // A small dialog is open over the row, or another screen without it.
    if RowLoop <> Loop then
      Exit;
    RemoveFrom(RowLoop);
    RowCount := 0;
    Exit;
  end;
  RowLoop := Loop;
  Faces := CoopFaces;
  RowCount := Length(Faces);
  if RowCount = 0 then
    Exit;
  RowRect.Right := SmallMapLeft - MapGap;
  RowRect.Bottom := RowTop + FaceSize;
  RowRect.Left := RowRect.Right - (RowCount - 1) * FaceStep - FaceSize;
  RowRect.Top := RowRect.Bottom - FaceSize;
  Row := FindRow(Loop);
  if Row = nil then
  begin
    Row := TPortraitRow.Create(Loop.OverlayPanel);
    Row.SetName(RowName);
    Row.SetDepth(-900);
    Row.HitTestDisabled := True;
  end;
  Signature := SignatureOf(Faces);
  if (Row.Signature <> Signature) or (Row.LocalPosition.X <> RowRect.Left) or (Row.LocalPosition.Y <> RowRect.Top) then
  begin
    Row.Signature := Signature;
    Row.Faces := Faces;
    Row.SetPosition(RowRect.TopLeft);
    Row.SetSize(Classes.Point(RowRect.Right - RowRect.Left, FaceSize));
    Row.UpdateAbsolutePosition;
    Row.UpdateSubtreeHitBounds;
    Redraw(Loop, Row);
  end;
  Mouse := Loop.GetCursorPoint;
  Hovered := -1;
  if PtInRect(RowRect, Mouse) and ((Mouse.X - RowRect.Left) mod FaceStep < FaceSize) then
    Hovered := (Mouse.X - RowRect.Left) div FaceStep;
  if (Hovered >= 0) and (Hovered < RowCount) then
    ShowNote(Loop, Faces[Hovered], RowRect.Left + Hovered * FaceStep + FaceSize div 2)
  else
    RemoveNote(Loop);
end;

function CoopPortraitsCover(Point: TPoint): Boolean;
begin
  Result := (RowCount > 0) and LoopAlive(RowLoop) and PtInRect(RowRect, Point);
end;

procedure CoopPortraitsLeave(Loop: TMessageLoopGI);
begin
  RemoveFrom(Loop);
end;

procedure CoopPortraitsRemoveAll;
var
  I: Integer;
begin
  if MessageLoopStack <> nil then
    for I := 0 to MessageLoopStack.Count - 1 do
      RemoveFrom(TMessageLoopGI(MessageLoopStack[I]));
  RowLoop := nil;
  RowCount := 0;
  Pictures := nil;
end;

function CoopPortraitCenter(Index: Integer; out Point: TPoint): Boolean;
begin
  Result := (Index >= 0) and (Index < RowCount) and LoopAlive(RowLoop) and (FindRow(RowLoop) <> nil);
  Point.X := RowRect.Left + Index * FaceStep + FaceSize div 2;
  Point.Y := RowRect.Top + FaceSize div 2;
end;

function CoopPortraitNote: UnicodeString;
begin
  Result := NoteText;
end;

end.
