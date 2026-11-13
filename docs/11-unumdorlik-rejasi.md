# 11. Unumdorlik rejasi

Maqsad: o'rta telefonda (POCO X6, Adreno 710, Android, Compatibility / OpenGL) barqaror
60 fps va tez yuklash, ko'rinadigan sifat yo'qotilmasdan. Bu hujjat 2026-11-13 dagi
o'lchovlar, ulardan chiqqan qimmat joylar (hotspot) va ustuvorlik bo'yicha reja.

## 1. Qanday o'lchanadi

`--perf` (DebugShots) endi `PerfProbe` ni (`game/src/debug/perf_probe.gd`) ham yoqadi.
Bayroqsiz u yaratilmaydi — o'yinga narxi nol. Har 2 s da va chiqishda (`--quit-after-s`)
chiqaradi:

- `PERF2` — fps, **1 % low** (eng sekin 1 % kadrlarning o'rtachasi), p99, render oqimining CPU
  vaqti va GPU vaqti (`viewport_set_measure_render_time`), draw'lar (sahna / UI), uchburchaklar,
  ob'yektlar, xotira. Kadr vaqti devor soatidan olinadi (`delta` dvigatel tomonidan
  silliqlanadi va uzun kadrni yashiradi).
- `PERF_SYS` — tizimlar bo'yicha skript vaqti: idle process **ms/kadr**, physics **ms/tik**
  (kompyuterdagi cheklanmagan fps va telefondagi 60 fps / 60 tik shunda solishtiriladi).
  Usul: har tizim tugunlari o'z `process_priority` uyasiga ko'chiriladi, ikki chetida
  `Time.get_ticks_usec()` o'qiydigan belgi tugunlari turadi. Faqat `--perf` da (tizimlar
  tartibi o'zgaradi — o'lchov uchun bu yetarli).
