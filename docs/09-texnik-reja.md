# 09. Texnik reja

Bu reja ssenariy tasdiqlangandan keyin kod boshlash uchun. Muddatlar taxminiy.

## 1. Asos

Godot 4.7.2 + C++ GDExtension — Avtodrom bilan bir xil. Avtodrom repozitoriysi:
`C:\Users\Vosster PC\Desktop\avtodrom` (ish tartibi: o'sha yerdagi
`.claude/skills/avtodrom-godot/SKILL.md`).

### Avtodromdan olinadigan tayyor qismlar

| Qism | Avtodromdagi joyi | Bu o'yinda |
|---|---|---|
| Mashina fizikasi | `native/src/sim`, `AvtoVehicle` | O'yinchi mashinasi (o'zgarishsiz) |
| Mashina sahnasi, chiroqlar, ko'zgular, bo'yoq | `game/src/vehicle` | O'yinchi mashinasi; patrul chiroq paneli qo'shiladi |
| Boshqaruv (ekran ruli, klaviatura) | `DriverControls`, sozlamalar | O'zgarishsiz |
| Yo'ldagi mashinalar asosi | `traffic_cars.gd` | Boshlang'ich nuqta; qatorli AI uchun qayta yoziladi |
| Avtopilot | `autopilot.gd` | Sinov boti va AI haydovchi asosi |
| Ob-havo, tun, yomg'ir | `EnvironmentSetup`, `Weather` | O'zgarishsiz |
| Shader isitish, yuklash himoyasi | `ShaderWarmup`, `Loading` | O'zgarishsiz (telefon uchun muhim) |
| Sifat darajalari, qurilmani aniqlash | `Settings` | O'zgarishsiz |
| Uch tilli matnlar | `pipeline/i18n_source.py` | O'zgarishsiz |
| Yig'ish skriptlari (Windows, Android, web) | `scripts/build.py` | Moslashtiriladi |
| Web qobig'i, kesh, qisqartirilgan dvigatel | `game/web`, `tools/web_template` | Moslashtiriladi |
| Yo'l belgilari atlasi | `pipeline/make_sign_atlas.py` | O'zgarishsiz |
| Dvigatel va shina ovozi | `AudioSynth`, `EngineSound` | O'zgarishsiz |

### Yangi tizimlar

| Tizim | Hajm | Xavf | Izoh |
|---|---|---|---|
| Shaharni bo'laklab yuklash | O'rta | O'rta | Tumanlar alohida; binolar bitta statik to'rga birlashtiriladi |
| Yo'l grafi va qatorli AI harakati | Katta | **Yuqori** | Eng katta yangi ish. Uzoqdagi mashinalar soddalashtirilgan (fizikasiz) |
| Buzilish generatori va qayd tekshiruvi | O'rta | Past | AI "niyati" → hodisa jurnali → o'yinchi qaydi bilan solishtirish |
| Rejissyor | O'rta | O'rta | Voqealar ritmi; sozlash ko'p vaqt oladi |
| To'xtatish va muloqot | O'rta | Past | Holat mashinasi + ma'lumotli dialoglar |
| Hujjat va baza | Kichik | Past | To'liq interfeys ishi |
| Piyoda rejim (birinchi shaxs) | O'rta | O'rta | Kamera, to'qnashuv, asboblar |
| Odamlar (animatsiya, oddiy AI) | O'rta | O'rta | Umumiy skelet; uzoqda soddalashadi |
| YTH tergovi | Katta | O'rta | Dalil tugunlari, asboblar, ko'rsatmalar, xulosa |
| Ta'qib AI | O'rta | O'rta | Qochoq turlari, Aloqa va Xavf |
| Qidiruv va kamera tarmog'i | O'rta | Past | Asosan ma'lumot va xarita |
| Kuzatuv | Kichik | Past | Sezilish ko'rsatkichi |
| Missiya tizimi va saqlash | O'rta | O'rta | Holat mashinasi; tanlovlar daftari |
| Iqtisod va rivojlanish | Kichik | Past | Bitta jadval |
| Planshet interfeysi | Katta | Past | Ko'p ekran |
| Shikast ko'rsatish | O'rta | O'rta | Deformatsiya + dekal; sinov kerak |

## 2. Repozitoriy tuzilmasi (taklif)

