# Human animation clips for every person in the game (Blender, headless):
#   blender -b --python-exit-code 1 --python pipeline/people/make_anims.py
#   (add "-- --clips walk,run" to build / check only some clips, but the
#    export always needs all clips, so a partial run skips the export)
#
# Loads assets-src/people/skeleton.blend (never modified), writes one action
# per clip from analytic, loop-safe curves sampled every frame:
#   * locomotion: feet are placed on the ground and rolled heel -> ball ->
#     toe about fixed pivots, the pelvis height comes from a knee-flexion
#     profile of the loaded leg, then both legs are solved with analytic
#     two-bone IK (hinge knees) and baked to rotation keys;
#   * standing clips: feet pinned at their rest place by the same IK.
# Then it evaluates every frame through the depsgraph and measures foot
# slip, sole height, knee hyperextension, arm-in-body penetration (template
# mesh, linear-blend skinned) and loop pops; exports
# game/assets/people/anims.glb + anims.json and re-imports the GLB to check
# names / ranges / rotations. The GLB holds the armature plus a 1 mm
# "SkinAnchor" triangle weighted to Hips (glTF / Godot only build a
# skeleton from a skin, and a skin needs a mesh); tracks: rotation on all 22
# bones, translation on Hips only. Loops: key N == key 0; anims.json
# "frames" = N for loops, number of samples (N + 1) for one-shots.
# Review renders: review_anims.py.
import bpy, json, math, os, sys
import numpy as np
from mathutils import Vector, Quaternion

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import anim_lib as al
from anim_lib import (BONES, FPS, SIDES, FWD, Vector as V, Rz, ypr, rad, deg, harm, seq, smooth,
	periodic_hermite, hermite, softmin, build_pose, local_quats)
import body_model as bm

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SKEL = os.path.join(ROOT, "assets-src", "people", "skeleton.blend")
TEMPLATE = os.path.join(ROOT, "assets-src", "people", "source", "police_man_rigged.glb")
WORK = os.path.join(ROOT, "assets-src", "people", "work", "anims")
OUT_DIR = os.path.join(ROOT, "game", "assets", "people")
OUT_GLB = os.path.join(OUT_DIR, "anims.glb")
OUT_JSON = os.path.join(OUT_DIR, "anims.json")

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
	if name in ARGS:
		return ARGS[ARGS.index(name) + 1]
	return default


# ============================================================ shared poses
# Relaxed arm hanging at the side: lowered 75 deg from the T-pose, a little
# forward, slight elbow bend, palms facing the thighs.
REL_ARM = {"fk": (75.0, 4.0, 8.0, 14.0), "pron": 15.0, "wrist": (6.0, 0.0)}


def rel_arm(dl=0.0, df=0.0, de=0.0, dw=0.0):
	l, f, t, e = REL_ARM["fk"]
	return {"fk": (l + dl, f + df, t, e + de), "pron": REL_ARM["pron"], "wrist": (REL_ARM["wrist"][0] + dw, 0.0)}


def knee_pole(sg, yaw=0.0, out=6.0):
	return Rz(yaw * 0.5 + sg * out) @ FWD


def hip_z(rig, s, pel, xy, ankle, flex):
	"""Hips z offset that puts leg s's hip joint at distance reach(flex) from the ankle."""
	side = "Left" if s == "L" else "Right"
	base = rig.h["Hips"] + V((xy[0], xy[1], 0.0)) + ypr(*pel) @ (rig.h[side + "UpLeg"] - rig.h["Hips"])
	D = rig.legs[s].reach(flex)
	d = ankle - base
	return ankle.z - base.z + math.sqrt(max(D * D - d.x * d.x - d.y * d.y, 0.0))


STAND_KNEE = 4.0   # deg: the loaded leg of a standing person is nearly straight


def stand_legs(rig, spec, yaw=0.0):
	"""Feet pinned at rest; hips height from the straighter (loaded) leg, the
	other knee bends. spec["crouch"] is an extra lowering (<= 0)."""
	x, y = spec.get("hips_off", (0.0, 0.0, 0.0))[:2]
	dz = spec.get("crouch", 0.0)
	z = min(hip_z(rig, s, spec["pelvis"], (x, y), rig.h[side + "Foot"], STAND_KNEE) for s, side, sg in SIDES)
	spec["hips_off"] = (x, y, z + dz)
	for s, side, sg in SIDES:
		spec["leg_" + s] = {"ankle": rig.h[side + "Foot"].copy(), "phi": 0.0, "mtp": 0.0,
			"pole": knee_pole(sg, yaw)}
	return spec


def stand_off(rig, pelvis, xy, crouch=0.0):
	z = min(hip_z(rig, s, pelvis, xy, rig.h[side + "Foot"], STAND_KNEE) for s, side, sg in SIDES)
	return (xy[0], xy[1], z + crouch)


def attach(rig, pt, off, pelvis):
	"""A point riding on the pelvis (rest-space point -> posed)."""
	return rig.h["Hips"] + V(off) + ypr(*pelvis) @ (V(pt) - rig.h["Hips"])


# ============================================================ standing clips
def idle_spec(rig, t, L=4.0):
	w = harm(t, L, [(1, 1.0, 0.0)])                       # weight shift L <-> R
	br = harm(t, L, [(1, 1.0, 0.25), (2, 0.15, 0.1)])     # one breath (~15 / min)
	spec = {
		"hips_off": (0.013 * w, 0.002 * harm(t, L, [(2, 1.0, 0.1)]), 0.0), "crouch": -0.001,
		"pelvis": (1.2 * harm(t, L, [(1, 1.0, 0.1)]), 0.6 * harm(t, L, [(2, 1.0, 0.3)]), -1.6 * w),
		"chest": (-0.8 * harm(t, L, [(1, 1.0, 0.15)]), 0.5 + 0.4 * br, 0.7 * w),
		"breath": 1.2 * br,
		"head": (3.0 * harm(t, L, [(1, 1.0, 0.35), (2, 0.4, 0.0)]), -1.0 + 1.2 * harm(t, L, [(3, 1.0, 0.1), (1, 0.6, 0.5)]),
			0.8 * harm(t, L, [(1, 1.0, 0.6)])),
		"clav_L": (0.8 * br, 0.0), "clav_R": (0.8 * br, 0.0),
	}
	sway = 1.5 * harm(t, L, [(1, 1.0, 0.2)])
	spec["arm_L"] = rel_arm(df=sway + 0.4 * br, de=1.0 * harm(t, L, [(2, 1.0, 0.0)]))
	spec["arm_R"] = rel_arm(df=-sway * 0.7 + 0.4 * br, de=1.0 * harm(t, L, [(2, 1.0, 0.4)]))
	return stand_legs(rig, spec, spec["pelvis"][0])


def back_point(body):
	v = body.v
	m = (np.abs(v[:, 0]) < 0.09) & (v[:, 2] > 0.93) & (v[:, 2] < 1.02)
	return float(v[m, 1].max())


def hip_side_x(body):
	"""Half width of the pelvis / hips (template) around the iliac crest."""
	v = body.v
	m = (v[:, 2] > 0.86) & (v[:, 2] < 1.06) & (np.abs(v[:, 1]) < 0.08) & np.isin(body.dom, [bm.BI["Hips"], bm.BI["Spine"]])
	return float(np.abs(v[m, 0]).max())


