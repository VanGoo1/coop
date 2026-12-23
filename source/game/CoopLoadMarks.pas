unit CoopLoadMarks;

{$I GameOptions.inc}

// Co-op (checklist p12-seamless): how long each part of a day's loading takes (--coop-measure-load). Does
// nothing otherwise.

interface

var
  CoopMeasureLoad: Boolean = False;

// What was done since the last mark is called Name.
procedure CoopLoadMark(const Name: string);
// The marks since the last call, as text, and forgets them.
function CoopTakeLoadMarks: string;

implementation

uses
  SysUtils, GameSystem;

var
  LastMark: Double = 0;
  Marks: string = '';

procedure CoopLoadMark(const Name: string);
var
  Now: Double;
begin
  if not CoopMeasureLoad then
    Exit;
  Now := GamePreciseMs;
  if (Name <> '') and (Now - LastMark >= 0.5) then
    Marks := Marks + Format(' %s=%.1f', [Name, Now - LastMark]);
  LastMark := GamePreciseMs;
end;

function CoopTakeLoadMarks: string;
begin
  Result := Trim(Marks);
  Marks := '';
end;

end.
