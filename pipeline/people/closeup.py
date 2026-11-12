# Close-up review of a built character from assets-src/people/work/people_<id>.blend:
# front / back / side / 3-4 renders and the baked texture as PNG.
# blender -b --python pipeline/people/closeup.py -- <id> [--z 0.9 1.8] [--pose armsdown] [--tex file.jpg] [--tag name]
import bpy, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import peoplelib as L
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
cid = a[0]


def opt(k, n=1, d=None):
	if k in a:
		i = a.index(k)
		return a[i + 1:i + 1 + n] if n > 1 else a[i + 1]
	return d


z0, z1 = map(float, opt("--z", 2, ["0.9", "1.8"]))
pose, tex, tag = opt("--pose"), opt("--tex"), opt("--tag", 1, "close")
tex = os.path.abspath(tex) if tex else None
bpy.ops.wm.open_mainfile(filepath=os.path.join(L.WORK, "people_%s.blend" % cid))
body = bpy.data.objects["Body"]
bpy.data.objects["Body_lod1"].hide_render = True
node = body.data.materials[0].node_tree.nodes["Image Texture"]
if tex:
	node.image = bpy.data.images.load(tex)
if pose:
	import rig_people as R
	arm = bpy.data.objects["Skeleton"]
	R.set_pose(arm, R.pose_matrices(arm, R.POSES[pose]))
w = (z1 - z0) / 2
bb = (Vector((-w, -w, z0)), Vector((w, w, z1)))
out = L.render_views([body], os.path.join(L.WORK, "%s_%s" % (tag, cid)), views=("front", "back", "side", "q"), res=(500, 500), bbox=bb, floor=False)
L.contact_sheet(out, os.path.join(L.WORK, "%s_%s_sheet.png" % (tag, cid)), 2)
if not tex:
	img = node.image
	img.filepath_raw = os.path.join(L.WORK, "tex_%s.png" % cid)
	img.file_format = "PNG"
	img.save()
