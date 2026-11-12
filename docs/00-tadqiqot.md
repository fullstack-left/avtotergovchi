# 00. Tadqiqot: o'yinlar qanday tuziladi va bizga nima kerak

Bu hujjat ssenariy yozishdan oldin qilingan tadqiqot xulosasi. Har bir bo'lim oxirida
"Bizning qaror" bor — qolgan hujjatlar shu qarorlarga tayanadi.

## 1. O'yin tuzilishining asoslari

### 1.1 Uch qavatli sikl

Har qanday ushlab turadigan o'yin uch xil uzunlikdagi takrorlanuvchi sikldan iborat.

| Sikl | Davomiyligi | O'yinchi nima qiladi | Nima oladi |
|---|---|---|---|
| Mikro | 30 soniya – 3 daqiqa | Bitta harakat: buzilishni ko'rdi → isbotladi → hal qildi | Darhol baho, pul, tajriba |
| O'rta | 10–15 daqiqa | Bitta navbat yoki bitta ish (YTH, ta'qib, qidiruv) | Hisobot, maosh, yangi dalil |
| Makro | Soatlar, kunlar | Unvon, yangi tuman, yangi asbob, hikoya bobi | Yangi imkoniyat va hikoya davomi |

Mikro sikl zerikarli bo'lsa, hech qanday hikoya o'yinni qutqarmaydi. Shuning uchun birinchi
prototipda aynan mikro sikl (ko'r → isbotla → hal qil) sinaladi.

### 1.2 Mexanika → dinamika → his (MDA)

Dizayner mexanikani yozadi (qoida), o'yinchi esa hisni sezadi. O'rtada dinamika turadi —
qoidalar birga ishlaganda paydo bo'ladigan vaziyatlar. Biz hisdan boshlab orqaga yuramiz:

| Kerakli his | Qaysi dinamika beradi | Qaysi mexanika kerak |
|---|---|---|
| "Men adolatli inspektorman" | To'g'ri qaror uchun mukofot, noto'g'risi uchun shikoyat | Dalil talab qiladigan bayonnoma, Ishonch ko'rsatkichi |
| "Men sezgir tergovchiman" | Yolg'on ko'rsatmani dalil bilan sindirish | Ziddiyat ko'rsatish, xulosa blanki |
| "Shahar tirik" | Kutilmagan voqealar zanjiri | Rejissyor tizimi, yo'qotilgan qochoqni keyin uchratish |
| "Vasvasa haqiqiy" | Pora foydali, lekin xavfli | Halollik, Shubha, nazorat tadbiri |

### 1.3 O'yinchi motivatsiyasi

| Motivatsiya | Bizda nima javob beradi |
|---|---|
| Mahorat | YTH ishlarida 3 yulduz olish, ta'qibni zararsiz tugatish |
| Kashfiyot | Yangi tumanlar, ota daftarining sahifalari, xotira nuqtalari |
| Hikoya | 5 bobli asosiy syujet, tanlovlar, 4 xil yakun |
| Rivojlanish va yig'ish | Unvon, asboblar, mashinalar, kamera tarmog'i, avtoalbom |
| Hayajon | Ta'qib, tungi navbat, vaqt bosimi ostidagi hodisa joyi |

### 1.4 Ritm

Yaxshi missiyalar har xil turdagi harakatni almashtiradi (haydash → kuzatish → suhbat →
tergov), yomonlari bitta harakatni qayta-qayta takrorlaydi. Ochiq dunyoli o'yinlar eng ko'p
"ro'yxatni bajarish" (checklist) hissi uchun tanqid qilinadi.

**Bizning qaror:** rejissyor tizimi bir xil turdagi voqeani ketma-ket ikki martadan ortiq
bermaydi; har bir hikoya missiyasida kamida uch xil harakat turi bo'ladi.

### 1.5 To'siqlar (gating)

| Tur | Ta'rif | Bizda |
|---|---|---|
| Qattiq to'siq | Shart bajarilmaguncha yopiq | Tumanlar unvon bilan ochiladi |
| Yumshoq to'siq | Mumkin, lekin qiyin | Radarsiz ham tezlikni "ko'z bilan" qayd etsa bo'ladi, lekin haydovchi e'tiroz bildiradi |
| Mahorat to'sig'i | O'yinchi o'rganmaguncha o'tolmaydi | 3 yulduzli ishlar, tumanli dovondagi ta'qib |

Ochiq dunyoda vaqtga bog'liq skriptlar kam bo'lishi kerak: o'yinchi o'zi o'ylab topgan
yo'l missiyani buzmasligi lozim. Missiyalarni "holat mashinasi" sifatida yozamiz, qat'iy
ketma-ketlik sifatida emas.

### 1.6 Iqtisod

Iqtisod uch narsadan iborat: manba (pul qayerdan keladi), sarf (qayerga ketadi) va
almashtirgich (bir resursni boshqasiga aylantirish). Asosiy qoidalar:

- Avval sarflar loyihalanadi, keyin manbalar ularga moslab sozlanadi.
- Manbalar yig'indisi sarflar yig'indisiga taxminan teng bo'lishi kerak; aks holda pul
  to'planib, sotib olish qiziqishi yo'qoladi (inflyatsiya).
- Har bir yangilanish manba qo'shsa, sarf ham qo'shishi shart.
- Balans chiqarishdan oldin jadvalda (spreadsheet) simulyatsiya qilinadi, keyin sinov
  ma'lumotlari bilan tuzatiladi.

**Bizning qaror:** maosh jarimalar soniga emas, ishning to'g'riligiga bog'liq. Aks holda
o'yin "ko'proq jarima yoz" degan noto'g'ri odatni mukofotlaydi.

## 2. Yaqin janrlar va saboqlar

Biz hech bir o'yinni nusxalamaymiz; janrlarning umumiy saboqlarini olamiz.

| Janr | Nima ishlaydi | Nima ishlamaydi | Bizning qaror |
|---|---|---|---|
| Patrul simulyatori | Navbat tuzilishi; har navbat 100 "odob bali" bilan boshlanib, noqonuniy harakat uchun kamayishi; tumanlarni ball bilan ochish | Bir xil jarimalarni yuzlab marta yozish, hikoya yo'qligi | Navbat + Intizom bali olinadi, lekin ustiga kuchli hikoya va tergov qo'yiladi |
| Detektiv (deduksiya) | Ko'p manbadan ma'lumot, bitta formatda javob; hammasini tayyor ko'rsatmaslik | Javobni tanlab topish (brute force) | Xulosa blanki: 4 maydon, qaysi maydon xato ekanini aytmaymiz |
| Detektiv (ziddiyat) | Yolg'on gapni dalil bilan sindirish zavqi | Noaniq "rost/shubha/yolg'on" tugmalari; bitta xato butun suhbatni yopishi | Faqat aniq harakat: "shu gapga qarshi shu dalil". Xato suhbatni yopmaydi, faqat bahoni kamaytiradi |
| Hujjat tekshiruvi | Mayda nomuvofiqlikni topish, vaqt bosimi, axloqiy tanlov bilan bog'liq iqtisod | Uzoq davom etsa monotonlik | Faqat reyd va shubhali to'xtatishlarda; oddiy to'xtatish 3 bosishda |
| Ta'qib | Bosqichma-bosqich keskinlashuv, taktik vositalar | Cheksiz ta'qib, atrofni vayron qilish uchun mukofot | Xavf ko'rsatkichi: xavf oshsa dispetcher ta'qibni to'xtatadi, ish qidiruvga aylanadi |
| Ochiq dunyo | Tumanlar — tabiiy boblar; missiyalar orasidagi shahar hayoti | Bo'sh xarita, ro'yxat hissi | Kichik, zich shahar; har tumanning o'z fe'li va o'z qoidabuzarliklari |
| Hikoyali tanlov | Kichik qarorlar keyin qaytib kelishi | Faqat yakunga ta'sir qiladigan "soxta" tanlovlar | Har bir asosiy tanlov kamida bitta keyingi sahnada eslatiladi |

## 3. Tergov qismi uchun maxsus xulosalar

Tadqiqot modellari tergov o'yinini to'rt bo'lakka ajratadi: qidirish (joyni ko'zdan
kechirish), so'rash (guvohlar), sinash (asbob va laboratoriya) va baholash (xulosa).
Eng muhim qism — o'yinchi xulosasini tekshiruvchi tizim.

