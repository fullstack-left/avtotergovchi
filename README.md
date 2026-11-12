# Avto Tergovchi

Navkent degan to'qima o'zbek shahrida yo'l-patrul xizmati inspektori bo'lib ishlaydigan
ochiq dunyoli 3D o'yin. Ko'chada qoidabuzarlikni aniqlaysan, qochganni quvasan,
yo'l-transport hodisalarini tergov qilasan va otangning o'n ikki yil oldingi "baxtsiz
hodisasi" ortidagi haqiqatni ochasan.

**Holat:** B0 bosqichi tayyor (2026-11-12) — Navkent "Eski shahar" tumani kod bilan
quriladi, patrul mashinasida haydash, shahar harakati, svetoforlar, HUD, menyu ishlaydi.
Keyingisi: B1 (qoidabuzarlikni qayd etish va to'xtatish).

## Ishga tushirish

- `Boshlash.cmd` — menyu; `Boshlash.cmd patrol` — to'g'ri patrulga.
- Boshqaruv (klaviatura): W/S — gaz/tormoz, A/D — rul, F — mayoqcha, G — sirena,
  C — kamera, Q/E — burilish chiroqlari, Esc — pauza.
- Godot Avtodromdan olinadi: `Desktop/avtodrom/tools/godot/`.

## Kod tuzilishi (game/)

| Papka | Mazmuni |
|---|---|
| `src/city/` | `RoadNetwork` (yo'l grafi → chorrahalar, kvartallar, qatorlar), `CityBuilder` (meshlar, bo'laklar, to'qnashuv), `BlockBuilder` (binolar), `TreeKit`, `SignalController`, svetofor, belgilar |
| `src/traffic/` | `TrafficSystem` — AI mashinalar (svetofor, ustunlik qoidasi, masofa) |
| `src/patrol/` | `ConductMonitor` — o'yinchining o'z haydashi (intizom) |
| `src/game/` | `patrol.gd` — patrul sahnasi |
| `src/vehicle/` | Avtodromdan: `Car` (C++ fizika), kamera, ko'zgular; `PoliceLights` |
| `src/ui/` | `PatrolHud`, `CityMinimap`, `MainMenu`, pauza va sozlamalar |
| `src/autoload/` | sozlamalar, tillar, yuklash ekrani, shader isitish, `Session` |
| `data/city/navkent.json` | shahar xaritasi (`pipeline/city/navkent_map.py` yozadi) |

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

1. Odam va mashina modellarini topish (`docs/10-model-sorovi.md`).
2. B1: qoidabuzarlik generatori, "Qayd" tugmasi, to'xtatish, hujjat, bayonnoma.
3. Haqiqiy telefonda unumdorlikni o'lchash (kompyuterdagi taqlid: `--touch` + OpenGL).
4. `docs/09-texnik-reja.md` oxiridagi ochiq qarorlar.

## Claude skillari

`.claude/skills/` ichida: `avto-tergovchi` (loyiha tartibi), `oyin-dizayni` (mexanika
loyihalash), `ish-dizayni` (tergov ishi yozish), `ssenariy-yozish` (missiya va dialog).
