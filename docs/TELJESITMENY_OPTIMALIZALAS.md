# Böngészős teljesítmény-optimalizálás

Ez a jegyzet az Acélvihar böngészős teljesítménycsomagjának eredményeit és mérési módját
foglalja össze. A vezérelv: a **High** fokozat látványelemei nem változnak. Nem csökkentettük
a 3D felbontást, az árnyékok felbontását/távolságát, a fű sűrűségét vagy láthatóságát, a
részecskeszámokat, a fényeket, a textúrákat és a tankok modell-LOD-ját; nem lett kevesebb
fény-, füst- vagy robbanáseffekt sem. A csomag a felesleges munkát, az allokációkat és a
képkockacsúcsokat vette ki.

## Mitől lett gyorsabb

### Főszál és allokációk

- **Effektkészlet** (`scripts/fx_pool.gd`): az egyszeri füst-, szikra-, robbanás- és
  torkolattűz-emitterek nem lövéseknél jönnek létre, hanem receptenként egyszer; utána
  pozíciót és néhány futásidejű tulajdonságot kapnak. A készlet a csata/warmup jelenetéhez
  tartozik. A folyamatos emissziók (roncsfüst, fáklyás üst) változatlanok.
- **Fénykészlet és láthatósági kivágás**: a felvillanó fények újrahasznált `OmniLight3D`
  csomópontok, és amelyek hatótávolsága nem ér el egyetlen látható területet sem (a kamera
  frustumán kívül vannak), azok nem kapnak fénykártyát. A látható világítás változatlan.
- **Hangkészlet** (`scripts/sounds.gd`): a lövések, találatok és UI-hangok újrahasznosítják az
  `AudioStreamPlayer` / `AudioStreamPlayer3D` csomópontokat. A tankok folyamatos motor- és
  lánctalp-hangja továbbra is külön player.
- **HUD** (`scripts/hud.gd`): megszűntek a képkockánkénti `filter()`/lambda listák és a
  legtöbb ismételt szövegformázás; a statisztikák csak értékváltozáskor generálódnak. A HUD a
  szünetmenü alatt nem rajzolódik újra. A célzójel továbbra is minden renderelt képkockán
  frissül.
- **Raycast-újrahasználat**: a kamera és a HUD célzása, a tankok látótáv-ellenőrzése és a
  lövedékek nem hoznak létre új lekérdezési objektumot és kizáráslistát minden alkalommal.
  A FPS-mérőszámlálók csak `--perf`/`?perf=1` mellett futnak.
- **Rejtett tankok**: ködben nem látszó ellenségnél a hálózati/szimulációs állapot és a
  hallható hang tovább él, de nem készül vizuális póz, nem íródnak a lánctalp/kerekek
  MultiMesh-pufferei és nem emittereznek a részecskék. A test szöghelyzete az ütközési
  testek miatt továbbra is frissül, tehát a rejtett tank találata nem avul el; felbukkanáskor
  a póz egy lépésben beáll.

### Renderelés

- A statikus kellékek és a lombkoronák MultiMesh-kötegeinek térbeli cellamérete 270/200 m-ről
  400/400 m-re nőtt. Ugyanazok a hálók, anyagok és példányszámok, kevesebb draw call és
  kevesebb árnyékpassz. A `--batchstats` szerint a kötegelési csoportok száma 89-ről 55-re
  csökkent.
- A csata és a lobbi warmup ugyanazt az effektkatalógust (`FX.warm_steps`) használja,
  beleértve a T-34 fékes nélküli torkolattüzet és a nagyobb robbanást is. Egy új effekt nem
  tud véletlenül kimaradni a shader-előkészítésből.
- A fa-/bokor-LOD, a fű, az árnyékbeállítások, az MSAA/FXAA, a glow, a köd és a textúrák
  érintetlenek.

### Dedikált szerver

- A `--dedicated` folyamat a `Net.dedicated` alapján szimulációs módban indul. A terep nem
  épít hálót, anyagokat, füveket, kötegeket vagy minitérképet; a tankok nem hoznak létre
  mesh-, MultiMesh-, részecske- vagy hangcsomópontot. A láthatatlan, csak pozíciót tartó
  csomópontok ugyanazokat a pivotokat és ütközési alakzatokat használják, így a célzás, a
  torkolat, a páncélzónák és az ütközések a klienssel megegyezően működnek.
