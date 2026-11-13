"""Small mesh kit for the procedural props (Blender, headless).

Geometry is collected in a `Kit` (vertex list + faces with material, palette
swatch or explicit UVs, smooth flag), then turned into one Blender object:
triangulated, normals split by angle, one UV layer. Colours come from ONE
shared palette texture (8 x 8 swatches of 32 px, `props_palette.png`); every
face's UVs sit in its swatch centre, so the materials differ only in
roughness / metallic. Units are metres, Blender axes (Z up, front = -Y).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

PAL_N = 8          # swatches per row / column
PAL_PX = 256       # palette texture size

# name -> sRGB colour; the index in this list is the swatch cell (row-major, row 0 at the image top)
SWATCHES = [
	("white", (0.92, 0.92, 0.90)), ("black", (0.035, 0.035, 0.04)), ("rubber", (0.07, 0.07, 0.075)),
	("dark_grey", (0.16, 0.165, 0.17)), ("mid_grey", (0.36, 0.37, 0.38)), ("light_grey", (0.62, 0.63, 0.64)),
	("steel", (0.66, 0.67, 0.69)), ("concrete", (0.66, 0.64, 0.60)),
	("concrete_dark", (0.48, 0.47, 0.45)), ("orange", (0.96, 0.36, 0.04)), ("red", (0.78, 0.06, 0.06)),
	("fluo_red", (1.0, 0.24, 0.10)), ("yellow", (0.98, 0.78, 0.05)), ("passport", (0.36, 0.06, 0.08)),
	("pages", (0.90, 0.88, 0.80)), ("card", (0.84, 0.88, 0.91)),
	("card_band", (0.22, 0.45, 0.66)), ("card_photo", (0.62, 0.66, 0.70)), ("phone_body", (0.13, 0.135, 0.15)),
	("glass", (0.012, 0.014, 0.018)), ("display", (0.16, 0.24, 0.22)), ("case", (0.10, 0.105, 0.11)),
	("wood", (0.50, 0.31, 0.16)), ("wood_dark", (0.36, 0.21, 0.11)),
	("paint_green", (0.10, 0.27, 0.19)), ("paint_green_dark", (0.06, 0.17, 0.12)), ("gold", (0.80, 0.62, 0.22)),
	("kiosk_blue", (0.10, 0.36, 0.62)), ("kiosk_white", (0.90, 0.90, 0.86)), ("turquoise", (0.08, 0.52, 0.56)),
	("soil", (0.22, 0.15, 0.09)), ("leaf", (0.22, 0.46, 0.14)),
	("leaf_dark", (0.13, 0.33, 0.10)), ("shutter", (0.70, 0.71, 0.70)), ("awning_red", (0.70, 0.12, 0.10)),
	("rim_metal", (0.30, 0.31, 0.32)), ("cream", (0.88, 0.82, 0.66)), ("lens", (0.05, 0.06, 0.07)),
	("button", (0.55, 0.12, 0.10)), ("flower", (0.85, 0.20, 0.35)),
]
SW = {n: i for i, (n, _) in enumerate(SWATCHES)}

# material name -> (roughness, metallic); all share the palette texture
MATERIALS = {
	"props_matte": (0.80, 0.0),     # concrete, rubber, plastic, wood, paper
	"props_paint": (0.50, 0.0),     # painted metal, hard plastic
	"props_metal": (0.40, 0.85),    # bare steel
	"props_gloss": (0.12, 0.0),     # phone / tablet glass, displays, lenses
	"reflective": (0.45, 0.0),      # retro-reflective film (the game may light it at night)
}


def srgb_to_linear(c):
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def palette_pixels():
	"""PAL_PX x PAL_PX RGBA float array, Blender order (row 0 = image bottom)."""
	cell = PAL_PX // PAL_N
	a = np.ones((PAL_PX, PAL_PX, 4), np.float32)
	a[:, :, :3] = 0.5
	for i, (_, col) in enumerate(SWATCHES):
		r, c = divmod(i, PAL_N)
		y0 = PAL_PX - (r + 1) * cell
		a[y0:y0 + cell, c * cell:(c + 1) * cell, :3] = col
	return a


def swatch_uv(name):
	r, c = divmod(SW[name], PAL_N)
	return ((c + 0.5) / PAL_N, 1.0 - (r + 0.5) / PAL_N)


class Kit:
	def __init__(self):
		self.v = []
		self.f = []   # (idx tuple, mat, sw, uvs or None, smooth)

	def _add_v(self, pts, M):
		base = len(self.v)
		for p in pts:
			p = Vector(p)
			self.v.append(M @ p if M is not None else p)
		return base

	def face(self, idx, mat, sw, uvs=None, smooth=False):
		self.f.append((tuple(idx), mat, sw, uvs, smooth))

	def poly(self, pts, mat, sw, M=None, uvs=None, smooth=False):
		b = self._add_v(pts, M)
		self.face(range(b, b + len(pts)), mat, sw, uvs, smooth)

	def mesh(self, pts, faces, mat, sw, M=None, smooth=False):
		b = self._add_v(pts, M)
		for f in faces:
			self.face([b + i for i in f], mat, sw, None, smooth)

	# -- primitives -------------------------------------------------------
	def box(self, c, s, mat, sw, M=None, skip=(), sws=None):
		"""Axis box centre c, size s (in the frame M). skip: face keys to leave out
		('+x','-x','+y','-y','+z','-z'); sws: per-face swatch overrides."""
		cx, cy, cz = c
		hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
		p = [(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
		b = self._add_v(p, M)
		# index = (sx>0)*4 + (sy>0)*2 + (sz>0)
		faces = {"-x": (0, 1, 3, 2), "+x": (4, 6, 7, 5), "-y": (0, 4, 5, 1), "+y": (2, 3, 7, 6),
			"-z": (0, 2, 6, 4), "+z": (1, 5, 7, 3)}
		for k, f in faces.items():
			if k in skip:
				continue
			self.face([b + i for i in f], mat, (sws or {}).get(k, sw))

	def lathe(self, prof, segs, parts, M=None, cap0=True, cap1=True, phase=0.0, smooth=True, cap_sw=None):
		"""Surface of revolution about local Z. prof: [(r, z), ...]; parts: one
		(mat, sw) per profile segment, or a single (mat, sw). Caps are wound to
		match the sides (consistent manifold)."""
		if isinstance(parts, tuple):
			parts = [parts] * (len(prof) - 1)
		rings = []
		for r, z in prof:
			if r < 1e-7:
				rings.append([self._add_v([(0, 0, z)], M)] * segs)
			else:
				pts = [(r * math.cos(phase + 2 * math.pi * j / segs), r * math.sin(phase + 2 * math.pi * j / segs), z)
					for j in range(segs)]
				b = self._add_v(pts, M)
				rings.append([b + j for j in range(segs)])
		for i in range(len(prof) - 1):
			mat, sw = parts[i]
			a, b = rings[i], rings[i + 1]
			for j in range(segs):
				k = (j + 1) % segs
				q = [a[j], a[k], b[k], b[j]]
				q = [x for n, x in enumerate(q) if x not in q[:n]]   # pole -> triangle
				if len(q) >= 3:
					self.face(q, mat, sw, None, smooth)
		if cap0 and prof[0][0] > 1e-7:
			mat, sw = parts[0]
			self.face(list(reversed(rings[0])), mat, cap_sw or sw)
		if cap1 and prof[-1][0] > 1e-7:
			mat, sw = parts[-1]
			self.face(list(rings[-1]), mat, cap_sw or sw)

	def prism(self, pts, a, b, axis, mat, sw, M=None, sws_side=None, cap_a=True, cap_b=True, smooth=False):
		"""Extrude a 2D polygon along a local axis from a to b. axis 'z': pts are (x, y);
		'x': pts are (y, z); 'y': pts are (x, z)."""
		def P(u, v, w):
			return {"z": (u, v, w), "x": (w, u, v), "y": (u, w, v)}[axis]
		A = Vector({"z": (0, 0, 1), "x": (1, 0, 0), "y": (0, 1, 0)}[axis])
		# make the polygon CCW about +axis (Newell normal)
		n = Vector()
		q = [Vector(P(u, v, 0)) for u, v in pts]
		for i in range(len(q)):
			n += q[i].cross(q[(i + 1) % len(q)])
		if n.dot(A) < 0:
			pts = list(reversed(pts))
		if b < a:
			a, b = b, a
		lo = self._add_v([P(u, v, a) for u, v in pts], M)
		hi = self._add_v([P(u, v, b) for u, v in pts], M)
		N = len(pts)
		for i in range(N):
			k = (i + 1) % N
			s = sws_side[i] if sws_side else sw
			self.face([lo + i, lo + k, hi + k, hi + i], mat, s, None, smooth)
		if cap_a:
			self.face([lo + i for i in reversed(range(N))], mat, sw)
		if cap_b:
			self.face([hi + i for i in range(N)], mat, sw)

	def blob(self, c, s, mat, sw, seed=0, M=None, sub=2):
		"""Low-poly lumpy ball (icosphere, deterministic jitter): shrubs."""
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
		pts = []
		for v in bm.verts:
			d = v.co.normalized()
			j = 1.0 + 0.16 * math.sin(seed * 1.7 + d.x * 5.1 + d.y * 3.3) * math.cos(seed * 0.9 + d.z * 4.7 + d.x * 2.1)
			pts.append((c[0] + d.x * s[0] * j, c[1] + d.y * s[1] * j, c[2] + d.z * s[2] * j))
		faces = [[v.index for v in f.verts] for f in bm.faces]
		bm.free()
		self.mesh(pts, faces, mat, sw, M)

	def transform(self, M):
		self.v = [M @ v for v in self.v]

	def bbox(self):
		a = np.array([tuple(v) for v in self.v])
		return a.min(0), a.max(0)

	# -- build ------------------------------------------------------------
	def build(self, name, mats, sharp_deg=50.0):
		"""-> a triangulated Blender object. mats: material name -> bpy material."""
		names = sorted({f[1] for f in self.f}, key=lambda n: list(mats).index(n))
		me = bpy.data.meshes.new(name)
		me.from_pydata([tuple(v) for v in self.v], [], [f[0] for f in self.f])
		me.update()
		for n in names:
			me.materials.append(mats[n])
		uv = me.uv_layers.new(name="UVMap")
		for poly, f in zip(me.polygons, self.f):
			poly.material_index = names.index(f[1])
			poly.use_smooth = f[4]
			for k, li in enumerate(poly.loop_indices):
				uv.data[li].uv = f[3][k] if f[3] is not None else swatch_uv(f[2])
		bm = bmesh.new()
		bm.from_mesh(me)
		bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
		bm.to_mesh(me)
		bm.free()
		me.set_sharp_from_angle(angle=math.radians(sharp_deg))
		me.validate()
		ob = bpy.data.objects.new(name, me)
		bpy.context.scene.collection.objects.link(ob)
		return ob


def make_materials(palette_img, extra=None):
	mats = {}
	for name, (rough, metal) in MATERIALS.items():
		mats[name] = image_material(name, palette_img, rough, metal)
	for name, (img, rough, metal) in (extra or {}).items():
		mats[name] = image_material(name, img, rough, metal)
	return mats


def image_material(name, img, rough, metal):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	tex.interpolation = "Linear"
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	bsdf.inputs["Roughness"].default_value = rough
	bsdf.inputs["Metallic"].default_value = metal
	m.diffuse_color = (*[srgb_to_linear(c) for c in (0.6, 0.6, 0.6)], 1.0)
	return m


def save_image(pixels, path, name):
	h, w = pixels.shape[:2]
	img = bpy.data.images.new(name, w, h, alpha=False)
	img.pixels = pixels.ravel()
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	img.source = "FILE"
	img.filepath = path
	img.reload()
	return img


def tri_count(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def export_glb(ob, path):
	for o in bpy.context.scene.objects:
		o.select_set(o == ob)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT",
		export_animations=False, export_skins=False, export_morph=False, export_extras=False)


def rows(M):
	return [[round(M[i][j], 6) for j in range(4)] for i in range(4)]


Y_UP = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))   # Blender (Z up) -> glTF / Godot (Y up)
