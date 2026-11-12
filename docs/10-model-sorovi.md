# 10. 3D model so'rovi (hozirgi bosqich uchun)

`08-3d-modellar-royxati.md` — butun o'yin uchun to'liq ro'yxat. Bu hujjat esa **hozir**
nima kerakligini aytadi: B0 bosqichi (shahar, mashina, harakat) kod bilan qurildi,
keyingi ikki bosqich (B1 qoidabuzarlik, B2 YTH tergovi) uchun shu modellar kerak.

## 1. Kod bilan yaratilgan — model topish shart emas

Quyidagilar `game/src/city/` da protsedura bilan quriladi va telefonda arzon (bitta
material, bo'lakka bir draw):

- yo'llar, chorrahalar (yumaloq bordyur), chiziqlar, zebra, to'xtash chizig'i;
- bordyur, ariq, trotuar, hovlilar;
- mahalla uylari, devor va darvozalar, do'konli binolar, panel uylar;
- bozor (gumbaz, rastalar), masjid va minora, maktab, park, favvora;
- daraxtlar (chinor, tut, terak, archa, meva), chiroq ustunlari;
- svetoforlar, yo'l belgilari (Avtodrom atlasidan + o'zimizniki), daryo va qirg'oq;
- patrul mashinasining tom chirog'i, sirenasi, YPX bo'yog'i va ko'k raqami;
- shahar tashqarisi: dalalar, kanallar, ko'priklar, qishloq hovlilari, gaz quvuri,
  elektr liniyasi, YPX posti, metan shoxobchasi, bekatlar, radar ustunlari;
- **vaqtinchalik odamlar** (`PersonKit`): inspektor, erkak, ayol, keksa — oddiy tana,
  animatsiya shaderda. Ular ishlaydi, lekin ko'rinishi sodda: quyidagi A bo'limi
  modellari kelgach almashtiriladi.

Bular keyinroq haqiqiy modellar bilan **almashtirilishi mumkin** (masalan bozor gumbazi),
lekin shart emas.

## 2. Sizdan kerak — ustuvorlik tartibida

### A. Odamlar (eng muhim, B1–B2 uchun)

To'xtatish, guvoh so'roqi, piyodalar — hammasi odam talab qiladi. Hozir ularning o'rnida
kod bilan yasalgan sodda odamlar turibdi (B1). Haqiqiy modellar kelsa, ko'rinish keskin
yaxshilanadi; o'yin mantig'i o'zgarmaydi.

| № | Nima | Soni | Izoh |
|---|---|---|---|
| A1 | Umumiy skeletli odam to'plami | 1 to'plam | Hammasi **bitta skelet**da bo'lsin (animatsiyalar umumiy ishlashi uchun) |
| A2 | Inspektor (erkak, ayol) | 2 | Forma yasash mumkin bo'lgan oddiy kiyim; gerb va yozuvsiz |
| A3 | Fuqarolar: erkak, ayol, keksa erkak (do'ppi), keksa ayol (ro'mol), yigit, bola | 6 | Kiyim rangi dasturda o'zgartiriladi |
| A4 | Animatsiyalar | ~15 | Turish, yurish, yugurish, gapirish (2–3 xil), qo'l siltash, hujjat uzatish, qo'l ko'tarish, telefonda gapirish, yerda o'tirish (shok), mashinadan tushish, tayoqcha bilan to'xtatish ishorasi |

**Qayerdan:** Quaternius "Ultimate Modular Characters" yoki "Universal Animation Library"
(CC0, tekin, rigged); animatsiyalar uchun Mixamo (tekin, o'yinda ishlatishga ruxsat).
**Talab:** har biri ≤ 8 000 uchburchak, 1 material (atlas), FBX yoki GLB.

### B. Yo'ldagi transport

Hozir harakatda 3 ta sedan bor (Avtodromdagi Nexia, Cobalt, Gentra). Shahar jonli
ko'rinishi uchun yana kerak:

| № | Nima | Izoh |
|---|---|---|
| B1 | Mikroven (Damas turidagi) | Sizda bor: `Desktop/projects/beta1.0.0/blender/chevrolet_damas.glb` — lekin 18 MB, soddalashtirish kerak. Agar shu modeldan foydalanishga ruxsat bo'lsa, men Blender'da tayyorlab beraman |
| B2 | Yo'ltanlamas (katta krossover) | Hikoyada ko'p (M1.5, "uch yetti", final) |
| B3 | Evakuator (platformali) | Sobirning mashinasi |
| B4 | Shahar avtobusi | Eshiklari ochiladigan bo'lsa yaxshi |
| B5 | Kichik bortli yuk mashinasi | Bozor, qurilish |
| B6 | Moped / skuter | Yetkazib beruvchilar |
| B7 | Gazelle furgoni | Bor (Avtodromda) — model topish shart emas |

**Talab (har bir mashina):**
- logotip va model yozuvlari **olib tashlangan**;
- 4 ta g'ildirak alohida obyekt, nol nuqtasi g'ildirak markazida;
- chiroqlar (old, orqa, tormoz, burilish) alohida obyekt yoki alohida material;
- kuzov ≤ 15 000 uchburchak (uzoq ko'rinish uchun men o'zim soddalashtiraman);
- GLB yoki FBX; litsenziya tijoriy foydalanishga ruxsat beradigan (CC0, CC-BY, sotib olingan).

### C. Tergov va patrul buyumlari (B2 uchun)

Planshet, fotoapparat, ruletka, tayoqcha, konus, to'siq lentasi, fonar, raqamli dalil
belgilari, ratsiya. Har biri ≤ 1 500 uchburchak. Poly Haven va Quaternius'da
tekinlari bor.

### D. Ixtiyoriy (keyinroq)

- Bozor gumbazi, masjid, Ko'hna ko'prik — protsedura variantini go'zalroq qilish uchun.
- PBR teksturalar: suvoq, g'isht, tunuka tom, yo'lak plitkasi (Poly Haven, CC0) —
  binolarni yaqindan boyroq ko'rsatish uchun.

## 3. Qayerga qo'yish

```
avto-tergovchi/assets-src/
  people/       odamlar va animatsiyalar
  vehicles/     mashinalar
  props/        buyumlar
  LITSENZIYALAR.md   har bir fayl: manba havolasi, muallif, litsenziya
```

Fayllarni shu papkalarga tashlab, menga ayting — tekshirib (o'lcham, yuzlar yo'nalishi,
uchburchaklar soni), Blender orqali o'yinga moslab qo'shaman.

## 4. Muhim

- "Editorial" va "non-commercial" litsenziyali modellar yaramaydi.
- Haqiqiy brend nomi, logotip, davlat gerbi, YPX ramzi bo'lmasin.
- Mashina modelida ichki salon shart emas (faqat o'yinchi mashinasida kerak).
