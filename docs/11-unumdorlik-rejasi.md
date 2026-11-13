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

| Funksiya | Shahar (20 faol) | Standart sifat, headless (34 faol) | Tikda chaqiruv |
|---|---|---|---|
| `_drive` (hammasi, dt=0) | 53 | 75 | 1 |
| `_bend_speed` (12 × `_path_point`) | 18 | 20 | 1 |
| `_place` (3 nuqta + tugun + 8 g'ildirak) | 10 | 17 | 1 |
| `_player_gap` | 3,7 | 2,9 | 1 |
| `_radar_ahead` | 3,6 | 6,4 | tezlik oshiruvchida |
| `_update_lamps` (har tikda yangi Dictionary) | 2,8 | 5,1 | 1 |
| `_walker_gap` | 1,6 | 4,3 | 1 |
| `_path_point` | 1,6 | 2,5 | ~20–45 |

20 mashina × 53 µs ≈ 1,07 ms; qolgan ~0,5 ms — tashqi sikl (`_path_point`, `_seg_rural`,
`_in_view` har mashinaga, despawn tekshiruvi, `_try_spawn`).

### Kadr uzilishlari (hitch)

To'xtatishda: `PERF2_HITCH ... director physics=38,6ms` — to'xtatish boshlanganda
`PatrolDirector._physics_process` bir tikda 39 ms; piyoda chiqib hujjat panelini
ochishda 87–134 ms kadrlar, skriptlar 6–8 ms, qolgani render/yaratish (birinchi marta
ko'rinadigan material, panel). Telefonda bular 0,2–0,5 s qotish bo'ladi.

## 3. Qimmat joylar (o'lchov bo'yicha, kattasidan)

1. **TrafficSystem._physics_process** — 0,64–1,8 ms/tik kompyuterda: barcha skript
   vaqtining 55–70 %. Telefonda (×3, 14 mashina) ~2,5–4 ms/kadr. Ichida: `_bend_speed`
   ~35 %, `_place` ~20 %, string kalitli Dictionary o'qishlari qolganning ko'pi.
2. **O'yinchi mashinasi draw'lari** — chase kamerada 62 draw, 71k uchburchak (`lod_bias = 4`):
   trassada sahna draw'larining **~60 %**, shaharda ~40 %. Telefonda render CPU (GL draw
   topshiriq) — draw soni bilan o'sadi.
3. **Render oqimi CPU** — 0,9–1,8 ms kompyuterda; telefonda draw boshiga ~10–20 µs
   (GLES drayveri), 200 draw ≈ 3–4 ms. Draw soni — telefon CPU ning ikkinchi qismi.
4. **Traffic grafikasi** — yaqin mashina ~8–9 draw (36 near_model + 11 chiroq ~5 mashinaga);
   uzoq mashina (`FarBody`) LOD siz ~8k uchburchak (shaharda 6 ta = 47k, qishloqda 8 ta = 28k);
   soya proksisi bir mashinaga bir nechta draw (to'xtatishda 20 soya draw).
5. **PedestrianSystem._process** — 0,37–0,41 ms/kadr (18 piyoda), 1,2 ms (60): har piyodaga
   ~20 µs. Telefonda ~1,1 ms.
6. **Physics server + C++ mashina** — 0,19–0,43 ms/tik; shundan ~0,24 ms — 20 ta traffic
   `AnimatableBody3D` har tikda ko'chirilishi.
7. **Soya o'tishi** — kompyuter GPU sining ~25 %; 35 m ichida 21–35 draw (traffic proksilari
   10–20, belgilar 8, fasad 4, metall 4, odamlar 1–2).
8. **To'xtatishdagi uzilishlar** — 39 ms (director) va 87–134 ms kadrlar (yuqorida).
9. **Yuklash** — shahar qurilishi 1,1–1,25 s (telefonda ~3–4 s), traffic 0,3–0,4 s.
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
| T1 | `_bend_speed(car)` natijasini `car["v_bend"]` da saqlash, har 4-tikda qayta hisoblash (`(Engine.get_physics_frames() + i) % 4 == 0`); yoki `_build_segments` da har segment uchun burilish tezligi profilini oldindan hisoblash (qatorlar 2 nuqtali to'g'ri chiziq, faqat burilish yo'llari va trassa egri) | −0,3…0,4 ms/tik (20 mashina) → telefonda −1 ms | Past: burilishga 1/15 s kech sekinlaydi | 1 soat | `--perf-detail`: `_drive` 53 → ~38 µs; `--traffic-log`, burilishda tezlik |
| T2 | `_place`: mashina `_hlod` dan uzoqda yoki ko'rinmasa g'ildirak pivot/spin'larni aylantirmaslik (FarBody da g'ildiraklar mesh ichida) | −0,1 ms/tik | Past | 30 daq | `_place` 10 → ~5 µs |
| T3 | `_update_lamps`: har tikda yangi `want` Dictionary o'rniga uchta bool; `_hlod` dan uzoqda umuman chaqirmaslik (chiroqlar yashirin) | −0,05 ms/tik | Past | 30 daq | `_update_lamps` 2,8 → <1 µs |
| T4 | Uzoqdagi (150 m+, ko'rinmaydigan, `mode == "drive"`) mashinalar har 2-tikda `dt*2` bilan | −25…30 % trassada | O'rta: navbat/chorrahada sakrash; faqat uzoqda | 2 soat | trassa ssenariysi, `--traffic-log` |
| T5 | Mashina Dictionary → tiplangan ichki klass (`class NpcCar: var seg: int; var s: float ...`) | −30…40 % qolgan vaqtdan | O'rta (katta refaktor, API `cars[i]["..."]` ni director/odamlar ham o'qiydi) | 1 kun | barcha `--test-*` bayroqlari, `--perf` |
| T6 | To'qnashuv shaklini faqat o'yinchidan 80 m ichida yoqish (`CollisionShape3D.disabled`) | server qadami −0,15 ms/tik | Past-o'rta (o'yinchi faqat yaqindagiga uriladi; radar/raycast ishlatsa tekshiring) | 1 soat | `PERF_TL server+car`; to'qnashuv sinovi |
| T7 | Uzoq model (`_model_parts` dagi `merged`) uchun LOD: `ImporterMesh.generate_lods()` yoki 100 m dan nariga `*_lod.glb` proksisi | shaharda −30…40k uchburchak, qishloqda −20k | Past | 1 soat | `PERF_DRAW traffic:far_body` tris; skrinshot 60–150 m |
| T8 | Yaqin modelda statik sirtlarni material bo'yicha birlashtirish (kuzov qismlari), chiroqlar alohida; soya proksisini bitta mesh qilish | ~8 → ~4 draw / yaqin mashina; to'xtatishda −10…15 soya draw | O'rta (chiroq almashinuvi saqlanishi kerak) | 3 soat | `PERF_DRAW traffic:*`; skrinshot yonma-yon |

