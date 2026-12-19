unit CoopRules;

{$I GameOptions.inc}

// The game's settings of a lobby room (checklist p9-settings; DECISIONS.md 2026-12-19): the new
// game screen's difficulty (eight components) and its advanced adjustment (on or off, each option),
// and the rescue capsule's rules. The room carries each as a (key, value) pair like its turn timer
// and places (CoopSession RoomState); the administrator changes them in the room window, every
// guest sees them. A value is what the new game screen's control holds (its slider's position, the
// value of its chosen switch), so the window sets its controls from the room as they are; the
// server writes them into newgame.txt's form (WriteCoopRules) before it makes the campaign, as the
// screen's Ok does. The capsule's rules are kept in newgame.txt too (CoopCapsuleDays, CoopCapsuleFee,
// CoopCapsuleCall; the original ignores them), so the next room starts with the last ones.

interface

type
  TCoopRuleKind = (crkLevel, crkCustom, crkOption, crkCapsule);
  // How an option's control value becomes newgame.txt's CustomRules parameter.
  TCoopRuleForm = (crfRaw, crfMinusOne, crfFlag);

  TCoopRule = record
    Key: UnicodeString;       // the room's key
    Kind: TCoopRuleKind;
    Group: Integer;           // crkLevel: the component 0..7; crkOption: the screen's group 0..2
    Control: UnicodeString;   // crkOption: the option's control on the new game screen
    Param: UnicodeString;     // crkOption: its parameter in newgame.txt's CustomRules; crkCapsule: at its top
    Caption: UnicodeString;   // crkOption: its name, FormGameSet2.Extended.ParameterNames.<Caption>
    Form: TCoopRuleForm;
    Minimum, Maximum, Default: Integer;
  end;

const
  CoopRuleLevels = 0;         // level0..level7
  CoopRuleCustom = 8;         // rules: the advanced adjustment on (1) or off
  CoopRuleFirstOption = 9;
  CoopRuleLastOption = 46;
  CoopRuleCapsuleDays = 47;
  CoopRuleCapsuleFee = 48;
  CoopRuleCapsuleCall = 49;
  CoopRuleCount = 50;

type
  TCoopRuleValues = array[0..CoopRuleCount - 1] of Integer;

function CoopRule(Index: Integer): TCoopRule;
// The rule of a key, case ignored (the autotest's words are lower case); -1: no such key.
function CoopRuleIndex(const Key: UnicodeString): Integer;
function ValidCoopRuleValue(Index, Value: Integer): Boolean;
function DefaultCoopRules: TCoopRuleValues;
// The room's values from newgame.txt as loaded (NewGameSettingsConfig) and the capsule rules of
// this copy's next new galaxy (CoopNewCapsule*): a server's new campaign room starts with the
// creator's last new game (CoopServerLaunch copies its newgame.txt).
function ReadCoopRules: TCoopRuleValues;
// The difficulty and the advanced adjustment into NewGameSettingsConfig, as the new game screen's
// Ok writes them (not saved to the file).
procedure WriteCoopRules(const Values: TCoopRuleValues);
// The difficulty as the new game screen shows it (50% each component's easiest).
function CoopRulesDifficultyPercent(const Values: TCoopRuleValues): Integer;

implementation

uses
  SysUtils,
  EC_BlockPar,
  EC_Str,
  GI_Main,
  GR_Main,
  aConst,
  aPlayer;

type
  TOptionEntry = record
    Group: Integer;
    Control, Param, Caption: UnicodeString;
    Form: TCoopRuleForm;
    Maximum, Default: Integer;
  end;

