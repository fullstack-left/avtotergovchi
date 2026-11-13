# Rekvizitlar (props)

Hammasi Blender Python'da protsedura bilan, real o'lchamlardan yasalgan (yuklab olingan
model, brend, emblema yoki o'qiladigan matn yo'q). Natija: `game/assets/props/<id>.glb`,
umumiy `props_palette.png` (8 x 8 rang katagi), `evidence_numbers.png` (1..9 raqamlar
atlasi) va `props.json` (o'lcham, uchburchak soni, origin, qo'l ma'lumoti).

## Qayta yasash

```
blender -b --python-exit-code 1 --python pipeline/props/make_props.py      # GLB + png + props.json
blender -b --python-exit-code 1 --python pipeline/props/verify_props.py    # toza sahnada tekshiruv
blender -b --python-exit-code 1 --python pipeline/props/review_props.py    # review/*.png
```

Bitta rekvizitni: `make_props.py -- --only cone,bench`. Review uchun
`assets-src/people/work/anims/anims_work.blend` kerak (`pipeline/people/make_anims.py`).

## Ro'yxat

| id | nima | o'lcham | uchb. |
|---|---|---|---|
| baton | YPX jezli: oq-qora yo'l, qora dasta (o'ng qo'l, `signal`) | 48 x 3 sm | 208 |
| phone | smartfon, qora oyna (o'ng qo'l, quloqda, `phone`) | 15 x 7.2 x 0.8 sm | 54 |
| papers | to'q qizil pasport-kitobcha + plastik guvohnoma (o'ng qo'l, `give`) | 12.5 x 8.8 sm | 86 |
| tablet | inspektor plansheti, rezina burchakli g'ilof, orqa tasma (o'ng qo'l, `talk_alt`) | 25 x 17 x 1.2 sm | 106 |
| cone | yo'l konusi, ikki oq nur qaytaruvchi yo'l, qora kvadrat taglik | 52 sm | 182 |
| warning_triangle | avariya uchburchagi, tayanchi bilan | tomoni 45 sm | 96 |
| evidence_marker | sariq A-shakl dalil belgisi, raqam atlasdan | 10 x 8 sm | 12 |
| barrier_post | og'ir taglikli to'siq ustuni, lenta kassetasi | 1.0 m | 182 |
| barrier_tape | 1 m qizil-oq lenta, origin bir uchida, X bo'yicha cho'ziladi | 1 m x 5 sm | 48 |
| radar_gun | qo'l radari, to'pponcha dastali, orqada displey (o'ng qo'lga ham) | 25 sm | 148 |
| bench | beton oyoqli, yog'och reykali skameyka | 1.8 m | 156 |
| bin | yashil bo'yalgan metall urna, tilla halqalar | 70 sm | 390 |
| kiosk | ko'cha do'konchasi: jalyuzi, peshtaxta, soyabon, konditsioner | 2 x 1.5 x 2.4 m | 322 |
| planter | beton gul qutisi, past buta | 1.2 x 0.6 m | 436 |
| fence_section | past bezakli trotuar panjarasi, 2 m bo'lak, origin bir uchida | 2 m | 308 |
| fence_post | panjara qatorini yopuvchi ustun | 0.79 m | 16 |
| bollard | cho'yan uslubidagi ustuncha, nur qaytaruvchi halqa | 0.88 m | 218 |

## Qoidalar

- Blender: Z yuqori, old tomoni -Y; glTF/Godot: Y yuqori, old tomoni +Z.
- Yo'l va ko'cha rekvizitlari: origin tag markazida, yerda (z = 0), tagi tekis.
- Qo'l rekvizitlari: verteklar skelet REST fazosida, qo'l ushlagan joyida. O'yin ularni
  `bone` ga 1 og'irlik bilan bog'laydi; `grip` = rekvizitning o'z ramkasi suyak ramkasida.
  Tafsilot `props.json` -> `_hand_props`. `talk_alt` da chap qo'l belda musht, shuning
  uchun planshet o'ng qo'lda (orqa tasma ostida).
- Materiallar: `props_matte`, `props_paint`, `props_metal`, `props_gloss`, `reflective`
  (konus yo'llari, uchburchak, lenta, ustunlar) — hammasi bitta palitra teksturasida;
  `evidence_marker` — raqam atlasida. Shaffof material yo'q.
- Dalil belgisi raqami: material `uv1_offset = ((n-1) % 3 / 3, (n-1) / 3 / 3)`.
- Tekshiruv: `review/verify.json` (uchburchak, o'lcham, n-gon, normal yo'nalishi, yer),
  `review/hand_checks.json` (qo'l rekvizitining tanaga kirishi / qo'ldan uzoqligi).