def idle_alt_spec(rig, t, L=5.0, back_y=0.13):
	w = harm(t, L, [(1, 1.0, 0.0)])
	br = harm(t, L, [(1, 1.0, 0.2), (2, 0.2, 0.0)])
	pelvis = (1.5 * harm(t, L, [(1, 1.0, 0.1)]), 1.5 + 0.4 * harm(t, L, [(2, 1.0, 0.0)]), -1.8 * w)
	off = stand_off(rig, pelvis, (0.016 * w, 0.0), -0.001)
	spec = {
		"hips_off": off, "pelvis": pelvis, "crouch": -0.001,
		"chest": (-1.0 * harm(t, L, [(1, 1.0, 0.15)]), -2.0 + 0.4 * br, 0.8 * w),
		"breath": 1.0 * br,
		"head": (5.0 * harm(t, L, [(1, 1.0, 0.4)]), -2.0 + 1.0 * harm(t, L, [(2, 1.0, 0.0)]), 0.6 * w),
		"clav_L": (0.5 * br, -5.0), "clav_R": (0.5 * br, -5.0),
	}
	# Hands clasped behind the back: the right hand holds the left wrist,
	# both a little behind the sacrum (targets ride on the pelvis).
	yb = back_y
	tl = attach(rig, (0.035, yb + 0.045, 0.975), off, pelvis)
	tr = attach(rig, (-0.030, yb + 0.075, 0.955), off, pelvis)
	q = ypr(*pelvis)
	spec["arm_L"] = {"ik": tl, "pole": q @ V((1.0, 0.7, -0.5)),
		"hand": (q @ V((-0.75, 0.05, -0.65)), q @ V((0.0, 1.0, 0.1)))}
	spec["arm_R"] = {"ik": tr, "pole": q @ V((-1.0, 0.7, -0.5)),
		"hand": (q @ V((0.85, 0.0, -0.5)), q @ V((0.1, -1.0, 0.0)))}
	return stand_legs(rig, spec, pelvis[0])


def talk_spec(rig, t, L=4.0):
	w = harm(t, L, [(1, 1.0, 0.05)])
	g1 = harm(t, L, [(2, 1.0, 0.0), (3, 0.5, 0.2), (5, 0.25, 0.6)])   # right-hand beats
	g2 = harm(t, L, [(2, 1.0, 0.3), (3, 0.6, 0.7), (4, 0.3, 0.1)])    # left-hand beats
	br = harm(t, L, [(1, 1.0, 0.3)])
	spec = {
		"hips_off": (0.011 * w, 0.0, 0.0), "crouch": -0.0015,
		"pelvis": (2.0 * harm(t, L, [(1, 1.0, 0.2)]), 0.5, -1.4 * w),
		"chest": (-3.0 * harm(t, L, [(1, 1.0, 0.25), (2, 0.4, 0.1)]), 2.5 + 1.0 * harm(t, L, [(2, 1.0, 0.1)]), 0.6 * w),
		"breath": 0.8 * br,
		"head": (4.0 * harm(t, L, [(1, 1.0, 0.3), (2, 0.5, 0.6)]), 1.0 + 3.0 * harm(t, L, [(4, 1.0, 0.0), (6, 0.4, 0.2)]),
			1.5 * harm(t, L, [(1, 1.0, 0.7)])),
		"clav_L": (1.0 + 0.8 * g2, 3.0), "clav_R": (1.0 + 1.0 * g1, 3.0),
	}
	spec["arm_R"] = {"fk": (64.0 + 4.0 * g1, 30.0 + 9.0 * g1 + 4.0 * harm(t, L, [(1, 1.0, 0.0)]), 22.0, 78.0 + 14.0 * g1),
		"pron": -45.0 + 18.0 * harm(t, L, [(3, 1.0, 0.1)]), "wrist": (-12.0 + 8.0 * g1, 0.0), "abd_fwd": 4.0}
	spec["arm_L"] = {"fk": (66.0 + 3.0 * g2, 24.0 + 7.0 * g2, 22.0, 72.0 + 12.0 * g2),
		"pron": -35.0 + 15.0 * harm(t, L, [(2, 1.0, 0.5)]), "wrist": (-10.0 + 6.0 * g2, 0.0), "abd_fwd": 4.0}
	return stand_legs(rig, spec, spec["pelvis"][0])


def talk_alt_spec(rig, t, L=4.0, hip_x=0.2):
	w = harm(t, L, [(1, 1.0, 0.0)])
	g = harm(t, L, [(2, 1.0, 0.1), (3, 0.4, 0.5)])
	pelvis = (2.5 + 1.0 * harm(t, L, [(1, 1.0, 0.2)]), 0.5, -2.2 - 0.6 * w)
	off = stand_off(rig, pelvis, (0.018 + 0.004 * w, 0.0), -0.001)
	spec = {
		"hips_off": off, "pelvis": pelvis, "crouch": -0.001,
		"chest": (-1.0 - 2.0 * harm(t, L, [(1, 1.0, 0.3)]), 1.5 + 0.6 * harm(t, L, [(2, 1.0, 0.2)]), 1.5 + 0.4 * w),
		"breath": 0.8 * harm(t, L, [(1, 1.0, 0.3)]),
		"head": (-3.0 + 3.0 * harm(t, L, [(1, 1.0, 0.4)]), 0.5 + 2.5 * harm(t, L, [(4, 1.0, 0.2), (2, 0.5, 0.0)]),
			-2.0 + 1.0 * harm(t, L, [(1, 1.0, 0.1)])),
		"clav_L": (2.0, 0.0), "clav_R": (0.5 + 0.5 * g, 2.0),
	}
	# left fist on the hip (iliac crest), elbow out to the side
	q = ypr(*pelvis)
	spec["arm_L"] = {"ik": attach(rig, (hip_x + 0.05, 0.035, 1.05), off, pelvis), "pole": q @ V((1.0, 0.6, 0.1)),
		"hand": (q @ V((0.12, 0.45, -1.0)), q @ V((-1.0, 0.15, 0.1)))}
	spec["arm_R"] = {"fk": (68.0 + 2.5 * g, 22.0 + 6.0 * g, 20.0, 70.0 + 10.0 * g),
		"pron": -40.0 + 12.0 * harm(t, L, [(2, 1.0, 0.4)]), "wrist": (-8.0 + 5.0 * g, 0.0), "abd_fwd": 3.0}
	return stand_legs(rig, spec, pelvis[0])


def wave_spec(rig, t, L=2.0):
	base = idle_spec(rig, t * 2.0, 4.0)  # idle body (loop-safe: 2 s maps onto the 4 s idle)
	wv = math.sin(2.0 * math.pi * 3.0 * t / L)   # 3 waves per loop
	base["chest"] = (base["chest"][0] - 3.0, base["chest"][1], base["chest"][2] + 2.5)
	base["head"] = (-4.0, -4.0 + base["head"][1] * 0.3, 0.0)
	base["clav_R"] = (14.0, 4.0)
	base["arm_R"] = {"fk": (-58.0, 22.0, -75.0, 35.0 + 12.0 * wv), "pron": 0.0, "wrist": (-6.0, 0.0),
		"abd_fwd": 10.0 * wv}
	return base


def signal_spec(rig, t, L=3.5):
	base = idle_spec(rig, t * 4.0 / L, 4.0)
	down = (75.0, 4.0, 8.0, 14.0, 0.0, 15.0)
	fwd_up = (90.0, 122.0, -30.0, 5.0, 12.0, 0.0)      # pointing at the approaching car
	side = (38.0, 22.0, -30.0, 6.0, 0.0, 0.0)          # pointing to the roadside on the right
	keys = [(0.0, down), (0.5, fwd_up), (1.5, fwd_up), (2.1, side), (2.9, side), (3.5, down)]
	lo, fl, tw, el, ab, pr = seq(t, keys)
	# two small "pull over here" flicks of the forearm while pointing aside
	if 2.15 < t < 2.85:
		el += 14.0 * math.sin(math.pi * (t - 2.15) / 0.35) ** 2
	base["arm_R"] = {"fk": (lo, fl, tw, el), "pron": pr, "wrist": (0.0, 0.0), "abd_fwd": ab}
	a = seq(t, [(0.0, 0.0), (0.5, 1.0), (1.5, 1.0), (2.1, 0.0), (3.5, 0.0)])      # forward point weight
	b = seq(t, [(0.0, 0.0), (1.5, 0.0), (2.1, 1.0), (2.9, 1.0), (3.5, 0.0)])      # side point weight
	base["clav_R"] = (8.0 * a + 2.0 * b, 6.0 * a)
	base["chest"] = (base["chest"][0] - 14.0 * b + 2.0 * a, base["chest"][1] - 1.0 * a, base["chest"][2] + 1.5 * b)
	base["pelvis"] = (base["pelvis"][0] - 4.0 * b, base["pelvis"][1], base["pelvis"][2])
	base["head"] = (-38.0 * b + base["head"][0] * 0.3, -1.0 - 6.0 * b, 0.0)
	base["arm_L"] = rel_arm(dl=2.0 * b)
	return stand_legs(rig, base, base["pelvis"][0])


