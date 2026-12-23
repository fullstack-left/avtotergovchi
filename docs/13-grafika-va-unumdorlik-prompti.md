# 13. Grafika, modellar va unumdorlik — ish prompti (2026-12-23)

Sen tajribali 3D rassom-texnik (Blender, Python/bpy) va Godot 4 mobil unumdorlik
muhandisisan. Vazifang: Avto Tergovchi o'yinini professional ko'rinishga keltirish va
shu bilan birga kuchsiz Android telefonda ham barqaror ishlatish. Eng katta kamchilik —
**odam modellari**. Undan keyin shahar, daraxtlar, yo'llar, buyumlar va mashinalar.

Egasi bilan o'zbek tilida (lotin) gaplash. Kod, fayl nomi va commit — ingliz tilida.

## 1. Avval o'qi

1. `CLAUDE.md` va `.claude/skills/avto-tergovchi/SKILL.md` — buyruqlar, bayroqlar, tuzoqlar.
2. `docs/11-unumdorlik-rejasi.md` — o'lchovlar, byudjet, **sinab ko'rib rad etilgan** yechimlar.
3. `docs/12-barqarorlik-fizika-grafika.md` — crash sababi va oxirgi grafika o'zgarishlari.
4. `assets-src/people/CONVENTIONS.md`, `assets-src/people/MANBALAR.md` — odam modellari talablari.
5. Avtodrom loyihasidagi `.claude/skills/avtodrom-godot/SKILL.md` (1.1-bo'limdagi repo) —
   telefon tajribasi. U repozitoriyni **o'zgartirma**, faqat o'qi.

Bularda yozilgan narsani qaytadan kashf qilma. Hujjatdagi raqam eski bo'lishi mumkin:
muhim qarordan oldin o'zing o'lcha.

### 1.1. GitHub orqali ishlash

- Repo: `https://github.com/fullstack-left/avtotergovchi` (**yopiq qolsin**: ba'zi modellar
  litsenziyasi fayllarni ochiq tarqatishga ruxsat bermaydi).
- Asos loyiha: `https://github.com/Hoffenuz/avtodrom-v300`. Hujjatlardagi `Desktop/avtodrom`
  va `C:\Users\...\avtodrom` — shu repo. Ochilmasa, egasidan ruxsat so'ra.
- Har bosqich: yangi branch → commit → push → pull request. PR matnida oldin/keyin suratlar va
  raqamlar. `main` ga to'g'ridan-to'g'ri push qilma.
- Vaqtinchalik fayllar, APK, kalit va parolni commit qilma. 100 MB dan katta faylni GitHub
  qabul qilmaydi. Asl model faylini takror-takror almashtirma: tarix kattalashib ketadi.

Bulutda (Linux) ishlayotgan bo'lsang:
- Godot 4.7.2 Linux versiyasini va Blender'ni rasmiy saytidan o'rnat (egasidagi versiya 5.1).
- Mashina fizikasi kutubxonasining Linux varianti repo'da **yo'q**. Avtodrom reposini
  `--recursive` bilan klon qilib, `native/` da
  `python -m SCons platform=linux target=template_debug` yurgiz, chiqqan
  `game/bin/libavtodrom.linux.template_debug.x86_64.so` ni bu loyihaning `game/bin/` iga ko'chir.
- Skilldagi `G=` va `py` buyruqlarini Linux yo'llariga moslab ishlat.
- 3D surat uchun `xvfb-run` va Mesa'ni sinab ko'r. Bu faqat ko'rinish uchun: undagi fps va
  GPU vaqti hech narsani anglatmaydi.
- **Telefon ulanmaydi.** Fps, xotira va qizishni o'zing o'lchay olmaysan: egasiga aniq
  buyruqlar ro'yxatini ber, natija kelguncha "telefonda tekshirilmagan" deb yoz.

## 2. Hozirgi holat

Dvigatel Godot 4.7.2; telefonda OpenGL (Compatibility), kompyuterda Mobile renderer.
Blender 5.1 o'rnatilgan. Oxirgi ish 2026-11-14 da bo'lgan; o'shandagi yangi grafikaning
ko'rinishini egasi hali telefonda baholamagan.

### Odamlar (`game/assets/people`, `assets-src/people/review/all.png` ga qara)

| Tana | LOD0 | LOD1 | Muammo |
|---|---|---|---|
| inspector | ~8,8k | ~2,1k | plastmassadek yaltiraydi, yuzi va kiyimi noaniq |
| elder | ~8,8k | ~2,1k | kiyimi o'zbek muhitiga mos emas |
| young | ~8,8k | ~2,1k | sochsiz, matosi yaltiroq |
| man2, woman2 | ~1,3k | ~0,8k | juda past poligonli, qora kostyumdek tana |

- Atigi 5 ta tana, bittasi ayol. Bola, keksa ayol va ayol inspektor yo'q.
- Har tanada faqat bazaviy rang teksturasi bor (≤ 1024 px). Normal, g'adirlik va AO yo'q.
- 22 suyak, barmoq suyagi yo'q: barmoqlar yoyilgan holda qotib turadi.
- 12 klip kod bilan yasalgan (`pipeline/people/make_anims.py`), harakat sun'iy ko'rinadi.
- Olomon `person_skin.gdshader` orqali MultiMesh bilan chiziladi. **Bu tizim tez, uni saqla.**

### Mashinalar (uchburchak soni)

- O'yinchi mashinalari: Nexia, Cobalt, Gentra, Onix, Gazelle 71–94k (18–24 material).
- Traffic `*_npc`: 2,4–6,1k; uzoqda avtomatik LOD bor.
- Damas, Spark, avtobus, yuk mashinasi, evakuator: 12–14k. Traktor: 8k.

### Shahar

Kod bilan quriladi: `game/src/city/` (`city_builder.gd`, `block_builder.gd`,
`rural_builder.gd`, `tree_kit.gd`). Daraxt toji — sharlar to'plami. 160 m bo'laklar,
bo'lakda material boshiga bitta mesh. Buyumlar (`assets/props`) 12–440 uchburchak.

### Unumdorlik (POCO X6, Adreno 710, 2026-11-14)

- Shahar 88,6 fps, trassa 80,3 fps, o'rtacha 108–115 draw, Native Heap 216–223 MB tekis.
- Demak POCO X6 da zaxira bor. **Kuchsiz telefonda (Redmi Note 8, Adreno 610) bu o'yin
  hali o'lchanmagan** — yangi modellar qo'shishdan oldin o'lchanishi shart.

## 3. Qat'iy qoidalar

1. **Hech qanday o'zgarish o'lchovsiz "tezlashtirdi" deb yozilmaydi.** Oldin va keyin raqam.
2. **OpenGL'da 3D MSAA'ni yoqma** — Godot 4.7.2 xatosi har kadr xotira sizdiradi
   (~19 MB/s, ~2 daqiqada crash). Tuzatilgan dvigatel Avtodromda bor (8-bosqichga qara).
3. Litsenziya: faqat CC0, CC-BY (muallif ko'rsatiladi) yoki o'yinda ishlatishga aniq ruxsat
   bergan litsenziya. "Non-commercial", "editorial", litsenziyasi yozilmagan va boshqa
   o'yindan olingan modellar taqiqlanadi. Har fayl uchun manba, muallif, litsenziya va
   havolani `assets-src/LITSENZIYALAR.md` ga yoz. CC-BY mualliflari o'yin titrida ham bo'lsin.
4. Real brend, gerb, YPX ramzi, haqiqiy shaxs yuzi yo'q. 12+: qon, qurol yo'q.
5. Login yoki to'lov talab qiladigan saytni aylanib o'tma. Kerakli modellarning aniq
   havolalar ro'yxatini egasiga ber, ularni egasi yuklab beradi.
6. Yuklab olingan arxiv va `.blend` — ishonchsiz fayl. Har birini alohida bo'sh papkaga och,
   Blenderda avtomatik skriptlarni o'chirib ishlat (`--disable-autoexec`).
7. Asl fayllar `assets-src/**/source/` da o'zgarmay qoladi (git'da bor, repo yopiq). Har o'yin
   modeli `pipeline/` dagi skript bilan **qayta yasaladigan** bo'lsin; qo'lda qilingan
   Blender ishi bo'lsa, `.blend` ni ham saqla va buni hujjatga yoz.
8. Egasining kompyuterida o'yin yoki Blender oynasini ochma: `--headless`, `-b`, surat kerak
   bo'lsa `-- --bg --bg-size=1600x900`.
9. Shahar geometriyasiga ta'sir qiladigan har o'zgarishda `CityBuilder.CACHE_VERSION` ni
   oshir, aks holda telefonda eski shahar ko'rinadi.
10. Telefon sinovi doim test profili bilan (`--perf` yoki `--test-...`). Telefon qizisa to'xta.
11. O'yin mantig'i, hikoya va fizikani o'zgartirma. Yangi branch'da ishla, har bosqich alohida
    commit. `main` ga egasi tasdiqlagandan keyin birlashtir.
12. Sinov o'tishi uchun testni yumshatma. Tekshira olmagan narsangni ochiq yoz.

## 4. Maqsad raqamlar

Bu boshlang'ich byudjet. 0-bosqich o'lchovidan keyin asoslab aniqlashtir.

| | Kuchsiz (Redmi Note 8, past sifat) | O'rta (POCO X6, o'rta sifat) |
|---|---|---|
| Kadr | barqaror 30 fps, 1 % low ≥ 25 | 60 fps, 1 % low ≥ 45 |
| Jami draw | ≤ 150 | ≤ 200 |
| Ko'rinadigan uchburchak | ≤ 200k | ≤ 400k |
| Jami xotira (`dumpsys meminfo`, TOTAL PSS) | ≤ 500 MB | ≤ 700 MB |
| Xotira o'sishi | 15 daqiqa haydashda, birinchi 2 daqiqadan keyin tekis | shu |
| Uzun kadr | haydash paytida 100 ms dan uzun kadr yo'q | 50 ms dan uzun kadr yo'q |
| APK | ≤ 150 MB (hozir ~90 MB) | shu |

