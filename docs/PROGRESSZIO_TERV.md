# Progresszió – terv (még nincs megvalósítva)

Cél: a World of Tanks-hoz hasonló hosszú távú motiváció: tapasztalat (XP), játékbeli pénz (ezüst),
technológiai fa nemzetenként, modulfejlesztések, felszerelés, legénység. Úgy kell felépíteni, hogy
böngészőben és többjátékos módban is működjön, és ne törje meg a meglévő csatarendszert.

## 1. Erőforrások

| Erőforrás | Honnan jön | Mire megy |
|---|---|---|
| **Tank-XP** (harckocsinként külön) | csata végén: sebzés, felderítés, blokkolt páncél, kilövés, bázisvédés, győzelmi szorzó | az adott tank moduljainak és a következő tanknak a kutatása |
| **Szabad XP** | a tank-XP 5%-a minden csata után | bármelyik tank kutatására, gyorsításra |
| **Ezüst** (játékbeli pénz) | csata végén: alap + sebzés + kilövés + győzelem, mínusz javítás és lőszer | tankok és modulok megvétele, felszerelés, lőszer, javítás |
| **Legénységi XP** | a tank-XP-vel együtt | legénységi képességek (lásd 5.) |

Javasolt képletek (kiindulásnak, finomhangolandó):
- **XP:**
  - csata-XP = 0,25 × okozott sebzés + 0,1 × felderítés utáni sebzés + 0,05 × blokkolt sebzés + 15 × kilövés + 2 × bázisvédő pont;
  - győzelemnél ×1,5, botok elleni csatában ×0,8.
- **Ezüst:**
  - bevétel = 2 × okozott sebzés + 300 × kilövés + (győzelem esetén) 4000;
  - költség = javítás (az elvesztett életerő × tankfüggő szorzó) + kilőtt lőszer darabára.
- **Szintenkénti cél:** az átlagos játékos ~6–8 csatával kutassa ki a következő modult, és ~15–25 csatával a következő tankot.

## 2. Technológiai fa (két nemzet, I–VII. szint)

A meglévő két modell a csúcs (VI–VII. szint), alatta egyszerűbb, kisebb tankok jönnek. Mindegyiket
ugyanazzal a Blender → játék exporttal kell elkészíteni.

**Német ág:** Pz. II (II.) → Pz. III Ausf. J (III.) → Pz. IV Ausf. F2 (IV.) → Pz. IV Ausf. H (V.) →
**Tiger I** korai, „stock” állapot: rövidebb látótáv, gyengébb motor (VI.) → **Tiger I** teljesen
kifejlesztett (VII. szinten, mint jelenleg), később Tiger II elágazás.

**Szovjet ág:** T-60 (II.) → T-70 (III.) → T-34/76 1941 (IV.) → T-34/76 1943 (V.) →
**T-34-85** 1944 (VI.), mellékágon KV-1 → KV-85 (nehéz ág).

Mellékágak később: önjáró lövegek (StuG III, SU-85), amelyekhez saját játékstílus és új gépi
viselkedés is kell.

## 3. Modulok (tankonként kutatható és megvehető)

| Modul | Hatás | Példa (Tiger I) |
|---|---|---|
| **Löveg** | átütés, sebzés, töltési idő, szóródás, célzási idő | 8,8 cm KwK 36 (alap) → javított lőszerrel; alternatíva: 7,5 cm KwK 42 L/70 (gyorsabb, pontosabb, kisebb sebzés) |
| **Torony** | toronypáncél, forgási sebesség, látótáv | korai (dobkupola) → késői (öntött kupola: +20 m látótáv) |
| **Motor** | teljesítmény → gyorsulás, végsebesség | Maybach HL 210 → HL 230 |
| **Futómű/lánctalp** | fordulási sebesség, terepjáró képesség, teherbírás (nehezebb löveghez szükséges) | gumiabroncsos → acélkerekes futógörgők (+10% fordulás) |
| **Rádió** | felderítési adatok megosztási távolsága (a csapattársak látta ellenfelek megjelenítése) | FuG 5 → FuG 5 + FuG 2 |