def give_spec(rig, t, L=2.2):
	base = idle_spec(rig, 0.0, 4.0)
	k = seq(t, [(0.0, 0.0), (0.65, 1.0), (1.45, 1.0), (2.2, 0.0)])
	l0, f0, t0, e0 = REL_ARM["fk"]
	arm = (l0 + (80.0 - l0) * k, f0 + (55.0 - f0) * k, t0 + (-8.0 - t0) * k, e0 + (50.0 - e0) * k)
	base["arm_R"] = {"fk": arm, "pron": REL_ARM["pron"] + (-55.0 - REL_ARM["pron"]) * k,
		"wrist": (REL_ARM["wrist"][0] + (-14.0 - REL_ARM["wrist"][0]) * k, 0.0)}
	c = base["chest"]
	base["chest"] = (c[0] + 6.0 * k, c[1] + 4.0 * k, c[2])
	h = base["head"]
	base["head"] = (h[0] - 3.0 * k, h[1] + 9.0 * k, h[2])
	base["clav_R"] = (base["clav_R"][0], 6.0 * k)
	return base


PHONE_WRIST = (-0.16, -0.045, 0.02)  # wrist, relative to the Head joint (neck top), head frame


def phone_spec(rig, t, L=4.0):
	w = harm(t, L, [(1, 1.0, 0.0)])
	spec = idle_spec(rig, t, L)
	spec["head"] = (6.0 * harm(t, L, [(1, 1.0, 0.3)]) - 4.0, 2.0 + 2.5 * harm(t, L, [(3, 1.0, 0.0), (2, 0.4, 0.3)]), -8.0)
	spec["chest"] = (spec["chest"][0] - 2.0, spec["chest"][1], spec["chest"][2] - 1.0)
	spec["clav_R"] = (4.0, 2.0)
	# where the head is this frame -> phone at the right ear
	tmp = dict(spec)
	tmp["arm_R"] = REL_ARM
	off, G, P, _ = build_pose(rig, tmp)
	ear = P["Head"] + G["Head"] @ V(PHONE_WRIST)
	qh = G["Head"]
	spec["arm_R"] = {"ik": ear, "pole": V((-1.0, -0.45, -0.55)),
		"hand": (qh @ V((0.28, -0.22, 1.0)), qh @ V((1.0, -0.05, -0.3)))}
	spec["arm_L"] = rel_arm(df=1.5 * w)
	return spec


def look_spec(rig, t, L=5.0):
	spec = idle_spec(rig, t * 4.0 / L, 4.0)
	yaw = seq(t, [(0.0, 0.0), (0.9, 48.0), (1.9, 48.0), (3.0, -48.0), (4.0, -48.0), (5.0, 0.0)])
	pitch = seq(t, [(0.0, 0.0), (0.9, -3.0), (1.9, 2.0), (3.0, -2.0), (4.0, 1.0), (5.0, 0.0)])
	p = spec["pelvis"]
	spec["pelvis"] = (p[0] + 0.10 * yaw, p[1], p[2])
	c = spec["chest"]
	spec["chest"] = (0.35 * yaw, c[1], c[2])
	h = spec["head"]
	spec["head"] = (yaw + 0.3 * h[0], pitch + 0.3 * h[1], h[2] * 0.5)
	spec["arm_L"] = rel_arm(df=-0.04 * yaw)
	spec["arm_R"] = rel_arm(df=0.04 * yaw)
	return stand_legs(rig, spec, spec["pelvis"][0])


# ============================================================ locomotion
GAITS = {
	"walk": dict(N=32, v=1.35, duty=0.61, phi_hs=18.0, p_ff=0.085, p_ho=0.32, phi_to=-58.0, phi_to_slope=-300.0,
		phi_min=-63.0, mtp_max=38.0, h_harm=4,
		p_sw=0.83, phi_sw=4.0, width=0.062, y_contact=-0.372, pk_dt=0.11, knee_pk=62.0, alpha_pk_slope=1.6,
		knee=[(0.0, 5.0, 0.0), (0.14, 17.0, 0.0), (0.40, 6.0, -10.0)], h_mode="knee",
		yaw=4.5, list=4.0, sway=0.018, tilt=(0.0, 1.2), lean=3.0, thorax=3.5, head_pitch=-1.0,
		arm=dict(lower=75.0, f0=3.0, fa=16.0, e0=20.0, ea=10.0, lag=0.04, twist=8.0, pron=15.0),
		bob_lag=0.0, fore=0.008),
	"walk_old": dict(N=36, v=0.90, duty=0.64, phi_hs=10.0, p_ff=0.10, p_ho=0.38, phi_to=-36.0, phi_to_slope=-240.0,
		phi_min=-41.0, mtp_max=40.0, h_harm=2,
		p_sw=0.86, phi_sw=2.0, width=0.075, y_contact=-0.32, pk_dt=0.11, knee_pk=52.0, alpha_pk_slope=1.6,
		knee=[(0.0, 9.0, 0.0), (0.15, 19.0, 0.0), (0.42, 11.0, -10.0)], h_mode="knee",
		yaw=2.5, list=2.5, sway=0.022, tilt=(6.0, 0.8), lean=16.0, thorax=2.0, head_pitch=-2.0,
		spine_w=(0.15, 0.30, 0.55), clav_prot=6.0,
		arm=dict(lower=73.0, f0=6.0, fa=8.0, e0=28.0, ea=6.0, lag=0.05, twist=12.0, pron=20.0),
		bob_lag=0.0, fore=0.005),
	"run": dict(N=22, v=3.2, duty=0.34, phi_hs=8.0, p_ff=0.05, p_ho=0.14, phi_to=-55.0, phi_to_slope=-300.0,
		phi_min=-60.0, mtp_max=42.0,
		p_sw=0.80, phi_sw=8.0, width=0.045, y_contact=-0.34, pk_dt=0.26, knee_pk=100.0, h_harm=6, late=(0.91, 21.0, 3.0), alpha_pk=0.2,
		knee_run=[(0.0, 15.0, 300.0), (0.165, 47.0, 0.0), (0.34, 22.0, -150.0)], h_mode="run",
		yaw=6.0, list=4.5, sway=0.012, tilt=(4.0, 1.5), lean=9.0, thorax=6.0, head_pitch=-9.0,
		arm=dict(lower=66.0, f0=4.0, fa=26.0, e0=88.0, ea=12.0, lag=0.03, twist=4.0, pron=10.0),
		bob_lag=0.0, fore=0.0),
}


