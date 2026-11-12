# People assets: the contract between the Blender steps and the game

Every person in the game is bound to ONE skeleton, `skeleton.blend` (built by
`pipeline/people/make_skeleton.py` from the Mixamo rig of police_man_rigged.glb;
bone list, parents and world rest axes in `skeleton.json`). Never edit it by hand.

## Skeleton
- 22 bones, these names exactly: Hips, Spine, Spine1, Spine2, Neck, Head,
  Left/Right + Shoulder, Arm, ForeArm, Hand, Left/Right + UpLeg, Leg, Foot, ToeBase.
- Rest = the template's T-pose. A character keeps every bone's rest
  ORIENTATION (head->tail direction and roll) identical to the template;
  only bone heads (and lengths) move to fit the body. So a clip's local
  rotations mean the same on every body.
- Blender: Z up, the person faces -Y (their left hand at +X). glTF / Godot:
  Y up, faces +Z. Feet soles at z = 0, hips centred on x = y = 0.

## Characters (`rig_people.py`) -> `game/assets/people/<id>.glb`
- Objects: armature "Skeleton"; skinned meshes "Body" (LOD0, <= 9 000 tris)
  and "Body_lod1" (<= 2 200 tris), same armature, <= 4 weights per vertex,
  normalised; one material "<id>" with one baseColor texture (<= 1024 px,
  JPEG in the GLB). No animations in these files.
- Optional `game/assets/people/<id>_mask.png` (256 px, same UV): R = top
  garment, G = trousers / skirt, B = headwear; black = keep. The game tints
  those for variety.
- `game/assets/people/people.json`: per id: kind (inspector, man, woman,
  elder, young), height_m, hips_z, source file, author, licence, source URL.

## Clips (`make_anims.py`) -> `game/assets/people/anims.glb` + `anims.json`
- Authored on skeleton.blend itself, 30 fps, one action per clip, named
  exactly as in anims.json. Rotation keys on any bones; a location key only
  on Hips, and then as a small offset from its rest (bob, sway, crouch).
- In place: no forward travel. Locomotion clips record their natural speed
  (m/s) and cycle length; the game plays them at speed / natural speed.
- anims.json: {clip: {frames, fps, loop, speed_mps (locomotion only),
  stride_m, notes}} plus the measured foot-slip / ground checks.

## Licences
Only CC0, CC-BY (credit kept in assets-src/LITSENZIYALAR.md) or Sketchfab
Standard. No real police emblems or text on the inspector, no real brands.