Megvalósítás:
- A `Game.TANKS` adatszerkezetet szétbontjuk alap tankra és modulokra.
- A csatában használt értékeket egy függvény számolja: alap + modulok + felszerelés + legénység.
- A modulok lehetőleg látszódjanak is: a 7,5 cm-es löveg más csőmodell, a késői torony másik kupola.
  Ez a Blender-exportban a „Barrel” és a „Cupola” alkatrész cseréje.

## 4. Felszerelés és fogyóeszközök

**Felszerelés:** tankonként 3 hely, megvehető és cserélhető.
- Töltőgép (−10% töltés), szellőzés (+5% minden), bevonatos optika (+10% látótáv).
- Javított futómű, álcaháló (álló helyzetben nehezebb észrevenni), lövegstabilizátor (mozgás közben kisebb szóródás).

**Fogyóeszközök:** 3 hely, csatánként egyszer, egy gombbal használható.
- Javítókészlet (lánctalp vagy modul azonnal), elsősegély (legénységi sérülés), tűzoltó készülék.
- Ehhez a sérülési rendszert ki kell bővíteni:
  - **modulsérülés:** motor, lőszerraktár, löveg, megfigyelőeszközök;
  - **legénységi sérülés:** parancsnok, irányzó, töltő, vezető;
  - **tűz** (motortalálatnál).

  A páncélzóna-számítás már megvan, a találati ponthoz kell egy belső modultérkép (dobozok a tankon belül).

## 5. Legénység
- Tankonként 4–5 fős legénység saját XP-vel, 100%-os alapképességgel. Tankváltásnál átképzés kell, ami ezüstbe kerül.
- Képességek 100% után: javítás, álcázás, tűzoltás, valamint tankos „hatodik érzék”. Ez utóbbi most mindenkinek jár; a progresszióban parancsnoki képesség lesz.

## 6. Játékmenet-kapcsolatok
- **Párosítás:** a botok szintje a játékos(ok) szintjéhez igazodik (±1 szint), hogy a kezdő tankok ne a Tigrisek ellen menjenek.
- **Többjátékos:**
  - minden játékos profilja a saját gépén/böngészőjében él (`user://profile.json`, böngészőben IndexedDB);
  - a host csak a tank konfigurációját kapja meg a lobbiban (tank + modulok + felszerelés);
  - csata után mindenki maga számolja ki a saját jutalmát a host által küldött csatastatisztikából;
  - csalásvédelem baráti körben nem cél, de a host ellenőrzi, hogy a konfiguráció érvényes-e.
- **Csata utáni képernyő:** XP és ezüst bontásban (sebzés, felderítés, blokkolás, kilövés), ahogy a WoT-ban.
- **Garázs bővítése:**
  - „Kutatás” fül: technológiai fa csomópontokkal, nyilakkal, XP-árakkal;
  - „Modulok” fül: a kiválasztott tank moduljai;
  - „Felszerelés” fül;
  - ezüst- és XP-kijelző a felső sávban.

## 7. Ütemezés (javasolt sorrend)
1. **Profil és mentés:** XP és ezüst számolása a meglévő két tankkal, csata utáni jutalomképernyő.
2. **Modulok a meglévő két tankra:** két „stock” → „elit” állapot a statisztikákban, kutatás és vásárlás a garázsban.
3. **Felszerelés és fogyóeszközök** a modulsérüléssel együtt (motor, lőszerraktár, tűz).
4. **Új tankok modellezése** (Blender-szkriptek, egy tank ≈ egy nagyobb munkamenet), a technológiai fa feltöltése.
5. **Legénység és képességek.**
6. **Szintfüggő párosítás és egyensúlyozás,** sok gyorsított botcsata-szimulációval mérve (a meglévő `--botplayer --timescale` tesztkapcsolókkal).
