unit CoopFilms;

{$I GameOptions.inc}

// Co-op network films (checklist p4-film, part of p3-msgs): the film of a human's star on
// the last day, as the host recorded it, travels to that human's client, which plays it on
// its star map before the orders of the new day, like a hot-seat replay (CoopHotSeat).
//
// The host has the film in one of two places: its own star's day went into PrimaryFilm,
// which the host's star map has played and swapped into SecondaryFilm by the time the host
// is back in its orders (when snapshots go out); every other human's star ran as a deferred
// star into its own TStar.CoopTurnFilm (TGalaxy.RunDeferredHumanStars).
//
// A film holds references to scene objects. A loaded one has none (TEFilm.LoadFromBuffer);
// the client binds each film object to the scene object of the same game object in its own
// copy of the star (kind, id and graphic key as the recording wrote them, TEFilm.AddObject),
// so a ship is not drawn twice, and makes the others (effects, shots, ships that died or left
// that day) as the film history screen does (TfFilm.CreateFilmSceneObjects).

interface

uses
  EC_Struct,
  aEFilm,
  aGalaxy,
  aPlayer;

// Host: the film of the last day that Human's client is to watch; nil if there is none (the
// ship was not in normal space, or nobody recorded its star). Departure: the film shows the
// ship leaving the star it jumped from.
function FindHumanDayFilm(Human: TPlayer; out Departure: Boolean): TEFilm;

// The star a ranger in hyperspace left (its departure's film was made there): TransitOriginStar,
// or for Keller's black hole (type 4, from a star to the same star, so no TShip.TransferToStar
// on the way in) its own star.
function DepartureStar(Human: TPlayer): TStar;

// Where a ranger flying through hyperspace comes out of it in the star it flies to (TShip's arrival).
function ArrivalPoint(Human: TPlayer): TPointF;

// Client: gives every object of Film a scene object, from Star's own where one matches.
// Returns how many were matched; Unmatched lists the kinds of the game objects (id <> 0) that
// were not, with their counts.
function BindFilmToStar(Film: TEFilm; Star: TStar; out Unmatched: WideString): Integer;

implementation

uses
  Classes,
  SysUtils,
  Globals,
  GlobalsV,
  SE_Process,
  SE_Space,
  aMyFunction,
  aAsteroid,
  aItem,
  aMissile,
  aPlanet,
  aShip;

function FilmOfStar(Film: TEFilm; Star: TStar): Boolean;
begin
  Result := (Film <> nil) and (Star <> nil) and (Film.Turn + 1 = Galaxy.CurrentTurn)
      and (Film.CommandCount > 0) and (Film.StarGenerationSeed = Star.GenerationSeed)
      and (Film.SystemProcessName = WideString(Star.SystemProcessName));
end;

function DepartureStar(Human: TPlayer): TStar;
begin
  Result := Human.TransitOriginStar;
  if (Human.Order = soJumpHole) and (Human.OrderTarget is THole)
      and (THole(Human.OrderTarget).Star1 = THole(Human.OrderTarget).Star2) then
    Result := Human.CurrentStar;
end;

function ArrivalPoint(Human: TPlayer): TPointF;
var
  Angle, Distance: Double;
begin
  Angle := HeadingDegreesToRadians(WrapHeadingDegrees(Human.MovementDirection
      + Abs(Integer(Human.CurrentStar.GenerationSeed + Human.Seed)) mod 10 - 5));
  Distance := -(Human.CurrentStar.ComputeMapDiameter / 2);
  Result := MakePointF(Sin(Angle) * Distance, -Cos(Angle) * Distance);
end;

function FindFilmIn(Human: TPlayer; Departure: Boolean): TEFilm;
var
  Star: TStar;
  Film: TEFilm;
begin
  Result := nil;
  if Departure then
    Star := DepartureStar(Human)
  else
    Star := Human.CurrentStar;
  if Star = nil then
    Exit;
  // A star of its own: its deferred film, if it follows this human on a departure.
  if Star.CoopTurnFilm <> nil then
  begin
    Film := TEFilm(Star.CoopTurnFilm);
    if FilmOfStar(Film, Star) and (not Departure or (Star.CoopTurnFilmViewer = Human)) then
      Exit(Film);
  end;
  // The host's star: the film the host has just watched. On a server also its active human's departure,
  // which that film follows (p10-orders: a guest's arcade of a black hole opens after it).
  if (not Departure or (CoopUnattended and (Human = GetPlayer))) and FilmOfStar(SecondaryFilm, Star) then
    Exit(SecondaryFilm);
  // Not watched: the server's active human took off, its screen is still the planet's or station's and no
  // star map took the film (p10-screens: another guest in space needs it to end its turn).
  if not Departure and FilmOfStar(PrimaryFilm, Star) then
    Exit(PrimaryFilm);
end;

function FindHumanDayFilm(Human: TPlayer; out Departure: Boolean): TEFilm;
begin
  Departure := Human.InHyperspace;
  Result := FindFilmIn(Human, Departure);
  // p13-arrival: a later day in hyperspace: the star it flies to, if its day was filmed.
  if (Result = nil) and Departure and (Human.Order = soJump) and CoopServerMode and CoopStandingOrders then
  begin
    Departure := False;
    Result := FindFilmIn(Human, False);
  end;