class Gait:
	def __init__(self, rig, body, name):
		self.g = g = GAITS[name]
		self.rig, self.body, self.name = rig, body, name
		self.N = g["N"]
		self.T = self.N / FPS
		self.v = g["v"]
		self.stride = self.v * self.T
		b = g["duty"]
		# foot pitch (toes up +): heel strike, foot flat, heel rise accelerating
		# into toe-off, lowest just after toe-off, back up through the swing
		pmin = b + g.get("dp_min", 0.04)
		self.phi_knots = [(0.0, g["phi_hs"], 0.0), (g["p_ff"], 0.0, 0.0), (g["p_ho"], 0.0, 0.0),
			(b, g["phi_to"], g["phi_to_slope"]), (pmin, g["phi_min"], 0.0),
			(g["p_sw"], g["phi_sw"], (g["phi_hs"] - g["phi_min"]) / (1.0 - pmin) * 0.9)]
		self._build()

	def phi(self, p):
		return periodic_hermite(self.phi_knots, p)

	def mtp_stance(self, phi):
		return softmin(-phi, self.g["mtp_max"], 4.0) if phi < 0 else 0.0

	def mtp(self, p):
		"""MTP (toe) bend: keeps the toe flat on the ground in stance, relaxes in swing."""
		b = self.g["duty"]
		if p <= b:
			return self.mtp_stance(self.phi(p))
		# swing: the toe's world pitch psi = phi + mtp rises smoothly from its
		# toe-off value to level, so the toe tip never dips below toe-off
		ph_b = self.phi(b)
		psi0 = ph_b + self.mtp_stance(ph_b)
		dpsi = (psi0 - (self.phi(b - 1e-3) + self.mtp_stance(self.phi(b - 1e-3)))) / 1e-3
		w = self.g.get("toe_relax", 0.16)
		psi = hermite(psi0, dpsi, 0.0, 0.0, (p - b) / w, w) if p < b + w else 0.0
		return softmin(-softmin(-(psi - self.phi(p)), 0.0, 2.0), self.g["mtp_max"] + 5.0, 3.0)

	def foot_off(self, s, phi, mtp):
		"""Ankle offset from the flat-foot ankle position for a rolled foot."""
		r = self.rig
		side = "Left" if s == "L" else "Right"
		A = r.h[side + "Foot"]
		Jm = r.h[side + "ToeBase"]
		H = V(self.body.foot[s]["heel"])
		T = V(self.body.foot[s]["toe"])
		k = r.k_foot[s]
		Rf = Quaternion(k, rad(phi))
		if phi >= 0.0:
			return (H - A) - Rf @ (H - A)
		Rt = Quaternion(k, rad(phi + mtp))
		jm = T - Rt @ (T - Jm)
		return jm - Rf @ (Jm - A) - A

	def stance_ankle(self, s, p):
		"""In-place ankle of leg s on the ground at its phase p in [0, duty]."""
		g, r = self.g, self.rig
		side, sg = ("Left", 1.0) if s == "L" else ("Right", -1.0)
		A = r.h[side + "Foot"]
		F0 = V((sg * g["width"], A.y + g["y_contact"], A.z))
		return F0 + V((0.0, self.v * self.T * p, 0.0)) + self.foot_off(s, self.phi(p), self.mtp(p))

	def pelvis(self, t):
		g = self.g
		u = t / self.T
		yaw = -g["yaw"] * math.cos(2 * math.pi * u)
		roll = -g["list"] * math.sin(2 * math.pi * (u + 0.07))
		pitch = g["tilt"][0] + g["tilt"][1] * math.cos(4 * math.pi * (u - 0.05))
		x = g["sway"] * math.sin(2 * math.pi * (u - 0.03))
		y = g["fore"] * math.sin(4 * math.pi * (u + 0.05))
		return (yaw, pitch, roll), (x, y)

	def hip_height(self, s, pel, xy, ankle, flex):
		return hip_z(self.rig, s, pel, xy, ankle, flex)

	def phase(self, s, t):
		return (t / self.T - (0.0 if s == "L" else 0.5)) % 1.0

	def h_at(self, t):
		u = t / self.T
		X = self.hX
		v = X[0].real
		for k in range(1, len(X)):
			v += 2.0 * (X[k] * complex(math.cos(2 * math.pi * k * u), math.sin(2 * math.pi * k * u))).real
		return v / self.N - self.h_viol

	def hip_joint(self, s, t):
		r = self.rig
		pel, xy = self.pelvis(t)
		side = "Left" if s == "L" else "Right"
		return (r.h["Hips"] + V((xy[0], xy[1], self.h_at(t)))
			+ ypr(*pel) @ (r.h[side + "UpLeg"] - r.h["Hips"])), pel

	def leg_polar(self, s, t, p):
		"""Stance leg vector hip->ankle in the pelvis-yaw frame: (alpha fwd, length, lateral)."""
		H, pel = self.hip_joint(s, t)
		rv = Rz(-pel[0]) @ (self.stance_ankle(s, p) - H)
		return (math.atan2(-rv.y, -rv.z), rv.length, rv.x)

	def _build(self):
		g, N = self.g, self.N
		b = g["duty"]
		# pass 1: pelvis height from the stance legs only
		raw, lim = [], []
		for f in range(N):
			t = f / FPS
			pel, xy = self.pelvis(t)
			lims = []
			for s in ("L", "R"):
				p = self.phase(s, t)
				if p <= b:
					lims.append(self.hip_height(s, pel, xy, self.stance_ankle(s, p), al.KNEE_MIN + 0.5))
			lim.append(min(lims) if lims else 1.0)
			if g["h_mode"] == "knee":
				# the leg in the first half of its cycle carries the body
				lead = "L" if self.phase("L", t) < 0.5 else "R"
				pl = self.phase(lead, t)
				raw.append(self.hip_height(lead, pel, xy, self.stance_ankle(lead, pl), self.knee_des(pl)))
			else:
				# running: the leg on the ground follows its knee profile; flight is filled below
				st = [s for s in ("L", "R") if self.phase(s, t) <= b]
				if st:
					pl = self.phase(st[0], t)
					raw.append(self.hip_height(st[0], pel, xy, self.stance_ankle(st[0], pl),
						self._pw(g["knee_run"], pl)))
				else:
					raw.append(float("nan"))
		self.h_viol = 0.0
		if g["h_mode"] == "run":
			# ballistic flight between toe-off and the next contact
			raw = np.array(raw)
			nan = np.where(np.isnan(raw))[0]
			gpf = 9.81 / FPS / FPS
			i = 0
			while i < len(nan):
				j = i
				while j + 1 < len(nan) and nan[j + 1] == nan[j] + 1:
					j += 1
				a, e = nan[i] - 1, (nan[j] + 1) % N
				n = nan[j] - nan[i] + 2
				za, ze = raw[a % N], raw[e]
				for k in range(1, n):
					raw[(a + k) % N] = za + (ze - za) * k / n + 0.5 * gpf * k * (n - k)
				i = j + 1
			raw = list(raw)
		if g["h_mode"] in ("knee", "run"):
			# smooth (few harmonics) curve under both the lead-leg profile and the
			# reach limit of every leg on the ground: push the raw curve down
			# locally wherever its smooth version would overreach
			K = g.get("h_harm", 4)
			L = np.array(lim)
			hr = np.minimum(np.array(raw), L)
			for _ in range(60):
				X = np.fft.rfft(hr)
				X[K + 1:] = 0
				hs = np.fft.irfft(X, N)
				ex = hs - L
				if ex.max() < 1e-4:
					break
				hr = hr - np.maximum(ex, 0.0) * 1.5
			self.hX = np.fft.rfft(hr)[:K + 1]
			self.raw = np.array(raw)
		h = np.array([self.h_at(f / FPS) for f in range(N)])
		viol = float(np.max(h - np.array(lim)))
		self.h_viol = max(0.0, viol)
		self.h = np.array([self.h_at(f / FPS) for f in range(N)])
		# swing: Hermite of the leg vector between toe-off and the next contact,
		# with a knot at peak knee flexion; matches the stance values + slopes
		dp = 1e-3
		self.swing = {}
		for s in ("L", "R"):
			o = 0.0 if s == "L" else 0.5
			tt = lambda p: ((p + o) % 1.0) * self.T if False else (p + o) * self.T
			a1 = self.leg_polar(s, tt(b), b)
			a0 = self.leg_polar(s, tt(b - dp), b - dp)
			c0 = self.leg_polar(s, tt(1.0), 0.0)
			c1 = self.leg_polar(s, tt(1.0 + dp), dp)
			sl_to = [(x1 - x0) / dp for x0, x1 in zip(a0, a1)]
			sl_hs = [(x1 - x0) / dp for x0, x1 in zip(c0, c1)]
			pk = b + g["pk_dt"]
			lc = self.rig.legs[s]
			ak = [(b, a1[0]), (pk, a1[0] + (c0[0] - a1[0]) * g.get("alpha_pk", 0.35))]
			dk = [(b, a1[1]), (pk, lc.reach(g["knee_pk"]))]
			if "late" in g:  # (phase, knee flexion, alpha offset from contact) in terminal swing
				pl, kl, aoff = g["late"]
				ak.append((pl, c0[0] + rad(aoff)))
				dk.append((pl, lc.reach(kl)))
			ak.append((1.0, c0[0]))
			dk.append((1.0, c0[1]))

			def knots(kv, s0, s1, flat_pk, pk_slope=None):
				out = [(kv[0][0], kv[0][1], s0)]
				for i in range(1, len(kv) - 1):
					m = (kv[i + 1][1] - kv[i - 1][1]) / (kv[i + 1][0] - kv[i - 1][0])
					if i == 1 and flat_pk:
						m = 0.0
					elif i == 1 and pk_slope is not None:
						m = pk_slope
					out.append((kv[i][0], kv[i][1], m))
				out.append((kv[-1][0], kv[-1][1], s1))
				if flat_pk:
					# Fritsch-Carlson limiting after the peak knot: the leg length must
					# not overshoot (no knee snapping straight before contact)
					for i in range(1, len(out) - 1):
						p0, v0, m0 = out[i]
						p1, v1, m1 = out[i + 1]
						sec = (v1 - v0) / (p1 - p0)
						if i >= 2:
							m0 = 0.0 if sec * m0 <= 0 else math.copysign(min(abs(m0), 3 * abs(sec)), sec)
							out[i] = (p0, v0, m0)
						if i + 1 < len(out) - 1:
							m1 = 0.0 if sec * m1 <= 0 else math.copysign(min(abs(m1), 3 * abs(sec)), sec)
							out[i + 1] = (p1, v1, m1)
				return out
			if "late" in g:
				# running: the leg is still lengthening at contact (impact flexes
				# the knee afterwards), so no slope match on the swing side here
				sl_hs = [sl_hs[0], max(0.0, sl_hs[1]), sl_hs[2]]
			aps = g.get("alpha_pk_slope")
			self.swing[s] = {"alpha": knots(ak, sl_to[0], sl_hs[0], False,
				None if aps is None else (c0[0] - a1[0]) / (1.0 - b) * aps), "d": knots(dk, sl_to[1], sl_hs[1], True),
				"lat": [(b, a1[2], sl_to[2]), (1.0, c0[2], sl_hs[2])]}
		self.frames = []
		for f in range(N):
			t = f / FPS
			pel, xy = self.pelvis(t)
			fr = {"t": t, "pel": pel, "xy": xy, "ank": {}, "st": {}, "ph": {}}
			for s in ("L", "R"):
				p = self.phase(s, t)
				fr["ph"][s] = p
				fr["st"][s] = p <= b
				fr["ank"][s] = self.stance_ankle(s, p) if p <= b else self.swing_ankle(s, t, p)
			self.frames.append(fr)

	@staticmethod
	def _pw(knots, p):
		for (p0, v0, m0), (p1, v1, m1) in zip(knots, knots[1:]):
			if p <= p1:
				return hermite(v0, m0, v1, m1, (p - p0) / (p1 - p0), p1 - p0)
		return knots[-1][1]

	def swing_ankle(self, s, t, p):
		sw = self.swing[s]
		alpha = self._pw(sw["alpha"], p)
		d = softmin(self._pw(sw["d"], p), self.rig.legs[s].reach(al.KNEE_MIN + 2.5), 0.002)
		lat = self._pw(sw["lat"], p)
		ds = math.sqrt(max(d * d - lat * lat, 1e-9))
		H, pel = self.hip_joint(s, t)
		return H + Rz(pel[0]) @ V((lat, -ds * math.sin(alpha), -ds * math.cos(alpha)))

	def knee_des(self, p):
		"""Desired knee flexion of the loaded leg over phases [0, 0.5)."""
		k = self.g["knee"] + [(0.5, self.g["knee"][0][1] + 3.0, 0.0)]
		for (p0, v0, m0), (p1, v1, m1) in zip(k, k[1:]):
			if p <= p1:
				return hermite(v0, m0, v1, m1, (p - p0) / (p1 - p0), p1 - p0)
		return k[-1][1]

	def spec(self, f):
		g, r = self.g, self.rig
		fr = self.frames[f % self.N]
		t = f / FPS
		u = t / self.T
		pel, xy = fr["pel"], fr["xy"]
		spec = {"hips_off": (xy[0], xy[1], float(self.h[f % self.N])), "pelvis": pel}
		spec["chest"] = (g["thorax"] * math.cos(2 * math.pi * u), g["lean"] + 0.8 * math.cos(4 * math.pi * (u - 0.1)),
			0.25 * pel[2])
		spec["head"] = (0.0, g["head_pitch"], 0.0)
		spec["neck_w"] = 0.5
		if "spine_w" in g:
			spec["spine_w"] = g["spine_w"]
		a = g["arm"]
		for s, side, sg in SIDES:
			ph = fr["ph"][s]
			spec["leg_" + s] = {"ankle": fr["ank"][s], "phi": self.phi(ph), "mtp": self.mtp(ph),
				"pole": knee_pole(sg, pel[0], 5.0)}
			# arm swings with the opposite leg: forward-most at the other leg's contact
			c = math.cos(2 * math.pi * (u - (0.5 if s == "L" else 0.0) - a["lag"]))
			spec["arm_" + s] = {"fk": (a["lower"], a["f0"] + a["fa"] * c, a["twist"], a["e0"] + a["ea"] * c),
				"pron": a["pron"], "wrist": (6.0 - 4.0 * c, 0.0)}
			spec["clav_" + s] = (0.0, g.get("clav_prot", 0.0) + 2.0 * c)
		return spec

	def stance(self, f):
		fr = self.frames[f % self.N]
		return fr["st"]["L"], fr["st"]["R"]


