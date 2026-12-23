# Transport modellari: manbalar va litsenziyalar

Harakatdagi (faqat trafik uchun) mashinalar. Asl fayllar `assets-src/vehicles/source/`
da (git'da bor, repo yopiq); o'yindagi natija `game/assets/cars/<id>/` va
`game/assets/cars/lod/<id>_npc.glb`, `<id>_lod.glb`. Hammasini qayta yig'ish:

```
py pipeline/vehicles/build.py            # yoki: py pipeline/vehicles/build.py damas bus
cd game && "$G" --headless --path . --import
```

Har modelning retsepti (qaysi qism nima bo'ladi, burilish, o'lcham, uchburchak
chegarasi, raqam joyi) — `pipeline/vehicles/vehicle_specs.py`. Tekshiruv rasmlari —
`review/<id>/sheet.png` (ko'k to'rtburchak = raqam joyi), o'yin ichida —
`game/tests/vehicle_gallery.tscn`.

Litsenziya talabi (CC-BY-4.0): muallif nomi va manba havolasi o'yinning
"Mualliflar" bo'limida ko'rsatilishi shart.

| O'yindagi id | Fayl (source/) | Asl nomi | Muallif | Litsenziya | Manba |
|---|---|---|---|---|---|
| `damas` | `chevrolet_damas.glb` | Chevrolet Damas | own.guest | CC-BY-4.0 | https://sketchfab.com/3d-models/chevrolet-damas-70f8556e4b3840e7b975f0e000b54757 |
| `spark` | `chevrolet_spark.glb` | Chevrolet Spark | Q.SARDOR | Sketchfab Standard | https://sketchfab.com/3d-models/chevrolet-spark-3833436502494906a2ea9c3975f4de94 |
| `bus` | `bus.glb` | bus | mamont nikita | CC-BY-4.0 | https://sketchfab.com/3d-models/bus-c1371690104c47649df34180c0b5f7c1 |
| `truck`, `towtruck` | `lct_3000.glb` | LCT 3000 '95 - Low poly model | Daniel Zhabotinsky | CC-BY-4.0 | https://sketchfab.com/3d-models/lct-3000-95-low-poly-model-663a0953c038434a918cb85725c88ffa |
| `tractor` | `tractor_8530.glb` | Johnn Deere 8530 | zairiq-zairiq-123-pixar-cars-bfdi | CC-BY-4.0 | https://sketchfab.com/3d-models/johnn-deere-8530-8d1259f64ce64c1a8695c97714dde180 |

Litsenziya har GLB ichidagi `asset.extras` da yozilgan (Sketchfab yuklab olishda
qo'ygan). Spark uchun kutubxona katalogida "license: not supplied" deyilgan, lekin
faylning o'zida Sketchfab Standard yozilgan — shu asosda ishlatildi.

## Har modelda nima o'zgartirildi

Hammasida: old tomon Blender'da +Y (Godot'da −Z), haydovchi −X; metr; boshlang'ich
nuqta oldingi va orqa o'q o'rtasida, shinalar z = 0 da. Salon (o'rindiq, panel,
rul) olib tashlandi — trafikda oynalar to'q rangli. Materiallar o'yinning nomlariga
o'tkazildi (`paint` — trafik rangi, `window`, `trim_black`, `rubber`, `rim`, `metal`,
`lamp_*` ...). G'ildiraklar: `Wheel_FL/FR/RL/RR` bo'sh tugun + `Spin_XX` (markazda).
Chiroqlar alohida: `Lamp_Head`, `Lamp_Tail`, `Lamp_TurnFL/FR/SL/SR/RL/RR`,
`Lamp_Reverse`. O'yin raqamlari (00 hududi, atlasdan) old va orqada.
Uzoq model (`_npc`) — bitta sirt, rang vertex'da (har yuza o'ziga eng yaqin asl yuzaning
rangini oladi, yuza ichida aralashmaydi; bo'yoq/oyna ulushi UV'da —
`car_parked.gdshader` `look_uv`; oq chiroqlar alfa 0,25 — kechasi ular va qizil
oynalar yonadi); soya modeli (`_lod`) — 1500 uchburchak.
Ovoz bilan qayta qurilgan kuzovlarda (damas, spark) normallar yuza maydoni bo'yicha
tortilgan (`weighted_normals`): katta tekis panellar dog'siz.

