# Quick look at the raw source GLBs (pose, parts, plinths) before rigging.
# blender -b --python-exit-code 1 --python pipeline/people/preview_sources.py
import bpy, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import peoplelib as L

JOBS = [
	("police_man_rigged.glb", None),
	("hendrik_the_engineer_who_became_a_sheep_herder.glb", None),
	("realistic_women.glb", None),
	("character_with_clothes.glb", None),
	("ben.glb", None),
	("characters__extras.glb", ["Character_Male_33_Character_Male_33_0", "Character_36_Female_Character_36_Female_0"]),
]
out = []
for fn, keep in JOBS:
	L.reset()
	objs = L.import_glb(os.path.join(L.SOURCE, fn))
	meshes = [o for o in objs if o.type == "MESH" and (keep is None or o.name in keep)]
	if fn.startswith("hendrik"):
		meshes = [o for o in meshes if not o.name.startswith("Ico")]
	tag = os.path.join(L.WORK, "src_" + fn[:-4])
	if keep:
		for k in keep:
			ms = [o for o in meshes if o.name == k]
			out += L.render_views(ms, tag + "_" + k[:20], views=("front", "side", "q"), floor=False)
	else:
		out += L.render_views(meshes, tag, views=("front", "side", "q"), floor=False)
L.contact_sheet(out, os.path.join(L.WORK, "sources_sheet.png"), 6)
