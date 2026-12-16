# „Acélvihar” – mini tankos játék (World of Tanks-ihletésű) – TERV

## 1. Inspiráció: mitől „World of Tanks” a World of Tanks?

| WoT elem | Mit veszünk át |
|---|---|
| **Harmadik személyű kamera**, egér célzás, a torony és a löveg *késve* követi a célpontot | Kamera a tank körül forog, a torony saját forgási sebességgel fordul a kamera célpontja felé, a löveg emelkedési határokkal |
| **Lövegmarker + szóródási kör** (aiming circle), ami mozgásnál/toronyforgatásnál/lövés után kitágul, majd „összeáll” | Dinamikus célkör, a lövés iránya a körön belül véletlenszerű (Gauss-eloszlás) |
| **Mesterlövész-nézet** (Shift / görgő) | Shift vagy görgő: nagyítás a löveg vonalába |
| **Páncélátütés**: névleges páncél / cos(becsapódási szög), 5° normalizáció, **70° fölött gellert kap**, átütés és sebzés ±25%-os szórással, 3×-os kaliber átfedés (overmatch) | Pontosan így számolunk, a páncél zónákra bontva (homlok/oldal/hátsó/tető, torony és test külön) |
| **Üzenetek**: „Átütés!”, „Nem ütötte át!”, „Gellert kapott!”, „Kritikus találat” | Magyar nyelvű találati visszajelzések, sebzésszámok |
| **Felderítés (spotting)**: az ellenfél csak akkor látszik, ha valaki a csapatból látja (látótáv + rálátás), 50 m-en belül automatikus; **„hatodik érzék” lámpa**, ha minket felderítettek | Látótáv + sugárvetéses rálátás, el nem látott ellenfél nem jelenik meg; lámpa ikon |
| **Csapatpanel a képernyő tetején** (15 vs 15, életerő-sávok), **minitérkép**, **sérülés-panel**, **gyilkosság-napló** | 7 vs 7, felső csapatpanel, minitérkép, életerő, újratöltés, napló |
| **Győzelem**: minden ellenfél kilövése vagy a **bázis elfoglalása** (100 pont), a bázis foglalása megszakad találatra | Mindkét feltétel, bázisfoglalás-sáv |
| **Modulsérülés**: elszakadt lánctalp (mozgásképtelen, javítás) | Lánctalp-sérülés a futóműre mért találatnál, 8 s javítás |
| **Lőszerraktár-robbanás**, leszakadó torony, égő roncs | Kilövéskor esély rá, fizikai torony-repülés, tűz és füst |
| **Garázs**: forgó tank, statisztikák, „CSATA!” gomb | Garázs-menü a két tankkal |