```
avto-tergovchi/
  docs/            loyiha hujjatlari (shu papka)
  game/            Godot loyihasi
    src/           skriptlar: world, traffic, patrol, stop, case, chase, mission, ui, econ
    data/          jadvallar: violations, economy, i18n, cases/, missions/, dialogs/
    assets/        import qilingan modellar
  native/          C++ (Avtodromdagi sim; umumiy modul yoki nusxa)
  pipeline/        Blender va ma'lumot skriptlari
  assets-src/      asl modellar + LITSENZIYALAR.md
  scripts/         build, test
  .claude/skills/  loyiha skillari
```

## 3. Ma'lumotga asoslangan mazmun

Ishlar, missiyalar va dialoglar kodda emas, fayllarda. Bu yangi mazmunni kod yozmasdan
qo'shish va avtomatik tekshirish imkonini beradi.

### Ish fayli (namuna)

```json
{
  "id": "m1_2_ongdan_kelgan",
  "level": 1,
  "truth": {
    "mechanism": "b",
    "guilty": "driver_a",
    "rule": "yhq.chorraha.teng_yollar",
    "summary": "A o'ngdan kelayotgan B ga yo'l bermagan"
  },
  "evidence": [
    {"id": "zarba_nuqtasi", "tool": "belgi", "supports": ["mechanism:b"]},
    {"id": "b_ong_qanot", "tool": "foto", "supports": ["guilty:driver_a"]},
    {"id": "xolida_korsatma", "tool": "sorov", "supports": ["mechanism:b", "guilty:driver_a"]}
  ],
  "statements": [
    {"who": "driver_a", "key": "men_togri_ketayotgan_edim", "false": true,
     "broken_by": ["zarba_nuqtasi"]}
  ],
  "mechanisms": ["a", "b", "c"]
}
```

Tekshiruvchi skript har bir ish faylini tekshiradi: haqiqatning har bir maydoni kamida
ikkita mustaqil dalil bilan qo'llab-quvvatlanadimi; har bir yolg'on gapni sindiruvchi
dalil bormi; chalg'ituvchi dalil boshqa dalil bilan rad etiladimi.

## 4. Unumdorlik byudjeti

Maqsad qurilma: o'rta darajadagi Android telefon (Avtodromda o'lchangan sinf), 60 kadr.

| Ko'rsatkich | Telefon | Kompyuter |
|---|---|---|
| Ko'rinadigan uchburchaklar | ≤ 120 ming | ≤ 600 ming |
| Draw soni | ≤ 120 | ≤ 600 |
| Noyob materiallar (sahnada) | ≤ 40 | ≤ 120 |
| To'liq fizikali mashinalar | 1 (o'yinchi) + 1 (qochoq) | 4 |
| Yaqin AI mashinalar (sodda fizika) | ≤ 12 | ≤ 30 |
| Uzoq AI mashinalar (fizikasiz) | ≤ 20 | ≤ 60 |
| Odamlar (animatsiyali) | ≤ 10 | ≤ 30 |
| Bitta tuman paketi | ≤ 25 MB | — |

Avtodrom saboqlari to'g'ridan-to'g'ri amal qiladi: har kadrda GPU bufer yaratmaslik;
yuklashda shaderlarni isitish; telefonda draw sonini kamaytirish; mashina — sahnaning eng
og'ir qismi.

## 5. Sinov

- **C++ testlari:** fizika (Avtodromdagilar).
- **Ish tekshiruvchisi:** barcha ish fayllari yuqoridagi qoidalarga mos.
- **Yechuvchi bot:** har bir ishni bosh ekransiz rejimda "to'g'ri javob" bilan o'tadi va
  `RESULT` qatorini chiqaradi (Avtodromdagi avtopilot sinovi uslubida). Ish yechilmasa —
  test yiqiladi.
- **Missiya boti:** har bir hikoya missiyasini asosiy yo'l bilan oxirigacha o'tadi.
- **Iqtisod simulyatsiyasi:** jadvalda uch xil o'yinchi.
- **Telefon o'lchovi:** har bob oxirida haqiqiy qurilmada kadr vaqti.

## 6. Bosqichlar