- **damas** (mikroavtobus): 131k → 13,2k uchburchak. Kattalik g'ildirak bazasi
  bo'yicha (1,84 m) — 3,47 × 1,43 × 1,92 m. Kuzov, oyna va qora qismlar voksel
  bilan qayta qurilib soddalashtirildi (to'g'ridan-to'g'ri soddalashtirishda
  eshik va old panel teshilib ketgan edi). Shinalar toza qilib qayta yasaldi.
  Orqa chiroqning yuqorisi — stop, o'rtasi — burilish. Brend belgisi yo'q edi.
  Bamperdagi o'ng burilish chirog'ini yopib turgan oq orqa qism olib tashlandi;
  ichkariga qaragan chiroq yuzalari tashqariga burildi (build_vehicle.py buni
  hamma modelda tekshiradi).
- **spark** (xetchbek): 853k → 14,2k. Asl o'lcham (3,7 × 1,63 × 1,54 m). "Chevrolet"
  emblemalari va yozuvlari (`logo_*`, `name_*` obyektlari) va panjara
  ustidagi emblema joyi olib tashlandi (kuzov rangiga bo'yaldi). Kuzov, oyna,
  xrom, disklar voksel bilan qayta qurildi. Orqa chiroqlarning shaffof qopqog'i
  olib tashlandi (qizil chiroq ko'rinsin).
- **bus** (avtobus, 10,25 m): 25,8k → 13,1k. Asl o'lcham. Yo'nalish tablosidagi
  yozuv va modelning o'z raqamlari olib tashlandi; brend yo'q. Eshiklar o'ng
  tomonda. Rang: oq/sariq/kumush (trafik).
- **truck** (yuk mashinasi, furgonli, 6 m): 18,9k → 12,8k. Asl marka to'qima
  (LCT); "Carbadges" yorliqlari va raqam plastinkalari olib tashlandi. Kabina va
  furgon trafik rangida, rama o'z to'qimasida (1024 px, JPEG).
- **towtruck** (evakuator): `truck` asosida — furgon va uning ramasi olib
  tashlanib, platforma (po'lat), yon to'siqlar, kabina orqasidagi qalqon va tom
  ustidagi sariq mayoq (`Lamp_Beacon`, o'yinda aylanib yonadi —
  `car_beacon.gdshader`) qo'shildi. 12k uchburchak. Rang: sariq yoki oq.
- **tractor** (traktor, faqat qishloq yo'llarida): 3 LOD'li fayldan faqat
  birinchisi (7,7k). 0,82 ga kichraytirildi (orqa g'ildirak 1,65 m — o'rta
  traktor). To'qimadagi "8530 R" model raqami, ishlab chiqaruvchi yozuvlari,
  panjaradagi "D" belgisi va kabinadagi raqam bo'yab yopildi; yashil-sariq
  bo'yoq qizil kuzov va kulrang disklarga almashtirildi
  (`vehicle_specs.tractor_texture`). Old raqam yo'q, orqada bor. Chiroqlari
  faqat to'qimada chizilgan edi: ularning ustiga linzalar qo'shildi
  (`surface_lamps`): panjarada 6 ta old chiroq (`Lamp_Head`), kabina old
  burchaklarida sariq burilish chiroqlari, orqa qanotlarda stop/gabarit va
  burilish chiroqlari.

## Ishlatilmagan modellar

- `tow_truck_508d.glb` — "1967 Mercedes-Benz 508 D Tow Truck", tonielpro520,
  CC-BY-4.0 (litsenziyasi to'g'ri, lekin ishlatilmadi): 114 bo'lak, 98 material,
  62 to'qima (SketchUp eksporti), panjara va belgilar to'qimada (Mercedes
  yulduzi), 125k uchburchak. Toza evakuator `truck` asosida yasaldi (yuqorida).
- Litsenziyasi yozilmagani uchun olinmadi:
  `asset_library/transport/*.blend` "factory" yuk mashinalari va boshqalar
  (`truck_box`, `van_box`, `truck_mid`, `flatbed`, `dump`, `truck_long`,
  `pickup`, `suv`, `hatch_low`, `fire*`, `semi_*`, `tank_truck`, `backhoe`) —
  `factory_trucks.json` da muallif/litsenziya yo'q; `blends/vehicles_truck_short.blend`
  (`truck_box` dan olingan); `10_sources/vehicles/car2_unknown_license`,
  `rover_legacy_unknown_license`; `damas/damas-test.blend` (kelib chiqishi
  noma'lum ish fayli — o'rniga asl GLB olindi).
