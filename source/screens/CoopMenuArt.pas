unit CoopMenuArt;

{$I GameOptions.inc}

// Pictures for the co-op windows, put together from the game's own when they open.
//
// The main menu's entries are pictures with their words drawn in, and the game has no font for
// them. The LAN game entry is put together from the game's own: the plate of "New game" with its
// words taken off, and letters cut out of the entries that have them. Nothing is added to the
// game's data, and the package carries no picture of it.

interface

uses
  GI_GraphButton, GI_Image, GI_MessageLoop, GR_GraphBuf;

// Gives Button the pictures of a menu entry (at rest, under the mouse, pressed). False, with the
// button unchanged: the menu's pictures are not the ones known here (a mod's, another language).
function MakeCoopMenuPictures(Menu: TMessageLoopGI; Button: TGraphButtonGI): Boolean;

// p11-lobby: the save list's frame (973x655) for the LAN game window: without the list's scroll
// strip, the word AUTOSAVE and the middle one of its three button sockets.
function MakeLobbyFrame: TGraphBufGR;

// A card to choose from (440x45): a save's row without the places for its captain, day and money.
type
  TCardState = (csRest, csLit, csChosen);

function MakeLobbyCard(State: TCardState): TGraphBufGR;

// Image (its path 'GraphBuf') shows Picture and owns it.
procedure TakePicture(Image: TImageGI; Picture: TGraphBufGR);

implementation

uses
  Classes, Math, Types, GameDiagnostics, GI_GI;

const
  EntryWidth = 316;
  EntryHeight = 45;
  // The words with their black outline; the rows above, under the frame's line, are bare plate.
  WordsTop = 10;
  WordsBottom = 34;
  PlateTop = 3;
  // The plain part of a letter's face at rest, about (216, 212, 180).
  PlainFace = 610;
  // Above it (the sum of a pixel's three colours) is a letter's face, not its outline or the plate.
  FaceBrightness = 330;
  // The pressed picture is the one under the mouse with its words moved.
  PressedShift: TPoint = (X: 2; Y: 1);

type
  // Letters of an entry that stay together: their faces are in columns First..Last.
  TLetters = record
    Entry: WideString;
    First, Last: Integer;
    Down: Integer;       // moved by that many rows, to stand in line with the others
    Gap: Integer;        // free columns before them
  end;

const
  // СЕТЕВАЯ ИГРА: С from ДОСТИЖЕНИЯ, both Е from РЕКОРДЫ, Т from НАСТРОЙКИ, the rest from НОВАЯ ИГРА.
  RussianLetters: array[0..5] of TLetters = (
    (Entry: 'Achievements'; First: 87; Last: 103; Down: 1; Gap: 0),
    (Entry: 'Score'; First: 100; Last: 116; Down: 0; Gap: 3),
    (Entry: 'Settings'; First: 127; Last: 146; Down: 0; Gap: 3),
    (Entry: 'Score'; First: 100; Last: 116; Down: 0; Gap: 3),
    (Entry: 'New'; First: 91; Last: 159; Down: 0; Gap: 3),
    (Entry: 'New'; First: 183; Last: 269; Down: 0; Gap: 19));
  // LAN GAME, from LOAD and NEW GAME.
  EnglishLetters: array[0..3] of TLetters = (
    (Entry: 'Load'; First: 107; Last: 124; Down: 0; Gap: 0),
    (Entry: 'Load'; First: 152; Last: 174; Down: 0; Gap: 3),
    (Entry: 'New'; First: 59; Last: 81; Down: 0; Gap: 4),
    (Entry: 'New'; First: 152; Last: 248; Down: 0; Gap: 19));

function PixelAt(Picture: TGraphBufGR; X, Y: Integer): PColorBGRA;
begin
  Result := PColorBGRA(PAnsiChar(Picture.GetPixels) + Y * Picture.PitchBytes + X * SizeOf(TColorBGRA));
end;

function Brightness(Pixel: PColorBGRA): Integer;
begin
  Result := Pixel.R + Pixel.G + Pixel.B;
end;

// The entry's picture for a state, decoded; nil if it is not of the known kind.
function EntryPicture(Menu: TMessageLoopGI; const Entry: WideString; Lit: Boolean): TGraphBufGR;
var
  Source: TGraphButtonGI;
  Image: TImageGI;
begin
  Result := nil;
  Source := Menu.GetByName(Entry) as TGraphButtonGI;
  if Lit then
    Image := Source.ImageNormalActive
  else
    Image := Source.ImageNormal;
  if (Image = nil) or (Image.GiImageControl = nil) or (Image.GetContentSize.X <> EntryWidth)
      or (Image.GetContentSize.Y <> EntryHeight) then
    Exit;
  Result := TGraphBufGR.Create(False);
  LoadGiByPathIntoGraphBuf(Copy(Image.GetImagePath, Length('GI,') + 1, MaxInt), Result);
end;

