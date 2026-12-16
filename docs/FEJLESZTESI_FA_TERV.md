# Fejlesztési fák, modulok, felület és célkereszt – részletes terv

Állapot: **megvalósítva (v1.2.0)**. A 3D-modellek és a játékrendszerek is elkészültek.
Ez a dokumentum a [PROGRESSZIO_TERV.md](PROGRESSZIO_TERV.md) konkrét változata; a megvalósítás
részleteit és eltéréseit a [9. szakasz](#9-megvalósítási-jegyzetek) foglalja össze.

**Döntések:**
- két nemzet, egyenként 3 tank az 1–3. szinten;
- feloldás XP-vel és ezüsttel;
- a lövegek és a tornyok a tankon is látszanak;
- a Tiger I és a T-34-85 különleges tank: a fán kívül van, mindenkinek kezdettől megvan;
- nincs szintkorlát a párosításban.

---

## 1. A két fa

```
 NÉMETORSZÁG                                 SZOVJETUNIÓ

 [1] Pz.Kpfw. I  (kezdő)                     [1] T-26  (kezdő)
        │  kutatás: 4 500 XP                        │  kutatás: 4 500 XP
        ▼  vétel: 45 000 ezüst                      ▼  vétel: 45 000 ezüst
 [2] Pz.Kpfw. II                             [2] BT-5
        │  kutatás: 9 000 XP                        │  kutatás: 9 000 XP
        ▼  vétel: 160 000 ezüst                     ▼  vétel: 160 000 ezüst
 [3] Pz.Kpfw. III                            [3] T-28

 ─────────────── KÜLÖNLEGES (fán kívül, kezdettől megvan) ───────────────
 ★ Tiger I (nehéz)                            ★ T-34-85 (közepes)
```

- **Feltételek:** a következő tank kutatásához ki kell kutatni az előző tank **jobb tornyát**. Így a fa a „B” tornyon át folytatódik, ahogy a WoT-ban.
- **Kezdőcsomag:** a két kezdő tank (Pz I, T-26) és a két különleges tank (Tiger I, T-34-85) az első indítástól megvan, alapmodulokkal.

---

## 2. Modulrendszer

Minden fás tanknak négy modulhelye van. A különleges tankoknak nincs moduljuk: eleve a mostani, teljesen kifejlesztett állapotban vannak.

| Hely | Változatok | Mit állít |
|---|---|---|
| **Löveg** | 3 (1 = alap) | sebzés, átütés, kaliber, töltési idő, lövedéksebesség, célzási idő, szóródás, hátrasiklás, hang, **csőmodell** |
| **Torony** | 2 (A = alap) | toronypáncél, toronyforgás, látótáv, +életerő, **toronymodell** |
| **Motor** | 2 | végsebesség, gyorsulás, motorhang magassága |
| **Lánctalp** | 2 | testfordulás, mozgás közbeni szóródás, teherbírás |

**Kutatási lánc tankonként:**

```
   Löveg 2 ─────────────────────────────┐
   Motor B                              │ (független)
   Lánctalp B ──► Torony B ──► Löveg 3  │
                      └──────► következő tank kutatása
```

- A **Torony B** megköveteli a **Lánctalp B**-t (teherbírás).
- A **Löveg 3** csak a **Torony B**-be fér.
- Egy kikutatott modult ezüstért meg kell venni. A régi modul a raktárban marad, bármikor visszaszerelhető.

---

## 3. Tankok és statisztikák

A skála ugyanaz, mint a mostani játékban, ahol a Tiger I: 1500 hp, 220 sebzés, 165 mm átütés.
A mezőnevek a `Game.TANK_BASE` / `Game.MODULES` táblákéi.

**Jelölések:**
- *dmg*: sebzés;
- *pen*: átütés (mm);
- *rel*: töltési idő (s);
- *v₀*: lövedéksebesség (m/s);
- *aim*: célzási idő (s);
- *disp*: szóródás (m, 100 m-en);
- *rec*: hátrasiklás.

A páncél sorrendje: elöl / oldalt / hátul / tető (mm).

**Gépágyúk:** a géppuskák és a 2 cm-es gépágyúk egy „sorozatot” lőnek, egy lövésnyi sebzéssel. A rövid töltési idő jelzi a sorozatlövést. Tárral működő lövegrendszer később jöhet.

### 3.1 Pz.Kpfw. I (Németország, 1. szint, gyors felderítő)
Az 1934-es kiképző harckocsi két géppuskával. A Wehrmacht első sorozatgyártott tankja volt, Lengyelországban és Franciaországban harcolt.

| | Ausf. A torony (alap) | Ausf. B torony |
|---|---|---|
| hp | 260 | 290 |
| toronypáncél | 13/13/13/8 | 13/13/13/8 |
| toronyforgás | 44 °/s | 50 °/s |
| látótáv | 270 m | 290 m |
| modell | lapos tető, két géppuska | magasabb kupola, Breda-löveg nyílás |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 2× 7,92 mm MG 13 (alap) | 30 | 18 | 8 | 1,1 | 800 | 1,5 | 0,50 | 0,03 | A, B |
| 2 cm KwK 30 L/55 | 45 | 28 | 20 | 1,9 | 830 | 1,7 | 0,46 | 0,06 | A, B |
| 2 cm Breda 35 | 50 | 36 | 20 | 2,1 | 840 | 1,7 | 0,44 | 0,06 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | Krupp M 305: 40 km/h, gyorsulás 2,6 | Maybach NL 38 TR: 46 km/h, gyorsulás 3,2 |
| Lánctalp | Ausf. A: 40 °/s | Ausf. B: 46 °/s, mozgás közbeni szóródás −10% |

Testpáncél: 13/13/13/8. Hátramenet: 14 km/h. Lövegemelés: −10°/+20°.

### 3.2 Pz.Kpfw. II (Németország, 2. szint, könnyű)
Az 1936-os könnyű harckocsi 2 cm-es gépágyúval, az 1939–41-es hadjáratok gerince.

| | Ausf. c torony (alap) | Ausf. F torony |
|---|---|---|
| hp | 420 | 460 |
| toronypáncél | 15/15/15/10 | 30/15/15/10 |
| toronyforgás | 38 °/s | 42 °/s |
| látótáv | 300 m | 320 m |
| modell | egyenes homlok, kis kupola | vastagabb homlok, parancsnoki kupola, 3,7 cm-es pajzs |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 2 cm KwK 30 L/55 (alap) | 50 | 30 | 20 | 1,7 | 830 | 1,7 | 0,45 | 0,06 | A, B |
| 2 cm KwK 38 L/55 | 55 | 40 | 20 | 1,6 | 900 | 1,6 | 0,42 | 0,06 | A, B |
| 3,7 cm KwK 36 L/46,5 | 70 | 56 | 37 | 2,6 | 745 | 1,9 | 0,40 | 0,12 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | Maybach HL 62 TR: 40 km/h, gyorsulás 2,6 | Maybach HL 66 P: 44 km/h, gyorsulás 3,0 |
| Lánctalp | Ausf. c: 38 °/s | Ausf. F: 44 °/s |

Testpáncél: 30/15/15/10 (Ausf. F homlok). Hátramenet: 15 km/h. Lövegemelés: −9°/+20°.

### 3.3 Pz.Kpfw. III (Németország, 3. szint, közepes)
A háromfős toronnyal és torziós rugózással a háború egyik legfontosabb német közepes harckocsija.

| | Ausf. E torony (alap) | Ausf. J torony |
|---|---|---|
| hp | 660 | 720 |
| toronypáncél | 30/30/30/10 | 57/30/30/10 (térközös lövegpajzs) |
| toronyforgás | 32 °/s | 36 °/s |
| látótáv | 330 m | 350 m |
| modell | korai torony, belső lövegpajzs | hosszú csőhöz külső lövegpajzs, vastagabb homlok |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 3,7 cm KwK 36 L/46,5 (alap) | 70 | 58 | 37 | 2,4 | 745 | 1,9 | 0,38 | 0,12 | A, B |
| 5 cm KwK 38 L/42 | 100 | 70 | 50 | 3,2 | 685 | 2,0 | 0,40 | 0,18 | A, B |
| 5 cm KwK 39 L/60 | 100 | 90 | 50 | 3,4 | 835 | 2,0 | 0,36 | 0,20 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | Maybach HL 120 TR: 40 km/h, gyorsulás 2,4 | HL 120 TRM: 42 km/h, gyorsulás 2,9 |
| Lánctalp | Ausf. E (38 cm): 36 °/s | Ausf. J (40 cm): 40 °/s, mozgás közbeni szóródás −10% |

Testpáncél: 30/30/21/16. Hátramenet: 13 km/h. Lövegemelés: −10°/+20°.

### 3.4 T-26 (Szovjetunió, 1. szint, könnyű)
A Vickers 6 tonnás licencváltozata, az 1930-as évek legnagyobb számban gyártott tankja. Harcolt Spanyolországban, Finnországban és 1941-ben.

| | 1933-as hengeres torony (alap) | 1937-es kúpos torony |
|---|---|---|
| hp | 280 | 310 |
| toronypáncél | 15/15/15/10 | 20/20/15/10 |
| toronyforgás | 32 °/s | 36 °/s |
| látótáv | 280 m | 300 m |
| modell | hengeres torony, kerettel | kúpos, döntött falú torony |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 37 mm B-3 (5K) (alap) | 45 | 30 | 37 | 2,0 | 820 | 1,8 | 0,44 | 0,10 | A, B |
| 45 mm 20K 1932 | 55 | 38 | 45 | 2,6 | 760 | 1,9 | 0,43 | 0,14 | A, B |
| 45 mm 20K 1938 | 55 | 44 | 45 | 2,4 | 760 | 1,8 | 0,40 | 0,14 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | GAZ T-26: 30 km/h, gyorsulás 2,0 | T-26 erősített: 33 km/h, gyorsulás 2,4 |
| Lánctalp | 1933: 34 °/s | 1939-es megerősített: 38 °/s |

Testpáncél: 15/15/15/10. Hátramenet: 10 km/h. Lövegemelés: −6°/+22°.

### 3.5 BT-5 (Szovjetunió, 2. szint, gyors felderítő)
A Christie-féle „gyorstank”: nagy futógörgők, nagyon gyors, vékony páncél. Hátul van a hajtókerék, elöl a vezetőkerék.

| | BT-5 torony (alap) | BT-5 erősített torony |
|---|---|---|
| hp | 400 | 440 |
| toronypáncél | 13/13/13/10 | 20/15/13/10 |
| toronyforgás | 36 °/s | 40 °/s |
| látótáv | 290 m | 310 m |
| modell | hengeres, lőréses | magasabb, hátsó géppuska-gömbbel, vastagabb pajzs |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 45 mm 20K 1932 (alap) | 60 | 42 | 45 | 2,5 | 760 | 1,9 | 0,42 | 0,14 | A, B |
| 45 mm 20K 1934 | 60 | 50 | 45 | 2,3 | 760 | 1,8 | 0,40 | 0,14 | A, B |
| 76 mm KT-28 | 140 | 38 | 76 | 5,5 | 380 | 2,4 | 0,55 | 0,22 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | M-5: 52 km/h, gyorsulás 3,4 | M-17T: 58 km/h, gyorsulás 4,0 |
| Lánctalp | BT-5: 40 °/s | BT-5 erősített: 46 °/s |

Testpáncél: 13/13/10/10. Hátramenet: 18 km/h. Lövegemelés: −8°/+25°.

### 3.6 T-28 (Szovjetunió, 3. szint, közepes)
A háromtornyos közepes harckocsi: egy 76 mm-es főtorony és két géppuskás mellékköpönyeg. Hosszú, sok görgőjű, oldalszoknyás futóművel.

| | 1934-es elliptikus torony (alap) | 1940-es kúpos torony |
|---|---|---|
| hp | 700 | 760 |
| toronypáncél | 20/20/20/15 | 50/20/20/15 |
| toronyforgás | 30 °/s | 34 °/s |
| látótáv | 340 m | 360 m |
| modell | elliptikus, keretantennás | kúpos, vastag homlok |

| Löveg | dmg | pen | kaliber | rel | v₀ | aim | disp | rec | torony |
|---|---|---|---|---|---|---|---|---|---|
| 76 mm KT-28 (alap) | 140 | 40 | 76 | 5,0 | 380 | 2,4 | 0,52 | 0,22 | A, B |
| 76 mm L-10 | 140 | 68 | 76 | 4,6 | 555 | 2,2 | 0,45 | 0,26 | A, B |
| 57 mm ZiS-4 | 95 | 98 | 57 | 3,0 | 990 | 2,0 | 0,34 | 0,18 | csak B |

| Modul | Alap | Fejlesztett |
|---|---|---|
| Motor | M-17L: 40 km/h, gyorsulás 2,0 | M-17T: 43 km/h, gyorsulás 2,4 |
| Lánctalp | T-28: 28 °/s | T-28 erősített: 32 °/s |

Testpáncél: 30/20/20/10. Hátramenet: 12 km/h. Lövegemelés: −6°/+25°.

### 3.7 Különleges tankok
A **Tiger I** és a **T-34-85** a mostani statisztikáival marad (`Game.TANK_BASE`), modul nélkül.
- Ezüstszorzó ×1,25, mint a WoT prémium tankjainál.
- Javítási szorzó ×4: a különleges tankkal nyerni sokat lehet, de vesztes csatában drágább.
- A játékos döntése szerint nincs szintkorlát, ezért egy Pz I is kerülhet Tigris ellen. A lobbiban a tankok neve mellett a szintjük is látszik (I, II, III, ★).

---

## 4. XP és ezüst

### 4.1 Csata utáni jutalom
- **Tank-XP** = 60 + 0,6 × okozott sebzés + 0,3 × felderítéssel segített sebzés + 0,1 × blokkolt sebzés + 20 × kilövés + 3 × bázisvédő pont.
  - győzelemnél ×1,5;
  - döntetlennél ×1,0;
  - vereségnél ×0,8.
- **Szabad XP:** a tank-XP 5%-a.
- **Ezüst bevétel** = 1 000 + 1,5 × okozott sebzés + 250 × kilövés + (győzelem esetén) 2 500. Különleges tankkal ×1,25.
- **Ezüst kiadás:**
  - javítás = az elvesztett életerő × szorzó (1. szint ×1, 2. szint ×1,5, 3. szint ×2, különleges ×4);
  - lőszer = a kilőtt lövések száma × ár (1. szint 5, 2. szint 10, 3. szint 20, különleges 60).
- **Kezdő ezüst:** 20 000.

**Várható átlag csatánként:**

| Szint | XP | Ezüst (nettó) |
|---|---|---|
| 1. | ~280 | ~3 000 |
| 2. | ~400 | ~4 000 |
| 3. | ~550 | ~5 500 |

### 4.2 Árak

| | 1. szint (Pz I, T-26) | 2. szint (Pz II, BT-5) | 3. szint (Pz III, T-28) |
|---|---|---|---|
| Löveg 2 | 900 XP / 3 000 | 1 800 XP / 8 000 | 3 000 XP / 18 000 |
| Lánctalp B | 700 XP / 2 000 | 1 400 XP / 5 000 | 2 500 XP / 12 000 |
| Motor B | 800 XP / 2 500 | 1 600 XP / 6 500 | 2 800 XP / 15 000 |
| Torony B | 1 200 XP / 4 000 | 2 200 XP / 10 000 | 3 800 XP / 24 000 |
| Löveg 3 | 1 500 XP / 6 000 | 2 800 XP / 15 000 | 4 500 XP / 35 000 |
| **Következő tank** | 4 500 XP / 45 000 | 9 000 XP / 160 000 | – |

Ebből körülbelül:
- egy modul 3–6 csata;
- egy szint minden modullal és a következő tankkal együtt kb. 35–40 csata.

A szabad XP bármelyik kutatásra fordítható.

---

## 5. Mentés és hálózat

`user://profile.json` (böngészőben IndexedDB-ben marad meg, mint most a `settings.cfg`):

```json
{
  "version": 1,
  "silver": 20000,
  "free_xp": 0,
  "tanks": {
    "pz1":  {"owned": true, "xp": 0, "researched": ["gun1","turretA","engineA","tracksA"],
             "bought": ["gun1","turretA","engineA","tracksA"],
             "loadout": {"gun": "gun1", "turret": "turretA", "engine": "engineA", "tracks": "tracksA"}},
    "tiger": {"owned": true, "xp": 0}
  },
  "stats": {"battles": 0, "wins": 0}
}
```

**Az adatmodell felbontása:**
- `Game.TANKS` → `Game.TANK_BASE` (közös adatok: modell, test, páncél, nemzet, szint) + `Game.MODULES[tank_id]`. A modul a felülírt mezőket tartalmazza, a csőmodell csomópontjával és a torkolat pozíciójával együtt.
- `Game.build_spec(tank_id, loadout) -> Dictionary`: összefésüli a kettőt. A `Tank.setup` (`scripts/tank.gd`) a kész szótárt kapja, így a csatakód többi része változatlan marad.
- A `Tank._build_visual` a `loadout` alapján jeleníti meg a megfelelő `Turret` / `Turret_2` és `Barrel` / `Barrel_2` / `Barrel_3` csomópontot (a többit törli). A `.json` `modules` része adja a torony- és lövegforgáspontokat és a torkolatot.

**Többjátékos mód:**
- A lobbi `players[id]` és a csata `slot` kiegészül a `loadout`-tal (`net.gd` `_request("loadout", …)`).
- A host ellenőrzi, hogy a modulok egymással érvényesek-e (például a Löveg 3 csak a B toronnyal).
- A jutalmat mindenki maga számolja a host által küldött csatastatisztikából (`end` esemény + tankonkénti sebzés, kilövés, felderítés).

**Botok:**
- a lobbiban lévő emberi tankok átlagos szintjéhez választanak tankot (±1);
- 70%-ban alapmodulokkal, 30%-ban fejlesztettekkel;
- a különleges tankok közül csak akkor, ha ember is különlegessel jön.

**Viselkedés (`ai_controller.gd`):** most `spec.id`-ra ágazik el. Helyette a tank `role` mezője dönt:
- `heavy`: megáll és szögben áll;
- `medium`: mozgásban marad, oldalaz;
- `scout`: gyorsan felderít, nagy távolságból lő, visszavonul.

---

## 6. Letisztult felület

Közös stílus mindenhol:
- **Színek:** egyetlen panelszín (sötét grafit, 85% átlátszóság), egy kiemelőszín (a mostani arany), egy jó (zöld) és egy rossz (vörös) szín.
- **Betűméretek:** 3 lépcső: cím 28, szöveg 16, apró 13.
- **Rácsosztás:** 8 px-es egység, 6 px-es lekerekítés, keretvonal helyett finom árnyék.
- **Ikonok:** nemzet- és szintikonok (I, II, III, ★) mindenhol, ahol tank szerepel.

### 6.1 Garázs (a mostani négy szétszórt panel helyett)
```
┌────────────────────────────────────────────────────────────────────────────┐
│ ACÉLVIHAR   [Garázs] [Kutatás] [Beállítások]         ◈ 20 000   ✦ 1 250 XP │  ← felső sáv
├────────────────────────────────────────────────────────────────────────────┤
│                                                     ┌─────────────────────┐│
│                                                     │ Pz.Kpfw. III  ·  III ││
│                (forgótányér, tank)                   │ Életerő      ▇▇▇▇▇▁ ││
│                                                     │ Átütés       ▇▇▇▁▁▁ ││
│                                                     │ ...                 ││
│                                                     │ MODULOK             ││
│                                                     │ [Löveg 2 ▾][Torony▾]││
│                                                     │ [Motor ▾] [Lánc ▾]  ││
│                                                     └─────────────────────┘│
│                         [   CSATA!   ]  [ Szoba / barátok ]                │
├────────────────────────────────────────────────────────────────────────────┤
│ [I Pz I] [II Pz II] [III Pz III] [★ Tiger I]   [I T-26] [II BT-5] [III T-28] [★ T-34-85] │ ← tanksor
└────────────────────────────────────────────────────────────────────────────┘
```
- **Modulválasztás:**
  - a modulválasztó lenyíló menü a statisztika-változás (+/−) előnézetével;
  - a nem kikutatott modul lakattal és XP-árral jelenik meg;
  - a kikutatott, de meg nem vett modul ezüstárral.
- **Statisztikasávok:** a kiválasztott modul hatása zöld vagy piros szegmensként látszik a sávon (a mostani `_bar` bővítése, `garage.gd`).
- **Csatabeállítások:** a csapatméret és a bot-nehézség a „CSATA!” gomb melletti kis fogaskerék-menübe kerül.

### 6.2 Kutatás fül
- Két oszlop (német, szovjet). A csomópontok kártyák: tankrajz, név, szint, állapot (kikutatva / megvéve / zárolva).
- A tankkártyára kattintva megjelenik a modulfa (a 2. pont kutatási lánca) nyilakkal és XP-árakkal.
- Kutatásnál megerősítő ablak („Kikutatod 900 XP-ért?”), majd vásárlás ezüstért.
- A különleges tankok külön sorban jelennek meg, aranykerettel.

### 6.3 Beállítások fül
- **Grafika:** a mostani 3 fokozat.
- **Egér:** érzékenység, mesterlövész-érzékenység.
- **Hang:** fő hangerő, effektek, motor.
- **Célkereszt** (7. pont).
- **Név.**

### 6.4 Lobbi
- Két csapatoszlop, soronként egy játékos: nemzeti ikon, szint, tanknév, modulok rövid jele, KÉSZ pipa.
- A saját beállítások (tank, modul, csapatváltás) egy sávban a lista alatt.
- A meghívó link összecsukható dobozban.
- A chat egysoros előnézetben, kattintásra nyílik ki.

### 6.5 Csata (HUD)
- **Lent középen:** az irányítás-súgó csak az első 3 csatában, utána egy F1-gombos emlékeztető.
- **Bal alsó panel:** életerő, sebesség, töltés, modulsérülés-ikonok (a jövőbeli modulsérüléshez).
- **Felső csapatpanel:** kisebb, szint-ikonokkal.
- **Átlátszóság:** minden panel félig átlátszó; találatnál a vörös villanás a képernyő szélén marad.

---

## 7. Célkereszt-beállítás

A Beállítások fül „Célkereszt” részén két alfül van: **Normál nézet** és **Mesterlövész-nézet**. Mindkettőnek saját értékkészlete van, élő előnézettel: egy kis 3D-s jelenet egy célzott tankkal, ahol a szóródási kör lassan összehúzódik és kitágul.

| Beállítás | Értékek | Alapérték (normál / mesterlövész) |
|---|---|---|
| **Forma** | kör, kereszt, pont, V-alak (chevron), kör + kereszt | kör + kereszt / kereszt |
| **Szín** | színválasztó + 6 gyors szín (fehér, zöld, cián, sárga, piros, rózsaszín) | fehér / zöld |
| **Átütésjelző színezés** | be/ki: a forma zöld, sárga vagy piros lesz az átütési esély szerint (a mostani `_pen_color`) | be / be |
| **Méret** | 50–200% | 100% |
| **Vonalvastagság** | 1–4 px | 2 px |
| **Átlátszóság** | 20–100% | 90% |
| **Középpont** | be/ki, méret 1–6 px | be, 2 px |
| **Szóródási kör** | teljes, szaggatott, csak sarkok (4 ív), ki | teljes / csak sarkok |
| **Szóródási kör színe** | a célkereszt színe vagy saját szín | célkereszt színe |
| **Töltésjelző ív** | be/ki, a szóródási körön vagy a célkereszt alatt | be |
| **Távolságkijelzés** | be/ki | ki / be |

**Megvalósítás:**
- A `hud.gd` `_draw_gun_marker` és `_draw_sniper` a rajzolást egy `Crosshair` segédre bízza (`scripts/crosshair.gd`, `draw(canvas, center, radius, reload_frac, color)`). Ugyanez rajzolja a Beállítások előnézetét is.
- A mentés helye a `settings.cfg` `[crosshair_normal]` és `[crosshair_sniper]` része (`Game.save_settings` bővítése).
- „Alaphelyzet” gomb mindkét alfülön.

---

## 8. 3D-modellek (elkészült)

A hat új tank a `tank_game/assets/tanks/<id>/` mappában van. Minden tankhoz tartozik:
- egy `.glb` az összes modulváltozattal;
- egy egyszerűsített távoli `_lite.glb`;
- egy `.json`, a `modules` résszel.

| id | Tank | Tornyok | Csövek | Futómű |
|---|---|---|---|---|
| `pz1` | Pz.Kpfw. I | Ausf. A, Ausf. B | MG 13 iker, 2 cm KwK 30, 2 cm Breda | 4 görgő + földre ért vezetőkerék, 3 felső görgő |
| `pz2` | Pz.Kpfw. II | Ausf. c, Ausf. F | 2 cm KwK 30, 2 cm KwK 38, 3,7 cm KwK 36 | 5 nagy görgő laprugón, 4 felső görgő |
| `pz3` | Pz.Kpfw. III | Ausf. E, Ausf. J | 3,7 cm, 5 cm L/42, 5 cm L/60 | 6 görgő torziós rúdon, 3 felső görgő |
| `t26` | T-26 | 1933 hengeres, 1937 kúpos | 37 mm B-3, 45 mm 1932, 45 mm 1938 | 8 kis görgő forgóvázakban, 4 felső görgő |
| `bt5` | BT-5 | alap, erősített | 45 mm 1932, 45 mm 1934, 76 mm KT-28 | 4 nagy Christie-görgő, hátsó hajtókerék |
| `t28` | T-28 | 1934, 1940 kúpos | 76 mm KT-28, 76 mm L-10, 57 mm ZiS-4 | 12 kis görgő, oldalszoknya, felső görgők |

**A modellek csomópontjai:**
- `Hull`;
- `Turret` és `Turret_2`, mindegyik saját `Mantlet` / `Mantlet_2` lövegpajzzsal;
- `Barrel`, `Barrel_2`, `Barrel_3`;
- kerekek (`W_<fajta>_<oldal>_<n>`, a fajta: `road`, `sprocket`, `idler`, `roller`);
- `Link`.

A sziluettek valódi, méretarányos rajzokról mért méretekből készültek. A forrásokat és a mért adatokat lásd:
[MODELL_REFERENCIAK.md](MODELL_REFERENCIAK.md).

A modulfa a v1.2.0-ban elkészült: a `_2` / `_3` változatok közül a kiválasztott torony és löveg marad
meg; a garázsban mind a hat új tank és a két különleges tank elérhető.

---

## 9. Megvalósítási jegyzetek

- **Adatmodell:** a régi `Game.TANKS` helyét a `scripts/tank_data.gd` `TANK_BASE` / `MODULES` táblái és a
  `Game.build_spec(tank_id, loadout)` vették át. A `Tank` a kész specifikációt és a loadoutot kapja; a
  modellben a kiválasztott `Turret` / `Turret_2` és `Barrel` / `Barrel_2` / `Barrel_3` csomópont marad meg.
- **Szerepek:** `heavy` = Tiger I; `medium` = Pz II, Pz III, T-26, T-28, T-34-85; `scout` = Pz I, BT-5.
  A Pz II és a T-26 megjelenített szerepe „könnyű harckocsi”, a botok mégis a közepes viselkedést kapják.
- **Profil:** a terv mintájához képest `researched_tanks` lista és mind a nyolc tank bejegyzése szerepel a
  `tanks` szótárban; a kikutatott és megvásárolt állapotot a `researched` / `bought` listák, a felszerelést a
  `loadout` tárolja. A szabad XP-t a kutatás előbb a tank saját XP-jéből, majd a szabad XP-ből fogyasztja.
- **Jutalom:** a 4.1 képletei szerint számolódik. A felderítéssel segített sebzés közelítése: az a szövetséges,
  aki a találat pillanatában látótávon belül és rálátással látja a célpontot, megkapja a sebzést. A blokkolt
  sebzés a nem átütő találat névleges sebzése. A bázisvédelmi pont a foglalás csökkentéséért járó darab
  (nem százalékpont). A szabad XP 5%-a kerekítve kerül jóváírásra.
- **Hálózat:** a loadout a regisztrációban és a lobbiban is utazik, a host ellenőrzi a modulok
  kompatibilitását; az `end` esemény tankonkénti statisztikát küld (sebzés, segített és blokkolt sebzés,
  kilövés, lövések, bázisvédelmi pont, HP). Ez és a loadout miatt a protokollverzió 5. A botok tankja és
  moduljai a lobbi emberi tankjainak átlagához igazodnak.
- **Felület:** a garázs, a kutatás, a beállítások és a lobbi a 6. szakasz elrendezését követi. A
  célkereszt-szerkesztő élő előnézetének háttere egy külön `SubViewport`-ban renderelt T-34-es jelenet
  (a célkereszt rajzolásához ugyanaz a `crosshair.gd` szolgál, mint a csatában).
- **Betűkészlet:** a webes export alapértelmezett betűkészlete nem tartalmazza a ★, 🔒, ⚙, ✔ és nyíl
  glyphokat (a böngésző négyzetet rajzol helyettük), ezért a felület ezek helyett olvasható ASCII jelöléseket
  használ (csillag helyett `*`, zárolt helyett `×`, a fogaskerék-menü helyett „Beáll.” gomb, a nyilak
  `>`/`v`/`->` alakban). A szintek (I, II, III) és a tanktípus-rövidítések megmaradnak.
- **Ami még nem része a csatamechanikának:** a modulsérülés a csatában egyelőre csak a lánctalpat érinti,
  és a lánctalp „teherbírása” nincs külön harci statisztikaként bevezetve; a modulfa kutatása és a
  megjelenő torony/löveg viszont teljes.

## 10. Megvalósítási sorrend (a fejlesztés során követett lépések)

1. **Adatmodell:** `TANK_BASE` + `MODULES` + `build_spec`. A hat új tank bekerül a `Game`-be, a modulváltozatok megjelenítése a `Tank._build_visual`-ban.
2. **Profil:** `user://profile.json` olvasás és írás, a kezdőcsomaggal.
3. **Csata utáni jutalom:** csatastatisztika gyűjtése (felderítéssel segített és blokkolt sebzés), XP- és ezüstképernyő.
4. **Új garázs:** felső sáv, fülek, jobb oldali panel modulválasztóval, tanksor.
5. **Kutatás fül:** fa, kutatás és vásárlás.
6. **Beállítások fül + célkereszt** (`crosshair.gd`, előnézet).
7. **Lobbi és hálózat:** a `loadout` a lobbiba és a slotba, a botok szintválasztása, `role`-alapú gépi viselkedés.
8. **Letisztult HUD.**
9. **Egyensúlyozás:** gyorsított botcsaták szintenként (`--botplayer --timescale=6`); cél: azonos szinten 45–55% győzelem.
10. **Web build és többjátékos teszt** böngészőben.