### 4.2. O'yinchi mashinasi (`game/src/vehicle/car.gd`) — egasi: vehicle ishchisi

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| V1 | `_load_model` da harakatsiz qismlarni material bo'yicha bitta mesh'ga birlashtirish (g'ildirak, rul, chiroqlar, eshik — alohida qoladi) | 62 → ~20 draw: trassada sahna draw'lari −40 %; telefonda render CPU −0,5…1 ms | O'rta (kokpit qatlami `LAYER_INTERIOR`, livery, bo'yoq almashinuvi) | 3–4 soat | `PERF_DRAW player_car`; chase/kokpit skrinshotlari |
| V2 | Chase/top kamerada telefonda `lod_bias` 4 → 2 (kokpitda 4 qoladi) | 71k → ~40k uchburchak | Past-o'rta (LOD sakrashi ko'rinmasin) | 30 daq | skrinshot, `prims` |

### 4.3. Odamlar (`game/src/people/*`, `person_skin.gdshader`) — egasi: people ishchisi

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| P1 | Klipni shader o'ynasin: `custom_a(..., rate)` (shader `frame + TIME * rate` ni allaqachon biladi); custom data faqat klip yoki tezlik o'zgarganda yoziladi | −30 % `PedestrianSystem._process` | Past (oyoq sirpanmasligi: tezlik o'zgarsa yangi rate) | 1 soat | `PERF_SYS people`; `people_compare` |
| P2 | `_lod_dist` dan uzoq piyodalar har 2-kadrda (`dt*2`, juft/toq navbat) | −25…35 % | Past | 1 soat | `PERF_SYS people` 0,4 → ~0,25 ms |
| P3 | Issiq yo'lda `str(w["state"])` → int enum; `counts` ni har kadr qayta yaratmaslik | −10 % | Past | 1 soat | — |
| P4 | `_may_cross` (har kutayotgan piyoda uchun barcha mashinalarni aylanadi) — 5 Hz | kichik (zebrada ko'p odam bo'lsa sezilarli) | Past | 15 daq | — |
| P5 | Shader: LOD1 da aralashuvsiz (`COLOR.a = 0` — 48 emas 24 texelFetch), LOD1 bake'da 2 ta suyak; LOD0 soyasi faqat 15 m ichida | telefon GPU −0,1…0,3 ms (gavjum joyda) | Past | 2 soat | skrinshot, GPU ms telefonda |
| P6 | To'xtatishda haydovchi (PersonActor) va `PlayerWalker` mesh/materiallarini yuklashda tayyorlab qo'yish (`ShaderWarmup.register`, oldindan `load`) | 39 ms + 87–134 ms uzilishlar yo'qoladi (telefonda 0,2–0,5 s) | Past | 1–2 soat | `--test-stop --perf`: `PERF2_HITCH` yo'q |

### 4.4. Shahar, yuklash, render (`game/src/city/*`, `autoload/*`, `project.godot`) — egasi: unumdorlik

| # | Nima | Foyda | Xavf | Mehnat | Tekshirish |
|---|---|---|---|---|---|
| C1 | **Bajarildi:** asfalt bo'laklariga ko'rinish masofasi (tuman to'liq bo'lgan joygacha + bo'lak yarim diagonali) | shaharda −28 sahna draw (−15 %), trassada −3 | Yo'q (skrinshot farqi shovqin darajasida) | — | 5-bo'lim |
| C2 | **Bajarildi:** `TrafficLight._process` faqat yashil miltillaganda, material faqat holat almashganda; `SignalController` 20 Hz | 0,075 → 0,007 ms/kadr | Yo'q (chiroq ≤ 0,05 s kech) | — | 5-bo'lim |
| C3 | Shahar mesh'larini keshlash: birinchi qurilishdan keyin `user://city_cache/` ga `ResourceSaver` (bo'lak mesh'lari + to'qnashuv yuzalari), kalit — `region.json` xeshi + sifat + lite + `CityBuilder.CACHE_VERSION` | telefonda yuklash −2…3 s (1,2 s → ~0,2 s kompyuterda) | O'rta (kod o'zgarganda versiyani oshirish esdan chiqmasin) | 1 kun | `LOAD step city`; kesh bilan / kessiz skrinshot bir xil |
| C4 | Traffic: to'liq mashina sahnalarini dangasa yaratish (faqat birinchi marta yaqin LOD kerak bo'lganda) | yuklash −0,3 s (telefonda ~1 s) | O'rta (birinchi ko'rinishda hitch bo'lmasin — yuklash ekranida isitish) | 3 soat | `LOAD step hud (previous traffic ...)` |
| C5 | Belgilar soyasi faqat Yuqori sifatda (daraxt va ustunlar siyosati kabi) | 35 m ichida −6…8 soya draw | Kichik vizual (belgi ustunining soyasi) | 15 daq | skrinshot; qaror egasi bilan |
| C6 | Svetoforning 3 linzasini bitta draw (instance uniform bilan shader) | chorrahada −2 draw / svetofor (−8…16) | O'rta (Compatibility da instance uniform tekshirilsin) | 2 soat | `PERF_DRAW city:traffic_lights` |
| C7 | Telefonda soya xaritasi 2048 → 1024 (`directional_shadow/size.mobile`) — faqat telefonda GPU o'lchab | telefon GPU −0,2…0,5 ms (taxmin) | Vizual: soya qirrasi yumshoqroq | 5 daq | telefonda GPU ms va skrinshot |
| C8 | Occlusion culling (binolar uchun `ArrayOccluder3D` CityBuilder da) | shaharda traffic/odam/daraxt draw'lari kamayadi | O'rta (Embree CPU narxi telefonda) | 1 kun | faqat telefonda o'lchab qaror |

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