| Bosqich | Mazmuni | Chiqish mezoni | Taxminiy muddat |
|---|---|---|---|
| **B0. Tayyorgarlik** | Repozitoriy, Avtodrom asosini ko'chirish, kulrang bloklardan bitta kvartal | "Qirchang'i" kulrang shaharda yuradi | 1–2 hafta |
| **B1. Mikro sikl** | Yo'l grafi, AI harakati, 5 buzilish, qayd, to'xtatish, bayonnoma, hisobot | 10 sinovchidan 7 tasi ikkinchi navbatni o'zi boshlaydi | 3–4 hafta |
| **B2. Tergov** | Piyoda rejim, M1.2 ishi to'liq, xulosa blanki, 3 andoza | Sinovchi yo'riqsiz ishni yecha oladi | 3 hafta |
| **B3. 1-bob** | Eski shahar, ta'qib, qidiruv, M0.1–M1.5, iqtisod, saqlash | Yopiq sinov: Android va brauzer | 5–6 hafta |
| **B4. 2-bob** | Markaz, massiv, tungi navbat, ziddiyat, doska, laboratoriya | 2-bob oxirigacha o'ynaladi | 6 hafta |
| **B5. 3-bob** | Sanoat zonasi, Halqa yo'li, reydlar, tikanli lenta, sovuq ish | — | 6 hafta |
| **B6. 4–5-boblar** | Shahar atrofi, kuzatuv, dron, operatsiya rejasi, yakunlar | Hikoya to'liq | 8 hafta |
| **B7. Sayqal** | Balans, ovoz, tarjima, do'kon sahifasi, hikoyadan keyingi o'yin | Chiqarish | 4 hafta |

**Tavsiya:** B3 dan keyin 1-bobni "birinchi qism" sifatida ochiq chiqarish va keyingi
boblarni yangilanish qilib qo'shish. Shunda foydalanuvchi fikri erta keladi.

### B0 natijasi (2026-11-12)

Bajarildi:

- Avtodrom asosi ko'chirildi: C++ fizika kutubxonasi (Windows, Android, web), `Car`,
  kamera, boshqaruv, ko'zgular, sozlamalar, 3 til, yuklash ekrani va qotish himoyasi,
  shader isitish, ob-havo.