const
  // The options in the new game screen's order (fGameSettings2.OnOpen and ApplyClicked).
  Options: array[CoopRuleFirstOption..CoopRuleLastOption] of TOptionEntry = (
    (Group: 0; Control: 'KlingStrength'; Param: 'KlingStrength'; Caption: 'KlingStrength'; Form: crfMinusOne; Maximum: 73; Default: 0),
    (Group: 0; Control: 'KlingAggro'; Param: 'KlingAggro'; Caption: 'KlingAggro'; Form: crfMinusOne; Maximum: 73; Default: 0),
    (Group: 0; Control: 'KlingSpawn'; Param: 'KlingSpawn'; Caption: 'KlingSpawn'; Form: crfMinusOne; Maximum: 73; Default: 0),
    (Group: 0; Control: 'PirateAggro'; Param: 'PirateAggro'; Caption: 'PirateAggro'; Form: crfMinusOne; Maximum: 73; Default: 0),
    (Group: 0; Control: 'CoalAggro'; Param: 'CoalAggro'; Caption: 'CoalAggro'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 0; Control: 'ExtraInventions'; Param: 'ExtraInventions'; Caption: 'ExtraInventions'; Form: crfRaw; Maximum: 255; Default: 0),
    (Group: 0; Control: 'ExtraRangers'; Param: 'ExtraRangers'; Caption: 'ExtraRangers'; Form: crfRaw; Maximum: 50; Default: 0),
    (Group: 0; Control: 'ZeroStartExp'; Param: 'ZeroStartExp'; Caption: 'ZeroStartExp'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 0; Control: 'KlingRacialWeapons'; Param: 'KlingRacialWeapons'; Caption: 'KlingRacialWeapons'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 0; Control: 'MaxRangeMissiles'; Param: 'MaxRangeMissiles'; Caption: 'MaxRangeMissiles'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 0; Control: 'HullGrowth'; Param: 'HullGrowth'; Caption: 'HullGrowth'; Form: crfRaw; Maximum: 2; Default: 0),
    (Group: 1; Control: 'AsteroidMod'; Param: 'AsteroidMod'; Caption: 'AsteroidMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 1; Control: 'SunDamageMod'; Param: 'SunDamageMod'; Caption: 'SunDamageMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 1; Control: 'AgPlanets'; Param: 'AgPlanets'; Caption: 'PlanetsAg'; Form: crfRaw; Maximum: 10; Default: 5),
    (Group: 1; Control: 'MiPlanets'; Param: 'MiPlanets'; Caption: 'PlanetsMi'; Form: crfRaw; Maximum: 10; Default: 5),
    (Group: 1; Control: 'InPlanets'; Param: 'InPlanets'; Caption: 'PlanetsIn'; Form: crfRaw; Maximum: 10; Default: 5),
    (Group: 1; Control: 'StartCenter'; Param: 'StartCenter'; Caption: 'StartCenter'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'RndType'; Param: 'RndChaotic'; Caption: 'Rnd'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'RuinsPosition'; Param: 'RuinsNearStars'; Caption: 'RuinsPosition'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'RuinsTargetting'; Param: 'RuinsTargettingFull'; Caption: 'RuinsTargetting'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'RuinsUseShop'; Param: 'RuinsUseShop'; Caption: 'RuinsUseShop'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'SpecialShipsInGame'; Param: 'SpecialShipsInGame'; Caption: 'SpecialShips'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'AkrinMod'; Param: 'AkrinMod'; Caption: 'AkrinMod'; Form: crfRaw; Maximum: 100; Default: 30),
    (Group: 2; Control: 'NodeDropMod'; Param: 'NodeDropMod'; Caption: 'NodeDropMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 2; Control: 'EqKnowledgeType'; Param: 'EqKnowledgeUnRestricted'; Caption: 'EqKnowledge'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'DropValueMod'; Param: 'DropValueMod'; Caption: 'DropValueMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 2; Control: 'ABDropValueMod'; Param: 'ABDropValueMod'; Caption: 'ABDropValueMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 2; Control: 'ABHitpointsMod'; Param: 'ABHitpointsMod'; Caption: 'ABHitpointsMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 2; Control: 'ABDamageMod'; Param: 'ABDamageMod'; Caption: 'ABDamageMod'; Form: crfRaw; Maximum: 24; Default: 8),
    (Group: 2; Control: 'ABattleRoyale'; Param: 'ABattleRoyale'; Caption: 'ABattleRoyale'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'ABChangeEq'; Param: 'ABChangeEq'; Caption: 'ABChangeEq'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'AITolerateJunk'; Param: 'AITolerateJunk'; Caption: 'AITolerateJunk'; Form: crfRaw; Maximum: 50; Default: 7),
    (Group: 2; Control: 'OldHyper'; Param: 'OldHyper'; Caption: 'OldHyper'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'PirateNodes'; Param: 'PirateNodes'; Caption: 'PirateNodes'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'AIUseShops'; Param: 'AIUseShops'; Caption: 'AIUseShops'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'DuplicateArts'; Param: 'DuplicateArts'; Caption: 'DuplicateArts'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'SpeedCalc'; Param: 'OldSpeedCalc'; Caption: 'SpeedCalc'; Form: crfFlag; Maximum: 1; Default: 1),
    (Group: 2; Control: 'MissileBonuses'; Param: 'OldMissileBonuses'; Caption: 'MissileBonuses'; Form: crfFlag; Maximum: 1; Default: 1)
  );