1. **Haqiqat avval yoziladi.** Har bir ish "aslida nima bo'lgan" degan to'liq ta'rifdan
   boshlanadi, dalillar undan kelib chiqadi. Teskarisi mantiqiy teshiklarga olib keladi.
2. **Javob bitta formatda.** O'yinchi ko'p narsa yig'adi, lekin faqat bitta blankni
   to'ldiradi.
3. **Hammasi yoritib berilmaydi.** "Haqiqiy" rejimda dalillar o'zi yaltiramaydi; "Yengil"
   rejimda yaqinlashganda belgi chiqadi.
4. **Xato — boshi berk ko'cha emas.** Noto'g'ri xulosa bilan o'yin davom etadi: fuqaro
   shikoyat qiladi, ish qayta ko'riladi, hikoyada oqibati bo'ladi.
5. **Adolat qoidasi.** To'g'ri javobga olib boradigan kamida ikkita mustaqil dalil bo'lishi
   shart; chalg'ituvchi dalil esa boshqa dalil bilan rad etilishi mumkin bo'lishi kerak.

## 4. Ochiq dunyo uchun xulosalar

- Missiya bo'lmagan paytda o'yinchi ko'radigan narsa — dunyo dizayni. Tumanlar va
  mo'ljallar (ko'prik, bozor gumbazi, teleminora) o'yinchini o'zi yetaklashi kerak.
