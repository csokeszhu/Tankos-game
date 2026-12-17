# Acélvihar v1.3.0 – mini World of Tanks-szerű játék (Godot 4.7)

**Újdonság a v1.3.0-ban:** szerveren tárolt játékosprofilok (belépés névvel és jelszóval) és a **SZOBÁK**
menü: bárki létrehozhat szobát, a többiek a listából vagy a meghívó linkkel csatlakoznak
(lásd [Profilok és szobák](#profilok-és-szobák)).

Harmadik személyű harckocsicsata nyolc tankkal (Pz.Kpfw. I–III, T-26 / BT-5 / T-28, valamint a
különleges **Tiger I** és **T-34-85**), egy pályán, botok ellen és barátokkal, böngészőből.

Tervek:
- [docs/TERV.md](docs/TERV.md): a játék terve és a World of Tanks-ból gyűjtött ötletek.
- [docs/PROGRESSZIO_TERV.md](docs/PROGRESSZIO_TERV.md): a fejlődési rendszer terve (tankágak, modulok,
  pénz, tapasztalat).
- [docs/FEJLESZTESI_FA_TERV.md](docs/FEJLESZTESI_FA_TERV.md): a két fejlesztési fa részletesen (Pz I–III,
  T-26 / BT-5 / T-28): modulok és statisztikák, XP- és ezüstárak, letisztult felület, célkereszt-beállítás.
  Ez a terv v1.2.0-ban megvalósult.
- [docs/TELJESITMENY_OPTIMALIZALAS.md](docs/TELJESITMENY_OPTIMALIZALAS.md): a böngészős
  teljesítménycsomag mérései, a szerver- és hálózati változások és az ismert korlátok.

## Ami kell hozzá

- Windows és **Godot 4.7.2** (a `Godot_v4.7.2-stable_win64.exe` és a `..._console.exe`) a
  `%USERPROFILE%\Godot` mappában. Letöltés: <https://godotengine.org/download/archive/4.7.2-stable/>.
- A publikus linkhez alapból a **Cloudflare gyors alagút** kell: a `cloudflared.exe` a
  `tank_game\tools\cloudflared\` mappában (<https://github.com/cloudflare/cloudflared/releases>,
  `cloudflared-windows-amd64.exe`, átnevezve). Ingyenes, fiók nélküli, nincs forgalmi kerete. Választható még
  az ngrok és a localhost.run, lásd [Publikus link (alagút)](#publikus-link-alagút).
- A kész böngészős build a repóban van (`web_build/`), a Godot export-sablonjai csak akkor kellenek, ha a
  játékkódot módosítod és újra kell építeni.

A mappák:

| | |
|---|---|
| `tank_game/` | a Godot-projekt: szkriptek, modellek, hangok, indítók |
| `web_build/` | a böngészős build, ezt szolgálja ki a szoba szervere |

## Indítás – állandó webes kliens (ajánlott)

A játék elsődleges kliense a böngészős felület. A szerver ezen a gépen, Windows-ba való bejelentkezéskor
automatikusan, látható ablak nélkül indul, egy ingyenes alagút pedig nyilvános linket ad. A napi használat
egyetlen asztali parancsikon: **Acelvihar**.

Egyszeri telepítés (ha még nincs):

```powershell
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_install.ps1
```

A telepítő beállítja a bejelentkezéskori háttérindítást, létrehozza az asztali **Acelvihar** parancsikont,
előállítja az owner tokent, és elindítja a szervert. Nem kér adminisztrátori jogot.

- Az **Acelvihar** parancsikon a helyi owner webes klienst nyitja meg
  (`http://127.0.0.1:8060/?admin=...`). Ez a link ne kerüljön a barátokhoz: aki ezzel nyitja meg az oldalt,
  bármelyik szobát bezárhatja, és bármelyik szobában vezető lesz.
- A **publikus link** alapból egy `https://<szavak>.trycloudflare.com/` cím. Ezt kell elküldeni a
  barátoknak; a szobák meghívó linkje ugyanez `?room=<szoba>` végződéssel. A mostani linket a
  `always_on_ctl.ps1 -Action status` „Public:” sora mutatja. A nyilvános link nem tartalmazza az owner tokent.
- A szerver egy **központ**: tárolja a játékosprofilokat, és minden szobának külön, grafika nélküli
  játékszervert indít ugyanezen a gépen (lásd [Profilok és szobák](#profilok-és-szobák)).
- A böngésző bezárása nem állítja le a szervert; az a következő bejelentkezésig fut, és a
  háttérfelügyelő újraindítja, ha a játékszerver vagy az alagút kiesik.
- A szerver akkor érhető el, ha a gép be van kapcsolva, be van jelentkezve, nem alszik, és van internet.
- A `Szoba_letrehozasa.bat` már csak ugyanezt a webes klienst nyitja meg. A régi, konzolablakos
  ideiglenes szobaindító a `tank_game/tools/dev_temp_room.bat` fájlba került (fejlesztői használatra).
  Az asztali Godot-kliens (`Inditas.bat`) is csak fejlesztői eszköz maradt.

Kezelés (ha kell):

```powershell
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_ctl.ps1 -Action status
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_ctl.ps1 -Action restart
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_ctl.ps1 -Action stop
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_ctl.ps1 -Action uninstall
```

A konfiguráció, a naplók és a játékosprofilok a `%LOCALAPPDATA%\Acelvihar\` alatt vannak (a profilok a
`data\profiles\` mappában; ezt érdemes időnként lementeni). A `status` nem írja ki az owner tokent. A `stop` csak a mostani futást állítja le; a következő bejelentkezéskor a háttérszerver újraindul.
Végleges eltávolítás: `-Action uninstall`. Ha a repó mappáját áthelyezed, futtasd újra a telepítőt.

## Profilok és szobák

**Profil.** Aki megnyitja a játékot (a publikus linket vagy az Acelvihar parancsikont), először profilt hoz
létre: profilnév (3–16 karakter) és jelszó. Később ugyanezzel lép be, bármelyik böngészőből vagy gépről.
- A profil a **szerveren**, vagyis a tulajdonos gépén tárolódik: XP, szabad XP, ezüst, megvett tankok,
  kikutatott és megvett modulok, felszerelés, csatastatisztika. Minden kutatás, vásárlás, modulcsere és
  csatajutalom azonnal a szerverre kerül.
- A jelszót a szerver csak sózott, ismételt HMAC-SHA256 kivonatként tárolja, magát a jelszót soha.
  Öt hibás próbálkozás után az adott névre fél percig nem lehet belépni.
- A böngésző megjegyzi a belépést, így legközelebb egyből a garázs jön. Másik profilhoz a garázs felső
  sávjának **Kijelentkezés** gombja visz. A grafikai, hang- és célkereszt-beállítások böngészőnként
  tárolódnak, nem a profilban.
- A lobbiban a profilnév látszik, ezért a Beállítások fülön a név itt nem szerkeszthető.

**Szobák.** A garázs **SZOBÁK** gombja nyitja a szobák menüjét:
- a listában minden nyitott szoba látszik: neve, létrehozója, a bent lévő játékosok, a csapatméret, a botok
  nehézsége, és hogy lobbiban vannak-e vagy csata folyik. A lista kétmásodpercenként frissül;
- **CSATLAKOZÁS**: belépés a szoba lobbijába (csata közben is, ilyenkor a lobbiban vársz a következő csatáig);
- **Új szoba**: bárki létrehozhat szobát névvel, csapatmérettel (1 vs 1 – 7 vs 7) és botnehézséggel; a
  létrehozó egyből belép, és ő a szoba vezetője (HOST). Egy profilnak egyszerre egy szobája lehet, és
  egyszerre legfeljebb 8 szoba lehet nyitva;
- **Bezárás**: a saját szobádat (az owner linkkel bármelyiket) megszüntetheted, a bent lévők visszakerülnek
  a garázsba.

A szoba **meghívó linkje** a lobbi tetején, a **Meghívó link** alatt van (`https://…/?room=<szoba>`). Aki ezt
nyitja meg, belépés vagy regisztráció után egyből abba a szobába kerül. Ha a vezető kilép, a szobában
legrégebben bent lévő játékos lesz a vezető; a létrehozó visszatérve visszakapja. Az üresen maradt szoba
másfél perc múlva magától bezárul.

## Többjátékos mód

**Csata a barátokkal:**
1. Valaki a **SZOBÁK → Új szoba** résszel létrehoz egy szobát, és elküldi a meghívó linket, vagy a többiek a
   listából lépnek be.
2. A lobbiban mindenki tankot és csapatot választ, majd **KÉSZ VAGYOK**.
3. Ha mindenki **KÉSZ**, a vezető megnyomja a **CSATA INDÍTÁSA** gombot. A szabad helyeket botok töltik ki
   (1 vs 1-től 7 vs 7-ig állítható), a botok nehézsége is állítható.

**Barátok:** megnyitják a linket a böngészőben (Chrome, Edge vagy Firefox), a játék betölt (kb. 100 MB),
majd profilt hoznak létre vagy belépnek. A saját tankot és moduljait a lobbi alsó sávjában is állíthatod.

Egér: kattints egyszer a játéktérre, ekkor a böngésző befogja a kurzort. Az Esc elengedi, és megnyitja a menüt.

**Hogyan működik:**
- A tulajdonos gépén fut a **központ** (`--hub`): kiszolgálja a böngészős buildet és a JSON API-t
  (`/api/...`: profilok, szobák) a 8060-as porton, és minden szobának külön, grafika nélküli Godot-folyamatot
  indít a 9100-as porttól felfelé. A böngésző a `/ws/<szoba>` címen csatlakozik, ezt a központ továbbítja a
  szoba szerverének, ezért elég **egy** alagút a 8060-as portra. Egy szobafolyamat kb. 130 MB
  memóriát használ.
- A szoba szervere vezérli a csatát: botok, lövedékek, találat, sérülés, felderítés, bázisfoglalás.
- Mindenki a saját tankját a saját gépén vezeti, így az irányítás késleltetés nélküli.
- A többi tank 20 Hz-es, szerveridő-bélyeges állapotfrissítésből, simítva (interpolálva) mozog; a
  protokollverzió 5, ezért a szoba minden résztvevőjének azonos build kell.
- Ha egy játékos kilép, a tankját egy bot veszi át. A szoba addig marad nyitva, amíg van benne valaki
  (utána másfél percig); ha a központ leáll vagy újraindul, a szobái maguktól bezárulnak.
- Az alagutat a háttérfelügyelő indítja és újraindítja. Ha a publikus link mégsem él, a
  `always_on_ctl.ps1 -Action status` és a `%LOCALAPPDATA%\Acelvihar\logs\` naplói segítenek.

## Publikus link (alagút)

A `%LOCALAPPDATA%\Acelvihar\server.json` `"tunnel"` mezője választja ki (alapból `cloudflare`); a változtatás
után `always_on_ctl.ps1 -Action restart` kell.

| `tunnel` | Mi kell hozzá | Link | Megjegyzés |
|---|---|---|---|
| `cloudflare` (alap) | `cloudflared.exe` a `tank_game\tools\cloudflared\` mappában, kimenő 7844-es port | `https://<szavak>.trycloudflare.com/` | ingyenes, fiók nélkül, nincs forgalmi kerete; a link újrainduláskor változik; zárt (céges) hálózaton a 7844-es port gyakran tiltott (ilyenkor a Cloudflare 1033-as hibát ad) |
| `ngrok` | ngrok + authtoken | állandó `https://<név>.ngrok-free.dev/` | a szabványos 443-as porton megy, zárt hálózaton is; az ingyenes csomag havi 1 GB forgalmat ad (kb. 10 teljes betöltés) |
| `localhostrun` | semmi (Windows beépített `ssh`, kimenő 22-es port) | `https://<azonosító>.app.lhr.life/` | fiók nélkül, de az ingyenes szint terheléskor erősen lassít (a mérésnél percenként 60 mp késleltetés), ezért játékra nem ajánlott |
| `none` | – | – | csak helyi játék |

Ha a link megváltozik, a központ újraindítás nélkül átveszi (a felügyelő a `data\public_url.txt` fájlba írja);
az új szobák már az új meghívó linket kapják, a futó szobák nem szűnnek meg. A barátoknak az új linket kell
elküldeni.

**Teljesítmény (böngésző):**
- Valódi GPU-n, Chrome-ban, High fokozaton, 7 vs 7 csatában, 75 Hz-es kijelzőn a stabil szakaszban
  74,6 átlagos FPS-t és 62,6-os 1%-os alsó értéket mértünk (p99 keretidő 13,64 ms). Az első
  betöltés utáni 5 másodpercben még lehetnek magasabb csúcsok; utána áll be a 60 FPS feletti,
  egyenletes futás. A részletes mérés és a módszer:
  [docs/TELJESITMENY_OPTIMALIZALAS.md](docs/TELJESITMENY_OPTIMALIZALAS.md).
  A bal felső sarokban FPS-kijelző van.
- A [`tank_game/tools/webgl_patch.js`](tank_game/tools/webgl_patch.js) (a build a HTML-be teszi):
  - a laptop erős videokártyáját kéri;
  - megszünteti a képkockánkénti két szinkron WebGL-hívást, ami miatt a böngésző minden képkockánál
    megvárta a GPU-t. Ez hozta a legnagyobb gyorsulást.
- Első alkalommal a böngészőnek kb. fél percig tart a shaderek lefordítása. Ezt a lobbi a háttérben elvégzi,
  és közben legenerálja a csatateret is, amit a csata átvesz. A böngésző megőrzi a lefordított shadereket,
  így később ez csak néhány másodperc.
- A fák, bokrok, házak és sziklák MultiMesh-csomagokban rajzolódnak. A fák 130 m-en túl egyszerűbb
  lombkoronára váltanak. A kerekek és lánctagok előre kiszámolt MultiMesh-pozíciókkal mozognak,
  70 m-en túl egyszerűsített modellel.
- Az egyszeri effektek és a felvillanó fények csomópont-készletekből újrahasznosulnak; a ködben
  rejtett ellenségek nem renderelődnek és nem animálódnak, a szünetmenü alatt a HUD nem rajzolódik
  újra. A csata közbeni teljesítményköltség így nem allokációkból, hanem a látható tartalomból áll.
- A dedikált szerver csak szimulál: nem hoz létre térkép-hálót, tankvizuálokat, részecskéket vagy
  hangokat, így a host gép böngészőjének több erőforrás jut.
- A többjátékos tankok szerveridő-bélyeges mintákból, jitterre alkalmazkodó késleltetéssel
  interpolálnak. A hálózati csomagok késése így nem változtatja a látható mozgás sebességét.
- A **Grafika** beállítás (Alacsony / Közepes / Magas) böngészőben csak az árnyékokon, a füvön és a LOD-on
  spórol, a felbontáson nem, mert WebGL-ben a felbontás-skálázás lassabb volt.

**Böngészős build frissítése** (a játékkód minden módosítása után kötelező, különben eltér a verzió):

```powershell
powershell -ExecutionPolicy Bypass -File tank_game\tools\build_web.ps1
```

A build a `web_build` mappába kerül, a szerver innen szolgálja ki. A böngésző a frissítés utáni újratöltéssel
észreveszi az új buildet; a szerveroldali kód frissítéséhez (és így a biztosan új build kiszolgálásához)
indítsd újra a háttérszervert:

```powershell
powershell -ExecutionPolicy Bypass -File tank_game\tools\always_on\always_on_ctl.ps1 -Action restart
```

Ehhez kellenek a Godot 4.7.2 export-sablonjai (Godot szerkesztő → Editor → Manage Export Templates).

**Gellert („pattanás”) a páncél függvényében:**
- 70° fölött a lövedék mindig lepattan, kivéve, ha a kaliber a páncél háromszorosánál nagyobb (átfedés, overmatch).
- Alatta a lepattanás valószínűsége a páncél és a kaliber arányától függ: a vastag páncél már kb. 55°-tól
  pattinthat, a vékony csak 70° körül. Ha a kaliber a páncél kétszeresénél nagyobb, a határ 80°.
- A lepattant lövedék látványosan elrepül, és mást még eltalálhat.
- Az átütés-jelző célkör sárga vagy piros, ha gellert kockázata van.

## Fejlődés, kutatás és modulok

A teljes fejlődési rendszer a [docs/FEJLESZTESI_FA_TERV.md](docs/FEJLESZTESI_FA_TERV.md) alapján működik.
A játékosprofilt a `user://profile.json` tárolja (böngészőben az IndexedDB-ben marad meg).

- **Kezdőcsomag:** Pz.Kpfw. I, T-26, valamint a különleges Tiger I és T-34-85, alapmodulokkal. Kezdő ezüst: 20 000.
- **Két fa:** mindkét nemzetnél 1–3. szint; a következő tank kutatásához az előző tank **B tornyának**
  kikutatása kell. A tank kutatása XP-be, megvétele ezüstbe kerül (Pz II / BT-5: 4 500 XP és 45 000 ezüst,
  Pz III / T-28: 9 000 XP és 160 000 ezüst).
- **Modulok:** tankonként löveg (3), torony (2), motor (2) és lánctalp (2) választható. A Lánctalp B
  megköveteli a Torony B-t, a Löveg 3 csak a Torony B-be fér; a kikutatott modult ezüstért meg kell venni,
  de utána bármikor visszaszerelhető. A fejlesztett lánctalp csökkenti a mozgás közbeni szórást (Pz I B,
  Pz III B).
- **Megjelenés:** a választott torony és löveg a 3D-modellen is vált (a modell tartalmazza a változatokat).
- **Csata utáni jutalom:** tank-XP a sebzésből, segített és blokkolt sebzésből, kilövésekből és
  bázisvédelmi pontokból (győzelem ×1,5, döntetlen ×1,0, vereség ×0,8); a szabad XP a tank-XP 5%-a.
  Ezüst a sebzésből, kilövésekből és győzelemből; ebből levonódik a javítás (az elvesztett életerő
  szinttől függő szorzóval) és a lőszer. A különleges tankok ezüstbevétele ×1,25, javítása ×4.
- **Profil:** a terv `researched_tanks` listával egészült ki, mert a terv JSON-példája nem különböztette meg
  a kikutatott és a megvásárolt következő tankot. A `tanks` bejegyzések tartalmazzák az XP-t, a kikutatott
  és megvásárolt modulokat és az aktuális összeállítást.
- **Garázs:** a modulválasztó lenyíló menüben a zárolt modul lakatot és XP-árat, a kikutatott, de meg nem
  vett modul ezüstárat mutat; a kiválasztás a statisztikasávokon zöld/piros szegmensként jelzi a változást.
  A **Kutatás** fülön tank- és modulfa, megerősítő ablak, vásárlás; a különleges tankok aranykerettel.
- **Beállítások:** grafika, egér- és mesterlövész-érzékenység, fő/effekt/motor hangerő, játékosnév és
  élő előnézetes célkereszt-szerkesztő 3D-s tankos háttérrel (normál és mesterlövész nézet, külön mentett
  értékekkel).

## Irányítás

| | |
|---|---|
| W / S | előre / hátra |
| A / D | fordulás |
| Egér | célzás (a torony és a löveg a saját sebességével fordul utána) |
| Bal klikk | lövés |
| Jobb klikk (tartva) | torony rögzítése – szabadon körülnézhetsz |
| Shift vagy görgő | mesterlövész-nézet 2×/4×/8× nagyítással |
| Szóköz | fék |
| Tab | eredménytábla |
| Esc | szünet / vissza a garázsba |

## Mi van benne

- **Garázs**: felső sáv fülekkel (Garázs / Kutatás / Beállítások), jobb oldali statisztikapanel
  modulválasztókkal és +/- előnézettel, alsó tanksor a nyolc tankkal, **CSATA!**, **Szoba / barátok** és
  a csatabeállítások fogaskerék-menüje (csapatméret 3/5/7, bot-nehézség).
- **Pálya – „Kurszki sztyepp”**: 800×800 m domborzat (középen domb, északon falu fehér házakkal és romokkal,
  délen szakadék erdősávval, földutak), fák, bokrok, sziklák, szénakazlak, hullámzó fű, két bázis zászlóval.
  A fák és kerítések kidönthetők, ha nekik mész.
- **WoT-mechanikák**: célkör, ami mozgáskor kitágul és állva összeáll; páncélátütés a becsapódási szöggel
  (névleges páncél / cos szög, 5° normalizáció, 70° fölött gellert kap, 3× kaliber átfedés), ±25% átütés és sebzés;
  **átütés-jelző** (zöld/sárga/piros célkör az ellenfélen); páncélzónák (homlok/oldal/hátsó/tető, test/torony/pajzs);
  lánctalp-sérülés; felderítés látótávval és rálátással (a bokrok és fák takarnak); „hatodik érzék” lámpa;
  bázisfoglalás (találat lenullázza); győzelem kilövéssel vagy foglalással, 10 perces időkorlát.
- **Animációk**: a modellek *valódi lánctagjai* mozognak a lánctalp pályáján (kanyarban oldalanként eltérő
  sebességgel), a futógörgők, hajtó- és vezetőkerekek forognak, a test gyorsításkor/fékezéskor billen és követi
  a terepet, a torony és a löveg korlátozott sebességgel fordul, a cső lövéskor hátrasiklik, a test visszarúg.
  Torkolattűz (a Tigernél oldalra csapó torkolatfék-lángokkal), füst, felvert por, nyomjelző lövedék, szikrák,
  becsapódás, földtölcsér, kipufogófüst, por a lánctalpak mögött, robbanás, **lőszerraktár-robbanásnál
  lerepülő torony**, égő, füstölgő, megfeketedett roncs, kameraremegés.
- **HUD**: csapatpanel szintjelöléssel és rövid típuskóddal, életerő-csíkokkal, időzítő, minitérkép (látótáv-kör,
  utolsó ismert pozíciók), sérülés-panel, célkereszt-beállításokból rajzolt célzó, újratöltés-ív, találati
  üzenetek („Átütés!”, „Nem ütötte át!”, „Gellert kapott!”), lebegő sebzésszámok, nevek és életerő a tankok
  fölött, gyilkosság-napló, foglalási sáv, eredményképernyő a csata utáni XP- és ezüstelszámolással.
  Az irányítás-súgó az első három csatában jelenik meg, utána F1-re hívható elő.
- **Botok**: útkeresés (A*) három sávon, közös felderítés, a szerep szerinti viselkedés (nehéz: megáll és
  szögben áll; közepes: mozog és oldalaz; felderítő: távolról lő és visszavonul), bázisvédés és -foglalás,
  beragadás-kezelés, nehézségtől függő célzási hiba. A lobbiban a botok az emberi tankok átlagos szintjéhez
  igazodnak (±1), 70%-uk alapmodulokkal, 30%-uk fejlesztett modulokkal jön; különleges tankot csak akkor
  kapnak, ha ember is különlegessel játszik.
- **Hangok**: szintetizált motor (fordulatszámmal), lánccsörgés, lövés, átütés, gellert, robbanás, süvítés.

## Fájlok

A `tank_game/` mappán belül:

| | |
|---|---|
| `scripts/tank.gd` | harckocsi: mozgás, terepkövetés, célzás, lövés, sérülés, animációk |
| `scripts/shell.gd` | lövedék és páncélátütés |
| `scripts/battle.gd` | csata: környezet, csapatok, felderítés, bázisfoglalás, győzelem |
| `scripts/terrain.gd` | pályagenerátor, növényzet, falu, útkeresési rács, minitérkép |
| `scripts/ai_controller.gd`, `player_controller.gd`, `camera_rig.gd` | botok, játékos, kamera |
| `scripts/hud.gd`, `garage.gd`, `fx.gd`, `sounds.gd`, `game.gd` | HUD, garázs, effektek, hangok, beállítások |
| `scripts/tank_data.gd` | a nyolc tank és a moduljaik adattára (`TANK_BASE`, `MODULES`, árak) |
| `scripts/research_panel.gd`, `settings_panel.gd`, `crosshair*.gd`, `ui_style.gd` | kutatás- és beállításfül, célkereszt-rajzoló és közös felületi stílus |
| `scripts/stat_bar.gd`, `tank_glyph.gd`, `flag_icon.gd` | statisztikasáv, tankrajz a kártyákhoz, nemzeti ikon |
| `scripts/fx_pool.gd`, `perf_probe.gd` | effekt-/fénykészlet és a böngészős/asztali mérési napló |
| `assets/tanks/*` | a Blenderből exportált `.glb` modellek (teljes és távoli, egyszerűsített), sütött textúrák, `.json` leírók |
| `assets/sounds/*` | szintetizált hangeffektek |
| `scripts/net.gd`, `lobby.gd`, `web_server.gd` | többjátékos réteg, lobbi, beépített webszerver (JSON API, szobánkénti WebSocket-továbbítás) |
| `scripts/hub.gd`, `profile_store.gd` | központ: szobák indítása és listája, szerveroldali profilok |
| `scripts/api.gd`, `profile_screen.gd`, `rooms_panel.gd` | böngésző: központ-API, belépés / új profil, Szobák menü |
| `scripts/warmup.gd` | böngésző: csatatér- és shader-előkészítés a lobbiban |
| `tools/build_web.ps1`, `tools/webgl_patch.js`, `tools/web_perf.js` | böngészős build, WebGL-gyorsítás és opcionális böngészős mérés |
| `tools/always_on/` | állandó háttérszerver: felügyelő, telepítő, kezelő scriptek és rejtett indítók |
| `tools/dev_temp_room.bat` | fejlesztői, ideiglenes konzolablakos szoba (nem az állandó szerver) |
| `tests/` | headless regressziós és benchmark tesztek (a webes buildből kizárva) |
| `Szoba_letrehozasa.bat` | kompatibilitási indító: az owner webes klienst nyitja meg |

## Fejlesztői tesztkapcsolók

`-- --battle --autotest --botplayer --size=3 --timescale=6` (gyorsított botcsata),
`--view=side|front`, `--fire-at=8`, `--boom-at=6`, `--shot=<fájl.png> --shot-delay=<mp>` (képernyőkép, majd kilépés).
Fejlesztői felülethez: `--tab=garage|research|settings`, `--research-tank=<id>`, `--tank=<id>`,
`--no-profile` (nem ír profilt), `--profile=<útvonal>`, `--settings=<útvonal>`.

Központ (profilok + szobák): `--headless --path tank_game -- --hub --admin-token=<kód> --http-port=<port> --room-port-base=<port> --data-dir=<mappa> --max-rooms=<db> --no-ngrok --no-profile --public-url=<url>`.
A szobafolyamatokat a központ indítja (`--dedicated --no-web --room-id=... --ws-port=...`), kézzel nem kell.
Egyszobás szerver (régi mód, `tools/dev_temp_room.bat`): `--headless --path tank_game -- --dedicated --admin-token=<kód> --http-port=<port> --ws-port=<port> --no-ngrok --public-url=<url> --perf`;
automatikus csataindítás tesztekhez: `--host=<játékosszám> --startdelay=<mp>`.
Asztali kliens a központhoz (teszt): `-- --api-base=http://127.0.0.1:<port>`.
Böngészős URL-paraméterek: `?autojoin=1&bot=1&perf=1&q=0..2&shaderlog=1`.
Méréshez: `--perf --perf-skip=<mp> --bench=<mp> --seed=<szám>`, illetve böngészőben
`?battle&bot=1&q=2&perf=1&perf-skip=8&bench=20&seed=42`. A `perf-skip` a betöltés és az első
shader-fordítás utáni mérés kezdetét állítja be (a `bench` az ennyi ideig tartó mérés után lép ki).
A `nowebglfix=1` URL-paraméter kikapcsolja a WebGL-hívásokat
kerülő patchelést összehasonlító méréshez. Az effektek fényei csak a látható frustumon belül
kapnak fénykártyát.

A headless tesztek futtatása:

```powershell
godot --headless --path tank_game res://tests/test_sim.tscn -- --no-profile       # szimuláció/kliens egyezés és interpoláció
godot --headless --path tank_game res://tests/test_dedicated.tscn -- --no-profile # dedikált szerver látvány nélkül
godot --headless --path tank_game res://tests/test_pools.tscn -- --no-profile     # effekt- és hangkészlet
godot --headless --path tank_game res://tests/test_warmup.tscn -- --no-profile    # lobbi-warmup
godot --headless --path tank_game res://tests/test_frustum.tscn -- --no-profile   # fénykivágás
godot --headless --path tank_game res://tests/test_modules.tscn -- --no-profile   # moduladatok, modell/löveg egyezés
godot --headless --path tank_game res://tests/test_progression.tscn -- --no-profile # profil, kutatás, jutalom
godot --headless --path tank_game res://tests/test_settings.tscn -- --no-profile  # beállítás- és célkereszt-mentés
godot --headless --path tank_game res://tests/test_server_profile.tscn -- --no-profile  # szerverprofilok: fiók, jelszó, műveletek, mentés
```

## Korlátok

- Egy pálya; a csatában modulsérülés egyelőre csak a lánctalpat érinti. Futó csatába nem lehet becsatlakozni:
  aki közben érkezik, a lobbiban megvárja a következő kört.
- A felderítéssel segített sebzés a szövetséges látótáv + rálátás alapján közelített érték (a szövetséges
  látja a célpontot a találat pillanatában), a blokkolt sebzés a nem átütő találat névleges sebzése; a
  bázisvédelmi pont a foglalás csökkentéséért járó pontszám. A csata utáni elszámolás ezeket a közelítő
  értékeket használja.
- Többjátékosnál a tulajdonos gépe a szerver: ha lassú a netje, mindenkinél akadhat.
- Az állandó szerver csak bejelentkezett, ébren lévő gépen és internetkapcsolattal érhető el; alvás,
  kikapcsolás vagy logoff után a publikus link nem elérhető. A következő bejelentkezéskor a rendszer
  automatikusan újraindítja.
- A böngészős build első betöltése kb. 100 MB (a böngésző utána gyorsítótárazza). A Cloudflare gyors alagút
  linkje véletlenszerű, és az alagút újraindulásakor (például gépújraindítás után) megváltozik; ilyenkor az
  újat kell elküldeni. Az ngrok ingyenes csomagjának havi 1 GB-os kerete van.
- A publikus linket bárki megnyithatja, aki ismeri; a tulajdonosi (owner) belépéshez szükséges token csak
  a helyi `%LOCALAPPDATA%\Acelvihar\server.json` fájlban és az owner URL-ben van, a nyilvános linkben nem.
  Profilt bárki létrehozhat, aki a linket ismeri.
- A csatajutalmat a játékos böngészője számolja a szerver hiteles csatastatisztikájából, és küldi el a
  központnak; a központ ésszerű határok közé szorítja, és 20 másodpercenként legfeljebb egyet fogad el.
  Baráti körben ez elég; egy módosított klienssel ettől még lehetne csalni.
- Elfelejtett jelszó: a profil a `%LOCALAPPDATA%\Acelvihar\data\profiles\<azonosító>.json` fájlban van; új
  jelszót csak új profillal lehet kérni (vagy a fájl törlésével a név felszabadul).
- A böngészős verzió WebGL-lel (Compatibility renderer) fut, ezért ott nincs SSAO.
- Önálló `.exe` exportjához a Godot export-sablonjait le kell tölteni (Editor → Export).
- A hangok szintetizáltak, nem felvételek.