function CoopRule(Index: Integer): TCoopRule;
begin
  Result := Default(TCoopRule);
  Result.Form := crfRaw;
  case Index of
    CoopRuleLevels..CoopRuleLevels + 7:
      begin
        Result.Key := 'level' + IntToStr(Index - CoopRuleLevels);
        Result.Kind := crkLevel;
        Result.Group := Index - CoopRuleLevels;
        Result.Maximum := MaximumNewGameDifficulty;
        // The new game screen's default (fGameSettings2.OnOpen: DifficultyPreset 1).
        Result.Default := 1;
      end;
    CoopRuleCustom:
      begin
        Result.Key := 'rules';
        Result.Kind := crkCustom;
        Result.Maximum := 1;
      end;
    CoopRuleFirstOption..CoopRuleLastOption:
      begin
        Result.Key := 'rule.' + Options[Index].Control;
        Result.Kind := crkOption;
        Result.Group := Options[Index].Group;
        Result.Control := Options[Index].Control;
        Result.Param := Options[Index].Param;
        Result.Caption := Options[Index].Caption;
        Result.Form := Options[Index].Form;
        Result.Maximum := Options[Index].Maximum;
        Result.Default := Options[Index].Default;
      end;
    CoopRuleCapsuleDays:
      begin
        Result.Key := 'capsuledays';
        Result.Param := 'CoopCapsuleDays';
        Result.Kind := crkCapsule;
        Result.Minimum := CoopCapsuleMinDays;
        Result.Maximum := CoopCapsuleMaxDays;
        Result.Default := CoopCapsuleRescueDays;
      end;
    CoopRuleCapsuleFee:
      begin
        Result.Key := 'capsulefee';
        Result.Param := 'CoopCapsuleFee';
        Result.Kind := crkCapsule;
        Result.Maximum := CoopCapsuleMaxFeePercent;
        Result.Default := CoopCapsuleRescueFeePercent;
      end;
    CoopRuleCapsuleCall:
      begin
        Result.Key := 'capsulecall';
        Result.Param := 'CoopCapsuleCall';
        Result.Kind := crkCapsule;
        Result.Minimum := CoopCapsuleMinCallFactor;
        Result.Maximum := CoopCapsuleMaxCallFactor;
        Result.Default := CoopCapsuleCallFeeFactor;
      end;
  end;
end;

function CoopRuleIndex(const Key: UnicodeString): Integer;
var
  I: Integer;
begin
  for I := 0 to CoopRuleCount - 1 do
    if SameText(CoopRule(I).Key, Key) then
      Exit(I);
  Result := -1;
end;

function ValidCoopRuleValue(Index, Value: Integer): Boolean;
var
  Rule: TCoopRule;
begin
  if (Index < 0) or (Index >= CoopRuleCount) then
    Exit(False);
  Rule := CoopRule(Index);
  Result := (Value >= Rule.Minimum) and (Value <= Rule.Maximum);
end;

function DefaultCoopRules: TCoopRuleValues;
var
  I: Integer;
begin
  for I := 0 to CoopRuleCount - 1 do
    Result[I] := CoopRule(I).Default;
end;

