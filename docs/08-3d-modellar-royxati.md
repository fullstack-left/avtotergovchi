# 08. 3D modellar va boshqa materiallar ro'yxati

Modellarni tayyorlashdan oldin shu hujjatni oxirigacha o'qing: nechta, qaysi tartibda va
qanday talablar bilan kerakligi shu yerda. Ustuvorlik: **P0** — prototip va 1-bob,
**P1** — 2–3-boblar, **P2** — 4–5-boblar.

## 1. Umumiy talablar

| Band | Talab |
|---|---|
| Format | `.glb` (glTF 2.0). Asl manba fayl (`.blend`, `.fbx`) ham saqlanadi |
| O'lcham | 1 birlik = 1 metr; haqiqiy o'lchamda |
| Nol nuqta | Yerda, modelning o'rtasida |
| Teksturalar | PBR: rang, normal, g'adir-budurlik/metall birlashtirilgan. Kichik narsalar umumiy atlasda |
| Nomlash | Lotin harflari, bo'sh joysiz: `sedan_a.glb`, `bino_mahalla_03.glb` |
| Yuzlar yo'nalishi | Blender'da "backface culling" yoqib tekshiring: teskari yuzlar Godot'da teshik bo'lib ko'rinadi |
| Litsenziya | Har bir model uchun manba va litsenziya `assets-src/LITSENZIYALAR.md` ga yoziladi. Faqat tijoriy foydalanishga ruxsat berilganlari (CC0, CC-BY, sotib olingan). "Editorial" va "non-commercial" yaramaydi |
| Brendlar | Mashinalardan logotip va model yozuvlari olib tashlanadi; o'yinda to'qima nomlar |
| Ramzlar | Haqiqiy idora gerbi, yeng belgisi, haqiqiy raqam kodi ishlatilmaydi (kod: 00) |

### Byudjetlar

Avtodrom tajribasidan: telefonda asosiy cheklov — ko'rinadigan uchburchaklar (~120 ming),
draw soni (~120) va noyob materiallar soni (~40; har biri telefon brauzerida ~0,45 s
kompilyatsiya).

| Tur | Uchburchak | Material | Tekstura |
|---|---|---|---|
| O'yinchi mashinasi (kabinasi bilan) | 80 minggacha | 8 gacha | 2048 |
| Yo'ldagi mashina | 15 minggacha (+ 4 ming va 800 lik LOD) | 3 gacha | 1024, umumiy atlas afzal |
| Bino bo'lagi (modul) | 200 – 3 ming | 1–2, umumiy atlas | Umumiy 2048 atlas |
| Mo'ljal bino | 15 minggacha | 3 gacha | 2048 |
| Odam | 8 minggacha | 1 | 1024 |
| Buyum | 50 – 1 500 | Umumiy atlas | — |

**Material tejash qoidasi:** yangi model iloji boricha mavjud atlas va materialdan
foydalansin. Yuz xil bino — bitta material bo'lishi mumkin.

### Mashina modeli tuzilishi

Alohida obyektlar bo'lishi kerak (nomlari keyin pipeline skripti bilan birxillashtiriladi):

