# Avto Tergovchi

Navkent degan to'qima o'zbek shahrida yo'l-patrul xizmati inspektori bo'lib ishlaydigan
ochiq dunyoli 3D o'yin. Ko'chada qoidabuzarlikni aniqlaysan, qochganni quvasan,
yo'l-transport hodisalarini tergov qilasan va otangning o'n ikki yil oldingi "baxtsiz
hodisasi" ortidagi haqiqatni ochasan.

**Holat (2026-11-12):** B0 + B1 tayyor.
- **Dunyo:** Navkent "Eski shahar" + 11 km **Tolzor yo'li** (shakli real Urganch–Qo'shko'pir
  yo'lidan, OpenStreetMap) + Tolzor shaharchasi; yo'l bo'yida 3 qishloq, kanallar, dalalar,
  YPX posti, metan shoxobchasi, bekatlar, qo'zg'almas radarlar.
- **Ish:** qo'l radari va "Qayd", kameralar va Markaz ratsiyasi, to'xtatish signali, qochish
  va ta'qib, mashinadan tushish, hujjat tekshiruvi, pora taklifi, dalilga asoslangan qaror.
- **Odamlar:** piyodalar (zebradan o'tadi, mashinalar yo'l beradi), bekatdagilar, postdagi
  inspektorlar; o'yinchi piyoda yuradi (vaqtinchalik protsedur modellar).
- **Martaba:** pul, unvon, asboblar do'koni, xizmat daftari (saqlanadi).

## Ishga tushirish

- `Boshlash.cmd` — menyu; `Boshlash.cmd patrol` — to'g'ri patrulga.
- Android: `export/android/avto-tergovchi.apk` (buyruqlar — `avto-tergovchi` skilida).
- Haydash: W/S — gaz/tormoz, A/D — rul, Q/E — burilish chiroqlari, V — kamera, Esc — pauza.
- Patrul: F — mayoqcha, Z — sirena, Y — radar, X — qayd, T — to'xtatish signali,
  Enter — mashinadan tushish / o'tirish, E — hujjatlarni so'rash (piyoda).
- Piyoda: W A S D — yurish, Shift — yugurish, sichqonchaning o'ng tugmasi — kamera.
- Telefonda hammasi ekrandagi tugmalar va joystik bilan.
- Godot Avtodromdan olinadi: `Desktop/avtodrom/tools/godot/`.

## Kod tuzilishi (game/)

| Papka | Mazmuni |
|---|---|
| `src/city/` | `RoadNetwork` (yo'l grafi → chorrahalar, kvartallar, qatorlar), `CityBuilder` (meshlar, bo'laklar, to'qnashuv), `BlockBuilder` (binolar), `TreeKit`, `SignalController`, svetofor, belgilar |
| `src/traffic/` | `TrafficSystem` — AI mashinalar (svetofor, ustunlik qoidasi, masofa) |
| `src/city/rural_builder.gd` | Shahar tashqarisi: dalalar, kanallar, qishloqlar, post, metan, radarlar, belgilar |
| `src/patrol/` | `ConductMonitor` (o'z haydashi), `PatrolDirector` (radar, kamera, to'xtatish, ta'qib, qaror), `DriverFacts` |
| `src/people/` | `PersonKit` (protsedur odam + shader animatsiya), `PedestrianSystem`, `PlayerWalker` |
| `src/game/` | `patrol.gd` — patrul sahnasi |
| `src/vehicle/` | Avtodromdan: `Car` (C++ fizika), kamera, ko'zgular; `PoliceLights` |
| `src/ui/` | `PatrolHud`, `PatrolUI` (radar, tugmalar, ratsiya), `StopPanel`, `CareerPanel`, `CityMinimap`, `MainMenu` |
| `src/autoload/` | sozlamalar, tillar, yuklash ekrani, shader isitish, `Session`, `Profile` (martaba) |
| `data/city/region.json` | viloyat xaritasi (`pipeline/city/region_map.py`; shahar qismi `navkent_map.py`) |

Tekshiruvlar va yordamchi buyruqlar: `.claude/skills/avto-tergovchi/SKILL.md`.

## Hujjatlar

| № | Hujjat | Mazmuni |
|---|---|---|
| 00 | [Tadqiqot](docs/00-tadqiqot.md) | O'yinlar qanday tuziladi, janr saboqlari, O'zbekiston reali, 12 qoida |
| 01 | [Konsepsiya](docs/01-konsepsiya.md) | O'yin nima, beshta ustun, auditoriya, atamalar |
| 02 | [Dunyo va qahramonlar](docs/02-dunyo-va-qahramonlar.md) | Navkent, 6 tuman, barcha qahramonlar |
| 03 | [Ssenariy](docs/03-ssenariy.md) | Muqaddima, 5 bob, 30 missiya, 11 tanlov, 4 yakun |
| 04 | [Geympley tizimlari](docs/04-geympley-tizimlari.md) | Patrul, to'xtatish, ta'qib, tergov, qidiruv, kuzatuv |
| 05 | [Iqtisod va rivojlanish](docs/05-iqtisod-va-rivojlanish.md) | So'm, tanga, asboblar, mashinalar, unvonlar, ko'nikmalar |
| 06 | [Interfeys](docs/06-interfeys.md) | Ekranlar, planshet, boshqaruv |
| 07 | [Yon ishlar katalogi](docs/07-yon-ishlar-katalogi.md) | 24 yon ish, 22 YTH andozasi, patrul voqealari |
| 08 | [3D modellar ro'yxati](docs/08-3d-modellar-royxati.md) | Nima kerak, qaysi tartibda, qanday talablar bilan |
| 09 | [Texnik reja](docs/09-texnik-reja.md) | Avtodromdan nima olinadi, yangi tizimlar, bosqichlar |
| 10 | [Model so'rovi](docs/10-model-sorovi.md) | Hozir qaysi 3D modellar kerak, qayerdan topish, talablar |

## Qisqacha

- **Janr:** ochiq dunyoli patrul simulyatori + detektiv + hikoya.
- **Platforma:** Android, brauzer, Windows (Godot 4.7.2 + C++, Avtodrom asosida).
- **Hikoya:** 10–14 soat; yon ishlar bilan 25+ soat.
- **Uch faoliyat:** patrul (~45 %), ta'qib va qidiruv (~25 %), tergov (~30 %).
- **Mavzu:** "Birinchi ellik ming — eng qimmat pul."

## Keyingi qadamlar

1. Odam va mashina modellarini topish (`docs/10-model-sorovi.md`) — protsedur odamlar o'rniga.
2. B2: navbat (smena) tuzilishi va natija ekrani, qizil chiroq / quvib o'tish qaydi, YTH ishi.
3. Haqiqiy telefonda unumdorlikni o'lchash (kompyuterdagi taqlid: `--touch` + OpenGL).
4. `docs/09-texnik-reja.md` oxiridagi ochiq qarorlar.

## Claude skillari

`.claude/skills/` ichida: `avto-tergovchi` (loyiha tartibi), `oyin-dizayni` (mexanika
loyihalash), `ish-dizayni` (tergov ishi yozish), `ssenariy-yozish` (missiya va dialog).