// Whether the letters' faces end where they should: bare columns around them, faces inside.
function LettersFit(Picture: TGraphBufGR; const Letters: TLetters): Boolean;

  function HasFace(X: Integer): Boolean;
  var
    Y: Integer;
  begin
    for Y := WordsTop to WordsBottom do
      if Brightness(PixelAt(Picture, X, Y)) > FaceBrightness then
        Exit(True);
    Result := False;
  end;

begin
  Result := not HasFace(Letters.First - 2) and HasFace(Letters.First + 1)
      and HasFace(Letters.Last - 1) and not HasFace(Letters.Last + 2);
end;

// A letter's pixel at rest, as it is under the mouse. There a word goes from orange at its ends to
// yellow a little after its middle, whatever letters it has, so the colour comes from Place, 0..1
// along the word, and the pixel gives only its light: to black in the shade, to white on an edge.
procedure LightUp(Pixel: PColorBGRA; Place: Single);
const
  Orange: array[0..2] of Single = (216, 136, 0);
  Yellow: array[0..2] of Single = (248, 200, 8);
  Brightest = 0.6;

  function Mixed(Channel: Integer; Amount, Light: Single): Byte;
  var
    Colour: Single;
  begin
    Colour := Orange[Channel] + (Yellow[Channel] - Orange[Channel]) * Amount;
    if Light <= 1 then
      Result := Round(Colour * Light)
    else
      Result := Round(Colour + (255 - Colour) * Min(1, (Light - 1) / (3 * 255 / PlainFace - 1)));
  end;

var
  Amount, Light: Single;
begin
  if Place < Brightest then
    Amount := Place / Brightest
  else
    Amount := (1 - Place) / (1 - Brightest);
  Amount := Max(0, Min(1, Amount));
  Light := Brightness(Pixel) / PlainFace;
  Pixel.R := Mixed(0, Amount, Light);
  Pixel.G := Mixed(1, Amount, Light);
  Pixel.B := Mixed(2, Amount, Light);
end;

// Letters with their outline onto the entry, X their first column there. A letter's pixels are more
// opaque than the plate; where two outlines meet, the more opaque pixel, then the brighter one, stays.
procedure DrawLetters(Target, Source: TGraphBufGR; const Letters: TLetters; X, WordLeft: Integer; Lit: Boolean; Shift: TPoint);
var
  Left: Integer;
  Column, Row: Integer;
  Under: PColorBGRA;
  Pixel: TColorBGRA;
begin
  for Column := Letters.First - 2 to Letters.Last + 2 do
    for Row := WordsTop to WordsBottom do
    begin
      Pixel := PixelAt(Source, Column, Row)^;
      if Pixel.A <= PixelAt(Source, Column, PlateTop + 4).A + 16 then
        Continue;
      Left := X + Column - Letters.First;
      if Lit then
        LightUp(@Pixel, (Left - WordLeft) / (EntryWidth - 2 * WordLeft));
      Under := PixelAt(Target, Left + Shift.X, Row + Letters.Down + Shift.Y);
      if (Pixel.A > Under.A) or ((Pixel.A = Under.A) and (Brightness(@Pixel) > Brightness(Under))) then
        Under^ := Pixel;
    end;
end;

function ComposePicture(Menu: TMessageLoopGI; const Word: array of TLetters; Lit: Boolean; Shift: TPoint): TGraphBufGR;
var
  Source: TGraphBufGR;
  Letters: TLetters;
  X, WordLeft, Column, Row: Integer;
begin
  Result := EntryPicture(Menu, 'New', Lit);
  if Result = nil then
    Exit;
  for Row := WordsTop to WordsBottom do
    for Column := 0 to EntryWidth - 1 do
      PixelAt(Result, Column, Row)^ := PixelAt(Result, Column, PlateTop + (Row - WordsTop) mod (WordsTop - PlateTop))^;
  X := EntryWidth;
  for Letters in Word do
    Dec(X, Letters.Gap + Letters.Last - Letters.First + 1);
  X := X div 2;
  WordLeft := X;
  for Letters in Word do
  begin
    Source := EntryPicture(Menu, Letters.Entry, False);
    if (Source = nil) or not LettersFit(Source, Letters) then
    begin
      Source.Free;
      Result.Free;
      Exit(nil);
    end;
    Inc(X, Letters.Gap);
    DrawLetters(Result, Source, Letters, X, WordLeft, Lit, Shift);
    Inc(X, Letters.Last - Letters.First + 1);
    Source.Free;
  end;
end;

function MakeLobbyFrame: TGraphBufGR;
const
  StripLeft = 572;
  StripRight = 594;
  SocketTop = 553;
  SocketBottom = 588;
var
  X, Y: Integer;
  Pixel, Above, Below: PColorBGRA;
  Strip, Screen: TColorBGRA;