# ============================================================ clip table
CLIPS = [
	# name, frames, loop, kind
	("idle", 120, True, "stand"),
	("idle_alt", 150, True, "stand"),
	("walk", GAITS["walk"]["N"], True, "gait"),
	("walk_old", GAITS["walk_old"]["N"], True, "gait"),
	("run", GAITS["run"]["N"], True, "gait"),
	("talk", 120, True, "stand"),
	("talk_alt", 120, True, "stand"),
	("wave", 60, True, "stand"),
	("signal", 105, True, "stand"),
	("give", 66, False, "stand"),
	("phone", 120, True, "stand"),
	("look", 150, True, "stand"),
]
NOTES = {
	"idle": "Bo'shashgan turish: qo'llar yonda, nafas, og'irlik oyoqdan oyoqqa o'tadi.",
	"idle_alt": "Qo'llar orqada ushlangan (o'ng qo'l chap bilakni ushlaydi), sekin og'irlik almashinuvi.",
	"walk": "Oddiy yurish. 0-kadr = CHAP tovon yerga tegishi (walk/walk_old/run bir xil fazadan boshlanadi).",
	"walk_old": "Keksa odam yurishi: qisqa qadam, oldinga egilgan, kichik qo'l harakati. 0-kadr = CHAP tovon tegishi.",
	"run": "Yengil yugurish (uchish fazasi bor), oldinga egilgan, tirsaklar ~90 daraja. 0-kadr = CHAP oyoq tegishi.",
	"talk": "Old tomondagi odam bilan gaplashish: ikki qo'l bel/ko'krak balandligida imo qiladi, bosh qimirlaydi.",
	"talk_alt": "Chap musht belda, o'ng qo'l vazmin imo qiladi.",
	"wave": "O'ng qo'l bosh ustida silkitiladi (chaqirish); tana idle.",
	"signal": "Inspektor to'xtash ishorasi: tayoqcha O'NG qo'lda. 0-0.5 s qo'l oldinga-yuqoriga (mashinaga), 1.5 s gacha ushlab turadi, "
		"2.1 s gacha o'ngga-pastga yo'l chetiga, 2.9 s gacha ushlab turadi (ikki kichik 'bu yoqqa' harakati), 3.5 s da qaytadi.",
	"give": "Bir martalik: o'ng qo'l hujjatni ko'krak balandligida oldinga uzatadi (0.65-1.45 s ushlab turadi). "
		"Birinchi va oxirgi kadr = idle ning 0-kadri.",
	"phone": "O'ng qo'lda telefon qulog'ida, bosh biroz qiyshaygan, chap qo'l bo'sh.",
	"look": "Atrofga qarash: bosh va ko'krak chapga, keyin o'ngga buriladi.",
}


