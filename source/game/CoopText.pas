unit CoopText;

{$I GameOptions.inc}
{$codepage utf8}

// Interface texts of the co-op build. They are merged into LanguageDataConfig after
// Lang.dat and the mods, so LocalizedText('Coop.X') works like any text of the game.
// The format is the game's language data as text (SR_DUMP_LANG=<file> writes the loaded
// data this way). Every text needs both languages, in the original's style and terms:
// "рейнджер" / "ranger", "Конец хода" / "End Turn", <Player> for the active player's name.

interface

uses
  EC_BlockPar;

procedure MergeCoopTexts(Config: TBlockParEC; const Lang: WideString);

implementation

uses
  EC_Buf;

const
  CoopTextRus: WideString =
    'Coop ^{' + #13#10 +
    '    HotSeat ^{' + #13#10 +
    '        Turn=Ход рейнджера <Player>.' + #13#10 +
    '    }' + #13#10 +
    '}' + #13#10;

  CoopTextEng: WideString =
    'Coop ^{' + #13#10 +
    '    HotSeat ^{' + #13#10 +
    '        Turn=Ranger <Player>''s turn.' + #13#10 +
    '    }' + #13#10 +
    '}' + #13#10;

// Lang is the Lang parameter of install_<language>.txt: Rus or Eng. Other languages of
// the game get the English texts.
procedure MergeCoopTexts(Config: TBlockParEC; const Lang: WideString);
var
  Text: WideString;
  Buffer: TBufEC;
  Block: TBlockParEC;
  I: Integer;
begin
  if Lang = 'Rus' then
    Text := CoopTextRus
  else
    Text := CoopTextEng;
  Buffer := TBufEC.Create;
  Block := TBlockParEC.Create;
  try
    Buffer.AddWord($FEFF); // UTF-16 LE byte order mark: the parser reads wide text
    for I := 1 to Length(Text) do
      Buffer.AddWideChar(Text[I]);
    Buffer.SetPosition(0);
    Block.LoadFromTextBufferWithEncodingProbe(Buffer, False);
    Config.MergeFrom(Block);
    Block.Clear;
  finally
    Block.Free;
    Buffer.Free;
  end;
end;

end.