Források: [Gunnery & Armor Penetration (WoT wiki)](https://wiki.wargaming.net/de/Gunnery_%26_Armor_Penetration_(WoT)),
[Overmatch, normalization and ricochet guide](https://blog.hyperx.com/article/5706/world-of-tanks-overmatch-normalization-and-ricochet-guide),
[How to survive – WoT newcomers' guide](https://worldoftanks.eu/en/content/guide/newcomers-guide/how_to_survive/),
[Tiger I – Tankopedia](https://worldoftanks.asia/en/tankopedia/529-G04_PzVI_Tiger_I),
[T-34-85 – Tankopedia](https://worldoftanks.eu/tankopedia/2561-R07_T-34-85).

## 2. A két játszható tank (kiegyensúlyozva)

| | Tiger I | T-34-85 |
|---|---|---|
| Modell | `claude_tiger/output/Tiger_I_Claude.blend` | `t34/output/T34_85_Model_1944_model_only.blend` |
| Életerő | 1500 | 1200 |
| Löveg | 8,8 cm KwK 36: 220 sebzés, 165 mm átütés, 6,6 s töltés, 810 m/s | 85 mm ZiS-S-53: 180 sebzés, 145 mm átütés, 4,3 s töltés, 800 m/s |
| Páncél (test eleje/oldal/hátul) | 100 / 80 / 80 mm, közel függőleges | 45 / 45 / 45 mm, **60°/40° döntéssel** |
| Torony (eleje/oldal/hátul) | 120 / 80 / 80 | 90 / 75 / 52 |
| Sebesség előre/hátra | 40 / 12 km/h | 54 / 16 km/h |
| Testforgás / toronyforgás | 26°/s / 24°/s | 42°/s / 40°/s |
| Löveg emelkedés | −8° … +15° | −5° … +22° |
| Látótáv | 380 m | 360 m |

A Tiger a páncélos, lassú „nehéz”, a T-34-85 a gyors, fordulékony, döntött páncélú közepes – pont úgy, mint a WoT-ban.

## 3. Pálya: „Kurszki sztyepp” (Prohorovka-hangulat)
- 800 × 800 m, ebből ~700 × 700 m játszható (piros határvonal).
- Procedurális domborzat: középen gerinc, nyugaton romos falu (házromok, kerítések), keleten szántóföld és dombok, szétszórt sziklák, fák, bokrok (fedezék).
- Két bázis zászlóval és foglalási körrel az átellenes oldalakon, kezdőpozíciók mögöttük.
- Égbolt, napfény, köd, hosszú árnyékok.

## 4. Animációk (a lényeg)
1. **Lánctalp**: a modellek *valódi, egyedi lánctagjai* mozognak a pályán, oldalanként a saját sebességgel (fordulásnál ellentétesen).
2. **Futógörgők, hajtó- és vezetőkerekek** forognak a megtett úttal arányosan.
3. **Felfüggesztés-imitáció**: gyorsításnál hátra, fékezésnél előre billen a test, kanyarban dől, lövéskor visszarúgás-billenés, terepkövetés (a test a talaj dőléséhez simul).
4. **Torony és löveg** sima, sebességkorlátos forgása/emelése; **lövegcső hátrasiklás** és visszatérés.
5. **Lövés**: torkolattűz (Tigernél oldalra csapó torkolatfék-lángok), fényvillanás, füstgyűrű, felvert por a tank körül, kameraremegés.
6. **Lövedék**: izzó nyomjelző.
7. **Becsapódás**: szikrák (nem ütötte át / gellert), robbanás + füst (átütés), földtölcsér-porfelhő (talaj).
8. **Mozgás**: por a lánctalpak mögött, kipufogófüst (gyorsításnál sűrűbb).
9. **Kilövés**: robbanás, tűzgolyó, esetenként **lőszerraktár-robbanás – a torony lerepül**, égő, füstölő, megfeketedett roncs.
10. **Hangok**: motor (fordulatszámmal változó hangmagasság), lövés, átütés, gellert, robbanás, lánccsörgés – szintetizálva.

## 5. Mesterséges intelligencia (botok)
- Rácsalapú útkeresés (A*) a domborzaton, akadálykerüléssel.
- Szerepek: előrenyomulás a bázis felé / felderített ellenfél támadása / fedezék és visszahúzódás kis életerőnél.
- Célzás a látott ellenfélre, lövés csak ha a célkör elég kicsi és a löveg ráfordult; gyengébb pontokra (oldal/hátul) igyekeznek, nehézségi szinttől függő hibával.

## 6. Technika
- **Motor:** Godot 4.7.2 (a gépen megvolt), GDScript, Forward+ renderelő.
- **Modellek:** Blender-szkript (`tank_game/tools/export_tank.py`) a két `.blend`-ből játékmodellt készít: alkatrészekre bontja (test, torony, löveg-pajzs, cső, egyes kerekek, egy lánctag), a procedurális anyagokat **textúrába süti** (Cycles bake), csökkenti a sokszögszámot, majd `.glb`-be és egy `.json` leíróba exportál (lánctalp-pálya, forgáspontok, kerekek).
- **Fizika:** CharacterBody3D tank, sugárvetéses terepkövetés; lövedék sugárvetéssel, ballisztikus pályán; páncél zónák a találati pont és normálvektor alapján.

## 7. Irányítás
| Gomb | Funkció |
|---|---|
| W/S | előre / hátra |
| A/D | fordulás |
| Egér | célzás (kamera + torony) |
| Bal klikk | lövés |
| Jobb klikk (tartva) | torony rögzítése, szabad körülnézés |
| Shift / görgő | mesterlövész-nézet, nagyítás |
| Tab | eredménytábla |
| Esc | szünet / vissza a garázsba |

## 8. Ütemterv
1. Modell-export pipeline (Blender → glb + json) mindkét tankra.
2. Godot projekt: tank-vezérlés, kamera, torony/löveg, lánctalp- és kerékanimáció.
3. Pálya-generátor, bázisok, kezdőpozíciók.
4. Lövés, ballisztika, páncél-számítás, effektek.
5. Botok, felderítés, győzelmi feltételek.
6. HUD, garázs-menü, hangok.
7. Tesztelés (automatikus fej nélküli futtatás + képernyőképek), finomhangolás.
