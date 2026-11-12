# Shared helpers for the people pipeline (rig_people.py, preview scripts):
# scene reset, glTF import, world-transform baking, Workbench review renders
# and contact sheets. Blender 5.1, headless.
import bpy, os, math
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PEOPLE_SRC = os.path.join(ROOT, "assets-src", "people")
SOURCE = os.path.join(PEOPLE_SRC, "source")
WORK = os.path.join(PEOPLE_SRC, "work")
REVIEW = os.path.join(PEOPLE_SRC, "review")
GAME_OUT = os.path.join(ROOT, "game", "assets", "people")


def reset():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(path, **kw):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path, **kw)
	return [o for o in bpy.data.objects if o not in before]


def world_bbox(objs, evaluated=True):
	dg = bpy.context.evaluated_depsgraph_get()
	mn = Vector((1e9, 1e9, 1e9))
	mx = Vector((-1e9, -1e9, -1e9))
	for o in objs:
		if o.type != "MESH":
			continue
		oe = o.evaluated_get(dg) if evaluated else o
		me = oe.to_mesh()
		if len(me.vertices):
			co = np.empty(len(me.vertices) * 3, dtype=np.float32)
			me.vertices.foreach_get("co", co)
			co = co.reshape(-1, 3)
			mw = np.array(o.matrix_world)
			w = co @ mw[:3, :3].T + mw[:3, 3]
			mn = Vector(np.minimum(np.array(mn), w.min(0)))
			mx = Vector(np.maximum(np.array(mx), w.max(0)))
		oe.to_mesh_clear()
	return mn, mx


def mesh_coords(o, evaluated=False, world=True):
	if evaluated:
		dg = bpy.context.evaluated_depsgraph_get()
		oe = o.evaluated_get(dg)
		me = oe.to_mesh()
	else:
		me = o.data
	co = np.empty(len(me.vertices) * 3, dtype=np.float64)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	if evaluated:
		oe.to_mesh_clear()
	if world:
		mw = np.array(o.matrix_world)
		co = co @ mw[:3, :3].T + mw[:3, 3]
	return co


def tris(o):
	return sum(len(p.vertices) - 2 for p in o.data.polygons)


def _setup_render(res):
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sh = sc.display.shading
	sh.light = "STUDIO"
	sh.color_type = "TEXTURE"
	sh.show_backface_culling = False
	sh.show_cavity = False
	sh.show_shadows = False
	sc.render.resolution_x, sc.render.resolution_y = res
	sc.render.resolution_percentage = 100
	sc.render.film_transparent = False
	sc.render.image_settings.file_format = "PNG"
	sc.render.image_settings.color_mode = "RGB"
	if sc.world is None:
		sc.world = bpy.data.worlds.new("World")
	sc.view_settings.view_transform = "Standard"


VIEWS = {
	# name: (camera direction from target, euler)
	"front": (Vector((0, -1, 0)), (math.radians(90), 0, 0)),
	"side": (Vector((1, 0, 0)), (math.radians(90), 0, math.radians(90))),
	"back": (Vector((0, 1, 0)), (math.radians(90), 0, math.radians(180))),
	"q": (Vector((0.7071, -0.7071, 0)), (math.radians(90), 0, math.radians(45))),
}


def render_views(objs, prefix, views=("front", "side"), res=(320, 480), bbox=None, floor=True, extra=None):
	"""Orthographic Workbench renders of the given objects (others hidden).
	Returns the list of PNG paths. A thin floor plane at z = 0 shows
	floating / sunken feet."""
	_setup_render(res)
	sc = bpy.context.scene
	shown = set(objs) | set(extra or [])
	saved = {o: o.hide_render for o in sc.objects}
	for o in sc.objects:
		o.hide_render = o not in shown and o.type != "ARMATURE"
	mn, mx = bbox if bbox else world_bbox(objs)
	tmp = []
	if floor:
		bpy.ops.mesh.primitive_plane_add(size=1, location=((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, -0.001))
		fl = bpy.context.active_object
		fl.scale = (max(mx.x - mn.x, 0.5) + 0.6, max(mx.y - mn.y, 0.5) + 0.6, 1)
		fm = bpy.data.materials.new("floor_tmp")
		fm.diffuse_color = (0.25, 0.35, 0.25, 1)
		fl.data.materials.append(fm)
		tmp.append(fl)
		# a 1 cm grey line at the ground so the sole line is easy to judge
	cam_data = bpy.data.cameras.new("rev_cam")
	cam_data.type = "ORTHO"
	cam = bpy.data.objects.new("rev_cam", cam_data)
	sc.collection.objects.link(cam)
	tmp.append(cam)
	sc.camera = cam
	c = (mn + mx) / 2
	size = mx - mn
	aspect = res[0] / res[1]
	out = []
	for v in views:
		d, eul = VIEWS[v]
		w = abs(size.x * d.y) + abs(size.y * d.x) if v != "q" else (size.x + size.y) * 0.7071
		h = size.z
		cam_data.ortho_scale = max(h, w / aspect) * 1.08 if aspect < 1 else max(h * aspect, w) * 1.08
		cam_data.clip_end = 100
		cam.location = c + d * 20
		cam.rotation_euler = eul
		p = "%s_%s.png" % (prefix, v)
		sc.render.filepath = p
		bpy.ops.render.render(write_still=True)
		out.append(p)
	for o in tmp:
		bpy.data.objects.remove(o, do_unlink=True)
	for o, h in saved.items():
		if o.name in bpy.data.objects:
			o.hide_render = h
	return out


def load_png(path):
	img = bpy.data.images.load(path, check_existing=False)
	w, h = img.size
	a = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(a)
	bpy.data.images.remove(img)
	return a.reshape(h, w, 4)


def save_png(arr, path):
	h, w = arr.shape[:2]
	img = bpy.data.images.new("sheet_tmp", w, h, alpha=True)
	img.pixels.foreach_set(arr.astype(np.float32).ravel())
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	bpy.data.images.remove(img)


def contact_sheet(paths, out, cols, cell=None, bg=(0.1, 0.1, 0.1)):
	ims = [load_png(p) for p in paths if p and os.path.exists(p)]
	if not ims:
		return
	ch = cell[1] if cell else max(i.shape[0] for i in ims)
	cw = cell[0] if cell else max(i.shape[1] for i in ims)
	rows = (len(ims) + cols - 1) // cols
	sheet = np.zeros((rows * ch, cols * cw, 4), dtype=np.float32)
	sheet[..., :3] = bg
	sheet[..., 3] = 1
	for k, im in enumerate(ims):
		r, cidx = divmod(k, cols)
		# image arrays are bottom-up; place row 0 at the top
		y0 = (rows - 1 - r) * ch
		hh, ww = min(im.shape[0], ch), min(im.shape[1], cw)
		sheet[y0:y0 + hh, cidx * cw:cidx * cw + ww] = im[:hh, :ww]
	save_png(sheet, out)