- Shahar ma'lumotdan quriladi: `pipeline/city/navkent_map.py` → `data/city/navkent.json`
  (54 tugun, 86 yo'l, kesishmalar avtomatik tugunga aylanadi) → `RoadNetwork` →
  `CityBuilder`. 34 kvartal, ~0,75 s da quriladi.
- Harakat: 208 qator, 447 burilish yo'li; AI svetoforga, asosiy yo'l / o'ngdan kelgan
  qoidasiga, chapga burilishda qarshi oqimga bo'ysunadi.
- Patrul mashinasi (Cobalt, avtomat), tom chirog'i va sirena, o'z haydash nazorati
  (tezlik, qizil chiroq, to'qnashuv → intizom), HUD, minikarta, menyu.

O'lchovlar (kompyuter, 3440×1440, renderer "Mobile"): kadr o'rtacha 4,7 ms.
Telefon taqlidi (`--touch`, OpenGL, 1600×900): past sifat 2,2 ms, ~165–210 draw,
~130 ming uchburchak (shundan ~80 ming — o'yinchi mashinasi); o'rta sifat 3,3 ms,
~200–300 draw. Haqiqiy telefonda o'lchash hali qilinmagan.

Ma'lum cheklovlar: odamlar yo'q (model kerak), "Qayd" tugmasi yashirin (B1),
eksport (EXE, APK, web) sozlanmagan, faqat bitta tuman.

### B1 natijasi (2026-11-12)

Bajarildi:

- **Viloyat xaritasi** (`pipeline/city/region_map.py` → `data/city/region.json`): Navkent +
  11,3 km **Tolzor yo'li** + Tolzor shaharchasi. Yo'l shakli — real Urganch–Qo'shko'pir
  yo'lining shaharlararo qismi (OSRM / OpenStreetMap, `reference/osm/`), 0,5 masshtab,
  burilishlar 150 m+ radiusga silliqlangan. 2+2 qator, 100 km/soat; qishloqlarda 70,
  post oldida 40 (YHQ 78–79 — ikkilamchi manbadan tekshirilgan, lex.uz matni o'qilmagan).
- **RuralBuilder:** dalalar (paxta, bug'doy, sholi, poliz, shudgor — `crop.gdshader`),
  kanallar (ko'tarma qirg'oq, ko'prik parapeti), zovurlar, oqlangan tut va terak qatorlari,
  elektr liniyasi, 3 qishloq (hovli, devor, darvoza, sariq gaz quvuri, yon ko'chalar),
  YPX statsionar posti, metan shoxobchasi (navbatdagi mashinalar), bekatlar, km ustunlari,
  aholi punkti / tezlik / foto-video belgilari, qo'zg'almas radarlar (trassada 3, shaharda 2).
- **Harakat:** qatorlar to'ri bilan yaqin joyda paydo bo'lish, trassada 480 m gacha;
  haydovchi turlari (tez yuruvchilar, kamerani biladiganlar); 64 talik raqamlar atlasi;
  5 model; yo'l chetiga to'xtash, avariya chirog'i, qochish; piyodaga yo'l berish.
- **Odamlar:** `PersonKit` — protsedur tana, animatsiya vertex shaderda (bir to'da = bir
  draw); piyodalar zebradan svetofor bo'yicha o'tadi; bekat va postda turganlar;
  o'yinchi piyoda (`PlayerWalker`).
- **Ish sikli:** radar (to'xtab turib 320 m; Radar II harakatda 620 m), "Qayd", kameralar va
  Markaz ratsiyasi, to'xtatish signali, ta'qib (yaqin turilsa taslim bo'ladi), hujjatlar,
  baza, alkotester / suhbat (hid — dalil emas), taumetr, pora taklifi (faqat rad / qabul),
  qaror dalil asosida baholanadi (`docs/05` mukofotlari).
- **Martaba:** `Profile` (user://profile.json): so'm, tanga, tajriba, unvon, asboblar,
  statistika; menyuda asboblar do'koni va xizmat daftari; patrul sozlamalari.
- **Tuzatildi:** B0 da to'qnashuv yuzalari saqlanmagan edi (Packed massiv qiymat bo'yicha);
  real brend belgilari mashinalardan olib tashlandi; patrul mashinasi bo'yog'i va ko'k raqam.

O'lchovlar: kompyuter (3440×1440) shaharda ~5 ms, trassada ~4,2 ms (34 mashina, 36 piyoda).
Telefon taqlidi (OpenGL, past sifat, trassa): 3,2 ms, ~120 draw, ~95 ming uchburchak.
Yuklash: shahar + viloyat ~1,6 s (kompyuterda).

Cheklovlar: odamlar protsedur (haqiqiy model kelguncha); eksport sozlanmagan.

### B1 yakuni: buzuvchilar va navbat oxiri (2026-11-13)

Bajarildi:

- **Qizil chiroq** (`TrafficSystem`, "violators" bo'limi): haydovchilarning ~12 % i
  sariqda to'xtamay davom etadi va qizil yonganidan keyin birinchi 1,5 s ichida
  chorrahaga kiradi. Bu paytda kesishgan yo'l hali turibdi (hammaga qizil 1 s + qizil-sariq
  1,5 s), burilish yo'llari band bo'lsa yoki o'yinchi chorrahada bo'lsa — kirmaydi.
  `SignalController.red_age()` qizil qancha vaqtdan beri yonayotganini beradi.
- **Quvib o'tish:** trassada (100 km/soat zonasi, chorrahadan 400 m+ uzoqda) tez
  yuruvchilarning ~45 % i ichki qatorda sekin mashinaga yetsa, qarshi qator 420 m bo'sh
  bo'lganda qo'sh uzluksiz chiziqni kesib quvib o'tadi. Masofa trassa o'q chizig'i
  bo'yicha (chainage) o'lchanadi: trassa 135 ta qisqa yo'ldan iborat. Qarshidan kelgan
  mashina tormoz beradi; xavf yaqin bo'lsa quvuvchi orqaga qaytadi ("abort").
- **Qayd:** buzilish o'yinchi kamerasi ko'rinishida, yetarli masofada (shaharda 170 m,
  trassada 340 m; tunda ×0,7) va bino to'smagan bo'lsa — HUD da sariq karta va yonib
  turgan "Qayd" (X), 8 s. Yo'l kamerasi yaqinida (qizil 70 m, quvib o'tish 220 m) o'zi
  qayd etiladi, Markaz ratsiyada aytadi. Dalil: ko'z (zaif — haydovchi e'tiroz bildiradi),
  bodi-kamera bilan kuchli. Hujjat panelida dalil satri, bayonnomada yangi band.
- **Ayblovlar** (`DriverFacts`): `red` — o'rta, MJtK 128⁴-m. 2-q., 1 ball; `overtake` —
  og'ir, 128⁹-m., 1 ball (manba: `variant-vision-quiz-main/src/lib/jarimaBallari.ts`,
  196- va 214-qatorlar, VM 296-son qarori 2-ilovasi). Ball faqat inspektor o'zi qayd
  etgan bo'lsa yoziladi (kamera qaydiga yo'q). Jarima summasi (BHM) manbalarda yo'q —
  **tekshirilmagan**, ko'rsatilmaydi. Chiziqni kesib qarshi tomonga chiqish uchun xuddi
  shu jadvaldagi 128⁵-m. 2-q. (1 ball) ham mos kelishi mumkin — qaysi biri qo'llanishi
  manbada hal qilinmagan.
- **Navbat oxiri ekrani** (`ShiftReport`, docs/06 §10): navbat 20 daqiqa (o'yin vaqti),
  pauza menyusidan "Navbatni yakunlash" yoki Intizom 0 bo'lganda erta. To'xtatishlar,
  bayonnomalar, ogohlantirishlar, qo'yib yuborilganlar, to'g'ri / xato qarorlar,
  ta'qiblar, qaydlar; mukofotlar, navbat maoshi (unvon maoshining navbat ulushi; Intizom
  0 da yarmi), pora (alohida, qizil), jami, tajriba; unvon chizig'i (shu navbat qo'shgani
  sariq), yangi unvon, yangi rekordlar (bir navbatdagi pul, tajriba, bayonnoma, to'g'ri
  qaror — `Profile.records`). Raqamlar navbat boshidagi `Profile` nusxasidan.

Tekshiruv: `--test-redlight`, `--test-overtake`, `--test-shift-end[=S]`, `--test-decide`
(skilda; `--test-...` bilan `Profile` alohida faylga yoziladi — `user://profile_test.json`,
o'yinchi martabasiga tegmaydi). 90 s `--traffic=40 --traffic-log` (shahar, km 6, post):
`stuck40=0`, `junction_stuck20=0`, buzuvchi qatnashgan ustma-ust tushish yo'q; shaharda
1 qizil, trassada 1–2 quvib o'tish (bittasi "abort" bilan xavfsiz qaytdi). Oddiy
mashinalar (buzuvchi emas) ba'zan chorrahada bir lahza ustma-ust tushadi (`OVERLAP` satri;
bu tekshiruv yangi, eski harakat mantig'ining xususiyati — alohida ko'rish kerak). Sinov to'xtatishida patrul mashinasi to'xtagan mashinaga yonma-yon
qo'yilganda bir marta ustma-ust tushish ko'rindi (sinov teleporti).

Hali yo'q: intizom koeffitsienti mukofotga (docs/05: navbat oxiridagi mukofot × Intizom —
hozir mukofot darhol to'lanadi, koeffitsient qo'llanmaydi); chorraha kameralari (kamera
tarmog'i, docs/05 §3.3); o'yinchining o'zi chiziqni kesishi ConductMonitor da qayd
etilmaydi; registrator asbobi; quvib o'tish faqat chorrahalardan uzoqlikni tekshiradi,
tezlik zonasi (post oldidagi 40, qishloq 70) belgisiga emas, qator tezligiga qaraydi.

## 7. Xavflar

| Xavf | Chora |
|---|---|
| AI harakati telefonda og'ir | Uch pog'onali soddalashtirish; B1 da birinchi bo'lib o'lchanadi |
| Mazmun hajmi katta (30 missiya) | Boblab chiqarish; ishlar ma'lumot fayllarida |
| Odam animatsiyalari | Umumiy skelet va tayyor animatsiya to'plami; piyoda sahnalar qisqa |
| Shahar yuklab olish hajmi | Tumanlar alohida paket; umumiy atlaslar |
| Qoidalar noto'g'ri ko'rsatilishi | YHQ va jarima jadvali rasmiy manbadan; har bir ishdagi band tekshiriladi |
| Brend va ramzlar | To'qima nomlar, kod 00, o'z ramzimiz |
| Monoton patrul | Rejissyor qoidalari; tezkor rejim; har navbatda bitta cho'qqi |

## 8. Ochiq qarorlar

| № | Savol | Tavsiya |
|---|---|---|
| 1 | Qahramon ismi va jinsi tanlanadimi? | Ha (dialoglar o'zgarmaydi) |
| 2 | Monetizatsiya | Bepul + ixtiyoriy reklama + bir martalik PRO |
| 3 | Mashina nomlari | To'qima nomlar, logotipsiz |
| 4 | Chiqarish tartibi | 1-bob avval, keyingilari yangilanish bilan |
| 5 | Ovozli gaplar | Faqat to'rtta asosiy sahna; qolgani matn |
| 6 | Bo'lim binosi ichida yurish | Birinchi versiyada yo'q (menyu) |