Model byudjeti (uchburchak):

| Model | Yaqin | O'rta | Uzoq |
|---|---|---|---|
| Inspektor, suhbatdosh | 10–12k | 2–2,5k | ~600 |
| Piyoda | 5–8k | 1,5–2k | 300–500 |
| Traffic mashinasi | 5–8k | 1,5–3k | 150–800 |
| O'yinchi mashinasi | hozirgi 71–94k dan oshmasin | — | — |
| Daraxt | 600–1500 | 200–400 | 20–60 yoki billboard |
| Ko'cha buyumi | 200–1500 | 50–200 | ko'rinmaydi |

Tekstura: odam 1024 (yaqin suhbatdosh), olomon 512; ASTC/ETC2; mipmap yoqiq; buyumlar
bitta umumiy atlasda. Bir modelda 1 material, zarur bo'lsa 2.

## 5. Bosqichlar

Har bosqich oxirida egasiga oldin/keyin suratlar va raqamlar jadvalini ber. **0, 2 va
3-bosqichdan keyin to'xtab, tasdiq kut** — aks holda yoqmagan uslubda ko'p ish yo'qoladi.

### 0. O'lchov va tadqiqot (kod o'zgarmaydi)

- Loyiha testlarini yurgiz: `check_scripts`, `city_cache_check`, `--test-stop`, `--test-flee`.
- `--perf` bilan ikkala telefonda (ulangan bo'lsa) shahar, trassa va to'xtatishni o'lcha:
  fps, 1 % low, GPU ms, draw, uchburchak, PSS, birinchi va keyingi yuklash vaqti.
- 8–10 ta doimiy ko'rinish (`--view`, `--at`, `--test-stop`) tanla. Keyingi hamma
  oldin/keyin surat aynan shu joylardan olinadi.
- Internetdan o'rgan va xulosani **`docs/14-mobil-grafika-qollanma.md`** ga yoz (har fikr
  yonida havola va bizga qanday tegishli ekani):
  - Godot hujjatlari: 3D optimallashtirish, MultiMesh, visibility ranges (HLOD), mesh LOD,
    occlusion culling, teksturalarni siqish, shader kompilyatsiyasidagi qotish;
  - Android: Perfetto, AGI, `dumpsys meminfo`, low memory killer, Adaptive Performance /
    thermal; Qualcomm Adreno va Arm Mali o'yin bo'yicha qo'llanmalari;
  - tile-based GPU: overdraw, alpha test narxi, framebuffer resolve;
  - GitHub'dagi Godot namunalari va plaginlari. Koddan foydalansang, avval litsenziyasini
    tekshir va muallifni yoz. Tayyor plaginni faqat aniq muammoni hal qilsa qo'sh.
