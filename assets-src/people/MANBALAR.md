# Odam modellari: manbalar va o'zgartirishlar

Barcha o'yin odamlari `pipeline/people/rig_people.py` bilan `source/` dagi asl
GLB'lardan qayta yasaladi (asl fayllar o'zgartirilmaydi):

    blender -b --python-exit-code 1 --python pipeline/people/rig_people.py -- [id ...]

Natija: `game/assets/people/<id>.glb` + `people.json`; ko'rib chiqish rasmlari
`review/` da (`<id>_sheet.png`, `all.png`), oraliq `.blend` lar `work/people_<id>.blend`.

Hamma modellarga umumiy o'zgarishlar: bitta mesh qilib birlashtirildi, takror
cho'qqilar birlashtirildi, LOD0 <= 9 000 va LOD1 <= 2 200 uchburchakkacha
soddalashtirildi, barcha materiallar bitta bazaviy rang teksturasiga (<= 1024 px,
JPEG) yig'ildi, umumiy 22 suyakli skeletga (`skeleton.blend`) T-pozada bog'landi;
suyaklarning yo'nalishi va aylanishi shablon bilan aynan bir xil (farq 0.0000°),
faqat bo'g'in nuqtalari tanaga moslandi. Oyoq tagi z = 0 da, yuz -Y ga qaragan.

## inspector — `police_man_rigged.glb`
- Muallif: Baqirali Khanushiya (https://sketchfab.com/khanushiya.baqirali429)
- Litsenziya: Sketchfab Standard (https://sketchfab.com/licenses)
- Manba: https://sketchfab.com/3d-models/police-man-rigged-cfeb768a09894579b38bd5e87d9c7e25
- O'zgartirildi: Mixamo rigi (79 suyak) og'irliklari 22 suyakka yig'ildi (barmoqlar
  -> Hand, ko'z/uchlar -> Head va h.k.); tagi z = 0 ga ko'tarildi (+1.2 sm).
  Forma YPX inspektoriga moslab qayta bo'yaldi: ko'ylak och kulrang-moviy, shim va
  furajka to'q ko'k, botinka qora. Haqiqiy politsiya yozuvlari, gerb, nishon,
  yeng emblemasi va furajka kokardasi bo'yab yo'q qilindi (oddiy mato).
  Qo'shimcha tekstura `inspector_vest.jpg`: ko'krak qismi fluoressent och sariq-yashil
  nimcha, ikkita kumushrang aks ettiruvchi chiziq (yenglar ko'ylakligicha).
  Niqob `inspector_mask.png`: R ko'ylak, G shim, B furajka.

## elder — `hendrik_the_engineer_who_became_a_sheep_herder.glb`
- Muallif: ustoopia (https://sketchfab.com/ustoopia)
- Litsenziya: CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)
- Manba: https://sketchfab.com/3d-models/hendrik-the-engineer-who-became-a-sheep-herder-84d6704563734976982f0d3491d726c6
- O'zgartirildi: uchta nusxadan faqat T-poza nusxasi (GLTF_created_0) olindi;
  qosh/mo'ylov kartalari (shaffof), tishlar va til olib tashlandi, ko'zlar qoldirildi
  (tana teksturasidagi ko'z qismiga ulandi). Mixamo og'irliklari (66 suyak) 22 suyakka
  yig'ildi, qo'l va oyoqlar shablon T-pozasiga burildi (6–9°). Bo'yi 1.92 dan 1.72 m ga
  (kepka bilan) kichraytirildi.

## young — `character_with_clothes.glb` ("Oskar")
- Muallif: sapenton8821 (https://sketchfab.com/sapenton8821)
- Litsenziya: CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)
- Manba: https://sketchfab.com/3d-models/character-with-clothes-32751cc4a17d4c31a3809f16637d2150
- O'zgartirildi: 6 qism (teri, ko'ylak, jinsi, poyabzal, ko'z) birlashtirildi;
  kiyim ostida qolgan teri olib tashlandi (yengdan teshib chiqmasin). A-pozadan
  T-pozaga o'tkazildi, keng turgan oyoqlar to'g'rilandi. Og'irliklar: tananing voksel
  nusxasida bone heat + ko'chirish (yeng qo'lga ergashadi), oyoqlar tomonlarga
  qulflangan, jinsi pochasi boldirga bog'langan. Bo'yi 1.78 m. 5 material bitta atlasga
  pishirildi. Niqob `young_mask.png`: R ko'ylak, G jinsi.

## man2 va woman2 — `characters__extras.glb` (background_man_33, background_woman_36)
- Muallif: Elbolillo (https://sketchfab.com/Elbolilloduro)
- Litsenziya: CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)
- Manba: https://sketchfab.com/3d-models/characters--extras-f2b0b976ecdd47b49254b512c7f152b3
- Asl fayl: `Desktop\videodarslar\blender\resurslar\10_sources\things\characters__extras.glb`
  (faqat nusxa olindi). Tanlov `videodarslar\blender\asset_library\people\README.md` bo'yicha.
- O'zgartirildi: faqat ikki oddiy odam olindi (monster/killer yo'q); -Y ga burildi,
  bo'yi 1.76 / 1.66 m; A-pozadan T-pozaga; bone heat og'irliklari. Asl past poligonli
  (~1 300 uchburchak), tekstura 512 px o'zgarmagan.

## Ishlatilmadi
- `realistic_women.glb` (Michal_K, CC-BY-4.0,
  https://sketchfab.com/3d-models/realistic-women-b1044722512546e9b3e49c0ec10f0d18):
  qadam tashlayotgan holatda qotirilgan, o'ng qo'li palto cho'ntagi ichida, sumka chap
  qo'lga yopishgan. T-pozaga o'tkazilsa palto yirtiladi, qo'l panjasi yo'q — sifatli
  harakatlanuvchi tana chiqmaydi.
- `ben.glb` (3D Selfie Scans / malcolmdavis, CC-BY-4.0,
  https://sketchfab.com/3d-models/ben-2cd759dc41284620aa382588fde64bb3): foto-skan,
  bir qo'li peshonada (salom), ikkinchisi belda; skanerda qo'llar peshona va songa
  qo'shilib ketgan, ajratib T-pozaga o'tkazib bo'lmaydi.

CC-BY kreditlari o'yin titrlarida (va `assets-src/LITSENZIYALAR.md` yozilganda) saqlansin.
