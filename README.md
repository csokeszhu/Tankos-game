# Acélvihar v1.2.0 – mini World of Tanks-szerű játék (Godot 4.7)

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
- A szobához **ngrok**: <https://ngrok.com/download>, telepítés után `ngrok config add-authtoken <token>`.
- A kész böngészős build a repóban van (`web_build/`), a Godot export-sablonjai csak akkor kellenek, ha a
  játékkódot módosítod és újra kell építeni.

A mappák:

| | |
|---|---|
| `tank_game/` | a Godot-projekt: szkriptek, modellek, hangok, indítók |
| `web_build/` | a böngészős build, ezt szolgálja ki a szoba szervere |

## Indítás – böngészőből (ajánlott)

Dupla katt: [`tank_game/Szoba_letrehozasa.bat`](tank_game/Szoba_letrehozasa.bat). Első indításkor a Godot
1–2 percig importálja a játék fájljait, utána gyors.

- A gépeden egy konzolablakban elindul a szoba szervere grafika nélkül, könnyített módban
  (a szerver nem építi fel a látványvilágot, tankvizuálokat, részecskéket és hangokat), és elindul az ngrok is.
- A böngésző magától megnyílik **hostként** (`http://localhost:8060/?admin=...`). Ezt a linket ne add tovább:
  aki ezzel lép be, az a host.
- Ugyanebből a böngészőablakból egyjátékos csatát is indíthatsz a botok ellen (garázs → **CSATA!**).
- A szoba megszüntetéséhez zárd be a konzolablakot.

Akinél a szobát létrehozzák, annál fut a szerver, és ő a host. Ha egy barátod akar szobát nyitni, ő is ezt a
`.bat`-ot indítja a saját gépén. Ehhez kell neki ez a mappa és a Godot a `%USERPROFILE%\Godot` mappában.

Az asztali Godot-kliens ([`tank_game/Inditas.bat`](tank_game/Inditas.bat)) továbbra is működik, de már nincs rá szükség.

## Többjátékos mód

**Host (aki a szobát létrehozta):**
1. A lobbi tetején megjelenik a **meghívó link** (`https://....ngrok-free.app/`). A **Link másolása**
   gombbal küldd el a barátaidnak.
2. Ha mindenki **KÉSZ**, nyomd meg a **CSATA INDÍTÁSA** gombot. A szabad helyeket botok töltik ki
   (1 vs 1-től 7 vs 7-ig állítható), a botok nehézsége is állítható.

**Barátok:** megnyitják a linket a böngészőben (Chrome, Edge vagy Firefox), és a játék betölt (kb. 100 MB).
Ezután a **BELÉPÉS A SZOBÁBA** gombbal bejutnak a lobbiba, ahol tankot és csapatot választanak, majd **KÉSZ**.
Az ngrok ingyenes linkjénél az első megnyitáskor egy figyelmeztető oldal jön: **Visit Site**.
A böngésző megjegyzi a nevet, a grafikai beállítást, a célkeresztet és a teljes játékosprofilt (kutatások,
modulok, ezüst, XP). A saját tankot és moduljait a lobbi alsó sávjában is állíthatod.

Egér: kattints egyszer a játéktérre, ekkor a böngésző befogja a kurzort. Az Esc elengedi, és megnyitja a menüt.

**Hogyan működik:**
- A host gépén futó szerver vezérli a csatát: botok, lövedékek, találat, sérülés, felderítés, bázisfoglalás.
- Mindenki a saját tankját a saját gépén vezeti, így az irányítás késleltetés nélküli.
- A többi tank 20 Hz-es, szerveridő-bélyeges állapotfrissítésből, simítva (interpolálva) mozog; a
  protokollverzió 5, ezért a szoba minden résztvevőjének azonos build kell.
- A szerver egyetlen porton (8060) szolgálja ki a böngészős buildet, és a `/ws` WebSocket-forgalmat is ezen a
  porton továbbítja a játékszervernek (9080). Ezért elég **egy** `ngrok http 8060` alagút.
- Ha egy játékos kilép, a tankját egy bot veszi át. Ha a host bezárja a böngészőt, a szoba megmarad, és
  ő a host linkkel visszaléphet. A konzolablak bezárásával a szoba megszűnik.
- Ha az ngrok nem indul el magától, indítsd el kézzel egy terminálban:
  ```powershell
  ngrok http 8060
  ```
  A játék magától megtalálja a linket.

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

A build a `web_build` mappába kerül, a szerver innen szolgálja ki. A böngésző magától észreveszi az új
buildet. Ehhez kellenek a Godot 4.7.2 export-sablonjai (Godot szerkesztő → Editor → Manage Export Templates).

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
| `scripts/net.gd`, `lobby.gd`, `web_server.gd` | többjátékos réteg, lobbi, beépített webszerver |
| `scripts/warmup.gd` | böngésző: csatatér- és shader-előkészítés a lobbiban |
| `tools/build_web.ps1`, `tools/webgl_patch.js`, `tools/web_perf.js` | böngészős build, WebGL-gyorsítás és opcionális böngészős mérés |
| `tests/` | headless regressziós és benchmark tesztek (a webes buildből kizárva) |
| `Szoba_letrehozasa.bat` | szoba indítása: háttérszerver + ngrok + böngésző hostként |

## Fejlesztői tesztkapcsolók

`-- --battle --autotest --botplayer --size=3 --timescale=6` (gyorsított botcsata),
`--view=side|front`, `--fire-at=8`, `--boom-at=6`, `--shot=<fájl.png> --shot-delay=<mp>` (képernyőkép, majd kilépés).
Fejlesztői felülethez: `--tab=garage|research|settings`, `--research-tank=<id>`, `--tank=<id>`,
`--no-profile` (nem ír profilt), `--profile=<útvonal>`, `--settings=<útvonal>`.

Szerver: `--headless --path tank_game -- --dedicated --admin-token=<kód> --http-port=<port> --ws-port=<port> --no-ngrok --perf`;
automatikus csataindítás tesztekhez: `--host=<játékosszám> --startdelay=<mp>`.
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
```

## Korlátok

- Egy pálya; a csatában modulsérülés egyelőre csak a lánctalpat érinti. Futó csatába nem lehet becsatlakozni:
  aki közben érkezik, a lobbiban megvárja a következő kört.
- A felderítéssel segített sebzés a szövetséges látótáv + rálátás alapján közelített érték (a szövetséges
  látja a célpontot a találat pillanatában), a blokkolt sebzés a nem átütő találat névleges sebzése; a
  bázisvédelmi pont a foglalás csökkentéséért járó pontszám. A csata utáni elszámolás ezeket a közelítő
  értékeket használja.
- Többjátékosnál a host gépe a szerver: ha lassú a netje, mindenkinél akadhat.
- Az ngrok ingyenes csomagjának havi adatforgalmi kerete van; a nyolc tank textúráival a böngészős
  build betöltése kb. 100 MB.
- A böngészős verzió WebGL-lel (Compatibility renderer) fut, ezért ott nincs SSAO.
- Önálló `.exe` exportjához a Godot export-sablonjait le kell tölteni (Editor → Export).
- A hangok szintetizáltak, nem felvételek.