- Shu qo'llanmadan `.claude/skills/mobil-unumdorlik/SKILL.md` yarat: qisqa, faqat
  loyihada tasdiqlangan qoida va buyruqlar.

Natija: hozirgi raqamlar, eng qimmat 5 joy va aniqlangan byudjet. **Tasdiq kut.**

### 1. Xotira va barqarorlik poydevori

- Xotira nimaga ketayotganini ro'yxat qil: teksturalar, mesh, ovoz, shahar keshi, dvigatel.
- Modellar o'yinda faqat kerak bo'lganda yuklansin, ishlatilmaydigani bo'shatilsin.
  Tez-tez yaratiladigan obyektlar uchun pool.
- Kuchsiz telefon uchun haqiqiy past sifat: tekstura o'lchami, ko'rinish masofasi, olomon va
  traffic soni, soya, `render_scale`. Kod: `settings.gd` `detect_quality()`.
- FPS uzoq vaqt past bo'lsa, sifat bosqichma-bosqich tushsin; egasi qo'lda tanlagan
  sifatga tegma (`quality_user`).
- Android'ning xotira tugashi haqidagi xabarida keshlarni bo'shat, ilova fonga ketganda
  chizish va ovozni to'xtat.
- Takrorlanadigan sinov skripti: telefonda 15 daqiqa avtomatik haydab, har 10 s PSS ni yozadi
  va o'sish bo'lsa FAIL beradi. Namuna: Avtodrom reposidagi `scripts/phone_soak.py`.

