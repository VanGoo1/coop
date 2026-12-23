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
    '    Lobby=Сетевая игра' + #13#10 +
    '    LobbyNew=Новая кампания' + #13#10 +
    '    LobbySaved=Сохранённая игра' + #13#10 +
    '    LobbyRoom=Комната' + #13#10 +
    '    LobbyServer=Сервер' + #13#10 +
    '    LobbyPlayers=Число игроков' + #13#10 +
    '    LobbyName=Имя' + #13#10 +
    '    LobbyAnyPlace=любое' + #13#10 +
    '    LobbyAsSaved=как в сохранении' + #13#10 +
    '    LobbyHintWait=Если соединения долго нет, проверьте адрес и брандмауэр на компьютере создателя игры.' + #13#10 +
    '    LobbyDoCreate=Создать' + #13#10 +
    '    LobbyDoChoose=Выбрать' + #13#10 +
    '    LobbyDoJoin=Войти' + #13#10 +
    '    LobbyDoNext=Далее' + #13#10 +
    '    LobbyDoBack=Назад' + #13#10 +
    '    LobbyDoCancel=Отмена' + #13#10 +
    '    LobbyHow=Что будет дальше' + #13#10 +
    '    LobbyHowNew1=Сервер игры запустится на этом компьютере.' + #13#10 +
    '    LobbyHowNew2=Друзья присоединятся по его адресу.' + #13#10 +
    '    LobbyHowNew3=В комнате все выберут рейнджеров, а вы - правила игры.' + #13#10 +
    '    LobbyHowSaved1=Выберите сохранение сетевой игры.' + #13#10 +
    '    LobbyHowSaved2=Друзья вернутся к своим рейнджерам.' + #13#10 +
    '    LobbyHowSaved3=Игра продолжится с того же дня.' + #13#10 +
    '    LobbyHowJoin1=Введите адрес компьютера, на котором создали игру.' + #13#10 +
    '    LobbyHowJoin2=В комнате выберите рейнджера и отметьте "Готов".' + #13#10 +
    '    LobbyHowJoin3=Кампанию начнёт создатель игры.' + #13#10 +
    '    LobbyHintNew=Число игроков и время хода можно изменить и в комнате.' + #13#10 +
    '    LobbyHintSaved=Список сохранений откроется следующим шагом.' + #13#10 +
    '    LobbyHintJoin=Адрес - это IP или имя компьютера. Место можно сменить в комнате.' + #13#10 +
    '    LobbyNoAddress=Введите адрес компьютера, на котором создали игру.' + #13#10 +
    '    Host=Ведущий' + #13#10 +
    '    Create=Создать игру' + #13#10 +
    '    Join=Присоединиться' + #13#10 +
    '    Address=Адрес хоста' + #13#10 +
    '    Name=Имя рейнджера' + #13#10 +
    '    Ranger=Рейнджер' + #13#10 +
    '    EmptySlot=Свободно' + #13#10 +
    '    Players=Игроков' + #13#10 +
    '    Slot=Место' + #13#10 +
    '    Career0=Воин' + #13#10 +
    '    Career1=Торговец' + #13#10 +
    '    Career2=Пират' + #13#10 +
    '    Configure=Настроить кампанию' + #13#10 +
    '    WaitPlayers=Ожидание игроков' + #13#10 +
    '    Wait=Ожидание старта кампании' + #13#10 +
    '    NewGame=Новая игра' + #13#10 +
    '    SavedGame=Загрузить игру' + #13#10 +
    '    Free=свободно' + #13#10 +
    '    Ready=готов' + #13#10 +
    '    NotReady=не готов' + #13#10 +
    '    Admin=администратор' + #13#10 +
    '    ReadyMark=Готов' + #13#10 +
    '    ReadyHelp=Рейнджер готов к началу кампании' + #13#10 +
    '    TakePlace=Занять это место' + #13#10 +
    '    NameTaken=Это имя уже носит другой рейнджер.' + #13#10 +
    '    PlaceTaken=Это место уже занято.' + #13#10 +
    '    RoomChoose=Выберите рейнджера и отметьте "Готов".' + #13#10 +
    '    RoomAllReady=Все готовы. Нажмите "Далее", чтобы начать кампанию.' + #13#10 +
    '    StartHelp=Начать кампанию' + #13#10 +
    '    TabGame=Игра' + #13#10 +
    '    SaveGame=Сохранённая игра' + #13#10 +
    '    ContinueHelp=Продолжить сохранённую игру' + #13#10 +
    '    RoomAllReadySave=Все готовы. Нажмите "Далее", чтобы продолжить игру.' + #13#10 +
    '    RoomChooseSave=Выберите рейнджера сохранённой игры и отметьте "Готов".' + #13#10 +
    '    TakeRanger=Играть этим рейнджером' + #13#10 +
    '    PlaceEnded=ушёл на покой' + #13#10 +
    '    PlayersHelp=Сколько рейнджеров начнут кампанию' + #13#10 +
    '    TurnTimeHelp=Когда один рейнджер закончил ход, у остальных есть это время' + #13#10 +
    '    RuleCapsuleDays=Дней до спасателей' + #13#10 +
    '    RuleCapsuleDaysHelp=Через сколько дней спасатели доберутся до капсулы сбитого рейнджера' + #13#10 +
    '    RuleCapsuleFee=Плата за спасение' + #13#10 +
    '    RuleCapsuleFeeHelp=Какую долю денег рейнджера спасатели возьмут за буксировку корабля' + #13#10 +
    '    RuleCapsuleCall=Срочный вызов дороже' + #13#10 +
    '    RuleCapsuleCallHelp=Во сколько раз дороже вызвать спасателей немедленно' + #13#10 +
    '    RulesOpen=Открыть' + #13#10 +
    '    RulesOpenHelp=Открыть тонкую настройку' + #13#10 +
    '    RulesAdmin=Настройки игры меняет администратор' + #13#10 +
    '    RoomSettings=Настройки игры' + #13#10 +
    '    StartWithout=Начать без них: Esc или кнопка ниже.' + #13#10 +
    '    SaveOneRanger=В этом сохранении один рейнджер. Игра продолжится без сети.' + #13#10 +
    '    NoLoad=В сетевой игре загрузка недоступна. Чтобы загрузить игру, выйдите в главное меню.' + #13#10 +
    '    Connecting=Соединение с хостом…' + #13#10 +
    '    JoinFailed=Не удалось войти в игру.' + #13#10 +
    '    JoinNameTaken=Рейнджер с таким именем уже есть в комнате. Вернитесь и впишите другое имя.' + #13#10 +
    '    JoinFull=В игре нет свободных мест.' + #13#10 +
    '    JoinVersion=Версии игры не совпадают. У всех игроков должна быть одна и та же версия.' + #13#10 +
    '    LobbyHintRefused=Нажмите "Назад", чтобы вернуться и попробовать ещё раз.' + #13#10 +
    '    WrongMode=Ведущий должен создать игру через сетевое меню.' + #13#10 +
    '    SlotUnavailable=Место недоступно. Вернитесь и выберите другое.' + #13#10 +
    '    InvalidRanger=Проверьте имя и параметры рейнджера.' + #13#10 +
    '    AlreadyStarted=Кампания уже началась.' + #13#10 +
    '    HostFailed=Не удалось открыть игру.' + #13#10 +
    '    ServerRunning=На этом компьютере ещё работает сервер прошлой сетевой игры. Остановить его и создать новую игру?' + #13#10 +
    '    PortBusy=Порт сетевой игры занят другой программой.' + #13#10 +
    '    LaunchFailed=Не удалось запустить сервер.' + #13#10 +
    '    ServerMaking=Сервер создаёт галактику…' + #13#10 +
    '    StopServer=Остановить сервер этой игры? Остальные рейнджеры тоже выйдут из неё. Если нет, сервер продолжит игру без вас.' + #13#10 +
    '    CommandRefused=Хост отклонил действие.' + #13#10 +
    '    AwaitOrders=Ждём приказов от рейнджеров' + #13#10 +
    '    OrdersSent=Ваш приказ отправлен' + #13#10 +
    '    Calculating=Ведущий рассчитывает ход…' + #13#10 +
    '    HostLost=Связь с ведущим потеряна. Игра переподключится сама, когда связь вернётся.' + #13#10 +
    '    HostBack=Связь с ведущим восстановлена.' + #13#10 +
    '    ActionsUndone=Действия, о которых ведущий не узнал до обрыва связи, отменены.' + #13#10 +
    '    GuestLost=Потеряна связь с рейнджером' + #13#10 +
    '    GuestBack=Снова на связи' + #13#10 +
    '    Offline=Нет связи' + #13#10 +
    '    Chat=Связь с рейнджерами' + #13#10 +
    '    ChatEmpty=Сообщений пока нет. Наберите текст и нажмите Enter.' + #13#10 +
    '    TableTitle=Рейнджеры' + #13#10 +
    '    TableRanger=Рейнджер' + #13#10 +
    '    TableRace=Раса' + #13#10 +
    '    TableLink=Состояние и связь' + #13#10 +
    '    TableReady=готов' + #13#10 +
    '    TableOrders=отдаёт приказы' + #13#10 +
    '    TableMinigame=занят квестом или боем' + #13#10 +
    '    ClockPaused=Пауза' + #13#10 +
    '    FaceFlies=в полёте' + #13#10 +
    '    FaceNoOrder=стоит без приказа' + #13#10 +
    '    FacePlanet=на планете <Place>' + #13#10 +
    '    FaceStation=на станции <Place>' + #13#10 +
    '    FaceHyperspace=в гиперпространстве' + #13#10 +
    '    FaceCapsule=в спасательной капсуле' + #13#10 +
    '    FaceTalk=отвечает на вызов' + #13#10 +
    '    FaceAwaited=Ждём приказа' + #13#10 +
    '    FaceAwaitsYou=Ждут вашего приказа' + #13#10 +
    '    FacePause=Держит паузу' + #13#10 +
    '    AlertAttack=<Ranger>: нападает <Name>' + #13#10 +
    '    AlertHail=<Ranger>: на связи <Name>' + #13#10 +
    '    AlertCaptured=<Ranger>: доминаторы захватили планету <Name>' + #13#10 +
    '    AlertBroken=<Ranger>: сломалось оборудование' + #13#10 +
    '    AlertHull=<Ranger>: корпус ниже 25%' + #13#10 +
    '    ClockPauseHelp=Пауза (Space)' + #13#10 +
    '    ClockResumeHelp=Продолжить (Space)' + #13#10 +
    '    AfterFilm=Откроется в конце дня.' + #13#10 +
    '    ClockSpeedHelp=Скорость игры' + #13#10 +
    '    TableOffline=нет связи' + #13#10 +
    '    TableFree=свободен' + #13#10 +
    '    TableHost=хозяин игры' + #13#10 +
    '    TablePing=пинг %d мс' + #13#10 +
    '    TableLinked=на связи' + #13#10 +
    '    TurnTime=Время хода' + #13#10 +
    '    TurnTimeOff=без ограничения' + #13#10 +
    '    Kicked=Администратор сервера исключил вас из игры.' + #13#10 +
    '    ServerStopped=Администратор сервера завершил игру.' + #13#10 +
    '    AdminSaved=Сервер: игра сохранена как "<Name>".' + #13#10 +
    '    AdminSaveFailed=Сервер: не удалось сохранить игру "<Name>".' + #13#10 +
    '    AdminLoading=Сервер загружает игру "<Name>". Связь прервётся, потом каждый вернётся к своему рейнджеру.' + #13#10 +
    '    AdminLoadLater=Сервер загрузит "<Name>", когда начнётся следующий ход.' + #13#10 +
    '    AdminNoSave=Сервер: сохранения "<Name>" нет.' + #13#10 +
    '    AdminSaves=Сохранения сервера: <Name>' + #13#10 +
    '    AdminNoSaves=Сервер: сохранений нет.' + #13#10 +
    '    AdminTimer=Сервер: новое время хода <Time>.' + #13#10 +
    '    AdminKicked=Сервер: <Name> исключён из игры.' + #13#10 +
    '    AdminNoPlayer=Сервер: игрока "<Name>" нет.' + #13#10 +
    '    AdminKickSelf=Сервер: себя исключить нельзя.' + #13#10 +
    '    AdminStopping=Администратор завершает игру.' + #13#10 +
    '    AdminDenied=Сервер: команды может давать только администратор.' + #13#10 +
    '    AdminUnknown=Сервер: команды <Name> нет.' + #13#10 +
    '    AdminBadName=Сервер: недопустимое имя сохранения "<Name>".' + #13#10 +
    '    AdminBusy=Сервер ещё выполняет прошлую команду.' + #13#10 +
    '    AdminHelp=Команды: /save имя, /saves, /load имя, /timer секунды (0: без ограничения), /kick имя или номер, /stop.' + #13#10 +
    '    Minutes=мин' + #13#10 +
    '    Seconds=с' + #13#10 +
    '    TimeLeft=До конца хода' + #13#10 +
    '    TimeUp=Время хода истекло' + #13#10 +
    '    ChangeOrder=Изменить приказ: Esc или кнопка ниже.' + #13#10 +
    '    Withdrawing=Отменяем приказ…' + #13#10 +
    '    InMinigame=Заняты квестом или боем' + #13#10 +
    '    QuestResultSent=Итоги квеста переданы ведущему. Ждём ответа…' + #13#10 +
    '    BattleResultSent=Итоги боя переданы ведущему. Ждём ответа…' + #13#10 +
    '    ArcadeResultSent=Итоги перелёта через чёрную дыру переданы ведущему. Ждём ответа…' + #13#10 +
    '    TimeDebt=Рейнджер ещё занят квестом, осталось дней' + #13#10 +
    '    DaysBehind=Пока вы здесь, прошло дней' + #13#10 +
    '    Capsule=Спасательная капсула' + #13#10 +
    '    CapsuleDays=Спасатели прибудут через, дней' + #13#10 +
    '    CapsuleFee=Плата за спасение, cr' + #13#10 +
    '    CapsuleCall=Вызвать спасателей сейчас, cr' + #13#10 +
    '    CapsuleCalled=Спасатели вызваны и прибудут к концу дня. Корабль отбуксируют на ближайшую планету.' + #13#10 +
    '    CapsuleCarried=Капсулу подобрал рейнджер <Ranger>. Вы высадитесь там, где он сядет на планету или станцию, и заплатите ему <Money> cr.' + #13#10 +
    '    CapsuleOnBoard=На борту капсула рейнджера <Ranger>. Сядьте на планету или станцию, чтобы высадить его. Награда: <Money> cr.' + #13#10 +
    '    DeadlinesHeld=Пока вы были заняты, галактика прожила без вас лишних дней: <Days>. На столько же продлены сроки ваших заданий.' + #13#10 +
    '    PlanetCaptured=Планета <Planet> захвачена доминаторами! Вы успеваете взлететь, пока они не добрались до космопорта.' + #13#10 +
    '    QuestRetryFail=Квест провален. Начать квест заново?' + #13#10 +
    '    QuestRetryDeath=Жизнь великого рейнджера едва не закончилась. Начать квест заново?' + #13#10 +
    '    QuestMedical=Вас без сознания доставили в медицинский центр. Лечение обошлось в <Money> cr. Квест провален.' + #13#10 +
    '    BattleTaken=Наши войска уже ведут бой за планету <Planet> вместе с рейнджером <Ranger>. Второй отряд нам не выставить, приходите позже.' + #13#10 +
    '    BattleHostFailed=Внимание! Планетарное сражение прервано: его программа завершилась с ошибкой. Данные игры не пострадали, сражение не засчитано. Начать его заново?' + #13#10 +
    '    BattleHostFailedScript=Внимание! Планетарное сражение прервано: его программа завершилась с ошибкой. Данные игры не пострадали. Начать сражение заново? При отказе оно будет засчитано как проигранное.' + #13#10 +
    '    BattleHostFailedMenu=Внимание! Планетарное сражение прервано: его программа завершилась с ошибкой. Данные игры не пострадали.' + #13#10 +
    '    TeamTab=Команда' + #13#10 +
    '    TeamTitle=Журнал команды' + #13#10 +
    '    TeamEmpty=Рейнджеры вашей команды ещё не брались за особые поручения. Здесь будут записаны их разговоры.' + #13#10 +
    '    TeamLeads=ведёт <Name>' + #13#10 +
    '    LinePirate=Пиратская карьера' + #13#10 +
    '    LineRuler=Поручения правителей' + #13#10 +
    '    LineWomen=Тайный женский корпус' + #13#10 +
    '    LineDestroyer="Тень империи"' + #13#10 +
    '    LineBlazer=Блазер' + #13#10 +
    '    LineKeller=Келлер' + #13#10 +
    '    LineTerron=Террон' + #13#10 +
    '    ResultsTitle=Итоги команды на <Date>' + #13#10 +
    '    ResultsLine=<Name>: <Score> очков, опыт <Exp>' + #13#10 +
    '    ResultsBest=Лучшие в команде' + #13#10 +
    '    NomLine=<Nomination>: <Names> (<Value>)' + #13#10 +
    '    NomTrader=Лучший торговец' + #13#10 +
    '    NomPirateHunter=Гроза пиратов' + #13#10 +
    '    NomLiberator=Освободитель систем' + #13#10 +
    '    NomDominatorSlayer=Истребитель доминаторов' + #13#10 +
    '    NomQuests=Лучший исполнитель заданий' + #13#10 +
    '    NomBattles=Полководец планетарных сражений' + #13#10 +
    '    NomRich=Самый богатый рейнджер' + #13#10 +
    '    NomAwards=Кавалер наград' + #13#10 +
    '    HotSeat ^{' + #13#10 +
    '        Turn=Ход рейнджера <Player>.' + #13#10 +
    '    }' + #13#10 +
    '}' + #13#10;

  CoopTextEng: WideString =
    'Coop ^{' + #13#10 +
    '    Lobby=LAN game' + #13#10 +
    '    LobbyNew=New campaign' + #13#10 +
    '    LobbySaved=Saved game' + #13#10 +
    '    LobbyRoom=Room' + #13#10 +
    '    LobbyServer=Server' + #13#10 +
    '    LobbyPlayers=Players' + #13#10 +
    '    LobbyName=Name' + #13#10 +
    '    LobbyAnyPlace=any' + #13#10 +
    '    LobbyAsSaved=as in the save' + #13#10 +
    '    LobbyHintWait=If it takes long, check the address and the firewall on the computer of the game''s creator.' + #13#10 +
    '    LobbyDoCreate=Create' + #13#10 +
    '    LobbyDoChoose=Choose' + #13#10 +
    '    LobbyDoJoin=Join' + #13#10 +
    '    LobbyDoNext=Next' + #13#10 +
    '    LobbyDoBack=Back' + #13#10 +
    '    LobbyDoCancel=Cancel' + #13#10 +
    '    LobbyHow=What happens next' + #13#10 +
    '    LobbyHowNew1=The game server starts on this computer.' + #13#10 +
    '    LobbyHowNew2=Friends join at its address.' + #13#10 +
    '    LobbyHowNew3=In the room everyone picks a ranger, and you set the rules.' + #13#10 +
    '    LobbyHowSaved1=Choose a save of a LAN game.' + #13#10 +
    '    LobbyHowSaved2=Friends come back to their rangers.' + #13#10 +
    '    LobbyHowSaved3=The game goes on from the same day.' + #13#10 +
    '    LobbyHowJoin1=Enter the address of the computer that created the game.' + #13#10 +
    '    LobbyHowJoin2=In the room pick a ranger and mark it Ready.' + #13#10 +
    '    LobbyHowJoin3=The game''s creator starts the campaign.' + #13#10 +
    '    LobbyHintNew=The players and the turn time can be changed in the room too.' + #13#10 +
    '    LobbyHintSaved=The list of saves opens as the next step.' + #13#10 +
    '    LobbyHintJoin=The address is an IP or a computer name. The slot can be changed in the room.' + #13#10 +
    '    LobbyNoAddress=Enter the address of the computer that created the game.' + #13#10 +
    '    Host=Host' + #13#10 +
    '    Create=Create game' + #13#10 +
    '    Join=Join game' + #13#10 +
    '    Address=Host address' + #13#10 +
    '    Name=Ranger name' + #13#10 +
    '    Ranger=Ranger' + #13#10 +
    '    EmptySlot=Open slot' + #13#10 +
    '    Players=Players' + #13#10 +
    '    Slot=Slot' + #13#10 +
    '    Career0=Warrior' + #13#10 +
    '    Career1=Trader' + #13#10 +
    '    Career2=Pirate' + #13#10 +
    '    Configure=Set up campaign' + #13#10 +
    '    WaitPlayers=Waiting for players' + #13#10 +
    '    Wait=Waiting for the campaign to start' + #13#10 +
    '    NewGame=New game' + #13#10 +
    '    SavedGame=Load game' + #13#10 +
    '    Free=open' + #13#10 +
    '    Ready=ready' + #13#10 +
    '    NotReady=not ready' + #13#10 +
    '    Admin=administrator' + #13#10 +
    '    ReadyMark=Ready' + #13#10 +
    '    ReadyHelp=The ranger is ready for the campaign to start' + #13#10 +
    '    TakePlace=Take this place' + #13#10 +
    '    NameTaken=Another ranger already has this name.' + #13#10 +
    '    PlaceTaken=This place is already taken.' + #13#10 +
    '    RoomChoose=Choose your ranger and mark it Ready.' + #13#10 +
    '    RoomAllReady=Everyone is ready. Press Next to start the campaign.' + #13#10 +
    '    StartHelp=Start the campaign' + #13#10 +
    '    TabGame=Game' + #13#10 +
    '    SaveGame=Saved game' + #13#10 +
    '    ContinueHelp=Continue the saved game' + #13#10 +
    '    RoomAllReadySave=Everyone is ready. Press Next to continue the game.' + #13#10 +
    '    RoomChooseSave=Choose a ranger of the saved game and mark it Ready.' + #13#10 +
    '    TakeRanger=Play this ranger' + #13#10 +
    '    PlaceEnded=retired' + #13#10 +
    '    PlayersHelp=How many rangers start the campaign' + #13#10 +
    '    TurnTimeHelp=Once one ranger has ended the turn, the others have this much time' + #13#10 +
    '    RuleCapsuleDays=Days until rescue' + #13#10 +
    '    RuleCapsuleDaysHelp=How many days the rescuers take to reach a downed ranger''s capsule' + #13#10 +
    '    RuleCapsuleFee=Rescue fee' + #13#10 +
    '    RuleCapsuleFeeHelp=The share of the ranger''s money the rescuers take for towing the ship' + #13#10 +
    '    RuleCapsuleCall=Calling at once costs' + #13#10 +
    '    RuleCapsuleCallHelp=How many times more it costs to call the rescuers at once' + #13#10 +
    '    RulesOpen=Open' + #13#10 +
    '    RulesOpenHelp=Open the advanced adjustment' + #13#10 +
    '    RulesAdmin=The administrator changes the game''s settings' + #13#10 +
    '    RoomSettings=Game settings' + #13#10 +
    '    StartWithout=Start without them: Esc or the button below.' + #13#10 +
    '    SaveOneRanger=This saved game has a single ranger. It goes on without the network.' + #13#10 +
    '    NoLoad=Loading is not available in a LAN game. Exit to the main menu to load a game.' + #13#10 +
    '    Connecting=Connecting to host…' + #13#10 +
    '    JoinFailed=Could not join the game.' + #13#10 +
    '    JoinNameTaken=The room already has a ranger with this name. Go back and enter another name.' + #13#10 +
    '    JoinFull=The game has no open slots.' + #13#10 +
    '    JoinVersion=The game versions differ. All players need the same version.' + #13#10 +
    '    LobbyHintRefused=Press Back to return and try again.' + #13#10 +
    '    WrongMode=Ask the host to create a room from the LAN game menu.' + #13#10 +
    '    SlotUnavailable=Slot unavailable. Go back and select another.' + #13#10 +
    '    InvalidRanger=Check the ranger name and selection.' + #13#10 +
    '    AlreadyStarted=The campaign has already started.' + #13#10 +
    '    HostFailed=Could not host the game.' + #13#10 +
    '    ServerRunning=A server of an earlier network game is still running on this computer. Stop it and create a new game?' + #13#10 +
    '    PortBusy=The network game''s port is taken by another program.' + #13#10 +
    '    LaunchFailed=Could not start the server.' + #13#10 +
    '    ServerMaking=The server is creating the galaxy…' + #13#10 +
    '    StopServer=Stop this game''s server? The other rangers will leave the game too. If not, the server goes on without you.' + #13#10 +
    '    CommandRefused=The host declined this action.' + #13#10 +
    '    AwaitOrders=Waiting for orders from' + #13#10 +
    '    OrdersSent=Your order is in' + #13#10 +
    '    Calculating=The host is calculating the turn…' + #13#10 +
    '    HostLost=Connection to the host lost. The game will reconnect by itself once the link is back.' + #13#10 +
    '    HostBack=Connection to the host restored.' + #13#10 +
    '    ActionsUndone=Actions the host had not received before the link was lost were undone.' + #13#10 +
    '    GuestLost=Lost contact with ranger' + #13#10 +
    '    GuestBack=Back in contact' + #13#10 +
    '    Offline=No contact' + #13#10 +
    '    Chat=Ranger comms' + #13#10 +
    '    ChatEmpty=No messages yet. Type a message and press Enter.' + #13#10 +
    '    TableTitle=Rangers' + #13#10 +
    '    TableRanger=Ranger' + #13#10 +
    '    TableRace=Race' + #13#10 +
    '    TableLink=State and link' + #13#10 +
    '    TableReady=ready' + #13#10 +
    '    TableOrders=giving orders' + #13#10 +
    '    TableMinigame=busy in a quest or battle' + #13#10 +
    '    ClockPaused=Paused' + #13#10 +
    '    FaceFlies=under way' + #13#10 +
    '    FaceNoOrder=stands without an order' + #13#10 +
    '    FacePlanet=on planet <Place>' + #13#10 +
    '    FaceStation=at <Place>' + #13#10 +
    '    FaceHyperspace=in hyperspace' + #13#10 +
    '    FaceCapsule=in the rescue capsule' + #13#10 +
    '    FaceTalk=answering a hail' + #13#10 +
    '    FaceAwaited=We wait for the order' + #13#10 +
    '    FaceAwaitsYou=They wait for your order' + #13#10 +
    '    FacePause=Holds the pause' + #13#10 +
    '    AlertAttack=<Ranger>: attacked by <Name>' + #13#10 +
    '    AlertHail=<Ranger>: hailed by <Name>' + #13#10 +
    '    AlertCaptured=<Ranger>: the Dominators took planet <Name>' + #13#10 +
    '    AlertBroken=<Ranger>: equipment broke down' + #13#10 +
    '    AlertHull=<Ranger>: hull below 25%' + #13#10 +
    '    ClockPauseHelp=Pause (Space)' + #13#10 +
    '    ClockResumeHelp=Resume (Space)' + #13#10 +
    '    AfterFilm=It will open at the end of the day.' + #13#10 +
    '    ClockSpeedHelp=Game speed' + #13#10 +
    '    TableOffline=no link' + #13#10 +
    '    TableFree=free' + #13#10 +
    '    TableHost=game host' + #13#10 +
    '    TablePing=ping %d ms' + #13#10 +
    '    TableLinked=online' + #13#10 +
    '    TurnTime=Turn time' + #13#10 +
    '    TurnTimeOff=unlimited' + #13#10 +
    '    Kicked=The server administrator removed you from the game.' + #13#10 +
    '    ServerStopped=The server administrator ended the game.' + #13#10 +
    '    AdminSaved=Server: game saved as "<Name>".' + #13#10 +
    '    AdminSaveFailed=Server: could not save the game "<Name>".' + #13#10 +
    '    AdminLoading=The server is loading the game "<Name>". The connection will drop, then everyone returns to their own ranger.' + #13#10 +
    '    AdminLoadLater=The server will load "<Name>" when the next turn begins.' + #13#10 +
    '    AdminNoSave=Server: there is no save "<Name>".' + #13#10 +
    '    AdminSaves=Server saves: <Name>' + #13#10 +
    '    AdminNoSaves=Server: no saves.' + #13#10 +
    '    AdminTimer=Server: turn time is <Time>.' + #13#10 +
    '    AdminKicked=Server: <Name> was removed from the game.' + #13#10 +
    '    AdminNoPlayer=Server: there is no player "<Name>".' + #13#10 +
    '    AdminKickSelf=Server: you cannot remove yourself.' + #13#10 +
    '    AdminStopping=The administrator is ending the game.' + #13#10 +
    '    AdminDenied=Server: only the administrator can give commands.' + #13#10 +
    '    AdminUnknown=Server: there is no command <Name>.' + #13#10 +
    '    AdminBadName=Server: "<Name>" is not a valid save name.' + #13#10 +
    '    AdminBusy=The server is still carrying out the previous command.' + #13#10 +
    '    AdminHelp=Commands: /save name, /saves, /load name, /timer seconds (0 for unlimited), /kick name or number, /stop.' + #13#10 +
    '    Minutes=min' + #13#10 +
    '    Seconds=s' + #13#10 +
    '    TimeLeft=Turn ends in' + #13#10 +
    '    TimeUp=Turn time is up' + #13#10 +
    '    ChangeOrder=Change your order: Esc or the button below.' + #13#10 +
    '    Withdrawing=Cancelling your order…' + #13#10 +
    '    InMinigame=Busy in a quest or battle' + #13#10 +
    '    QuestResultSent=The quest''s outcome has gone to the host. Waiting for the reply…' + #13#10 +
    '    BattleResultSent=The battle''s outcome has gone to the host. Waiting for the reply…' + #13#10 +
    '    ArcadeResultSent=The black hole flight''s outcome has gone to the host. Waiting for the reply…' + #13#10 +
    '    TimeDebt=The ranger is still busy with the quest, days left' + #13#10 +
    '    DaysBehind=Days gone by while you are here' + #13#10 +
    '    Capsule=Rescue capsule' + #13#10 +
    '    CapsuleDays=Rescuers arrive in, days' + #13#10 +
    '    CapsuleFee=Rescue fee, cr' + #13#10 +
    '    CapsuleCall=Call the rescuers now, cr' + #13#10 +
    '    CapsuleCalled=The rescuers are on their way and arrive by the end of the day. They will tow the ship to the nearest planet.' + #13#10 +
    '    CapsuleCarried=Ranger <Ranger> has picked up your capsule. You will be set down where they land on a planet or dock at a station, and pay them <Money> cr.' + #13#10 +
    '    CapsuleOnBoard=The capsule of ranger <Ranger> is on board. Land on a planet or dock at a station to set them down. Reward: <Money> cr.' + #13#10 +
    '    DeadlinesHeld=While you were busy, the galaxy lived <Days> extra days without you. Your missions'' deadlines are extended by as many.' + #13#10 +
    '    PlanetCaptured=<Planet> has been taken by the Dominators! You take off before they reach the spaceport.' + #13#10 +
    '    QuestRetryFail=The quest has failed. Start the quest again?' + #13#10 +
    '    QuestRetryDeath=The great ranger''s life nearly came to an end. Start the quest again?' + #13#10 +
    '    QuestMedical=You were brought unconscious to a medical centre. The treatment cost <Money> cr. The quest has failed.' + #13#10 +
    '    BattleTaken=Our forces on <Planet> are already fighting alongside ranger <Ranger>. We cannot field a second force, come back later.' + #13#10 +
    '    BattleHostFailed=Attention! The planetary battle was interrupted: its program ended with an error. Game data is intact, and the battle does not count. Start it again?' + #13#10 +
    '    BattleHostFailedScript=Attention! The planetary battle was interrupted: its program ended with an error. Game data is intact. Start the battle again? If you refuse, it will count as lost.' + #13#10 +
    '    BattleHostFailedMenu=Attention! The planetary battle was interrupted: its program ended with an error. Game data is intact.' + #13#10 +
    '    TeamTab=Team' + #13#10 +
    '    TeamTitle=Team log' + #13#10 +
    '    TeamEmpty=The rangers of your team have not taken on any special assignment yet. Their talks will be recorded here.' + #13#10 +
    '    TeamLeads=led by <Name>' + #13#10 +
    '    LinePirate=Pirate career' + #13#10 +
    '    LineRuler=Rulers'' assignments' + #13#10 +
    '    LineWomen=The secret women''s corps' + #13#10 +
    '    LineDestroyer=Shadow of the Empire' + #13#10 +
    '    LineBlazer=Blazer' + #13#10 +
    '    LineKeller=Keller' + #13#10 +
    '    LineTerron=Terron' + #13#10 +
    '    ResultsTitle=The team''s results on <Date>' + #13#10 +
    '    ResultsLine=<Name>: <Score> points, experience <Exp>' + #13#10 +
    '    ResultsBest=The best of the team' + #13#10 +
    '    NomLine=<Nomination>: <Names> (<Value>)' + #13#10 +
    '    NomTrader=Best trader' + #13#10 +
    '    NomPirateHunter=Scourge of pirates' + #13#10 +
    '    NomLiberator=Liberator of systems' + #13#10 +
    '    NomDominatorSlayer=Dominator slayer' + #13#10 +
    '    NomQuests=Most reliable contractor' + #13#10 +
    '    NomBattles=Planetary battle commander' + #13#10 +
    '    NomRich=Wealthiest ranger' + #13#10 +
    '    NomAwards=Most decorated ranger' + #13#10 +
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