Vizual tekshiruv: bir xil qo'zg'almas kamera (`--view=-330,5,5,-900,8`, shahar g'arbga) va
trassa (`--at=km3.8`) oldin/keyin skrinshotlari. Shahar: 1,15 M pikseldan 207 tasi farq qiladi
(maks. 78/255) — hammasi daraxt toji qirralarida (shamol animatsiyasi; bir xil kod ikki
yurishda 26 piksel farq beradi). Trassa: farq faqat mashina qirralarida (o'tirib qolish).
Yo'l yo'qolmagan.

## 6. Byudjet (telefon, POCO X6, o'rta sifat, 60 fps = 16,7 ms)

Kompyuter ustuni — o'sha byudjetning kompyuterdagi ekvivalenti (÷3, telefonda tasdiqlansin).

| Narsa | Telefon | Kompyuter (`--perf`, telefon taqlidi) | Hozir (shahar gavjum) |
|---|---|---|---|
| Sahna draw (soyasiz) | ≤ 140 | ≤ 140 | 154 |
| Soya draw (35 m) | ≤ 20 | `PERF_DRAWS` ≤ 20 | 21–35 |
| UI draw | ≤ 50 (to'xtatish paneli ≤ 70) | ≤ 50 | 54 (74–84) |
| Jami draw | ≤ 200 | ≤ 200 | 209 |
| Uchburchak (sahna) | ≤ 200k | ≤ 200k | 208k |
| Soya uchburchagi | ≤ 30k | ≤ 30k | 14–37k |
| Traffic skript | ≤ 2,0 ms/kadr | ≤ 0,65 ms/tik | 1,57 |
| Odamlar skript | ≤ 0,6 ms/kadr | ≤ 0,2 ms/kadr | 0,41 |
| Director + conduct + HUD + kamera | ≤ 0,5 ms | ≤ 0,15 ms | 0,13 |
| Svetoforlar | ≤ 0,05 ms | ≤ 0,02 ms | 0,008 |
| Physics server + C++ mashina | ≤ 1,5 ms/tik | ≤ 0,5 ms/tik | 0,43 |
| Asosiy oqim jami (skript + fizika) | ≤ 5 ms | ≤ 1,7 ms | 2,63 |
| Render oqimi CPU | ≤ 5 ms | ≤ 1,2 ms | 1,50 |
| GPU | ≤ 12 ms | (kompyuter GPU si ko'rsatkich emas) | 0,83 |
| Bir kadr uzilishi | ≤ 50 ms | `PERF2_HITCH` yo'q | 39–134 ms (to'xtatish) |
| Yuklash (ikkinchi ishga tushish) | ≤ 4 s | ≤ 1,5 s | 2,4–2,9 s |

Xulosa: kompyuterdagi telefon taqlidida shahar gavjum ssenariysi byudjetdan asosan traffic
skripti (T1–T5), o'yinchi mashinasi draw'lari (V1) va to'xtatishdagi uzilishlar (P6) bilan
chiqadi. Birinchi navbat: T1, T2, T3, V1, P6, P1 — kam xavfli, katta foyda. Keyin telefonda
o'lchab (1-bo'lim) C3, C7, T5 haqida qaror.
