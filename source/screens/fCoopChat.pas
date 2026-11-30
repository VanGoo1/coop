unit fCoopChat;

{$I GameOptions.inc}

// Co-op chat window (checklist p4-chat). TAB opens it over the game screen or the dialog that
// waits for the other rangers' orders (CoopSession.ChatKey); it shows the last lines of the
// chat and sends the typed line with ENTER. ESC or the cancel button closes it. The network
// goes on while it is open: new lines appear in it at once.

interface

uses GI_MessageLoop;

var
  CoopChatOpen: Boolean = False;

procedure ShowCoopChat(Parent: TMessageLoopGI);

implementation

uses
  Classes, SysUtils, Types, aConst, CoopSession, GameInput, Globals, GlobalsV, GR_Main, GI_Main,
  GI_Window, GI_GraphButton, GI_Label, GI_Edit;

const
  HistoryLines = 10;

type
  TCoopChat = class(TMessageLoopGI)
    History: TLabelGI;
    Input: TEditGI;
    ShownCount: Integer;
    procedure OnOpen; override;
    procedure ProcessCallbackTimers; override;
    procedure SendClicked(Sender: TObjectGI);
    procedure CloseClicked(Sender: TObjectGI);
    procedure KeyDown(Sender: TObjectGI; Key: Cardinal);
    procedure RefreshHistory;
  end;

procedure TCoopChat.OnOpen;
var
  Window: TWindowGI;
  Size: TPoint;
  Title: TLabelGI;

  function Icon(const Name, Art: WideString; X: Integer; Click: TObjectNotifyEventGI): TGraphButtonGI;
  var
    Path: WideString;
  begin
    Result := TGraphButtonGI.Create(ContentPanel);
    Result.SetName(Name);
    Path := 'GI,Bm.FormMessageBox.' + GiResourceSuffix + Art;
    Result.SetImageNormalPath(Path + 'N');
    Result.SetImageNormalActivePath(Path + 'A');
    Result.SetImageDownPath(Path + 'D');
    Result.SetSize(Result.GetMaxStateImageSize);
    Result.SetPosition(Classes.Point(X, Size.Y - 50));
    Result.HitKind := gbhRect;
    Result.UpOnlyDown := True;
    Result.ClickSound := 'Sound.ButtonClick';
    Result.UpdateStateImagePlacement;
    Result.UpdateStateVisuals;
    Result.UpCallback := Click;
  end;

begin
  ContentPanel.KeyDownCallback := KeyDown;
  Window := TWindowGI.Create(ContentPanel);
  Window.SetDepth(1);
  Window.SetConfigPath('Style.Window.' + GiResourceSuffix + 'MessageBox');
  Window.SetSize(Classes.Point(560, 380));
  Window.UpdateAutoGeometry;
  Size := Window.ClientSize;
  ViewportRect := Bounds((GameScreenWidth - Size.X) div 2, (GameScreenHeight - Size.Y) div 2, Size.X, Size.Y);
  ContentPanel.SetPosition(ViewportRect.TopLeft);
  ContentPanel.SetSize(Size);

  Title := TLabelGI.Create(ContentPanel);
  Title.SetFontName(SmoothBigFontName);
  Title.SetPosition(Classes.Point(34, 25));
  Title.SetSize(Classes.Point(Size.X - 68, 32));
  Title.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
  Title.SetText(LocalizedText('Coop.Chat'));

  History := TLabelGI.Create(ContentPanel);
  History.SetName('ChatHistory');
  History.SetFontName(NormalFontName);
  History.SetPosition(Classes.Point(34, 60));
  History.SetSize(Classes.Point(Size.X - 68, Size.Y - 60 - 98));
  History.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
  History.SetWordWrapEnabled(True);
  History.SetTextAlignX(taxLeft);
  History.SetTextAlignY(tayBottom);

  Input := TEditGI.Create(ContentPanel);
  Input.SetName('ChatInput');
  Input.SetPosition(Classes.Point(34, Size.Y - 88));
  Input.SetSize(Classes.Point(Size.X - 68, 24));
  Input.SetFontName(NormalFontName);
  Input.SetBorderEnabled(True);
  Input.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
  Input.MaxLength := CoopChatMaxLength;
  Input.ClearFocusOnEnter := False;
  Input.SetText('');

  Icon('ChatSend', 'Ok', Size.X div 2 - 54, SendClicked);
  Icon('ChatClose', 'Cancel', Size.X div 2 + 6, CloseClicked);
  ShownCount := -1;
  RefreshHistory;
  ContentPanel.UpdateAbsolutePosition;
  ContentPanel.UpdateSubtreeHitBounds;
  SetFocusedControl(Input);
end;

procedure TCoopChat.RefreshHistory;
var
  I, First: Integer;
  Text: UnicodeString;
begin
  if ShownCount = CoopChatCount then
    Exit;
  ShownCount := CoopChatCount;
  Text := '';
  First := ShownCount - HistoryLines;
  if First < 0 then
    First := 0;
  for I := First to ShownCount - 1 do
  begin
    if Text <> '' then
      Text := Text + #13#10;
    Text := Text + CoopChatLine(I);
  end;
  if Text = '' then
    Text := LocalizedText('Coop.ChatEmpty');
  History.SetText(Text);
  ContentPanel.Invalidate;
end;

procedure TCoopChat.ProcessCallbackTimers;
begin
  inherited ProcessCallbackTimers;
  if ExitCode <> 0 then
    Exit;
  if not CoopChatAvailable then
  begin
    RequestClose(2);
    Exit;
  end;
  RefreshHistory;
end;

procedure TCoopChat.SendClicked(Sender: TObjectGI);
begin
  if Trim(Input.Text) = '' then
  begin
    RequestClose(1);
    Exit;
  end;
  CoopSendChat(Input.Text);
  Input.SetText('');
end;

procedure TCoopChat.CloseClicked(Sender: TObjectGI);
begin
  RequestClose(2);
end;

procedure TCoopChat.KeyDown(Sender: TObjectGI; Key: Cardinal);
begin
  if Key = VK_ESCAPE then
    CloseClicked(nil)
  else if Key = VK_RETURN then
    SendClicked(nil);
end;

procedure ShowCoopChat(Parent: TMessageLoopGI);
var
  Dialog: TCoopChat;
  Cursor: TCursorStateGI;
begin
  if CoopChatOpen then
    Exit;
  CoopChatOpen := True;
  try
    if Parent.ContinuousLoop then
      Parent.Present;
    Parent.RootUiObject.OnModalSuspend;
    Parent.CaptureCursorState(@Cursor);
    Parent.SetCursorActive(False);
    Parent.DrawQueuedUpdateRects;
    Dialog := TCoopChat.Create;
    Parent.ChildLoop := Dialog;
    try
      Dialog.ParentLoop := Parent;
      Dialog.InitializeDefaults;
      Dialog.Run;
    finally
      Parent.ChildLoop := nil;
      Dialog.Free;
      Parent.InvalidateViewport;
      Parent.RestoreCursorState(@Cursor);
      Parent.UpdateCursorPosition;
      Parent.RootUiObject.OnModalResume;
    end;
  finally
    CoopChatOpen := False;
  end;
end;

end.