- `PERF_TL` — kadr vaqt chizig'i: physics/tik (skriptlar + server qadami: Jolt va C++ mashina),
  process/kadr (o'lchangan tizimlar + qolgani), qolgan qism (render, GPU kutish).
- `PERF2_HITCH` — 40 ms dan uzun kadr va o'sha kadrda qaysi tizim qancha vaqt olgani.
- `PERF_DRAWS` / `PERF_DRAW` — chiqishda: kamera hozir nimani chizadi, guruh bo'yicha
  (ko'rinish masofasi + frustum bo'yicha taxmin; sirt = draw) va quyosh soyasi
  masofasidagi soya tashlovchilar. Compatibility renderer soya o'tishidagi draw'larni
  hisoblamaydi (`shadow=0`), shuning uchun soya qismi shu taxmindan olinadi.
- `--perf-detail` — chiqishda `TrafficSystem` funksiyalarining bitta chaqiruv narxi
  (`game/src/debug/perf_detail.gd`, `Object.callv` orqali — traffic kodiga bog'lanmagan).
- `--perf-window=1600x720` — kompyuterda telefon o'lchamidagi oyna (aks holda Settings
  oynani kattalashtiradi).
- `--perf-detail` chiqishda `PERF_CAR` ham chiqaradi: o'yinchi mashinasi tugunma-tugun
  necha draw (`x` — faqat tashqi qatlam, `i` — faqat kokpit).
- `--hitch-ms=N` — `PERF2_HITCH` chegarasi (standart 40 ms; 15 bilan mayda uzilishlar
  ham ko'rinadi).
- `--traffic-seed=N` — har yurishda bir xil traffic (oldin/keyin skrinshot va draw
  solishtirish uchun; o'yinchi joyida tursa draw'lar kadrma-kadr bir xil chiqadi).
- `--no-merge` — mashina qismlari birlashtirilmaydi (`CarMerge`, 5-bo'lim): oldin/keyin
  rasmi uchun.
- `--no-city-cache` — shahar keshi (C3) o'qilmaydi va yozilmaydi: shahar har safar
  quriladi (oldin/keyin solishtirish). `CITY built ... cache hit | miss <sabab> | off`
  qatori keshdan yuklangan-yuklanmaganini aytadi.
- `--no-model-preload` — mashina modellari oqimlarda oldindan yuklanmaydi (C4).

Telefon taqlidi (Git Bash, `game/` dan):

```
"$G" --path . --windowed --resolution 1600x720 --rendering-method gl_compatibility res://scenes/patrol.tscn -- \
  --perf --quality=1 --touch --physics-hz=60 --perf-window=1600x720 --set=render_scale:1.0 \
  --quit-after-s=30 --at=navkent --traffic=20 --people=18 --drive-ahead=6
```

Ssenariylar: shahar markazi gavjum (`--at=navkent --traffic=20 --people=18`), trassa tezlikda
(`--at=km3.8 --drive-ahead=40`), qishloq (`--at=km5.2 --drive-ahead=12`, Oqariq), to'xtatish va
piyoda (`--at=navkent --test-stop --traffic=20 --people=18`, 40 s). `--physics-hz=60` —
telefondagi tik soni. `--set=render_scale:1.0` bilan 1600×720 ≈ 1,15 M piksel (telefon o'rta
sifatda ~1,5 M piksel chizadi).

Telefonda: skilldagi `extra_args` usuli bilan
`-- --perf --start=patrol --at=km3.8 --drive-ahead=40 --quit-after-s=40`, keyin
`adb logcat -s godot:V | grep PERF` (preset'ni qaytaring).

## 2. Asos o'lchovlari (2026-11-13, kompyuter, telefon taqlidi)

Kompyuter: GTX 1660 Ti noutbuk, OpenGL (gl_compatibility), `--touch` (telefon profili:
kamroq mashina va odam, yaqin LOD qisqa, soya 35 m bitta kaskad), 1600×720. **Telefon
o'sha kunda ulanmagan edi** — telefon raqamlari quyida taxmin (×3 CPU, tekshirilmagan).

"B" — o'zgarishlardan oldin, "A" — keyin (5-bo'lim). Har ssenariy 30 s (to'xtatish 40 s),
birinchi 1 s yuklashdan keyin hisobga olinmaydi. Mashinalar tasodifiy, shuning uchun fps va
traffic vaqti har yurishda ±10 % o'zgaradi; draw va tizim ms lari barqarorroq.

| Ssenariy | fps | 1% low | kadr ms | render CPU ms | GPU ms | draw (sahna / UI) | uchburchak | traffic ms/tik | odamlar ms/kadr | svetofor ms/kadr | server+mashina ms/tik | asosiy oqim @60 ms* |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Shahar, o'rta (B) | 264 | 131 | 3,79 | 1,53 | 0,83 | 238 (182 / 56) | 222k | 1,64 | 0,37 | 0,077 | 0,41 | 2,76 |
| Shahar, o'rta (A) | 271 | 123 | 3,69 | 1,50 | 0,83 | **209 (154 / 54)** | 208k | 1,57 | 0,41 | **0,008** | 0,43 | 2,63 |
| Shahar, past (B) | 330 | 161 | 3,03 | 1,12 | 0,69 | 195 (138 / 57) | 138k | 1,23 | 0,39 | 0,074 | 0,22 | 2,19 |
| Shahar, past (A) | 345 | 150 | 2,90 | 1,12 | 0,60 | **176 (121 / 55)** | 172k | 1,23 | 0,37 | **0,007** | 0,20 | 1,93 |
| Trassa, o'rta (B) | 374 | 183 | 2,67 | 1,19 | 0,74 | 152 (105 / 47) | 108k | 1,08 | 0,06 | 0,075 | 0,31 | 1,87 |
| Trassa, o'rta (A) | 346 | 159 | 2,89 | 1,31 | 0,73 | 149 (102 / 47) | 109k | 1,11 | 0,07 | **0,008** | 0,36 | 1,95 |
| Trassa, past (B) | 470 | 222 | 2,13 | 0,93 | 0,53 | 134 (90 / 45) | 109k | 0,64 | 0,06 | 0,073 | 0,19 | 1,24 |
| Trassa, past (A) | 501 | 215 | 2,00 | 0,87 | 0,57 | 130 (85 / 46) | 110k | 0,68 | 0,06 | **0,005** | 0,19 | 1,27 |
| Qishloq, o'rta (B) | 339 | 176 | 2,95 | 1,34 | 0,79 | 170 (124 / 46) | 144k | 1,13 | 0,07 | 0,078 | 0,35 | 1,84 |
| Qishloq, o'rta (A) | 366 | 174 | 2,73 | 1,27 | 0,76 | 172 (126 / 45) | 170k | 1,16 | 0,07 | **0,007** | 0,32 | 1,85 |
| To'xtatish + piyoda (B) | 257 | 89 | 3,89 | 1,80 | 0,90 | 230 (157 / 73) | 263k | 1,70 | 0,40 | 0,076 | 0,36 | 2,52 |
| To'xtatish + piyoda (A) | 284 | 103 | 3,52 | 1,30 | 0,70 | 155 (82 / 74) | 106k | 1,82 | 0,40 | **0,007** | 0,42 | 2,59 |

\* physics/tik + process/kadr — telefondagi 60 fps / 60 tikdagi asosiy oqim skript va fizika
vaqti (render topshirig'isiz). To'xtatish yurishlarida sahna har xil (mashina tasodifiy
to'xtaydi), draw farqi o'zgarishdan emas.

Yuklash (kompyuter): yuklash sahifasi 2,4–2,9 s da ochiladi. Shahar qurilishi 1,1–1,25 s:
kvartallar 0,43, qishloq/trassa 0,33–0,37, commit (indeks + mesh + to'qnashuv) 0,17,
yo'llar 0,11, daraxtlar 0,06 s; mashina 0,26–0,29 s; traffic 0,34–0,43 s (to'liq mashina
sahnalari); shader isitish 0,5–1,7 s. Telefonda: ~5 s, birinchi ishga tushishda shader
kompilyatsiyasi ~30 s (skilldagi oldingi o'lchov).

### Traffic va o'yinchi mashinasi o'zgarishlaridan keyin (2026-11-13, kech)

"B2" — shu ishdan oldin (yuqoridagi "A" holati, qayta o'lchangan, 2 yurish o'rtachasi),
"T" — T1–T4, T7, T8, V1 dan keyin (2 yurish o'rtachasi; to'xtatish — 1 yurish, sahnasi
har xil). O'rta sifat, telefon taqlidi, 1600×720.

| Ssenariy | fps | 1% low | kadr ms | render CPU ms | GPU ms | draw (sahna / UI) | uchburchak | traffic ms/tik | odamlar ms/kadr | svetofor ms/kadr | server+mashina ms/tik | asosiy oqim @60 ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Shahar (B2) | 312 | 130 | 3,20 | 1,35 | 0,82 | 212 (158 / 54) | 232k | 1,52 | 0,32 | 0,007 | 0,39 | 2,51 |
| Shahar (T) | 364 | 209 | 2,75 | 1,17 | 0,84 | **190 (134 / 56)** | 232k | **0,82** | 0,34 | 0,005 | **0,27** | **1,70** |
| Trassa (B2) | 427 | 172 | 2,34 | 1,10 | 0,70 | 159 (111 / 48) | 124k | 1,13 | 0,06 | 0,006 | 0,32 | 1,77 |
| Trassa (T) | 507 | 272 | 1,98 | 0,89 | 0,69 | **119 (72 / 48)** | 113k | **0,49** | 0,08 | 0,005 | **0,21** | **1,04** |
| Qishloq (B2) | 447 | 232 | 2,24 | 1,08 | 0,75 | 179 (132 / 47) | 170k | 1,04 | 0,05 | 0,005 | 0,28 | 1,64 |
| Qishloq (T) | 473 | 226 | 2,12 | 0,99 | 0,76 | **132 (86 / 46)** | 148k | **0,52** | 0,07 | 0,005 | **0,24** | **1,12** |
| To'xtatish (B2) | 335 | 123 | 2,98 | 1,21 | 0,81 | 205 (130 / 75) | 171k | 1,84 | 0,34 | 0,006 | 0,34 | 2,80 |
| To'xtatish (T) | 342 | 134 | 2,92 | 1,17 | 0,79 | 139 (64 / 74) | 104k | **0,86** | 0,33 | 0,006 | 0,32 | **1,82** |

Bosqichma-bosqich (traffic ms/tik, shahar / trassa): asos 1,52 / 1,13 → T1 + tez
`_path_point` 1,06 / — → T2 + T3 0,83 / 0,65 → T4 0,79 / 0,42 (trassada uzoq mashinalar
ko'p; shaharda yaqin yoki ko'rinadigan mashinalar ko'p, T4 u yerda kam beradi).

Qo'zg'almas kamera (`--view=-330,5,5,-900,8 --traffic=20 --people=0 --traffic-seed=7`),
`--no-merge` bilan / birlashtirib: draw 190 → 155 (sahna 136 → 100); o'yinchi mashinasi
61 → 33. Uzoq model LOD i (T7) shu ko'rinishda 161–214k → 144–196k uchburchak (−17…25k).

Yuklash: traffic qismlarini birlashtirish 20 mashinada 65–110 ms (kompyuter; har model
birinchi marta ~12–15 ms, keyingilari keshdan ~1,5–2 ms) — telefonda taxminan +0,2–0,4 s.
`--perf` bilan `TRAFFIC merged N near models in X ms` chiqadi.

### Yuklash: C3 (shahar keshi) va C4 (modellarni oldindan yuklash) (2026-11-13, kech)

`LOAD step ...` qatorlari, ms. "Oldin" — HEAD (`1f3820b`) toza nusxasi, "sovuq" — kesh
papkasi o'chirilgan (birinchi ishga tushish: shahar quriladi va keshga yoziladi),
"issiq" — kesh bor. Har biri 3 yurish o'rtachasi (telefon taqlidida sovuq/issiq 5–6
yurish), navbatma-navbat; shaderlar keshda (ikkinchi ishga tushish). "Tayyor" —
`LOAD done`, "ochildi" — `LOAD uncovered` (shader isitish bilan).

| Holat | shahar qurilishi (`CITY built`) | city | car | traffic | tayyor | ochildi |
|---|---|---|---|---|---|---|
| Telefon taqlidi, oldin | 1160–1225 | 1330 | 320 | 630 | 2450 | 3120 |
| Telefon taqlidi, sovuq | 1400–1480 (shundan yozish ~185) | 1590 | 280 | 357 | 2400 | 3105 |
| Telefon taqlidi, **issiq** | **270–305** (keshdan o'qish ~90) | **436** | 285 | **355** | **1260** | **1950** |
| Kompyuter, oldin | 1750–1775 | 1930 | 725 | 1050 | 3870 | 4120 |
| Kompyuter, sovuq | 2200–2700 (shundan yozish ~580) | 2570 | 673 | 647 | 4040 | 4300 |
| Kompyuter, **issiq** | **480–590** | **694** | 667 | **557** | **2064** | **2324** |

Telefon taqlidi — `gl_compatibility`, `--quality=1 --touch`, 20 mashina, 18 odam,
1600×720; kompyuter — Forward+ (Vulkan), standart sifat (2), 34 mashina. Ikkinchi ishga
tushishdan boshlab yuklash telefon taqlidida **−1,2 s (−48 %)**, kompyuterda **−1,8 s
(−47 %)**. Birinchi ishga tushish deyarli o'zgarmadi: keshga yozish narxi (GL da ~0,19 s,
Vulkan da ~0,58 s — mesh'lar GPU dan qaytarib o'qiladi) modellarni oldindan yuklash
yutug'i bilan qoplanadi. Telefonda (×3 taxmin, **telefon ulanmagan, tekshirilmagan**):
shahar ~3,5–4 s → ~1,2 s, traffic ~1,9 → ~1,1 s.

Ichida: keshdan o'qish ~90 ms (md5 tekshiruvi ~11 ms, `ResourceLoader.load` ~70 ms,
6,6 MB siqilgan fayl; siqilmagani 23 MB, o'qish ~130 ms). Kesh bilan "commit" 180 → 13 ms
(`index()` va `commit()` qilinmaydi). Shaharning qolgan vaqti — materiallar va yer
(~20 ms, kompyuterda ~160 ms — tekstura yuklash), svetofor va belgilar, daraxtlar
(`TreeKit.plant`), to'xtab turgan mashinalar: bular keshlanmaydi (tugunlar, sozlamaga
bog'liq).

C4 alohida (issiq kesh, navbatma-navbat 3 juft yurish): telefon taqlidida traffic qadami
753–828 → 386–454 ms, "tayyor" 1560–1718 → 1231–1372 ms (−340 ms); kompyuterda "tayyor"
2594–2645 → 2004–2048 ms (−570 ms). Shahar qadami +30…50 ms (oqimlar disk/CPU uchun
raqobatlashadi).

Bir xillik: `tests/city_cache_check.tscn` (headless) kessiz qurilgan shaharni keshdan
yuklangani bilan tugunma-tugun solishtiradi — 4060 tugun va ma'lumot (nomlar, transformlar,
renderer'dan qaytarib o'qilgan mesh massivlari, MultiMesh buferlari, to'qnashuv yuzalari,
chiroq boshlari, radarlar, odamlar, zebra, RNG) farqsiz, telefon (`--quality=1 --touch`) va
kompyuter (sifat 2) sozlamalarida. Shahar skrinshoti (`--view=-330,5,5,-900,8`): kesh bilan
/ kessiz farq faqat daraxt tojlari qirrasida, ularning soyasida va uzoqdagi mashinada
(shamol va vaqt fazasi: kesh bilan sahna ertaroq ochiladi); binolar, yo'l, chiziqlar,
devorlar piksel aniqligida bir xil. Trassa skrinshoti olinmadi (o'sha paytda boshqa ishchi
`traffic_system.gd` ni tahrirlayotgan edi, keyin oyna ochish taqiqlandi) — mesh solishtiruvi
qishloq bo'laklarini ham qamraydi.

### Ajratish tajribalari (shahar, o'rta, bitta tizim olib tashlanadi)

| Tajriba | GPU ms | draw | uchburchak | asosiy oqim @60 ms | Xulosa |
|---|---|---|---|---|---|
| Hammasi (traffic 20, odam 18) | ~0,96–1,07 | 231–259 | 211–234k | 2,6–2,8 | — |
| Odamsiz (`--people=0`) | 0,84 | 225 | 198k | 2,49 | 18 odam: CPU 0,35 ms/kadr, GPU ~0,1 ms |
| 60 odam | 0,92 | 248 | 268k | 3,86 | har piyoda ~20 µs/kadr CPU; +70k uchburchak |
| Trafficsiz (`--traffic=0`) | 0,82 | 208 | 199k | 1,06 | 20 mashina: skript 1,6 ms/tik + server 0,24 ms/tik, ~50 draw |
| Soyasiz (`--set=shadows:false`) | 0,75 | 203 | 194k | 2,89 | soya o'tishi GPU ning ~25 % i, ~28 draw |
| 3D ruxsat 0,5 | 0,78 | 224 | 229k | 2,60 | kompyuter GPU si piksel bilan cheklanmagan: GPU raqamlari telefon uchun ko'rsatkich emas |

### Bitta traffic mashinasi narxi (`--perf-detail`, µs bir chaqiruvga)

| Funksiya | Shahar (20 faol) | Standart sifat, headless (34 faol) | Tikda chaqiruv | Keyin, shahar (T) |
|---|---|---|---|---|
| `_drive` (hammasi, dt=0) | 53 | 75 | 1 | 22–30 |
| `_bend_speed` (12 × `_path_point`) | 18 | 20 | 1 → har 4-tikda (T1) | 11 |
| `_place` (3 nuqta + tugun + 8 g'ildirak) | 10 | 17 | 1 | 3,6–4 (uzoqda g'ildiraksiz) |
| `_player_gap` | 3,7 | 2,9 | 1 | 2,4–4,2 |
| `_radar_ahead` | 3,6 | 6,4 | tezlik oshiruvchida | 2,2 |
| `_update_lamps` (har tikda yangi Dictionary) | 2,8 | 5,1 | 1 | 0,5–0,6 |
| `_walker_gap` | 1,6 | 4,3 | 1 | 1,1 |
| `_path_point` | 1,6 | 2,5 | ~20–45 | 0,8–0,9 |

20 mashina × 53 µs ≈ 1,07 ms; qolgan ~0,5 ms — tashqi sikl (`_path_point`, `_seg_rural`,
`_in_view` har mashinaga, despawn tekshiruvi, `_try_spawn`).

### Kadr uzilishlari (hitch)

To'xtatishda: `PERF2_HITCH ... director physics=38,6ms` — to'xtatish boshlanganda
`PatrolDirector._physics_process` bir tikda 39 ms; piyoda chiqib hujjat panelini
ochishda 87–134 ms kadrlar, skriptlar 6–8 ms, qolgani render/yaratish (birinchi marta
ko'rinadigan material, panel). Telefonda bular 0,2–0,5 s qotish bo'ladi.

Traffic ishida topilgan ikki uzilish manbai (ikkalasi ham rad etildi, 4-bo'lim):
- traffic mashinasining `CollisionShape3D.disabled` ni yurish paytida almashtirish (T6) —
  shahar yurishida 38–92 ms kadrlar;
- uzoqdagi yaqin modelni (`Model`) `visible = false` qilib, yaqinlashganda yana ko'rsatish
  (yoki `top_level` bilan chetga qo'yish) — 12 yurishdan 5 tasida 18–34 ms bitta kadr;
  bunday qilmaganda 8 yurishda 15 ms dan uzun kadr yo'q. Server qadami −0,07 ms/tik
  berardi, lekin uzilish qimmatroq.

## 3. Qimmat joylar (o'lchov bo'yicha, kattasidan)

1. **TrafficSystem._physics_process** — 0,64–1,8 ms/tik kompyuterda: barcha skript
   vaqtining 55–70 %. Telefonda (×3, 14 mashina) ~2,5–4 ms/kadr. Ichida: `_bend_speed`
   ~35 %, `_place` ~20 %, string kalitli Dictionary o'qishlari qolganning ko'pi.
   **Keyin (T1–T4):** shaharda 0,82, trassada 0,49, qishloqda 0,52 ms/tik.
2. **O'yinchi mashinasi draw'lari** — chase kamerada 62 draw, 71k uchburchak (`lod_bias = 4`):
   trassada sahna draw'larining **~60 %**, shaharda ~40 %. Telefonda render CPU (GL draw
   topshiriq) — draw soni bilan o'sadi. **Keyin (V1):** chase 62 → 33, kokpit 30 → 16 draw.
3. **Render oqimi CPU** — 0,9–1,8 ms kompyuterda; telefonda draw boshiga ~10–20 µs
   (GLES drayveri), 200 draw ≈ 3–4 ms. Draw soni — telefon CPU ning ikkinchi qismi.
4. **Traffic grafikasi** — yaqin mashina ~8–9 draw (36 near_model + 11 chiroq ~5 mashinaga);
   uzoq mashina (`FarBody`) LOD siz ~8k uchburchak (shaharda 6 ta = 47k, qishloqda 8 ta = 28k);
   soya proksisi bir mashinaga bir nechta draw (to'xtatishda 20 soya draw).
   Aniqrog'i (`_make_car_full`, soya proksisisiz): Nexia 46, Cobalt 39, Gentra 36, Onix 40,
   Gazelle 31, Damas 24, Spark 22, avtobus 22 draw. **Keyin (T8):** 20 / 18 / 15 / 18 / 12 /
   13 / 13 / 13; uzoq model LOD bilan (T7).
5. **PedestrianSystem._process** — 0,37–0,41 ms/kadr (18 piyoda), 1,2 ms (60): har piyodaga
   ~20 µs. Telefonda ~1,1 ms.
6. **Physics server + C++ mashina** — 0,19–0,43 ms/tik; shundan ~0,24 ms — 20 ta traffic
   `AnimatableBody3D` har tikda ko'chirilishi.
7. **Soya o'tishi** — kompyuter GPU sining ~25 %; 35 m ichida 21–35 draw (traffic proksilari
   10–20, belgilar 8, fasad 4, metall 4, odamlar 1–2).
8. **To'xtatishdagi uzilishlar** — 39 ms (director) va 87–134 ms kadrlar (yuqorida).
9. **Yuklash** — shahar qurilishi 1,1–1,25 s (telefonda ~3–4 s), traffic 0,3–0,4 s.
   **Keyin (C3, C4):** issiq keshda shahar 0,27–0,3 s, traffic qadami 0,36 s (telefon taqlidi).
10. **Svetoforlar** — 36 ta `TrafficLight._process` + `SignalController` har kadr: 0,075 ms.
    **Tuzatildi** (5-bo'lim).
11. **Asfalt bo'laklari** — ko'rinish masofasi cheklanmagan edi: shaharda g'arbga qaraganda
    trassaning 36 bo'lagi draw. **Tuzatildi**.

Odamlar vertex shaderi (`person_skin.gdshader`, 24 texelFetch / cho'qqi, aralashuvda 48):
18 odamda GPU ~0,1 ms kompyuterda (60 odamda +70k uchburchak) — hozircha kichik; soya
o'tishida LOD0 ikki marta skinlanadi.

## 4. Reja (ustuvorlik bo'yicha)

Har band: nima, kutiladigan foyda, xavf, mehnat, tekshirish. "Egasi" — kim qiladi.

### 4.1. Traffic (`game/src/traffic/traffic_system.gd`) — egasi: traffic ishchisi

| # | Nima | Foyda (kompyuter → telefon) | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| T1 ✅ | **Bajarildi:** `car["v_bend"]` har `BEND_TICKS` (4) tikda (mashina boshiga hisoblagich); qo'shimcha: segment geometriyasi tiplangan massivlarda (`_seg_pts/_seg_cum/_seg_len/_seg_conn/_seg_rural_b`), `_path_point` nuqta boshiga Array yaratmaydi. Shahar 1,52 → 1,06 ms/tik. Avvalgi reja: `_bend_speed(car)` natijasini `car["v_bend"]` da saqlash, har 4-tikda qayta hisoblash (`(Engine.get_physics_frames() + i) % 4 == 0`); yoki `_build_segments` da har segment uchun burilish tezligi profilini oldindan hisoblash (qatorlar 2 nuqtali to'g'ri chiziq, faqat burilish yo'llari va trassa egri) | −0,3…0,4 ms/tik (20 mashina) → telefonda −1 ms | Past: burilishga 1/15 s kech sekinlaydi | 1 soat | `--perf-detail`: `_drive` 53 → ~38 µs; `--traffic-log`, burilishda tezlik |
| T2 ✅ | **Bajarildi** (T3 bilan): kameradan `_hlod + 8` m dan uzoqda g'ildirak/rul hisoblanmaydi (`car["near"]`), aylanish burchagi yig'ilaveradi. T2+T3: shahar 1,06 → 0,83, trassa → 0,65 ms/tik. Avvalgi reja: `_place`: mashina `_hlod` dan uzoqda yoki ko'rinmasa g'ildirak pivot/spin'larni aylantirmaslik (FarBody da g'ildiraklar mesh ichida) | −0,1 ms/tik | Past | 30 daq | `_place` 10 → ~5 µs |
| T3 ✅ | **Bajarildi:** uchta bit (`lamp_bits`), uzoqda chaqirilmaydi; 2,8 → 0,5 µs. Avvalgi reja: `_update_lamps`: har tikda yangi `want` Dictionary o'rniga uchta bool; `_hlod` dan uzoqda umuman chaqirmaslik (chiroqlar yashirin) | −0,05 ms/tik | Past | 30 daq | `_update_lamps` 2,8 → <1 µs |
| T4 ✅ | **Bajarildi:** 150 m dan uzoq, kadrda yo'q, `drive` rejimidagi (kuzatilmagan) mashina juft/toq navbat bilan har 2-tikda; o'tkazib yuborilgan vaqt `car["owed"]` da saqlanib keyingi tikka qo'shiladi (tezlik aniq saqlanadi). Trassa 0,65 → 0,42, shahar 0,83 → 0,79 ms/tik. Avvalgi reja: Uzoqdagi (150 m+, ko'rinmaydigan, `mode == "drive"`) mashinalar har 2-tikda `dt*2` bilan | −25…30 % trassada | O'rta: navbat/chorrahada sakrash; faqat uzoqda | 2 soat | trassa ssenariysi, `--traffic-log` |
| T5 ⏸ | **Qilinmadi.** `cars[i]["..."]` va `.get("mode", ...)` ni `patrol_director.gd` va `pedestrian_system.gd` ham o'qiydi/yozadi (`c["facts"]`, `c["offences"]`, `c["mode"]`, `c["node"]`) — tiplangan klassga o'tish ularni ham o'zgartirishni talab qiladi (boshqa egalar). Endi traffic 0,5–0,8 ms/tik; qolgani `_drive` dagi Dictionary o'qishlari (~20–30 µs/mashina). Kelajakda: Dictionary API ni saqlaydigan klass (`_get/_set`, `get(key, default)`), ichida tiplangan maydonlar; foyda taxminan −0,2…0,3 ms/tik (shahar). Avvalgi reja: Mashina Dictionary → tiplangan ichki klass (`class NpcCar: var seg: int; var s: float ...`) | −30…40 % qolgan vaqtdan | O'rta (katta refaktor, API `cars[i]["..."]` ni director/odamlar ham o'qiydi) | 1 kun | barcha `--test-*` bayroqlari, `--perf` |
| T6 ❌ | **Sinab ko'rildi, rad etildi:** server+mashina o'zgarmadi (shahar 0,356 → 0,341, trassa 0,284 → 0,282 — shovqin), `disabled` almashinuvi esa 38–92 ms kadrlar berdi. Avvalgi reja: To'qnashuv shaklini faqat o'yinchidan 80 m ichida yoqish (`CollisionShape3D.disabled`) | server qadami −0,15 ms/tik | Past-o'rta (o'yinchi faqat yaqindagiga uriladi; radar/raycast ishlatsa tekshiring) | 1 soat | `PERF_TL server+car`; to'qnashuv sinovi |
| T7 ✅ | **Bajarildi:** `ImporterMesh.generate_lods`; yuklashda vaqt ketmasin deb `tests/bake_far_lods.tscn` oldindan pishiradi (`assets/cars/lod/baked/*.res`, 1,3 MB; model o'zgarsa qayta ishga tushiring, fayl bo'lmasa o'yinda yasaladi). Nexia: 6,1k → 3k / 1,5k / 760 / 130 uchburchak. Skrinshot farqi shovqin darajasida. Avvalgi reja: Uzoq model (`_model_parts` dagi `merged`) uchun LOD: `ImporterMesh.generate_lods()` yoki 100 m dan nariga `*_lod.glb` proksisi | shaharda −30…40k uchburchak, qishloqda −20k | Past | 1 soat | `PERF_DRAW traffic:far_body` tris; skrinshot 60–150 m |
| T8 ✅ | **Bajarildi** (`CarMerge`, V1 bilan bir kod): kuzov, oyna, ko'zgu va boshqa harakatsiz qismlar bitta mesh (sodda PBR sirtlar bitta sirt, rang/metall/g'adirlik cho'qqida), har g'ildirak bitta sirt, bir xil yonadigan chiroqlar (masalan Nexia ning uchta chap ko'rsatkichi) bitta mesh. Mesh model boshiga bir marta yasaladi va keshda. Yaqin mashina 46 → 20 (Nexia) … 22 → 13 (avtobus) draw. Yuk mashinasi/evakuator (custom vertex kanalli `keep_` materiallar) kuzovi birlashtirilmaydi. Soya proksisi o'zgarmadi. Narxi: yaqin modelning avtomatik LOD i yo'qoladi (shahar qo'zg'almas ko'rinishda +12k uchburchak) va yuklash +65–110 ms. Avvalgi reja: Yaqin modelda statik sirtlarni material bo'yicha birlashtirish (kuzov qismlari), chiroqlar alohida; soya proksisini bitta mesh qilish | ~8 → ~4 draw / yaqin mashina; to'xtatishda −10…15 soya draw | O'rta (chiroq almashinuvi saqlanishi kerak) | 3 soat | `PERF_DRAW traffic:*`; skrinshot yonma-yon |

### 4.2. O'yinchi mashinasi (`game/src/vehicle/car.gd`) — egasi: vehicle ishchisi

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| V1 ✅ | **Bajarildi** (`game/src/vehicle/car_merge.gd`): qatlam bo'yicha (tashqi `LAYER_EXTERIOR` / umumiy) harakatsiz qismlar bitta mesh, sodda sirtlar `car_merged` shaderida bitta sirt (StandardMaterial3D bilan bir xil yorug'lik; kabina — `shadows_disabled`, faralar ichi — `cull_disabled`); bo'yoq (livery `next_pass` i bilan), oyna, `lamp_red` linzalar (orqa chiroq bilan yonadi) alohida sirt; chiroqlar, `Gauge*`, rul, g'ildiraklar alohida tugun (rul va g'ildiraklar o'z ichida birlashgan). Ikkala raqam bitta mesh. `HeadlampInsides`: 10 → 3. Chase 62 → 33, kokpit 30 → 16 draw. Tekshirildi: Cobalt, Nexia, Gentra, Onix, Gazelle — chase/kokpit, kunduz/tun, mayoq, livery, raqam. Avvalgi reja: `_load_model` da harakatsiz qismlarni material bo'yicha bitta mesh'ga birlashtirish (g'ildirak, rul, chiroqlar, eshik — alohida qoladi) | 62 → ~20 draw: trassada sahna draw'lari −40 %; telefonda render CPU −0,5…1 ms | O'rta (kokpit qatlami `LAYER_INTERIOR`, livery, bo'yoq almashinuvi) | 3–4 soat | `PERF_DRAW player_car`; chase/kokpit skrinshotlari |
| V2 ⏸ | **Qilinmadi:** V1 dan keyin birlashgan mesh'larda avtomatik LOD yo'q (`lod_bias` ta'sir qilmaydi); egasi LOD bo'yoqda burma berganini aytgan (car.gd izohi), telefon kadri draw bilan cheklangan. Kerak bo'lsa: birlashgan mesh'ga faqat 30 m dan nariga LOD. Avvalgi reja: Chase/top kamerada telefonda `lod_bias` 4 → 2 (kokpitda 4 qoladi) | 71k → ~40k uchburchak | Past-o'rta (LOD sakrashi ko'rinmasin) | 30 daq | skrinshot, `prims` |

### 4.3. Odamlar (`game/src/people/*`, `person_skin.gdshader`) — egasi: people ishchisi

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| P1 ◐ | **Qisman:** turganlar (bekat, post, suhbat) klipni shaderda o'ynaydi (`rate > 0`, skript yozmaydi); yuruvchilar skriptda qoladi — tezlik va qadam fazasi (yurish↔yugurish sinxroni) kadr bo'yicha kerak. Avvalgi reja: Klipni shader o'ynasin: `custom_a(..., rate)` (shader `frame + TIME * rate` ni allaqachon biladi); custom data faqat klip yoki tezlik o'zgarganda yoziladi | −30 % `PedestrianSystem._process` | Past (oyoq sirpanmasligi: tezlik o'zgarsa yangi rate) | 1 soat | `PERF_SYS people`; `people_compare` |
| P2 ✅ | **Bajarildi:** uzoq yuruvchilar juft/toq navbat bilan har 2-kadrda. Avvalgi reja: `_lod_dist` dan uzoq piyodalar har 2-kadrda (`dt*2`, juft/toq navbat) | −25…35 % | Past | 1 soat | `PERF_SYS people` 0,4 → ~0,25 ms |
| P3 ⏸ | **Qilinmadi** (kichik foyda; `_report` va `--people-log` holat nomlarini ishlatadi). Avvalgi reja: Issiq yo'lda `str(w["state"])` → int enum; `counts` ni har kadr qayta yaratmaslik | −10 % | Past | 1 soat | — |
| P4 ✅ | **Bajarildi:** har kutayotgan uchun 5 Hz (`w["mc"]`). Avvalgi reja: `_may_cross` (har kutayotgan piyoda uchun barcha mashinalarni aylanadi) — 5 Hz | kichik (zebrada ko'p odam bo'lsa sezilarli) | Past | 15 daq | — |
| P5 ◐ | **Qisman:** LOD1 — aralashuvsiz va 2 suyak (`max_bones = 2`, "far" material), LOD1 soyasiz; LOD0 soyasi hali sifat bo'yicha (15 m chegarasi qilinmadi: telefonda LOD0 baribir 22 m da tugaydi, 15–22 m oralig'i uchun har tanaga yana bitta MultiMesh = +draw kerak bo'lardi — foyda kichik, 2026-11-14 C ishchisi). Avvalgi reja: Shader: LOD1 da aralashuvsiz (`COLOR.a = 0` — 48 emas 24 texelFetch), LOD1 bake'da 2 ta suyak; LOD0 soyasi faqat 15 m ichida | telefon GPU −0,1…0,3 ms (gavjum joyda) | Past | 2 soat | skrinshot, GPU ms telefonda |
| P6 ✅ | **Bajarildi:** `PeopleKit.warm()` yuklashda barcha tana, rekvizit va materiallarni yuklaydi va `ShaderWarmup` ga beradi; telefonda tekshirish qoldi. Avvalgi reja: To'xtatishda haydovchi (PersonActor) va `PlayerWalker` mesh/materiallarini yuklashda tayyorlab qo'yish (`ShaderWarmup.register`, oldindan `load`) | 39 ms + 87–134 ms uzilishlar yo'qoladi (telefonda 0,2–0,5 s) | Past | 1–2 soat | `--test-stop --perf`: `PERF2_HITCH` yo'q |

### 4.4. Shahar, yuklash, render (`game/src/city/*`, `autoload/*`, `project.godot`) — egasi: unumdorlik

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| C1 | **Bajarildi:** asfalt bo'laklariga ko'rinish masofasi (tuman to'liq bo'lgan joygacha + bo'lak yarim diagonali) | shaharda −28 sahna draw (−15 %), trassada −3 | Yo'q (skrinshot farqi shovqin darajasida) | — | 5-bo'lim |
| C2 | **Bajarildi:** `TrafficLight._process` faqat yashil miltillaganda, material faqat holat almashganda; `SignalController` 20 Hz | 0,075 → 0,007 ms/kadr | Yo'q (chiroq ≤ 0,05 s kech) | — | 5-bo'lim |
| C3 ✅ | **Bajarildi** (`game/src/city/city_cache.gd`): birinchi qurilishdan keyin bo'lak mesh'lari, to'qnashuv yuzalari va qurilishdan chiqadigan ma'lumot (chiroq boshlari, radarlar, odamlar, daraxt nuqtalari, oqlangan tanalar, zebra, piyoda halqalari, qishloq belgilari, RNG holati) bitta siqilgan `.res` ga — `user://city_cache/<shahar>_q<sifat>[_lite].res` (+ `.json` manifest; ~6,6 MB). Kalit — shahar JSON md5 + sifat + lite + `CityBuilder.CACHE_VERSION` + dvigatel va o'yin versiyasi; muharrir build'ida yana quruvchi skriptlar (`city_builder`, `block_builder`, `rural_builder`, `road_network`, `city_cache`, `mesh_util`, `proc_geo`) va `assets/props` md5 — ishlab chiqishda eski kesh o'qilmaydi (eskirsa log nima o'zgarganini aytadi). Yozish: eski manifest o'chiriladi, fayl vaqtinchalik nomga yoziladi, md5 olinadi, qayta nomlanadi, keyin manifest (vaqtinchalik + qayta nomlash). O'qish: manifest kaliti, fayl hajmi, md5, resurs ichidagi kalit va har mesh'ning cho'qqi soni tekshiriladi; xato bo'lsa qayta quriladi va ustidan yoziladi. `RuralBuilder` o'zgarmadi (u faqat `CityBuilder` bo'laklariga yozadi — hammasi keshga kiradi). Brauzerda o'chiq. Issiq yuklash −1,2 s (telefon taqlidi, 2-bo'lim). Avvalgi reja: `ResourceSaver` bilan bo'lak mesh'lari + to'qnashuv, kalit — `region.json` + sifat + lite + `CACHE_VERSION` | telefonda yuklash −2…3 s (1,2 s → ~0,2 s kompyuterda) | O'rta (kod o'zgarganda `CACHE_VERSION` ni oshirish esdan chiqmasin — eksport qilingan o'yin faqat shu va o'yin versiyasini biladi) | 1 kun | `LOAD step city`; `tests/city_cache_check.tscn` |
| C4 ↻ | **O'zgartirib bajarildi:** dangasa yaratish **rad etildi**, o'rniga mashina modellari yuklash ekranida oqimlarda yuklanadi (`game/src/traffic/model_preload.gd`; `patrol.gd` boshida `ModelPreload.start`, traffic yaratilgach `finish`). O'lchov: traffic yaratishning asosiy qismi mashina sahnalarini diskdan o'qish edi (har modelning birinchi `load()`i). Oldindan yuklangandan keyin ham bitta to'liq traffic modeli asosiy oqimda ~8 ms (telefon taqlidi: 20 mashina 155–162 ms) — telefonda ~20–25 ms, ya'ni mashina birinchi marta yaqinlashganda 60 fps kadridan uzun uzilish (4.1 dagi `visible` almashinuvi 18–34 ms uzilish bergani kabi). Dangasalik yuklashdan yana ~0,1 s olardi, lekin o'yin paytiga uzilish qo'shardi. `traffic_system.gd` o'zgarmadi. Headless'da o'chiq (dummy renderer mesh xotirasi oqimlarga chidamaydi). Natija: traffic qadami −0,37 s (telefon taqlidi), −0,5 s (kompyuter). Avvalgi reja: to'liq mashina sahnalarini dangasa yaratish | yuklash −0,3 s (telefonda ~1 s) | O'rta (birinchi ko'rinishda hitch bo'lmasin — yuklash ekranida isitish) | 3 soat | `LOAD step hud (previous traffic ...)` |
| C5 ✅ | **Bajarildi** (`CityBuilder._sign_draws`): Yuqori sifatdan pastda belgi ustuni va plitasi soya tashlamaydi. Shahar ko'rinishida soya tashlovchilar 21 → 13 draw (7-bo'lim). Avvalgi reja: Belgilar soyasi faqat Yuqori sifatda (daraxt va ustunlar siyosati kabi) | 35 m ichida −6…8 soya draw | Kichik vizual (belgi ustunining soyasi) | 15 daq | skrinshot; qaror egasi bilan |
| C6 ✅ | **Bajarildi, rejadan yaxshiroq:** ustun, taxta, korpus va 3 linza bitta mesh, `traffic_light.gdshader` (linza UV.x = 1/2/3, `lit` uniform); 5 ta yonish holati — bitta shaderning 5 materiali (instance uniform kerak emas). Svetofor 4 → 1 draw; chorrahada 16 → 4. Avvalgi reja: Svetoforning 3 linzasini bitta draw (instance uniform bilan shader) | chorrahada −2 draw / svetofor (−8…16) | O'rta (Compatibility da instance uniform tekshirilsin) | 2 soat | `PERF_DRAW city:traffic_lights` |
| C7 ⏸ | **Telefonda sinash uchun bayroq:** `--shadow-size=1024` (loyiha sozlamasi 2048 qoladi); qaror telefon rasmi va GPU ms dan keyin. Avvalgi reja: Telefonda soya xaritasi 2048 → 1024 (`directional_shadow/size.mobile`) — faqat telefonda GPU o'lchab | telefon GPU −0,2…0,5 ms (taxmin) | Vizual: soya qirrasi yumshoqroq | 5 daq | telefonda GPU ms va skrinshot |
| C8 ⏸ | **Qilinmadi:** kompyuterda GPU o'lchovi taqiqlangan; telefonda o'lchab qaror. Avvalgi reja: Occlusion culling (binolar uchun `ArrayOccluder3D` CityBuilder da) | shaharda traffic/odam/daraxt draw'lari kamayadi | O'rta (Embree CPU narxi telefonda) | 1 kun | faqat telefonda o'lchab qaror |

### 4.5. UI va boshqalar

- To'xtatish panelida UI draw'lari 45 → 74–84 (`ui/*`). UI egasi tekshirsin: bir xil
  stylebox'lar, matn shriftlari bitta atlasda.
- HUD 0,05 ms/kadr, kamera 0,04, director + conduct 0,03 — byudjet ichida.

## 5. Bajarilgan o'zgarishlar (2026-11-13)

| Fayl | O'zgarish | Natija |
|---|---|---|
| `game/src/debug/perf_probe.gd` (yangi) | 1-bo'limdagi o'lchov | — |
| `game/src/debug/perf_detail.gd` (yangi) | `--perf-detail` | — |
| `game/src/autoload/debug_shots.gd` | `--perf` bilan PerfProbe yaratiladi, chiqishda xulosa | — |
| `game/src/game/patrol.gd` | `--perf` yurishida oyna fokusni yo'qotsa pauza qilinmaydi (aks holda o'lchov to'xtardi) | — |
| `game/src/city/city_builder.gd` | asfalt bo'laklari ko'rinish masofasi; qurilish bosqichlari vaqti (`CITY built ... (ms: ...)`) | shahar o'rta: sahna draw 182 → 154, past: 138 → 121 |
| `game/src/city/traffic_light.gd` | `_process` faqat yashil miltillashda; material faqat almashganda | svetoforlar 0,075 → 0,007 ms/kadr |
| `game/src/city/signal_controller.gd` | aspektlar 20 Hz da | (yuqoridagiga kiradi) |
| `game/src/traffic/traffic_system.gd` | T1, T2, T3, T4, T7, T8 (yaqin model va chiroqlar `CarMerge` bilan); `--traffic-seed` | traffic shahar 1,52 → 0,82, trassa 1,13 → 0,49 ms/tik; server+mashina 0,39 → 0,27 |
| `game/src/vehicle/car_merge.gd` (yangi) | statik qismlarni qatlam/material bo'yicha birlashtirish, `car_merged` shader, kesh; `--no-merge` | o'yinchi 62 → 33 draw, yaqin traffic 46 → 20 |
| `game/src/vehicle/car.gd` | `merge_parts` (V1), raqamlar bitta mesh, `lamp_red` linzalar birlashgandan keyin topiladi | — |
| `game/src/vehicle/headlamp_insides.gd` | reflektor/hoshiya bitta, linzalar bitta, lampochkalar bitta mesh | 10 → 3 draw |
| `game/src/vehicle/police_lights.gd` | `apply_livery`: ko'k raqam birlashgan raqam mesh'iga | — |
| `game/src/city/city_cache.gd` (yangi), `city_builder.gd`, `road_network.gd` (`source_path`) | C3: shahar keshi; `CITY built` qatorida `cache ...` va bosqichlar (`ground`, `meshes`, `cache save` / `cache load`, `commit`); `--no-city-cache` | issiq yuklash: shahar 1,33 → 0,44 s (telefon taqlidi) |
| `game/src/traffic/model_preload.gd` (yangi), `game/src/game/patrol.gd` | C4: mashina modellari oqimlarda oldindan; `--no-model-preload` | traffic 0,63 → 0,36 s |
| `game/tests/city_cache_check.tscn` (yangi) | kesh = qurilgan shahar (tugunma-tugun), kesilgan/buzilgan fayl rad etiladi; headless | — |
| `game/tests/bake_far_lods.tscn` (yangi) | uzoq traffic modellarining LOD larini pishiradi → `assets/cars/lod/baked/` | yuklashda ~50 ms tejaladi |
| `game/src/debug/perf_probe.gd`, `perf_detail.gd` | `PERF_CAR`, `--hitch-ms` | — |

Vizual tekshiruv (oldin/keyin, `--no-merge` bilan bir xil yurish): o'yinchi mashinasi 5
modelda chase va kokpit, tun (`--set=weather:"night"`, faralar va orqa chiroqlar), mayoq;
`vehicle_gallery` 55 rasm kunduz / `--lit` / `--night` — farq ikki bir xil yurish
orasidagi shovqin darajasida (evakuator mayog'i tasodifiy fazada); shahar qo'zg'almas
kamera (T7) va trassa/tungi shahar traffic bilan. Xulq: `--test-stop` (PULL stopped),
`--test-flee`, `--radar` xatosiz; `--traffic=40` 90 s — `stuck40=0`, eng uzoq turish 27 s;
qishloqda avtobuslar bekatga kiradi/kutadi/chiqadi (`BUS ... in / wait / out / merged`).

Vizual tekshiruv: bir xil qo'zg'almas kamera (`--view=-330,5,5,-900,8`, shahar g'arbga) va
trassa (`--at=km3.8`) oldin/keyin skrinshotlari. Shahar: 1,15 M pikseldan 207 tasi farq qiladi
(maks. 78/255) — hammasi daraxt toji qirralarida (shamol animatsiyasi; bir xil kod ikki
yurishda 26 piksel farq beradi). Trassa: farq faqat mashina qirralarida (o'tirib qolish).
Yo'l yo'qolmagan.

## 6. Byudjet (telefon, POCO X6, o'rta sifat, 60 fps = 16,7 ms)

Kompyuter ustuni — o'sha byudjetning kompyuterdagi ekvivalenti (÷3, telefonda tasdiqlansin).

| Narsa | Telefon | Kompyuter (`--perf`, telefon taqlidi) | Hozir (shahar gavjum) |
|---|---|---|---|
| Sahna draw (soyasiz) | ≤ 140 | ≤ 140 | 134 (trassa 72) |
| Soya draw (35 m) | ≤ 20 | `PERF_DRAWS` ≤ 20 | 21–35 |
| UI draw | ≤ 50 (to'xtatish paneli ≤ 70) | ≤ 50 | 54 (74–84) |
| Jami draw | ≤ 200 | ≤ 200 | 190 |
| Uchburchak (sahna) | ≤ 200k | ≤ 200k | 208k |
| Soya uchburchagi | ≤ 30k | ≤ 30k | 14–37k |
| Traffic skript | ≤ 2,0 ms/kadr | ≤ 0,65 ms/tik | 0,82 (trassa 0,49) |
| Odamlar skript | ≤ 0,6 ms/kadr | ≤ 0,2 ms/kadr | 0,41 |
| Director + conduct + HUD + kamera | ≤ 0,5 ms | ≤ 0,15 ms | 0,13 |
| Svetoforlar | ≤ 0,05 ms | ≤ 0,02 ms | 0,008 |
| Physics server + C++ mashina | ≤ 1,5 ms/tik | ≤ 0,5 ms/tik | 0,27 |
| Asosiy oqim jami (skript + fizika) | ≤ 5 ms | ≤ 1,7 ms | 1,70 |
| Render oqimi CPU | ≤ 5 ms | ≤ 1,2 ms | 1,17 |
| GPU | ≤ 12 ms | (kompyuter GPU si ko'rsatkich emas) | 0,83 |
| Bir kadr uzilishi | ≤ 50 ms | `PERF2_HITCH` yo'q | 39–134 ms (to'xtatish) |
| Yuklash (ikkinchi ishga tushish) | ≤ 4 s | ≤ 1,5 s | 2,4–2,9 s → **1,23–1,35 s** (C3, C4; shader isitish bilan ochilishi 1,9–2,0 s) |

Xulosa: kompyuterdagi telefon taqlidida shahar gavjum ssenariysi byudjetdan asosan traffic
skripti (T1–T5), o'yinchi mashinasi draw'lari (V1) va to'xtatishdagi uzilishlar (P6) bilan
chiqadi. Birinchi navbat: T1, T2, T3, V1, P6, P1 — kam xavfli, katta foyda. Keyin telefonda
o'lchab (1-bo'lim) C3, C7, T5 haqida qaror.

## 7. Grafika va shader soni (C ishchisi, 2026-11-14)

Kompyuterda o'yin oynada ishga tushirilmaydi (12-hujjat, 1-qoida): quyidagi raqamlar
`--headless` dagi `PERF_DRAWS` taxmini (ko'rinish masofasi + frustum, skript hisoblaydi),
shader ro'yxati (`--warm-list`) va o'zgarishdan oldin olingan GL kesh sanog'idan. GPU ms, rasm
va birinchi ishga tushish vaqti — telefonda (12-hujjat, 4-bo'lim, C ro'yxati).

**Draw (telefon taqlidi `--touch --quality=1`, headless, `--traffic-seed=7 --traffic=20 --people=0`):**

| Ko'rinish | Oldin: sahna / soya draw | Keyin: sahna / soya draw | Sabab |
|---|---|---|---|
| Shahar `--view=-330,5,5,-900,8` | 76 / 21 | 76 / **13** | C5: belgilar 8 → 0 soya draw |
| Chorraha `--view=-420,6,-30,-470,-5` | 47 / 6 | **35** / 6 | C6: svetoforlar 16 → 4 |

Butun shaharda svetofor tugunlari 144 → 36 (36 svetofor). Yangi: daraxt soyasi
(`TreeShade_*`, 3×3 daraxt katagi = 960 m kvadrat bitta MultiMesh) — ko'rinishda taxminan
+2…4 draw, soya o'tishida 0 (telefonda tasdiqlansin).

**Shader soni (birinchi ishga tushish).** Godot GLES3 har yangi shader uchun avval 4 ta
"standart" variant dasturini (rang/rang+instancing/chuqurlik/chuqurlik+instancing) quradi —
ular chizishda ishlatilmaydi — keyin kerakli variantni. O'lchov (kompyuter GL, toza kesh,
shahar markazi, 14 s): 26 shader fayli, **172 sahna dasturi**, shundan 104 tasi (26 × 4)
ishlatilmaydigan standart variantlar. Demak birinchi ishga tushishni eng ko'p qisqartiradigan
narsa — **alohida shaderlar sonini** kamaytirish (har shader ≈ 6–7 dastur).

| | Oldin (`--warm-list`, shahar) | Keyin |
|---|---|---|
| Yer yuzalari | `ground`, `grass`, `crop`, `marking` (4) | `terrain.gdshader` (1, `mode` uniform) |
| Daraxtlar | `foliage`, `trunk` (2) | `tree.gdshader` (1) + `tree_shadow.gdshader` (1, yangi) |
| Svetofor | linza yoniq (emission StandardMaterial3D), linza o'chiq (oddiy) (2) | `traffic_light.gdshader` (1) |
| Daryo | oddiy StandardMaterial3D (1) | "metal" bilan bir xil bayroqlar → o'sha shader (0) |
| **Jami (shahar)** | **25** | **21** (−4, ≈ −26 dastur, −15 %) |

Telefonda birinchi ochilish 17,9 s, shundan patrul yuklanishi 7,9 s — qolgan ~10 s asosan
shader. −15 % dastur ≈ **−1,5 s** (taxmin, telefonda tekshirilmagan).

**Ko'rinish (yangi, `--gfx=old` bilan eskisi):** kechqurun soyadagi joylarga issiq to'ldiruvchi
yorug'lik (`ambient_light_sky_contribution` 0,55 + rang) va ekspozitsiya 1,05 → 1,18 —
oldingi rasmlarda yo'l va yer deyarli qora edi; tun — oy yorug'i (0,2; 0,22; 0,31),
ekspozitsiya 1,35 → 1,5, chiroq dog'lari 0,8 → 1,1; yomg'ir — to'ldiruvchi va nam maysa/chiziq;
kunduz va kechqurun — quyosh tomonga yengil tuman (`fog_sun_scatter`) va uzoqdagi narsalarga
osmon rangi (`fog_aerial_perspective`). Fasad: devor tagida qorayish (0–1,3 m), kunduz oyna
tepasida osmon yaltirashi, tunda do'konlarning bir qismi yopiq, yoqilganlari har xil (issiq /
sovuq), shiftga qarab yorqinroq — oldin hammasi bir xil krem rangli tekis "plita" edi. Daraxt:
tepasi iliqroq, osti sovuqroq; tanada tuproq sachrashi; telefonda (va bulutli/tunda) har daraxt
ostida quyosh tomonga surilgan, barglar orasidan yorug'lik o'tadigan yumshoq soya. Asfaltda
katta, sal silliqroq eskirgan dog'lar.