_HX = {}


def hip_x_cache(body):
	if "x" not in _HX:
		_HX["x"] = hip_side_x(body)
	return _HX["x"]


def make_specs(rig, body, name, n):
	L = n / FPS
	if name in GAITS:
		gt = Gait(rig, body, name)
		return [gt.spec(f) for f in range(n + 1)], gt
	fn = {"idle": idle_spec, "idle_alt": lambda r, t, L: idle_alt_spec(r, t, L, back_point(body)),
		"talk": talk_spec, "talk_alt": lambda r, t, L: talk_alt_spec(r, t, L, hip_x_cache(body)), "wave": wave_spec, "signal": signal_spec,
		"give": give_spec, "phone": phone_spec, "look": look_spec}[name]
	return [fn(rig, f / FPS, L) for f in range(n + 1)], None


# ============================================================ keying
def write_action(obj, rig, name, specs):
	act = bpy.data.actions.get(name)
	if act:
		bpy.data.actions.remove(act)
	act = bpy.data.actions.new(name)
	act.use_fake_user = True
	obj.animation_data.action = act
	n = len(specs)
	Qs = {b: [] for b in BONES}
	locs, miss, knees, elbows = [], 0.0, [], []
	for sp in specs:
		off, G, P, info = build_pose(rig, sp)
		Q, loc = local_quats(rig, off, G)
		for b in BONES:
			q = Q[b]
			if Qs[b] and Qs[b][-1].dot(q) < 0.0:
				q = -q
			Qs[b].append(q)
		locs.append(loc)
		miss = max(miss, info["miss"])
		knees.append(info["knee"])
		elbows.append(info["elbow"])
	frames = list(range(n))
	for b in BONES:
		path = 'pose.bones["%s"].rotation_quaternion' % b
		for i in range(4):
			fc = act.fcurve_ensure_for_datablock(obj, path, index=i, group_name=b)
			fc.keyframe_points.add(n)
			co = []
			for f in frames:
				co += [float(f), float(Qs[b][f][i])]
			fc.keyframe_points.foreach_set("co", co)
			fc.keyframe_points.foreach_set("interpolation", [1] * n)  # LINEAR
			fc.update()
	for i in range(3):
		fc = act.fcurve_ensure_for_datablock(obj, 'pose.bones["Hips"].location', index=i, group_name="Hips")
		fc.keyframe_points.add(n)
		co = []
		for f in frames:
			co += [float(f), float(locs[f][i])]
		fc.keyframe_points.foreach_set("co", co)
		fc.keyframe_points.foreach_set("interpolation", [1] * n)
		fc.update()
	act.use_frame_range = True
	act.frame_start, act.frame_end = 0, n - 1
	return act, {"ik_miss": miss, "knees": knees, "elbows": elbows}


# ============================================================ checks
def sample(obj, act, n):
	obj.animation_data.action = act
	sc = bpy.context.scene
	M = np.zeros((n, len(BONES), 4, 4))
	Q = np.zeros((n, len(BONES), 4))
	Lh = np.zeros((n, 3))
	for f in range(n):
		sc.frame_set(f)
		for i, b in enumerate(BONES):
			pb = obj.pose.bones[b]
			M[f, i] = np.array(pb.matrix)
			Q[f, i] = tuple(pb.rotation_quaternion)
		Lh[f] = tuple(obj.pose.bones["Hips"].location)
	return M, Q, Lh


def qang(a, b):
	"""Angle (deg) between two rotations; atan2 form, stable near zero."""
	r = qmul(qinv(np.asarray(a, dtype=float)), np.asarray(b, dtype=float))
	return deg(2.0 * math.atan2(float(np.linalg.norm(r[1:])), abs(float(r[0]))))


def qmul(a, b):
	w1, x1, y1, z1 = a
	w2, x2, y2, z2 = b
	return np.array([w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2, w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
		w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2, w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2])


def qinv(a):
	return np.array([a[0], -a[1], -a[2], -a[3]])


