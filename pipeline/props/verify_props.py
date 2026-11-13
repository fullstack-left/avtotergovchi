"""Re-import every prop GLB in a clean Blender scene and check it against props.json:

    blender -b --python-exit-code 1 --python pipeline/props/verify_props.py

triangle count, size (in the prop's own frame), all faces triangles, materials,
the ground contact of the road / street props, the tri budgets. Writes
assets-src/props/review/verify.json; exits 1 on any failure.
"""
import json
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROPS = os.path.join(ROOT, "game", "assets", "props")
OUT = os.path.join(ROOT, "assets-src", "props", "review", "verify.json")
Y_UP = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))


def main():
	db = json.load(open(os.path.join(PROPS, "props.json")))["props"]
	report, bad = {}, []
	for pid, info in db.items():
		bpy.ops.wm.read_factory_settings(use_empty=True)
		bpy.ops.import_scene.gltf(filepath=os.path.join(PROPS, info["file"]))
		obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
		r = {"objects": len(obs)}
		ob = obs[0]
		me = ob.data
		mw = ob.matrix_world
		if info.get("mesh_space") == "skeleton_rest":
			# back to the prop's own frame: (Y_UP^-1 @ bone_rest_gltf) @ grip
			B = Y_UP.inverted() @ Matrix(info["bone_rest"])
			mw = (B @ Matrix(info["grip"])).inverted() @ mw
		co = np.array([tuple(mw @ v.co) for v in me.vertices])
		size = (co.max(0) - co.min(0)).round(4).tolist()
		tris = sum(len(p.vertices) - 2 for p in me.polygons)
		ngons = sum(1 for p in me.polygons if len(p.vertices) != 3)
		r.update(tris=tris, size_m=size, ngons=ngons, materials=[m.name for m in me.materials],
			images=sorted({n.image.name for m in me.materials if m and m.node_tree
				for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}))
		errs = []
		if len(obs) != 1:
			errs.append("objects %d" % len(obs))
		if tris != info["tris"]:
			errs.append("tris %d != json %d" % (tris, info["tris"]))
		if tris > info["tri_budget"]:
			errs.append("over budget")
		if ngons:
			errs.append("ngons %d" % ngons)
		if max(abs(a - b) for a, b in zip(size, info["size_m"])) > 0.0015:
			errs.append("size %s != json %s" % (size, info["size_m"]))
		if any(abs(s - 1.0) > 1e-4 for s in ob.matrix_world.to_scale()):
			errs.append("object scale not 1")
		if info["kind"] in ("road", "street", "road+hand") and info["file"] != "barrier_tape.glb":
			# flat bottom: some face lies on z = 0 facing down
			zmin = float(co[:, 2].min())
			down = sum(p.area for p in me.polygons if (mw.to_3x3() @ p.normal).z < -0.99
				and abs((mw @ p.center).z) < 0.002)
			r.update(z_min=round(zmin, 5), ground_face_area_m2=round(down, 4))
			if abs(zmin) > 0.0005:
				errs.append("not on the ground: z_min %.4f" % zmin)
			if down <= 0.0:
				errs.append("no flat face on the ground")
		if info["file"] in ("cone.glb", "warning_triangle.glb", "barrier_tape.glb", "barrier_post.glb",
				"bollard.glb") and "reflective" not in r["materials"]:
			errs.append("no 'reflective' material")
		# winding: after welding the split vertices, every edge between two faces
		# must be walked in opposite directions by them (bmesh: is_contiguous)
		bm = bmesh.new()
		bm.from_mesh(me)
		bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
		flipped = sum(1 for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous)
		# every closed shell must face outwards: its signed volume > 0
		inside_out, closed = 0, 0
		seen = set()
		for f0 in bm.faces:
			if f0.index in seen:
				continue
			isl, stack = [], [f0]
			seen.add(f0.index)
			while stack:
				f = stack.pop()
				isl.append(f)
				for e in f.edges:
					for g in e.link_faces:
						if g.index not in seen:
							seen.add(g.index)
							stack.append(g)
			if all(len(e.link_faces) == 2 for f in isl for e in f.edges):
				closed += 1
				vol = 0.0
				for f in isl:
					v = [x.co for x in f.verts]
					for i in range(1, len(v) - 1):
						vol += v[0].dot(v[i].cross(v[i + 1])) / 6.0
				if vol < 0:
					inside_out += 1
		bm.free()
		r.update(flipped_edges=flipped, closed_shells=closed, inside_out_shells=inside_out)
		if flipped:
			errs.append("inconsistent winding on %d edges" % flipped)
		if inside_out:
			errs.append("%d closed shells inside-out" % inside_out)
		r["errors"] = errs
		report[pid] = r
		print("VERIFY %-17s %s tris %4d size %s %s" % (pid, "OK  " if not errs else "FAIL", tris, size,
			"; ".join(errs)))
		if errs:
			bad.append(pid)
	with open(OUT, "w", newline="\n") as f:
		json.dump(report, f, indent=1)
		f.write("\n")
	if bad:
		print("FAILED", bad)
		sys.exit(1)
	print("all props OK")


main()