### 2. Bitta mukammal odam (namuna)

Hammasini birdan qilma. Avval **bitta inspektorni** oxirigacha tayyorla.

- Manba variantlari, shu tartibda sinab ko'r:
  1. MPFB / MakeHuman (Blender kengaytmasi): yuzi, yoshi va jussasi sozlanadigan tana.
     Blender 5.1 bilan mosligini va har kiyim/soch faylining litsenziyasini alohida tekshir.
  2. CC0 yoki CC-BY tayyor rigli modellar (Quaternius, Sketchfab, OpenGameArt).
  3. Hozirgi modelni Blenderda qayta ishlash.
- Blender ishi: toza topologiya (tirsak, tizza, yelkada halqalar), yuqori poligonli modeldan
  normal va AO pishirish, alohida mato/teri/charm g'adirligi, kiyimda burma va chok, aniq yuz,
  soch, tabiiy bukilgan barmoqlar.
- "Plastmassa" ko'rinishning asosiy sababi — hamma sirt bir xil yaltirashi. Mato g'adirligi
  0,8–0,95, teri 0,5–0,65 atrofida; bitta ORM kanali yoki cho'qqi rangida berish mumkin.
- Diqqat: per-vertex yoritishda (`force_vertex_shading`) normal xarita ishlamaydi. Yaqin
  odamga piksel yoritish, olomonga vertex yoritish kabi variantlarni telefonda o'lchab tanla.
  Normal xaritasiz ham yetarli bo'lsin: AO va burmalarni bazaviy rangga pishir.
- 22 suyakli skelet va nomlarni saqla, shunda hamma klip ishlaydi. Barmoq uchun suyak qo'shish
  o'rniga bo'sh musht / yoyilgan / buyum ushlagan qo'l variantlarini ko'rib chiq.
- Animatsiya: yurish, turish, gapirish, tayoqcha bilan to'xtatish. Tayyor harakat (masalan
  Mixamo — egasi o'z hisobidan yuklab beradi) yoki yaxshilangan `make_anims.py`. Oyoq
  sirpanmasin, qadam tezlikka mos bo'lsin.
- `bake_people.gd` va `people_compare.gd` bilan Godot skeleti va shader natijasini solishtir.

Natija: eski va yangi inspektor yonma-yon — yaqindan, 5 m, 20 m, yurishda; GPU va xotira farqi.
**Tasdiq kut.** Yoqmasa, manbani almashtir.

### 3. Bitta mukammal ko'cha (namuna)

Taxminan 150 m shahar ko'chasini oxirigacha tayyorla: yo'l, bordyur, 4–6 bino, daraxtlar,
belgilar, svetofor, bekat va buyumlar. Uslub, rang va yorug'lik shu yerda qaror topadi.
Surat va ikkala telefondagi raqamlarni ber. **Tasdiq kut.**

### 4. Qolgan odamlar

- Kamida: inspektor erkak va ayol; erkak 3, ayol 3, keksa erkak (do'ppi), keksa ayol (ro'mol),
  yigit, bola. Kiyimi zamonaviy O'zbekiston ko'chasiga mos.
- Xilma-xillik yangi tana hisobidan emas: rang niqobi, bosh va soch almashtirish, bo'y farqi.
- LOD2 (300–600) qo'sh, almashish masofasini telefonda ko'zga tashlanmaydigan qilib tanla.
- To'xtatish suhbatida yuz ko'rinadi: ko'z qisish va bosh burish bo'lsa ham yetarli.

### 5. Shahar, daraxt va atrof-muhit

- Binolar: Blenderda **modulli to'plam** (deraza, eshik, balkon, tom, konditsioner, do'kon
  peshtoqi, darvoza, ayvon) va trim-sheet tekstura. `block_builder.gd` ularni joylashtirsin,
  bo'lak boshiga bitta mesh qoidasi saqlansin. Panel uy, mahalla hovlisi, do'kon, bozor gumbazi,
  masjid, maktab, YPX posti O'zbekistonga xos ko'rinsin. Uzoq binolar soddalashsin.