def check_clip(rig, body, name, M, Q, Lh, loop, gait):
	n = len(M)
	BI = bm.BI
	res = {}
	gz = body.ground
	S = np.array([body.skin_mats(M[f]) for f in range(n)])
	v = gait.v if gait else 0.0
	# --- feet: lowest shoe vertex per foot per frame
	low = {s: np.zeros(n) for s in ("L", "R")}
	pts = {}
	for s, side, sg in SIDES:
		idx = body.foot[s]["idx"]
		for f in range(n):
			low[s][f] = body.skin(S[f], idx)[:, 2].min() - gz
		heel = np.r_[body.foot[s]["heel"], 1.0]
		toe = np.r_[body.foot[s]["toe"], 1.0]
		jm = np.array(rig.h[side + "ToeBase"])
		ball = np.array([jm[0], jm[1], gz, 1.0])
		fi, ti = BI[side + "Foot"], BI[side + "ToeBase"]
		pts[s] = {"heel": np.array([S[f, fi] @ heel for f in range(n)])[:, :3],
			"ball": np.array([S[f, ti] @ ball for f in range(n)])[:, :3],
			"toe": np.array([S[f, ti] @ toe for f in range(n)])[:, :3]}
	res["sole_min_m"] = round(float(min(low["L"].min(), low["R"].min())), 4)
	res["_low"] = low
	if gait:
		# world positions (the body travels forward = -Y at v); unroll 2 cycles
		N = n - 1
		slip = 0.0
		stance_low = []
		for s in ("L", "R"):
			for f in range(N):
				if gait.stance(f)[0 if s == "L" else 1]:
					stance_low.append(low[s][f])
			for key in ("heel", "ball", "toe"):
				P = pts[s][key]
				seqp = []
				for f in range(2 * N):
					p = P[f % N].copy()
					p[1] -= v * (f / FPS)
					seqp.append(p)
				seqp = np.array(seqp)
				stf = np.array([gait.stance(f % N)[0 if s == "L" else 1] for f in range(2 * N)])
				on = ((seqp[:, 2] - gz) < 0.004) & stf
				f = 0
				while f < 2 * N:
					if on[f]:
						e = f
						while e + 1 < 2 * N and on[e + 1]:
							e += 1
						if f > 0 and e < 2 * N - 1:   # complete runs only
							run = seqp[f:e + 1, :2]
							slip = max(slip, float(np.max(np.linalg.norm(run - run[0], axis=1))))
						f = e + 1
					else:
						f += 1
		res["stance_slip_max_m"] = round(slip, 4)
		res["stance_sole_min_m"] = round(float(min(stance_low)), 4)
		res["stance_sole_max_m"] = round(float(max(stance_low)), 4)
		sup = np.minimum(low["L"], low["R"])[:N]
		if gait.name != "run":
			res["support_sole_max_m"] = round(float(sup.max()), 4)
		else:
			res["flight_frames"] = int(np.sum(sup > 0.004))
	else:
		drift = 0.0
		for s in ("L", "R"):
			sole = body.foot[s]["sole"]
			p0 = body.skin(S[0], sole)
			for f in range(n):
				drift = max(drift, float(np.max(np.linalg.norm(body.skin(S[f], sole) - p0, axis=1))))
		res["foot_drift_max_m"] = round(drift, 4)
		res["sole_max_m"] = round(float(max(low["L"].max(), low["R"].max())), 4)
	# --- knees: signed flexion about the posed hinge axis
	kmin = 180.0
	for s, side, sg in SIDES:
		ch = rig.legs[s]
		ui, li, fi = BI[side + "UpLeg"], BI[side + "Leg"], BI[side + "Foot"]
		Rr = np.array(rig.Rm[side + "UpLeg"])
		a0 = np.array(ch.a0)
		for f in range(n):
			Gu = M[f, ui, :3, :3] @ Rr.T
			a = Gu @ a0
			u = M[f, li, :3, 3] - M[f, ui, :3, 3]
			w = M[f, fi, :3, 3] - M[f, li, :3, 3]
			up = u - u.dot(a) * a
			wp = w - w.dot(a) * a
			kmin = min(kmin, deg(math.atan2(np.cross(up, wp).dot(a), up.dot(wp))))
	res["knee_min_deg"] = round(kmin, 2)
	# --- arms vs body
	pen, who = 0.0, ""
	for f in range(n):
		for s in ("L", "R"):
			p = body.skin(S[f], body.arm_idx[s])
			d, b = body.penetration(S[f], p)
			if d > pen:
				pen, who = d, "%s %s f%d" % (s, b, f)
	res["arm_penetration_max_m"] = round(pen, 4)
	res["arm_penetration_where"] = who
	# --- loop / ends
	jump, interior, close = 0.0, 0.0, 0.0
	for i in range(len(BONES)):
		close = max(close, qang(Q[0, i], Q[n - 1, i]))
		if loop:
			ds = qmul(Q[1, i], qinv(Q[0, i]))
			de = qmul(Q[n - 1, i], qinv(Q[n - 2, i]))
			jump = max(jump, qang(ds, de))
			for f in range(1, n - 1):
				a1 = qmul(Q[f + 1, i], qinv(Q[f, i]))
				a0 = qmul(Q[f, i], qinv(Q[f - 1, i]))
				interior = max(interior, qang(a1, a0))
	res["loop_end_diff_deg"] = round(close, 4)
	res["loop_end_loc_diff_m"] = round(float(np.linalg.norm(Lh[0] - Lh[n - 1])), 5)
	if loop:
		res["loop_wrap_vel_jump_deg_per_frame"] = round(jump, 4)
		res["max_interior_accel_deg_per_frame2"] = round(interior, 4)
		vs = Lh[1] - Lh[0]
		ve = Lh[n - 1] - Lh[n - 2]
		res["loop_wrap_hips_vel_jump_m_per_frame"] = round(float(np.linalg.norm(vs - ve)), 5)
		acc = [np.linalg.norm(Lh[f + 1] - 2 * Lh[f] + Lh[f - 1]) for f in range(1, n - 1)]
		res["max_interior_hips_accel_m_per_frame2"] = round(float(max(acc)), 5)
	return res


def gait_report(gt, rig, M):
	"""Joint angle curves of the left leg for tuning (deg)."""
	BI = bm.BI
	out = []
	for f in range(gt.N):
		Gh = M[f, BI["Hips"], :3, :3] @ np.array(rig.Rm["Hips"]).T
		u = M[f, BI["LeftLeg"], :3, 3] - M[f, BI["LeftUpLeg"], :3, 3]
		ur = np.array(rig.h["LeftLeg"] - rig.h["LeftUpLeg"])
		ul = Gh.T @ u
		hip = deg(math.atan2(-ul[1], -ul[2]))  # thigh angle from the pelvis vertical, + forward
		w = M[f, BI["LeftFoot"], :3, 3] - M[f, BI["LeftLeg"], :3, 3]
		Gl = M[f, BI["LeftLeg"], :3, :3] @ np.array(rig.Rm["LeftLeg"]).T
		ft = M[f, BI["LeftToeBase"], :3, 3] - M[f, BI["LeftFoot"], :3, 3]
		fl = Gl.T @ ft
		fr = np.array(rig.h["LeftToeBase"] - rig.h["LeftFoot"])
		ank = deg(math.atan2(fl[2], -fl[1]) - math.atan2(fr[2], -fr[1]))
		kn = deg(math.acos(max(-1, min(1, u.dot(w) / np.linalg.norm(u) / np.linalg.norm(w)))))
		out.append((f, gt.frames[f]["ph"]["L"], hip, kn, ank, gt.h[f] - gt.raw[f]))
	return out


# ============================================================ main
def main():
	os.makedirs(WORK, exist_ok=True)
	os.makedirs(OUT_DIR, exist_ok=True)
	bpy.ops.wm.open_mainfile(filepath=SKEL)
	sc = bpy.context.scene
	sc.render.fps = FPS
	obj = bpy.data.objects["Skeleton"]
	for pb in obj.pose.bones:
		pb.rotation_mode = "QUATERNION"
	rig = al.Rig(obj)
	data = bm.load_template(TEMPLATE, os.path.join(WORK, "template_body.npz"))
	body = bm.Body(data, rig)
	print("ground z %.4f  ankle height %.4f  heel %s  toe %s  back y %.3f" % (
		body.ground, rig.h["LeftFoot"].z - body.ground, np.round(body.foot["L"]["heel"], 3),
		np.round(body.foot["L"]["toe"], 3), back_point(body)))
	obj.animation_data_create()
	only = arg("--clips")
	only = set(only.split(",")) if only else None
	report = {"_ankle_h": float(rig.h["LeftFoot"].z - body.ground)}
	for name, n, loop, kind in CLIPS:
		if only and name not in only:
			continue
		specs, gt = make_specs(rig, body, name, n)
		act, info = write_action(obj, rig, name, specs)
		M, Q, Lh = sample(obj, act, n + 1)
		chk = check_clip(rig, body, name, M, Q, Lh, loop, gt)
		chk["ik_miss_m"] = round(info["ik_miss"], 4)
		low = chk.pop("_low")
		chk["_low"] = low
		ent = {"frames": n if loop else n + 1, "frame_range": [0, n], "fps": FPS, "loop": loop, "cycle_s": round(n / FPS, 4),
			"notes": NOTES[name], "checks": chk}
		if gt:
			ent["speed_mps"] = gt.v
			ent["stride_m"] = round(gt.stride, 4)
			ent["step_m"] = round(gt.stride / 2.0, 4)
			ent["cadence_steps_min"] = round(120.0 / gt.T, 1)
			ent["duty"] = gt.g["duty"]
			ent["phase0"] = "left_heel_strike"
			ent["right_heel_strike_frame"] = n / 2.0
			chk["pelvis_lowered_for_reach_m"] = round(max(0.0, gt.h_viol), 4)
			chk["hips_z_offset_range_m"] = [round(float(gt.h.min()), 4), round(float(gt.h.max()), 4)]
			rep = gait_report(gt, rig, M)
			low = chk["_low"]
			print("  f   phase   hip   knee  ankle  h-raw   lowL    lowR  kneeR")
			for r in rep:
				f = r[0]
				print("  %2d  %.3f  %6.1f %6.1f %6.1f  %.4f %7.4f %7.4f %5.1f" % (r + (low["L"][f], low["R"][f], info["knees"][f]["R"])))
		chk.pop("_low")
		report[name] = ent
		print("CLIP", name, json.dumps(chk))
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "anims_work.blend"), copy=True)
	with open(os.path.join(WORK, "report_last.json"), "w", newline="\n") as f:
		json.dump(report, f, indent=1)
	if only:
		print("partial run: no export")
		return
	export_and_verify(obj, rig, report)


