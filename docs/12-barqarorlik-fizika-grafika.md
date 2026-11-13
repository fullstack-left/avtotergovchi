# 12. Barqarorlik, fizika, grafika va unumdorlik — ish prompti (2026-11-14)

Bu hujjat shu bosqichning bosh prompti: har bir agent va koordinator shunga qarab ishlaydi.
Bajarilganini har bo'lim oxiridagi "Natija" qatoriga yozing.

## 0. Vaziyat

- 2026-11-14 00:31 da POCO X6 (Adreno 710, Android 16, OpenGL/Compatibility) da patrul
  boshlanganidan ~2 daqiqa keyin o'yin yopildi: `SIGSEGV fault addr 0x8` —
  `libGLESv2_adreno.so` ichida, `GodotRenderer.onDrawFrame` → `libgodot_android.so`
  (render chaqiruvi). Undan oldin Godot logida xato yo'q. Crash'dan 3 s oldin o'yinchi
  ekranga bir necha bor bosgan (`MIUIInput` qatorlarida koordinatalar bor).
- Shu kecha o'zgargan narsalar (gumon ro'yxati): `CarMerge` (birlashgan mesh'lar,
  `car_merged` shader), uzoq mashina LOD lari (`generate_lods`, `assets/cars/lod/baked`),
  `ModelPreload` (oqimli yuklash), shahar keshi (bu safar miss — saqlandi), GPU skinning
  (`person_skin.gdshader`, RGBAH tekstura, `texelFetch`), hand prop'lar, `car_beacon`
  shader, qizil chiroq/quvib o'tish, navbat oxiri ekrani, ko'zgular (SubViewport).
- Birinchi yuklash telefonda: patrul 7,9 s (shahar 4,0 s, kesh saqlash bilan), ekran
  ochilishi 17,9 s (shader kompilyatsiyasi).

## 1. Qat'iy qoidalar (hamma uchun)

