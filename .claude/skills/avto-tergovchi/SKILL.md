---
name: avto-tergovchi
description: Avto Tergovchi (Navkent shahrida YPX inspektori haqidagi ochiq dunyoli patrul-tergov o'yini) loyihasida ishlash tartibi — hujjatlar xaritasi, o'zgarmas qoidalar, kanon (ismlar, joylar, atamalar) va o'zgartirish kiritish tartibi. Shu repozitoriyda istalgan vazifa (ssenariy, dizayn, kod, model, balans) boshlanganda ishlating.
---

# Avto Tergovchi — ish tartibi

Holat: **B0 + B1 tayyor** (viloyat xaritasi, harakat, odamlar, radar, to'xtatish, ta'qib,
piyoda, martaba, qizil chiroq va quvib o'tish buzuvchilari + qayd, navbat oxiri ekrani);
keyingisi B2 (rejissyor, YTH ishi).

## Hujjatlar xaritasi

Faqat kerakli hujjatni oching; hammasini birdan o'qimang.

| Savol | Hujjat |
|---|---|
| Nega shunday qaror qilingan, janr saboqlari | `docs/00-tadqiqot.md` |
| O'yin nima, ustunlar, atamalar | `docs/01-konsepsiya.md` |
| Shahar, tumanlar, qahramonlar | `docs/02-dunyo-va-qahramonlar.md` |
| Hikoya, missiyalar, tanlovlar, yakunlar | `docs/03-ssenariy.md` |
| Mexanikalar qanday ishlaydi | `docs/04-geympley-tizimlari.md` |
| Pul, narx, unvon, ko'nikma | `docs/05-iqtisod-va-rivojlanish.md` |
| Ekranlar, boshqaruv | `docs/06-interfeys.md` |
| Yon ishlar, YTH andozalari, voqealar | `docs/07-yon-ishlar-katalogi.md` |
| Qaysi modellar kerak, talablar | `docs/08-3d-modellar-royxati.md` |
| Kod rejasi, bosqichlar, xavflar | `docs/09-texnik-reja.md` |

## O'zgarmas qoidalar

1. **Beshta ustun** (`01-konsepsiya.md`): har bir yangi g'oya kamida bittasiga xizmat
   qilishi kerak, aks holda kiritilmaydi.
2. **Dalilsiz jazo yo'q.** Har bir jazo mexanikasi qayd yoki dalilga tayanadi.
3. **Maosh to'g'rilik uchun**, jarima soni uchun emas.
4. **O'yinchi pora talab qila olmaydi** — faqat taklifni qabul yoki rad etadi.
5. **Hammasi to'qima:** shahar (Navkent), hudud kodi (00), tashkilot ramzlari, shaxslar,
   mashina nomlari. Real brend, gerb, shaxs yo'q.
6. **12+:** qon, qurol, so'kinish yo'q. Fojia ko'rsatilmaydi, oqibati ko'rsatiladi.
7. **Qoidalar rasmiy manbadan.** YHQ bandi yoki jarima miqdorini xotiradan yozmang:
   lex.uz yoki avtotestu bazasidan tekshiring; tekshirilmagan bo'lsa "tekshirilmagan" deb
   belgilang.
8. **Raqamlar bitta joyda.** Narx va mukofotlar `05` da (keyin `game/data` jadvalida);
   boshqa hujjatda takrorlamang, havola qiling.

## Kanon (o'zgartirmang, adashmang)

- Shahar: **Navkent**; daryo: Zarsoy; mo'ljallar: Ko'hna ko'prik, Bozor gumbazi, Soat
  maydoni, Teleminora, K-7 ombori, 14-kilometr ko'prigi, Oqtosh dovoni, "Ferma".
- O'yinchi: Sardor/Sevara Rahimov(a), chaqiriq nomi **Lochin-7**; otasi Rustam Rahimov —
  **Lochin-12**.
- Bo'lim: Hoshim Tursunov (ustoz), Botir Xolmatov (boshliq), Davron Ergashev (xoin),
  Nilufar Yusupova (ekspert), Zilola opa (dispetcher, "Markaz").
- Qarshi tomon: Baxtiyor Sodiqov ("Oltin G'ildirak", "Kafolat Sug'urta"), Sobir Jo'rayev
  (evakuator), Erkin Vohidov, "Usta" Rahmat.
- Shahar: Aziz Qodirov ("Navkent Yo'llari"), Kamola Nazarova ("Shamol"), akasi Jamshid,
  Xolida opa, Ibrohim domla, Anvar aka, Mohira opa (ona), Dilbar Karimova (ichki xavfsizlik).
- Mashinalar: "Qirchang'i" (eski), "Tulpor" (sovg'a, trekerli), ko'k yuk mashinasi.
- Mavzu jumlasi: "Birinchi ellik ming — eng qimmat pul."

## O'zgartirish kiritish tartibi

- **Hikoyaga tegsangiz:** `03-ssenariy.md` dagi uchta jadvalni birga yangilang — asosiy
  tanlovlar daftari (K1–K11), dalil zanjiri (1–9), ota daftari (12 sahifa). Yakun
  shartlari shu jadvallarga bog'liq.
- **Yangi mexanika:** avval `oyin-dizayni` skili bo'yicha tekshiring, keyin `04` ga
  yozing; interfeysi bo'lsa `06` ga, narxi bo'lsa `05` ga.
- **Yangi ish (YTH, qidiruv):** `ish-dizayni` skili andozasi bilan.
- **Yangi missiya yoki dialog:** `ssenariy-yozish` skili bilan.
- **Yangi model kerak bo'lsa:** `08` ga ustuvorlik bilan qo'shing.

## Kod (B0 dan beri)

Asos — Avtodrom: `C:\Users\Vosster PC\Desktop\avtodrom` (Godot 4.7.2 + C++). U yerdagi
`.claude/skills/avtodrom-godot/SKILL.md` da telefon, web va Android tuzoqlari bor.
Avtodrom repozitoriysini o'zgartirmang — faqat o'qing va nusxa oling. C++ kutubxonasi
(`game/bin/libavtodrom.*`) tayyor holda ko'chirilgan; C++ o'zgarsa Avtodromda yig'iladi.

Tuzilma: README.md "Kod tuzilishi" jadvali. Shahar = `RoadNetwork` (graf, chorraha
ko'pburchaklari, kvartallar, qatorlar) → `CityBuilder` (160 m bo'laklar, har bo'lakka
material boshiga bitta mesh) → `BlockBuilder` (binolar, `city_facade.gdshader` —
hamma bino bitta material, uslub vertex rangining alfasida).

### Buyruqlar (Git Bash, loyiha ildizidan)
```
G="/c/Users/Vosster PC/Desktop/avtodrom/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
py pipeline/city/region_map.py --debug          # viloyat -> game/data/city/region.json (+ reference/region_map.png)
py pipeline/city/navkent_map.py --debug          # faqat shahar (region_map uni import qiladi)
py pipeline/make_signs.py                        # belgilar (tezlik, aholi punkti, km, 8.23...) + atlas
py pipeline/make_livery.py                       # patrul mashinasi yozuvi
py pipeline/i18n_build.py                        # matnlar -> game/data/i18n.json (GAME lug'ati + pipeline/i18n_patrol.py)
py pipeline/make_plate.py                        # raqamlar: namuna, patrul (ko'k), 64 talik atlas + data/plates.json
(cd game && "$G" --headless --path . --import)   # yangi asset / class_name dan keyin
(cd game && "$G" --headless --path . res://tests/check_scripts.tscn)   # hamma skript: "CHECKED n, 0 failed"
(cd game && "$G" --headless --path . --script res://tests/net_report.gd) # kvartallar, qatorlar, chiqishsiz qatorlar
(cd game && "$G" --headless --path . res://tests/city_cache_check.tscn [-- --quality=1 --touch]) # shahar keshi = qurilgan shahar: "CITY_CACHE_CHECK ok"
(cd game && "$G" --path . res://scenes/patrol.tscn -- --bg --bg-size=1600x900 --shots=<dir> --quit-after-s=13 ...)
```
### Android APK (telefon USB bilan ulangan)
```
cd game && "$G" --headless --path . --import
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="C:/Users/Vosster PC/AppData/Roaming/Godot/keystores/debug.keystore"        GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
"$G" --headless --path . --export-release Android ../export/android/avto-tergovchi.apk
ADB="$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"; "$ADB" install -r ../export/android/avto-tergovchi.apk
"$ADB" shell monkey -p uz.avtosmart.avtotergovchi -c android.intent.category.LAUNCHER 1
timeout 60 "$ADB" logcat -s godot:V          # LOAD / WARM / xatolar
```
Telefonda o'lchash: preset'da vaqtincha `command_line/extra_args="-- --perf --start=patrol --at=km3.8 --drive-ahead=40"`
(`--` shart, aks holda o'yin argumentlari kelmaydi), keyin qaytaring. Hozircha debug kalit bilan
imzolanadi (Play uchun alohida kalit kerak). Mashina modeli o'zgarsa: `--script res://tests/bake_badges.gd`; traffic modeli
(`assets/cars/lod/*_npc.glb`) o'zgarsa: `res://tests/bake_far_lods.tscn` (uzoq model LOD lari).
Mashina qismlari `CarMerge` bilan birlashtiriladi; oldin/keyin rasmi uchun `-- --no-merge`.
Odamlar (`assets-src/people/CONVENTIONS.md`): `pipeline/people/rig_people.py` (tanalar) va
`make_anims.py` (kliplar) Blenderda → `game/assets/people/`; keyin
`"$G" --headless --path . --script res://tests/bake_people.gd` → `assets/people/baked/`
(o'yin faqat shuni o'qiydi). Tekshiruv: `--script res://tests/people_compare.gd -- --clip=walk --frame=8`
(chapda Godot skeleti, o'ngda shader — bir xil bo'lishi kerak); bekatdagi odamlar
rasmi: `-- --test-stop --test-orbit --no-hud --shots=<dir>`. Transport: `py pipeline/vehicles/build.py [ids]`.
O'lchov (POCO X6, Adreno 710): trassada 60 fps, 150–230 draw; yuklash ~5 s, birinchi ishga
tushishda shader kompilyatsiyasi ~30 s (keyin ~1,5 s).

Patrul bayroqlari (`--` dan keyin): `--camera=cockpit|chase|top|high` (high — tumansiz
yuqoridan), `--view=x,y,z,tx,tz` (qo'zg'almas kamera), `--drive-ahead=S` (gazni bosib
turadi), `--beacon`, `--no-hud`, `--traffic=N`, `--traffic-log`, `--perf`, `--quality=0..2`,
`--touch` (telefon tartibi), `--at=navkent|post|tolzor|km5.2` (boshlash joyi), `--people=N`,
`--radar` (radar yoqilgan), `--test-stop` (o'zi to'xtatib, hujjat panelini ochadi),
`--test-flee` (qochish logi), `--test-redlight` (hamma qizilda o'tadi; inspektor piyoda
eng yaqin svetoforli chorrahada; birinchi ko'rilgani qayd etiladi va to'xtatiladi),
`--test-overtake` (`--at=kmX` bilan: qarshi tomonda sekin mashina va uni qo'sh uzluksiz
chiziqdan quvib o'tuvchi; qayd, to'xtatish), `--test-decide` (sinov to'xtatishida topilgan
ayblovlar bilan bayonnoma), `--test-shift-end[=S]` (S soniyadan keyin navbat oxiri ekrani;
`--test-decide` bilan to'xtatish tugashini kutadi). `--traffic-log` endi `VIOLATORS`
(qizil, quvib o'tish, abort, chorrahada 20 s+ turganlar, ustma-ust mashinalar) va
`VIOL` / `OVERTAKE` satrlarini ham chiqaradi. Har qanday `--test-...` bayrog'i bilan
`Profile` `user://profile_test.json` ga yoziladi (o'yinchi martabasi buzilmaydi).
Misol: `-- --at=km6.0 --traffic=10 --test-overtake --test-decide --test-shift-end=70`
(km 6 da 400 m ichida chorraha yo'q). `--no-city-cache` (shahar keshisiz quriladi,
o'qimaydi ham, yozmaydi ham), `--no-model-preload` (mashina modellari oqimlarda oldindan
yuklanmaydi; oldin/keyin o'lchovi), `--force-msaa` (OpenGL'da ham 3D MSAA — Godot 4.7.2
FBO sizishini qaytaradi; faqat crash'ni takrorlash uchun, pastdagi tuzoqqa qarang). Telefon taqlidi: `--rendering-method gl_compatibility --touch`.
`--gfx=old` — 2026-11-14 gacha bo'lgan ko'rinish (eski yer/daraxt shaderlari, yorug'lik, daraxt
soyasisiz; telefonda A/B), `--shadow-size=1024` — quyosh soya xaritasi o'lchami (C7 sinovi),
`--warm-list` — ShaderWarmup quradigan har shader logda (`WARM_LIST`).
Fizika (`src/debug/physics_probe.gd`, hammasi `--headless`): `--test-collide=<turlar>[,kmh...]`
(turlar `+` bilan yoki `all`: car, car_side, car_moving, pole, sign, light, tree, bench, planter,
bin, wall, kerb, kerb30; standart 20/40/70 km/h) — `COLLIDE` qatori (peak_vy, peak_w, w_rp,
tilt, rise, pen, air, through, flipped, npc_moved), oxirida chiqadi; `--physics-log` (har 0,5 s
`PHYS`, traffic urilishida `HIT`, to'xtagan mashina `PULLCHECK`, piyoda inspektor traffic ichida
bo'lsa `WALKER_IN`); `--physics-ticks` (har tik `TICK`); `--test-drive` (ochiq yerda tezlanish,
tormoz, burilish — `DRIVE`; `--physics-hz=60 --fps-cap=30|45|60` bilan solishtiring);
`--test-people[=kmh]` (trotuar bo'ylab 30 s, `PEOPLE inside_ticks` 0 bo'lishi kerak);
`--physics-legacy` (2026-11-14 gacha bo'lgan korpus va urilish — oldin/keyin);
`--no-physics-interp`. Misol: `-- --test-collide=pole+kerb,70 --traffic=0 --people=0 --physics-hz=60`.
Menyudan: `-- --start=patrol|free`. Trassa real yo'l shaklidan: `reference/osm/` (OSRM javobi).

### Tuzoqlar
- **OpenGL (Compatibility) + 3D MSAA = har kadr FBO sizadi** (Godot 4.7.2, Android/Adreno):
  ichki 3D bufer ishlatilsa (render_scale < 1, glow yoki adjustments — bizda doim bor)
  `RenderSceneBuffersGLES3::_check_render_buffers()` har kadr yangi framebuffer yaratadi →
  POCO X6 da drayver xotirasi ~19 MB/s o'sadi → ~2 daqiqada `libGLESv2_adreno.so` ichida
  SIGSEGV (`glFenceSync`) yoki `Scudo ERROR ... Out of memory` abort. Shuning uchun
  `EnvironmentSetup.msaa_3d_leaks()` native OpenGL'da `msaa_3d` ni o'chiradi (web'da qoladi).
  Yangi 3D viewport'ga MSAA qo'ymang. Tekshiruv: `dumpsys meminfo <pid>` dagi "Native Heap"
  20 s ichida o'smasligi kerak.
- **Telefon crash'ini simvollash:** Godot release asset'i
  `Godot_native_debug_symbols.<ver>.stable.template_release.android.zip` (~780 MB). Butunini
  emas, zip oxiridagi markaziy katalogni o'qib, faqat `arm64-v8a/libgodot_android.so` yozuvini
  `curl -r` bilan oling (~190 MB), inflate qiling, BuildId ni `llvm-readelf -n` bilan
  solishtiring, keyin NDK `llvm-symbolizer --obj=... <pc-4>`.
- **Telefonda sinov doim test profili bilan:** preset `extra_args` da `--perf` yoki biror
  `--test-...` bo'lsin, aks holda o'yinchining haqiqiy `profile.json` i yoziladi.
- Release APK `run-as` ga ruxsat bermaydi (`/proc/<pid>/maps`, `user://` o'qilmaydi);
  xotira uchun `dumpsys meminfo`, crash uchun `adb logcat -b crash`.
- **Qator oxirlari LF** (`.gitattributes`): Python'dan fayl yozganda `open(..., "w",
  encoding="utf-8", newline="\n")` — aks holda Windows CRLF yozadi va diff butun faylni
  o'zgargan deb ko'rsatadi.
- **Belgi raqamlari O'zbekiston YHQ bo'yicha** (rus GOST emas): 5.22/5.23 aholi punkti,
  5.28 km, 5.12 bekat, 5.16.1 piyoda o'tish joyi, 5.41 surat-video, 5.43 radar. Manba —
  foydalanuvchining sayti: `Desktop/variant-vision-quiz-main` (belgilar katalogi, YHQ
  raqamlari jadvali, jarima ballari). Qoidaga oid raqamni avval o'sha yerdan oling
  (`docs/04` oxiridagi "Rasmiy manbalar").
- **Packed massivlar qiymat bo'yicha:** `(dict[k] as PackedVector3Array).append(...)` lug'atdagi
  massivni o'zgartirmaydi — nusxani o'zgartirib, qaytarib yozing (B0 da to'qnashuv yuzalari
  shu sabab umuman saqlanmagan edi).
- **MultiMesh + physics interpolation:** loyihada interpolyatsiya yoqiq; har kadr yangilanadigan
  MultiMesh'da `physics_interpolation_mode = OFF` qiling, aks holda har nusxa alohida draw.
- **Uzoq koordinatalar:** `Geometry2D.triangulate_polygon` 10 km da kichik shakllarda xato
  beradi — poligonni o'z birinchi nuqtasiga ko'chirib uchburchaklang (`MeshUtil.add_polygon`).
- **Brendlar:** `Badges.strip` mashina modellaridan emblema va yozuvlarni oladi
  (`Car._apply_materials` chaqiradi). Yangi model qo'shsangiz suratda tekshiring.
- **Tugmalar:** R — orqaga uzatma, V — kamera, G — D uzatma (DriverControls). Patrul: F, Z, Y, X,
  T, Enter, E.
- Yangi PNG qo'shilsa avval `--import`, aks holda `preload` "no resource loaders" beradi.
- `--script` rejimida autoload yo'q: autoload ishlatadigan skriptni sahna orqali tekshiring.
- Ko'rinish masofasi (`CityBuilder.draw_range`) va chuqurlik tumani bog'liq: birini
  o'zgartirsangiz ikkinchisi ham (`patrol.gd _town_fog`).
- **Trassa 135 ta qisqa yo'l** (30–360 m, har burilish — tugun): uzoq masofa (quvib o'tish,
  qarshi qator) qator `s` bilan emas, trassa o'q chizig'i chainage'i bilan o'lchanadi
  (`TrafficSystem._locate`, `net.region_locate`). Mashinaning `lat` i segmentdan segmentga o'tadi.
- **Shahar keshi** (`user://city_cache/<shahar>_q<sifat>[_lite].res`, `CityCache`): shahar
  geometriyasi yoki qurilishdan chiqadigan ma'lumot (`CityBuilder.SIDE_KEYS`) o'zgarsa —
  `CityBuilder`, `BlockBuilder`, `RuralBuilder`, `RoadNetwork` geometriyasi, `MeshUtil`,
  `ProcGeo`, `assets/props`, `_build_signals` dan oldingi RNG tartibi — **`CityBuilder.CACHE_VERSION`
  ni oshiring**. Muharrirda kalit bu fayllarning md5 ini ham oladi (kesh o'zi eskiradi), lekin
  eksport qilingan o'yin (telefon) faqat `CACHE_VERSION` va o'yin versiyasini biladi — aks
  holda telefonda eski shahar yuklanadi. Yangi fayl geometriyaga ta'sir qilsa,
  `CityCache.DEV_INPUTS` ga qo'shing. `CITY built ... cache hit | miss <sabab> | off`.
- **Oyna foydalanuvchiga xalaqit bermasin:** dvigatel argumentlari (`--windowed`, `--position`)
  `OS.get_cmdline_args()` ga kelmaydi, loyiha esa to'liq ekran (`mode=3`). Skrinshot kerak bo'lsa
  o'yin argumenti `-- --bg --bg-size=1600x900` (oyna ekrandan tashqarida, fokussiz, shu o'lchamda;
  `Settings._apply_window_mode`). Rasm kerak bo'lmagan hamma narsa `--headless` bilan
  (`LOAD`, `CITY built`, `--test-*` loglari). Hech qachon ko'rinadigan oyna ochmang.
- Headless (dummy renderer) mesh xotirasi oqimlarga chidamaydi: oqimli `load_threaded_request`
  u yerda "Attempting to initialize the wrong RID" beradi (`ModelPreload` headless'da o'chiq).
- Katta yer tekisligi `GROUND_Y` (-0.04) da: undan pastdagi narsa (ariq suvi) ko'rinmaydi.
- Bo'lak (chunk) materiallari: asphalt, paint, pave (bordyur+trotuar, rang vertex'da),
  metal (chiroq ustunlari + ariq suvi), facade, yard/grass. Yangi material qo'shish =
  har bo'lakka +1 draw.

## Til

Hujjatlar va o'yin matni o'zbek tilida (lotin; `o'`, `g'` to'g'ri apostrof bilan).
Kod, fayl nomlari va commit xabarlari ingliz tilida.
