# Per-object renders and texture dumps of one source GLB (exploration aid).
# blender -b --python pipeline/people/preview_parts.py -- file.glb [name_filter]
import bpy, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import peoplelib as L

args = sys.argv[sys.argv.index("--") + 1:]
fn = args[0]
filt = args[1] if len(args) > 1 else ""
L.reset()
objs = L.import_glb(os.path.join(L.SOURCE, fn))
meshes = [o for o in objs if o.type == "MESH" and filt in o.name and not o.name.startswith("Ico")]
tag = os.path.join(L.WORK, "parts_" + fn[:-4][:12])
out = []
bb = L.world_bbox(meshes)
for o in meshes:
	out += L.render_views([o], tag + "_" + o.name, views=("front",), res=(240, 360), bbox=bb, floor=False)
L.contact_sheet(out, tag + "_sheet.png", 6)
for im in bpy.data.images:
	if im.size[0] > 0:
		im2 = im.copy()
		im2.scale(512, 512)
		im2.filepath_raw = tag + "_tex_" + im.name + ".png"
		im2.file_format = "PNG"
		im2.save()
print("parts:", [o.name for o in meshes])