- Daraxtlar: sharlar o'rniga shox-barg kartalari (chinor, tut, terak, archa, meva). Alpha test
  Adreno/Mali'da qimmat: kartalarni bargga zich qirq, overdraw'ni o'lcha, uzoqda billboard.
- Yo'l: asfalt yoriq va yamoqlari, silliq bordyur, ariq, lyuk, eskirgan chiziq, chorrahada
  chiziqlar uzluksizligi. Miltillash va bo'laklar orasidagi tirqishlarni tuzat.
- Belgilar O'zbekiston YHQ raqamlari bo'yicha (skilldagi ogohlantirishga qara), matni o'qiladigan.
- Buyumlar: chiroq ustuni, skameyka, urna, to'siq, bekat, kiosk, reklama taxtasi (to'qima
  brend), sim va ustunlar. Hammasi bitta atlas va MultiMesh.
- Yorug'lik: kun, kechqurun va tun uchun rang muvozanati, tuman va osmon; yumshoq kontakt soya.

### 6. Mashinalar

- Avval ko'zga tashlanadigan nuqson: buzuq normal, burmalangan panel, qatlamlar orasidagi
  miltillash, oyna, fara, g'ildirak arkasi. Keyin silliqlash (weighted normals, bevel).
- **Avtomatik decimate kuzovni buzadi**, egasi buni avval rad etgan. LOD ni qo'lda yoki
  siluetni saqlaydigan usul bilan qil va suratda solishtir.
- Traffic modellari: bitta material, oyna aksi arzon usulda, tasodifiy rang va yengil chang.
- To'qnashuv shakli va g'ildirak markazlarini o'zgartirma. Brend belgilari bo'lmasin.

### 7. UI va professional ko'rinish

Menyu, HUD, to'xtatish paneli va hisobotni bir xil shrift, rang, ikonka va oraliq bilan
tartibga sol. Turli ekran nisbatlarida (16:9, 20:9, planshet) kesilish bo'lmasin, tugmalar
barmoqqa qulay (≥ 48 dp), UI draw ≤ 50.

### 8. Yakuniy unumdorlik

- Eng qimmat joylarni qayta o'lcha: draw, overdraw, soya, shader variantlari, skript vaqti, GC.
- Avtodromning tuzatilgan Android dvigatelini sinab ko'r: MSAA sizishi yo'q, birinchi yuklash
  tezroq, eski Adreno crash'i tuzatilgan. Patch va yo'riqnoma:
  Avtodrom reposidagi `scripts/godot_patches/`, build — `scripts/build.py` dagi `android_engine_templates()`. Mantig'ini shu loyihaga ko'chir, Avtodromga tegma.
- `ShaderWarmup` yangi materiallarning hammasini qamrasin: o'yin paytida birinchi marta
  ko'ringan model kadrni qotirmasin.
- 11-hujjatda rad etilgan yechimni faqat sharoit o'zgargani isbotlansa qayta ko'r.

## 6. Har bosqichda tekshiruv

- `--import`, `check_scripts` (0 failed), `city_cache_check` (ok), `--test-stop`,
  `--test-flee`, `--test-redlight`, `--test-collide=all`, `--test-people`.
- Blender: teskari normal, teshik, UV ustma-ustligi, og'irliksiz cho'qqi, masshtab (1 birlik =
  1 m), oyoq tagi z = 0. Buni skript avtomatik tekshirsin.
- Bir xil 8–10 ko'rinishdan suratlar. Suratni o'zing ochib ko'r, tanqidiy baho ber: yaqindan
  sun'iy ko'rinsa, "tayyor" dema.
- Ikkala telefonda raqamlar 4-bo'limdagi byudjetda. Telefon ulanmagan bo'lsa, natijani
  "telefonda tekshirilmagan" deb yoz va egasidan ulashni so'ra.
- 15 daqiqalik xotira sinovi: o'sish yo'q, crash yo'q.
- `docs/11` dagi jadvallar, `LITSENZIYALAR.md` va skill yangilangan.

## 7. Hisobot shakli

Har bosqich oxirida qisqa: nima o'zgardi; oldin/keyin suratlar; raqamlar jadvali (fps, 1 % low,
draw, uchburchak, PSS, APK); yangi modellar manbasi va litsenziyasi; tekshirilmagan narsalar;
egasidan kerak narsalar (yuklab olish, telefon ulash, qaror).

**0-bosqichdan boshla.**