- A páncélzat konvex ütközési alakzatai tankonként egyszer készülnek el, és a típus összes
  példánya megosztja őket.
- A headless teszt (`tests/test_dedicated.tscn`) ellenőrzi, hogy a szerveren nincs
  `GeometryInstance3D`, de a négy tanknak megvan mind a három ütközőtestje.

### Többjátékos

- A snapshot protokollja 4-es verzió: a fejléc `[idő, visszaszámláló, foglalás0, foglalás1,
  sorszám]`, utána tankonként változatlanul 12 mező. A régi és az új kliens
  protokollverzió-eltérés miatt nem léphet be egymás szobájába. (A v1.2.0 óta a protokoll
  verziója 5: a loadout és a csata végi statisztika miatt; a snapshot fejléc változatlan.)
- A távoli tankok mintái a **szerver szimulációs idejével** érkeznek, fix méretű
  gyűrűpufferbe. A kliens saját lejátszási ideje nem a csomagok megérkezési idejéhez
  igazodik: egy sima óra halad, amelyet minden snapshot a „legújabb minta mínusz
  jittertartalék” felé húz. A tartalék a mért csomagintervallum-ingadozásból 100–200 ms
  között változik. Csomagkiesésnél rövid, sebesség alapú előrejelzés van; fülváltás vagy
  hosszú szünet után a kliens nem pörgeti fel a régi mintákat, hanem egyszer beáll.
- A csomag-feldolgozás nem hoz létre tankonként szótárakat és listákat.

### Böngészős build

- A `tools/webgl_patch.js` továbbra is a nagy teljesítményű GPU-t kéri és kiküszöböli a
  képkockánkénti két blokkoló WebGL-hívást. Új szinkronhívást csak trace alapján szabad
  hozzáadni; ilyen most nem történt. A patchelés `?nowebglfix` kapcsolóval kikapcsolható
  összehasonlító méréshez.
- Szoftveres WebGL (SwiftShader/llvmpipe) esetén figyelmeztetés jelenik meg; WebGL-kontextus
  elvesztésekor a játék érthető üzenetet és újratöltési utat ad.
- A `tools/web_perf.js` csak `?perf` mellett fut, és a valódi `requestAnimationFrame`-
  intervallumokat, a hosszú főszálas feladatokat és a JS-halmazt naplózza. A
  `window.__acelPerfReset()` nullázza a gyűjtést például a betöltés utáni méréshez.
- A webes build nem tartalmazza a `tests/` mappát.
- A böngésző továbbra is egyszálas (nincs SharedArrayBuffer/threads). A WebGL-hívások és a
  játéklogika nagy része így is a főszálon maradna, a kereszt-origin izoláció pedig a
  megosztott ngrok-linket törné.

## Mérés

### Környezet

- Windows, Godot 4.7.2, Compatibility renderer.
- Videokártya: NVIDIA GeForce GTX 1650 Ti; a böngésző ANGLE D3D11-en, valódi GPU-n futott
  (nem SwiftShader).
- Böngésző: Chrome 159, headless mód, 1600×900-es ablak, High fokozat, 7 vs 7, a helyi tankot
  bot vezette, hogy a mérés ne igényeljen kézi inputot.
- A böngészős URL:
  `?battle&bot=1&q=2&perf=1&perf-skip=8&bench=20&seed=42`. A `perf-skip` a betöltés és az
  első shader-fordítás utáni mérést kezdi; a `bench` ennyi mérés után kilép.

### Eredmények

Böngésző, a stabil, előmelegített szakasz utolsó 5 másodperces ablaka:

| Mérőszám | Érték |
|---|---|
| átlagos FPS | 74,6 (a kijelző 75 Hz-e a plafon) |
| p95 / p99 keretidő | 13,64 / 13,64 ms |
| 1%-os alsó FPS | 62,6 |
| engine process / physics | 5,6 / 5,7 ms |
| draw call / primitív | 221 / 1,42 M |