def export_and_verify(obj, rig, report):
	obj.animation_data.action = None
	for pb in obj.pose.bones:
		pb.rotation_quaternion = (1, 0, 0, 0)
		pb.location = (0, 0, 0)
	# glTF only carries a skeleton as a skin, and a skin needs a skinned mesh:
	# a 1 mm triangle weighted 100 % to Hips, so Blender / Godot import the
	# bones as an armature / Skeleton3D. It has no other purpose.
	me = bpy.data.meshes.new("SkinAnchor")
	h = rig.h["Hips"]
	me.from_pydata([tuple(h), tuple(h + Vector((0.001, 0, 0))), tuple(h + Vector((0, 0, 0.001)))], [], [(0, 1, 2)])
	anchor = bpy.data.objects.new("SkinAnchor", me)
	bpy.context.scene.collection.objects.link(anchor)
	anchor.parent = obj
	vg = anchor.vertex_groups.new(name="Hips")
	vg.add([0, 1, 2], 1.0, "REPLACE")
	anchor.modifiers.new("Armature", "ARMATURE").object = obj
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	anchor.select_set(True)
	bpy.context.view_layer.objects.active = obj
	bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", use_selection=True, export_yup=True,
		export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=False,
		export_frame_step=1, export_optimize_animation_size=False, export_anim_slide_to_zero=False,
		export_reset_pose_bones=True, export_skins=True, export_def_bones=False, export_leaf_bone=False,
		export_materials="NONE", export_morph=False)
	# reference global rotations (G = posed @ rest^-1) for a few frames
	ref = {}
	sc = bpy.context.scene
	probe = ["Hips", "Spine2", "Head", "LeftArm", "RightForeArm", "LeftUpLeg", "RightLeg", "RightFoot"]
	clips_only = {k: v for k, v in report.items() if not k.startswith("_")}
	for name, ent in clips_only.items():
		obj.animation_data.action = bpy.data.actions[name]
		for f in (0, ent["frame_range"][1] // 3, ent["frame_range"][1] // 2):
			sc.frame_set(f)
			for b in probe:
				pb = obj.pose.bones[b]
				g = (pb.matrix.to_3x3() @ pb.bone.matrix_local.to_3x3().inverted()).to_quaternion()
				ref[(name, f, b)] = (g, pb.head.copy())
	# round trip in an empty scene
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.scene.render.fps = FPS
	bpy.ops.import_scene.gltf(filepath=OUT_GLB)
	arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
	names = sorted(a.name for a in bpy.data.actions)
	rt = {"actions": names, "missing": [], "range_mismatch": [], "max_rot_err_deg": 0.0, "max_pos_err_m": 0.0}
	arm.animation_data_create()
	sc = bpy.context.scene
	for name, ent in clips_only.items():
		act = next((a for a in bpy.data.actions if a.name == name or a.name.startswith(name + "_")), None)
		if act is None:
			rt["missing"].append(name)
			continue
		fr = tuple(round(x) for x in act.frame_range)
		if fr != tuple(ent["frame_range"]):
			rt["range_mismatch"].append([name, list(fr)])
		arm.animation_data.action = act
		if act.slots and arm.animation_data.action_slot is None:
			arm.animation_data.action_slot = act.slots[0]
		for f in (0, ent["frame_range"][1] // 3, ent["frame_range"][1] // 2):
			sc.frame_set(f)
			for b in probe:
				pb = arm.pose.bones.get(b)
				if pb is None:
					rt["missing"].append(b)
					continue
				g = (arm.matrix_world.to_3x3() @ pb.matrix.to_3x3() @ pb.bone.matrix_local.to_3x3().inverted()
					@ arm.matrix_world.to_3x3().inverted()).to_quaternion()
				g0, h0 = ref[(name, f, b)]
				e = deg(g.rotation_difference(g0).angle)
				e = min(e, 360.0 - e)
				rt["max_rot_err_deg"] = max(rt["max_rot_err_deg"], e)
				rt["max_pos_err_m"] = max(rt["max_pos_err_m"], (arm.matrix_world @ pb.head - h0).length)
	rt["max_rot_err_deg"] = round(rt["max_rot_err_deg"], 4)
	rt["max_pos_err_m"] = round(rt["max_pos_err_m"], 5)
	print("ROUNDTRIP", json.dumps(rt))
	out = {"skeleton": "assets-src/people/skeleton.blend (22 Mixamo bones)", "fps": FPS,
		"conventions": "Hips: rotation + location (offset from rest only); other bones rotation only. "
			"Joylashuv: in place (oldinga siljish yo'q); o'yin speed / speed_mps tezlikda o'ynaydi. "
			"walk/walk_old/run 0-kadri = chap tovon yerga tegishi (faza bir xil), o'ng tovon = frames/2.",
		"sole_ref": "taglik = Foot bo'g'imi z - %.4f m (shablon poyabzal tagi, rest holatda yer)" % report["_ankle_h"]
			if "_ankle_h" in report else "", "clips": {}, "checks": {}}
	clips = {k: v for k, v in report.items() if not k.startswith("_")}
	agg = {"max_stance_slip_m": 0.0, "min_sole_m": 1.0, "max_stance_sole_m": -1.0, "max_foot_drift_m": 0.0,
		"max_arm_penetration_m": 0.0, "max_loop_pop_deg": 0.0, "max_loop_wrap_vel_jump_deg_per_frame": 0.0,
		"min_knee_flex_deg": 180.0}
	for k, e in clips.items():
		c = e["checks"]
		agg["max_stance_slip_m"] = max(agg["max_stance_slip_m"], c.get("stance_slip_max_m", 0.0))
		agg["min_sole_m"] = min(agg["min_sole_m"], c["sole_min_m"])
		agg["max_stance_sole_m"] = max(agg["max_stance_sole_m"], c.get("stance_sole_max_m", c.get("sole_max_m", 0.0)))
		agg["max_foot_drift_m"] = max(agg["max_foot_drift_m"], c.get("foot_drift_max_m", 0.0))
		agg["max_arm_penetration_m"] = max(agg["max_arm_penetration_m"], c["arm_penetration_max_m"])
		if e["loop"]:
			agg["max_loop_pop_deg"] = max(agg["max_loop_pop_deg"], c["loop_end_diff_deg"])
			agg["max_loop_wrap_vel_jump_deg_per_frame"] = max(agg["max_loop_wrap_vel_jump_deg_per_frame"],
				c["loop_wrap_vel_jump_deg_per_frame"])
		agg["min_knee_flex_deg"] = min(agg["min_knee_flex_deg"], c["knee_min_deg"])
	agg["roundtrip"] = rt
	out["clips"] = clips
	out["checks"] = agg
	with open(OUT_JSON, "w", newline="\n") as f:
		json.dump(out, f, indent=1, ensure_ascii=False)
	print("wrote", OUT_GLB, OUT_JSON)
	if rt["missing"] or rt["range_mismatch"] or rt["max_rot_err_deg"] > 0.5:
		print("ROUNDTRIP FAILED")
		sys.exit(1)


main()