end;

type
  TSceneCandidate = record
    Id: Cardinal;
    Scene: TObjectSE;
  end;

var
  Candidates: array of TSceneCandidate;
  CandidateCount: Integer;

procedure AddCandidate(Id: Cardinal; Scene: TObject);
begin
  if not (Scene is TObjectSE) then
    Exit;
  if CandidateCount >= Length(Candidates) then
    SetLength(Candidates, CandidateCount * 2 + 64);
  Candidates[CandidateCount].Id := Id;
  Candidates[CandidateCount].Scene := TObjectSE(Scene);
  Inc(CandidateCount);
end;

procedure CollectStarObjects(Star: TStar);
var
  I, J: Integer;
  Planet: TPlanet;
  Ship: TShip;
  Hole: THole;
begin
  CandidateCount := 0;
  AddCandidate(Cardinal(Star.Id), Star.Graphic);
  for I := 0 to Star.Planets.Count - 1 do
  begin
    Planet := TPlanet(Star.Planets[I]);
    AddCandidate(Cardinal(Planet.Id), Planet.Graphic);
    for J := 0 to Planet.Satellites.Count - 1 do
      AddCandidate(Cardinal(TSputnik(Planet.Satellites[J]).Id), TSputnik(Planet.Satellites[J]).Graphic);
  end;
  for I := 0 to Star.Asteroids.Count - 1 do
    AddCandidate(Cardinal(TAsteroid(Star.Asteroids[I]).Id), TAsteroid(Star.Asteroids[I]).GraphObject);
  for I := 0 to Star.Ships.Count - 1 do
  begin
    Ship := TShip(Star.Ships[I]);
    AddCandidate(Cardinal(Ship.Id), Ship.Graphic);
    if Ship.InterceptorGraphic <> nil then
      AddCandidate(Cardinal(Ship.Id), Ship.InterceptorGraphic);
  end;
  for I := 0 to Star.Items.Count - 1 do
    AddCandidate(Cardinal(TItem(Star.Items[I]).Id), TItem(Star.Items[I]).GetGraphObject);
  for I := 0 to Star.Missiles.Count - 1 do
    AddCandidate(Cardinal(TMissile(Star.Missiles[I]).Id), TMissile(Star.Missiles[I]).GetGraphObject);
  for I := 0 to Galaxy.Holes.Count - 1 do
  begin
    Hole := THole(Galaxy.Holes[I]);
    if (Hole.Star1 = Star) or (Hole.Star2 = Star) then
      AddCandidate(Cardinal(Hole.Id), Hole.Graphic);
  end;
end;

function FindCandidate(Obj: TEFilmObj): TObjectSE;
var
  I: Integer;
begin
  Result := nil;
  if Obj.ObjectId = 0 then
    Exit;
  for I := 0 to CandidateCount - 1 do
    if (Candidates[I].Id = Obj.ObjectId) and (Candidates[I].Scene.GraphKey = Obj.GraphKey)
        and (ClassSEtoName(Candidates[I].Scene) = Obj.KindName) then
      Exit(Candidates[I].Scene);
end;

function BindFilmToStar(Film: TEFilm; Star: TStar; out Unmatched: WideString): Integer;
var
  Obj: TEFilmObj;
  Scene: TObjectSE;
  Kinds: TStringList;
  I: Integer;
begin
  Result := 0;
  Unmatched := '';
  if Star <> nil then
    CollectStarObjects(Star)
  else
    CandidateCount := 0;
  Kinds := TStringList.Create;
  try
    Kinds.Sorted := True;
    Obj := Film.FirstObject;
    while Obj <> nil do
    begin
      if Obj.SceneObject = nil then
      begin
        Scene := FindCandidate(Obj);
        if Scene <> nil then
        begin
          RetainSpaceObject(Obj.SceneObject, Scene);
          Inc(Result);
        end
        else
        begin
          RetainSpaceObject(Obj.SceneObject, CreateSpaceObjectByName(Obj.KindName, Obj.GraphKey, Classes.Point(0, 0)));
          if Obj.ObjectId <> 0 then
          begin
            I := Kinds.IndexOf(UTF8Encode(Obj.KindName));
            if I < 0 then
              I := Kinds.AddObject(UTF8Encode(Obj.KindName), nil);
            Kinds.Objects[I] := TObject(PtrInt(Kinds.Objects[I]) + 1);
          end;
        end;
      end;
      Obj := Obj.Next;
    end;
    for I := 0 to Kinds.Count - 1 do
    begin
      if Unmatched <> '' then
        Unmatched := Unmatched + ', ';
      Unmatched := Unmatched + UTF8Decode(Kinds[I]) + ' ' + WideString(IntToStr(PtrInt(Kinds.Objects[I])));
    end;
  finally
    Kinds.Free;
    CandidateCount := 0;
  end;
end;

end.
