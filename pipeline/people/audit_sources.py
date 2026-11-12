# Prints what each people source GLB contains (objects, tris, bounds,
# materials, textures, armatures, embedded asset extras). Read-only.
# blender -b --python-exit-code 1 --python pipeline/people/audit_sources.py -- [file.glb ...]
import bpy, os, sys, json
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets-src", "people", "source")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
files = args or sorted(f for f in os.listdir(SRC) if f.endswith(".glb"))


def gltf_extras(path):
	import struct
	with open(path, "rb") as f:
		f.read(12)
		ln, typ = struct.unpack("<II", f.read(8))
		js = json.loads(f.read(ln))
	return js.get("asset", {}), len(js.get("meshes", [])), len(js.get("skins", [])), [len(s["joints"]) for s in js.get("skins", [])]


for fn in files:
	p = os.path.join(SRC, fn)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	asset, nm, ns, joints = gltf_extras(p)
	print("=" * 70)
	print(fn, "asset:", json.dumps(asset)[:600])
	print("gltf meshes", nm, "skins", ns, joints)
	bpy.ops.import_scene.gltf(filepath=p)
	dg = bpy.context.evaluated_depsgraph_get()
	for o in bpy.data.objects:
		line = "%-8s %-45s parent=%-25s" % (o.type, o.name[:45], (o.parent.name if o.parent else "-")[:25])
		if o.type == "MESH":
			me = o.data
			tris = sum(len(p.vertices) - 2 for p in me.polygons)
			bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
			mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
			mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
			mods = [m.type for m in o.modifiers]
			line += " v=%d tris=%d min=(%.2f,%.2f,%.2f) max=(%.2f,%.2f,%.2f) mats=%s vg=%d mods=%s hide=%s uv=%d" % (
				len(me.vertices), tris, *mn, *mx, [m.name for m in me.materials if m], len(o.vertex_groups), mods,
				o.hide_get() or o.hide_render, len(me.uv_layers))
		elif o.type == "ARMATURE":
			line += " bones=%d mw_scale=%s" % (len(o.data.bones), tuple(round(v, 3) for v in o.matrix_world.to_scale()))
		print(line)
	for m in bpy.data.materials:
		texs = []
		if m.node_tree:
			for n in m.node_tree.nodes:
				if n.type == "TEX_IMAGE" and n.image:
					lnk = [l.to_socket.name + ">" + l.to_node.name for l in n.outputs[0].links]
					texs.append("%s %dx%d %s" % (n.image.name, n.image.size[0], n.image.size[1], lnk))
		print("MAT", m.name, "blend=%s" % getattr(m, "surface_render_method", "?"), texs)
	print("actions", [a.name for a in bpy.data.actions])