function ReadCoopRules: TCoopRuleValues;
var
  I, Value: Integer;
  Rule: TCoopRule;
  Text: WideString;
  Block: TBlockParEC;
begin
  Result := DefaultCoopRules;
  Block := nil;
  if NewGameSettingsConfig.CountBlocks('CustomRules') <> 0 then
    Block := NewGameSettingsConfig.GetBlockByPath('CustomRules');
  for I := 0 to CoopRuleCount - 1 do
  begin
    Rule := CoopRule(I);
    Text := '';
    case Rule.Kind of
      crkLevel:
        if NewGameSettingsConfig.CountParamsByPath('Level' + IntToStr(Rule.Group)) > 0 then
          Text := NewGameSettingsConfig.GetParamByPathOrMarker('Level' + IntToStr(Rule.Group));
      crkCustom:
        if NewGameSettingsConfig.CountParamsByPath('UseCustomRules') > 0 then
          Text := NewGameSettingsConfig.GetParamByPathOrMarker('UseCustomRules');
      crkOption:
        if (Block <> nil) and (Block.CountParamsByPath(Rule.Param) <> 0) then
          Text := Block.GetParamByPath(Rule.Param);
      crkCapsule:
        begin
          Text := IntToStr(Rule.Default);
          case I of
            CoopRuleCapsuleDays: Text := IntToStr(CoopNewCapsuleDays);
            CoopRuleCapsuleFee: Text := IntToStr(CoopNewCapsuleFeePercent);
            CoopRuleCapsuleCall: Text := IntToStr(CoopNewCapsuleCallFactor);
          end;
          if NewGameSettingsConfig.CountParamsByPath(Rule.Param) > 0 then
            Text := NewGameSettingsConfig.GetParamByPathOrMarker(Rule.Param);
        end;
    end;
    if Text = '' then
      Continue;
    case Rule.Kind of
      crkCustom:
        Value := Ord(ParseEnabledNameGI(Text));
      crkOption:
        case Rule.Form of
          crfFlag:
            // The screen's switch: 0 the option on, 1 off.
            Value := Ord(not ParseEnabledNameGI(Text));
          crfMinusOne:
            Value := StrToIntDef(Text, -1) + 1;
        else
          Value := StrToIntDef(Text, Rule.Default);
        end;
    else
      Value := StrToIntDef(Text, Rule.Default);
    end;
    if ValidCoopRuleValue(I, Value) then
      Result[I] := Value;
  end;
end;

procedure WriteCoopRules(const Values: TCoopRuleValues);
var
  I: Integer;
  Rule: TCoopRule;
  Block: TBlockParEC;
begin
  for I := CoopRuleLevels to CoopRuleLevels + 7 do
    NewGameSettingsConfig.SetOrAddParam('Level' + IntToStr(I - CoopRuleLevels), IntToStr(Values[I]));
  NewGameSettingsConfig.SetOrAddParam('UseCustomRules', BoolToWideString(Values[CoopRuleCustom] <> 0));
  if NewGameSettingsConfig.CountBlocks('CustomRules') = 0 then
    NewGameSettingsConfig.AddBlockByPath('CustomRules');
  Block := NewGameSettingsConfig.GetBlockByPath('CustomRules');
  for I := CoopRuleFirstOption to CoopRuleLastOption do
  begin
    Rule := CoopRule(I);
    case Rule.Form of
      crfFlag:
        Block.SetOrAddParam(Rule.Param, BoolToWideString(Values[I] = 0));
      crfMinusOne:
        Block.SetOrAddParam(Rule.Param, IntToStr(Values[I] - 1));
    else
      Block.SetOrAddParam(Rule.Param, IntToStr(Values[I]));
    end;
  end;
  for I := CoopRuleCapsuleDays to CoopRuleCapsuleCall do
    NewGameSettingsConfig.SetOrAddParam(CoopRule(I).Param, IntToStr(Values[I]));
end;

function CoopRulesDifficultyPercent(const Values: TCoopRuleValues): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := CoopRuleLevels to CoopRuleLevels + 7 do
    Inc(Result, 50 + Values[I] * 50);
  Result := Result div 8;
end;

end.