- kuzov; oynalar (alohida material);
- to'rtta g'ildirak — har biri alohida, nol nuqtasi g'ildirak markazida;
- rul chambaragi (o'yinchi mashinalarida);
- chiroqlar: old, orqa, tormoz, burilish (chap/o'ng), orqaga yurish — alohida obyekt yoki
  alohida material;
- YTH sahnalarida ishlatiladigan mashinalarda: old va orqa bamper, kapot, old qanotlar,
  eshiklar alohida (shikastni ko'rsatish uchun);
- patrul mashinalarida: chiroq paneli alohida.

**Tayyor boylik:** Avtodromda 6 ta sifatli model bor (ikki sedan, xetchbeklar, furgon).
Ular logotipsiz va to'qima nom bilan yo'ldagi mashinalar sifatida ishlatiladi — P0 dagi
mashinalarning yarmi shu bilan yopiladi.

## 2. Transport

### P0 (8 ta)

| Model | Izoh |
|---|---|
| **Patrul sedani "Qirchang'i"** | Eski sedan + chiroq paneli + patrul bo'yog'i; to'liq kabina. Avtodromdagi sedan asosida |
| Sedan A, Sedan B | Avtodromdan |
| Kichik xetchbek | Avtodromdan |
| Mikroven | Kichik yo'lovchi furgoni — shaharning eng ko'p uchraydigan mashinasi |
| Yo'ltanlamas | Katta, qimmat ko'rinishli (M1.5, "uch yetti", finaldagi qora mashinalar — qayta bo'yaladi) |
| Evakuator | Sobirning mashinasi; platformali |
| Moped | Yetkazib beruvchilar |

Taksi — Sedan A ning sariq varianti (alohida model emas).

### P1 (10 ta)

| Model | Izoh |
|---|---|
| **Patrul sedani "Tulpor"** | Yangi; to'liq kabina; asboblar paneli ortida "treker" uchun joy |
| Sport kupe | Kamolaning qizil mashinasi |
| Shahar avtobusi | Eshiklari ochiladigan |
| Kichik bortli yuk mashinasi | Bozor, qurilish |
| Furgon | Avtodromdan |
| Og'ir yuk mashinasi + tirkama | Halqa yo'li, Sanoat zonasi |
| Avtovoz | Ustida 4 ta mashina turadigan (M3.1) |
| Tez yordam | Sirenali |
| Patrul mototsikli | Haydovchisi bilan |
| Eski "klassik" sedan | Ibrohim domlaning mashinasi; tom bagaji bilan va bagajsiz |

### P2 (9 ta)

| Model | Izoh |
|---|---|
| Patrul krossoveri | Shahar atrofi uchun |
| Tezkor patrul mashinasi | Halqa yo'li uchun |
| Yashirin mashina | Oddiy sedan + oyna ortidagi yashirin chiroq |
| **Ko'k yuk mashinasi** | Eski, zanglagan; old bamperida oq-ko'k bo'yoq izi. Kabinasi bo'lishi kerak (M5.2 da o'yinchi haydaydi) |
| Traktor + tirkama | Shahar atrofi |
| Eshak arava | Bitta yon ish uchun |
| Velosiped | Haydovchisi bilan |
| O't o'chirish mashinasi | M5.2 |
| Eski patrul mashinasi (12 yil oldingi) | Muqaddima; "Qirchang'i"ning yangi holati bo'lishi mumkin |

## 3. Odamlar

Hammasi bitta umumiy skeletda (animatsiyalar umumiy bo'lishi uchun).

### P0

| Model | Izoh |
|---|---|
| Inspektor qo'llari (birinchi shaxs) | Forma yengi; planshet, tayoqcha, asbob ushlash |
| Hoshim aka | Keksa, mo'ylovli, forma |
| Inspektor (erkak, ayol) | Umumiy; boshqa ekipajlar |
| Fuqaro erkak × 2, ayol × 2 | Kiyim rangi dasturda o'zgaradi |
| Keksa ayol (Xolida opa) | Ro'mol, fartuk |
| Keksa erkak (Ibrohim domla) | Do'ppi, ko'zoynak |
| Bola | Maktab formasi |

### P1

Davron, Xolmatov, Nilufar (xalat), Sodiqov (kostyum), Sobir (ish kiyimi), Kamola
(kombinezon), Aziz (telefon ushlagan), taksichi Anvar aka, avtobus haydovchisi, ko'cha
supuruvchi, kuyov va kelin (to'y), to'yboshi otaxon.

### P2

Karimova, Vohidov, "Usta" Rahmat, cho'pon, traktorchi, o't o'chiruvchi, shifokor.

Mohira opa va Zilola opa uchun 3D model shart emas: telefon va ratsiya — faqat 2D surat.

### Animatsiyalar

| Guruh | Harakatlar |
|---|---|
| Asosiy | Turish, yurish, yugurish, o'tirish, rulda o'tirish, mashinadan tushish |
| Suhbat | Gapirish (3 xil), qo'l siltash (g'azab), yelka qisish, telefonda gapirish, hujjat uzatish |
| Xizmat | Tayoqcha bilan to'xtatish, 6 ta tartibga solish ishorasi, chest berish, yozish |
| Hodisa | Qo'llarni ko'tarish, yerda o'tirish (shok), yiqilish (sahna), egilib qarash |
| Fon | Supurish, non sotish, yuk ko'tarish, raqsga tushish (to'y) |

## 4. Shahar

### 4.1 Yo'l to'plami (P0)

To'g'ri yo'l (2, 4, 6 qatorli), X va T chorrahalar, aylana, burilish, piyodalar yo'lagi,
bordyur, ariq (ochiq va ko'prikchali), piyodalar o'tish joyi, to'xtash cho'ntagi, bekat.
Chiziqlar teksturada yoki alohida qatlamda.

**P1:** ko'prik, estakada, tutashuv, temir yo'l kesishmasi (shlagbaum bilan).
**P2:** tog' serpantini bo'laklari, to'siqlar, tuproq yo'l.

### 4.2 Tumanlar bo'yicha

| Tuman | Kerakli to'plam | Ustuvorlik |
|---|---|---|
| Eski shahar | Bir-ikki qavatli paxsa va g'isht uylar (8 xil), darvozalar (5 xil), devorlar, bozor gumbazi (mo'ljal), rastalar va soyabonlar, choyxona (so'ri bilan), tandir, masjid minorasi (umumiy ko'rinishda), Ko'hna ko'prik (mo'ljal) | P0 |
| Markaz | 4–9 qavatli ma'muriy binolar (6 xil), do'kon peshtaxtalari, Soat maydoni va soat minorasi (mo'ljal), avtosalon "Oltin G'ildirak" (shisha fasad), favvora, YPX bo'limi binosi va hovlisi | P1 |
| Yoshlik massivi | Panel uylar (4, 5, 9 qavat; 4 xil), maktab, bolalar maydonchasi, garaj qatorlari, teleminora (mo'ljal), shifoxona fasadi | P1 |
| Sanoat zonasi | Omborlar (5 xil), K-7 ombori (ichi bilan), beton devorlar, quvurlar, konteynerlar, servis sexi (ichi bilan), tarozi posti, transformator qutisi | P1 |
| Halqa yo'li | Shovqin to'siqlari, yo'l ko'rsatkich portallari, 14-km ko'prigi (mo'ljal), metan zapravkasi, avtovokzal fasadi | P1 |
| Shahar atrofi | Qishloq uylari (4 xil), dalalar, tut va terak qatorlari, "Ferma" garaji (ichi bilan, yonadigan), dovon manzara nuqtasi, qoyalar | P2 |

### 4.3 Ko'cha buyumlari (P0, umumiy atlas)

Svetofor (3 xil), yo'l belgilari (Avtodromdagi atlasdan), ko'cha chiroqlari, kuzatuv
kamerasi, o'rindiq, axlat qutisi, reklama taxtasi, bekat, panjara, gul tuvagi, elektr
ustuni, quduq qopqog'i, yo'l tuzatish to'siqlari.

### 4.4 O'simliklar

Chinor, terak, tut, archa, buta — har biridan 2 xil; Avtodromdagi daraxt usuli (kam draw).

## 5. Asboblar va dalil buyumlari

### P0

Planshet, tayoqcha, hushtak, fotoapparat, ruletka, konus, to'siq lentasi, raqamli dalil
belgilari (1–10), fonar, ratsiya, bayonnoma daftari.

### P1

Radar, alkotester, taumetr, bodi-kamera, shovqin o'lchagich, lazer o'lchagich, dalil
to'plami (chamadoncha), UV chiroq, tikanli lenta (yig'ilgan va yoyilgan), megafon,
yorug'lik beruvchi konus.

### P2

Dron (parraklari aylanadigan), kishan, tarozi platformasi, o't o'chirgich.

### Hikoya buyumlari

Ota daftari, zanglagan temir quti, xotira kartasi, raqam blanklari to'plami, kuzatuv
qurilmasi (treker), seyf, hisob daftari, servis ruxsatnomasi, yorliqsiz shisha (soxta
dalil), to'y mashinasi bezaklari.

### Hodisa joyi izlari (tekstura va dekal)

Tormoz izlari (to'g'ri, egri, yon surilish), shisha siniqlari, plastik siniqlar, moy va
sovutish suyuqligi dog'lari, bo'yoq izi (5 rang), ezilish va tirnalish dekallari.

## 6. Shikast ko'rsatish

Ikki usul; birinchisi sinab ko'riladi:

1. **Dastur orqali deformatsiya** (zarba nuqtasida kuzov uchlarini ichkariga surish) +
   dekallar + ajraladigan qismlar. Qo'shimcha model talab qilmaydi.
2. **Tayyor shikastlangan variantlar** — faqat hikoya sahnalaridagi 4–5 mashina uchun.

Shuning uchun YTHda qatnashadigan mashinalarda bamper, kapot va eshiklar alohida obyekt
bo'lishi muhim.

## 7. 2D materiallar

| Nima | Soni |
|---|---|
| Qahramon portretlari (dialog uchun; 3D modeldan render qilinadi) | ~25 |
| Interfeys belgilari | ~120 |
| Shahar xaritasi (planshet uchun) | 1 + 6 tuman |
| Hujjat blanklari (guvohnoma, texpasport, polis, ruxsatnoma, yuk xati) — to'qima dizayn | 6 |
| Ishlar doskasi elementlari | ~15 |
| Tasma uchun rasmlar | ~30 |
| Ilova belgisi, do'kon suratlari | — |

## 8. Ovoz

| Guruh | Mazmuni |
|---|---|
| Mashina | Dvigatel (Avtodrom sintezi), sirena (3 xil), megafon, tormoz, urilish |
| Shahar | Bozor, ko'cha, tun, yomg'ir, to'y karnayi, azon uzoqdan |
| Ratsiya | Shovqin, qabul signali; Zilola opa gaplari |
| Ovozli gaplar | Asosiy sahnalar (muqaddima, M3.6, M4.5, M5.4) — o'zbek va rus tillarida; qolgani matn |
| Musiqa | Patrul (sokin), ta'qib (tez), tergov (o'ychan), hikoya mavzusi (dutor ohangi bilan) |

## 9. Tayyorlash tartibi

1. **Hozir (P0):** evakuator, yo'ltanlamas, mikroven, moped; Eski shahar binolari va
   bozor; Hoshim aka va 6 fuqaro; P0 asboblar.
2. Har bir model kelganda: Blender'da tekshirish (o'lcham, yuzlar yo'nalishi, obyektlar
   ajratilganligi) → `.glb` → Godot'ga import → sinov sahnasida surat.
3. P1 modellar 1-bob o'ynaladigan holga kelgandan keyin boshlanadi.