A teljes 20 másodperces mérés négy 5 másodperces ablaka: 70,1 → 75,0 → 73,7 → 74,6 FPS. Az
első ablakban még volt egy 30,5 ms-os p99 csúcs (a betöltés utáni utólagos munkák), a
következő kettőben 13,3–18,3 ms, a záró ablakban 13,64 ms. A `BROWSER_PERF` teljes, a
betöltést is tartalmazó naplója 26,7 ms p99-et és 40,1 ms maximumot mutat; ezek a
betöltés/első shader-fordítás alatti csúcsok, nem a stabil játéké.

Asztali, vsync nélküli összehasonlítás ugyanazzal a seedelt 7v7 forgatókönyvvel (12 s,
`--novsync`):

| | korábbi kód | optimalizált kód |
|---|---|---|
| átlagos FPS a három 5 s-os ablakban | 127,8 / 145,8 / 166,1 | 180,3 / 187,1 / 216,9 |
| utolsó ablak p99 keretideje | 9,77 ms | 8,33 ms |
| utolsó ablak draw callja | 317 | 265 |

Ezek egyetlen összehasonlító futás számait mutatják; a játékmenet seedelt, de a valós
csatákban a látott tankok száma és az effektek időzítése így is változó. A tartós, 60 FPS
feletti állapot mindkét mérésben a betöltés utáni ablakokban állt be.

### Hogyan lehet megismételni

Headless tesztek (a Godot 4.7.2 konzolváltozatával):

```powershell
godot --headless --path tank_game res://tests/test_sim.tscn
godot --headless --path tank_game res://tests/test_dedicated.tscn
godot --headless --path tank_game res://tests/test_pools.tscn
godot --headless --path tank_game res://tests/test_warmup.tscn
godot --headless --path tank_game res://tests/test_frustum.tscn
```

Szerver-benchmark:

```powershell
godot --headless --path tank_game res://tests/bench_server.tscn -- --perf --perf-skip=3 --bench=15
```

Asztali mérés:

```powershell
godot --path tank_game --rendering-method gl_compatibility -- --battle --autotest --size=7 --perf --perf-skip=5 --bench=12 --seed=7 --fire-at=6 --fire-at=9
```

Böngészős mérés (a build kiszolgálása után): nyisd meg
`http://localhost:8060/?battle&bot=1&q=2&perf=1&perf-skip=8&bench=20&seed=42` címet, és
nézd a konzolt (`PERF2 ...`, `BROWSER_PERF ...`). A build a
`tank_game/tools/build_web.ps1` futtatásával készül.

## Amit szándékosan nem tettünk be

- **A HUD teljes statikus/dinamikus rétegre bontása.** A HUD költsége a mérésekben
  1,2–1,8 ms körül maradt; a rétegek szétválasztása a rajzolási sorrendet (markerek a
  panelek fölött/alatt) kockázatosan változtatná. Az allokációk és a szünet alatti
  újrarajzolás viszont megszűntek. Ez jó következő jelölt.
- **A felderítés és a botok gondolkodásának időbeni szétdarabolása.** A dedikált szerver
  `process` ideje a mérésekben 0,4–0,8 ms/frame körül volt; a szűk keresztmetszet a
  fizika és maga a játékmenet. Egy szétosztott felderítő ütemezés látható késleltetést és
  nehezen tesztelhető viselkedést hozott volna csekély nyereségért.
- **Az anyagok példányonkénti színre olvasztása.** A statikus anyagok már megosztottak;
  a további olvasztás színkezelési eltérést okozhatott volna. A draw call-csökkenést a
  nagyobb kötegek adták.
- **Új WebGL-monkeypatch-ek.** A meglévő két szinkronhívás-kerülés mellett csak olyan
  új wrap kerülhet be, amelyet GPU-trace igazol; ilyen most nem volt.
- **Szálak a böngészőben.** A fenti okok miatt nem cél.

## Korlátok

- A fenti FPS-értékek a megadott gépre és 75 Hz-es kijelzőre érvényesek. Gyengébb
  integrált GPU-n vagy 4K/high-DPI felbontáson a 60 FPS nem garantálható a látvány
  csökkentése nélkül; ilyenkor a High beállítások változatlanul maradnak, és a döntést
  külön, választható opciókra kell bízni.
- A fenti böngészős és asztali számok egy-egy mérésből származnak; a valós többjátékos
  terhelést a hálózat és a szerver más gépen futása is befolyásolja.