- Tumanlar texnik jihatdan ham qulay: bo'lak-bo'lak yuklash, AI yo'llari, hikoya ritmi.
- Ochilish shartlari va jarayon doim ko'rinib turishi kerak, aks holda o'yinchi asosiy
  maqsadni unutadi.

## 5. Mobil qurilma xususiyatlari

- Bitta o'tirish 5–12 daqiqa: navbat shu vaqtga sig'adi, istalgan payt saqlanadi.
- Internet shart emas (hikoya to'liq oflayn).
- Yuklab olish hajmi kichik: tumanlar alohida paket bo'lishi mumkin.
- Avtodrom tajribasi: telefon brauzerida har bir noyob material ~0,45 soniya shader
  kompilyatsiyasi, har bir draw qimmat. Shuning uchun modellar soni emas, material va draw
  soni asosiy byudjet (qarang: `08-3d-modellar-royxati.md`).

## 6. O'zbekiston reali (o'yinga asos)

Quyidagilar ochiq manbalardan olingan. O'yin ma'lumotlar jadvaliga kiritishdan oldin
lex.uz dagi amaldagi tahrir bilan solishtirish shart.

| Mavzu | Topilgan ma'lumot | O'yinda qanday ishlatiladi |
|---|---|---|
| To'xtatish asoslari | Inspektor faqat belgilangan asoslarda to'xtata oladi: qoidabuzarlik ko'z bilan yoki maxsus moslama bilan aniqlanganda, qidiruv ma'lumoti bo'lganda, maxsus tadbir paytida, YTH guvohi kerak bo'lganda va h.k. Boshqa asosda to'xtatish taqiqlangan | "Asos" majburiy: asossiz to'xtatish Intizom va Ishonchni kamaytiradi |
| Tushuntirish majburiyati | Xodim to'xtatish sababini haydovchiga tushuntirishi kerak | Muloqotning majburiy qadamlari: salom, tanishtirish, sabab |
| Ta'qib va kuzatish | Nizomda ikkalasi alohida tushuncha: ta'qib — ushlash uchun, kuzatish — xavfli haydovchini to'xtatish uchun | Ikki alohida mexanika: ta'qib va kuzatuv |
| Jarima ballari | 2025-yildan 14 turdagi buzilish uchun ball; 12 oyda 12 balldan oshsa, kamida 6 oyga huquqdan mahrum | Bazada haydovchining ballari ko'rinadi; 12 dan oshgan — sudga |
| Yo'l bezoriligi | Alohida modda: katta jarima va 1–2 yilga huquqdan mahrum qilish | To'y karvonidagi drift, tungi poygalar |
| BHM | Bir manbaga ko'ra 2026-yilda 412 000 so'm | O'yin jarimalari BHM karrasida ko'rsatiladi; qiymat sozlamada |

## 7. Bozordagi o'rnimiz

- O'zbek tilida, o'zbek shahri muhitidagi patrul-tergov o'yini topilmadi.
- Avtodrom va avtotestu.uz auditoriyasi (guvohnomaga tayyorlanayotganlar) tayyor: YHQ
  bilimi bu o'yinda to'g'ridan-to'g'ri foyda beradi.
- Farqimiz: mavjud patrul o'yinlari hikoyasiz, detektiv o'yinlar esa haydashsiz. Biz
  ikkalasini bitta shaharda birlashtiramiz.

## 8. Yakuniy 12 qoida

1. Avval mikro sikl qiziqarli bo'lsin, keyin qolgani.
2. Har bir harakat dalilga tayanadi: dalilsiz jazo yo'q.
3. Maosh to'g'rilik uchun, jarima soni uchun emas.
4. Bir xil voqea ketma-ket ikki martadan ko'p kelmaydi.
5. Har bir ish haqiqatdan boshlab yoziladi va kamida ikkita mustaqil dalil bilan yechiladi.
6. Xato o'yinni to'xtatmaydi, oqibat tug'diradi.
7. Har bir asosiy tanlov keyinroq kamida bir marta qaytib keladi.
8. Oddiy ish tez bajariladi (3 bosish), murakkab ish chuqur.
9. Xavfli ta'qibni to'xtatish — mag'lubiyat emas, to'g'ri qaror.
10. Navbat 12 daqiqadan oshmaydi.
11. Sarf avval loyihalanadi, manba keyin.
12. Real brend, real idora ramzi va real shaxs yo'q.

## Manbalar

- [YPX xodimi transport vositalarini qanday asoslarga ko'ra to'xtatishi mumkin (kun.uz)](https://kun.uz/news/2019/05/20/ypx-xodimi-transport-vositalarini-qanday-asoslarga-kora-toxtatishi-mumkin)
- [Yo'l harakati xavfsizligi nazorati (gov.uz)](https://gov.uz/oz/advice/73/document/1766)
- [975-son qaror, ta'qib va kuzatish tushunchalari (lex.uz)](https://lex.uz/docs/-4089917)
- [Qaysi qoidabuzarliklar uchun jarima balli hisoblanadi (kun.uz)](https://kun.uz/news/2025/02/21/qaysi-qoidabuzarliklar-uchun-jarima-balli-hisoblanadi)
- [Qonunchilikka kiritilgan o'zgartirishlar, yo'l bezoriligi (gov.uz)](https://gov.uz/oz/ellikqala/news/view/220992)
- [Jarimalar jadvali 2026 (osonprava.uz)](https://osonprava.uz/uz/blog/jarimalar-jadvali-2026)
- [Deconstructing Open-World Game Mission Design Formula (arXiv)](https://arxiv.org/abs/2603.18398)
- [Embracing the Chaos: Freedom as the Cornerstone for Open World Mission Design](https://www.gamedeveloper.com/design/embracing-the-chaos-freedom-as-the-cornerstone-for-open-world-mission-design)
- [Hidden design decisions behind believable open world cities (80.lv)](https://80.lv/articles/hidden-design-decisions-behind-believable-open-world-cities)
- [A Conceptual Model for the Analysis of Investigation Elements in Games (arXiv)](https://arxiv.org/html/2403.10272v1)
- [What makes a great detective game, Mark Brown](https://gameindustrylibrary.com/documents/what-makes-a-great-detective-game-by-mark-brown)
- [Elementary, my dear Watson (inkle)](https://medium.com/@inklestudios/elementary-my-dear-watson-dc4a7c7e45af)
- [Failure is a great option (Engadget)](https://www.engadget.com/2014/06/16/failure-is-a-great-option/)
- [Police Simulator: Patrol Officers sharhi (gameshedge)](https://www.gameshedge.com/?p=60679)
- [Game economy design guide (Unity)](https://unity.com/en/resources/game-economy-design-guide)
- [How to design a game economy: sources, sinks, loops and balance](https://dev.to/hiroshi_takamura_c851fe71/how-to-design-a-game-economy-sources-sinks-loops-and-balance-j05)
