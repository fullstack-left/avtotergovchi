# Measures where the template joints sit inside the inspector body (height
# fractions, torso-depth fractions, offsets from limb cross-section centres).
# rig_people.py copies these numbers into its FIT table to make the first
# joint guess on unrigged bodies, then refines the guess on the body itself.
# blender -b --python-exit-code 1 --python pipeline/people/calibrate_template.py
import bpy, os, sys, json
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import peoplelib as L
import peoplefit as F

SK = json.load(open(os.path.join(L.PEOPLE_SRC, "skeleton.json")))
L.reset()
objs = L.import_glb(os.path.join(L.SOURCE, "police_man_rigged.glb"))
arm = next(o for o in objs if o.type == "ARMATURE")
arm.data.pose_position = "REST"
bpy.context.view_layer.update()
meshes = [o for o in objs if o.type == "MESH" and not o.name.startswith("Ico")]
md = F.meshdata_from_objects(meshes)
hips_src = next(arm.matrix_world @ b.head_local for b in arm.data.bones if b.name.split(":")[-1].startswith("Hips"))
md.V[:, 0] -= hips_src.x
md.V[:, 1] -= hips_src.y
V = md.V
sole = V[:, 2].min()
body = F.meshdata_from_objects([o for o in meshes if o.name == "Object_91"])
Hb = body.V[:, 2].max() - sole
print("sole %.4f  cap top %.4f  head top %.4f  Hb %.4f" % (sole, V[:, 2].max(), body.V[:, 2].max(), Hb))
J = {n: np.array(SK["rest"][n]["head"]) for n in SK["bones"]}
Z = np.array([0, 0, 1.0])
chest = F.torso_halfwidth(md, sole + 0.71 * Hb)
print("chest halfwidth (zf .71) %.4f" % chest)
for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "RightShoulder", "RightArm"]:
	h = J[n]
	print("%-13s zf=%.4f yf=%s xr=%.4f" % (n, (h[2] - sole) / Hb, F.depth_frac(md, h[2], h[1]), h[0] / chest))
for side, sg in (("Left", 1), ("Right", -1)):
	thigh_c, _ = F.slice_centre(md, np.array([sg * 0.09, 0.0, sole + 0.45 * Hb]), Z)
	print(side, "thigh centre zf.45", thigh_c, "UpLeg - thigh centre", J[side + "UpLeg"] - thigh_c)
	for b in ("Leg", "Foot"):
		h = J[side + b]
		c, cnt = F.slice_centre(md, h, Z)
		print("  %s zf=%.4f joint-centre=%s n=%d" % (b, (h[2] - sole) / Hb, h - c, cnt))
	foot = V[(V[:, 2] < sole + 0.05) & (V[:, 0] * sg > 0)]
	heel, toe = foot[:, 1].max(), foot[:, 1].min()
	tb = J[side + "ToeBase"]
	print("  foot heel %.4f toe %.4f  toebase frac %.4f x-off %.4f  z %.4f" % (heel, toe, (heel - tb[1]) / (heel - toe), tb[0] - foot[:, 0].mean(), tb[2] - sole))
	sh = J[side + "Arm"]
	tip = F.limb_tip(V, sg, sh, sole + 0.6 * Hb)
	ln = np.linalg.norm(tip - sh)
	d = (tip - sh) / ln
	print("  hand tip", tip, "len %.4f" % ln)
	for b in ("ForeArm", "Hand"):
		h = J[side + b]
		f = (h - sh) @ d / ln
		c, cnt = F.slice_centre(md, h, d, r=0.08)
		print("  %s frac %.4f joint-centre=%s n=%d" % (b, f, h - c, cnt))
	ac, _ = F.slice_centre(md, sh + d * 0.06, d, r=0.09)
	print("  upper-arm centre 6cm out", ac, "shoulder joint - that", sh - ac)