1. Foydalanuvchi kompyuterda ishlayapti: **kompyuterda o'yin oynada umuman ishga
   tushirilmaydi** (`--bg` ham yo'q — oyna baribir bir lahza ko'rinadi). Kompyuterda faqat
   `--headless` (skript tekshiruvi, loglar, fizika, CPU o'lchovlari). Rasm va GPU o'lchovi
   faqat telefonda (adb `screencap` / o'yinning `--shots` + `adb pull`).
2. Fon jarayonlarini uxlab kutish (sleep-poll) yo'q.
3. Avtodrom repo (`Desktop/avtodrom`) va `Desktop/videodarslar` — faqat o'qish.
4. Hamma narsa to'qima: Navkent, 00 hudud, real brend/odam yo'q. Qoidalar faqat
   foydalanuvchi manbalaridan.
5. Kod va izohlar inglizcha; hujjat va o'yin matni o'zbekcha (lotin). LF qator oxirlari.
6. Har o'zgarish o'lchov bilan: oldin/keyin raqam yoki rasm. Taxmin "taxmin" deb yoziladi.
7. Fayl egaligi (2-bo'lim) buzilmaydi; boshqa egadagi faylga zarur bo'lsa — minimal va
   hisobotda aytiladi. Commit qilinmaydi (koordinator qiladi).
8. Telefon (adb `d7d62961`) faqat **A** ishchisida. Boshqalar telefon taqlidida o'lchaydi:
   `--rendering-method gl_compatibility -- --touch --quality=1`.
9. Shahar geometriyasi yoki materiali o'zgarsa — `CityBuilder.CACHE_VERSION` oshiriladi.
10. Har ish oxirida: `check_scripts` 0 failed; `--test-stop`, `--test-flee`, `--radar`,
    `--test-redlight` headless xatosiz.

## 2. Ishchilar va egalik

| Ishchi | Maqsad | Egalik |
|---|---|---|
| **A. Crash** | Telefondagi crash sababini topish va yo'qotish; uzoq sinovda 0 crash | telefon/adb, `export_presets.cfg`, crash tuzatishi talab qilgan joy (minimal) |
| **B. Fizika** | Mashina va to'qnashuv fizikasi to'g'ri, barqaror, telefonda ham | `src/vehicle/car.gd` (fizika qismi), `src/input/*`, `traffic_system.gd` dagi to'qnashuv/overlap, odam–mashina to'qnashuvi |
| **C. Grafika + unumdorlik** | Telefonda chiroyliroq va tezroq; birinchi ishga tushirish qisqaroq | `src/env/*`, shaderlar (`person_skin` va `car_merged` dan tashqari — ular A bilan kelishib), `project.godot` [rendering], `city_builder.gd` materiallari, `tree_kit`, `sign_factory`, `ShaderWarmup` |

## 3. Qabul mezonlari

- **A:** telefonda 3 ta 10 daqiqalik avtomatik sinov (shahar haydash, trassa, to'xtatish
  oqimi + UI tugmalari) — 0 crash; sabab aniq nomlangan (dalil: simvollangan stek yoki
  bisect natijasi); kerak bo'lsa Godot muammosi uchun aylanib o'tish yo'li.
- **B:** to'qnashuvdan keyin mashina uchib ketmaydi (|v_y| va burchak tezligi chegarada);
  30/45/60 fps da bir xil yurish; chorrahada traffic overlap 0 (`OVERLAP` logi);
  o'yinchi traffic mashinasiga ursa — ikkalasi ham ishonarli to'xtaydi; trotuar, ustun,
  skameyka bilan to'qnashuv to'g'ri. Har biri uchun takrorlanadigan test bayrog'i.
- **C:** telefon taqlidida kadr vaqti yomonlashmaydi (yoki yaxshilanadi), draw ≤ 200,
  uchburchak ≤ 200k; oldin/keyin skrinshotlar (kunduz, kechqurun, yomg'ir, shahar,
  trassa, odamlar yaqindan) — ko'rinish aniq yaxshi; birinchi ishga tushirishdagi shader
  kompilyatsiyasi kamroq.

## 4. Natija

### C. Grafika + unumdorlik (2026-11-14, telefonda tekshirish kutilmoqda)

Kompyuterda faqat `--headless`; rasm va GPU ms — telefonda. Har yangi ko'rinish
`--gfx=old` bilan o'chadi (telefonda A/B uchun). Batafsil: 11-hujjat, 7-bo'lim.

- **Unumdorlik:** C5 (belgilar soyasi faqat Yuqorida) — shaharda soya draw 21 → 13;
  C6 (svetofor bitta draw, `traffic_light.gdshader`) — chorrahada 16 → 4, sahna 47 → 35.
  P5-qoldiq va C8 qilinmadi (sabab 11-hujjatda). C7 — `--shadow-size=1024` bayrog'i,
  qaror telefonda.
- **Birinchi ishga tushish:** shaderlar 25 → 21 (yer yuzalari bitta `terrain.gdshader`,
  daraxt bitta `tree.gdshader`, daryo "metal" shaderida); ≈ −26 GL dasturi (−15 %),
  telefonda ≈ −1,5 s (taxmin). `--warm-list` har shaderni logga chiqaradi.
- **Ko'rinish:** kechqurun va tunda soyalarga to'ldiruvchi yorug'lik va ekspozitsiya
  (oldin yo'l deyarli qora edi), quyosh tomonga tuman, uzoqqa osmon rangi; tunda do'kon va
  derazalar har xil yoqilgan (oldin tekis krem plita); devor tagida qorayish, oynada osmon
  yaltirashi; telefonda daraxt ostida yumshoq soya; daraxt rangi iliq/sovuq; asfaltda eskirish.
- **Tekshiruv (headless):** `check_scripts` 79 / 0 failed; `city_cache_check` 0 farq;
  `--test-stop`, `--test-flee`, `--radar`, `--test-redlight`, `--gfx=old`, tun va kechqurun —
  mendan xato yo'q (B ning `physics_probe.gd` parse xatosi o'sha paytda tahrirda edi).
  `--test-flee` bir marta chiqishda segfault berdi (backtrace yo'q), ikki qayta yurish toza.
- `CityBuilder.CACHE_VERSION` 2 → 3.
- **Ochiq:** shaderlar kompyuterda kompilyatsiya qilinmadi (headless shader qurmaydi) —
  telefondagi birinchi yurishda logda shader xatosi yo'qligini tekshirish kerak; GPU ms,
  draw/uchburchak (`--perf`) va birinchi ochilish vaqti telefonda o'lchanadi.

### A. Crash (2026-11-14)

- **Sabab: Godot 4.7.2 OpenGL rendereridagi xato — 3D MSAA har kadr yangi framebuffer
  yaratadi va eskisini o'chirmaydi.** Bu ichki 3D bufer ishlatilganda bo'ladi
  (render_scale < 1, glow yoki adjustments — bizda doim bor) va GPU multisampled
  render-to-texture'ni qo'llasa (Adreno). `RenderSceneBuffersGLES3::_check_render_buffers()`
  faqat `msaa3d.color` ni tekshiradi, bu yo'lda esa u hech qachon o'rnatilmaydi, shuning
  uchun har `get_render_fbo()` yangi FBO yaratadi. Natijada drayver xotirasi (Native Heap)
  **~19 MB/s** o'sadi va ~2 daqiqada tugaydi.
- **Dalil:**
  1. Rasmiy `Godot_native_debug_symbols.4.7.2.stable.template_release.android.zip` dan
     faqat arm64 `.so` olindi, BuildId mos keldi. Foydalanuvchi crash'i simvollandi:
     `RasterizerCanvasGLES3::canvas_render_items` → `glFenceSync`
     (`rasterizer_canvas_gles3.cpp:568`), ya'ni drayver ichida null.
  2. Telefonda qayta takrorlandi (hech narsa bosilmasa ham, ~95 s va ~2 daqiqa):
     `Scudo ERROR: internal map failure (Out of memory)` — drayverdagi `calloc` da;
     stek: `RenderSceneBuffersGLES3::_check_render_buffers` (MSAA FBO qismi).
  3. `dumpsys meminfo`: Native Heap 335 → 1338 MB, 38 s ichida; EGL/GL mtrack o'zgarmadi.
  4. Bisect (20 s dagi o'sish): oddiy 19,2 MB/s; `--people=0 --traffic=0` 19,6;
     `--no-hud` 18,8; **tuzatilgan −0,2 (tekis)**; `--force-msaa` 19,5.
     ModelPreload, odamlar, traffic va HUD bunga aloqador emas.
- **Tuzatish:** `EnvironmentSetup.msaa_3d_leaks()` — native OpenGL'da (web emas)
  `msaa_3d` o'chiq. Web'da MSAA qoladi (WebGL'da render-to-texture MSAA yo'q). Eski
  holatni qaytarish uchun `--force-msaa` bayrog'i bor. Fayl: `src/env/environment_setup.gd`
  (C egaligidagi fayl, minimal o'zgartirish). Telefonda 3D qirralar endi MSAA'siz;
  o'rniga nima qilishni C hal qiladi.
- **Telefon sinovlari (tuzatilgan APK, `--perf`):**
  - **Shahar** (gaz/tormoz/rul, burilish chiroqlari, kamera, xarita, R↔D): 600 s, 0 crash.
    Native Heap 225 → 223 MB. O'rtacha 88,6 fps (9,8 ms), draw o'rtacha 115, eng ko'pi 143.
    Yuklash: patrul 5,6 s, ekran 8,4 s (kesh `stale` — C ning `CACHE_VERSION` i), WARM
    22 shader 2,7 s. Telefon logida shader xatosi yo'q.
  - **Trassa** (km 3.8, mayoq, sirena, kamera): ~574 s, crash yo'q. Native Heap 216 → 216 MB.
    80,3 fps (12,9 ms), draw o'rtacha 108. Telefon qizib ketgani uchun koordinator o'yinni
    to'xtatdi.
  - **To'xtatish oqimi + UI tugmalari:** qilinmadi (telefon qaytarildi).
- **Yo'lda topilgan:** B ning `physics_probe.gd` i parse xatosi bilan APK'ga tushganda,
  `patrol.gd` dagi `(load(...) as GDScript).new()` release'da yuklashda SIGSEGV berdi
  (01:06). B tuzatgach toza. Tavsiya: `load()` natijasini null'ga tekshirish.
- C ning Vulkan crash'i (`sign_factory.gd:46`) ModelPreload poygasi emas:
  `Can't create buffer ... VkResult -2` = `VK_ERROR_OUT_OF_DEVICE_MEMORY`. Kompyuter GPU
  xotirasi tugagan (bir vaqtda bir necha Godot ishlagan bo'lishi mumkin — taxmin).

### B. Fizika (2026-11-14)

Hammasi `--headless`, `game/src/debug/physics_probe.gd` bayroqlari bilan (skillda).
Raqamlar: avval = asl kod (`before`, 120 Hz) yoki `--physics-legacy` (60 Hz); keyin = hozirgi.

- **Topilgan sabablar:**
  1. Daraxt tanasi va skameyka/urna/gultuvakda to'qnashuv umuman yo'q edi — mashina
     ichidan o'tib ketardi (`tree` 20/40/70: through=YES).
  2. Patrul mashinasi korpusining tagi bamperlargacha tekis ~17 sm: 15 sm bordyur burunni
     ushlab, mashinani g'ildiraklar yetmasdan otib yuborardi (70 km/h: v_y 2,2 m/s,
     18,6° og'ish, 0,6 m ko'tarilish, 0,36 s havoda).
  3. Qattiq jism ustun/daraxtda bir tikda to'xtaydi — butun zarba aylanish va sakrashga
     o'tardi (70 km/h daraxt: bir yurishda mashina ag'darildi, 141°).
  4. Traffic mashinalari kinematik = cheksiz massa: urilgan mashina joyidan qimirlamasdi
     (npc_moved 0,00 m), o'yinchi devorga urilgandek to'xtardi.
  5. Piyodalar patrul mashinasini umuman bilmasdi: 30 s trotuarda 15 km/h — 1268
     "piyoda mashina ichida" tiki; zebra oldida faqat traffic tekshirilardi.
  6. Traffic o'yinchini faqat markazidan (2,2 m) ko'rardi — qiyshiq turgan patrul
     mashinasining burchagiga kirib ketishi mumkin edi.
- **Tuzatishlar:** daraxt tanasi (tur bo'yicha 0,1–0,36 m) va ko'cha buyumlari bo'lak
  to'qnashuviga (`CityBuilder._trunk_collision`, `_prop`; `props` kesh kaliti; kesh
  versiyasi C bilan birga 3); korpus tagi oldi/orqa o'qdan 16°/15° qiyalik bilan
  kesildi (`Car._hull_points`); zarbada (bir tikda Δv > 3 m/s) roll/pitch tezligining
  30 % qoladi, ko'tarilish ≤ 0,6 m/s (`Car.CRASH_*`, ezilish zonasining o'rnini bosadi);
  korpus ishqalanishi 0,35, sakrash 0, CCD yoqiq; traffic urilishida impuls massalar
  bo'yicha bo'linadi (avtobus 11 t ... spark 950 kg), urilgan mashina sirpanib to'xtaydi
  (7 m/s², yon tomonga ≤ 1,6 m, ozgina buriladi), 6 s avariya chirog'i bilan turadi, keyin
  yo'liga qaytadi; o'yinchi izi footprint bo'yicha; piyodalar mashina yo'lidan 3,2 m/s
  bilan chetga chiqadi, yetib kelsa yoniga qo'yiladi (12+, hech kim ostida qolmaydi),
  patrul yaqinlashsa zebraga chiqmaydi; `_walker_gap` mashinaning `lat` siljishini hisobga
  oladi.
- **Zarba sinovi** (`--test-collide`, eng yomon qiymat, 120 / 60 Hz, 40 va 70 km/h):
  ustun, belgi, svetofor — v_y ≤ 0,65 m/s, ω_rp ≤ 0,43 rad/s, og'ish ≤ 3,8°;
  daraxt 70 — v_y 0,93, 4,3°, endi o'tib ketmaydi; bordyur 70 — v_y 1,07 (avval 1,95),
  og'ish 3,6° (avval 18,6°), havoda 0 s (avval 0,36); devor/skameyka 70 — v_y ≤ 1,01,
  ≤ 4,5°; hech qayerda through/flip yo'q; kirib ketish (pen) ≤ 0,19 m bir tik (60 Hz).
  Traffic: orqadan 20/40/70 km/h — urilgan mashina 0,6 / 3,1 / 9,9 m surildi (avval 0);
  yondan — 1,6 m gacha; ikkalasi ham to'xtaydi, avtobus deyarli qimirlamaydi.
- **30/45/60 fps** (`--test-drive`, 60 Hz): tezlanish, tormoz yo'li (11,53 m), burilish
  (0,4045 rad/s) uchala kadr tezligida bit-ma-bit bir xil; 60 Hz va 120 Hz farqi ≤ 2 %
  (tormoz 11,53 / 11,33 m). Kamera interpolatsiyalangan transformdan, physics
  interpolation yoqiq — kamera ofsetining kadrdan-kadrga 2-farqi 0,3–2,4 mm.
- **Piyodalar** (`--test-people`, 80 kishi): mashina ichidagi piyoda-tik 1268 → 3 (uchalasi
  teleport tikida, keyingi kadrda chiqarildi); `--test-redlight` da `WALKER_IN` yo'q.
- **To'xtatish:** `PULLCHECK` — to'xtagan mashina y = 0,000, to'rt g'ildirak ostida yer
  0,000 (tekis, osilmaydi). `--test-stop` dagi `peak_vy 2,3` — sinovning o'zi patrul
  mashinasini 0,35 m balanddan qo'yishi.
- **Traffic 90 s** (`--traffic=40 --traffic-log`, 3 seed + trassa): stuck40 = 0,
  junction_stuck = 0; OVERLAP: 3 yurishdan birida 1 marta (oddiy ikki mashina, (−338, 2)) —
  sabab topilmadi, `OVERLAP` qatori endi segment/s/v/plan ni chiqaradi.
- **Tekshiruv:** `check_scripts` 79 / 0 failed; `--test-stop`, `--test-flee`, `--radar`,
  `--test-redlight` — skript xatosi yo'q.
- **Ochiq:** bitta OVERLAP sababi; 15 sm bordyurga 70 km/h da to'g'ri urilishda ham
  ~0,1 m sakrash qoladi (C++ osma modeli, o'zgartirilmadi); urna ham qattiq (ag'darilmaydi);
  sinov teleporti boshqa mashina ustiga tushishi tekshirilmaydi; telefonda his — A/
  foydalanuvchi sinovi.

(ishchilar to'ldiradi)