begin
  Result := TGraphBufGR.Create(False);
  LoadGiByPathIntoGraphBuf('Bm.FormSave2.2Bg', Result);
  if (Result.Width <> 973) or (Result.Height <> 655) then
    Exit;
  // The strip is the screens' own surface, darker, with two arrows; the screens' edge stays.
  for Y := 47 to 606 do
    for X := StripLeft to StripRight do
    begin
      if ((Y >= 70) and (Y <= 95)) or ((Y >= 477) and (Y <= 502)) then
        Strip := PixelAt(Result, X, 110)^
      else
        Strip := PixelAt(Result, X, Y)^;
      if Strip.R < 40 then
        Continue;
      Screen := PixelAt(Result, StripLeft - 1, Y)^;
      Pixel := PixelAt(Result, X, Y);
      Pixel.R := Min(Screen.R, Strip.R * 7 div 5);
      Pixel.G := Min(Screen.G, Strip.G * 5 div 4);
      Pixel.B := Min(Screen.B, Strip.B * 6 div 5);
    end;
  for Y := 599 to 608 do
    for X := 91 to 292 do
      PixelAt(Result, X, Y)^ := PixelAt(Result, 300 + (X - 91) mod 10, Y)^;
  for X := 632 to 755 do
  begin
    Above := PixelAt(Result, X, SocketTop);
    Below := PixelAt(Result, X, SocketBottom);
    for Y := SocketTop + 1 to SocketBottom - 1 do
    begin
      Pixel := PixelAt(Result, X, Y);
      Pixel.R := Above.R + (Below.R - Above.R) * (Y - SocketTop) div (SocketBottom - SocketTop);
      Pixel.G := Above.G + (Below.G - Above.G) * (Y - SocketTop) div (SocketBottom - SocketTop);
      Pixel.B := Above.B + (Below.B - Above.B) * (Y - SocketTop) div (SocketBottom - SocketTop);
    end;
  end;
end;

function MakeLobbyCard(State: TCardState): TGraphBufGR;
const
  Top = 36;       // rows of the row's picture above its places, and under them
  Bottom = 52;
  EdgeWidth = 6;
var
  Source: TGraphBufGR;
  Path: WideString;
  X, Y: Integer;
  Pixel: PColorBGRA;
begin
  Path := 'Bm.FormSave2.2SlotN';
  if State = csChosen then
    Path := 'Bm.FormSave2.2SlotD';
  Source := TGraphBufGR.Create(False);
  LoadGiByPathIntoGraphBuf(Path, Source);
  if (Source.Width < 2 * EdgeWidth) or (Source.Height <= Bottom) then
    Exit(Source);
  Result := TGraphBufGR.Create(False);
  Result.AllocateRgbaTight(Source.Width, Top + Source.Height - Bottom);
  Result.CopyRect32(Classes.Point(0, 0), Source, Rect(0, 0, Source.Width, Top));
  Result.CopyRect32(Classes.Point(0, Top), Source, Rect(0, Bottom, Source.Width, Source.Height));
  Source.Free;
  for Y := 0 to Result.Height - 1 do
  begin
    // The row begins at its emblem; the card has the right edge on both sides.
    for X := 0 to EdgeWidth - 1 do
      PixelAt(Result, X, Y)^ := PixelAt(Result, Result.Width - 1 - X, Y)^;
    if State = csLit then
      for X := 0 to Result.Width - 1 do
      begin
        Pixel := PixelAt(Result, X, Y);
        Pixel.R := Min(255, Pixel.R + 26);
        Pixel.G := Min(255, Pixel.G + 26);
        Pixel.B := Min(255, Pixel.B + 26);
      end;
  end;
end;

procedure TakePicture(Image: TImageGI; Picture: TGraphBufGR);
begin
  Image.GraphBufControl.GraphBuf.Free;
  Image.GraphBufControl.GraphBuf := Picture;
  Image.GraphBufControl.SourceHasPerPixelAlpha := True;
  Image.SetSize(Image.GetContentSize);
end;

function MakeCoopMenuPictures(Menu: TMessageLoopGI; Button: TGraphButtonGI): Boolean;
var
  Rest, Lit, Pressed: TGraphBufGR;

  procedure Compose(const Word: array of TLetters);
  begin
    Rest := ComposePicture(Menu, Word, False, Classes.Point(0, 0));
    if Rest <> nil then
      Lit := ComposePicture(Menu, Word, True, Classes.Point(0, 0));
    if Lit <> nil then
      Pressed := ComposePicture(Menu, Word, True, PressedShift);
  end;

begin
  Rest := nil;
  Lit := nil;
  Pressed := nil;
  Compose(RussianLetters);
  if Pressed = nil then
  begin
    Rest.Free;
    Lit.Free;
    Rest := nil;
    Lit := nil;
    Compose(EnglishLetters);
  end;
  Result := Pressed <> nil;
  if not Result then
  begin
    Rest.Free;
    Lit.Free;
    LogGameMessage(gllInfo, 'coop', 'The menu has other pictures; the LAN game entry is plain text');
    Exit;
  end;
  Button.SetImageNormalPath('GraphBuf');
  TakePicture(Button.ImageNormal, Rest);
  Button.SetImageNormalActivePath('GraphBuf');
  TakePicture(Button.ImageNormalActive, Lit);
  Button.SetImageDownPath('GraphBuf');
  TakePicture(Button.ImageDown, Pressed);
end;

end.
