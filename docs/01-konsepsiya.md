# 01. Konsepsiya

## Bir jumlada

**Avto Tergovchi** — Navkent degan to'qima o'zbek shahrida yo'l-patrul xizmati inspektori
bo'lib ishlaydigan ochiq dunyoli 3D o'yin: ko'chada qoidabuzarlikni aniqlaysan, qochganni
quvasan, yo'l-transport hodisalarini tergov qilasan va otangning o'n ikki yil oldingi
"baxtsiz hodisasi" ortidagi haqiqatni ochasan.

## O'yinchi fantaziyasi

"Men shaharni biladigan, ko'zi o'tkir va sotilmaydigan inspektorman. Menga yolg'on
gapirishadi, pora taklif qilishadi, mendan qochishadi — lekin dalil men tomonda."

## Janr, platforma, hajm

| Band | Qaror |
|---|---|
| Janr | Ochiq dunyoli patrul simulyatori + detektiv + hikoyali sarguzasht |
| Kamera | Haydashda: kabina va orqadan; piyoda: birinchi shaxs |
| Platforma | Android (asosiy), brauzer, Windows |
| Dvigatel | Godot 4.7.2 + C++ GDExtension (Avtodrom asosi) |
| Rejim | Bir kishilik, oflayn |
| Hikoya uzunligi | 10–14 soat (30 missiya); yon ishlar bilan 25+ soat |
| Bitta o'tirish | 5–12 daqiqa (bitta navbat yoki bitta ish) |
| Tillar | O'zbek (lotin), o'zbek (kirill), rus |
| Yosh | 12+ (qon, qurol, so'kinish yo'q) |

## Auditoriya

1. **Avtodrom va avtotestu.uz foydalanuvchilari** (16–30 yosh): YHQni biladi yoki
   o'rganyapti; o'yin shu bilimni "narigi tomondan" ishlatadi.
2. **Mashina va haydash o'yinlari ishqibozlari**: ta'qib, mashinalar, ochiq shahar.
3. **Hikoya sevuvchilar**: o'zbekcha, tanish muhitdagi jiddiy syujet.

## Beshta ustun

Har bir yangi g'oya shu ustunlarga tekshiriladi; hech biriga xizmat qilmasa — kirmaydi.

1. **Ko'r, isbotla, hal qil.** Har bir jazo dalilga tayanadi. Dalilsiz to'xtatish va
   noto'g'ri ayblov jazolanadi.
2. **Halollikning narxi bor.** Pora haqiqatan foydali va haqiqatan xavfli. O'yinchi
   qahramonning kim bo'lishini mayda qarorlar bilan belgilaydi.
3. **Tirik shahar.** Navkent o'yinchisiz ham yashaydi: bozor kuni, to'y karvoni, metan
   navbati, tungi poyga. Yo'qotilgan qochoq ertasi kuni ko'chada uchrashi mumkin.
4. **Qisqa navbat, uzun hikoya.** Har o'tirish tugallangan his beradi, lekin katta syujet
   oldinga siljiydi.
5. **Bilim — kuch.** YHQni bilgan o'yinchi tezroq va aniqroq ishlaydi. O'yin dars
   bermaydi, lekin o'ynagan odam qoidani eslab qoladi.

## O'yinning uch asosiy faoliyati

| Faoliyat | Mohiyati | Ulushi |
|---|---|---|
| **Patrul** | Shaharda yurib qoidabuzarlikni payqash, to'xtatish, hujjat tekshirish, qaror | ~45 % |
| **Ta'qib va qidiruv** | Qochganni quvish; yo'qotilsa — izidan topish | ~25 % |
| **Tergov** | YTH joyida dalil yig'ish, guvohlarni so'roq qilish, xulosa chiqarish | ~30 % |

Sikllar (batafsil: `04-geympley-tizimlari.md`):

```
MIKRO   payqash → qayd etish → to'xtatish → tekshirish → qaror → baho
O'RTA   navbatni tanlash → 6–9 voqea → cho'qqi (ta'qib yoki YTH) → hisobot → maosh
MAKRO   tajriba → unvon → yangi tuman va asboblar → hikoya bobi → yakun
```

## Nimasi bilan ajralib turadi

- **YTH tergovi** — o'yinning yuragi. Tormoz izi, zarba yo'nalishi, guvohlar ziddiyati va
  kamera yozuvi asosida "kim aybdor" degan savolga javob berasan.
- **O'zbek shahri.** Mahalla, ariq, bozor, to'y karvoni, metan zapravkasidagi navbat —
  boshqa o'yinlarda yo'q muhit.
- **Sahnalashtirilgan avariyalar syujeti.** Sug'urta puli uchun uyushtirilgan hodisalar
  oddiy patrul ishini katta tergovga aylantiradi.
- **Mexanika bilan aytilgan hikoya.** Homiy sovg'a qilgan yangi mashina — eng yaxshi
  yangilanish, keyin u kuzatuv qurilmasi bo'lib chiqadi va o'yinchi o'zi eski mashinaga
  qaytadi.

## Ohang

Jiddiy, lekin iliq. Hazil kundalik vaziyatlardan chiqadi (bahonalar, to'y, bozor), fojia
esa ko'rsatilmaydi — oqibati ko'rsatiladi. Qahramon odamlarni jazolash uchun emas, yo'lni
xavfsiz qilish uchun ishlaydi.

## Bu o'yin nima EMAS

- Otishma emas: qurol ishlatilmaydi.
- Jinoyatchi simulyatori emas: o'yinchi pora talab qila olmaydi, faqat taklifni qabul
  yoki rad eta oladi.
- Vayronagarchilik uchun mukofot yo'q: har bir urilgan begona mashina — xarajat va shikoyat.
- Real tashkilot reklamasi yoki hujjati emas: shahar, bo'lim, ramzlar, raqam kodi (00)
  va barcha shaxslar to'qima.
- Birinchi versiyada ko'p o'yinchili rejim yo'q.

## Muvaffaqiyat mezonlari

| Bosqich | Mezon |
|---|---|
| Prototip | 10 sinovchidan 7 tasi bitta navbatdan keyin o'zi ikkinchisini boshlaydi |
| 1-bob | O'rtacha o'yinchi 1-bobni tugatadi (60 % dan ko'p) |
| Chiqarish | 1-kun qaytishi 35 %+, 7-kun 12 %+; o'rtacha baho 4,3+ |

## Atamalar

| Atama | Ma'nosi |
|---|---|
| YPX | Yo'l-patrul xizmati |
| YTH | Yo'l-transport hodisasi |
| YHQ | Yo'l harakati qoidalari |
| Navbat | Bitta ish smenasi (o'yinda 10–12 daqiqa) |
| Chaqiruv | Dispetcher ("Markaz") yuborgan topshiriq |
| Qayd etish | Buzilish lahzasini dalil sifatida belgilash |
| Bayonnoma | Qoidabuzarlik rasmiylashtiriladigan hujjat |
| Orientirovka | Qidirilayotgan mashina yoki shaxs haqidagi e'lon |
| Ta'qib | Qochayotgan mashinani quvish |
| Kuzatuv | Sezdirmasdan ortidan yurish |
| Xulosa | YTH ishi bo'yicha yakuniy blank |
| Ishonch | Aholining o'yinchiga ishonchi (0–100) |
| Halollik | Qahramonning vijdon ko'rsatkichi (0–100) |
| Intizom | Navbat davomidagi qonuniylik bali (100 dan boshlanadi) |
| Shubha | Ichki xavfsizlik e'tibori (pora olganda oshadi) |
